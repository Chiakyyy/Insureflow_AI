# InsureFlow AI — Architecture & Guide d'Entretien

Ce document évolue à chaque phase du projet. Il synthétise les choix d'architecture, de sécurité et d'outillage pour pouvoir les justifier clairement en entretien technique.

---

## Phase P0 — Installation, monorepo et premier APK

### 1. Séparation du monorepo (`mobile/`, `web/`, `supabase/`, `docs/`)

- **Pourquoi un monorepo ?** Un dépôt unique centralise l'application assuré (`mobile/`), le back-office gestionnaire (`web/`), le schéma SQL/RLS et les Edge Functions (`supabase/`), ainsi que la documentation (`docs/`). Cela garantit une source de vérité unique et une traçabilité cohérente entre les évolutions backend et les clients.
- **Pourquoi séparer strictement les dossiers ?** Chaque surface possède son propre cycle de build, ses dépendances et son périmètre de sécurité. Les secrets serveur (`supabase/.env.example`) restent isolés des artefacts distribués aux utilisateurs (`mobile/` et `web/`).

### 2. Justifications de la stack et de l'outillage

- **Flutter (`mobile/`) :** Compilation native Android et iOS à partir d'une base de code unique, avec un accès direct aux SDK natifs (caméra, GPS, SQLite, Google ML Kit) sans pont JavaScript lourd.
- **React + TypeScript + Vite (`web/`) :** Le back-office est une Single Page Application (SPA) destinée à des gestionnaires authentifiés. Vite offre un démarrage quasi instantané et un bundle léger sans la complexité serveur (SSR) d'un framework comme Next.js.
- **Supabase (`supabase/`) :** Fournit PostgreSQL managé, l'authentification JWT, le stockage d'objets (photos de sinistres) et les Edge Functions Deno, tout en permettant d'appliquer la sécurité directement au niveau des données via **Row-Level Security (RLS)**.
- **Codemagic macOS M2 (`codemagic.yaml`) :** Permet de compiler des APK Android (et ultérieurement des builds iOS) dans le cloud sans imposer l'installation locale d'Android Studio ou de Docker. Le déclenchement manuel préserve le quota gratuit de 500 minutes/mois.

### 3. Configuration sécurisée par défaut

- **Configuration publique (`mobile/env.example.json`, `web/.env.example`) :** Contient uniquement `SUPABASE_URL` et `SUPABASE_PUBLISHABLE_KEY`, injectés au build via `--dart-define-from-file` (Flutter) ou `VITE_*` (Vite).
- **Secrets serveur (`supabase/.env.example`) :** `CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_API_TOKEN` et `AI_MODEL` sont réservés aux Edge Functions Supabase. Ils ne doivent jamais apparaître dans le code mobile ou web.
- **Hygiène Git (`.gitignore`) :** Exclut systématiquement les fichiers `.env`, `env.json`, les keystores Android (`*.jks`, `*.keystore`, `key.properties`) et les répertoires de build.

### 4. Banque de Q&A d'entretien

**Q : Pourquoi ne pas cacher `SUPABASE_PUBLISHABLE_KEY` dans l'APK Android ou le bundle React ?**  
**R :** Tout secret embarqué dans un binaire client (APK) ou un bundle JavaScript (SPA) est par nature public et extractible par rétro-ingénierie ou inspection réseau. La clé `publishable` (anciennement `anon`) sert uniquement à identifier le projet auprès de l'API Supabase. La véritable barrière de sécurité repose sur **PostgreSQL Row-Level Security (RLS)**, qui vérifie le JWT de l'utilisateur authentifié et son rôle (`assuré`, `gestionnaire`, `administrateur`) à chaque requête.

**Q : Pourquoi ne pas appeler l'API Cloudflare Workers AI directement depuis Flutter ?**  
**R :** Appeler un fournisseur d'IA depuis le client exposerait le `CLOUDFLARE_API_TOKEN` dans l'APK, permettant à n'importe qui d'abuser du quota. Passer par une **Supabase Edge Function** garde le token côté serveur, permet de valider le JWT de l'appelant et de journaliser ou limiter les appels.

---

## Phase P1 — Authentification, isolation des rôles et RLS en profondeur

### 1. Justifications des bibliothèques (`mobile/`)

- **`flutter_riverpod` :** Gestion d'état réactive et sûre à la compilation. Permet d'invalider immédiatement tous les providers liés à l'utilisateur (`ref.invalidate(currentProfileProvider)`) lors de la déconnexion ou de l'expiration de session.
- **`go_router` :** Routage déclaratif compatible avec les deep links (`insureflowai://login-callback`), les redirections centralisées selon l'état d'authentification (`redirect`), et la navigation persistante à 5 onglets via `StatefulShellRoute.indexedStack`.
- **`flutter_secure_storage` :** Stocke le jeton de session JWT dans le Keystore Android (`encryptedSharedPreferences: true`) ou le Keychain iOS, au lieu de `SharedPreferences` en clair.

### 2. Défense en profondeur côté PostgreSQL & Storage (`001_auth_profiles_roles_rls.sql`)

- **Auto-provisioning sécurisé (`handle_new_user`) :** Trigger `SECURITY DEFINER SET search_path = public` sur `auth.users` qui force `role = 'assure'` à l'inscription, sans jamais faire confiance aux métadonnées envoyées par le client.
- **Anti-escalade de privilèges (`prevent_role_escalation`) :** Trigger `BEFORE UPDATE` sur `public.profiles` qui rejette toute modification de la colonne `role` si l'appelant n'est pas un administrateur base de données (`postgres`, `supabase_admin`, `service_role`).
- **Helper sans récursion (`current_user_role()`) :** Fonction `SECURITY DEFINER` permettant aux politiques RLS de lire le rôle de l'utilisateur connecté sans déclencher de boucle infinie sur `public.profiles`.
- **Privilèges explicites + RLS + Storage privé :** `GRANT` explicite pour `authenticated`, politiques `USING` / `WITH CHECK` sur `public.profiles`, et buckets privés (`policy-documents`, `claim-attachments`) isolés par préfixe UUID (`(storage.foldername(name))[1] = auth.uid()::text`).

### 3. Flux d'authentification de bout en bout

`SupabaseAuth` → `SecureLocalStorage` (chiffrement matériel) → `Riverpod AuthController` (écoute `onAuthStateChange` + chargement du profil) → `GoRouter redirect` (garde `/login`, `/staff-blocked`, ou les 5 onglets assuré) → `PostgreSQL RLS` (vérification du JWT et du rôle à chaque requête).

### 4. Banque de Q&A d'entretien (Phase P1)

**Q : Pourquoi faut-il à la fois `GRANT` et `RLS` dans PostgreSQL ?**  
**R :** `GRANT` contrôle l'accès au niveau de la table (qui peut exécuter `SELECT`, `INSERT`, `UPDATE`, `DELETE`), tandis que `RLS` filtre chaque ligne individuellement selon `auth.uid()` et le rôle. Sans `GRANT`, l'utilisateur est bloqué avant même l'évaluation des politiques RLS ; sans `RLS`, un utilisateur authentifié pourrait lire ou modifier les lignes des autres assurés.

**Q : Comment empêcher une fuite de données entre deux comptes sur un même téléphone partagé ?**  
**R :** Lors de la déconnexion (`signOut`), `AuthController` supprime la session chiffrée dans `SecureLocalStorage` et invalide immédiatement les providers Riverpod (`ref.invalidate(currentProfileProvider)`), garantissant qu'aucune donnée en mémoire ne persiste pour le compte suivant.

---

## Phase P2 — Modélisation relationnelle, archivage traçable et cycle de vie des justificatifs

### 1. Justifications des bibliothèques et de la conception

- **`file_picker` + `url_launcher` :** Permettent de sélectionner des PDF ou images locales puis d'ouvrir les PDF via une URL signée éphémère (5 minutes), tandis que les images sont prévisualisées dans l'application via `InteractiveViewer`.
- **Inspection des magic bytes (`PolicyDocumentService.detectMimeType`) :** Vérifie la signature binaire réelle (`%PDF-`, `FF D8 FF`, `89 50 4E 47`, `RIFF...WEBP`) en plus de la taille maximale (5 Mo) pour bloquer les exécutables déguisés dont seule l'extension ou le MIME aurait été falsifié.
- **Archivage (`is_archived`) et traçabilité (`replaced_by_id`) :** En assurance, la suppression physique détruit l'historique d'audit. L'archivage (`is_archived = true`), `ON DELETE RESTRICT` sur les clés étrangères et le chaînage `replaced_by_id` sur `policy_documents` conservent une piste d'audit complète.

### 2. RLS inter-tables et invariants serveur (`002_vehicles_policies_documents.sql`)

- **Contrainte de dates (`CHECK (end_date >= start_date)`) :** Empêche toute date d'échéance antérieure à la date de début directement au niveau PostgreSQL.
- **Triggers d'intégrité (`guard_policy_integrity`, `guard_policy_document_integrity`) :** Bloquent le changement de `owner_id` et empêchent un assuré de s'auto-attribuer `is_verified = true` ou `verification_status = 'verifie'`.
- **Vérification de propriété par `EXISTS` :** Les politiques `INSERT`/`UPDATE` sur `policies` et `policy_documents` vérifient que le `vehicle_id` et le `policy_id` référencés appartiennent bien à `auth.uid()`.

### 3. Flux d'interaction

`PolicyFormScreen` → `PolicyDocumentService` (validation taille + magic bytes → upload dans le bucket privé `policy-documents` → insertion dans `public.policy_documents` avec suppression du fichier Storage en cas d'échec SQL) → invalidation des providers Riverpod → mise à jour en direct de `/contrats` et des alertes d'échéance sur `/accueil`.

### 4. Banque de Q&A d'entretien (Phase P2)

**Q : Pourquoi archiver (`is_archived`) au lieu d'utiliser `DELETE` sur les véhicules et contrats ?**  
**R :** Dans un domaine réglementé comme l'assurance, un sinistre passé ou un justificatif remplacé doit rester rattaché au contrat et au véhicule d'origine. `is_archived` + `ON DELETE RESTRICT` + `replaced_by_id` préservent l'intégrité historique.

**Q : Comment éviter les fichiers orphelins entre PostgreSQL et Object Storage ?**  
**R :** Si l'insertion de métadonnées dans `public.policy_documents` échoue après l'upload dans le bucket privé, le bloc `catch` supprime immédiatement l'objet Storage nouvellement créé avant de propager l'erreur.

**Q : Comment empêcher un utilisateur A d'attacher un contrat au véhicule d'un utilisateur B ?**  
**R :** En plus de vérifier `auth.uid() = owner_id`, la politique RLS `WITH CHECK` exécute une sous-requête `EXISTS` confirmant que `vehicles.owner_id = auth.uid()`.

---

## Phase P3 — OCR local, intégrité des preuves et extraction déterministe

### 1. Justifications des bibliothèques et de l'architecture

- **`google_mlkit_text_recognition` (on-device) :** Exécute la reconnaissance de texte latin directement sur le téléphone, sans latence réseau, sans coût cloud et sans exposer de documents sensibles à un tiers avant validation.
- **`image` (pure Dart) :** Choisi comme unique bibliothèque de rotation et compression pour éviter les conflits de compilation native sur Codemagic tout en garantissant un comportement déterministe.

### 2. Intégrité des preuves vs prétraitement OCR (`ScannerImageService`)

- Le fichier original capturé ou importé est conservé **intact** (jusqu'à 5 Mo) pour l'upload dans le bucket privé `policy-documents`.
- Une copie temporaire JPEG redimensionnée (`<= 1600px`) et pivotée selon la demande de l'utilisateur est écrite dans `Directory.systemTemp` uniquement pour ML Kit et l'aperçu, puis supprimée dès la confirmation, l'annulation ou la déconnexion (`cleanupTempFiles()`).

### 3. Limites de script et validation humaine (« Human-in-the-Loop »)

- Le modèle latin de ML Kit ne décode pas l'écriture arabe native ; un bandeau explicite invite donc l'assuré à compléter manuellement les mentions en arabe ou illisibles.
- L'extraction repose sur des expressions régulières déterministes (aucune génération par IA), laissant tout champ non détecté vide (`À compléter`) afin d'éviter toute valeur inventée.

### 4. Banque de Q&A d'entretien (Phase P3)

**Q : Pourquoi ne pas compresser directement le fichier original avant de l'uploader ?**  
**R :** Modifier ou re-compresser la preuve originale peut dégrader des détails utiles à la vérification d'un gestionnaire. Garder l'original intact pour le stockage et une copie temporaire allégée pour l'OCR concilie rapidité et valeur probante.

**Q : Comment gérer un refus de permission caméra sans bloquer l'assuré ?**  
**R :** La permission n'est demandée qu'au clic sur `Ouvrir la caméra`. En cas de refus, l'écran propose immédiatement `Importer depuis la galerie` ou `Saisir manuellement`.

---

## Phase P4 — Soumission idempotente, machine à états serveur et concurrence optimiste

### 1. Clés d'idempotence (`UNIQUE (owner_id, idempotency_key)`)

- Sur réseau mobile instable, un double-clic ou une reprise réseau peut renvoyer la même requête `POST` vers `submit-claim`.
- Le client génère une `idempotency_key` stable par tentative et la contrainte `UNIQUE (owner_id, idempotency_key)` garantit qu'un seul dossier `SIN-2026-XXXXXX` est créé ; tout renvoi retourne HTTP `200` avec le dossier existant.

### 2. Machine à états serveur et concurrence optimiste (`transition-claim-status`)

- Un trigger `BEFORE UPDATE` (`guard_claim_immutability`) interdit toute modification directe de `status` ou `version` via PostgREST.
- Les transitions passent exclusivement par l'Edge Function `transition-claim-status`, qui valide le graphe d'états autorisé (`422` sinon) et exécute une mise à jour atomique conditionnée par `WHERE id = claim_id AND status = expected_status` avec incrément de `version`. En cas de modification concurrente, l'API retourne HTTP `409 Conflict`.

### 3. Auditabilité, immuabilité et cloisonnement des notes internes

- Le récit initial (`initial_narrative`), la référence (`reference`) et l'historique (`claim_status_history`) sont verrouillés contre toute modification ou suppression silencieuse.
- Les ajouts post-soumission passent par `add-claim-complement` (pièces horodatées), et `claim_internal_notes` n'a aucune politique RLS pour les assurés.

### 4. Banque de Q&A d'entretien (Phase P4)

**Q : Comment éviter les doublons de sinistres lors d'une coupure réseau ?**  
**R :** Grâce à une `idempotency_key` générée côté client avant l'envoi, couplée à un index unique `(owner_id, idempotency_key)` en base et à une vérification préalable dans `submit-claim`.

**Q : Comment éviter les « lost updates » quand deux gestionnaires ouvrent le même dossier ?**  
**R :** Par contrôle de concurrence optimiste : `transition-claim-status` vérifie `expected_status` dans la clause `WHERE` et retourne HTTP `409 Conflict` si 0 ligne est mise à jour.

### 5. Codes d'erreur structurés (`403`) et diagnostic rapide

- L'Edge Function `submit-claim` retourne des codes explicites (`ROLE_NOT_ASSURE`, `OWNERSHIP_MISMATCH`, `INVALID_ATTACHMENT_PATH`) journalisés via `console.warn` sans aucune donnée personnelle (ni récit, ni nom, ni jeton).
- Le client Flutter intercepte `FunctionException` et affiche le message français exact renvoyé par le serveur, accélérant le diagnostic sans exposer de traces internes.

---

## Phase P5 — Assistance géospatiale, conformité OpenStreetMap et routage sans clé

### 1. Justifications des bibliothèques et des coûts

- **`flutter_map` + `latlong2` + OpenStreetMap :** Évite toute clé API payante ou facturation Google Maps SDK, tout en respectant la politique d'utilisation OSM (`userAgentPackageName: 'com.insureflow.ai.mobile'`, attribution visible `© OpenStreetMap contributors`, aucun téléchargement massif de tuiles).
- **Routage externe via `url_launcher` :** Délègue le guidage virage par virage à l'application Maps du téléphone (`https://www.google.com/maps/dir/?api=1&destination=...`), sans API Directions payante.

### 2. Formule de Haversine vs routage routier

- `calculateHaversineKm(from, to)` calcule la distance sphérique à vol d'oiseau en pur Dart pour trier les partenaires les plus proches sans extension géospatiale serveur.
- Par honnêteté produit, chaque distance est explicitement libellée **« à vol d'oiseau »** sans jamais inventer de temps de trajet ni de distance routière.

### 3. Résilience permissions et réseau

- La permission GPS au premier plan est demandée uniquement à l'ouverture de l'onglet Assistance ou au clic sur `Ma position GPS`. En cas de refus ou de GPS désactivé, l'utilisateur bascule automatiquement sur un sélecteur de ville (`Casablanca`, `Rabat`, etc.) ou un appui direct sur la carte.
- Le référentiel `assistance_partners` est mis en cache 5 minutes en mémoire avec repli hors ligne sur la dernière liste chargée.

### 4. Banque de Q&A d'entretien (Phase P5)

**Q : Comment respecter la politique d'utilisation des tuiles OpenStreetMap dans une app mobile ?**  
**R :** En configurant un `userAgentPackageName` identifiant l'application, en affichant l'attribution `OpenStreetMap contributors` sur la carte, et en ne pré-téléchargeant jamais de tuiles en masse.

**Q : Pourquoi calculer la distance Haversine côté client plutôt que d'appeler une API Directions pour chaque partenaire ?**  
**R :** Calculer des itinéraires routiers pour 15 partenaires à chaque mouvement de carte coûterait cher et ralentirait l'interface. Haversine classe instantanément les partenaires sur l'appareil, puis `url_launcher` ouvre l'itinéraire réel uniquement pour le partenaire choisi.

---

## Phase P6 — Brouillons hors ligne, confidentialité multi-comptes et notifications locales

### 1. Justifications des bibliothèques et du stockage

- **`sqflite` + `path_provider` (`getApplicationSupportDirectory()`) :** Stocke les brouillons de sinistres et leurs pièces jointes dans un répertoire privé de l'application (`offline_drafts/{owner_id}/{draft_id}/`), sans exposer de fichiers sensibles dans les dossiers publics.
- **`flutter_local_notifications` + `timezone` :** Planifie les rappels d'échéance à J-30 et J-7 à 09h00 heure locale (`Africa/Casablanca`) sans infrastructure push serveur (FCM/APNs).

### 2. Synchronisation idempotente hors-ligne vers en-ligne

- Chaque brouillon conserve une `idempotency_key` unique générée dès sa création. Lors de l'envoi explicite (`Envoyer maintenant`), le client uploade les fichiers locaux puis appelle `submit-claim` avec cette clé.
- Le brouillon et ses fichiers temporaires ne sont supprimés qu'après réception d'une référence serveur valide (`SIN-2026-XXXXXX`).

### 3. Hygiène multi-comptes sur appareil partagé

- Toutes les requêtes SQLite filtrent strictement par `WHERE owner_id = ?`.
- À la déconnexion (`Profil`), si des brouillons non transmis existent, un dialogue avertit l'assuré et lui propose de les conserver (isolés pour son compte) ou de les purger.

### 4. Banque de Q&A d'entretien (Phase P6)

**Q : Pourquoi limiter le hors-ligne aux brouillons de sinistres plutôt que de répliquer toute la base Supabase ?**  
**R :** Répliquer toutes les tables crée des conflits de synchronisation complexes et augmente la surface d'exposition des données sur l'appareil. Cibler uniquement les brouillons en cours répond au besoin terrain (zone blanche après accident) avec une complexité maîtrisée.

**Q : Comment gérer les permissions de notification sur Android 13+ ?**  
**R :** `requestNotificationsPermission()` est appelée poliment lors de la planification ; en cas de refus, l'application n'est jamais bloquée et l'échéance reste visible dans le tableau de bord et le centre de notifications in-app.

### 5. Cache local en lecture seule pour les contrats (`cached_policies`)

- Pour permettre la création d'un brouillon de sinistre **dès l'étape 1 (Contrat)** en mode avion, `PoliciesRepository.fetchActivePoliciesWithOfflineFallback()` enregistre un instantané léger des contrats et véhicules actifs dans la table SQLite `cached_policies` (filtrée par `owner_id`) à chaque lecture en ligne réussie.
- En cas d'échec réseau, l'étape 1 bascule automatiquement sur `cached_policies` avec un bandeau informatif, et la table est purgée à la déconnexion (`clearCachedPolicies(user.id)`).

### 6. Sonde de connectivité préalable (`InternetCheckService`) vs timeout réactif

- Plutôt que d'attendre qu'une requête HTTP Supabase expire (10 à 30 secondes) sur un réseau cellulaire dégradé, `InternetCheckService.hasInternetAccess()` exécute une résolution DNS bornée à `1500 ms` (`InternetAddress.lookup`) vers l'hôte configuré avant d'appeler Supabase.
- Si la sonde échoue, l'écran bascule instantanément sur `cached_policies` ou sauvegarde le brouillon localement sans bloquer l'interface.

---

## Phase P7 — IA serveur optionnelle, masquage PII et défense contre l'injection de prompt

### 1. Architecture BFF et fournisseur interchangeable (`AIProvider`)

- `CLOUDFLARE_API_TOKEN` et `CLOUDFLARE_ACCOUNT_ID` résident exclusivement dans les Edge Functions Supabase (`CloudflareWorkersAIProvider`) et ne touchent jamais l'APK ni le bundle web.
- L'interface `AIProvider` + `AI_MODEL` découple la logique métier du modèle (`@cf/meta/llama-3.1-8b-instruct`), permettant de changer de fournisseur sans modifier Flutter.

### 2. Minimisation des données et masquage PII (`redaction.ts`)

- Avant tout appel externe, `redactSensitiveText` masque les e-mails (`[EMAIL]`), téléphones (`[TELEPHONE]`), CIN (`[CIN]`) et lignes nominatives (`[DONNEE_MASQUEE]`), et tronque à `4000` caractères.
- `public.ai_usage_logs` ne stocke que des métadonnées (`feature`, `status`, `duration_ms`, `usage_date`) et jamais le texte brut ni les réponses IA.

### 3. Défense contre l'injection de prompt et validation Zod

- Les entrées utilisateur sont encadrées par des balises XML explicites (`<untrusted_ocr_text>`, `<untrusted_narrative>`, `<untrusted_policy_clauses>`).
- `parseAiJsonPayload` gère les réponses déjà parsées en objet JS par Cloudflare Workers AI (évitant `"[object Object]" is not valid JSON`) avant validation stricte par `npm:zod`.

### 4. Quotas atomiques (`3/jour` utilisateur, `20/jour` global)

- `reserveAiQuota` nettoie les lignes `'pending'` > 60s, vérifie `ENABLE_AI_QUOTA`, applique `UNIQUE (user_id, feature, idempotency_key)` (`409` en cas de doublon), et marque les échecs `'failed'` pour ne pas consommer le quota sur erreur.

### 5. Banque de Q&A d'entretien (Phase P7)

**Q : Comment éviter qu'un utilisateur ne contourne le prompt système via le récit d'un sinistre ?**  
**R :** En isolant le texte dans `<untrusted_narrative>`, en instruisant le modèle d'ignorer toute directive interne, en utilisant une température basse (`0.1`–`0.2`) et en validant la sortie avec un schéma Zod strict qui n'autorise aucun champ de décision.

**Q : Que se passe-t-il si l'utilisateur est hors ligne ou refuse le consentement IA ?**  
**R :** `InternetCheckService` détecte l'absence de réseau en `<= 1.5s`, et chaque parcours (OCR local, rédaction du sinistre, lecture du contrat) reste 100 % fonctionnel sans IA.

---

## Phase P8 — Back-office web, RBAC, concurrence optimiste et accès privé aux fichiers

### 1. RBAC double surface et isolation horizontale

- Le blocage des comptes `assure` dans React (`ProtectedRoute`) est un garde d'interface ; la véritable barrière réside dans PostgreSQL RLS (`assigned_handler_id = auth.uid()` pour `gestionnaire`, accès complet pour `admin`) et dans les Edge Functions (`assign-claim`, `transition-claim-status`).
- Un gestionnaire non assigné ne peut ni lire ni modifier un dossier même via des appels API forgés.

### 2. Concurrence optimiste (`expected_status` → `409 Conflict`)

- `ClaimDetailPage` envoie systématiquement `expected_status: claim.status` lors d'une transition.
- Si un autre utilisateur a modifié le statut entre-temps, `transition-claim-status` retourne HTTP `409 Conflict` et l'interface affiche un bandeau explicite avec un bouton `Recharger le dossier` sans écraser les données concurrentes.

### 3. Piste d'audit et cloisonnement confidentiel

- `claim_internal_notes` et `claim_expertises` sont strictement réservées au personnel habilité (aucune politique RLS pour les assurés), tandis que `initial_narrative` reste immuable.

### 4. Banque de Q&A d'entretien (Phase P8)

**Q : Comment prévenir les failles IDOR dans un back-office multi-gestionnaires ?**  
**R :** En appliquant le scoping `assigned_handler_id = auth.uid()` directement dans les politiques RLS PostgreSQL et dans l'Edge Function `transition-claim-status`, plutôt que de filtrer uniquement côté React.

**Q : Pourquoi utiliser des URL signées de 5 minutes pour les pièces jointes ?**  
**R :** Les buckets `claim-attachments` et `policy-documents` restent privés (`public = false`) ; `createSignedUrl(path, 300)` délivre un accès temporaire après vérification des droits RLS.

### 5. Vérification multi-buckets (`policy-documents` et `claim-attachments`)

- L'onglet **Contrôle pièces** charge simultanément `claim_attachments` (bucket `claim-attachments`) et `policy_documents` (bucket `policy-documents`) via des URL signées de 5 minutes.
- La validation d'un justificatif de contrat (`verifie` / `a_remplacer`) synchronise automatiquement `policies.is_verified` sous le contrôle des politiques RLS (`007_staff_policy_documents_rls.sql`).

### 6. Synchronisation de l'e-mail assuré (`auth.users` → `public.profiles.email`)

- La migration `008_profile_email_sync.sql` ajoute `email` sur `public.profiles` et le synchronise par trigger (`handle_new_user` + `sync_profile_email`) afin que le back-office identifie chaque assuré sans jamais exposer `auth.users` côté client.

### 7. Synchronisation hybride mobile (Supabase Realtime + App-Resume + Pull-to-Refresh)

- `claimsRealtimeSyncProvider` écoute les événements Postgres (`claims`, `claim_status_history`, `claim_document_requests`, `claim_attachments`) avec un debounce de `300 ms` et se désabonne proprement à la déconnexion.
- Un `WidgetsBindingObserver` sur la coquille principale (`_MainShellScaffold`) rafraîchit les providers au retour au premier plan (`AppLifecycleState.resumed`), complété par `RefreshIndicator` sur `Accueil`, `Sinistres`, `Détail sinistre` et `Centre de notifications`.

---

## Phase P9 — Release Engineering, QA et Pitch d'entretien

### 1. Signature Android en CI/CD (`codemagic.yaml`)

- Le keystore `.jks` est encodé en base64 dans `CM_KEYSTORE` (variable secrète Codemagic), décodé à la volée pendant le build et associé à `android/key.properties` généré dynamiquement. Aucune clé de signature n'est jamais commitée dans Git.

### 2. Routage SPA sur CDN (`web/vercel.json`)

- Les routes React Router (`/dossiers/:id`, `/assistance`) nécessitent une réécriture serveur (`"source": "/(.*)", "destination": "/index.html"`) afin qu'un rafraîchissement direct ne renvoie pas HTTP `404` sur Vercel.

### 3. Pitch exécutif (90 secondes)

> « **InsureFlow AI** est un prototype complet d'assurance automobile en monorepo : côté assuré, une application **Flutter** (Riverpod, GoRouter, ML Kit OCR local, carte OpenStreetMap et brouillons SQLite hors ligne) ; côté gestionnaire, un back-office **React + TypeScript** déployé sur Vercel ; et au cœur, **Supabase** (PostgreSQL avec RLS multi-tenant et RBAC sur 12 tables, Storage privé par URL signées, 7 Edge Functions Deno idempotentes et Realtime) enrichi d'une IA optionnelle **Cloudflare Workers AI** protégée par masquage PII, garde-fous anti-injection et quotas atomiques. »

---

## Architecture Design System (`ThemeExtension` & `shared/widgets/`)

- **Tokens typés (`mobile/lib/core/theme/`) :** `AppColors`, `AppSpacing` (grille 4pt/8pt) et `AppRadii` sont attachés à `ThemeData` via `ThemeExtension` et exposés par `context.appColors`, `context.appSpacing`, `context.appRadii`.
- **Composants structurels (`mobile/lib/shared/widgets/`) :** `AppSliverScaffold`, `HeroCommandCard` (chiffres tabulaires), `StatusPill`, `HorizontalStageStepper`, `ConnectedTimeline`, `StickyBottomBar`, `SectionHeader`, `EmptyStateView` et `ErrorRetryCard` unifient la géométrie de tous les écrans sans modifier la logique métier Riverpod/Supabase/SQLite.

### 7. Design System Web & `SplitWorkbenchLayout`

- **Tokens (`web/src/styles/tokens.css`) :** Palette alignée sur l'application mobile (`#0F172A`, `#0D9488`, `#F1F5F9`, `#FFFFFF`, `#E2E8F0`) avec `tabular-nums`.
- **Composants (`web/src/components/ui/`) :** `KpiStatCard`, `StatusBadge`, `PolicyholderCell`, `SplitWorkbenchLayout` (grille 65 % / 35 % avec barre d'action latérale fixe), `EmptyState`, `ErrorAlert` et `LoadingSkeleton`.

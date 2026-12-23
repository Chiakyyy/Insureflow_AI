# InsureFlow AI : guide d'apprentissage

## Comment utiliser ce guide

| Si vous avez | Lisez |
|---|---|
| 5 minutes | Partie 1 (vue d'ensemble) et partie 2 (les 5 idées) |
| 30 minutes | Ajoutez les encadrés « En une phrase » et les tableaux de la partie 3 |
| Une veille d'entretien | Répondez aux questions à voix haute **avant** d'ouvrir les réponses, puis lisez les parties 4 et 5 |

**Sommaire**

1. [Vue d'ensemble](#1-vue-densemble)
2. [Les 5 idées à retenir](#2-les-5-idées-à-retenir)
3. [Les thèmes](#3-les-thèmes) : [A. Stack](#a-stack-et-monorepo) · [B. Secrets](#b-secrets-et-configuration) · [C. Auth et RLS](#c-authentification-rôles-et-rls) · [D. Données et fichiers](#d-données-et-justificatifs) · [E. OCR](#e-scan-et-ocr-local) · [F. Sinistres](#f-soumission-et-suivi-des-sinistres) · [G. Hors ligne](#g-hors-ligne-et-notifications) · [H. Carte](#h-carte-et-assistance) · [I. IA](#i-ia-optionnelle) · [J. Back-office](#j-back-office-web) · [K. Design system](#k-design-system) · [L. Mise en production](#l-mise-en-production)
4. [Aide-mémoire](#4-aide-mémoire)
5. [Pièges possibles en entretien](#5-pièges-possibles-en-entretien)

---

## 1. Vue d'ensemble

### Le pitch (90 secondes)

> « **InsureFlow AI** est un prototype complet d'assurance automobile en monorepo : côté assuré, une application **Flutter** (Riverpod, GoRouter, ML Kit OCR local, carte OpenStreetMap et brouillons SQLite hors ligne) ; côté gestionnaire, un back-office **React + TypeScript** déployé sur Vercel ; et au cœur, **Supabase** (PostgreSQL avec RLS multi-tenant et RBAC sur 12 tables, Storage privé par URL signées, 7 Edge Functions Deno idempotentes et Realtime) enrichi d'une IA optionnelle **Cloudflare Workers AI** protégée par masquage PII, garde-fous anti-injection et quotas atomiques. »

### La carte du système

```mermaid
flowchart LR
    M["mobile/<br/>Flutter (assuré)"] --> S
    W["web/<br/>React (gestionnaire)"] --> S
    subgraph S["supabase/"]
        DB[("PostgreSQL + RLS")]
        ST["Storage privé"]
        EF["Edge Functions"]
    end
    EF --> AI["Cloudflare Workers AI"]
```

### Qui fait quoi

| Dossier | Rôle | Technologie |
|---|---|---|
| `mobile/` | Application de l'assuré | Flutter |
| `web/` | Back-office du gestionnaire | React, TypeScript, Vite |
| `supabase/` | Base, auth, fichiers, fonctions serveur | PostgreSQL, Storage, Deno |
| `docs/` | Documentation | Markdown |

---

## 2. Les 5 idées à retenir

Presque toutes les réponses d'entretien découlent de ces cinq idées.

1. **Le client n'est jamais digne de confiance.** La vraie sécurité est côté serveur : RLS, triggers, Edge Functions.
2. **Aucun secret dans l'APK ni dans le bundle web.** Tout ce qui est distribué est lisible.
3. **On ne perd pas l'historique.** On archive, on chaîne les remplacements, on garde la preuve originale.
4. **Le réseau et les utilisateurs sont imparfaits.** Idempotence contre les doublons, concurrence optimiste contre les écrasements.
5. **L'application marche sans le « plus ».** Sans réseau, GPS, caméra ou IA, il reste toujours une solution de repli.

---

## 3. Les thèmes

### A. Stack et monorepo

**En une phrase :** un seul dépôt, des dossiers strictement séparés.

| Choix | Pourquoi |
|---|---|
| Monorepo | Source de vérité unique, évolutions backend et clients traçables ensemble |
| Dossiers séparés | Builds, dépendances et périmètres de sécurité distincts |
| Flutter | Android et iOS depuis un seul code, accès direct aux SDK natifs (caméra, GPS, SQLite, ML Kit) sans pont JavaScript lourd |
| React + TypeScript + Vite | SPA pour gestionnaires authentifiés : démarrage rapide, bundle léger, pas besoin de SSR (Next.js) |
| Supabase | PostgreSQL managé, auth JWT, Storage, Edge Functions Deno, sécurité au niveau des données (RLS) |
| Codemagic (macOS M2) | APK (puis iOS) compilés dans le cloud sans installer Android Studio ni Docker. Déclenchement manuel pour préserver les 500 min/mois gratuites |

### B. Secrets et configuration

**En une phrase :** le client ne reçoit que des valeurs publiques.

| Où | Contenu | Visible par l'utilisateur ? |
|---|---|---|
| `mobile/env.example.json` (`--dart-define-from-file`) | `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` | Oui |
| `web/.env.example` (`VITE_*`) | Les mêmes deux valeurs | Oui |
| `supabase/.env.example` | `CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_API_TOKEN`, `AI_MODEL` | **Non, serveur uniquement** |

`.gitignore` exclut : `.env`, `env.json`, keystores (`*.jks`, `*.keystore`, `key.properties`) et dossiers de build.

<details><summary><b>Q : Pourquoi ne pas cacher la clé publishable dans l'APK ou le bundle React ?</b></summary>

Tout secret embarqué dans un client est extractible (rétro-ingénierie, inspection réseau). La clé `publishable` (ex-`anon`) sert seulement à identifier le projet. La vraie barrière est la **RLS**, qui vérifie le JWT et le rôle à chaque requête.
</details>

<details><summary><b>Q : Pourquoi ne pas appeler Cloudflare Workers AI directement depuis Flutter ?</b></summary>

Le `CLOUDFLARE_API_TOKEN` serait exposé dans l'APK et n'importe qui pourrait abuser du quota. Une **Edge Function** garde le token côté serveur, valide le JWT et peut journaliser ou limiter les appels.
</details>

### C. Authentification, rôles et RLS

**En une phrase :** l'écran filtre pour le confort, la base de données filtre pour la sécurité.

**Le parcours d'une connexion**

1. `SupabaseAuth` authentifie l'utilisateur.
2. `SecureLocalStorage` chiffre la session (Keystore Android avec `encryptedSharedPreferences: true`, ou Keychain iOS).
3. `AuthController` (Riverpod) écoute `onAuthStateChange` et charge le profil.
4. `GoRouter redirect` dirige vers `/login`, `/staff-blocked` ou les 5 onglets assuré.
5. La **RLS** vérifie le JWT et le rôle à chaque requête.

**Bibliothèques**

| Bibliothèque | Utilité |
|---|---|
| `flutter_riverpod` | État réactif et sûr à la compilation ; invalidation des providers à la déconnexion |
| `go_router` | Routage déclaratif, deep links (`insureflowai://login-callback`), redirections centralisées, 5 onglets persistants (`StatefulShellRoute.indexedStack`) |
| `flutter_secure_storage` | Session chiffrée au lieu de `SharedPreferences` en clair |

**Les protections dans la base** (`001_auth_profiles_roles_rls.sql`)

| Protection | Ce qu'elle empêche |
|---|---|
| Trigger `handle_new_user` (`SECURITY DEFINER`, `search_path = public`) | S'inscrire avec un autre rôle que `assure` ; les métadonnées du client sont ignorées |
| Trigger `prevent_role_escalation` (`BEFORE UPDATE`) | Changer son `role` ; seuls `postgres`, `supabase_admin`, `service_role` le peuvent |
| Fonction `current_user_role()` (`SECURITY DEFINER`) | La récursion infinie des politiques sur `profiles` |
| `GRANT` à `authenticated` + politiques `USING` / `WITH CHECK` | L'accès aux lignes des autres |
| Buckets privés `policy-documents`, `claim-attachments` | L'accès aux fichiers des autres : `(storage.foldername(name))[1] = auth.uid()::text` |

<details><summary><b>Q : Pourquoi faut-il à la fois GRANT et RLS ?</b></summary>

`GRANT` contrôle l'accès à la **table** (quelles opérations). `RLS` filtre les **lignes** (selon `auth.uid()` et le rôle). Sans `GRANT`, on est bloqué avant les politiques ; sans `RLS`, un utilisateur authentifié peut lire ou modifier les lignes des autres.
</details>

<details><summary><b>Q : Comment éviter une fuite entre deux comptes sur le même téléphone ?</b></summary>

`signOut` supprime la session chiffrée et invalide les providers (`ref.invalidate(currentProfileProvider)`). Aucune donnée en mémoire ne reste pour le compte suivant.
</details>

### D. Données et justificatifs

**En une phrase :** en assurance, on archive, on ne supprime pas.

**Le parcours d'un justificatif**

1. `PolicyFormScreen` : sélection du fichier (`file_picker`).
2. `PolicyDocumentService` : contrôle de la taille (5 Mo max) et des **magic bytes**.
3. Upload dans le bucket privé `policy-documents`.
4. Insertion dans `public.policy_documents` (si elle échoue, le fichier uploadé est supprimé).
5. Rafraîchissement de `/contrats` et des alertes d'échéance sur `/accueil`.

**Consultation :** PDF ouvert par URL signée de 5 minutes (`url_launcher`), image prévisualisée dans l'application (`InteractiveViewer`).

**Signatures vérifiées :** `%PDF-` (PDF), `FF D8 FF` (JPEG), `89 50 4E 47` (PNG), `RIFF...WEBP` (WebP). Une extension ou un MIME falsifié ne suffit donc pas.

**Règles d'intégrité** (`002_vehicles_policies_documents.sql`)

| Règle | Effet |
|---|---|
| `is_archived`, `replaced_by_id`, `ON DELETE RESTRICT` | Piste d'audit complète |
| `CHECK (end_date >= start_date)` | Pas d'échéance avant le début |
| `guard_policy_integrity`, `guard_policy_document_integrity` | `owner_id` non modifiable ; un assuré ne peut pas se déclarer `is_verified = true` ou `verification_status = 'verifie'` |
| `WITH CHECK` + `EXISTS` | Le `vehicle_id` et le `policy_id` référencés doivent appartenir à `auth.uid()` |

<details><summary><b>Q : Pourquoi archiver au lieu de DELETE ?</b></summary>

Un sinistre passé ou un justificatif remplacé doit rester rattaché à son contrat et à son véhicule. `is_archived`, `ON DELETE RESTRICT` et `replaced_by_id` préservent l'historique.
</details>

<details><summary><b>Q : Comment éviter les fichiers orphelins entre la base et le Storage ?</b></summary>

Si l'insertion des métadonnées échoue après l'upload, le bloc `catch` supprime le nouvel objet Storage puis propage l'erreur.
</details>

<details><summary><b>Q : Comment empêcher A d'attacher un contrat au véhicule de B ?</b></summary>

La politique `WITH CHECK` vérifie `auth.uid() = owner_id` **et** exécute un `EXISTS` confirmant que `vehicles.owner_id = auth.uid()`.
</details>

### E. Scan et OCR local

**En une phrase :** la machine propose, l'humain valide, la preuve reste intacte.

| Fichier | Traitement | Devenir |
|---|---|---|
| **Original** (5 Mo max) | Aucun | Uploadé dans `policy-documents` |
| **Copie temporaire** (JPEG ≤ 1600 px, rotation au choix) | Pour ML Kit et l'aperçu, dans `Directory.systemTemp` | Supprimée à la confirmation, l'annulation ou la déconnexion (`cleanupTempFiles()`) |

- **`google_mlkit_text_recognition` :** sur l'appareil, donc sans latence réseau, sans coût cloud, sans exposer le document avant validation.
- **`image` (pur Dart) :** seule bibliothèque de rotation et compression, pour éviter les conflits natifs sur Codemagic et rester déterministe.
- **Limite :** le modèle latin ne lit pas l'arabe ; un bandeau invite à compléter à la main.
- **Extraction :** expressions régulières, aucune IA générative. Un champ non détecté reste `À compléter`.

<details><summary><b>Q : Pourquoi ne pas compresser l'original avant l'upload ?</b></summary>

Cela peut dégrader des détails utiles au gestionnaire. On garde l'original pour la preuve et une copie allégée pour l'OCR.
</details>

<details><summary><b>Q : Que faire si la caméra est refusée ?</b></summary>

La permission n'est demandée qu'au clic sur `Ouvrir la caméra`. En cas de refus : `Importer depuis la galerie` ou `Saisir manuellement`.
</details>

### F. Soumission et suivi des sinistres

**En une phrase :** un envoi répété ne crée qu'un dossier, et deux gestionnaires ne s'écrasent pas.

**Deux concepts à ne pas confondre**

| | Idempotence | Concurrence optimiste |
|---|---|---|
| Problème | La même demande envoyée deux fois | Deux personnes modifient le même dossier |
| Mécanisme | `UNIQUE (owner_id, idempotency_key)` | `WHERE id = claim_id AND status = expected_status`, `version` incrémentée |
| Résultat | `200` avec le dossier existant (`SIN-2026-XXXXXX`) | `409 Conflict` |
| Fonction | `submit-claim` | `transition-claim-status` |

**Verrous**

- Le trigger `guard_claim_immutability` interdit de modifier `status` ou `version` directement via PostgREST.
- `transition-claim-status` valide le graphe d'états (`422` si transition interdite).
- `initial_narrative`, `reference` et `claim_status_history` sont immuables.
- Les compléments passent par `add-claim-complement` (pièces horodatées).
- `claim_internal_notes` est invisible aux assurés (aucune politique RLS pour eux).

**Diagnostic des erreurs `403`**

- Codes : `ROLE_NOT_ASSURE`, `OWNERSHIP_MISMATCH`, `INVALID_ATTACHMENT_PATH`.
- Journalisés par `console.warn` sans donnée personnelle (ni récit, ni nom, ni jeton).
- Flutter intercepte `FunctionException` et affiche le message français du serveur, sans traces internes.

<details><summary><b>Q : Comment éviter les doublons lors d'une coupure réseau ?</b></summary>

Une `idempotency_key` générée par le client avant l'envoi, un index unique `(owner_id, idempotency_key)` et une vérification préalable dans `submit-claim`.
</details>

<details><summary><b>Q : Comment éviter les « lost updates » entre deux gestionnaires ?</b></summary>

`transition-claim-status` met `expected_status` dans le `WHERE` et retourne `409` si aucune ligne n'est modifiée.
</details>

### G. Hors ligne et notifications

**En une phrase :** après un accident en zone blanche, on peut quand même préparer sa déclaration.

**Le cycle d'un brouillon**

1. La sonde `InternetCheckService.hasInternetAccess()` fait une résolution DNS limitée à 1500 ms vers l'hôte configuré (au lieu d'attendre 10 à 30 s).
2. Hors ligne, l'étape 1 (Contrat) utilise `cached_policies`, avec un bandeau.
3. Le brouillon est enregistré avec sa propre `idempotency_key`, dès sa création.
4. `Envoyer maintenant` : upload des fichiers, puis `submit-claim`.
5. Suppression locale **seulement après** réception d'une référence `SIN-2026-XXXXXX`.

**Stockage**

- `sqflite` + `path_provider` (`getApplicationSupportDirectory()`), fichiers dans `offline_drafts/{owner_id}/{draft_id}/`, hors dossiers publics.
- `cached_policies` : instantané en lecture seule des contrats et véhicules actifs, rempli à chaque lecture en ligne réussie par `PoliciesRepository.fetchActivePoliciesWithOfflineFallback()`.

**Appareil partagé**

- Toutes les requêtes SQLite filtrent par `WHERE owner_id = ?`.
- À la déconnexion, s'il reste des brouillons : les conserver (isolés par compte) ou les purger.
- `cached_policies` est purgée (`clearCachedPolicies(user.id)`).

**Notifications locales**

- `flutter_local_notifications` + `timezone` : rappels à J-30 et J-7 à 09h00 (`Africa/Casablanca`), sans FCM ni APNs.

<details><summary><b>Q : Pourquoi ne pas répliquer toute la base hors ligne ?</b></summary>

Conflits de synchronisation complexes et plus de données exposées sur l'appareil. Les brouillons de sinistres couvrent le besoin terrain avec une complexité maîtrisée.
</details>

<details><summary><b>Q : Comment gérer les notifications sur Android 13+ ?</b></summary>

`requestNotificationsPermission()` est appelée à la planification. En cas de refus, rien n'est bloqué : l'échéance reste visible dans le tableau de bord et le centre de notifications.
</details>

### H. Carte et assistance

**En une phrase :** une carte sans clé API, honnête sur les distances.

| Choix | Détail |
|---|---|
| `flutter_map` + `latlong2` + OpenStreetMap | Aucune facturation Google Maps |
| Conformité OSM | `userAgentPackageName: 'com.insureflow.ai.mobile'`, attribution `© OpenStreetMap contributors`, pas de téléchargement massif |
| Distance | `calculateHaversineKm(from, to)`, en pur Dart, toujours libellée **« à vol d'oiseau »**, sans temps de trajet inventé |
| Itinéraire | `url_launcher` ouvre `https://www.google.com/maps/dir/?api=1&destination=...` |
| GPS | Demandé à l'ouverture d'Assistance ou au clic sur `Ma position GPS` |
| Repli sans GPS | Choix d'une ville (Casablanca, Rabat, etc.) ou appui sur la carte |
| Cache | `assistance_partners` gardé 5 min en mémoire ; hors ligne, dernière liste chargée |

<details><summary><b>Q : Comment respecter la politique des tuiles OSM ?</b></summary>

Identifier l'application (`userAgentPackageName`), afficher l'attribution, ne jamais pré-télécharger de tuiles en masse.
</details>

<details><summary><b>Q : Pourquoi Haversine plutôt qu'une API Directions ?</b></summary>

15 itinéraires à chaque mouvement de carte coûteraient cher et ralentiraient l'interface. Haversine classe instantanément ; l'itinéraire réel n'est ouvert que pour le partenaire choisi.
</details>

### I. IA optionnelle

**En une phrase :** l'IA aide, ne décide pas, et l'application fonctionne sans elle.

**Le parcours d'un appel**

1. Le texte passe par une Edge Function (le token reste sur le serveur).
2. Quota réservé : **3/jour par utilisateur, 20/jour au total**.
3. `redactSensitiveText` (`redaction.ts`) masque `[EMAIL]`, `[TELEPHONE]`, `[CIN]`, `[DONNEE_MASQUEE]` (lignes nominatives) et tronque à 4000 caractères.
4. Le texte est isolé dans `<untrusted_ocr_text>`, `<untrusted_narrative>` ou `<untrusted_policy_clauses>`.
5. Le modèle répond (`@cf/meta/llama-3.1-8b-instruct`).
6. `parseAiJsonPayload` puis validation **Zod**.

**Points techniques**

- `AIProvider` + `AI_MODEL` (implémentation `CloudflareWorkersAIProvider`) : on change de fournisseur sans toucher à Flutter.
- `parseAiJsonPayload` accepte une réponse déjà sous forme d'objet (évite l'erreur `"[object Object]" is not valid JSON`).
- `ai_usage_logs` : seulement `feature`, `status`, `duration_ms`, `usage_date`. Jamais le texte ni les réponses.
- `reserveAiQuota` : nettoie les `'pending'` de plus de 60 s, vérifie `ENABLE_AI_QUOTA`, applique `UNIQUE (user_id, feature, idempotency_key)` (`409` si doublon), marque les échecs `'failed'` pour qu'ils ne consomment pas le quota.

<details><summary><b>Q : Comment résister à une injection de prompt dans le récit ?</b></summary>

Texte isolé dans des balises, consigne d'ignorer les directives internes, température basse (0,1 à 0,2), et schéma Zod strict sans aucun champ de décision.
</details>

<details><summary><b>Q : Et si l'utilisateur est hors ligne ou refuse le consentement IA ?</b></summary>

L'absence de réseau est détectée en 1,5 s au plus. L'OCR local, la rédaction du sinistre et la lecture du contrat restent entièrement utilisables sans IA.
</details>

### J. Back-office web

**En une phrase :** React masque, PostgreSQL interdit.

| Rôle | Accès |
|---|---|
| `assure` | Bloqué par `ProtectedRoute` (interface) et limité par la RLS |
| `gestionnaire` | Seulement ses dossiers (`assigned_handler_id = auth.uid()`) |
| `admin` | Accès complet |

- `assign-claim` et `transition-claim-status` appliquent aussi ces règles.
- `ClaimDetailPage` envoie `expected_status: claim.status` ; sur `409`, un bandeau propose `Recharger le dossier` sans rien écraser.
- `claim_internal_notes` et `claim_expertises` : réservées au personnel habilité. `initial_narrative` reste immuable.
- **Contrôle pièces :** affiche `claim_attachments` et `policy_documents` (URL signées 5 min). Valider un justificatif (`verifie` / `a_remplacer`) synchronise `policies.is_verified` (`007_staff_policy_documents_rls.sql`).
- **E-mail assuré :** `008_profile_email_sync.sql` le copie de `auth.users` vers `profiles.email` (triggers `handle_new_user`, `sync_profile_email`), sans exposer `auth.users`.

**Mise à jour du mobile quand le back-office agit**

| Mécanisme | Quand |
|---|---|
| Realtime (`claimsRealtimeSyncProvider`) | Changement sur `claims`, `claim_status_history`, `claim_document_requests`, `claim_attachments` ; debounce 300 ms ; désabonnement à la déconnexion |
| `WidgetsBindingObserver` (`_MainShellScaffold`) | Retour au premier plan (`AppLifecycleState.resumed`) |
| `RefreshIndicator` | Tirer pour rafraîchir : Accueil, Sinistres, Détail, Notifications |

<details><summary><b>Q : Comment prévenir les failles IDOR ?</b></summary>

Le filtre `assigned_handler_id = auth.uid()` est appliqué dans la RLS et dans `transition-claim-status`, pas seulement dans React.
</details>

<details><summary><b>Q : Pourquoi des URL signées de 5 minutes ?</b></summary>

Les buckets restent privés (`public = false`). `createSignedUrl(path, 300)` donne un accès temporaire après vérification des droits RLS.
</details>

### K. Design system

**En une phrase :** les mêmes couleurs et les mêmes composants partout, sans toucher à la logique métier.

| | Mobile | Web |
|---|---|---|
| Tokens | `mobile/lib/core/theme/` : `AppColors`, `AppSpacing` (grille 4/8 pt), `AppRadii` via `ThemeExtension` (`context.appColors`, etc.) | `web/src/styles/tokens.css`, avec `tabular-nums` |
| Composants | `mobile/lib/shared/widgets/` : `AppSliverScaffold`, `HeroCommandCard`, `StatusPill`, `HorizontalStageStepper`, `ConnectedTimeline`, `StickyBottomBar`, `SectionHeader`, `EmptyStateView`, `ErrorRetryCard` | `web/src/components/ui/` : `KpiStatCard`, `StatusBadge`, `PolicyholderCell`, `SplitWorkbenchLayout` (65 % / 35 %, barre d'action fixe), `EmptyState`, `ErrorAlert`, `LoadingSkeleton` |

Palette commune : `#0F172A`, `#0D9488`, `#F1F5F9`, `#FFFFFF`, `#E2E8F0`.

### L. Mise en production

**En une phrase :** la clé de signature ne va jamais dans Git, et le CDN doit connaître les routes de la SPA.

- **Signature Android :** keystore `.jks` en base64 dans la variable secrète `CM_KEYSTORE`, décodé pendant le build ; `android/key.properties` généré à la volée.
- **Vercel (`web/vercel.json`) :** réécriture `"source": "/(.*)"` vers `"destination": "/index.html"`, sinon un rafraîchissement sur `/dossiers/:id` ou `/assistance` renvoie `404`.

---

## 4. Aide-mémoire

### Les chiffres

| Valeur | Signification |
|---|---|
| 12 tables / 7 Edge Functions | Taille du backend |
| 5 Mo | Taille maximale d'un fichier |
| 5 min (300 s) | Durée d'une URL signée ; aussi le cache des partenaires |
| 1600 px | Copie OCR |
| 1500 ms | Sonde réseau |
| 300 ms | Debounce Realtime |
| J-30 / J-7 à 09h00 | Rappels d'échéance |
| 4000 caractères | Limite envoyée à l'IA |
| 3 / 20 par jour | Quotas IA utilisateur / global |
| 60 s | Nettoyage des quotas `pending` |

### Les codes HTTP

| Code | Sens dans le projet |
|---|---|
| `200` | Sinistre déjà créé (renvoi idempotent) |
| `403` | Rôle, propriété ou chemin de pièce invalide |
| `409` | Conflit de statut, ou doublon de quota IA |
| `422` | Transition d'état interdite |

### Mini-glossaire

| Terme | Définition simple |
|---|---|
| RLS | La base filtre les lignes selon l'utilisateur |
| RBAC | Les droits dépendent du rôle |
| JWT | Jeton signé qui prouve l'identité |
| Idempotence | Répéter une demande ne change pas le résultat |
| Concurrence optimiste | On vérifie à l'écriture que rien n'a changé entre-temps |
| IDOR | Accéder à l'objet d'un autre en changeant son identifiant |
| BFF | Couche serveur intermédiaire entre l'application et un service |
| PII | Données personnelles identifiantes |

### Où cela a été construit

| Phase | Sujet | Thèmes |
|---|---|---|
| P0 | Installation, monorepo, premier APK | A, B |
| P1 | Authentification et RLS | C |
| P2 | Modèle de données et justificatifs | D |
| P3 | OCR | E |
| P4 | Sinistres | F |
| P5 | Carte | H |
| P6 | Hors ligne et notifications | G |
| P7 | IA | I |
| P8 | Back-office | J |
| P9 | Release, QA, pitch | L, partie 1 |
| Design | Design system | K |

---

## 5. Pièges possibles en entretien

*Cette partie est ajoutée : elle ne figure pas dans le document d'origine. Ce sont des relances probables, à vérifier dans votre code.*

| Relance possible | Réponse prudente |
|---|---|
| « La vérification des magic bytes est dans l'application : et si on appelle l'API directement ? » | Un contrôle côté client se contourne. Vérifiez s'il existe un contrôle serveur ; sinon, présentez-le comme une amélioration prévue. |
| « Une température basse protège-t-elle contre l'injection de prompt ? » | Non, elle réduit surtout la variabilité. Les balises et la consigne atténuent le risque ; la protection la plus solide est de limiter ce que la sortie peut déclencher (schéma strict, aucune décision). |
| « Une résolution DNS prouve-t-elle qu'Internet fonctionne ? » | Non : elle peut venir d'un cache. C'est un indice rapide ; l'appel réel doit toujours gérer l'échec. |
| « Les rôles s'appellent `assuré` / `administrateur` ou `assure` / `admin` ? » | Le document d'origine emploie les deux écritures. Citez les valeurs exactes de votre migration. |

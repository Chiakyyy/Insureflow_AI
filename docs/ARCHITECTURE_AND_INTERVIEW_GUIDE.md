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

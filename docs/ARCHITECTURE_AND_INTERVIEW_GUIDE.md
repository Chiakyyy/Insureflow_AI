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

# InsureFlow AI

> **Documentation technique & préparation d'entretien :** [docs/ARCHITECTURE_AND_INTERVIEW_GUIDE.md](docs/ARCHITECTURE_AND_INTERVIEW_GUIDE.md)

**InsureFlow AI** est une plateforme de démonstration de déclaration et de gestion de sinistres automobiles (*données fictives uniquement, sans valeur contractuelle*).

---

## Structure du monorepo

```text
Insureflow_AI/
├── mobile/          # Application mobile Flutter & Dart (Android APK prioritaire, compatible iOS)
├── web/             # Back-office de gestion React + TypeScript (Vite)
├── supabase/        # Migrations PostgreSQL, politiques RLS et Edge Functions
├── docs/            # Architecture technique et guide d'entretien
├── codemagic.yaml   # Pipeline CI/CD cloud pour la compilation APK Android
└── .gitignore       # Règles de sécurité (secrets, clés de signature, builds)
```

---

## Démarrage rapide (Phase P0)

> Ne jamais commiter de fichiers `.env`, `env.json`, ni de clés de signature (`*.jks`, `*.keystore`, `key.properties`).

### 1. Application mobile (`mobile/`)

1. Copier le modèle de configuration publique :
   ```bash
   cp mobile/env.example.json mobile/env.json
   ```
2. Installer les dépendances et lancer les vérifications :
   ```bash
   cd mobile
   flutter pub get
   flutter analyze
   flutter test
   ```
   Pour exécuter l'application en local, utilisez `flutter run --dart-define-from-file=env.json` ou lancez le débogueur IDE via `.vscode/launch.json`, qui lit automatiquement `mobile/env.json`.
3. Compiler l'APK Android localement ou via **Codemagic** (workflow manuel `android-dev-apk` défini dans `codemagic.yaml`).

### 2. Back-office web (`web/`)

1. Copier le modèle de configuration publique :
   ```bash
   cp web/.env.example web/.env.local
   ```
2. Installer les dépendances et démarrer le serveur de développement :
   ```bash
   cd web
   npm install
   npm run dev
   ```

### 3. Backend Supabase (`supabase/`)

Les secrets serveur (`CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_API_TOKEN`, `AI_MODEL`) sont documentés dans `supabase/.env.example` et configurés uniquement côté Supabase Edge Functions (jamais dans `mobile/` ni `web/`).

---

## Feuille de route (`P0` – `P9`)

- [x] **P0 — Installation et premier APK :** Structure monorepo, application Flutter minimale (smoke-tests caméra & GPS), shell web React + Vite, templates d'environnement, `.gitignore` et pipeline Codemagic.
- [ ] **P1 — Schéma de base de données & RLS :** Tables `profiles`, `claims`, `claim_photos`, `claim_analyses`, politiques Row-Level Security et buckets Storage.
- [ ] **P2 — Authentification & rôles :** Connexion assuré (mobile) et gestionnaire/administrateur (web).
- [ ] **P3 — Déclaration de sinistre mobile :** Formulaire guidé, capture photo, géolocalisation et envoi vers Supabase.
- [ ] **P4 — Mode hors-ligne & synchronisation :** Persistance locale SQLite et file d'attente de synchronisation.
- [ ] **P5 — OCR & pré-remplissage local :** Extraction de texte sur appareil via Google ML Kit.
- [ ] **P6 — Analyse IA serveur :** Edge Function Supabase appelant Cloudflare Workers AI.
- [ ] **P7 — Back-office gestionnaire :** Liste des sinistres, détail, carte, validation et changement de statut.
- [ ] **P8 — Notifications & suivi :** Notifications locales et mise à jour temps réel du dossier.
- [ ] **P9 — Durcissement, tests & livraison :** Tests de bout en bout, audit de sécurité RLS et build APK release.

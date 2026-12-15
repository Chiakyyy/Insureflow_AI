# InsureFlow AI

> **Application de démonstration — données fictives uniquement, sans valeur contractuelle.**  
> **Documentation technique & préparation d'entretien :** [docs/ARCHITECTURE_AND_INTERVIEW_GUIDE.md](docs/ARCHITECTURE_AND_INTERVIEW_GUIDE.md)  
> **Rapport QA & livraison :** [docs/DELIVERY_AND_QA_REPORT.md](docs/DELIVERY_AND_QA_REPORT.md)

**InsureFlow AI** est une plateforme de démonstration de déclaration et de gestion de sinistres automobiles composée d'une application mobile **Flutter** (assurés), d'un back-office web **React + TypeScript + Vite** (gestionnaires et administrateurs), d'un backend **Supabase** (PostgreSQL + RLS + Storage privé + Edge Functions Deno + Realtime) et d'une assistance IA serveur optionnelle via **Cloudflare Workers AI**.

---

## Structure du monorepo

```text
Insureflow_AI/
├── mobile/          # Application mobile Flutter & Dart (Android APK, iOS-compatible)
├── web/             # Back-office React + TypeScript + Vite (déployé sur Vercel)
├── supabase/        # Migrations 001..008, seed P9, politiques RLS et 7 Edge Functions
├── scripts/         # Audit sécurité/RLS (qa-security-audit.mjs) et générateur OCR
├── docs/            # Architecture, guide d'entretien, rapport QA et jeu de test OCR
├── codemagic.yaml   # Pipelines CI/CD cloud (debug P0 & release signée P9)
└── .gitignore       # Règles de sécurité (secrets, keystores, builds)
```

---

## Reproduction complète (sans Docker ni Android Studio)

### 1. Prérequis
- Flutter SDK (stable) & Dart
- Node.js LTS (v20+)
- Projet Supabase, compte Cloudflare Workers AI, compte Vercel, compte Codemagic

### 2. Base de données & Realtime (`supabase/`)
1. Exécuter dans l'ordre les migrations `supabase/migrations/001_auth_profiles_roles_rls.sql` jusqu'à `008_profile_email_sync.sql`.
2. Activer `supabase_realtime` sur les tables : `claims`, `claim_status_history`, `claim_document_requests`, `claim_attachments`.
3. *(Optionnel)* Exécuter `supabase/seed/demo_seed.sql` pour générer les 100 sinistres synthétiques `[BENCHMARK-P9]`, puis `supabase/seed/cleanup_benchmark_claims.sql` pour nettoyer.

### 3. Edge Functions & Secrets serveur
Configurer les secrets Supabase (`CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_API_TOKEN`, `AI_MODEL`, `ENABLE_AI_QUOTA=true`) et déployer les 7 Edge Functions :
- `submit-claim`, `add-claim-complement`, `transition-claim-status`, `assign-claim`
- `ai-structure-ocr`, `ai-reformulate-narrative`, `ai-explain-warranty`

### 4. Application mobile (`mobile/`)
1. Copier `mobile/env.example.json` vers `mobile/env.json` (ignoré par Git).
2. Vérifier et lancer :
   ```bash
   cd mobile
   flutter pub get
   flutter analyze
   flutter test
   flutter run --dart-define-from-file=env.json
   ```
3. Pour l'APK release signé : déclencher le workflow `android-release-apk` dans Codemagic (`codemagic.yaml`).

### 5. Back-office web (`web/`)
1. Copier `web/.env.example` vers `web/.env.local`.
2. Vérifier et lancer :
   ```bash
   cd web
   npm install
   npx tsc --noEmit
   npm run build
   npm run dev
   ```
3. Déploiement Vercel : définir `Root Directory: web` (le fichier `web/vercel.json` gère la réécriture SPA).

### 6. Comptes de démonstration
| E-mail | Rôle | Surface |
| --- | --- | --- |
| `assure1@demo.local` | `assure` | Application mobile |
| `assure2@demo.local` | `assure` | Application mobile |
| `gestionnaire1@demo.local` | `gestionnaire` | Back-office web |
| `gestionnaire2@demo.local` | `gestionnaire` | Back-office web |
| `admin1@demo.local` | `admin` | Back-office web |

---

## Feuille de route (`P0` – `P9`)

- [x] **P0 — Installation et premier APK**
- [x] **P1 — Authentification et isolation (RLS & Storage)**
- [x] **P2 — Véhicules, contrats manuels et justificatifs privés**
- [x] **P3 — Smart Scanner : caméra, compression et OCR local ML Kit**
- [x] **P4 — Déclaration de sinistre (6 étapes), idempotence et suivi**
- [x] **P5 — Assistance : GPS, OpenStreetMap et Haversine**
- [x] **P6 — Brouillons hors ligne (SQLite) et notifications locales**
- [x] **P7 — IA serveur optionnelle (masquage PII, garde-fous, quotas)**
- [x] **P8 — Back-office web React + TypeScript, RBAC et concurrence optimiste**
- [x] **P9 — QA, audit sécurité/RLS (`qa-security-audit.mjs`) et livraison finale**

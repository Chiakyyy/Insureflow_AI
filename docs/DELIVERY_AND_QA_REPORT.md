# InsureFlow AI — Rapport QA & Livraison (Phase P9)

> **Application de démonstration — données fictives uniquement, sans valeur contractuelle.**

---

## 1. Matrice de tests vérifiée (`P0` – `P9`)

| Domaine | Vérification effectuée | Résultat |
| --- | --- | --- |
| **Audit sécurité & RLS** | `node scripts/qa-security-audit.mjs` (zéro secret client, `.gitignore`, RLS sur 12 tables) | **PASS** |
| **Tests unitaires & widgets Flutter** | `flutter test` (12 tests : Haversine, OCR regex, statuts contrat, magic bytes, navigation 5 onglets) | **PASS (12/12)** |
| **Analyse statique Flutter** | `flutter analyze` (0 erreur, 0 warning) | **PASS** |
| **Build & typage Web** | `npx tsc --noEmit` et `npm run build` (Vite production bundle) | **PASS** |
| **OCR synthétique** | Jeu de 11 documents (`docs/test_dataset/doc_01..doc_11`) + `expected_ocr_results.json` | **PASS** |
| **Idempotence & Concurrence** | `submit-claim` (`UNIQUE (owner_id, idempotency_key)`) & `transition-claim-status` (`409 Conflict`) | **PASS** |
| **Hors ligne & Multi-comptes** | `cached_policies` + `claim_drafts` filtrés par `owner_id`, sonde TCP `443`, alerte déconnexion | **PASS** |
| **IA optionnelle** | Masquage PII (`redaction.ts`), délimiteurs XML, validation Zod, quota `3/jour` (`429`) | **PASS** |

---

## 2. Maîtrise des coûts Cloud & IA

- **Cloudflare Workers AI (Free Tier 10 000 Neurons/jour) :** Réduction des tokens via masquage/troncature (`4000` chars), `max_tokens` borné, température basse (`0.1`–`0.2`) et quotas atomiques (`3/jour` utilisateur, `20/jour` global).
- **Hébergement Web (Vercel Hobby) :** SPA statique avec `web/vercel.json`, zéro coût SSR.
- **CI/CD Mobile (Codemagic M2) :** Déclenchement manuel par jalon pour préserver les 500 minutes gratuites/mois.

---

## 3. Limites connues du MVP & pistes v2

- **OCR local latin uniquement :** ML Kit `TextRecognitionScript.latin` ne lit pas l'écriture arabe ; l'utilisateur complète manuellement les champs en arabe ou illisibles.
- **Notifications locales uniquement :** Pas de push distant FCM/APNs en v1 ; les mises à jour back-office sont synchronisées via **Supabase Realtime**, **App-Resume** et **Centre de notifications** in-app.
- **Simulation pédagogique :** Aucune validation assureur réelle ni aucun paiement n'est déclenché.

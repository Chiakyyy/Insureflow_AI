# InsureFlow AI

**Product Requirements Document & Architecture technique**  
**Assurance automobile • Application mobile Flutter et espace de gestion web**

Un parcours numérique complet, de l'enregistrement d'un contrat à la déclaration et au suivi d'un sinistre automobile. Le produit associe capture documentaire, reconnaissance de texte, géolocalisation, assistance et traitement des dossiers.

**Livraison attendue :** un APK Android installable, un espace de gestion web accessible et une démonstration complète avec des données fictives. La conception tient compte d'iOS, sans imposer une publication sur l'App Store.

> Principe directeur : un MVP simple à réaliser, sécurisé, léger et proche des pratiques métier. Chaque étape doit être vérifiée avant de passer à la suivante. Ce produit de démonstration ne délivre ni contrat réel, ni assistance réelle, ni décision d'indemnisation opposable.

### Parcours du document

| Bloc | Contenu |
|---|---|
| Comprendre le produit | Vision, métier assurance, navigation et parcours utilisateurs |
| Concevoir les fonctionnalités | Contrats, OCR, sinistres, suivi, assistance, offline, notifications, espace de gestion |
| Concevoir le système | Architecture, sécurité, API, performance, IA et coûts |
| Réaliser le produit | Installation, dépendances, étapes de développement, tests, GitHub et livraison |

---

## 01. Vision et périmètre du produit

### Problème et utilisateurs

L'assuré doit retrouver ses documents, vérifier ses garanties, transmettre les pièces d'un sinistre et connaître l'avancement de son dossier. Le gestionnaire doit contrôler les éléments reçus, demander des compléments et tracer les décisions. InsureFlow AI réunit ces deux parcours dans un système cohérent.

| Profil | Responsabilités |
|---|---|
| Assuré | Gérer ses véhicules et contrats de démonstration ; déclarer et suivre ses propres sinistres ; consulter l'assistance. |
| Gestionnaire | Examiner les dossiers qui lui sont affectés, demander des pièces, enregistrer l'expertise et faire évoluer les états autorisés. |
| Administrateur | Affecter les dossiers, gérer les habilitations et le référentiel d'assistance. Ne décide pas automatiquement de l'indemnisation. |

### Fonctionnalités obligatoires

- Authentification, profil, véhicules, contrats et échéances.
- Numérisation de carte grise et attestation d'assurance : caméra, OCR local, formulaire de vérification.
- Déclaration de sinistre matériel : pièces, photos, localisation, tiers, brouillon hors ligne.
- Suivi du dossier, demandes de pièces, historique des états, notifications locales et internes.
- Carte d'assistance et ouverture d'un itinéraire externe ; référentiel de partenaires fictifs.
- IA pour structurer les champs OCR, reformuler le récit et expliquer des garanties d'exemple.
- Espace web de gestion avec rôles, recherche, contrôle documentaire et historique.

### Hors périmètre

Souscription réelle, paiement, tarification, connexion à un assureur, signature électronique réglementaire, téléexpertise réelle, calcul automatique de responsabilité ou d'indemnité, dispatch de dépanneuse, suivi temps réel, chatbot généraliste, traitement médical, push distant et publication commerciale. Les contrats et dossiers sont des exemples, jamais des attestations officielles. Interface française ; prise en charge des caractères arabes en saisie manuelle.

---

## 02. Référentiel métier : assurance automobile

Les pratiques publiques de Wafa Assurance, Allianz Maroc et AtlantaSanad inspirent le produit : déclaration, justificatifs, contrôle des garanties, intervention éventuelle d'un expert et suivi. Les étapes internes ci-dessous constituent une modélisation de démonstration ; elles ne prétendent pas reproduire le SI d'une compagnie.

| Notion | Signification dans le produit |
|---|---|
| Police / contrat | Référence du contrat, véhicule couvert, dates et garanties déclarées. |
| Garantie | Risque couvert selon les conditions : RC, dommages, bris de glace, vol, assistance, selon le contrat fictif. |
| Franchise | Part éventuelle restant à charge ; affichée à titre informatif si renseignée. |
| Sinistre | Événement déclaré avec circonstances, pièces et identifiant de dossier. |
| Constat / PV | Justificatif des circonstances, distinct de la déclaration numérique. |
| Expertise | Évaluation humaine des dommages ; date, observations et rapport éventuel. |
| Instruction | Contrôle administratif, compléments, vérification des garanties et décision humaine. |

### Règles de métier à respecter

- Le constat amiable signé ou le PV, les documents du véhicule et les justificatifs sont des pièces courantes. La liste exacte dépend de l'événement et du contrat.
- En cas de blessure ou de danger, afficher une consigne de mise en sécurité et de contact des autorités/services de secours appropriés ; ne pas retarder ces démarches pour remplir le formulaire. Le traitement corporel est hors MVP.
- Afficher une invitation à contacter rapidement son assureur et à vérifier ses délais contractuels. Ne pas transformer un délai générique en décision automatique de recevabilité.
- Aucun contrat saisi par l'assuré n'est réputé vérifié. Aucune garantie n'est confirmée par l'IA. Aucune réparation n'est autorisée par l'application.
- Les exemples de délais, garanties et documents sont configurables et doivent être validés avant tout usage réel.

Sources métier : [Wafa Assurance - Auto/Moto](https://www.wafaassurance.ma/fr/particuliers/produits/assurance-auto-moto), [Allianz Maroc - Sinistre automobile](https://allianz.ma/fr_MA/professionels/services/demarches-en-cas-de-sinistre/sinistre-automobile.html), [AtlantaSanad - FAQ](https://www.atlantasanad.ma/faqs).

---

## 03. Navigation et parcours principal

Le mobile possède cinq entrées : Accueil, Contrats, Sinistres, Assistance et Profil. La caméra s'ouvre depuis l'ajout d'un document ou d'une pièce. L'accès à un espace privé nécessite une session valide.

```mermaid
flowchart TD
  A[Ouverture] --> B[Connexion / Inscription]
  B --> C[Accueil]
  C --> D[Contrats et véhicules]
  C --> E[Sinistres]
  C --> F[Assistance]
  C --> G[Profil]
  D --> H[Scanner / vérifier]
  E --> I[Déclarer / joindre pièces]
  I --> J[Confirmation et suivi]
  J --> K[Espace de gestion web]
  K --> L[Contrôle / compléments / décision]
  L --> J
```

| Écran | Action principale et résultat |
|---|---|
| Connexion | Saisir les identifiants ; erreurs explicites ; récupération du compte. |
| Accueil | Voir contrats proches de l'échéance, dossiers actifs, raccourci déclaration. |
| Contrats | Consulter et ajouter un contrat associé à un véhicule ; afficher les pièces. |
| Sinistres | Liste filtrée et détail avec état, historique, documents manquants. |
| Assistance | Carte et liste des services fictifs, filtres, localisation et itinéraire. |
| Profil | Identité minimale, préférences, confidentialité, déconnexion et suppression. |

Chaque écran prévoit un état vide, un chargement, une erreur réessayable et un état sans réseau. Ne jamais afficher le tableau de bord d'un autre utilisateur pendant le chargement de la session.

---

## 04. Authentification, véhicules et contrats

### Authentification et profil

- Inscription par e-mail et mot de passe, confirmation e-mail, connexion, déconnexion, réinitialisation ; liens de retour vers l'application ou page de confirmation approuvée.
- Profil : nom affiché, téléphone facultatif, langue ; collecte minimale, aucune CIN obligatoire.
- Création d'un compte assuré uniquement depuis l'interface publique. Gestionnaire et administrateur provisionnés par une procédure privée, jamais par auto-inscription avec choix du rôle.
- Session restaurée via stockage sécurisé ; si expirée, reconnecter sans afficher les données d'un autre compte. Tester aussi le fonctionnement des liens sur APK.

### Véhicules et contrats

| Objet | Informations fonctionnelles (sans schéma physique) |
|---|---|
| Véhicule | Immatriculation, marque, modèle, année facultative, VIN facultatif ; saisie manuelle ou OCR. |
| Contrat | Compagnie, référence police, véhicule, début et fin, garanties et franchise facultatives ; justificatif privé. |
| Documents | Type, fichier, date d'ajout, état à vérifier / vérifié / à remplacer. |

- Ajouter, consulter, modifier les données non vérifiées et archiver un contrat. Une pièce remplacée reste traçable si elle est liée à un dossier soumis.
- Vérifier l'ordre des dates ; afficher « en cours », « expire bientôt » (30 jours, réglable) ou « expiré » selon les dates, sans prétendre confirmer la couverture réelle.
- Préserver le lien entre véhicule, contrat et sinistre. Interdire une suppression qui détruirait une preuve d'un dossier soumis ; gérer une demande de suppression par procédure dédiée.
- Le détail d'un contrat présente les garanties déclarées, le justificatif, la date d'échéance et l'action Déclarer un sinistre.

**Acceptation :** deux comptes de test distincts ne peuvent pas lire ou modifier leurs objets respectifs ; un contrat expiré affiche l'avertissement approprié ; une date de fin antérieure au début est refusée ; un document absent n'est jamais présenté comme vérifié.

---

## 05. Smart Scanner : caméra et OCR

Objectif : éviter la ressaisie, sans faire confiance aveuglément au résultat. La capture de carte grise et d'attestation doit fonctionner sur Android réel avant d'étendre le scanner.

```mermaid
flowchart TD
  A[Type de document] --> B[Caméra ou galerie]
  B --> C[Rotation / compression / contrôle visuel]
  C --> D[OCR ML Kit sur téléphone]
  D --> E[Extraction de champs]
  E --> F[Formulaire modifiable]
  F --> G{Utilisateur confirme ?}
  G -- Non --> B
  G -- Oui --> H[Enregistrement privé]
```

### Étapes de réalisation

1. Créer un formulaire de saisie manuelle opérationnel, puis ajouter l'import galerie et la caméra avec autorisation demandée au moment de l'action.
2. Afficher la prévisualisation, la rotation et la reprise de photo ; limiter la taille et conserver la lisibilité. Utiliser une copie compressée pour l'OCR ; ne pas altérer l'original de preuve.
3. Intégrer le plugin Flutter ML Kit et tester le texte brut sur plusieurs images fictives. Le modèle latin reconnaît le français, mais pas l'écriture arabe native. Les champs arabes/non lus restent modifiables à la main.
4. Extraire d'abord les références et dates par règles simples. Option IA : structurer uniquement le texte utile expurgé, avec consentement, jamais la photo complète par défaut.
5. Afficher le document à côté des champs à confirmer : immatriculation, marque, modèle, VIN ; ou compagnie, police et dates. Champs absents = « à compléter », jamais une invention.
6. Enregistrer seulement après validation ; supprimer les copies temporaires inutiles. Le fichier reste privé et lié à son propriétaire.

**Acceptation :** 10 documents fictifs (nets, inclinés, flous, français/arabe), résultat comparé aux champs attendus, correction manuelle possible dans tous les cas. Un refus de caméra permet l'import ou la saisie ; une panne OCR ne bloque pas la création du contrat.

---

## 06. Déclaration de sinistre : formulaire métier

Créer un assistant multi-écrans avec bouton précédent, progression, sauvegarde et récapitulatif. Le parcours couvre les dommages matériels et le bris de glace. Le vol et les dommages corporels orientent vers les démarches appropriées et restent hors traitement complet du MVP.

| Étape | Champs et actions |
|---|---|
| 1. Contrat | Choisir véhicule et police, afficher validité apparente et informations déclarées. |
| 2. Événement | Type, date/heure, adresse ou lieu, conducteur (assuré ou autre), véhicule roulant ou immobilisé. |
| 3. Circonstances | Récit, tiers identifié ou non, coordonnées minimales si nécessaires, témoins facultatifs, constat/PV disponible ou non. |
| 4. Pièces | Constat signé ou PV si applicable, carte grise, attestation, permis si nécessaire ; photos des dommages ; pièces manquantes signalées. |
| 5. Vérification | Résumé des faits, pièces, alertes de complétude ; proposition de reformulation IA facultative. |
| 6. Transmission | Confirmation explicite, envoi idempotent, référence et horodatage serveur, accusé de réception interne. |

### Comportements essentiels

- Une déclaration future est refusée ; un événement hors dates du contrat est signalé au gestionnaire sans décision automatique. Indiquer les champs obligatoires et les pièces à compléter.
- L'application accepte un dossier initial incomplet si les champs essentiels sont présents ; la liste des pièces manquantes reste visible. Cette soumission interne ne vaut pas déclaration auprès d'un assureur réel.
- Les photos sont ajoutées une par une avec prévisualisation, progression, reprise et suppression avant soumission. Les originaux de preuve reçus sont conservés sans modification silencieuse.
- Une fois envoyé, le récit initial n'est plus modifiable ; les corrections et pièces complémentaires sont des ajouts horodatés. Pas de suppression silencieuse.
- Le mode avion permet de conserver une ébauche ; seul un accusé serveur confirme le dépôt. Un double clic ou une reprise réseau ne doit pas créer deux dossiers.

**Acceptation :** déclarer un cas complet et un cas incomplet, interrompre l'envoi, le reprendre et retrouver un seul dossier doté d'une référence stable. Tester également un refus de localisation et de permission caméra.

---

## 07. Cycle de vie du dossier et suivi

Les transitions sont contrôlées côté serveur. Le statut affiché provient du dossier enregistré et non d'une valeur choisie sur le téléphone. Chaque transition conserve auteur, date, ancien état, nouvel état et motif.

```mermaid
flowchart TD
  A[Brouillon] --> B[Déclaré]
  B --> C[En cours de vérification]
  C --> D[Pièces complémentaires]
  D --> C
  C --> E[Expertise]
  E --> F[Décision en cours]
  C --> F
  F --> G[Accepté - simulation]
  F --> H[Refusé - simulation]
  G --> I[Clôturé]
  H --> I
```

| État / opération | Responsable et résultat |
|---|---|
| Brouillon → Déclaré | Assuré ; référence serveur, données essentielles validées. |
| Déclaré → Vérification | Gestionnaire affecté ; prise en charge horodatée. |
| Vérification ↔ Compléments | Gestionnaire demande des pièces ; assuré ajoute les justificatifs ; retour à vérification après réception. |
| Vérification → Expertise | Gestionnaire ; rendez-vous, expert fictif, observations et rapport éventuel. |
| Vérification / Expertise → Décision | Gestionnaire ; contrôle humain, note de décision. |
| Décision → Accepté / Refusé | Gestionnaire autorisé ; motif obligatoire, résultat explicitement simulé. |
| Accepté / Refusé → Clôturé | Gestionnaire ; résumé final, historique conservé. |

L'assuré voit une chronologie lisible, les demandes en attente et l'état actuel. Les notes internes du gestionnaire ne sont pas exposées. Une demande de pièce contient un type, un commentaire visible et un état traité/non traité. Ne pas implémenter de paiement ni de calcul d'indemnité. Le système peut afficher une estimation manuelle fictive, distincte de toute somme due (optionnel).

**Acceptation :** rejeter tout changement d'état non autorisé, même via un appel API direct ; deux mises à jour simultanées ne doivent pas écraser silencieusement l'historique.

---

## 08. Assistance : GPS et carte interactive

Objectif : afficher les services d'assistance autour de l'assuré à partir d'un petit référentiel de démonstration, sans acheter un service de recherche de commerces.

```mermaid
flowchart TD
  A[Ouvrir Assistance] --> B[Permission GPS au premier plan]
  B --> C[Position ou point choisi]
  C --> D[Référentiel de services Supabase]
  D --> E[Carte + liste triée]
  E --> F[Fiche service]
  F --> G[Itinéraire dans Maps]
```

### Réalisation pas à pas

- Intégrer `geolocator` et tester l'autorisation, la position et la précision sur le téléphone. Pas de suivi en arrière-plan. Si refus ou GPS indisponible, choix manuel d'une ville ou d'un point de carte.
- Ajouter `flutter_map` et `latlong2`. Afficher les marqueurs et l'attribution OpenStreetMap ; respecter la politique du fournisseur de tuiles, sans téléchargement massif ni préchargement hors ligne.
- Créer 12 à 20 services fictifs (garage, agence, dépannage) à partir de coordonnées de démonstration ; montrer clairement leur caractère fictif. Ne pas inventer de numéro d'urgence ou d'entreprise réelle.
- Filtrer par type et calculer la distance à vol d'oiseau (Haversine) en kilomètres. Ne pas annoncer un temps d'arrivée ou une distance routière inventés.
- Ouvrir un itinéraire externe via `url_launcher` et Maps URLs, sans clé API de routage. L'action d'appel n'est activée que pour un numéro vérifié et autorisé ; le MVP ne réserve aucune intervention.
- En cas de panne de carte ou de réseau, afficher la liste et le dernier référentiel disponible sans promettre une carte hors ligne.

**Acceptation :** marqueurs cliquables, filtre correct, tri testé avec coordonnées connues, GPS refusé sans blocage, attribution visible, ouverture d'itinéraire externe. L'envoi de localisation dans un dossier nécessite une confirmation explicite.

---

## 09. Brouillons hors ligne et notifications

### Offline : un périmètre simple

Le MVP ne synchronise pas toutes les données en temps réel. Seuls les brouillons locaux de déclaration et leurs pièces en attente sont utilisables hors connexion. Un brouillon peut être relu et modifié ; l'envoi est déclenché par l'utilisateur dès que le réseau revient.

```mermaid
flowchart TD
  A[Saisie de déclaration] --> B[Brouillon local privé]
  B --> C{Connexion disponible ?}
  C -- Non --> D[Conserver / modifier]
  D --> B
  C -- Oui --> E[Envoi explicite des pièces]
  E --> F[Validation serveur et idempotence]
  F --> G[Accusé reçu / purge locale]
  F -- Échec --> B
```

- Utiliser `sqflite` pour les métadonnées locales et `path_provider` pour les fichiers dans l'espace privé de l'application ; éviter les données personnelles dans les journaux et sauvegardes non maîtrisées. Pour le MVP, données fictives uniquement ; avant données réelles, stockage chiffré et politique de sauvegarde mobile validés.
- Isoler les brouillons par compte, supprimer les temporaires à la déconnexion selon confirmation et avertir si un brouillon non envoyé risque d'être perdu. Ne jamais partager un cache entre comptes.
- Conserver une clé d'idempotence stable ; afficher « non envoyé », « envoi », « échec » ou « transmis ». Une détection de réseau ne garantit pas un accès Internet : gérer les erreurs effectives.
- `flutter_local_notifications` : rappel local d'échéance (30 et 7 jours, configurable). Replanifier si date modifiée ; annuler si contrat archivé ; respecter permissions et fuseau horaire. Les rappels restent indicatifs.
- Centre de notifications interne : changement d'état et demande de pièces ; lecture au retour dans l'application. Pas de push distant FCM/APNs obligatoire ; aucun rappel ne doit promettre une livraison garantie.

**Acceptation :** brouillon retrouvé après fermeture et mode avion, reprise sans doublon, changement de compte sans fuite, rappel local testé sur Android réel et demande de pièces visible après rafraîchissement.

---

## 10. Espace de gestion web

Une application React + TypeScript (Vite) distincte du mobile, hébergée sur Vercel pour la démonstration personnelle. Elle utilise la même authentification et les mêmes règles d'accès que le backend. Aucun rôle n'est accordé par le navigateur.

| Page | Contenu et actions |
|---|---|
| Connexion | Authentification ; accès refusé à tout compte assuré. |
| Tableau de bord | Dossiers reçus, en vérification, en attente de pièces, en expertise et clôturés ; compteurs filtrés selon périmètre. |
| Liste dossiers | Recherche par référence, état, dates, pagination ; affectation par administrateur. |
| Détail dossier | Contrat, récit initial, pièces privées, carte du lieu si renseigné, historique, notes internes. |
| Contrôle pièces | Marquer à vérifier / conforme au dossier / à remplacer ; demander un complément avec motif. |
| Expertise | Saisir une date, un intervenant fictif, des observations et joindre un rapport. |
| Décision | Changer l'état via une action protégée avec motif et contrôle de transition. |
| Référentiel assistance | Administrateur : créer, corriger, désactiver les services de démonstration. |

### Règles d'accès

L'assuré ne peut jamais accéder au back-office. Le gestionnaire voit seulement les dossiers affectés et les pièces nécessaires. L'administrateur affecte les dossiers et gère les accès ; une habilitation explicite est requise pour toute instruction de dossier. Les rôles sont définis côté serveur et les opérations sensibles sont journalisées.

**Acceptation :** tester un assuré, deux gestionnaires et un administrateur fictifs. Un gestionnaire non affecté ne peut ni lire les documents ni modifier un dossier. Les décisions concurrentes produisent un conflit explicite et un rafraîchissement. Les notes internes restent invisibles sur le mobile.

---

## 11. Architecture technique du système

Architecture modulaire, services gérés et deux interfaces. Les opérations CRUD simples utilisent Supabase avec RLS ; les actions métier sensibles passent par Edge Functions. Le serveur est l'autorité pour les rôles, transitions et quotas.

```mermaid
flowchart TD
  A[Flutter / Dart - Mobile] --> C[Supabase API et Auth]
  B[React / TypeScript - Web] --> C
  A --> L[ML Kit / GPS / SQLite]
  C --> D[PostgreSQL + RLS]
  C --> E[Storage privé]
  C --> F[Edge Functions / TypeScript Deno]
  F --> D
  F --> E
  F --> G[Cloudflare Workers AI]
  A --> H[Carte et Maps URLs]
```

| Couche | Responsabilité |
|---|---|
| Mobile | Flutter, navigation, formulaires, état, capture, OCR, GPS, brouillons, rappels. |
| Web | React/Vite, listes, consultation, actions de gestion autorisées. |
| Backend | Supabase Auth, API gérée, Edge Functions TypeScript/Deno, validations et règles métier. |
| Données | PostgreSQL, contraintes, index, RLS, historique ; Storage privé pour les fichiers. |
| Services externes | Workers AI pour les tâches textuelles ; tuiles cartographiques et ouverture d'itinéraire. |

### Organisation recommandée

Un dépôt GitHub avec espaces `mobile`, `web`, `supabase` et `docs`. Dans le mobile, modules par fonctionnalité ; séparation écrans, logique d'état, modèles, services et accès aux données. Dans le backend, fonctions ciblées et helpers partagés. Pas de microservices, Redis, Kubernetes, Next.js ou serveur dédié. L'équilibrage des requêtes est géré par les plateformes ; un load balancer dédié n'est pas nécessaire. Aucun schéma physique de base imposé ici : les relations, contraintes et politiques devront être documentées dans le projet.

---

## 12. Contrats API et règles de données

Les opérations sont décrites fonctionnellement, sans imposer de code. Toute fonction sensible valide la session, le rôle et le périmètre du dossier ; elle ne fait jamais confiance aux identifiants de propriétaire transmis par le client.

| Action serveur | Entrée minimale | Résultat attendu |
|---|---|---|
| Soumettre dossier | Contrat, faits, références des pièces, clé d'idempotence | Référence, état Déclaré et date serveur ; retour identique si déjà soumis. |
| Ajouter complément | Dossier, demande, pièce | Pièce liée, état de demande mis à jour ; historique. |
| Affecter dossier | Dossier et gestionnaire habilité | Affectation auditée ; admin seul. |
| Changer état | Dossier, état attendu, état cible, motif | Transition atomique et historique ; rejet si invalide ou obsolète. |
| Analyser texte OCR | Type, texte minimal expurgé | Champs structurés, valeurs absentes explicites. |
| Reformuler récit | Faits minimaux anonymisés | Brouillon de rapport, jamais soumis automatiquement. |
| Expliquer garanties | Extrait fictif, langue | Résumé et citations d'extrait ; limites explicites. |

### Contrôles et performance

- Utiliser des contraintes de cohérence et clés étrangères ; les écritures liées à un changement d'état et son historique sont atomiques. L'identifiant de soumission est unique par compte. Aucun fichier orphelin ne doit rester indéfiniment.
- Indexer les colonnes de filtrage et de jointure utiles : propriétaire, gestionnaire affecté, statut, date de création, référence ; index composés selon les requêtes, pas systématiquement. Vérifier les plans d'exécution sur données fictives.
- Pagination par défaut 20 dossiers ; limiter à 50. Filtrage côté serveur. Charger les images à la demande, compression pour l'aperçu. Cache court pour référentiel non sensible ; invalider après modification ; pas de cache partagé des documents privés.
- Réponses d'erreur cohérentes : non authentifié (401), interdit (403), données invalides (400/422), conflit (409), limite atteinte (429), indisponibilité (503). Ne pas exposer les détails internes au client.

---

## 13. Sécurité, confidentialité et fiabilité

| Contrôle | Exigence obligatoire |
|---|---|
| Auth / JWT | Supabase Auth gère le hachage des mots de passe et les sessions. Vérifier signature, expiration et identité via mécanismes officiels ; stockage sécurisé de session. |
| RBAC / RLS | Politiques sur chaque table exposée et Storage ; rôles et affectations vérifiés côté serveur. Refus par défaut. Aucun rôle modifiable par l'assuré. |
| Fichiers | Buckets privés ; accès limité au propriétaire et gestionnaire autorisé ; URL signée courte. Vérifier type réel, taille et appartenance ; interdire exécutables. |
| Secrets | Clés privilégiées et jetons IA uniquement dans les secrets serveur. Les clés publiques Supabase ne remplacent jamais les RLS. |
| Rate limit | Compteurs atomiques côté serveur pour IA, soumission et opérations sensibles ; limites Auth gérées par la plateforme. Retour 429, pas de boucle de retry. |
| Transport / audit | HTTPS ; historique des actions métier et changements de droits ; logs structurés sans documents, tokens, noms, coordonnées précises ni texte OCR. |
| Résilience | Timeouts, reprises bornées, identifiants d'idempotence, gestion des conflits ; export de démonstration et test de restauration documentés. |

### Données sensibles et assurance

- Utiliser exclusivement identités, contrats, photos et dossiers synthétiques pour les tests, le dépôt et la démonstration. Pas de photos de vrais accidents, de vrais permis ou de documents de tiers.
- Avant un usage réel : analyse des finalités et durées de conservation, chiffrement local adapté, protection des preuves, contrôle des sous-traitants, conformité CNDP et transferts internationaux, procédures d'accès/suppression et réponse aux incidents. Le consentement seul ne règle pas toutes les obligations.
- Prévoir suppression du compte et de ses brouillons/fichiers autorisés ; les dossiers soumis nécessitent une procédure de conservation et d'effacement validée, plutôt qu'une destruction automatique de preuve. Pour la démo, purge contrôlée des données fictives.

Référence : [CNDP - Formalités relatives à la loi 09-08](https://www.cndp.ma/formalites/). Ce document ne constitue pas une validation juridique ou un audit de sécurité.

---

## 14. IA : fonctions, limites et budget

L'IA enrichit le parcours mais ne bloque aucune action métier. Le traitement OCR latin reste local. Le fournisseur LLM est appelé uniquement par une Edge Function, avec modèle configurable, sorties contrôlées et quotas.

```mermaid
flowchart TD
  A[Demande IA facultative] --> B[Auth / droits / quota]
  B --> C[Minimisation des données]
  C --> D[Cloudflare Workers AI]
  D --> E[Validation de la réponse]
  E --> F[Proposition modifiable]
  F --> G[Validation humaine]
```

| Fonction | Comportement et contrôle |
|---|---|
| Extraction OCR | Règles déterministes d'abord ; IA facultative pour mise en forme ; champs non lus restent vides, contrôle humain obligatoire. |
| Rapport de sinistre | Reformulation fidèle aux faits ; ne jamais inventer de témoin, responsabilité, blessure, date ou montant ; comparaison avec récit initial. |
| Explication contrat | Extraits textuels de contrats fictifs ; résumé simple des garanties, exclusions et franchise si présentes ; référence à l'extrait ; jamais confirmation de couverture. |
| Checklist | Liste déterministe par type de sinistre ; l'IA peut expliquer la liste mais ne rend aucune pièce juridiquement obligatoire. |

### Paramètres initiaux proposés

- Modèle texte Workers AI disponible dans le quota choisi ; tester français, anglais et texte arabe si nécessaire. Fixer un modèle après comparaison sur 10 cas synthétiques, pas sur le seul prix. Limiter l'entrée à 2 000 mots, sortie à 600 tokens et 3 requêtes IA par compte/jour ; plafond global initial 20 requêtes/jour, ajusté au coût mesuré et au budget restant.
- Réserver le quota avant appel ; décompter les tentatives selon consommation ; refuser si plafond atteint. Timeout initial 20 s, pas de retry automatique coûteux. Sortie structurée validée ; texte issu des documents traité comme données non fiables, jamais comme instruction système.
- Si IA indisponible, saisie et rapports manuels restent possibles. Aucun appel LLM sur chaque frappe. Pas de RAG, de fine-tuning ni de modèle de détection des dommages requis.

**Acceptation :** cas manquants, injection dans le texte, hallucination, quota atteint et panne provider ; aucune invention ni décision automatique affichée comme vérité.

---

## 15. Installation et environnement de développement

### Préparation du poste (chemin minimal)

| Outil | Action et vérification |
|---|---|
| Antigravity | Installer l'IDE ; ouvrir le dépôt ; vérifier le panneau Extensions. |
| Git + GitHub | Installer Git, ouvrir un compte et créer un dépôt privé ; vérifier accès et premier commit. |
| Flutter SDK stable | Installer avec le guide officiel ou l'extension Flutter ; ajouter au PATH ; vérifier que Flutter et Dart sont disponibles. Dart est fourni avec Flutter. |
| Node.js LTS | Installer pour l'espace React/Vite et les outils Supabase ; vérifier disponibilité. |
| Chrome | Tester l'espace web, et les écrans Flutter web compatibles. |
| Téléphone Android | Prévoir un appareil réel ; autoriser l'installation de l'APK provenant du projet ; tester permissions et fonctions natives. |
| Codemagic | Créer compte individuel, relier GitHub, sélectionner workflow Flutter sur macOS M2, produire un APK test. |
| Supabase / Cloudflare / Vercel | Créer les projets de démonstration ; vérifier les tableaux de bord et plafonds avant connexion. |

### Extensions IDE

Installer Dart (Dart-Code.dart-code), Flutter (Dart-Code.flutter), ESLint et Prettier pour le web, Deno pour les Edge Functions (activé seulement dans leur dossier). Le support TypeScript est intégré aux éditeurs compatibles. GitLens est facultatif. Vérifier la disponibilité des extensions dans Antigravity ; ne pas multiplier les extensions.

### Important : Flutter n'est pas Expo

Pas de Docker, Android Studio ni émulateur requis dans le chemin retenu. Les écrans simples se testent sur Chrome ; les plugins natifs OCR, caméra, GPS, SQLite et notifications se valident sur un APK construit dans le cloud. Sans SDK Android local, pas de hot reload Android local. Si les itérations cloud deviennent trop lentes, SDK Android en ligne de commande + JDK et appareil USB constituent une option, pas un prérequis. Flutter web n'est pas une preuve du fonctionnement natif.

---

## 16. Dépendances et outils de travail

Installer progressivement depuis pub.dev ou npm, vérifier la compatibilité avec Flutter stable, Android/iOS et les licences. Conserver les fichiers de verrouillage. Ne pas installer plusieurs bibliothèques concurrentes pour le même besoin.

| Bibliothèque Flutter | Rôle et moment d'ajout |
|---|---|
| `supabase_flutter` | Auth, données et Storage ; fondations. |
| `flutter_riverpod`, `go_router` | État et navigation ; fondations. |
| `flutter_secure_storage` | Adaptateur de persistance sécurisée des sessions ; auth. |
| `camera`, `image_picker` | Capture et galerie ; scanner. |
| `image` ou `flutter_image_compress` | Rotation/compression ; choisir une seule approche. |
| `google_mlkit_text_recognition` | OCR latin natif ; vérifier les prérequis des plateformes. |
| `file_picker` | Import de pièces PDF ou images. |
| `geolocator`, `flutter_map`, `latlong2`, `url_launcher` | Position, carte, distance et itinéraire ; assistance. |
| `sqflite`, `path_provider` | Brouillons et fichiers temporaires privés ; offline. |
| `flutter_local_notifications`, `timezone` | Rappels locaux ; tester permissions et fuseau. |
| `flutter_test`, `integration_test` | Tests unitaires, widgets et parcours. |

Web : React, TypeScript, Vite, `@supabase/supabase-js`, React Router ; formulaires simples, CSS léger. Ajouter Zod si utile pour valider les entrées ; pas de framework d'interface lourd obligatoire. Backend : TypeScript/Deno sur Supabase Edge Functions ; Supabase CLI pour migrations et déploiements distants, sans stack Docker locale. Les tests de fonctions utilisent mocks et projet distant de démonstration.

### Ressources de développement facultatives

- [Dart/Flutter MCP et intégration officielle Antigravity](https://docs.flutter.dev/ai/get-started) : analyse, tests et documentation Flutter.
- [Supabase MCP](https://supabase.com/docs/guides/ai-tools/mcp) : inspection du projet de démo en lecture seule, périmètre limité ; validation manuelle des modifications. Aucun accès aux données réelles, aucun secret partagé.
- [GitHub MCP](https://github.com/github/github-mcp-server) : consultation du dépôt et des issues si utile ; permissions minimales. Les MCP ne sont pas des dépendances de l'application.

---

## 17. Configuration, Git et budget de démonstration

### Variables et environnements

| Emplacement | Valeurs attendues | Règle |
|---|---|---|
| Flutter / build | URL Supabase, clé publishable | Configuration publique (peut être extraite de l'APK). Utiliser les paramètres de build, jamais de secret. |
| React/Vite | VITE_SUPABASE_URL, VITE_SUPABASE_PUBLISHABLE_KEY | Publique dans le navigateur ; RLS obligatoire. |
| Edge Functions | CLOUDFLARE_ACCOUNT_ID, CLOUDFLARE_API_TOKEN, AI_MODEL | Jeton secret côté serveur ; modèle et compte configurables. |
| CI / signature | Identifiants de signature, accès limité si nécessaire | Coffre de secrets du service de build ; jamais dans Git. |

Créer un fichier d'exemple de configuration sans valeur réelle ; ignorer les fichiers locaux de secrets, clés et keystores ; vérifier l'historique avant chaque push. Utiliser un seul projet Supabase dédié à la démonstration au départ, jamais un projet avec données réelles ; séparer les comptes de test. Les migrations et politiques sont conservées dans Git et appliquées après revue. Tester les retours d'authentification avec URL et deep links approuvés.

### Budget : cible de zéro dépense pour la démo personnelle

| Service | Limite ou stratégie |
|---|---|
| Supabase | Plan Free : 1 Go de Storage et 500 000 appels Edge Functions inclus selon la grille consultée. Budget de données applicatif : 250 Mo, 5 pièces initiales max de 5 Mo par dossier, 20 dossiers de démo ; surveiller stockage et egress. |
| Cloudflare Workers AI | 10 000 neurons/jour gratuits selon la grille ; modèles éligibles à vérifier. Bloquer avant dépassement, contrôler la consommation et ne pas activer de plan payant. |
| OCR / carte | OCR local ; tuiles OSM à faible trafic selon politique d'usage, itinéraire Maps URLs sans clé. Aucun SLA garanti. |
| Codemagic | Compte individuel : 500 minutes macOS M2/mois incluses ; pas de facturation activée ; builds à chaque jalon, non à chaque commit. |
| Vercel | Hobby pour démonstration personnelle non commerciale uniquement ; vérifier quotas. |

Les offres peuvent changer. Vérifier les tableaux de bord avant déploiement. Pas de promesse de gratuité pour une utilisation commerciale ou un trafic réel ; iOS signé peut nécessiter un abonnement Apple.

---

## 18. Roadmap : fondations et domaine métier

Aucune durée imposée. Chaque phase se termine par un résultat observable. En cas de difficulté, réduire la fonctionnalité optionnelle, jamais les contrôles d'accès, et ne pas développer la phase suivante sur une fondation non testée.

### P0 — Installation et premier APK

- [ ] Installer les outils, créer dépôt et projets, définir la structure mobile/web/backend/docs et la configuration publique.
- [ ] Créer l'application Flutter minimale et une page React ; exécuter analyse et tests de base.
- [ ] Relier Codemagic à GitHub, générer un APK de test et l'installer sur téléphone réel. Vérifier caméra et GPS par une petite preuve de fonctionnement sans données réelles.
- [ ] Vérifier que Git n'inclut aucun secret, préparer README et liste des tâches.

**Validation :** APK installé, écran d'accueil visible, environnement reproductible et premier commit documenté.

### P1 — Authentification et isolation

- [ ] Configurer Supabase Auth, confirmation, connexion, déconnexion, récupération et session sécurisée.
- [ ] Créer les comptes de test et rôles, définir les accès par propriétaire/affectation ; écrire les politiques RLS et Storage avant de créer des écrans privés.
- [ ] Vérifier le rejet d'une requête sans session et d'un accès à un autre compte.

**Validation :** deux assurés isolés, gestionnaire distinct, refus d'accès direct prouvé.

### P2 — Véhicules et contrats manuels

- [ ] Créer les écrans liste/détail/ajout, lier véhicule et contrat, valider les dates et états d'échéance.
- [ ] Ajouter import privé et prévisualisation ; archiver plutôt que supprimer les objets référencés.
- [ ] Tester données invalides, absence de fichier, pagination et politiques d'accès.

**Validation :** un contrat fictif complet créé sans OCR, visible seulement par le propriétaire autorisé.

---

## 19. Roadmap : fonctionnalités natives et sinistres

### P3 — Caméra et OCR

- [ ] Ajouter caméra, galerie, aperçu, rotation/compression et permissions ; intégrer OCR latin sur Android réel.
- [ ] Comparer texte et champs sur 10 documents fictifs ; prévoir saisie manuelle pour caractères arabes et images illisibles.
- [ ] Valider les champs avant enregistrement ; vérifier fichiers privés et purge temporaire.

**Validation :** scan → texte → formulaire → correction → contrat enregistré, sur APK.

### P4 — Déclaration et suivi

- [ ] Construire le formulaire à étapes, pièces, récapitulatif et transmission idempotente.
- [ ] Ajouter les états du dossier, historique et demandes de complément ; tester règles côté serveur avant interface gestionnaire complète.
- [ ] Tester les erreurs réseau, double soumission et pièce manquante.

**Validation :** un dossier reçoit une référence unique ; une transition interdite est rejetée.

### P5 — GPS et assistance

- [ ] Tester permissions et position ; constituer un référentiel fictif ; intégrer carte, filtres et distance.
- [ ] Ajouter itinéraire externe et choix manuel de lieu ; afficher attribution et état de panne.

**Validation :** localisation réelle et manuelle, carte consultable, liste filtrée et ouverture de Maps.

### P6 — Hors ligne et notifications

- [ ] Ajouter sauvegarde privée du brouillon et pièces en attente ; restaurer après fermeture.
- [ ] Envoi explicite, réessai sans doublon et nettoyage après accusé.
- [ ] Rappels locaux et centre de notifications interne ; tester permission refusée et changement de compte.

**Validation :** scénario mode avion puis reconnexion réussi, rappel testé sur téléphone.

---

## 20. Roadmap : IA, gestion et livraison

### P7 — IA facultative mais intégrée au produit

- [ ] Mettre en place le fournisseur LLM et secrets serveur ; vérifier quotas atomiques, minimisation et refus des requêtes non autorisées.
- [ ] Ajouter extraction structurée, reformulation de récit et explication d'extraits fictifs ; valider sorties et garder édition manuelle.
- [ ] Tester les cas incomplets, texte hostile, hallucination, dépassement de quota et indisponibilité.

**Validation :** chaque fonction a un résultat vérifiable ; le produit reste utilisable sans IA.

### P8 — Back-office

- [ ] Créer interface React/Vite, connexion protégée, liste et détail paginés ; droits vérifiés par RLS et fonctions.
- [ ] Ajouter affectation, contrôle documentaire, compléments, expertise et décision simulée ; actualiser le suivi mobile.
- [ ] Tester accès direct interdit, dossiers non affectés et concurrence des transitions.

**Validation :** parcours assuré → gestionnaire → complément → décision simulée → suivi visible.

### P9 — Qualité et livraison

- [ ] Exécuter tests de sécurité, fonctionnels, natifs et performance ; corriger les défauts bloquants.
- [ ] Vérifier quotas, logs expurgés, sauvegarde/export et restauration de données fictives.
- [ ] Déployer les fonctions Supabase, l'espace web Vercel, générer APK signé de démonstration et tester installation propre.
- [ ] Finaliser README, architecture, captures, démonstration et compte rendu des tests.

**Validation :** APK installable, web accessible, scénario complet reproductible, aucun défaut critique connu et limites documentées.

---

## 21. Plan de tests et critères de qualité

| Catégorie | Scénario minimum et résultat |
|---|---|
| Auth et rôles | Sessions invalides, reset, compte assuré sur web, gestionnaire non affecté ; accès refusés. |
| OCR | 10 documents fictifs dont flous et bilingues ; mesurer champs exacts/attendus, déclarer les erreurs, correction possible. Cible initiale : 90 % des champs latins lisibles sur le jeu de démo, sans garantie générale. |
| Sinistres | Déclaration complète/incomplète, double clic, transition interdite, conflit de mise à jour ; un seul dossier et historique intact. |
| Stockage | Mauvais type, taille excessive, accès par autre utilisateur, lien expiré ; rejet et message clair. |
| Carte / mobile | GPS et caméra refusés, GPS approximatif, absence réseau, rotation écran ; alternatives utilisables. |
| Offline | Mode avion, fermeture, reprise, changement de compte ; brouillon préservé sans fuite ni doublon. |
| IA | Réponse invalide, données absentes, injection, quota, panne ; pas de faits inventés ni décision automatique. |
| Performance | 100 dossiers fictifs, 5 sessions de test concurrentes ; pagination et absence de blocage visible ; mesurer la latence réelle. |
| Release | Installation propre APK, parcours sur téléphone, URL web, logout, historique et pièces ; scénario complet. |

### Objectifs non fonctionnels initiaux

Cibles à mesurer, non garanties : liste principale sous 2 s sur réseau stable hors démarrage froid ; réponse IA sous 20 s ou retour explicite ; image d'aperçu autour de 1 Mo sans perte de lisibilité ; limite 5 Mo/pièce, 5 pièces initiales/dossier. Tests de charge légers uniquement sur projet autorisé, dans les quotas. Journaliser latence, erreurs, compteurs IA et échecs d'envoi sans contenu personnel. Utiliser d'abord les dashboards Supabase et Cloudflare ; pas de service de monitoring payant imposé.

**Critère de sortie :** tous les tests critiques passent ; aucune fuite inter-comptes, aucun secret dans l'APK ou Git, aucun contournement de transition, aucune perte silencieuse de brouillon. Documenter les mesures et limites observées, plutôt que déclarer une qualité non testée.

---

## 22. GitHub, déploiement et livrables

### Procédure de livraison, dans l'ordre

1. **GitHub :** créer une branche par fonctionnalité, commits explicites, revue du diff et des tests avant fusion. Vérifier fichiers ignorés et absence de clés. Push du dépôt, sans documents réels.
2. **Supabase :** sélectionner le projet de démonstration, appliquer migrations et RLS après vérification, configurer buckets privés, Auth et URL de retour. Installer secrets serveur via dashboard/CLI, publier les Edge Functions. Tester une requête autorisée et une interdite ; vérifier logs et quotas.
3. **Vercel :** importer le dépôt, choisir le dossier web Vite, définir les variables publiques et les paramètres de build. Déployer l'espace web, configurer URL d'authentification autorisée, tester navigation directe et contrôle de rôle. Aucune clé privilégiée dans le frontend.
4. **Codemagic :** relier le dépôt, choisir le projet Flutter et une machine macOS M2 du plan individuel ; fournir configuration publique et signature via secrets. Lancer analyse/tests puis build Android APK. Télécharger l'artefact et vérifier son installation sur téléphone. Protéger la clé de signature ; ne jamais l'ajouter au dépôt.
5. **iOS (optionnel) :** même code Flutter, build cloud macOS ; vérifier compatibilité des plugins, permissions, signature et compte Apple Developer pour distribution. L'APK reste le livrable obligatoire. Vercel ne compile pas le mobile.

### Livrables à remettre

- [ ] Dépôt GitHub avec README, instructions de configuration sans secrets, migrations, tests et documentation des décisions.
- [ ] APK Android de démonstration signé et installé ; lien web de démonstration protégé par Auth.
- [ ] Diagramme d'architecture, parcours utilisateur et cycle d'état ; données fictives reproductibles.
- [ ] Captures et vidéo courte : scan d'attestation, déclaration hors ligne, carte, traitement web, suivi mobile.
- [ ] Rapport de tests, résultats OCR, mesures de performance, quotas consommés et limites connues ; procédure de remise à zéro et récupération.

---

## 23. Références officielles et ressources

Les guides ci-dessous constituent les points de départ pour l'installation et les décisions techniques. Vérifier la compatibilité et les conditions tarifaires au moment de l'utilisation.

| Domaine | Ressource |
|---|---|
| Métier assurance | [Wafa Assurance](https://www.wafaassurance.ma/fr/particuliers/produits/assurance-auto-moto) · [Allianz Maroc](https://allianz.ma/fr_MA/professionels/services/demarches-en-cas-de-sinistre/sinistre-automobile.html) · [AtlantaSanad](https://www.atlantasanad.ma/faqs) |
| Données personnelles | [CNDP - Formalités](https://www.cndp.ma/formalites/) |
| Flutter / Dart | [Installation Flutter](https://docs.flutter.dev/install) · [Android](https://docs.flutter.dev/platform-integration/android/setup) · [Plugins](https://pub.dev/) |
| OCR | [ML Kit Text Recognition](https://developers.google.com/ml-kit/vision/text-recognition/v2) · [Plugin Flutter](https://pub.dev/packages/google_mlkit_text_recognition) |
| Carte | [flutter_map](https://pub.dev/packages/flutter_map) · [Politique de tuiles OSM](https://operations.osmfoundation.org/policies/tiles/) · [Maps URLs](https://developers.google.com/maps/documentation/urls/get-started) |
| Backend | [Supabase Flutter](https://supabase.com/docs/guides/getting-started/quickstarts/flutter) · [RLS](https://supabase.com/docs/guides/database/postgres/row-level-security) · [Edge Functions](https://supabase.com/docs/guides/functions) · [Tarifs](https://supabase.com/pricing) |
| IA | [Workers AI](https://developers.cloudflare.com/workers-ai/) · [Tarification](https://developers.cloudflare.com/workers-ai/platform/pricing/) |
| Web | [React](https://react.dev/learn) · [Vite](https://vite.dev/guide/) · [Vercel Hobby](https://vercel.com/docs/plans/hobby) |
| Build | [Codemagic Flutter](https://docs.codemagic.io/flutter-configuration/flutter-projects/) · [Tarifs](https://docs.codemagic.io/billing/pricing/) |
| Outils | [Antigravity](https://antigravity.google/) · [Git](https://git-scm.com/) · [Dart/Flutter MCP](https://docs.flutter.dev/ai/get-started) · [Supabase MCP](https://supabase.com/docs/guides/ai-tools/mcp) |

**Décision finale de périmètre :** une démonstration de bout en bout est prioritaire sur l'ajout de fonctionnalités. Les décisions d'assurance, les données personnelles réelles et les obligations réglementaires exigent un cadre de production distinct. Le MVP n'est pas une certification de conformité, de sécurité ou de disponibilité.

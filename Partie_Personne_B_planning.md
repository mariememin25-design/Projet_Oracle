# Projet Oracle : plateforme e-commerce multi-vendeurs. Partie de la Personne B

Soutenance les 6 et 7 janvier. Vous êtes en charge du **PL/SQL et de l'application** (API et interface). La Personne A s'occupe des données, des requêtes, des vues et de la sécurité (rôles et droits). Vous travaillez chacune de votre côté, puis vos travaux sont fusionnés : lisez la section 4.

## 0. Avant de commencer (aujourd'hui)
1. Installer **Oracle 26ai Free** (ou 21c XE). Le plus simple est Docker avec l'image `container-registry.oracle.com/database/free`. Se connecter à la base **FREEPDB1**.
2. Installer **Python 3.11+** et **Git**.
3. Copier `00_config.sql.example` en `00_config.sql`, changer les mots de passe, et **ne jamais mettre ce fichier dans Git** (`.gitignore`).
4. Exécuter dans l'ordre :
   - `01_tablespace_utilisateurs.sql` en **SYSDBA** dans la PDB
   - `02_tables.sql` avec l'utilisateur **ecom_owner**
   - `07_packages.sql` avec **ecom_owner**
   - `07b_test_rapide.sql` avec **ecom_owner** : toutes les lignes doivent afficher PASS.

Chacune a sa propre base locale. Si un script affiche une erreur de compilation (`SHOW ERRORS`), corrigez-la et prévenez la Personne A. Ces scripts n'ont pas été exécutés sur Oracle, seulement relus.

## 1. Ce qui est déjà écrit (à lire et comprendre avant tout)
- `pkg_securite` : création de compte, **hachage SHA-256 avec sel** (DBMS_CRYPTO), authentification.
- `pkg_validation` :
  - `soumettre_vendeur` : calcule un score (100 moins les pénalités), puis accepte, refuse ou envoie en révision.
  - `creer_boutique`
  - `ajouter_produit` : même logique de validation que pour un vendeur.
  - `decider_revision` : décision du superviseur, avec `FOR UPDATE`, commentaire obligatoire, possibilité d'escalader.
  - `nb_revisions_ouvertes` : fonction utilisable dans un `SELECT`.
- Codes d'erreur **-20001 à -20030** documentés en tête de `07_packages.sql`.

**Le jury peut demander de modifier une procédure en direct** : lisez chaque ligne de ces packages.

## 2. Votre planning
| Jour | À faire |
|---|---|
| **1 · sam. 26 déc.** | Étape 0 ci-dessus. Lire `07_packages.sql` en entier. Créer le dépôt Git commun, le README et la **justification d'Oracle** (comparaison avec MySQL et PostgreSQL, avec les fonctionnalités réellement utilisées) |
| **2 · dim. 27 déc.** | Tester `07b_test_rapide.sql` et corriger si besoin. Ajouter `pkg_admin` (nouveau fichier `07c_pkg_admin.sql`) : création d'un superviseur par un directeur uniquement, modification des seuils et des règles, résolution des cas escaladés |
| **3 · lun. 28 déc.** | `pkg_commande` (fichier `07d_pkg_commande.sql`) : passer une commande avec **`SELECT ... FOR UPDATE`** sur le stock, paiement, livraison. Puis `08_declencheurs_job.sql` : **3 déclencheurs** (contrôle, historique, calcul automatique du total), **1 travail planifié** (`DBMS_SCHEDULER`), fonction « état d'un produit à une date passée » |
| **4 · mar. 29 déc.** | **API REST** (FastAPI avec `python-oracledb`) : compte technique `ecom_app` (EXECUTE seulement), variables liées, pool de connexions, `DBMS_SESSION.SET_IDENTIFIER`, erreurs ORA-20xxx traduites en réponse 422 |
| **5 · mer. 30 déc.** | **4 ou 5 écrans** : inscription vendeur, ajout d'un produit, file de révision du superviseur, commande de l'acheteur, tableau de bord. Documenter les routes. Faire le **test de concurrence** : 2 sessions SQL sur le même stock |
| **6 · jeu. 31 déc.** | Rapport (parties 6 à 10 : sécurité, tests, limites, perspectives, partage du travail). README, Git final, **fusion avec la Personne A** (section 4) |

## 3. Règles du projet à respecter
- **Toute écriture passe par une procédure de package.** Aucun `INSERT` ou `UPDATE` direct depuis l'API.
- **Variables liées partout** (aucune concaténation de texte SQL).
- Mots de passe **hors du code**.
- Messages d'erreur **sans accents** dans le SQL (encodage SQL*Plus).
- Commits Git réguliers, avec des messages clairs : l'historique prouve le travail de chacune.

## 4. Comment les deux travaux seront fusionnés
Pour ne jamais avoir de conflit : **chacune ne modifie que ses propres fichiers.**

| Fichiers | Propriétaire |
|---|---|
| `01`, `02` | socle commun (déjà fait, ne pas modifier sans prévenir) |
| `03_donnees`, `04_index`, `05_requetes`, `06_vues`, `09_securite` | **Personne A** |
| `07_packages`, `07c_...`, `07d_...`, `08_declencheurs_job`, dossiers `api/` et `interface/` | **Vous (Personne B)** |
| `10_tests` | les deux (chacune ses cas) |

- `run_all.sql` rejoue tout dans l'ordre sur une base vide. **Le jour 6, vérifiez que `sqlplus /nolog @run_all.sql` passe sans erreur** après la fusion (décommentez dans `run_all.sql` les lignes des scripts qui existent, et ajoutez vos fichiers `07c` et `07d`).
- Si vous avez besoin d'un changement dans une table (`02_tables.sql`), **ne le faites pas seule** : écrivez à la Personne A pour décider ensemble et mettre à jour le fichier commun.
- Le script de sécurité `09_securite.sql` (Personne A) contiendra les droits finaux de `ecom_app`. En attendant, `07_packages.sql` donne des droits provisoires. Envoyez à la Personne A la liste de vos packages dès qu'elle est complète (jour 3).
- Pour tester votre API sans attendre, utilisez des données créées par `07b_test_rapide.sql`. Le million de lignes (`03`) arrive plus tard.

## 5. Questions que le jury peut vous poser
- Pourquoi les règles de validation ne sont-elles pas des `CHECK` ?
- Comment sont stockés les mots de passe ? Pourquoi un sel ?
- Pourquoi `FOR UPDATE` dans `decider_revision` ?
- Que se passe-t-il si deux vendeurs soumettent le même NIF en même temps ?
- Comment modifier un seuil ou ajouter une règle sans toucher au code ?

# Modelisation : MCD, MLD et dictionnaire des donnees

Projet : plateforme e-commerce multi-vendeurs avec validation automatique (Oracle). Document genere a partir de `02_tables.sql` pour rester coherent avec la base.

## 1. Regles de gestion (15)

- RG1 : un email correspond a un seul compte (minuscules, format valide).
- RG2 : chaque utilisateur a un seul role parmi ACHETEUR, VENDEUR, SUPERVISEUR, DIRECTEUR.
- RG3 : seul un directeur peut creer et autoriser un superviseur, et jamais lui-meme.
- RG4 : un vendeur a un NIF et un telephone mauritanien (+222 et 8 chiffres) ; le NIF est unique parmi les vendeurs non refuses.
- RG5 : une demande vendeur recoit un score sur 100 ; au seuil d'acceptation elle est acceptee, sous le seuil de refus elle est refusee, entre les deux elle est transmise a un superviseur.
- RG6 : un controle bloquant en echec (par exemple un NIF deja utilise) entraine le refus immediat.
- RG7 : un vendeur ne peut ouvrir une boutique que si sa demande est acceptee ; le nom de boutique est unique.
- RG8 : un produit est evalue sur sa description, son prix dans la plage de sa categorie, sa categorie (interdite ou non) et les mots interdits.
- RG9 : deux produits de meme nom dans une meme boutique sont impossibles, meme avec des majuscules ou espaces differents.
- RG10 : seuls les produits acceptes peuvent etre commandes.
- RG11 : un cas incertain est affecte a un superviseur competent dans la categorie ; sa decision exige un commentaire et il peut escalader au directeur.
- RG12 : une commande exige une quantite positive et un stock suffisant ; le stock baisse dans la meme transaction.
- RG13 : le prix est fige dans la ligne de commande et le total egale la somme des lignes.
- RG14 : une commande n'est expediee que si elle est payee ; la livraison suit les statuts preparee, expediee, livree (une livraison par boutique).
- RG15 : chaque decision, automatique ou manuelle, est historisee (qui, quand, ancienne et nouvelle valeur, motif) et l'historique ne se modifie jamais.

## 2. MCD (Merise) : entites et associations

Le diagramme ci-dessous (Mermaid, lisible dans GitHub ou VS Code) donne la structure. **Pour le rapport, redessinez le MCD Merise dans Looping (gratuit) ou draw.io avec les cardinalites du tableau.**

```mermaid
erDiagram
  UTILISATEUR ||--o| VENDEUR : "est"
  UTILISATEUR ||--o| SUPERVISEUR : "est"
  UTILISATEUR ||--o{ SUPERVISEUR : "autorise"
  UTILISATEUR ||--o{ COMMANDE : "passe"
  VENDEUR ||--o{ DEMANDE_VENDEUR : "soumet"
  VENDEUR ||--o{ BOUTIQUE : "possede"
  BOUTIQUE ||--o{ PRODUIT : "propose"
  CATEGORIE ||--o{ PRODUIT : "classe"
  CATEGORIE |o--o{ CATEGORIE : "contient"
  SUPERVISEUR }o--o{ CATEGORIE : "competent (SUPERVISEUR_CATEGORIE)"
  COMMANDE }o--o{ PRODUIT : "comprend (LIGNE_COMMANDE)"
  COMMANDE ||--o{ PAIEMENT : "est payee par"
  COMMANDE ||--o{ LIVRAISON : "est livree par"
  BOUTIQUE ||--o{ LIVRAISON : "expedie"
  REGLE_VALIDATION ||--o{ CONTROLE_AUTO : "s'applique"
  DEMANDE_VENDEUR |o--o{ CONTROLE_AUTO : "controlee"
  PRODUIT |o--o{ CONTROLE_AUTO : "controle"
  SUPERVISEUR ||--o{ REVISION_MANUELLE : "traite"
  DEMANDE_VENDEUR |o--o{ REVISION_MANUELLE : "revisee"
  PRODUIT |o--o{ REVISION_MANUELLE : "revise"
```

| Association | Entites reliees | Cardinalites | Remarque |
|---|---|---|---|
| ETRE (vendeur) | UTILISATEUR - VENDEUR | UTILISATEUR 0,1 - VENDEUR 1,1 | specialisation : un vendeur est un utilisateur de role VENDEUR |
| ETRE (superviseur) | UTILISATEUR - SUPERVISEUR | 0,1 - 1,1 | idem pour les superviseurs |
| AUTORISER | UTILISATEUR (directeur) - SUPERVISEUR | 0,n - 1,1 | un superviseur est autorise par un seul directeur |
| SOUMETTRE | VENDEUR - DEMANDE_VENDEUR | 0,n - 1,1 | un vendeur peut avoir plusieurs demandes dans le temps |
| POSSEDER | VENDEUR - BOUTIQUE | 0,n - 1,1 |  |
| PROPOSER | BOUTIQUE - PRODUIT | 0,n - 1,1 |  |
| CLASSER | CATEGORIE - PRODUIT | 0,n - 1,1 |  |
| CONTENIR | CATEGORIE - CATEGORIE | 0,n - 0,1 | association reflexive (arbre de categories) |
| ETRE COMPETENT | SUPERVISEUR - CATEGORIE | 0,n - 0,n | PLUSIEURS-A-PLUSIEURS -> table SUPERVISEUR_CATEGORIE (propriete : date d'affectation) |
| PASSER | UTILISATEUR (acheteur) - COMMANDE | 0,n - 1,1 |  |
| COMPRENDRE | COMMANDE - PRODUIT | 1,n - 0,n | PLUSIEURS-A-PLUSIEURS porteuse -> table LIGNE_COMMANDE (proprietes : quantite, prix unitaire) |
| PAYER | COMMANDE - PAIEMENT | 0,n - 1,1 | une commande peut avoir plusieurs tentatives de paiement |
| LIVRER | COMMANDE - LIVRAISON | 0,n - 1,1 | une livraison par boutique concernee |
| EXPEDIER | BOUTIQUE - LIVRAISON | 0,n - 1,1 |  |
| APPLIQUER | REGLE_VALIDATION - CONTROLE_AUTO | 0,n - 1,1 |  |
| CONTROLER | CONTROLE_AUTO - DEMANDE_VENDEUR ou PRODUIT | 1,1 - 0,n (exclusif) | exactement une des deux cibles (CHECK ck_controle_cible) |
| TRAITER | SUPERVISEUR - REVISION_MANUELLE | 0,n - 1,1 |  |
| REVISER | REVISION_MANUELLE - DEMANDE_VENDEUR ou PRODUIT | 1,1 - 0,n (exclusif) | exactement une des deux cibles (CHECK ck_revision_cible) |

## 3. MLD (modele logique relationnel, 3FN)

Cles primaires soulignees par PK, cles etrangeres par FK. Les tables sont en 3FN : aucun attribut non cle ne depend d'un autre attribut non cle.

- **UTILISATEUR** (PK utilisateur_id, email, nom_complet, telephone, mdp_hash, mdp_sel, role_app, statut, date_creation)
- **VENDEUR** (PK vendeur_id, raison_sociale, nif, telephone, adresse, statut_validation, date_validation)
  - FK : vendeur_id -> utilisateur(utilisateur_id)
- **SUPERVISEUR** (PK superviseur_id, autorise_par, date_autorisation, actif)
  - FK : superviseur_id -> utilisateur(utilisateur_id)
  - FK : autorise_par -> utilisateur(utilisateur_id)
- **CATEGORIE** (PK categorie_id, parent_id, nom, interdite, prix_min, prix_max)
  - FK : parent_id -> categorie(categorie_id)
- **SUPERVISEUR_CATEGORIE** (PK superviseur_id, PK categorie_id, date_affectation)
  - FK : superviseur_id -> superviseur(superviseur_id) ON DELETE CASCADE
  - FK : categorie_id -> categorie(categorie_id) ON DELETE CASCADE
- **DEMANDE_VENDEUR** (PK demande_id, vendeur_id, date_demande, score_auto, statut, motif, date_decision)
  - FK : vendeur_id -> vendeur(vendeur_id)
- **BOUTIQUE** (PK boutique_id, vendeur_id, nom, description, statut, date_creation)
  - FK : vendeur_id -> vendeur(vendeur_id)
- **PRODUIT** (PK produit_id, boutique_id, categorie_id, nom, description, prix, stock, statut, date_creation, nom_normalise)
  - FK : boutique_id -> boutique(boutique_id)
  - FK : categorie_id -> categorie(categorie_id)
- **COMMANDE** (PK commande_id, acheteur_id, date_commande, statut, total)
  - FK : acheteur_id -> utilisateur(utilisateur_id)
- **LIGNE_COMMANDE** (PK commande_id, PK produit_id, quantite, prix_unitaire)
  - FK : commande_id -> commande(commande_id) ON DELETE CASCADE
  - FK : produit_id -> produit(produit_id)
- **PAIEMENT** (PK paiement_id, commande_id, montant, mode_paiement, statut, date_paiement)
  - FK : commande_id -> commande(commande_id)
- **LIVRAISON** (PK livraison_id, commande_id, boutique_id, adresse, statut, date_expedition, date_livraison)
  - FK : commande_id -> commande(commande_id)
  - FK : boutique_id -> boutique(boutique_id)
- **PARAMETRE_VALIDATION** (PK cible, seuil_accept, seuil_refus, modifie_par, date_modif)
  - FK : modifie_par -> utilisateur(utilisateur_id)
- **REGLE_VALIDATION** (PK regle_id, code, cible, type_controle, parametre, penalite, bloquant, actif, description)
- **CONTROLE_AUTO** (PK controle_id, demande_id, produit_id, regle_id, resultat, points_perdus, detail, date_controle)
  - FK : demande_id -> demande_vendeur(demande_id)
  - FK : produit_id -> produit(produit_id)
  - FK : regle_id -> regle_validation(regle_id)
- **REVISION_MANUELLE** (PK revision_id, demande_id, produit_id, superviseur_id, statut_revision, decision, commentaire, date_assignation, date_decision)
  - FK : demande_id -> demande_vendeur(demande_id)
  - FK : produit_id -> produit(produit_id)
  - FK : superviseur_id -> superviseur(superviseur_id)
- **HISTORIQUE_DECISION** (PK historique_id, table_cible, ligne_id, ancienne_valeur, nouvelle_valeur, type_auteur, auteur, motif, date_operation)

**Denormalisations et choix a justifier dans le rapport :**
- `COMMANDE.total` est calcule (somme des lignes) : redondance volontaire pour les tableaux de bord, maintenue par declencheur et verifiee par test (RG13).
- `LIGNE_COMMANDE.prix_unitaire` copie le prix du produit : ce n'est pas une redondance mais l'historique du prix au moment de l'achat.
- `PRODUIT.nom_normalise` est une colonne virtuelle (calculee) qui sert a la contrainte d'unicite.

## 4. Dictionnaire des donnees

Colonnes : type, nullite (NN = NOT NULL), valeur par defaut, contraintes nommees associees, role.


### UTILISATEUR

| Colonne | Type | Nul ? | Defaut / generation | Contraintes | Role |
|---|---|---|---|---|---|
| utilisateur_id | NUMBER |  | IDENTITY | pk_utilisateur (PK) | Identifiant technique du compte |
| email | VARCHAR2(120) | NN |  | uq_utilisateur_email (UNIQUE), ck_utilisateur_email (CHECK) | Adresse email de connexion (minuscules, unique) |
| nom_complet | VARCHAR2(100) | NN |  |  | Nom et prenom affiches |
| telephone | VARCHAR2(20) |  |  | ck_utilisateur_tel (CHECK) | Telephone mauritanien (+222 et 8 chiffres), facultatif |
| mdp_hash | RAW(32) | NN |  |  | Empreinte SHA-256 du mot de passe (sel + mot de passe) |
| mdp_sel | RAW(16) | NN |  |  | Sel aleatoire propre au compte |
| role_app | VARCHAR2(12) | NN |  | ck_utilisateur_role (CHECK) | Profil : ACHETEUR, VENDEUR, SUPERVISEUR ou DIRECTEUR |
| statut | VARCHAR2(10) | NN | DEFAULT 'ACTIF' | ck_utilisateur_statut (CHECK) | Etat du compte : ACTIF, SUSPENDU ou EN_ATTENTE |
| date_creation | TIMESTAMP | NN | DEFAULT SYSTIMESTAMP |  | Date et heure de creation du compte |

### VENDEUR

| Colonne | Type | Nul ? | Defaut / generation | Contraintes | Role |
|---|---|---|---|---|---|
| vendeur_id | NUMBER | NN |  | pk_vendeur (PK), fk_vendeur_utilisateur (FK) | Identifiant du vendeur = identifiant de son compte utilisateur |
| raison_sociale | VARCHAR2(120) | NN |  |  | Raison sociale du commerce |
| nif | VARCHAR2(20) | NN |  |  | Numero d'identification fiscale (unique parmi les vendeurs non refuses) |
| telephone | VARCHAR2(20) | NN |  |  | Telephone du vendeur (le format est controle par la regle de scoring V_TEL_MR) |
| adresse | VARCHAR2(200) |  |  |  | Adresse du commerce |
| statut_validation | VARCHAR2(12) | NN | DEFAULT 'EN_ATTENTE' | ck_vendeur_statut (CHECK), ck_vendeur_validation (CHECK) | Etat de validation : EN_ATTENTE, VALIDE, REFUSE ou SUSPENDU |
| date_validation | TIMESTAMP |  |  | ck_vendeur_validation (CHECK) | Date de la decision de validation ou de refus |

### SUPERVISEUR

| Colonne | Type | Nul ? | Defaut / generation | Contraintes | Role |
|---|---|---|---|---|---|
| superviseur_id | NUMBER | NN |  | pk_superviseur (PK), fk_superviseur_utilisateur (FK), ck_superviseur_autoauth (CHECK) | Identifiant du superviseur = identifiant de son compte utilisateur |
| autorise_par | NUMBER | NN |  | fk_superviseur_directeur (FK), ck_superviseur_autoauth (CHECK) | Directeur qui a cree et autorise ce superviseur |
| date_autorisation | TIMESTAMP | NN | DEFAULT SYSTIMESTAMP |  | Date d'autorisation |
| actif | CHAR(1) | NN | DEFAULT 'O' | ck_superviseur_actif (CHECK) | Superviseur actif (O) ou desactive (N) |

### CATEGORIE

| Colonne | Type | Nul ? | Defaut / generation | Contraintes | Role |
|---|---|---|---|---|---|
| categorie_id | NUMBER |  | IDENTITY | pk_categorie (PK), fk_categorie_parent (FK), ck_categorie_parent (CHECK) | Identifiant de la categorie |
| parent_id | NUMBER |  |  | fk_categorie_parent (FK), ck_categorie_parent (CHECK) | Categorie parente (NULL pour une categorie racine) : arbre de categories |
| nom | VARCHAR2(80) | NN |  | uq_categorie_nom (UNIQUE) | Nom de la categorie (unique) |
| interdite | CHAR(1) | NN | DEFAULT 'N' | ck_categorie_interdite (CHECK) | Categorie interdite a la vente (O) ou autorisee (N) |
| prix_min | NUMBER(12,2) | NN | DEFAULT 0 | ck_categorie_prix (CHECK) | Prix minimum plausible pour cette categorie (controle automatique) |
| prix_max | NUMBER(12,2) | NN | DEFAULT 100000000 | ck_categorie_prix (CHECK) | Prix maximum plausible pour cette categorie (controle automatique) |

### SUPERVISEUR_CATEGORIE

| Colonne | Type | Nul ? | Defaut / generation | Contraintes | Role |
|---|---|---|---|---|---|
| superviseur_id | NUMBER | NN |  | pk_superviseur_categorie (PK), fk_supcat_superviseur (FK) | Superviseur competent |
| categorie_id | NUMBER | NN |  | pk_superviseur_categorie (PK), fk_supcat_categorie (FK) | Categorie dont il traite les cas incertains |
| date_affectation | TIMESTAMP | NN | DEFAULT SYSTIMESTAMP |  | Date d'affectation |

### DEMANDE_VENDEUR

| Colonne | Type | Nul ? | Defaut / generation | Contraintes | Role |
|---|---|---|---|---|---|
| demande_id | NUMBER |  | IDENTITY | pk_demande_vendeur (PK) | Identifiant de la demande d'inscription |
| vendeur_id | NUMBER | NN |  | fk_demande_vendeur (FK) | Vendeur qui a soumis la demande |
| date_demande | TIMESTAMP | NN | DEFAULT SYSTIMESTAMP |  | Date et heure de soumission |
| score_auto | NUMBER(5,2) |  |  | ck_demande_score (CHECK) | Score calcule automatiquement (0 a 100) |
| statut | VARCHAR2(12) | NN | DEFAULT 'SOUMISE' | ck_demande_statut (CHECK), ck_demande_decision (CHECK) | Etat : SOUMISE, ACCEPTEE, REFUSEE ou EN_REVISION |
| motif | VARCHAR2(400) |  |  |  | Motif ou resume des controles en echec |
| date_decision | TIMESTAMP |  |  | ck_demande_decision (CHECK) | Date de la decision (obligatoire si acceptee ou refusee) |

### BOUTIQUE

| Colonne | Type | Nul ? | Defaut / generation | Contraintes | Role |
|---|---|---|---|---|---|
| boutique_id | NUMBER |  | IDENTITY | pk_boutique (PK) | Identifiant de la boutique |
| vendeur_id | NUMBER | NN |  | fk_boutique_vendeur (FK) | Vendeur proprietaire |
| nom | VARCHAR2(100) | NN |  | uq_boutique_nom (UNIQUE) | Nom de la boutique (unique) |
| description | VARCHAR2(500) |  |  |  | Description affichee aux acheteurs |
| statut | VARCHAR2(10) | NN | DEFAULT 'ACTIVE' | ck_boutique_statut (CHECK) | Etat : ACTIVE, SUSPENDUE ou FERMEE |
| date_creation | TIMESTAMP | NN | DEFAULT SYSTIMESTAMP |  | Date de creation |

### PRODUIT

| Colonne | Type | Nul ? | Defaut / generation | Contraintes | Role |
|---|---|---|---|---|---|
| produit_id | NUMBER |  | IDENTITY | pk_produit (PK) | Identifiant du produit |
| boutique_id | NUMBER | NN |  | fk_produit_boutique (FK), uq_produit_boutique_nom (UNIQUE) | Boutique qui vend le produit |
| categorie_id | NUMBER | NN |  | fk_produit_categorie (FK) | Categorie du produit |
| nom | VARCHAR2(150) | NN |  |  | Nom du produit |
| description | VARCHAR2(2000) | NN |  |  | Description du produit |
| prix | NUMBER(12,2) | NN |  | ck_produit_prix (CHECK) | Prix en ouguiyas (strictement positif) |
| stock | NUMBER(8) | NN | DEFAULT 0 | ck_produit_stock (CHECK) | Quantite en stock (zero ou plus) |
| statut | VARCHAR2(12) | NN | DEFAULT 'EN_ATTENTE' | ck_produit_statut (CHECK) | Etat de validation : EN_ATTENTE, ACCEPTE, REFUSE, EN_REVISION ou RETIRE |
| date_creation | TIMESTAMP | NN | DEFAULT SYSTIMESTAMP |  | Date de creation |
| nom_normalise | VARCHAR2(150) |  | colonne virtuelle LOWER(TRIM(nom)) | uq_produit_boutique_nom (UNIQUE) | Nom en minuscules sans espaces superflus : sert a interdire les doublons dans une boutique |

### COMMANDE

| Colonne | Type | Nul ? | Defaut / generation | Contraintes | Role |
|---|---|---|---|---|---|
| commande_id | NUMBER |  | IDENTITY | pk_commande (PK) | Identifiant de la commande |
| acheteur_id | NUMBER | NN |  | fk_commande_acheteur (FK) | Acheteur (compte utilisateur) |
| date_commande | TIMESTAMP | NN | DEFAULT SYSTIMESTAMP |  | Date et heure de la commande |
| statut | VARCHAR2(10) | NN | DEFAULT 'CONFIRMEE' | ck_commande_statut (CHECK) | Etat : CONFIRMEE, PAYEE, EXPEDIEE, LIVREE ou ANNULEE |
| total | NUMBER(14,2) | NN | DEFAULT 0 | ck_commande_total (CHECK) | Montant total de la commande |

### LIGNE_COMMANDE

| Colonne | Type | Nul ? | Defaut / generation | Contraintes | Role |
|---|---|---|---|---|---|
| commande_id | NUMBER | NN |  | pk_ligne_commande (PK), fk_ligne_commande (FK) | Commande concernee |
| produit_id | NUMBER | NN |  | pk_ligne_commande (PK), fk_ligne_produit (FK) | Produit commande |
| quantite | NUMBER(5) | NN |  | ck_ligne_quantite (CHECK) | Quantite commandee (strictement positive) |
| prix_unitaire | NUMBER(12,2) | NN |  | ck_ligne_prix (CHECK) | Prix unitaire fige au moment de la commande |

### PAIEMENT

| Colonne | Type | Nul ? | Defaut / generation | Contraintes | Role |
|---|---|---|---|---|---|
| paiement_id | NUMBER |  | IDENTITY | pk_paiement (PK) | Identifiant du paiement |
| commande_id | NUMBER | NN |  | fk_paiement_commande (FK) | Commande payee |
| montant | NUMBER(14,2) | NN |  | ck_paiement_montant (CHECK) | Montant paye (strictement positif) |
| mode_paiement | VARCHAR2(15) | NN |  | ck_paiement_mode (CHECK) | Mode : CARTE, MOBILE_MONEY ou ESPECES |
| statut | VARCHAR2(10) | NN | DEFAULT 'EN_ATTENTE' | ck_paiement_statut (CHECK) | Etat : EN_ATTENTE, REUSSI, ECHOUE ou REMBOURSE |
| date_paiement | TIMESTAMP | NN | DEFAULT SYSTIMESTAMP |  | Date et heure du paiement |

### LIVRAISON

| Colonne | Type | Nul ? | Defaut / generation | Contraintes | Role |
|---|---|---|---|---|---|
| livraison_id | NUMBER |  | IDENTITY | pk_livraison (PK) | Identifiant de la livraison |
| commande_id | NUMBER | NN |  | fk_livraison_commande (FK), uq_livraison_cmd_btq (UNIQUE) | Commande livree |
| boutique_id | NUMBER | NN |  | fk_livraison_boutique (FK), uq_livraison_cmd_btq (UNIQUE) | Boutique qui expedie (une livraison par boutique et par commande) |
| adresse | VARCHAR2(200) | NN |  |  | Adresse de livraison |
| statut | VARCHAR2(10) | NN | DEFAULT 'PREPAREE' | ck_livraison_statut (CHECK) | Etat : PREPAREE, EXPEDIEE, LIVREE ou ECHEC |
| date_expedition | TIMESTAMP |  |  | ck_livraison_dates (CHECK) | Date d'expedition |
| date_livraison | TIMESTAMP |  |  | ck_livraison_dates (CHECK) | Date de livraison (jamais avant l'expedition) |

### PARAMETRE_VALIDATION

| Colonne | Type | Nul ? | Defaut / generation | Contraintes | Role |
|---|---|---|---|---|---|
| cible | VARCHAR2(10) | NN |  | pk_parametre_validation (PK), ck_parametre_cible (CHECK) | Cible des seuils : VENDEUR ou PRODUIT |
| seuil_accept | NUMBER(5,2) | NN |  | ck_parametre_seuils (CHECK) | Score a partir duquel la decision est ACCEPTEE automatiquement |
| seuil_refus | NUMBER(5,2) | NN |  | ck_parametre_seuils (CHECK) | Score en dessous duquel la decision est REFUSEE automatiquement |
| modifie_par | NUMBER |  |  | fk_parametre_modifpar (FK) | Directeur qui a modifie les seuils en dernier |
| date_modif | TIMESTAMP | NN | DEFAULT SYSTIMESTAMP |  | Date de la derniere modification |

### REGLE_VALIDATION

| Colonne | Type | Nul ? | Defaut / generation | Contraintes | Role |
|---|---|---|---|---|---|
| regle_id | NUMBER |  | IDENTITY | pk_regle_validation (PK) | Identifiant de la regle |
| code | VARCHAR2(30) | NN |  | uq_regle_code (UNIQUE) | Code court unique (ex. V_NIF_FORMAT) |
| cible | VARCHAR2(10) | NN |  | ck_regle_cible (CHECK) | Cible : VENDEUR ou PRODUIT |
| type_controle | VARCHAR2(15) | NN |  | ck_regle_type (CHECK) | Type de controle : FORMAT, DOUBLON, PLAGE_PRIX, MOT_INTERDIT, CATEGORIE, COMPLETUDE |
| parametre | VARCHAR2(200) |  |  |  | Parametre du controle (expression reguliere, seuil, liste de mots...) |
| penalite | NUMBER(5,2) | NN | DEFAULT 0 | ck_regle_penalite (CHECK) | Points retires au score en cas d'echec |
| bloquant | CHAR(1) | NN | DEFAULT 'N' | ck_regle_bloquant (CHECK) | Controle bloquant (O) : un echec entraine le refus immediat |
| actif | CHAR(1) | NN | DEFAULT 'O' | ck_regle_actif (CHECK) | Regle active (O) ou desactivee (N) |
| description | VARCHAR2(300) |  |  |  | Explication de la regle |

### CONTROLE_AUTO

| Colonne | Type | Nul ? | Defaut / generation | Contraintes | Role |
|---|---|---|---|---|---|
| controle_id | NUMBER |  | IDENTITY | pk_controle_auto (PK) | Identifiant du controle |
| demande_id | NUMBER |  |  | fk_controle_demande (FK), ck_controle_cible (CHECK) | Demande vendeur controlee (ou NULL) |
| produit_id | NUMBER |  |  | fk_controle_produit (FK), ck_controle_cible (CHECK) | Produit controle (ou NULL : exactement une des deux cibles) |
| regle_id | NUMBER | NN |  | fk_controle_regle (FK) | Regle appliquee |
| resultat | VARCHAR2(5) | NN |  | ck_controle_resultat (CHECK) | Resultat : OK ou ECHEC |
| points_perdus | NUMBER(5,2) | NN | DEFAULT 0 | ck_controle_points (CHECK) | Points perdus par ce controle |
| detail | VARCHAR2(300) |  |  |  | Detail de l'echec |
| date_controle | TIMESTAMP | NN | DEFAULT SYSTIMESTAMP |  | Date et heure du controle |

### REVISION_MANUELLE

| Colonne | Type | Nul ? | Defaut / generation | Contraintes | Role |
|---|---|---|---|---|---|
| revision_id | NUMBER |  | IDENTITY | pk_revision_manuelle (PK) | Identifiant de la revision |
| demande_id | NUMBER |  |  | fk_revision_demande (FK), ck_revision_cible (CHECK) | Demande vendeur a examiner (ou NULL) |
| produit_id | NUMBER |  |  | fk_revision_produit (FK), ck_revision_cible (CHECK) | Produit a examiner (ou NULL : exactement une des deux cibles) |
| superviseur_id | NUMBER | NN |  | fk_revision_superv (FK) | Superviseur a qui le cas est affecte |
| statut_revision | VARCHAR2(10) | NN | DEFAULT 'ASSIGNEE' | ck_revision_statut (CHECK), ck_revision_coherence (CHECK) | Etat : ASSIGNEE, DECIDEE ou ESCALADEE |
| decision | VARCHAR2(10) |  |  | ck_revision_decision (CHECK), ck_revision_coherence (CHECK) | Decision : ACCEPTE, REFUSE ou ESCALADE (au directeur) |
| commentaire | VARCHAR2(400) |  |  | ck_revision_coherence (CHECK) | Commentaire obligatoire du superviseur |
| date_assignation | TIMESTAMP | NN | DEFAULT SYSTIMESTAMP |  | Date d'affectation |
| date_decision | TIMESTAMP |  |  | ck_revision_coherence (CHECK) | Date de la decision |

### HISTORIQUE_DECISION

| Colonne | Type | Nul ? | Defaut / generation | Contraintes | Role |
|---|---|---|---|---|---|
| historique_id | NUMBER |  | IDENTITY | pk_historique_decision (PK) | Identifiant de l'evenement |
| table_cible | VARCHAR2(30) | NN |  |  | Table concernee (PRODUIT, DEMANDE_VENDEUR...) |
| ligne_id | NUMBER | NN |  |  | Identifiant de la ligne concernee |
| ancienne_valeur | VARCHAR2(200) |  |  |  | Ancienne valeur |
| nouvelle_valeur | VARCHAR2(200) |  |  |  | Nouvelle valeur |
| type_auteur | VARCHAR2(12) | NN |  | ck_historique_auteur (CHECK) | Type d'auteur : AUTO, SUPERVISEUR, DIRECTEUR, SYSTEME, VENDEUR, ACHETEUR |
| auteur | VARCHAR2(120) |  |  |  | Auteur (compte ou utilisateur applicatif) |
| motif | VARCHAR2(400) |  |  |  | Motif de la decision |
| date_operation | TIMESTAMP | NN | DEFAULT SYSTIMESTAMP |  | Date et heure de l'operation |

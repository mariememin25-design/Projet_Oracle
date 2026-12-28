-- ============================================================
-- 03_donnees.sql  (Personne A)
-- A executer en ECOM_OWNER apres 02_tables.sql, sur une base VIDE (une seule fois).
-- Genere des donnees FICTIVES et plausibles :
--   ~8 300 utilisateurs, ~300 vendeurs, ~380 boutiques, 50 000 produits,
--   310 000 commandes, ~1 085 000 lignes de commande (table principale),
--   paiements, livraisons, controles automatiques, revisions, historique.
-- Duree indicative : quelques minutes. Tous les mots de passe fictifs = MotDePasse1
-- (hache avec sel, meme formule que pkg_securite.hacher).
-- Techniques demandees par la professeure : BULK COLLECT et FORALL (sections 1 et 6).
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET TIMING ON
WHENEVER SQLERROR EXIT SQL.SQLCODE

-- ------------------------------------------------------------
-- 0. Categories supplementaires (ASCII : pas d'accents dans les donnees)
-- ------------------------------------------------------------
INSERT INTO categorie (nom, prix_min, prix_max) VALUES ('Jouets',               100,   200000);
INSERT INTO categorie (nom, prix_min, prix_max) VALUES ('Beaute et soins',      100,   300000);
INSERT INTO categorie (nom, prix_min, prix_max) VALUES ('Sport et loisirs',     200,   500000);
INSERT INTO categorie (nom, prix_min, prix_max) VALUES ('Livres et papeterie',   50,    80000);
INSERT INTO categorie (nom, prix_min, prix_max) VALUES ('Auto et moto',         500,  5000000);
INSERT INTO categorie (parent_id, nom, prix_min, prix_max)
  SELECT categorie_id, 'Accessoires telephones', 100, 200000 FROM categorie WHERE nom = 'Telephones';
COMMIT;

-- ------------------------------------------------------------
-- 1. Utilisateurs : 1 directeur, 8 superviseurs, 300 vendeurs, 8 000 acheteurs
--    (BULK + FORALL ; sel aleatoire par utilisateur)
-- ------------------------------------------------------------
DECLARE
  TYPE t_vc    IS TABLE OF VARCHAR2(120) INDEX BY PLS_INTEGER;
  TYPE t_raw16 IS TABLE OF RAW(16)       INDEX BY PLS_INTEGER;
  TYPE t_raw32 IS TABLE OF RAW(32)       INDEX BY PLS_INTEGER;
  TYPE t_ts    IS TABLE OF TIMESTAMP     INDEX BY PLS_INTEGER;
  v_dat t_ts;
  v_email t_vc; v_nom t_vc; v_tel t_vc; v_role t_vc; v_sel t_raw16; v_hash t_raw32;
  c_prenoms CONSTANT VARCHAR2(400) := 'Mohamed,Ahmed,Fatimetou,Mariem,Khadija,Sidi,Cheikh,Aminetou,Moulaye,Zeinebou,Brahim,Aicha,Oumar,Salka,Ismail,Mintou,Abdallahi,Vatma,Yacoub,Maimouna';
  c_noms    CONSTANT VARCHAR2(400) := 'Lemine,Salem,Mahmoud,Abdallahi,Ould Cheikh,Mint Ahmed,Ould Sidi,Beddy,Diallo,Sow,Ba,Ould Brahim,Mint Salem,Ould Mohamed,Fall,Camara';
  c_total   CONSTANT PLS_INTEGER := 8309;
  FUNCTION pick(p_liste VARCHAR2, p_n PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN RETURN REGEXP_SUBSTR(p_liste, '[^,]+', 1, p_n); END;
BEGIN
  FOR i IN 1 .. c_total LOOP
    v_role(i) := CASE WHEN i = 1 THEN 'DIRECTEUR' WHEN i <= 9 THEN 'SUPERVISEUR' WHEN i <= 309 THEN 'VENDEUR' ELSE 'ACHETEUR' END;
    v_email(i) := LOWER(v_role(i)) || i || '@exemple.mr';
    v_nom(i)   := pick(c_prenoms, MOD(i * 7, 20) + 1) || ' ' || pick(c_noms, MOD(i * 11, 16) + 1);
    v_tel(i)   := '+222' || TO_CHAR(20000000 + i * 37);
    v_dat(i)   := TIMESTAMP '2024-09-01 09:00:00' + NUMTODSINTERVAL(i, 'MINUTE');
    v_sel(i)   := DBMS_CRYPTO.RANDOMBYTES(16);
    v_hash(i)  := DBMS_CRYPTO.HASH(UTL_RAW.CONCAT(v_sel(i), UTL_I18N.STRING_TO_RAW('MotDePasse1', 'AL32UTF8')),
                                   DBMS_CRYPTO.HASH_SH256);
  END LOOP;
  FORALL i IN 1 .. c_total
    INSERT INTO utilisateur (email, nom_complet, telephone, mdp_hash, mdp_sel, role_app, statut, date_creation)
    VALUES (v_email(i), v_nom(i), v_tel(i), v_hash(i), v_sel(i), v_role(i), 'ACTIF', v_dat(i));
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('utilisateurs : ' || c_total);
END;
/

-- ------------------------------------------------------------
-- 2. Superviseurs et leurs categories de competence (association plusieurs-a-plusieurs)
-- ------------------------------------------------------------
INSERT INTO superviseur (superviseur_id, autorise_par, date_autorisation)
  SELECT u.utilisateur_id, (SELECT utilisateur_id FROM utilisateur WHERE role_app = 'DIRECTEUR'),
         TIMESTAMP '2024-09-15 10:00:00'
  FROM utilisateur u WHERE u.role_app = 'SUPERVISEUR';

INSERT INTO superviseur_categorie (superviseur_id, categorie_id)
  SELECT s.superviseur_id, c.categorie_id
  FROM  (SELECT superviseur_id, ROW_NUMBER() OVER (ORDER BY superviseur_id) rn FROM superviseur) s
  JOIN  (SELECT categorie_id, ROW_NUMBER() OVER (ORDER BY categorie_id) rn
         FROM categorie WHERE interdite = 'N' AND parent_id IS NULL) c
    ON  MOD(s.rn + c.rn, 3) <> 0;
COMMIT;

-- ------------------------------------------------------------
-- 3. Vendeurs, demandes d'inscription, controles et revisions des vendeurs
-- ------------------------------------------------------------
INSERT INTO vendeur (vendeur_id, raison_sociale, nif, telephone, adresse, statut_validation, date_validation)
  SELECT u.utilisateur_id,
         REGEXP_SUBSTR('Ets,Maison,Comptoir,Groupe,Centre', '[^,]+', 1, MOD(u.rn, 5) + 1) || ' ' ||
         REGEXP_SUBSTR('Sahel,Atlas,Chinguetti,Tiris,Adrar,Iguidi,Tagant,Assaba', '[^,]+', 1, MOD(u.rn * 3, 8) + 1) || ' ' || u.rn,
         TO_CHAR(10000000 + u.rn),
         '+222' || TO_CHAR(30000000 + u.rn * 53),
         'Rue ' || (MOD(u.rn, 60) + 1) || ', ' ||
         REGEXP_SUBSTR('Nouakchott,Nouadhibou,Rosso,Kaedi,Kiffa,Atar,Zouerate,Aleg', '[^,]+', 1, MOD(u.rn, 8) + 1),
         CASE WHEN MOD(u.rn, 100) < 85 THEN 'VALIDE' WHEN MOD(u.rn, 100) < 93 THEN 'REFUSE' ELSE 'EN_ATTENTE' END,
         CASE WHEN MOD(u.rn, 100) < 93 THEN TIMESTAMP '2024-10-15 12:00:00' + NUMTODSINTERVAL(u.rn, 'HOUR') END
  FROM (SELECT utilisateur_id, ROW_NUMBER() OVER (ORDER BY utilisateur_id) rn
        FROM utilisateur WHERE role_app = 'VENDEUR') u;

INSERT INTO demande_vendeur (vendeur_id, date_demande, score_auto, statut, motif, date_decision)
  SELECT v.vendeur_id,
         TIMESTAMP '2024-10-01 08:00:00' + NUMTODSINTERVAL(v.vendeur_id, 'HOUR'),
         CASE v.statut_validation
           WHEN 'VALIDE'  THEN TRUNC(DBMS_RANDOM.VALUE(80, 100.01), 2)
           WHEN 'REFUSE'  THEN TRUNC(DBMS_RANDOM.VALUE(10, 39.99), 2)
           ELSE                TRUNC(DBMS_RANDOM.VALUE(40, 79.99), 2) END,
         CASE v.statut_validation WHEN 'VALIDE' THEN 'ACCEPTEE' WHEN 'REFUSE' THEN 'REFUSEE' ELSE 'EN_REVISION' END,
         CASE v.statut_validation WHEN 'VALIDE' THEN 'Dossier conforme' WHEN 'REFUSE' THEN 'Controles en echec' ELSE 'Cas incertain' END,
         v.date_validation
  FROM vendeur v;

INSERT INTO controle_auto (demande_id, regle_id, resultat, points_perdus, detail, date_controle)
  SELECT d.demande_id, r.regle_id,
         CASE WHEN d.statut <> 'ACCEPTEE' AND MOD(d.demande_id + r.regle_id, 3) = 0 THEN 'ECHEC' ELSE 'OK' END,
         CASE WHEN d.statut <> 'ACCEPTEE' AND MOD(d.demande_id + r.regle_id, 3) = 0 THEN r.penalite ELSE 0 END,
         CASE WHEN d.statut <> 'ACCEPTEE' AND MOD(d.demande_id + r.regle_id, 3) = 0 THEN r.description END,
         d.date_demande
  FROM demande_vendeur d CROSS JOIN regle_validation r WHERE r.cible = 'VENDEUR';

INSERT INTO revision_manuelle (demande_id, superviseur_id)
  SELECT d.demande_id, s.superviseur_id
  FROM  (SELECT demande_id, ROW_NUMBER() OVER (ORDER BY demande_id) rn FROM demande_vendeur WHERE statut = 'EN_REVISION') d
  JOIN  (SELECT superviseur_id, ROW_NUMBER() OVER (ORDER BY superviseur_id) rn, COUNT(*) OVER () cnt FROM superviseur) s
    ON  s.rn = MOD(d.rn, s.cnt) + 1;

INSERT INTO historique_decision (table_cible, ligne_id, ancienne_valeur, nouvelle_valeur, type_auteur, auteur, motif, date_operation)
  SELECT 'DEMANDE_VENDEUR', demande_id, 'SOUMISE', statut, 'AUTO', 'pkg_validation',
         'Validation automatique (donnees de test)', date_demande
  FROM demande_vendeur;
COMMIT;

-- ------------------------------------------------------------
-- 4. Boutiques : 1 ou 2 par vendeur valide
-- ------------------------------------------------------------
INSERT INTO boutique (vendeur_id, nom, description, statut, date_creation)
  SELECT v.vendeur_id, 'Boutique ' || v.vendeur_id || '-' || k.k,
         'Boutique de ' || v.raison_sociale, 'ACTIVE',
         v.date_validation + NUMTODSINTERVAL(k.k, 'DAY')
  FROM vendeur v CROSS JOIN (SELECT LEVEL k FROM dual CONNECT BY LEVEL <= 2) k
  WHERE v.statut_validation = 'VALIDE' AND (k.k = 1 OR MOD(v.vendeur_id, 2) = 0);
COMMIT;

-- ------------------------------------------------------------
-- 5. Produits : 50 000, prix plausibles dans la plage de leur categorie (loi asymetrique :
--    beaucoup de produits bon marche, peu de produits chers)
--    82 % acceptes, 8 % refuses, 5 % en revision, 5 % en attente
-- ------------------------------------------------------------
INSERT INTO produit (boutique_id, categorie_id, nom, description, prix, stock, statut, date_creation)
  WITH g AS (SELECT LEVEL n FROM dual CONNECT BY LEVEL <= 50000),
       b AS (SELECT boutique_id, ROW_NUMBER() OVER (ORDER BY boutique_id) rn, COUNT(*) OVER () cnt FROM boutique),
       c AS (SELECT categorie_id, nom, prix_min, prix_max,
                    ROW_NUMBER() OVER (ORDER BY categorie_id) rn, COUNT(*) OVER () cnt
             FROM categorie WHERE interdite = 'N')
  SELECT b.boutique_id, c.categorie_id,
         c.nom || ' modele ' || g.n,
         'Produit de la categorie ' || c.nom || ', etat neuf, vendu avec garantie du vendeur. Reference ' || g.n,
         GREATEST(c.prix_min, 1, ROUND(c.prix_min + (c.prix_max - c.prix_min) * POWER(DBMS_RANDOM.VALUE, 4))),
         TRUNC(DBMS_RANDOM.VALUE(0, 500)),
         CASE WHEN MOD(g.n, 100) < 82 THEN 'ACCEPTE' WHEN MOD(g.n, 100) < 90 THEN 'REFUSE'
              WHEN MOD(g.n, 100) < 95 THEN 'EN_REVISION' ELSE 'EN_ATTENTE' END,
         TIMESTAMP '2024-11-01 08:00:00' + NUMTODSINTERVAL(TRUNC(DBMS_RANDOM.VALUE(0, 150)), 'DAY')
  FROM g JOIN b ON b.rn = MOD(g.n, b.cnt) + 1
         JOIN c ON c.rn = MOD(g.n * 7, c.cnt) + 1;
COMMIT;

-- Controles automatiques des produits (50 000 x 5 regles, hors produits en attente)
INSERT INTO controle_auto (produit_id, regle_id, resultat, points_perdus, detail, date_controle)
  SELECT p.produit_id, r.regle_id,
         CASE WHEN p.statut <> 'ACCEPTE' AND MOD(p.produit_id + r.regle_id, 3) = 0 THEN 'ECHEC' ELSE 'OK' END,
         CASE WHEN p.statut <> 'ACCEPTE' AND MOD(p.produit_id + r.regle_id, 3) = 0 THEN r.penalite ELSE 0 END,
         CASE WHEN p.statut <> 'ACCEPTE' AND MOD(p.produit_id + r.regle_id, 3) = 0 THEN r.description END,
         p.date_creation
  FROM produit p CROSS JOIN regle_validation r
  WHERE r.cible = 'PRODUIT' AND p.statut <> 'EN_ATTENTE';

-- Cas incertains : file de revision des superviseurs
INSERT INTO revision_manuelle (produit_id, superviseur_id)
  SELECT p.produit_id, s.superviseur_id
  FROM  (SELECT produit_id, ROW_NUMBER() OVER (ORDER BY produit_id) rn FROM produit WHERE statut = 'EN_REVISION') p
  JOIN  (SELECT superviseur_id, ROW_NUMBER() OVER (ORDER BY superviseur_id) rn, COUNT(*) OVER () cnt FROM superviseur) s
    ON  s.rn = MOD(p.rn, s.cnt) + 1;

INSERT INTO historique_decision (table_cible, ligne_id, ancienne_valeur, nouvelle_valeur, type_auteur, auteur, motif, date_operation)
  SELECT 'PRODUIT', produit_id, 'EN_ATTENTE', statut, 'AUTO', 'pkg_validation',
         'Validation automatique (donnees de test)', date_creation
  FROM produit WHERE statut <> 'EN_ATTENTE';
COMMIT;

-- ------------------------------------------------------------
-- 6. Commandes et lignes de commande : TABLE PRINCIPALE (> 1 000 000 de lignes)
--    BULK COLLECT (chargement des produits acceptes et des acheteurs) puis FORALL par lots.
--    Produits "populaires" : tirage asymetrique ; 1 a 6 lignes par commande.
-- ------------------------------------------------------------
DECLARE
  TYPE t_n  IS TABLE OF NUMBER      INDEX BY PLS_INTEGER;
  TYPE t_ts IS TABLE OF TIMESTAMP   INDEX BY PLS_INTEGER;
  TYPE t_v  IS TABLE OF VARCHAR2(10) INDEX BY PLS_INTEGER;
  v_prod t_n; v_prix t_n; v_ach t_n;
  c_id t_n; c_ach t_n; c_tot t_n; c_date t_ts; c_stat t_v;
  l_cmd t_n; l_prod t_n; l_qte t_n; l_prix t_n;
  c_nb_cmd CONSTANT PLS_INTEGER := 310000;
  c_lot    CONSTANT PLS_INTEGER := 5000;
  c_debut  CONSTANT DATE := DATE '2025-01-01';
  c_fin    CONSTANT DATE := DATE '2026-12-20';
  v_np PLS_INTEGER; v_na PLS_INTEGER; v_next NUMBER; v_k PLS_INTEGER;
  v_nl PLS_INTEGER; v_start PLS_INTEGER; v_step PLS_INTEGER; v_pos PLS_INTEGER;
  v_q NUMBER; v_r NUMBER; v_tot NUMBER; v_d DATE; v_age NUMBER;
BEGIN
  SELECT produit_id, prix BULK COLLECT INTO v_prod, v_prix
  FROM produit WHERE statut = 'ACCEPTE' ORDER BY produit_id;
  SELECT utilisateur_id BULK COLLECT INTO v_ach
  FROM utilisateur WHERE role_app = 'ACHETEUR' ORDER BY utilisateur_id;
  v_np := v_prod.COUNT; v_na := v_ach.COUNT;
  SELECT NVL(MAX(commande_id), 0) INTO v_next FROM commande;

  FOR lot IN 1 .. c_nb_cmd / c_lot LOOP
    c_id.DELETE; c_ach.DELETE; c_tot.DELETE; c_date.DELETE; c_stat.DELETE;
    l_cmd.DELETE; l_prod.DELETE; l_qte.DELETE; l_prix.DELETE;
    v_k := 0;
    FOR i IN 1 .. c_lot LOOP
      v_next := v_next + 1;
      c_id(i)  := v_next;
      c_ach(i) := v_ach(TRUNC(DBMS_RANDOM.VALUE(1, v_na + 1)));
      v_d      := c_debut + TRUNC(DBMS_RANDOM.VALUE(0, c_fin - c_debut + 1));
      c_date(i) := CAST(v_d AS TIMESTAMP) + NUMTODSINTERVAL(TRUNC(DBMS_RANDOM.VALUE(8 * 3600, 21 * 3600)), 'SECOND');
      v_age := c_fin - v_d;
      v_r   := DBMS_RANDOM.VALUE;
      c_stat(i) := CASE
        WHEN v_age > 10 THEN CASE WHEN v_r < 0.94 THEN 'LIVREE' ELSE 'ANNULEE' END
        WHEN v_age > 3  THEN CASE WHEN v_r < 0.5 THEN 'LIVREE' WHEN v_r < 0.9 THEN 'EXPEDIEE' ELSE 'PAYEE' END
        ELSE                 CASE WHEN v_r < 0.5 THEN 'PAYEE' ELSE 'CONFIRMEE' END END;
      v_nl    := TRUNC(DBMS_RANDOM.VALUE(1, 7));
      v_start := TRUNC(v_np * POWER(DBMS_RANDOM.VALUE, 2));
      v_step  := TRUNC(DBMS_RANDOM.VALUE(1, 10));
      v_tot   := 0;
      FOR j IN 1 .. v_nl LOOP
        v_pos := MOD(v_start + (j - 1) * v_step, v_np) + 1;   -- positions distinctes (j <= 6, pas <= 9)
        v_k := v_k + 1;
        v_r := DBMS_RANDOM.VALUE;
        v_q := CASE WHEN v_r < 0.6 THEN 1 WHEN v_r < 0.85 THEN 2 ELSE TRUNC(DBMS_RANDOM.VALUE(3, 6)) END;
        l_cmd(v_k) := v_next; l_prod(v_k) := v_prod(v_pos); l_qte(v_k) := v_q; l_prix(v_k) := v_prix(v_pos);
        v_tot := v_tot + v_q * v_prix(v_pos);
      END LOOP;
      c_tot(i) := v_tot;
    END LOOP;
    FORALL i IN 1 .. c_lot
      INSERT INTO commande (commande_id, acheteur_id, date_commande, statut, total)
      VALUES (c_id(i), c_ach(i), c_date(i), c_stat(i), c_tot(i));
    FORALL j IN 1 .. v_k
      INSERT INTO ligne_commande (commande_id, produit_id, quantite, prix_unitaire)
      VALUES (l_cmd(j), l_prod(j), l_qte(j), l_prix(j));
    COMMIT;
    IF MOD(lot, 10) = 0 THEN
      DBMS_OUTPUT.PUT_LINE('lot ' || lot || ' / ' || (c_nb_cmd / c_lot) || ' : commandes jusqu''a ' || v_next);
    END IF;
  END LOOP;
END;
/
-- Les identifiants de commande ont ete fournis a la main : on repositionne la sequence d'identite.
ALTER TABLE commande MODIFY (commande_id GENERATED BY DEFAULT AS IDENTITY (START WITH LIMIT VALUE));

-- ------------------------------------------------------------
-- 7. Paiements (1 par commande) et livraisons (1 par commande et par boutique)
-- ------------------------------------------------------------
INSERT INTO paiement (commande_id, montant, mode_paiement, statut, date_paiement)
  SELECT c.commande_id, c.total,
         CASE WHEN MOD(c.commande_id, 10) < 5 THEN 'MOBILE_MONEY' WHEN MOD(c.commande_id, 10) < 8 THEN 'ESPECES' ELSE 'CARTE' END,
         CASE WHEN c.statut = 'ANNULEE' THEN 'REMBOURSE'
              WHEN c.statut IN ('LIVREE', 'EXPEDIEE', 'PAYEE') THEN 'REUSSI' ELSE 'EN_ATTENTE' END,
         c.date_commande + NUMTODSINTERVAL(10, 'MINUTE')
  FROM commande c;
COMMIT;

INSERT INTO livraison (commande_id, boutique_id, adresse, statut, date_expedition, date_livraison)
  SELECT x.commande_id, x.boutique_id,
         'Quartier ' || (MOD(x.commande_id, 40) + 1) || ', ' ||
         REGEXP_SUBSTR('Nouakchott,Nouadhibou,Rosso,Kaedi,Kiffa,Atar,Zouerate,Aleg', '[^,]+', 1, MOD(x.commande_id, 8) + 1),
         CASE c.statut WHEN 'LIVREE' THEN 'LIVREE' WHEN 'EXPEDIEE' THEN 'EXPEDIEE'
                       WHEN 'ANNULEE' THEN 'ECHEC' ELSE 'PREPAREE' END,
         CASE WHEN c.statut IN ('LIVREE', 'EXPEDIEE') THEN c.date_commande + NUMTODSINTERVAL(1, 'DAY') END,
         CASE WHEN c.statut = 'LIVREE' THEN c.date_commande + NUMTODSINTERVAL(2 + MOD(x.commande_id, 4), 'DAY') END
  FROM (SELECT DISTINCT l.commande_id, p.boutique_id
        FROM ligne_commande l JOIN produit p ON p.produit_id = l.produit_id) x
  JOIN commande c ON c.commande_id = x.commande_id;
COMMIT;

-- ------------------------------------------------------------
-- 8. Statistiques de l'optimiseur et mesure du volume (preuves pour le rapport)
-- ------------------------------------------------------------
BEGIN
  DBMS_STATS.GATHER_SCHEMA_STATS(ownname => USER, cascade => TRUE, degree => 2);
END;
/

PROMPT === Nombre de lignes par table ===
SELECT table_name, num_rows FROM user_tables ORDER BY num_rows DESC NULLS LAST;

PROMPT === Taille des segments (Mo) ===
SELECT segment_name, segment_type, ROUND(bytes / 1024 / 1024, 1) AS mo
FROM   user_segments
WHERE  segment_type IN ('TABLE', 'INDEX')
ORDER  BY bytes DESC
FETCH FIRST 12 ROWS ONLY;

SELECT ROUND(SUM(bytes) / 1024 / 1024, 1) AS total_mo FROM user_segments;

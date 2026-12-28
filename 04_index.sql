-- ============================================================
-- 04_index.sql  (Personne A)
-- A executer en ECOM_OWNER apres 03_donnees.sql.
-- Pour chacun des 3 index : plan d'execution + temps AVANT, creation de l'index,
-- statistiques, plan + temps APRES. Notez les resultats dans le rapport et dans la
-- diapositive "Resultats mesures".
--
-- COMMENT LIRE LES RESULTATS :
--  * Plan AVANT : on attend TABLE ACCESS FULL sur la table concernee.
--  * Plan APRES : on attend INDEX RANGE SCAN (puis TABLE ACCESS BY INDEX ROWID).
--  * Temps : SQL*Plus affiche "Elapsed" apres chaque requete (SET TIMING ON).
--    Chaque requete est lancee 2 fois : retenez la 2e (donnees en cache) ET dites
--    que vous avez compare dans les memes conditions avant/apres.
-- Le script est rejouable : il supprime d'abord les index s'ils existent.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET TIMING ON
SET VERIFY OFF
SET LINESIZE 200
SET PAGESIZE 100

BEGIN EXECUTE IMMEDIATE 'DROP INDEX idx_ligne_produit';    EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP INDEX idx_commande_acheteur_date'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP INDEX idx_controle_produit'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN DBMS_STATS.GATHER_SCHEMA_STATS(ownname => USER, cascade => TRUE, degree => 2); END;
/

-- Valeurs de test (un produit populaire, un acheteur, un produit controle)
COLUMN pid  NEW_VALUE pid  NOPRINT
COLUMN aid  NEW_VALUE aid  NOPRINT
COLUMN pid2 NEW_VALUE pid2 NOPRINT
SELECT MAX(produit_id) AS pid FROM (SELECT produit_id FROM produit WHERE statut = 'ACCEPTE' ORDER BY produit_id FETCH FIRST 10 ROWS ONLY);
SELECT MIN(utilisateur_id) + 100 AS aid FROM utilisateur WHERE role_app = 'ACHETEUR';
SELECT MIN(produit_id) + 500 AS pid2 FROM produit WHERE statut <> 'EN_ATTENTE';

-- ============================================================
-- INDEX 1 : ligne_commande(produit_id)
-- Question de gestion : combien de chiffre d'affaires un produit a-t-il genere ?
-- La cle primaire (commande_id, produit_id) ne sert pas quand on cherche par produit seul.
-- ============================================================
PROMPT ============ INDEX 1 : AVANT ============
EXPLAIN PLAN SET STATEMENT_ID = 'I1_AVANT' FOR
  SELECT COUNT(*), SUM(quantite * prix_unitaire) FROM ligne_commande WHERE produit_id = &pid;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'I1_AVANT', 'BASIC +COST +ROWS'));
SELECT COUNT(*), SUM(quantite * prix_unitaire) FROM ligne_commande WHERE produit_id = &pid;
SELECT COUNT(*), SUM(quantite * prix_unitaire) FROM ligne_commande WHERE produit_id = &pid;

CREATE INDEX idx_ligne_produit ON ligne_commande (produit_id) TABLESPACE ts_ecom;
BEGIN DBMS_STATS.GATHER_TABLE_STATS(USER, 'LIGNE_COMMANDE', cascade => TRUE, degree => 2); END;
/
PROMPT ============ INDEX 1 : APRES ============
EXPLAIN PLAN SET STATEMENT_ID = 'I1_APRES' FOR
  SELECT COUNT(*), SUM(quantite * prix_unitaire) FROM ligne_commande WHERE produit_id = &pid;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'I1_APRES', 'BASIC +COST +ROWS'));
SELECT COUNT(*), SUM(quantite * prix_unitaire) FROM ligne_commande WHERE produit_id = &pid;
SELECT COUNT(*), SUM(quantite * prix_unitaire) FROM ligne_commande WHERE produit_id = &pid;

-- ============================================================
-- INDEX 2 : commande(acheteur_id, date_commande)
-- Question de gestion : historique recent des commandes d'un acheteur (ecran "Mes commandes").
-- Index composite : egalite sur acheteur_id puis plage sur date_commande.
-- ============================================================
PROMPT ============ INDEX 2 : AVANT ============
EXPLAIN PLAN SET STATEMENT_ID = 'I2_AVANT' FOR
  SELECT COUNT(*), SUM(total) FROM commande
  WHERE acheteur_id = &aid AND date_commande >= TIMESTAMP '2026-06-01 00:00:00';
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'I2_AVANT', 'BASIC +COST +ROWS'));
SELECT COUNT(*), SUM(total) FROM commande WHERE acheteur_id = &aid AND date_commande >= TIMESTAMP '2026-06-01 00:00:00';
SELECT COUNT(*), SUM(total) FROM commande WHERE acheteur_id = &aid AND date_commande >= TIMESTAMP '2026-06-01 00:00:00';

CREATE INDEX idx_commande_acheteur_date ON commande (acheteur_id, date_commande) TABLESPACE ts_ecom;
BEGIN DBMS_STATS.GATHER_TABLE_STATS(USER, 'COMMANDE', cascade => TRUE, degree => 2); END;
/
PROMPT ============ INDEX 2 : APRES ============
EXPLAIN PLAN SET STATEMENT_ID = 'I2_APRES' FOR
  SELECT COUNT(*), SUM(total) FROM commande
  WHERE acheteur_id = &aid AND date_commande >= TIMESTAMP '2026-06-01 00:00:00';
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'I2_APRES', 'BASIC +COST +ROWS'));
SELECT COUNT(*), SUM(total) FROM commande WHERE acheteur_id = &aid AND date_commande >= TIMESTAMP '2026-06-01 00:00:00';
SELECT COUNT(*), SUM(total) FROM commande WHERE acheteur_id = &aid AND date_commande >= TIMESTAMP '2026-06-01 00:00:00';

-- ============================================================
-- INDEX 3 : controle_auto(produit_id)
-- Question de gestion : pourquoi ce produit a-t-il ete refuse ? (ecran du superviseur)
-- ============================================================
PROMPT ============ INDEX 3 : AVANT ============
EXPLAIN PLAN SET STATEMENT_ID = 'I3_AVANT' FOR
  SELECT resultat, COUNT(*), SUM(points_perdus) FROM controle_auto WHERE produit_id = &pid2 GROUP BY resultat;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'I3_AVANT', 'BASIC +COST +ROWS'));
SELECT resultat, COUNT(*), SUM(points_perdus) FROM controle_auto WHERE produit_id = &pid2 GROUP BY resultat;
SELECT resultat, COUNT(*), SUM(points_perdus) FROM controle_auto WHERE produit_id = &pid2 GROUP BY resultat;

CREATE INDEX idx_controle_produit ON controle_auto (produit_id) TABLESPACE ts_ecom;
BEGIN DBMS_STATS.GATHER_TABLE_STATS(USER, 'CONTROLE_AUTO', cascade => TRUE, degree => 2); END;
/
PROMPT ============ INDEX 3 : APRES ============
EXPLAIN PLAN SET STATEMENT_ID = 'I3_APRES' FOR
  SELECT resultat, COUNT(*), SUM(points_perdus) FROM controle_auto WHERE produit_id = &pid2 GROUP BY resultat;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'I3_APRES', 'BASIC +COST +ROWS'));
SELECT resultat, COUNT(*), SUM(points_perdus) FROM controle_auto WHERE produit_id = &pid2 GROUP BY resultat;
SELECT resultat, COUNT(*), SUM(points_perdus) FROM controle_auto WHERE produit_id = &pid2 GROUP BY resultat;

-- ------------------------------------------------------------
-- Recapitulatif : taille des index crees et des tables (a citer dans le rapport)
-- ------------------------------------------------------------
PROMPT ============ TAILLES ============
SELECT segment_name, segment_type, ROUND(bytes / 1024 / 1024, 1) AS mo
FROM   user_segments
WHERE  segment_name IN ('LIGNE_COMMANDE', 'COMMANDE', 'CONTROLE_AUTO',
                        'IDX_LIGNE_PRODUIT', 'IDX_COMMANDE_ACHETEUR_DATE', 'IDX_CONTROLE_PRODUIT')
ORDER  BY bytes DESC;

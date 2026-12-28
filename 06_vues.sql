-- ============================================================
-- 06_vues.sql  (Personne A)
-- A executer en ECOM_OWNER apres 03_donnees.sql.
-- Contenu : contexte applicatif (SYS_CONTEXT), 5 vues, 2 vues materialisees,
--           travail planifie de rafraichissement, preuves (FAST ON COMMIT, STALENESS).
--
-- Vues exigees par la professeure :
--   1. v_utilisateur_public  : MASQUE les colonnes sensibles (mdp_hash, mdp_sel)
--   2. v_produit_accepte     : WITH CHECK OPTION
--   3. v_mes_commandes (+ v_mes_produits, v_ma_file_revision) : chaque utilisateur
--      ne voit que SES lignes, grace a SYS_CONTEXT('ECOM_CTX', 'UTILISATEUR_ID')
-- Vues materialisees :
--   mv_produits_par_boutique : REFRESH FAST ON COMMIT (journal de vue sur produit)
--   mv_ca_mensuel            : REFRESH COMPLETE ON DEMAND (travail planifie) + preuve STALENESS
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
WHENEVER SQLERROR EXIT SQL.SQLCODE

-- ------------------------------------------------------------
-- 1. Contexte applicatif : l'API (compte ecom_app) declare l'utilisateur connecte apres
--    avoir verifie son mot de passe. Seul le package pkg_ctx peut ecrire dans le contexte.
-- ------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_ctx AS
  PROCEDURE definir_utilisateur(p_utilisateur_id IN NUMBER);
  PROCEDURE effacer;
END pkg_ctx;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY pkg_ctx AS
  PROCEDURE definir_utilisateur(p_utilisateur_id IN NUMBER) IS
    v_role utilisateur.role_app%TYPE;
  BEGIN
    BEGIN
      SELECT role_app INTO v_role FROM utilisateur
      WHERE  utilisateur_id = p_utilisateur_id AND statut = 'ACTIF';
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20004, 'Identifiants invalides');
    END;
    DBMS_SESSION.SET_CONTEXT('ECOM_CTX', 'UTILISATEUR_ID', TO_CHAR(p_utilisateur_id));
    DBMS_SESSION.SET_CONTEXT('ECOM_CTX', 'ROLE_APP', v_role);
    -- identifiant lisible dans l'audit et dans SYS_CONTEXT('USERENV','CLIENT_IDENTIFIER')
    DBMS_SESSION.SET_IDENTIFIER('utilisateur#' || p_utilisateur_id);
  END definir_utilisateur;

  PROCEDURE effacer IS
  BEGIN
    DBMS_SESSION.CLEAR_CONTEXT('ECOM_CTX');
    DBMS_SESSION.CLEAR_IDENTIFIER;
  END effacer;
END pkg_ctx;
/
SHOW ERRORS

CREATE OR REPLACE CONTEXT ecom_ctx USING ecom_owner.pkg_ctx;

-- ------------------------------------------------------------
-- 2. Les vues
-- ------------------------------------------------------------
-- 2.1 Vue qui MASQUE les colonnes sensibles
CREATE OR REPLACE VIEW v_utilisateur_public AS
  SELECT utilisateur_id, email, nom_complet, telephone, role_app, statut, date_creation
  FROM   utilisateur;

-- 2.2 Vue WITH CHECK OPTION : on ne peut rien inserer ou modifier par cette vue qui sorte
--     de l'ensemble des produits acceptes
CREATE OR REPLACE VIEW v_produit_accepte AS
  SELECT produit_id, boutique_id, categorie_id, nom, description, prix, stock, statut, date_creation
  FROM   produit
  WHERE  statut = 'ACCEPTE'
  WITH CHECK OPTION CONSTRAINT ck_vue_produit_accepte;

-- 2.3 Vues FILTREES PAR SYS_CONTEXT : chacun ne voit que ses propres lignes
--     (si le contexte n'est pas defini, TO_NUMBER(NULL) = NULL : aucune ligne)
CREATE OR REPLACE VIEW v_mes_commandes AS
  SELECT commande_id, acheteur_id, date_commande, statut, total
  FROM   commande
  WHERE  acheteur_id = TO_NUMBER(SYS_CONTEXT('ECOM_CTX', 'UTILISATEUR_ID'));

CREATE OR REPLACE VIEW v_mes_produits AS
  SELECT p.produit_id, p.boutique_id, b.nom AS boutique, p.nom, p.prix, p.stock, p.statut
  FROM   produit p JOIN boutique b ON b.boutique_id = p.boutique_id
  WHERE  b.vendeur_id = TO_NUMBER(SYS_CONTEXT('ECOM_CTX', 'UTILISATEUR_ID'));

CREATE OR REPLACE VIEW v_ma_file_revision AS
  SELECT r.revision_id, r.superviseur_id,
         CASE WHEN r.produit_id IS NOT NULL THEN 'PRODUIT' ELSE 'VENDEUR' END AS type_cas,
         r.produit_id, r.demande_id, p.nom AS nom_produit, r.date_assignation
  FROM   revision_manuelle r
  LEFT JOIN produit p ON p.produit_id = r.produit_id
  WHERE  r.statut_revision = 'ASSIGNEE'
  AND    r.superviseur_id = TO_NUMBER(SYS_CONTEXT('ECOM_CTX', 'UTILISATEUR_ID'));

-- ------------------------------------------------------------
-- 3. Vue materialisee no 1 : REFRESH FAST ON COMMIT (stock et produits par boutique et statut)
--    Le journal de vue (MATERIALIZED VIEW LOG) memorise les changements de produit ;
--    a chaque COMMIT, Oracle applique seulement ces changements a la vue.
--    Regles d'une vue agregee rafraichie en mode FAST : COUNT(*) present, et un COUNT(col)
--    pour chaque SUM(col).
-- ------------------------------------------------------------
BEGIN EXECUTE IMMEDIATE 'DROP MATERIALIZED VIEW mv_produits_par_boutique'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP MATERIALIZED VIEW LOG ON produit'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
CREATE MATERIALIZED VIEW LOG ON produit
  WITH ROWID, SEQUENCE (boutique_id, statut, stock) INCLUDING NEW VALUES;

CREATE MATERIALIZED VIEW mv_produits_par_boutique
  BUILD IMMEDIATE
  REFRESH FAST ON COMMIT
AS
  SELECT boutique_id, statut,
         COUNT(*)     AS nb_produits,
         COUNT(stock) AS nb_stock,
         SUM(stock)   AS stock_total
  FROM   produit
  GROUP  BY boutique_id, statut;

-- ------------------------------------------------------------
-- 4. Vue materialisee no 2 : tableau de bord du chiffre d'affaires, ON DEMAND
--    rafraichie par un travail planifie (tous les jours a 02:00)
-- ------------------------------------------------------------
BEGIN EXECUTE IMMEDIATE 'DROP MATERIALIZED VIEW mv_ca_mensuel'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
CREATE MATERIALIZED VIEW mv_ca_mensuel
  BUILD IMMEDIATE
  REFRESH COMPLETE ON DEMAND
AS
  SELECT TRUNC(date_commande, 'MM') AS mois,
         COUNT(*)                   AS nb_commandes,
         SUM(total)                 AS chiffre_affaires
  FROM   commande
  WHERE  statut <> 'ANNULEE'
  GROUP  BY TRUNC(date_commande, 'MM');

BEGIN
  BEGIN DBMS_SCHEDULER.DROP_JOB('JOB_REFRESH_MV_CA', force => TRUE); EXCEPTION WHEN OTHERS THEN NULL; END;
  DBMS_SCHEDULER.CREATE_JOB(
    job_name        => 'JOB_REFRESH_MV_CA',
    job_type        => 'PLSQL_BLOCK',
    job_action      => 'BEGIN DBMS_MVIEW.REFRESH(''MV_CA_MENSUEL'', ''C''); END;',
    start_date      => SYSTIMESTAMP,
    repeat_interval => 'FREQ=DAILY; BYHOUR=2; BYMINUTE=0; BYSECOND=0',
    enabled         => TRUE,
    comments        => 'Rafraichissement quotidien du tableau de bord du chiffre d''affaires');
END;
/

-- ------------------------------------------------------------
-- 5. PREUVES (a montrer au jury)
-- ------------------------------------------------------------
PROMPT === Etat des vues materialisees ===
COLUMN mview_name FORMAT A28
SELECT mview_name, refresh_mode, refresh_method, staleness, TO_CHAR(last_refresh_date, 'YYYY-MM-DD HH24:MI:SS') AS dernier_rafraichissement
FROM   user_mviews;

PROMPT === Preuve 1 : FAST ON COMMIT (la vue suit sans rafraichissement manuel) ===
COLUMN pid NEW_VALUE pid NOPRINT
COLUMN bid NEW_VALUE bid NOPRINT
SELECT produit_id AS pid, boutique_id AS bid FROM produit WHERE statut = 'ACCEPTE' ORDER BY produit_id FETCH FIRST 1 ROW ONLY;
SELECT stock_total AS stock_avant FROM mv_produits_par_boutique WHERE boutique_id = &bid AND statut = 'ACCEPTE';
UPDATE produit SET stock = stock + 1000 WHERE produit_id = &pid;
COMMIT;
SELECT stock_total AS stock_apres_commit FROM mv_produits_par_boutique WHERE boutique_id = &bid AND statut = 'ACCEPTE';
UPDATE produit SET stock = stock - 1000 WHERE produit_id = &pid;
COMMIT;

PROMPT === Preuve 2 : STALENESS de la vue ON DEMAND ===
SELECT mview_name, staleness FROM user_mviews WHERE mview_name = 'MV_CA_MENSUEL';
INSERT INTO commande (acheteur_id, date_commande, statut, total)
  SELECT MIN(utilisateur_id), SYSTIMESTAMP, 'CONFIRMEE', 1000 FROM utilisateur WHERE role_app = 'ACHETEUR';
COMMIT;
SELECT 'apres une nouvelle commande' AS moment, mview_name, staleness FROM user_mviews WHERE mview_name = 'MV_CA_MENSUEL';
-- Preuve la plus parlante : la vue materialisee a UNE commande de retard sur la table.
SELECT 'avant rafraichissement' AS moment, 'vue materialisee' AS source, SUM(nb_commandes) AS nb_commandes FROM mv_ca_mensuel
UNION ALL
SELECT 'avant rafraichissement', 'table commande', COUNT(*) FROM commande WHERE statut <> 'ANNULEE';
EXEC DBMS_MVIEW.REFRESH('MV_CA_MENSUEL', 'C');
SELECT 'apres rafraichissement' AS moment, mview_name, staleness FROM user_mviews WHERE mview_name = 'MV_CA_MENSUEL';
SELECT 'apres rafraichissement' AS moment, 'vue materialisee' AS source, SUM(nb_commandes) AS nb_commandes FROM mv_ca_mensuel
UNION ALL
SELECT 'apres rafraichissement', 'table commande', COUNT(*) FROM commande WHERE statut <> 'ANNULEE';
-- Nettoyage de la commande de test
DELETE FROM commande WHERE statut = 'CONFIRMEE' AND total = 1000 AND date_commande >= SYSTIMESTAMP - INTERVAL '1' HOUR
  AND NOT EXISTS (SELECT 1 FROM ligne_commande l WHERE l.commande_id = commande.commande_id);
COMMIT;
EXEC DBMS_MVIEW.REFRESH('MV_CA_MENSUEL', 'C');

PROMPT === Travail planifie ===
SELECT job_name, enabled, repeat_interval FROM user_scheduler_jobs;

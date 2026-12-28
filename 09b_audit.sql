-- ============================================================
-- 09b_audit.sql  (Personne A)
-- A executer en SYSDBA, connecte a la PDB du projet, APRES 02_tables.sql.
--   sqlplus sys/<mdp>@//localhost:1521/FREEPDB1 as sysdba @09b_audit.sql
-- Audit unifie (Unified Auditing) : 3 strategies
--   pol_ecom_donnees_sensibles : modifications des donnees sensibles
--   pol_ecom_acces_refuses     : tentatives d'acces refusees aux tables sensibles
--   pol_ecom_connexions_echec  : connexions echouees des comptes du projet
-- ============================================================
SET LINESIZE 220
SET PAGESIZE 60
WHENEVER SQLERROR CONTINUE

-- Rejouable : on retire les anciennes strategies si elles existent
BEGIN EXECUTE IMMEDIATE 'NOAUDIT POLICY pol_ecom_donnees_sensibles'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP AUDIT POLICY pol_ecom_donnees_sensibles'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'NOAUDIT POLICY pol_ecom_acces_refuses'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP AUDIT POLICY pol_ecom_acces_refuses'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'NOAUDIT POLICY pol_ecom_connexions_echec'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP AUDIT POLICY pol_ecom_connexions_echec'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

WHENEVER SQLERROR EXIT SQL.SQLCODE

CREATE AUDIT POLICY pol_ecom_donnees_sensibles
  ACTIONS UPDATE ON ecom_owner.utilisateur,
          UPDATE ON ecom_owner.vendeur,
          UPDATE ON ecom_owner.parametre_validation,
          INSERT ON ecom_owner.regle_validation,
          UPDATE ON ecom_owner.regle_validation,
          DELETE ON ecom_owner.regle_validation,
          UPDATE ON ecom_owner.historique_decision,
          DELETE ON ecom_owner.historique_decision;
AUDIT POLICY pol_ecom_donnees_sensibles;

CREATE AUDIT POLICY pol_ecom_acces_refuses
  ACTIONS SELECT ON ecom_owner.utilisateur,
          SELECT ON ecom_owner.vendeur,
          SELECT ON ecom_owner.historique_decision,
          DELETE ON ecom_owner.produit,
          DELETE ON ecom_owner.commande;
AUDIT POLICY pol_ecom_acces_refuses WHENEVER NOT SUCCESSFUL;

CREATE AUDIT POLICY pol_ecom_connexions_echec ACTIONS LOGON;
AUDIT POLICY pol_ecom_connexions_echec
  BY ecom_owner, ecom_app, u_acheteur, u_vendeur, u_superviseur, u_directeur
  WHENEVER NOT SUCCESSFUL;

PROMPT === Strategies d'audit actives ===
COLUMN policy_name FORMAT A32
COLUMN entity_name FORMAT A20
SELECT policy_name, enabled_option, entity_name, success, failure
FROM   audit_unified_enabled_policies
WHERE  policy_name LIKE 'POL_ECOM%'
ORDER  BY policy_name;

-- ------------------------------------------------------------
-- Pour LIRE l'audit apres vos tests (execute en SYSDBA) :
--   EXEC DBMS_AUDIT_MGMT.FLUSH_UNIFIED_AUDIT_TRAIL;
--   SELECT TO_CHAR(event_timestamp,'HH24:MI:SS') AS heure, dbusername, action_name,
--          object_schema, object_name, return_code, client_identifier
--   FROM   unified_audit_trail
--   WHERE  object_schema = 'ECOM_OWNER' OR unified_audit_policies LIKE '%POL_ECOM%'
--   ORDER  BY event_timestamp DESC FETCH FIRST 20 ROWS ONLY;
-- return_code 0 = reussi ; 942 = table inexistante pour cet utilisateur ; 1031 = privileges insuffisants.
-- ------------------------------------------------------------

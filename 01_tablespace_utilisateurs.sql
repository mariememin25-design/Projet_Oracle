-- ============================================================
-- 01_tablespace_utilisateurs.sql
-- Projet : Plateforme e-commerce multi-vendeurs a validation automatique
-- A executer en SYSDBA, connecte a la PDB VIDE (ex. FREEPDB1) :
--   sqlplus sys/<mdp>@//localhost:1521/FREEPDB1 as sysdba @01_tablespace_utilisateurs.sql
-- Prerequis : copier 00_config.sql.example en 00_config.sql (mots de passe).
-- ============================================================
WHENEVER SQLERROR EXIT SQL.SQLCODE
SET ECHO ON
SET SERVEROUTPUT ON
@@00_config.sql

-- ------------------------------------------------------------
-- 1. Tablespace propre au projet.
--    Le dossier du fichier de donnees est deduit automatiquement de celui du tablespace SYSTEM
--    de la PDB courante (fonctionne sur XE, Free, Windows ou Linux, avec ou sans OMF).
-- ------------------------------------------------------------
DECLARE
  v_chemin VARCHAR2(512);
  v_sep    VARCHAR2(1);
  v_dossier VARCHAR2(512);
BEGIN
  SELECT file_name INTO v_chemin
    FROM dba_data_files
   WHERE tablespace_name = 'SYSTEM' AND ROWNUM = 1;
  v_sep := CASE WHEN INSTR(v_chemin, '\') > 0 THEN '\' ELSE '/' END;
  v_dossier := SUBSTR(v_chemin, 1, INSTR(v_chemin, v_sep, -1));
  EXECUTE IMMEDIATE 'CREATE TABLESPACE ts_ecom DATAFILE ''' || v_dossier || 'ts_ecom01.dbf'' '
    || 'SIZE 300M AUTOEXTEND ON NEXT 100M MAXSIZE 3G '
    || 'EXTENT MANAGEMENT LOCAL SEGMENT SPACE MANAGEMENT AUTO';
  DBMS_OUTPUT.PUT_LINE('Tablespace ts_ecom cree dans ' || v_dossier);
END;
/

-- ------------------------------------------------------------
-- 2. Profils (mots de passe et sessions)
--    pf_ecom_app   : comptes applicatifs et metiers
--    pf_ecom_admin : proprietaire du schema (connexion rare, tres surveillee)
-- ------------------------------------------------------------
CREATE PROFILE pf_ecom_app LIMIT
  FAILED_LOGIN_ATTEMPTS  5
  PASSWORD_LOCK_TIME     1/24
  PASSWORD_LIFE_TIME     90
  PASSWORD_GRACE_TIME    7
  PASSWORD_REUSE_TIME    365
  PASSWORD_REUSE_MAX     5
  SESSIONS_PER_USER      20
  IDLE_TIME              30
  CONNECT_TIME           480;

CREATE PROFILE pf_ecom_admin LIMIT
  FAILED_LOGIN_ATTEMPTS  3
  PASSWORD_LOCK_TIME     1
  PASSWORD_LIFE_TIME     60
  PASSWORD_REUSE_TIME    365
  PASSWORD_REUSE_MAX     10
  SESSIONS_PER_USER      3
  IDLE_TIME              15
  CONNECT_TIME           240;

-- ------------------------------------------------------------
-- 3. Schema proprietaire : possede les objets, JAMAIS utilise par l'application
-- ------------------------------------------------------------
CREATE USER ecom_owner IDENTIFIED BY "&pwd_owner"
  DEFAULT TABLESPACE ts_ecom
  TEMPORARY TABLESPACE temp
  QUOTA UNLIMITED ON ts_ecom
  PROFILE pf_ecom_admin;

-- Droits directs (les roles ne comptent pas dans les procedures stockees)
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE,
      CREATE PROCEDURE, CREATE TRIGGER, CREATE TYPE, CREATE SYNONYM,
      CREATE MATERIALIZED VIEW, CREATE JOB, CREATE ANY CONTEXT
  TO ecom_owner;
GRANT ON COMMIT REFRESH TO ecom_owner;
-- hachage SHA-256 + sel
GRANT EXECUTE ON SYS.DBMS_CRYPTO     TO ecom_owner;
GRANT EXECUTE ON SYS.DBMS_SCHEDULER  TO ecom_owner;
GRANT EXECUTE ON SYS.DBMS_STATS      TO ecom_owner;
GRANT EXECUTE ON SYS.DBMS_SESSION    TO ecom_owner;
-- generation des donnees
GRANT EXECUTE ON SYS.DBMS_RANDOM     TO ecom_owner;
-- lire USER_SEGMENTS, plans, etc.
GRANT SELECT_CATALOG_ROLE            TO ecom_owner;
-- EXPLAIN PLAN / DBMS_XPLAN
GRANT ADVISOR                        TO ecom_owner;

-- ------------------------------------------------------------
-- 4. Roles metier (les droits sur vues et package sont donnes dans le script securite,
--    une fois les objets crees). 4 profils => 4 roles.
-- ------------------------------------------------------------
CREATE ROLE r_acheteur;
CREATE ROLE r_vendeur;
CREATE ROLE r_superviseur;
CREATE ROLE r_directeur;

-- ------------------------------------------------------------
-- 5. Utilisateurs : 1 par profil + 1 compte technique pour l'API
--    Aucun quota, aucun droit de creation : lecture des vues et EXECUTE du package seulement.
-- ------------------------------------------------------------
CREATE USER u_acheteur    IDENTIFIED BY "&pwd_acheteur"    DEFAULT TABLESPACE ts_ecom PROFILE pf_ecom_app;
CREATE USER u_vendeur     IDENTIFIED BY "&pwd_vendeur"     DEFAULT TABLESPACE ts_ecom PROFILE pf_ecom_app;
CREATE USER u_superviseur IDENTIFIED BY "&pwd_superviseur" DEFAULT TABLESPACE ts_ecom PROFILE pf_ecom_app;
CREATE USER u_directeur   IDENTIFIED BY "&pwd_directeur"   DEFAULT TABLESPACE ts_ecom PROFILE pf_ecom_app;
CREATE USER ecom_app      IDENTIFIED BY "&pwd_app"         DEFAULT TABLESPACE ts_ecom PROFILE pf_ecom_app;

GRANT CREATE SESSION TO u_acheteur, u_vendeur, u_superviseur, u_directeur, ecom_app;
GRANT r_acheteur    TO u_acheteur;
GRANT r_vendeur     TO u_vendeur;
GRANT r_superviseur TO u_superviseur;
GRANT r_directeur   TO u_directeur;
-- ecom_app recevra EXECUTE sur les packages et SELECT sur les vues (script securite).

-- ------------------------------------------------------------
-- 6. Verification
-- ------------------------------------------------------------
SELECT username, profile, default_tablespace
FROM   dba_users
WHERE  username IN ('ECOM_OWNER','ECOM_APP','U_ACHETEUR','U_VENDEUR','U_SUPERVISEUR','U_DIRECTEUR')
ORDER  BY username;

SELECT tablespace_name, username, max_bytes
FROM   dba_ts_quotas WHERE username = 'ECOM_OWNER';

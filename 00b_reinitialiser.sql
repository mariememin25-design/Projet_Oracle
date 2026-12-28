-- ============================================================
-- 00b_reinitialiser.sql : SUPPRIME tout le projet (utilisateurs, tables, tablespace, profils)
-- pour repartir de zero. A lancer en SYSDBA dans la PDB. Sans danger si rien n'existe encore.
-- ATTENTION : toutes les donnees du projet sont perdues.
-- ============================================================
SET SERVEROUTPUT ON
DECLARE
  PROCEDURE ex(p_sql VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
    DBMS_OUTPUT.PUT_LINE('OK  : ' || p_sql);
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('--  : ' || p_sql || '  (' || SQLERRM || ')');
  END;
BEGIN
  FOR u IN (SELECT username FROM dba_users
             WHERE username IN ('ECOM_OWNER','ECOM_APP','U_ACHETEUR','U_VENDEUR','U_SUPERVISEUR','U_DIRECTEUR')) LOOP
    FOR s IN (SELECT sid, serial# FROM v$session WHERE username = u.username) LOOP
      ex('ALTER SYSTEM KILL SESSION ''' || s.sid || ',' || s.serial# || ''' IMMEDIATE');
    END LOOP;
    ex('DROP USER ' || u.username || ' CASCADE');
  END LOOP;
  FOR r IN (SELECT role FROM dba_roles WHERE role IN ('R_ACHETEUR','R_VENDEUR','R_SUPERVISEUR','R_DIRECTEUR')) LOOP
    ex('DROP ROLE ' || r.role);
  END LOOP;
  ex('DROP PROFILE pf_ecom_app');
  ex('DROP PROFILE pf_ecom_admin');
  ex('DROP TABLESPACE ts_ecom INCLUDING CONTENTS AND DATAFILES');
END;
/

-- ============================================================
-- 09_securite.sql  (Personne A)
-- A executer en ECOM_OWNER, APRES 06_vues.sql ET 07_packages.sql (et les packages
-- ajoutes ensuite par la Personne B : le script donne EXECUTE sur TOUS les packages
-- du schema, il peut donc etre rejoue apres chaque nouveau package).
--
-- Principe du moindre privilege :
--  * ecom_owner (proprietaire) n'est JAMAIS utilise par l'application.
--  * ecom_app (compte technique de l'API) : EXECUTE sur les packages, SELECT sur les
--    vues et vues materialisees. AUCUN acces aux tables.
--  * 4 roles metier (un utilisateur par profil) : SELECT sur quelques vues seulement.
-- Les profils (mots de passe, sessions) sont crees dans 01_tablespace_utilisateurs.sql.
-- L'audit est dans 09b_audit.sql (a executer en SYSDBA).
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
WHENEVER SQLERROR EXIT SQL.SQLCODE

-- ------------------------------------------------------------
-- 1. Compte technique de l'API : EXECUTE sur tous les packages, SELECT sur les vues
-- ------------------------------------------------------------
BEGIN
  FOR p IN (SELECT object_name FROM user_objects WHERE object_type = 'PACKAGE') LOOP
    EXECUTE IMMEDIATE 'GRANT EXECUTE ON ' || p.object_name || ' TO ecom_app';
  END LOOP;
  FOR v IN (SELECT view_name AS nom FROM user_views
            UNION ALL SELECT mview_name FROM user_mviews) LOOP
    EXECUTE IMMEDIATE 'GRANT SELECT ON ' || v.nom || ' TO ecom_app';
  END LOOP;
END;
/

-- ------------------------------------------------------------
-- 2. Roles metier : uniquement des vues (jamais les tables)
-- ------------------------------------------------------------
GRANT SELECT ON v_produit_accepte          TO r_acheteur;

GRANT SELECT ON v_produit_accepte          TO r_vendeur;
GRANT SELECT ON v_mes_produits             TO r_vendeur;

GRANT SELECT ON v_ma_file_revision         TO r_superviseur;
GRANT SELECT ON v_produit_accepte          TO r_superviseur;

GRANT SELECT ON v_utilisateur_public       TO r_directeur;
GRANT SELECT ON v_produit_accepte          TO r_directeur;
GRANT SELECT ON mv_ca_mensuel              TO r_directeur;
GRANT SELECT ON mv_produits_par_boutique   TO r_directeur;

-- ------------------------------------------------------------
-- 3. Verification : droits recus par chaque compte (a montrer au jury)
-- ------------------------------------------------------------
PROMPT === Droits de ecom_app (aucune table) ===
COLUMN grantee FORMAT A16
COLUMN table_name FORMAT A30
COLUMN privilege FORMAT A10
SELECT grantee, table_name, privilege FROM user_tab_privs_made
WHERE  grantee = 'ECOM_APP' ORDER BY privilege, table_name;

PROMPT === Droits des roles metier ===
SELECT grantee, table_name, privilege FROM user_tab_privs_made
WHERE  grantee LIKE 'R\_%' ESCAPE '\' ORDER BY grantee, table_name;

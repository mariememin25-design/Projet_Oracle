-- ============================================================
-- run_all.sql : recree TOUT le projet dans une PDB vide, sans intervention.
-- Usage (depuis le dossier des scripts) :  sqlplus /nolog @run_all.sql
-- Prerequis : 00_config.sql (copie de 00_config.sql.example).
-- Decommentez chaque ligne au fur et a mesure que le script existe.
--
-- ORDRE ET PROPRIETAIRES (pour eviter les conflits entre A et B) :
--   01 02          : socle commun (fait)
--   03 03b 04 05 06 : Personne A  (donnees, index, requetes, vues)
--   07 07c 07d 08  : Personne B  (packages, declencheurs + job planifie)
--   09 09b         : Personne A  (securite : droits, audit)
--   10a 10c        : Personne A  (tests de la base) ; 07b + tests B : Personne B
-- Chacune ne modifie QUE ses propres fichiers.
-- ============================================================
WHENEVER SQLERROR EXIT SQL.SQLCODE
@@00_config.sql

CONNECT sys/"&pwd_sys"@&cs AS SYSDBA
@@01_tablespace_utilisateurs.sql

CONNECT ecom_owner/"&pwd_owner"@&cs
@@02_tables.sql
@@03_donnees.sql
@@03b_ajustements_donnees.sql
@@04_index.sql
@@05_requetes.sql
@@06_vues.sql
@@07_packages.sql
@@07c_pkg_admin.sql       
-- @@07d_pkg_commande.sql     (Personne B)
-- @@08_declencheurs_job.sql  (Personne B)
@@09_securite.sql

CONNECT sys/"&pwd_sys"@&cs AS SYSDBA
@@09b_audit.sql

CONNECT ecom_owner/"&pwd_owner"@&cs
@@07b_test_rapide.sql
@@10a_tests_base.sql

PROMPT === Projet recree avec succes ===
EXIT

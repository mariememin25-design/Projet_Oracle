-- ============================================================
-- 09c_tests_securite.sql  (Personne A)
-- Tests d'acces REFUSES et ACCEPTES. A lancer apres 09_securite.sql :
--   sqlplus /nolog @09c_tests_securite.sql
-- Les erreurs ORA-xxxxx affichees sont ATTENDUES : c'est la preuve que la securite fonctionne.
-- Pour chaque test, le commentaire dit le resultat attendu.
-- ============================================================
SET LINESIZE 200
SET PAGESIZE 60
SET VERIFY OFF
WHENEVER SQLERROR CONTINUE
@@00_config.sql

PROMPT
PROMPT ############ 1. Compte technique ecom_app : aucun acces direct aux tables ############
CONNECT ecom_app/"&pwd_app"@&cs
PROMPT -- attendu : ORA-00942 (la table est invisible pour ce compte)
SELECT COUNT(*) FROM ecom_owner.utilisateur;
PROMPT -- attendu : ORA-00942
DELETE FROM ecom_owner.produit;
PROMPT -- attendu : OK (la vue est autorisee)
SELECT COUNT(*) AS nb_utilisateurs FROM ecom_owner.v_utilisateur_public;
PROMPT -- attendu : ORA-00904 (les colonnes mdp_hash et mdp_sel n'existent pas dans la vue)
SELECT mdp_hash FROM ecom_owner.v_utilisateur_public;

PROMPT
PROMPT ############ 2. Contexte : chaque utilisateur ne voit que ses lignes ############
COLUMN aid NEW_VALUE aid NOPRINT
COLUMN aid2 NEW_VALUE aid2 NOPRINT
SELECT MIN(utilisateur_id) AS aid  FROM ecom_owner.v_utilisateur_public WHERE role_app = 'ACHETEUR';
SELECT MIN(utilisateur_id) + 1 AS aid2 FROM ecom_owner.v_utilisateur_public WHERE role_app = 'ACHETEUR';
PROMPT -- attendu : 0 ligne (le contexte n'est pas defini)
SELECT COUNT(*) AS commandes_sans_contexte FROM ecom_owner.v_mes_commandes;
EXEC ecom_owner.pkg_ctx.definir_utilisateur(&aid);
PROMPT -- acheteur 1 : ses commandes seulement
SELECT COUNT(*) AS commandes_acheteur_1, MIN(acheteur_id) AS min_acheteur, MAX(acheteur_id) AS max_acheteur FROM ecom_owner.v_mes_commandes;
EXEC ecom_owner.pkg_ctx.definir_utilisateur(&aid2);
PROMPT -- acheteur 2 : d'autres commandes (min = max = son identifiant)
SELECT COUNT(*) AS commandes_acheteur_2, MIN(acheteur_id) AS min_acheteur, MAX(acheteur_id) AS max_acheteur FROM ecom_owner.v_mes_commandes;
PROMPT -- attendu : ORA-20004 (utilisateur inexistant : le contexte ne se laisse pas truquer)
EXEC ecom_owner.pkg_ctx.definir_utilisateur(-1);
PROMPT -- attendu : ORA-01031 (seul le package pkg_ctx peut ecrire dans le contexte, pas ecom_app)
EXEC DBMS_SESSION.SET_CONTEXT('ECOM_CTX', 'UTILISATEUR_ID', '1');

PROMPT
PROMPT ############ 3. Utilisateur acheteur (role r_acheteur) ############
CONNECT u_acheteur/"&pwd_acheteur"@&cs
PROMPT -- attendu : OK (catalogue des produits acceptes)
SELECT COUNT(*) AS produits_visibles FROM ecom_owner.v_produit_accepte;
PROMPT -- attendu : ORA-01031 (SELECT autorise, mais pas DELETE)
DELETE FROM ecom_owner.v_produit_accepte WHERE ROWNUM = 1;
PROMPT -- attendu : ORA-00942 (vue reservee aux superviseurs : invisible)
SELECT * FROM ecom_owner.v_ma_file_revision;
PROMPT -- attendu : ORA-00942 (table invisible)
SELECT * FROM ecom_owner.produit;
PROMPT -- attendu : ORA-01031 (aucun droit de creation)
CREATE TABLE pirate (x NUMBER);

PROMPT
PROMPT ############ 4. Utilisateur superviseur et directeur ############
CONNECT u_superviseur/"&pwd_superviseur"@&cs
PROMPT -- attendu : OK (file vide car pas de contexte), puis ORA-00942 sur le tableau de bord reserve au directeur
SELECT COUNT(*) AS ma_file FROM ecom_owner.v_ma_file_revision;
SELECT * FROM ecom_owner.mv_ca_mensuel;
CONNECT u_directeur/"&pwd_directeur"@&cs
PROMPT -- attendu : OK (le directeur lit le tableau de bord)
SELECT COUNT(*) AS mois_dans_le_tableau_de_bord FROM ecom_owner.mv_ca_mensuel;

PROMPT
PROMPT ############ 5. Mots de passe haches avec sel (jamais en clair) ############
CONNECT ecom_owner/"&pwd_owner"@&cs
PROMPT -- attendu : meme mot de passe fictif pour tous, mais empreintes DIFFERENTES grace au sel
SELECT email, RAWTOHEX(mdp_sel) AS sel, SUBSTR(RAWTOHEX(mdp_hash), 1, 24) || '...' AS empreinte
FROM   utilisateur ORDER BY utilisateur_id FETCH FIRST 3 ROWS ONLY;

PROMPT
PROMPT ############ 6. Profil du proprietaire : limites de sessions et de mots de passe ############
PROMPT (les profils des autres comptes se voient en SYSDBA : SELECT * FROM dba_profiles WHERE profile LIKE 'PF_ECOM%')
SELECT resource_name, limit FROM user_password_limits
WHERE  resource_name IN ('FAILED_LOGIN_ATTEMPTS', 'PASSWORD_LIFE_TIME', 'PASSWORD_LOCK_TIME');
SELECT resource_name, limit FROM user_resource_limits
WHERE  resource_name IN ('SESSIONS_PER_USER', 'IDLE_TIME', 'CONNECT_TIME');
EXIT

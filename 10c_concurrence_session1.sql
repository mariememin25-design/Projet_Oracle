-- ============================================================
-- 10c_concurrence_session1.sql  (test d'acces concurrents, FENETRE 1)
-- Ouvrez DEUX fenetres SQL*Plus connectees en ECOM_OWNER.
-- Lancez d'abord ce script dans la fenetre 1, puis 10c_concurrence_session2.sql dans la fenetre 2
-- PENDANT que la fenetre 1 est en pause.
-- Scenario : il reste 1 seul exemplaire du produit ; deux acheteurs veulent l'acheter en meme temps.
-- Resultat attendu : la session 2 ATTEND, puis voit stock = 0 et refuse : aucune mise a jour perdue.
-- ============================================================
SET SERVEROUTPUT ON
SET VERIFY OFF
COLUMN pid NEW_VALUE pid NOPRINT
SELECT MIN(produit_id) AS pid FROM produit WHERE statut = 'ACCEPTE';
UPDATE produit SET stock = 1 WHERE produit_id = &pid;
COMMIT;
PROMPT Produit de test : &pid (stock = 1)

PROMPT [Session 1] Verrouillage de la ligne avec FOR UPDATE...
SELECT stock FROM produit WHERE produit_id = &pid FOR UPDATE;
PROMPT [Session 1] Ligne verrouillee. Lancez maintenant 10c_concurrence_session2.sql dans l'autre fenetre.
PROMPT [Session 1] Puis appuyez sur Entree ICI pour vendre l'article et faire COMMIT.
PAUSE
UPDATE produit SET stock = stock - 1 WHERE produit_id = &pid;
COMMIT;
PROMPT [Session 1] Vente faite, COMMIT effectue : le verrou est libere.

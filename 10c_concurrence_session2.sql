-- ============================================================
-- 10c_concurrence_session2.sql  (test d'acces concurrents, FENETRE 2)
-- A lancer pendant que la session 1 est en pause (voir 10c_concurrence_session1.sql).
-- ============================================================
SET SERVEROUTPUT ON
SET VERIFY OFF
SET TIMING ON
COLUMN pid NEW_VALUE pid NOPRINT
SELECT MIN(produit_id) AS pid FROM produit WHERE statut = 'ACCEPTE';
PROMPT [Session 2] Je tente de reserver le meme produit : je vais ATTENDRE le COMMIT de la session 1...
DECLARE
  v_stock produit.stock%TYPE;
BEGIN
  SELECT stock INTO v_stock FROM produit WHERE produit_id = &pid FOR UPDATE;   -- bloque ici
  IF v_stock >= 1 THEN
    UPDATE produit SET stock = stock - 1 WHERE produit_id = &pid;
    DBMS_OUTPUT.PUT_LINE('[Session 2] Vente reussie, stock restant : ' || (v_stock - 1));
  ELSE
    DBMS_OUTPUT.PUT_LINE('[Session 2] Stock insuffisant (stock = ' || v_stock || ') : vente refusee, aucune mise a jour perdue.');
  END IF;
  COMMIT;
END;
/
SELECT stock AS stock_final FROM produit WHERE produit_id = &pid;

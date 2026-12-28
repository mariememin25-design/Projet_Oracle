-- ============================================================
-- 11_verif_volumes.sql  (Personne A)
-- Compte les lignes de CHAQUE table. A lancer en ECOM_OWNER dans la base d'origine ET dans la
-- PDB restauree apres impdp : les deux listes doivent etre identiques (preuve de restauration complete).
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
DECLARE
  v_n NUMBER; v_total NUMBER := 0;
BEGIN
  FOR t IN (SELECT table_name FROM user_tables ORDER BY table_name) LOOP
    EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM ' || t.table_name INTO v_n;
    DBMS_OUTPUT.PUT_LINE(RPAD(t.table_name, 28) || LPAD(TO_CHAR(v_n, 'FM999G999G999'), 12));
    v_total := v_total + v_n;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE(RPAD('TOTAL', 28) || LPAD(TO_CHAR(v_total, 'FM999G999G999'), 12));
END;
/
SELECT object_type, COUNT(*) AS nb FROM user_objects GROUP BY object_type ORDER BY object_type;

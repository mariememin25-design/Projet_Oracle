-- ============================================================
-- 10a_tests_base.sql  (Personne A) : plan de tests de la BASE (contraintes, transactions)
-- A executer en ECOM_OWNER apres 03_donnees.sql. Rejouable. Tout est annule a la fin (ROLLBACK).
-- Pour chaque regle : un cas ACCEPTE et un cas REFUSE avec le resultat attendu et le resultat obtenu.
-- Les tests des packages (validation, superviseur) sont dans 07b_test_rapide.sql (Personne B).
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET FEEDBACK OFF
DECLARE
  v_ok PLS_INTEGER := 0; v_ko PLS_INTEGER := 0;
  v_ach NUMBER; v_prod NUMBER; v_btq NUMBER; v_cat NUMBER; v_dir NUMBER; v_cmd NUMBER;
  v_n NUMBER; v_nb_lignes NUMBER; v_stock0 NUMBER; v_stock1 NUMBER;

  PROCEDURE verif(p_regle VARCHAR2, p_cas VARCHAR2, p_attendu VARCHAR2, p_obtenu VARCHAR2) IS
  BEGIN
    IF p_attendu = p_obtenu THEN v_ok := v_ok + 1; ELSE v_ko := v_ko + 1; END IF;
    DBMS_OUTPUT.PUT_LINE(RPAD(p_regle, 6) || RPAD(p_cas, 52) || ' attendu=' || RPAD(p_attendu, 10) ||
      ' obtenu=' || RPAD(p_obtenu, 10) || CASE WHEN p_attendu = p_obtenu THEN ' PASS' ELSE ' <<<< ECHEC' END);
  END verif;
BEGIN
  SELECT MIN(utilisateur_id) INTO v_ach FROM utilisateur WHERE role_app = 'ACHETEUR' FETCH FIRST 1 ROW ONLY ;
  SELECT utilisateur_id INTO v_dir FROM utilisateur WHERE role_app = 'DIRECTEUR' FETCH FIRST 1 ROW ONLY ;
  SELECT produit_id, boutique_id, categorie_id INTO v_prod, v_btq, v_cat
  FROM   produit WHERE statut = 'ACCEPTE' ORDER BY produit_id FETCH FIRST 1 ROW ONLY;

  DBMS_OUTPUT.PUT_LINE('--- RG1 : un email = un seul compte ---');
  BEGIN
    INSERT INTO utilisateur (email, nom_complet, mdp_hash, mdp_sel, role_app)
    VALUES ('nouveau_test@exemple.mr', 'Test', HEXTORAW('00'), HEXTORAW('00'), 'ACHETEUR');
    verif('RG1', 'email nouveau', 'OK', 'OK');
  EXCEPTION WHEN OTHERS THEN verif('RG1', 'email nouveau', 'OK', TO_CHAR(SQLCODE)); END;
  BEGIN
    INSERT INTO utilisateur (email, nom_complet, mdp_hash, mdp_sel, role_app)
    VALUES ('nouveau_test@exemple.mr', 'Doublon', HEXTORAW('00'), HEXTORAW('00'), 'ACHETEUR');
    verif('RG1', 'email deja utilise', '-1', 'OK');
  EXCEPTION WHEN OTHERS THEN verif('RG1', 'email deja utilise', '-1', TO_CHAR(SQLCODE)); END;

  DBMS_OUTPUT.PUT_LINE('--- RG2 : un seul role parmi les 4 profils ---');
  BEGIN
    INSERT INTO utilisateur (email, nom_complet, mdp_hash, mdp_sel, role_app)
    VALUES ('role_invalide@exemple.mr', 'Test', HEXTORAW('00'), HEXTORAW('00'), 'ADMIN');
    verif('RG2', 'role inconnu', '-2290', 'OK');
  EXCEPTION WHEN OTHERS THEN verif('RG2', 'role inconnu', '-2290', TO_CHAR(SQLCODE)); END;

  DBMS_OUTPUT.PUT_LINE('--- RG3 : un superviseur ne peut pas s''autoriser lui-meme ---');
  BEGIN
    INSERT INTO superviseur (superviseur_id, autorise_par)
    SELECT utilisateur_id, v_dir FROM utilisateur WHERE utilisateur_id = v_ach + 1;
    verif('RG3', 'autorise par un directeur', 'OK', 'OK');
  EXCEPTION WHEN OTHERS THEN verif('RG3', 'autorise par un directeur', 'OK', TO_CHAR(SQLCODE)); END;
  BEGIN
    INSERT INTO superviseur (superviseur_id, autorise_par) VALUES (v_ach, v_ach);
    verif('RG3', 'auto-autorisation', '-21000', 'OK');
  EXCEPTION WHEN OTHERS THEN verif('RG3', 'auto-autorisation', '-21000', TO_CHAR(SQLCODE)); END;

  DBMS_OUTPUT.PUT_LINE('--- RG7 : nom de boutique unique ---');
  BEGIN
    INSERT INTO boutique (vendeur_id, nom) SELECT vendeur_id, nom FROM boutique FETCH FIRST 1 ROW ONLY;
    verif('RG7', 'nom de boutique deja pris', '-1', 'OK');
  EXCEPTION WHEN OTHERS THEN verif('RG7', 'nom de boutique deja pris', '-1', TO_CHAR(SQLCODE)); END;

  DBMS_OUTPUT.PUT_LINE('--- RG9 : pas de doublon de nom de produit dans une boutique ---');
  BEGIN
    INSERT INTO produit (boutique_id, categorie_id, nom, description, prix, stock)
    VALUES (v_btq, v_cat, 'Produit unique de test', 'Description assez longue pour le test', 1000, 5);
    verif('RG9', 'nom nouveau', 'OK', 'OK');
  EXCEPTION WHEN OTHERS THEN verif('RG9', 'nom nouveau', 'OK', TO_CHAR(SQLCODE)); END;
  BEGIN
    INSERT INTO produit (boutique_id, categorie_id, nom, description, prix, stock)
    VALUES (v_btq, v_cat, '  PRODUIT UNIQUE DE TEST ', 'Meme nom, casse et espaces differents', 1000, 5);
    verif('RG9', 'meme nom (casse et espaces differents)', '-1', 'OK');
  EXCEPTION WHEN OTHERS THEN verif('RG9', 'meme nom (casse et espaces differents)', '-1', TO_CHAR(SQLCODE)); END;

  DBMS_OUTPUT.PUT_LINE('--- RG12/13 : quantite, prix et stock positifs ---');
  BEGIN
    INSERT INTO commande (acheteur_id, statut, total) VALUES (v_ach, 'CONFIRMEE', 1000) RETURNING commande_id INTO v_cmd;
    INSERT INTO ligne_commande (commande_id, produit_id, quantite, prix_unitaire) VALUES (v_cmd, v_prod, 2, 500);
    verif('RG12', 'quantite 2', 'OK', 'OK');
  EXCEPTION WHEN OTHERS THEN verif('RG12', 'quantite 2', 'OK', TO_CHAR(SQLCODE)); END;
  BEGIN
    INSERT INTO ligne_commande (commande_id, produit_id, quantite, prix_unitaire)
    SELECT v_cmd, produit_id, 0, 500 FROM produit WHERE statut = 'ACCEPTE' AND produit_id <> v_prod FETCH FIRST 1 ROW ONLY;
    verif('RG12', 'quantite 0', '-2290', 'OK');
  EXCEPTION WHEN OTHERS THEN verif('RG12', 'quantite 0', '-2290', TO_CHAR(SQLCODE)); END;
  BEGIN
    UPDATE produit SET stock = -1 WHERE produit_id = v_prod;
    verif('RG12', 'stock negatif', '-2290', 'OK');
  EXCEPTION WHEN OTHERS THEN verif('RG12', 'stock negatif', '-2290', TO_CHAR(SQLCODE)); END;
  BEGIN
    UPDATE produit SET prix = 0 WHERE produit_id = v_prod;
    verif('RG13', 'prix a zero', '-2290', 'OK');
  EXCEPTION WHEN OTHERS THEN verif('RG13', 'prix a zero', '-2290', TO_CHAR(SQLCODE)); END;

  DBMS_OUTPUT.PUT_LINE('--- RG14 : dates de livraison coherentes ---');
  BEGIN
    INSERT INTO livraison (commande_id, boutique_id, adresse, statut, date_expedition, date_livraison)
    VALUES (v_cmd, v_btq, 'Quartier 1, Nouakchott', 'LIVREE', SYSTIMESTAMP, SYSTIMESTAMP + INTERVAL '2' DAY);
    verif('RG14', 'livraison apres expedition', 'OK', 'OK');
  EXCEPTION WHEN OTHERS THEN verif('RG14', 'livraison apres expedition', 'OK', TO_CHAR(SQLCODE)); END;
  BEGIN
    INSERT INTO livraison (commande_id, boutique_id, adresse, statut, date_expedition, date_livraison)
    SELECT v_cmd, boutique_id, 'Quartier 2', 'LIVREE', SYSTIMESTAMP, SYSTIMESTAMP - INTERVAL '2' DAY
    FROM boutique WHERE boutique_id <> v_btq FETCH FIRST 1 ROW ONLY;
    verif('RG14', 'livraison avant expedition', '-2290', 'OK');
  EXCEPTION WHEN OTHERS THEN verif('RG14', 'livraison avant expedition', '-2290', TO_CHAR(SQLCODE)); END;

  DBMS_OUTPUT.PUT_LINE('--- ON DELETE : choix justifies ---');
  BEGIN
    DELETE FROM produit WHERE produit_id = v_prod;
    verif('FK', 'supprimer un produit deja commande', '-2292', 'OK');
  EXCEPTION WHEN OTHERS THEN verif('FK', 'supprimer un produit deja commande', '-2292', TO_CHAR(SQLCODE)); END;
  BEGIN
    DELETE FROM livraison WHERE commande_id = v_cmd;
    DELETE FROM commande WHERE commande_id = v_cmd;
    SELECT COUNT(*) INTO v_nb_lignes FROM ligne_commande WHERE commande_id = v_cmd;
    verif('FK', 'supprimer une commande : ses lignes partent (CASCADE)', '0', TO_CHAR(v_nb_lignes));
  EXCEPTION WHEN OTHERS THEN verif('FK', 'supprimer une commande : ses lignes partent', '0', TO_CHAR(SQLCODE)); END;

  DBMS_OUTPUT.PUT_LINE('--- Transactions : SAVEPOINT et ROLLBACK ---');
  SELECT stock INTO v_stock0 FROM produit WHERE produit_id = v_prod;
  SAVEPOINT avant_modif;
  UPDATE produit SET stock = stock + 100 WHERE produit_id = v_prod;
  SELECT stock INTO v_stock1 FROM produit WHERE produit_id = v_prod;
  verif('TX', 'modification visible dans la transaction', TO_CHAR(v_stock0 + 100), TO_CHAR(v_stock1));
  ROLLBACK TO avant_modif;
  SELECT stock INTO v_stock1 FROM produit WHERE produit_id = v_prod;
  verif('TX', 'apres ROLLBACK TO SAVEPOINT : etat initial', TO_CHAR(v_stock0), TO_CHAR(v_stock1));

  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('=== Resultat : ' || v_ok || ' PASS, ' || v_ko || ' ECHEC (tout a ete annule par ROLLBACK) ===');
END;
/

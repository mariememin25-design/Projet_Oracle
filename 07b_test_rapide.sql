-- ============================================================
-- 07b_test_rapide.sql  (Personne B)
-- Test de fumee des packages. A executer en ECOM_OWNER apres 02 et 07.
-- Chaque ligne affiche PASS ou ECHEC. Les donnees creees sont fictives
-- (suffixe horaire => script rejouable). Ce n'est PAS encore le plan de
-- tests final (10_tests.sql) mais il en sera la base.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
DECLARE
  v_sfx   VARCHAR2(9) := TO_CHAR(SYSTIMESTAMP, 'HH24MISSFF3');   -- 9 chiffres
  v_sel   RAW(16);
  v_dir   NUMBER; v_sup NUMBER;
  v_v1    NUMBER; v_v2 NUMBER; v_v3 NUMBER; v_v4 NUMBER;
  v_dem   NUMBER; v_st VARCHAR2(20);
  v_btq   NUMBER; v_prod NUMBER; v_prod2 NUMBER;
  v_elec  NUMBER; v_arme NUMBER; v_mode NUMBER;
  v_rev   NUMBER; v_id NUMBER; v_sup2 NUMBER; v_n NUMBER; v_txt VARCHAR2(30);
  v_desc  VARCHAR2(200) := 'Smartphone neuf avec chargeur et garantie de six mois';

  PROCEDURE verif(p_nom VARCHAR2, p_attendu VARCHAR2, p_obtenu VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_nom, 48) || ' attendu=' || RPAD(p_attendu, 12) ||
      ' obtenu=' || RPAD(NVL(p_obtenu, 'NULL'), 12) ||
      CASE WHEN p_attendu = p_obtenu THEN ' PASS' ELSE ' <<<< ECHEC' END);
  END verif;

  FUNCTION tel(k NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN '+222' || LPAD(TO_CHAR(MOD(TO_NUMBER(v_sfx) + k, 100000000)), 8, '0');
  END tel;

  FUNCTION nouveau_vendeur(p_k NUMBER) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    pkg_securite.creer_utilisateur('vendeur' || p_k || '_' || v_sfx || '@test.mr', 'Vendeur ' || p_k,
                                   NULL, 'MotDePasse1', 'VENDEUR', v);
    RETURN v;
  END nouveau_vendeur;
BEGIN
  SELECT categorie_id INTO v_elec FROM categorie WHERE nom = 'Electronique';
  SELECT categorie_id INTO v_arme FROM categorie WHERE nom = 'Armes et munitions';
  SELECT categorie_id INTO v_mode FROM categorie WHERE nom = 'Mode et vetements';

  -- Un directeur et un superviseur (crees directement : pkg_admin viendra plus tard)
  v_sel := pkg_securite.generer_sel;
  INSERT INTO utilisateur (email, nom_complet, mdp_hash, mdp_sel, role_app)
  VALUES ('dir_' || v_sfx || '@test.mr', 'Directeur Test', pkg_securite.hacher('MotDePasse1', v_sel), v_sel, 'DIRECTEUR')
  RETURNING utilisateur_id INTO v_dir;
  v_sel := pkg_securite.generer_sel;
  INSERT INTO utilisateur (email, nom_complet, mdp_hash, mdp_sel, role_app)
  VALUES ('sup_' || v_sfx || '@test.mr', 'Superviseur Test', pkg_securite.hacher('MotDePasse1', v_sel), v_sel, 'SUPERVISEUR')
  RETURNING utilisateur_id INTO v_sup;
  INSERT INTO superviseur (superviseur_id, autorise_par) VALUES (v_sup, v_dir);
  INSERT INTO superviseur_categorie (superviseur_id, categorie_id) VALUES (v_sup, v_elec);
  COMMIT;

  DBMS_OUTPUT.PUT_LINE('--- Securite ---');
  BEGIN
    v_id := pkg_securite.authentifier('sup_' || v_sfx || '@test.mr', 'MotDePasse1');
    verif('authentifier : bon mot de passe', TO_CHAR(v_sup), TO_CHAR(v_id));
  END;
  BEGIN
    v_id := pkg_securite.authentifier('sup_' || v_sfx || '@test.mr', 'mauvais');
    verif('authentifier : mauvais mot de passe', '-20004', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('authentifier : mauvais mot de passe', '-20004', TO_CHAR(SQLCODE));
  END;
  BEGIN
    pkg_securite.creer_utilisateur('x_' || v_sfx || '@test.mr', 'X', NULL, 'court', 'ACHETEUR', v_id);
    verif('mot de passe trop court', '-20003', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('mot de passe trop court', '-20003', TO_CHAR(SQLCODE));
  END;
  BEGIN
    pkg_securite.creer_utilisateur('y_' || v_sfx || '@test.mr', 'Y', NULL, 'MotDePasse1', 'DIRECTEUR', v_id);
    verif('creation d''un directeur par l''inscription', '-20002', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('creation d''un directeur par l''inscription', '-20002', TO_CHAR(SQLCODE));
  END;
  BEGIN
    pkg_securite.creer_utilisateur('sup_' || v_sfx || '@test.mr', 'Doublon', NULL, 'MotDePasse1', 'ACHETEUR', v_id);
    verif('email en double', '-20001', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('email en double', '-20001', TO_CHAR(SQLCODE));
  END;

  DBMS_OUTPUT.PUT_LINE('--- Validation des vendeurs ---');
  v_v1 := nouveau_vendeur(1);
  pkg_validation.soumettre_vendeur(v_v1, 'Boutique Alpha', v_sfx || '1', tel(1), 'Nouakchott', v_dem, v_st);
  verif('vendeur complet et valide', 'ACCEPTEE', v_st);

  v_v2 := nouveau_vendeur(2);
  pkg_validation.soumettre_vendeur(v_v2, 'Copie Alpha', v_sfx || '1', tel(2), 'Nouadhibou', v_dem, v_st);
  verif('NIF en double (controle bloquant)', 'REFUSEE', v_st);

  v_v3 := nouveau_vendeur(3);
  pkg_validation.soumettre_vendeur(v_v3, 'Vendeur Incertain', v_sfx || '3', '1' || SUBSTR(v_sfx, 5, 5), NULL, v_dem, v_st);
  verif('telephone faux + adresse vide (score 65)', 'EN_REVISION', v_st);

  v_v4 := nouveau_vendeur(4);
  pkg_validation.soumettre_vendeur(v_v4, 'Faux Vendeur', 'AB', '0' || SUBSTR(v_sfx, 5, 5), NULL, v_dem, v_st);
  verif('NIF, telephone, adresse faux (score 35)', 'REFUSEE', v_st);

  BEGIN
    pkg_validation.soumettre_vendeur(v_v1, 'Encore', v_sfx || '9', tel(9), 'X', v_dem, v_st);
    verif('2e demande du meme vendeur', '-20011', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('2e demande du meme vendeur', '-20011', TO_CHAR(SQLCODE));
  END;
  BEGIN
    pkg_validation.creer_boutique(v_v3, 'Boutique ' || v_sfx || 'x', 'test', v_btq);
    verif('boutique d''un vendeur non valide', '-20013', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('boutique d''un vendeur non valide', '-20013', TO_CHAR(SQLCODE));
  END;

  DBMS_OUTPUT.PUT_LINE('--- Validation des produits ---');
  pkg_validation.creer_boutique(v_v1, 'Boutique ' || v_sfx, 'Boutique de test', v_btq);

  pkg_validation.ajouter_produit(v_v1, v_btq, v_elec, 'Telephone Samsung A15', v_desc, 150000, 10, v_prod, v_st);
  verif('produit correct', 'ACCEPTE', v_st);

  pkg_validation.ajouter_produit(v_v1, v_btq, v_elec, 'Objet pas cher', 'Neuf', 100, 5, v_prod2, v_st);
  verif('description courte + prix hors plage (score 40)', 'EN_REVISION', v_st);

  pkg_validation.ajouter_produit(v_v1, v_btq, v_arme, 'Objet interdit', v_desc, 5000, 1, v_id, v_st);
  verif('categorie interdite (bloquant)', 'REFUSE', v_st);

  pkg_validation.ajouter_produit(v_v1, v_btq, v_mode, 'Sac de luxe', 'Sac contrefacon de grande marque, tres bonne qualite', 8000, 3, v_id, v_st);
  verif('mot interdit (bloquant)', 'REFUSE', v_st);

  pkg_validation.ajouter_produit(v_v1, v_btq, v_mode, 'Alarme de porte', 'Alarme sans fil pour porte, installation facile', 3000, 3, v_id, v_st);
  verif('"alarme" ne declenche pas le mot "arme"', 'ACCEPTE', v_st);

  BEGIN
    pkg_validation.ajouter_produit(v_v1, v_btq, v_elec, ' TELEPHONE samsung a15 ', v_desc, 150000, 10, v_id, v_st);
    verif('meme nom dans la meme boutique', '-20015', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('meme nom dans la meme boutique', '-20015', TO_CHAR(SQLCODE));
  END;
  BEGIN
    pkg_validation.ajouter_produit(v_v1, v_btq, v_elec, 'Prix negatif', v_desc, -5, 1, v_id, v_st);
    verif('prix negatif', '-20022', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('prix negatif', '-20022', TO_CHAR(SQLCODE));
  END;

  DBMS_OUTPUT.PUT_LINE('--- Revision par le superviseur ---');
  -- On lit le superviseur choisi par le package (les superviseurs des executions
  -- precedentes existent encore : le package prend le moins charge).
  SELECT revision_id, superviseur_id INTO v_rev, v_sup2 FROM revision_manuelle WHERE produit_id = v_prod2;
  SELECT pkg_validation.nb_revisions_ouvertes(v_sup2) INTO v_n FROM dual;   -- fonction dans un SELECT
  verif('charge du superviseur affecte (>= 1)', 'OUI', CASE WHEN v_n >= 1 THEN 'OUI' ELSE 'NON' END);
  BEGIN
    pkg_validation.decider_revision(v_rev, v_sup2, 'REFUSE', '   ');
    verif('decision sans commentaire', '-20018', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('decision sans commentaire', '-20018', TO_CHAR(SQLCODE));
  END;
  BEGIN
    pkg_validation.decider_revision(v_rev, v_sup2 + 999999, 'REFUSE', 'Pas mon dossier');
    verif('decision par un autre superviseur', '-20017', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('decision par un autre superviseur', '-20017', TO_CHAR(SQLCODE));
  END;
  pkg_validation.decider_revision(v_rev, v_sup2, 'REFUSE', 'Description vide et prix irrealiste');
  SELECT statut INTO v_txt FROM produit WHERE produit_id = v_prod2;
  verif('produit apres decision du superviseur', 'REFUSE', v_txt);
  BEGIN
    pkg_validation.decider_revision(v_rev, v_sup2, 'ACCEPTE', 'Je change d''avis');
    verif('revision deja traitee', '-20016', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('revision deja traitee', '-20016', TO_CHAR(SQLCODE));
  END;

  -- Le vendeur 3 (EN_REVISION) : son superviseur l'accepte
  SELECT r.revision_id, r.superviseur_id INTO v_rev, v_sup2
  FROM   revision_manuelle r JOIN demande_vendeur d ON d.demande_id = r.demande_id
  WHERE  d.vendeur_id = v_v3;
  pkg_validation.decider_revision(v_rev, v_sup2, 'ACCEPTE', 'Documents verifies par telephone');
  SELECT statut_validation INTO v_txt FROM vendeur WHERE vendeur_id = v_v3;
  verif('vendeur apres decision du superviseur', 'VALIDE', v_txt);

  DBMS_OUTPUT.PUT_LINE('--- Historique ---');
  SELECT COUNT(*) INTO v_n FROM historique_decision;
  DBMS_OUTPUT.PUT_LINE('lignes dans historique_decision : ' || v_n);
END;
/

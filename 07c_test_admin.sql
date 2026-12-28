-- ============================================================
-- 07c_test_admin.sql  (Personne B)
-- Test de fumee de pkg_admin. A executer en ECOM_OWNER apres 02, 07 et 07c.
-- Chaque ligne affiche PASS ou ECHEC. Donnees fictives, suffixe horaire :
-- script rejouable. Les seuils et la regle modifies sont remis a leur valeur.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
DECLARE
  v_sfx   VARCHAR2(9) := TO_CHAR(SYSTIMESTAMP, 'HH24MISSFF3');
  v_sel   RAW(16);
  v_dir   NUMBER; v_ach NUMBER; v_supA NUMBER; v_supB NUMBER; v_id NUMBER;
  v_elec  NUMBER;
  v_v5    NUMBER; v_v6 NUMBER; v_dem NUMBER; v_st VARCHAR2(20);
  v_rev   NUMBER; v_sup2 NUMBER; v_sup3 NUMBER;
  v_n     NUMBER; v_n0 NUMBER; v_txt VARCHAR2(60);
  v_acc   NUMBER; v_ref NUMBER;
  v_pen   NUMBER; v_blq VARCHAR2(1); v_act VARCHAR2(1);

  PROCEDURE verif(p_nom VARCHAR2, p_attendu VARCHAR2, p_obtenu VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_nom, 52) || ' attendu=' || RPAD(p_attendu, 10) ||
      ' obtenu=' || RPAD(NVL(p_obtenu, 'NULL'), 10) ||
      CASE WHEN p_attendu = p_obtenu THEN ' PASS' ELSE ' <<<< ECHEC' END);
  END verif;

  FUNCTION tel(k NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN '+222' || LPAD(TO_CHAR(MOD(TO_NUMBER(v_sfx) + k, 100000000)), 8, '0');
  END tel;

  FUNCTION nouveau_vendeur(p_k NUMBER) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    pkg_securite.creer_utilisateur('vend7c' || p_k || '_' || v_sfx || '@test.mr', 'Vendeur 7c ' || p_k,
                                   NULL, 'MotDePasse1', 'VENDEUR', v);
    RETURN v;
  END nouveau_vendeur;
BEGIN
  SELECT categorie_id INTO v_elec FROM categorie WHERE nom = 'Electronique';

  -- Un directeur (cree directement) et un acheteur
  v_sel := pkg_securite.generer_sel;
  INSERT INTO utilisateur (email, nom_complet, mdp_hash, mdp_sel, role_app)
  VALUES ('dir7c_' || v_sfx || '@test.mr', 'Directeur 7c', pkg_securite.hacher('MotDePasse1', v_sel), v_sel, 'DIRECTEUR')
  RETURNING utilisateur_id INTO v_dir;
  COMMIT;
  pkg_securite.creer_utilisateur('ach7c_' || v_sfx || '@test.mr', 'Acheteur 7c', NULL, 'MotDePasse1', 'ACHETEUR', v_ach);

  DBMS_OUTPUT.PUT_LINE('--- Creation des superviseurs ---');
  BEGIN
    pkg_admin.creer_superviseur(v_ach, 'x1_' || v_sfx || '@test.mr', 'X', NULL, 'MotDePasse1', NULL, v_id);
    verif('creation par un acheteur', '-20031', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('creation par un acheteur', '-20031', TO_CHAR(SQLCODE));
  END;
  BEGIN
    pkg_admin.creer_superviseur(v_dir, 'x2_' || v_sfx || '@test.mr', 'X', NULL, 'court', NULL, v_id);
    verif('mot de passe trop court', '-20003', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('mot de passe trop court', '-20003', TO_CHAR(SQLCODE));
  END;
  BEGIN
    pkg_admin.creer_superviseur(v_dir, 'pas-un-email', 'X', NULL, 'MotDePasse1', NULL, v_id);
    verif('email invalide', '-20037', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('email invalide', '-20037', TO_CHAR(SQLCODE));
  END;
  BEGIN
    pkg_admin.creer_superviseur(v_dir, 'x3_' || v_sfx || '@test.mr', 'X', NULL, 'MotDePasse1', '999999', v_id);
    verif('categorie inexistante', '-20012', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('categorie inexistante', '-20012', TO_CHAR(SQLCODE));
  END;
  SELECT COUNT(*) INTO v_n FROM utilisateur WHERE email = 'x3_' || v_sfx || '@test.mr';
  verif('erreur categorie : rien n''est enregistre', '0', TO_CHAR(v_n));

  pkg_admin.creer_superviseur(v_dir, 'supA_' || v_sfx || '@test.mr', 'Superviseur A', NULL,
                              'MotDePasse1', TO_CHAR(v_elec), v_supA);
  pkg_admin.creer_superviseur(v_dir, 'supB_' || v_sfx || '@test.mr', 'Superviseur B', NULL,
                              'MotDePasse1', NULL, v_supB);
  SELECT role_app INTO v_txt FROM utilisateur WHERE utilisateur_id = v_supA;
  verif('superviseur A cree avec le role SUPERVISEUR', 'SUPERVISEUR', v_txt);
  SELECT autorise_par INTO v_n FROM superviseur WHERE superviseur_id = v_supA;
  verif('autorise_par = le directeur', TO_CHAR(v_dir), TO_CHAR(v_n));
  SELECT COUNT(*) INTO v_n FROM superviseur_categorie WHERE superviseur_id = v_supA AND categorie_id = v_elec;
  verif('competence rattachee', '1', TO_CHAR(v_n));
  v_id := pkg_securite.authentifier('supA_' || v_sfx || '@test.mr', 'MotDePasse1');
  verif('le superviseur peut se connecter', TO_CHAR(v_supA), TO_CHAR(v_id));
  BEGIN
    pkg_admin.creer_superviseur(v_supA, 'x4_' || v_sfx || '@test.mr', 'X', NULL, 'MotDePasse1', NULL, v_id);
    verif('un superviseur cree un superviseur', '-20031', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('un superviseur cree un superviseur', '-20031', TO_CHAR(SQLCODE));
  END;
  BEGIN
    pkg_admin.creer_superviseur(v_dir, 'supA_' || v_sfx || '@test.mr', 'Doublon', NULL, 'MotDePasse1', NULL, v_id);
    verif('email deja utilise', '-20001', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('email deja utilise', '-20001', TO_CHAR(SQLCODE));
  END;

  DBMS_OUTPUT.PUT_LINE('--- Seuils et regles ---');
  SELECT seuil_accept, seuil_refus INTO v_acc, v_ref FROM parametre_validation WHERE cible = 'PRODUIT';
  BEGIN
    pkg_admin.modifier_seuils(v_dir, 'PRODUIT', 30, 40);
    verif('seuils incoherents', '-20034', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('seuils incoherents', '-20034', TO_CHAR(SQLCODE));
  END;
  BEGIN
    pkg_admin.modifier_seuils(v_dir, 'XYZ', 70, 30);
    verif('cible inconnue', '-20033', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('cible inconnue', '-20033', TO_CHAR(SQLCODE));
  END;
  BEGIN
    pkg_admin.modifier_seuils(v_supA, 'PRODUIT', 70, 30);
    verif('seuils modifies par un superviseur', '-20031', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('seuils modifies par un superviseur', '-20031', TO_CHAR(SQLCODE));
  END;
  pkg_admin.modifier_seuils(v_dir, 'PRODUIT', 70, 30);
  SELECT TO_CHAR(seuil_accept) || '/' || TO_CHAR(seuil_refus) INTO v_txt
  FROM parametre_validation WHERE cible = 'PRODUIT';
  verif('seuils modifies par le directeur', '70/30', v_txt);
  pkg_admin.modifier_seuils(v_dir, 'PRODUIT', v_acc, v_ref);
  SELECT TO_CHAR(seuil_accept) || '/' || TO_CHAR(seuil_refus) INTO v_txt
  FROM parametre_validation WHERE cible = 'PRODUIT';
  verif('seuils remis a leur valeur', TO_CHAR(v_acc) || '/' || TO_CHAR(v_ref), v_txt);

  SELECT penalite, bloquant, actif INTO v_pen, v_blq, v_act
  FROM regle_validation WHERE code = 'P_DESC_LONGUEUR';
  BEGIN
    pkg_admin.modifier_regle(v_dir, 'REGLE_INCONNUE', 10, 'N', 'O');
    verif('regle inconnue', '-20035', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('regle inconnue', '-20035', TO_CHAR(SQLCODE));
  END;
  BEGIN
    pkg_admin.modifier_regle(v_dir, 'P_DESC_LONGUEUR', 150, 'N', 'O');
    verif('penalite hors plage', '-20033', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('penalite hors plage', '-20033', TO_CHAR(SQLCODE));
  END;
  pkg_admin.modifier_regle(v_dir, 'P_DESC_LONGUEUR', 10, v_blq, v_act);
  SELECT TO_CHAR(penalite) INTO v_txt FROM regle_validation WHERE code = 'P_DESC_LONGUEUR';
  verif('penalite modifiee', '10', v_txt);
  pkg_admin.modifier_regle(v_dir, 'P_DESC_LONGUEUR', v_pen, v_blq, v_act);
  SELECT TO_CHAR(penalite) INTO v_txt FROM regle_validation WHERE code = 'P_DESC_LONGUEUR';
  verif('penalite remise a sa valeur', TO_CHAR(v_pen), v_txt);

  DBMS_OUTPUT.PUT_LINE('--- Escalade ---');
  v_v5 := nouveau_vendeur(5);
  pkg_validation.soumettre_vendeur(v_v5, 'Boutique Esc ' || v_sfx, v_sfx || '5',
                                   '1' || SUBSTR(v_sfx, 5, 5), NULL, v_dem, v_st);
  verif('vendeur incertain en revision', 'EN_REVISION', v_st);
  SELECT revision_id, superviseur_id INTO v_rev, v_sup2 FROM revision_manuelle WHERE demande_id = v_dem;
  BEGIN
    pkg_admin.resoudre_escalade(v_dir, v_rev, 'ACCEPTE', 'Pas encore escalade');
    verif('dossier non escalade', '-20036', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('dossier non escalade', '-20036', TO_CHAR(SQLCODE));
  END;
  SELECT pkg_admin.nb_escalades_ouvertes INTO v_n0 FROM dual;
  pkg_validation.decider_revision(v_rev, v_sup2, 'ESCALADE', 'Cas trop complexe pour moi');
  SELECT pkg_admin.nb_escalades_ouvertes INTO v_n FROM dual;
  verif('escalades ouvertes +1 (fonction dans un SELECT)', TO_CHAR(v_n0 + 1), TO_CHAR(v_n));
  BEGIN
    pkg_admin.resoudre_escalade(v_supA, v_rev, 'ACCEPTE', 'Je ne suis pas directeur');
    verif('escalade resolue par un superviseur', '-20031', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('escalade resolue par un superviseur', '-20031', TO_CHAR(SQLCODE));
  END;
  BEGIN
    pkg_admin.resoudre_escalade(v_dir, v_rev, 'ACCEPTE', '   ');
    verif('decision sans commentaire', '-20018', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('decision sans commentaire', '-20018', TO_CHAR(SQLCODE));
  END;
  pkg_admin.resoudre_escalade(v_dir, v_rev, 'ACCEPTE', 'Documents verifies par le directeur');
  SELECT statut_validation INTO v_txt FROM vendeur WHERE vendeur_id = v_v5;
  verif('vendeur apres decision du directeur', 'VALIDE', v_txt);
  SELECT pkg_admin.nb_escalades_ouvertes INTO v_n FROM dual;
  verif('escalades ouvertes de nouveau a l''etat initial', TO_CHAR(v_n0), TO_CHAR(v_n));
  BEGIN
    pkg_admin.resoudre_escalade(v_dir, v_rev, 'REFUSE', 'Deuxieme decision');
    verif('escalade deja resolue', '-20036', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('escalade deja resolue', '-20036', TO_CHAR(SQLCODE));
  END;

  DBMS_OUTPUT.PUT_LINE('--- Desactivation et reaffectation ---');
  v_v6 := nouveau_vendeur(6);
  pkg_validation.soumettre_vendeur(v_v6, 'Boutique Reaff ' || v_sfx, v_sfx || '6',
                                   '2' || SUBSTR(v_sfx, 5, 5), NULL, v_dem, v_st);
  verif('second vendeur incertain en revision', 'EN_REVISION', v_st);
  SELECT revision_id INTO v_rev FROM revision_manuelle WHERE demande_id = v_dem;
  -- on force le dossier chez le superviseur A pour rendre le test deterministe
  UPDATE revision_manuelle SET superviseur_id = v_supA WHERE revision_id = v_rev;
  COMMIT;
  BEGIN
    pkg_admin.changer_statut_superviseur(v_dir, v_supA, 'X');
    verif('valeur O ou N invalide', '-20033', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('valeur O ou N invalide', '-20033', TO_CHAR(SQLCODE));
  END;
  BEGIN
    pkg_admin.changer_statut_superviseur(v_dir, 999999999, 'N');
    verif('superviseur introuvable', '-20032', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('superviseur introuvable', '-20032', TO_CHAR(SQLCODE));
  END;
  BEGIN
    pkg_admin.changer_statut_superviseur(v_ach, v_supA, 'N');
    verif('desactivation par un acheteur', '-20031', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('desactivation par un acheteur', '-20031', TO_CHAR(SQLCODE));
  END;
  pkg_admin.changer_statut_superviseur(v_dir, v_supA, 'N');
  SELECT actif INTO v_txt FROM superviseur WHERE superviseur_id = v_supA;
  verif('superviseur A desactive', 'N', v_txt);
  SELECT statut INTO v_txt FROM utilisateur WHERE utilisateur_id = v_supA;
  verif('compte du superviseur A suspendu', 'SUSPENDU', v_txt);
  SELECT superviseur_id INTO v_sup3 FROM revision_manuelle WHERE revision_id = v_rev;
  verif('dossier reaffecte a un autre superviseur', 'OUI', CASE WHEN v_sup3 <> v_supA THEN 'OUI' ELSE 'NON' END);
  BEGIN
    v_id := pkg_securite.authentifier('supA_' || v_sfx || '@test.mr', 'MotDePasse1');
    verif('connexion d''un superviseur desactive', '-20004', 'aucune erreur');
  EXCEPTION WHEN OTHERS THEN verif('connexion d''un superviseur desactive', '-20004', TO_CHAR(SQLCODE));
  END;
  pkg_admin.changer_statut_superviseur(v_dir, v_supA, 'O');
  SELECT actif INTO v_txt FROM superviseur WHERE superviseur_id = v_supA;
  verif('superviseur A reactive', 'O', v_txt);

  DBMS_OUTPUT.PUT_LINE('--- Historique ---');
  SELECT COUNT(*) INTO v_n FROM historique_decision WHERE type_auteur = 'DIRECTEUR' AND auteur = 'directeur#' || v_dir;
  DBMS_OUTPUT.PUT_LINE('lignes d''historique ecrites par ce directeur : ' || v_n);
END;
/

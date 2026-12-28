-- ============================================================
-- 07c_pkg_admin.sql  (Personne B)
-- A executer en tant que ECOM_OWNER, apres 02_tables.sql et 07_packages.sql.
-- Contient : pkg_admin = actions reservees au DIRECTEUR
--   * creer un superviseur (RG03 : seul le directeur) et le rattacher a des categories
--   * activer / desactiver un superviseur (ses dossiers ouverts sont reaffectes)
--   * modifier les seuils de validation et les regles (sans toucher au code)
--   * resoudre un dossier escalade par un superviseur
--
-- Codes d'erreur propres a pkg_admin (RAISE_APPLICATION_ERROR) :
--  -20031 Acces reserve au directeur
--  -20032 Superviseur introuvable
--  -20033 Parametre invalide (cible, O/N, penalite)
--  -20034 Seuils invalides (0 <= refus < accept <= 100)
--  -20035 Regle introuvable
--  -20036 Dossier introuvable, non escalade ou deja traite
--  -20037 Email, nom ou telephone invalide
-- Codes reutilises de 07_packages.sql : -20001 email deja utilise,
--  -20003 mot de passe trop court, -20012 categorie introuvable,
--  -20018 decision invalide ou commentaire obligatoire,
--  -20020 aucun superviseur actif disponible, -20030 seuils non configures.
-- (Les messages sont volontairement sans accents : encodage SQL*Plus.)
-- ============================================================
SET ECHO ON

CREATE OR REPLACE PACKAGE pkg_admin AS
  -- Fonction de calcul utilisable dans un SELECT (tableau de bord du directeur)
  FUNCTION nb_escalades_ouvertes RETURN NUMBER;

  -- p_categories : liste d'identifiants separes par des virgules (ex. '1,3'), ou NULL
  PROCEDURE creer_superviseur(p_directeur_id IN NUMBER, p_email IN VARCHAR2, p_nom IN VARCHAR2,
                              p_telephone IN VARCHAR2, p_mdp IN VARCHAR2, p_categories IN VARCHAR2,
                              p_superviseur_id OUT NUMBER);

  -- p_actif : 'O' (activer) ou 'N' (desactiver)
  PROCEDURE changer_statut_superviseur(p_directeur_id IN NUMBER, p_superviseur_id IN NUMBER,
                                       p_actif IN VARCHAR2);

  PROCEDURE modifier_seuils(p_directeur_id IN NUMBER, p_cible IN VARCHAR2,
                            p_seuil_accept IN NUMBER, p_seuil_refus IN NUMBER);

  PROCEDURE modifier_regle(p_directeur_id IN NUMBER, p_code IN VARCHAR2, p_penalite IN NUMBER,
                           p_bloquant IN VARCHAR2, p_actif IN VARCHAR2,
                           p_parametre IN VARCHAR2 DEFAULT NULL);

  PROCEDURE resoudre_escalade(p_directeur_id IN NUMBER, p_revision_id IN NUMBER,
                              p_decision IN VARCHAR2, p_commentaire IN VARCHAR2);
END pkg_admin;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY pkg_admin AS

  -- ---------- utilitaires prives ----------

  PROCEDURE hist(p_table IN VARCHAR2, p_id IN NUMBER, p_old IN VARCHAR2, p_new IN VARCHAR2,
                 p_motif IN VARCHAR2, p_directeur_id IN NUMBER) IS
  BEGIN
    INSERT INTO historique_decision
      (table_cible, ligne_id, ancienne_valeur, nouvelle_valeur, type_auteur, auteur, motif)
    VALUES
      (p_table, p_id, p_old, p_new, 'DIRECTEUR', 'directeur#' || p_directeur_id, SUBSTR(p_motif, 1, 400));
  END hist;

  -- Seul un utilisateur ACTIF de role DIRECTEUR passe ce controle (RG03)
  PROCEDURE exiger_directeur(p_directeur_id IN NUMBER) IS
    v_n NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_n FROM utilisateur
    WHERE  utilisateur_id = p_directeur_id AND role_app = 'DIRECTEUR' AND statut = 'ACTIF';
    IF v_n = 0 THEN
      RAISE_APPLICATION_ERROR(-20031, 'Acces reserve au directeur');
    END IF;
  END exiger_directeur;

  -- Les dossiers ouverts d'un superviseur desactive passent au superviseur actif le moins charge
  PROCEDURE reaffecter_revisions(p_superviseur_id IN NUMBER, p_directeur_id IN NUMBER) IS
    v_nouveau superviseur.superviseur_id%TYPE;
  BEGIN
    FOR r IN (SELECT revision_id FROM revision_manuelle
              WHERE  superviseur_id = p_superviseur_id AND statut_revision = 'ASSIGNEE'
              FOR UPDATE) LOOP
      SELECT superviseur_id INTO v_nouveau FROM (
        SELECT s.superviseur_id
        FROM   superviseur s
        WHERE  s.actif = 'O' AND s.superviseur_id <> p_superviseur_id
        ORDER  BY pkg_validation.nb_revisions_ouvertes(s.superviseur_id), s.superviseur_id)
      WHERE ROWNUM = 1;
      UPDATE revision_manuelle
      SET    superviseur_id = v_nouveau, date_assignation = SYSTIMESTAMP
      WHERE  revision_id = r.revision_id;
      hist('REVISION_MANUELLE', r.revision_id,
           'superviseur#' || p_superviseur_id, 'superviseur#' || v_nouveau,
           'Reaffectation : superviseur desactive', p_directeur_id);
    END LOOP;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20020, 'Aucun superviseur actif disponible');
  END reaffecter_revisions;

  -- ---------- API publique ----------

  FUNCTION nb_escalades_ouvertes RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v FROM revision_manuelle WHERE statut_revision = 'ESCALADEE';
    RETURN v;
  END nb_escalades_ouvertes;

  PROCEDURE creer_superviseur(p_directeur_id IN NUMBER, p_email IN VARCHAR2, p_nom IN VARCHAR2,
                              p_telephone IN VARCHAR2, p_mdp IN VARCHAR2, p_categories IN VARCHAR2,
                              p_superviseur_id OUT NUMBER) IS
    v_sel RAW(16);
    v_i   PLS_INTEGER := 0;
    v_tok VARCHAR2(40);
    v_cat NUMBER;
    v_n   NUMBER;
  BEGIN
    SAVEPOINT sp_superviseur;
    exiger_directeur(p_directeur_id);
    IF p_mdp IS NULL OR LENGTH(p_mdp) < 8 THEN
      RAISE_APPLICATION_ERROR(-20003, 'Mot de passe trop court (8 caracteres minimum)');
    END IF;
    IF p_email IS NULL OR TRIM(p_nom) IS NULL
       OR NOT REGEXP_LIKE(LOWER(TRIM(p_email)), '^[^@ ]+@[^@ ]+\.[^@ ]+$')
       OR (p_telephone IS NOT NULL AND NOT REGEXP_LIKE(p_telephone, '^\+222[0-9]{8}$')) THEN
      RAISE_APPLICATION_ERROR(-20037, 'Email, nom ou telephone invalide');
    END IF;

    v_sel := pkg_securite.generer_sel;
    INSERT INTO utilisateur (email, nom_complet, telephone, mdp_hash, mdp_sel, role_app, statut)
    VALUES (LOWER(TRIM(p_email)), TRIM(p_nom), p_telephone,
            pkg_securite.hacher(p_mdp, v_sel), v_sel, 'SUPERVISEUR', 'ACTIF')
    RETURNING utilisateur_id INTO p_superviseur_id;

    INSERT INTO superviseur (superviseur_id, autorise_par) VALUES (p_superviseur_id, p_directeur_id);

    IF p_categories IS NOT NULL THEN
      LOOP
        v_i := v_i + 1;
        v_tok := REGEXP_SUBSTR(p_categories, '[^,]+', 1, v_i);
        EXIT WHEN v_tok IS NULL;
        BEGIN
          v_cat := TO_NUMBER(TRIM(v_tok));
        EXCEPTION
          WHEN VALUE_ERROR OR INVALID_NUMBER THEN
            RAISE_APPLICATION_ERROR(-20012, 'Categorie introuvable');
        END;
        SELECT COUNT(*) INTO v_n FROM categorie WHERE categorie_id = v_cat;
        IF v_n = 0 THEN
          RAISE_APPLICATION_ERROR(-20012, 'Categorie introuvable');
        END IF;
        INSERT INTO superviseur_categorie (superviseur_id, categorie_id)
        SELECT p_superviseur_id, v_cat FROM dual
        WHERE  NOT EXISTS (SELECT 1 FROM superviseur_categorie
                           WHERE superviseur_id = p_superviseur_id AND categorie_id = v_cat);
      END LOOP;
    END IF;

    hist('SUPERVISEUR', p_superviseur_id, NULL, 'ACTIF', 'Creation du superviseur', p_directeur_id);
    COMMIT;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      ROLLBACK TO sp_superviseur;
      RAISE_APPLICATION_ERROR(-20001, 'Email deja utilise');
    WHEN OTHERS THEN
      ROLLBACK TO sp_superviseur;
      RAISE;
  END creer_superviseur;

  PROCEDURE changer_statut_superviseur(p_directeur_id IN NUMBER, p_superviseur_id IN NUMBER,
                                       p_actif IN VARCHAR2) IS
    v_actuel superviseur.actif%TYPE;
  BEGIN
    SAVEPOINT sp_statut_sup;
    exiger_directeur(p_directeur_id);
    IF p_actif IS NULL OR p_actif NOT IN ('O', 'N') THEN
      RAISE_APPLICATION_ERROR(-20033, 'Parametre invalide (O ou N attendu)');
    END IF;
    -- verrou : on ne modifie pas le meme superviseur depuis deux sessions a la fois
    BEGIN
      SELECT actif INTO v_actuel FROM superviseur WHERE superviseur_id = p_superviseur_id FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20032, 'Superviseur introuvable');
    END;
    IF v_actuel <> p_actif THEN
      UPDATE superviseur SET actif = p_actif WHERE superviseur_id = p_superviseur_id;
      -- un superviseur desactive ne peut plus se connecter (authentifier exige statut ACTIF)
      UPDATE utilisateur
      SET    statut = CASE p_actif WHEN 'O' THEN 'ACTIF' ELSE 'SUSPENDU' END
      WHERE  utilisateur_id = p_superviseur_id;
      IF p_actif = 'N' THEN
        reaffecter_revisions(p_superviseur_id, p_directeur_id);
      END IF;
      hist('SUPERVISEUR', p_superviseur_id, v_actuel, p_actif,
           CASE p_actif WHEN 'O' THEN 'Activation du superviseur' ELSE 'Desactivation du superviseur' END,
           p_directeur_id);
    END IF;
    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK TO sp_statut_sup;
      RAISE;
  END changer_statut_superviseur;

  PROCEDURE modifier_seuils(p_directeur_id IN NUMBER, p_cible IN VARCHAR2,
                            p_seuil_accept IN NUMBER, p_seuil_refus IN NUMBER) IS
    v_acc NUMBER; v_ref NUMBER;
  BEGIN
    SAVEPOINT sp_seuils;
    exiger_directeur(p_directeur_id);
    IF p_cible IS NULL OR p_cible NOT IN ('VENDEUR', 'PRODUIT') THEN
      RAISE_APPLICATION_ERROR(-20033, 'Parametre invalide (cible VENDEUR ou PRODUIT)');
    END IF;
    IF p_seuil_accept IS NULL OR p_seuil_refus IS NULL
       OR p_seuil_refus < 0 OR p_seuil_refus >= p_seuil_accept OR p_seuil_accept > 100 THEN
      RAISE_APPLICATION_ERROR(-20034, 'Seuils invalides (0 <= refus < accept <= 100)');
    END IF;
    BEGIN
      SELECT seuil_accept, seuil_refus INTO v_acc, v_ref
      FROM   parametre_validation WHERE cible = p_cible FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20030, 'Seuils de validation non configures');
    END;
    UPDATE parametre_validation
    SET    seuil_accept = p_seuil_accept, seuil_refus = p_seuil_refus,
           modifie_par = p_directeur_id, date_modif = SYSTIMESTAMP
    WHERE  cible = p_cible;
    hist('PARAM_VALIDATION_' || p_cible, 0,
         'accept=' || v_acc || ' refus=' || v_ref,
         'accept=' || p_seuil_accept || ' refus=' || p_seuil_refus,
         'Modification des seuils de validation', p_directeur_id);
    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK TO sp_seuils;
      RAISE;
  END modifier_seuils;

  PROCEDURE modifier_regle(p_directeur_id IN NUMBER, p_code IN VARCHAR2, p_penalite IN NUMBER,
                           p_bloquant IN VARCHAR2, p_actif IN VARCHAR2,
                           p_parametre IN VARCHAR2 DEFAULT NULL) IS
    v_id  regle_validation.regle_id%TYPE;
    v_pen regle_validation.penalite%TYPE;
    v_blo regle_validation.bloquant%TYPE;
    v_act regle_validation.actif%TYPE;
  BEGIN
    SAVEPOINT sp_regle;
    exiger_directeur(p_directeur_id);
    IF p_penalite IS NULL OR p_penalite NOT BETWEEN 0 AND 100
       OR p_bloquant IS NULL OR p_bloquant NOT IN ('O', 'N')
       OR p_actif IS NULL OR p_actif NOT IN ('O', 'N') THEN
      RAISE_APPLICATION_ERROR(-20033, 'Parametre invalide (penalite 0-100, O ou N attendus)');
    END IF;
    BEGIN
      SELECT regle_id, penalite, bloquant, actif INTO v_id, v_pen, v_blo, v_act
      FROM   regle_validation WHERE code = p_code FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20035, 'Regle introuvable');
    END;
    UPDATE regle_validation
    SET    penalite = p_penalite, bloquant = p_bloquant, actif = p_actif,
           parametre = NVL(p_parametre, parametre)
    WHERE  regle_id = v_id;
    hist('REGLE_VALIDATION', v_id,
         'pen=' || v_pen || ' bloq=' || v_blo || ' actif=' || v_act,
         'pen=' || p_penalite || ' bloq=' || p_bloquant || ' actif=' || p_actif,
         'Modification de la regle ' || p_code, p_directeur_id);
    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK TO sp_regle;
      RAISE;
  END modifier_regle;

  -- Le directeur tranche un dossier que le superviseur a escalade.
  -- Le commentaire d'escalade du superviseur reste dans HISTORIQUE_DECISION ;
  -- la ligne de revision_manuelle porte desormais la decision finale du directeur.
  PROCEDURE resoudre_escalade(p_directeur_id IN NUMBER, p_revision_id IN NUMBER,
                              p_decision IN VARCHAR2, p_commentaire IN VARCHAR2) IS
    v_rev revision_manuelle%ROWTYPE;
  BEGIN
    SAVEPOINT sp_escalade;
    exiger_directeur(p_directeur_id);
    IF p_decision IS NULL OR p_decision NOT IN ('ACCEPTE', 'REFUSE') OR TRIM(p_commentaire) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20018, 'Decision invalide ou commentaire obligatoire');
    END IF;
    BEGIN
      SELECT * INTO v_rev FROM revision_manuelle WHERE revision_id = p_revision_id FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20036, 'Dossier introuvable, non escalade ou deja traite');
    END;
    IF v_rev.statut_revision <> 'ESCALADEE' THEN
      RAISE_APPLICATION_ERROR(-20036, 'Dossier introuvable, non escalade ou deja traite');
    END IF;

    UPDATE revision_manuelle
    SET    statut_revision = 'DECIDEE', decision = p_decision,
           commentaire = SUBSTR(p_commentaire, 1, 400), date_decision = SYSTIMESTAMP
    WHERE  revision_id = p_revision_id;

    IF v_rev.demande_id IS NOT NULL THEN
      UPDATE demande_vendeur
      SET    statut = CASE p_decision WHEN 'ACCEPTE' THEN 'ACCEPTEE' ELSE 'REFUSEE' END,
             date_decision = SYSTIMESTAMP, motif = SUBSTR(p_commentaire, 1, 400)
      WHERE  demande_id = v_rev.demande_id;
      UPDATE vendeur
      SET    statut_validation = CASE p_decision WHEN 'ACCEPTE' THEN 'VALIDE' ELSE 'REFUSE' END,
             date_validation = SYSTIMESTAMP
      WHERE  vendeur_id = (SELECT vendeur_id FROM demande_vendeur WHERE demande_id = v_rev.demande_id);
      hist('DEMANDE_VENDEUR', v_rev.demande_id, 'ESCALADE',
           CASE p_decision WHEN 'ACCEPTE' THEN 'ACCEPTEE' ELSE 'REFUSEE' END,
           p_commentaire, p_directeur_id);
    ELSE
      UPDATE produit SET statut = p_decision WHERE produit_id = v_rev.produit_id;
      hist('PRODUIT', v_rev.produit_id, 'ESCALADE', p_decision, p_commentaire, p_directeur_id);
    END IF;
    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK TO sp_escalade;
      RAISE;
  END resoudre_escalade;

END pkg_admin;
/
SHOW ERRORS

-- Verification : aucune erreur de compilation
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name = 'PKG_ADMIN' ORDER BY object_type;

-- Droits provisoires pour l'API (le script final 09_securite.sql de la Personne A les reprend)
GRANT EXECUTE ON pkg_admin TO ecom_app;

-- ============================================================
-- 07_packages.sql  (Personne B)
-- A executer en tant que ECOM_OWNER, apres 02_tables.sql.
-- Contient : pkg_securite (comptes, hachage SHA-256 + sel)
--            pkg_validation (validation automatique vendeurs/produits,
--                            boutiques, revision par les superviseurs)
--
-- Codes d'erreur documentes (RAISE_APPLICATION_ERROR) :
--  -20001 Email deja utilise
--  -20002 Role non autorise pour l'inscription publique (ACHETEUR ou VENDEUR seulement)
--  -20003 Mot de passe trop court (8 caracteres minimum)
--  -20004 Identifiants invalides
--  -20010 Utilisateur introuvable, inactif ou pas de role VENDEUR
--  -20011 Ce vendeur a deja soumis une demande
--  -20012 Categorie introuvable
--  -20013 Vendeur non valide
--  -20014 Boutique introuvable, inactive ou appartenant a un autre vendeur
--  -20015 Produit deja existant dans cette boutique
--  -20016 Revision introuvable ou deja traitee
--  -20017 Revision affectee a un autre superviseur
--  -20018 Decision invalide ou commentaire obligatoire
--  -20019 NIF deja utilise par un vendeur non refuse
--  -20020 Aucun superviseur actif disponible
--  -20021 Nom de boutique deja utilise
--  -20022 Prix ou stock invalide
--  -20023 Nom et description obligatoires
--  -20030 Seuils de validation non configures
-- (Les messages sont volontairement sans accents : encodage SQL*Plus.)
-- ============================================================
SET ECHO ON

-- ------------------------------------------------------------
-- PACKAGE pkg_securite
-- ------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_securite AS
  FUNCTION generer_sel RETURN RAW;
  FUNCTION hacher(p_mdp IN VARCHAR2, p_sel IN RAW) RETURN RAW;
  PROCEDURE creer_utilisateur(p_email IN VARCHAR2, p_nom IN VARCHAR2, p_telephone IN VARCHAR2,
                              p_mdp IN VARCHAR2, p_role IN VARCHAR2, p_utilisateur_id OUT NUMBER);
  FUNCTION authentifier(p_email IN VARCHAR2, p_mdp IN VARCHAR2) RETURN NUMBER;
END pkg_securite;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY pkg_securite AS

  FUNCTION generer_sel RETURN RAW IS
  BEGIN
    RETURN DBMS_CRYPTO.RANDOMBYTES(16);
  END generer_sel;

  -- Empreinte = SHA-256( sel || mot de passe en UTF-8 )
  FUNCTION hacher(p_mdp IN VARCHAR2, p_sel IN RAW) RETURN RAW IS
  BEGIN
    RETURN DBMS_CRYPTO.HASH(
             UTL_RAW.CONCAT(p_sel, UTL_I18N.STRING_TO_RAW(p_mdp, 'AL32UTF8')),
             DBMS_CRYPTO.HASH_SH256);
  END hacher;

  PROCEDURE creer_utilisateur(p_email IN VARCHAR2, p_nom IN VARCHAR2, p_telephone IN VARCHAR2,
                              p_mdp IN VARCHAR2, p_role IN VARCHAR2, p_utilisateur_id OUT NUMBER) IS
    v_sel RAW(16);
  BEGIN
    IF p_role IS NULL OR p_role NOT IN ('ACHETEUR','VENDEUR') THEN
      RAISE_APPLICATION_ERROR(-20002, 'Role non autorise pour l''inscription');
    END IF;
    IF p_mdp IS NULL OR LENGTH(p_mdp) < 8 THEN
      RAISE_APPLICATION_ERROR(-20003, 'Mot de passe trop court (8 caracteres minimum)');
    END IF;
    v_sel := generer_sel;
    INSERT INTO utilisateur (email, nom_complet, telephone, mdp_hash, mdp_sel, role_app, statut)
    VALUES (LOWER(TRIM(p_email)), p_nom, p_telephone, hacher(p_mdp, v_sel), v_sel, p_role, 'ACTIF')
    RETURNING utilisateur_id INTO p_utilisateur_id;
    COMMIT;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      ROLLBACK;
      RAISE_APPLICATION_ERROR(-20001, 'Email deja utilise');
  END creer_utilisateur;

  -- Retourne l'identifiant si email + mot de passe sont corrects, sinon erreur -20004
  -- (meme message dans les deux cas pour ne pas reveler si l'email existe)
  FUNCTION authentifier(p_email IN VARCHAR2, p_mdp IN VARCHAR2) RETURN NUMBER IS
    v_id   utilisateur.utilisateur_id%TYPE;
    v_hash utilisateur.mdp_hash%TYPE;
    v_sel  utilisateur.mdp_sel%TYPE;
  BEGIN
    SELECT utilisateur_id, mdp_hash, mdp_sel INTO v_id, v_hash, v_sel
    FROM   utilisateur
    WHERE  email = LOWER(TRIM(p_email)) AND statut = 'ACTIF';
    IF hacher(p_mdp, v_sel) <> v_hash THEN
      RAISE_APPLICATION_ERROR(-20004, 'Identifiants invalides');
    END IF;
    RETURN v_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20004, 'Identifiants invalides');
  END authentifier;

END pkg_securite;
/
SHOW ERRORS

-- ------------------------------------------------------------
-- PACKAGE pkg_validation
-- ------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_validation AS
  -- Fonction de calcul utilisable dans un SELECT (charge d'un superviseur)
  FUNCTION nb_revisions_ouvertes(p_superviseur_id IN NUMBER) RETURN NUMBER;

  PROCEDURE soumettre_vendeur(p_utilisateur_id IN NUMBER, p_raison_sociale IN VARCHAR2,
                              p_nif IN VARCHAR2, p_telephone IN VARCHAR2, p_adresse IN VARCHAR2,
                              p_demande_id OUT NUMBER, p_statut OUT VARCHAR2);

  PROCEDURE creer_boutique(p_vendeur_id IN NUMBER, p_nom IN VARCHAR2, p_description IN VARCHAR2,
                           p_boutique_id OUT NUMBER);

  PROCEDURE ajouter_produit(p_vendeur_id IN NUMBER, p_boutique_id IN NUMBER, p_categorie_id IN NUMBER,
                            p_nom IN VARCHAR2, p_description IN VARCHAR2, p_prix IN NUMBER,
                            p_stock IN NUMBER, p_produit_id OUT NUMBER, p_statut OUT VARCHAR2);

  PROCEDURE decider_revision(p_revision_id IN NUMBER, p_superviseur_id IN NUMBER,
                             p_decision IN VARCHAR2, p_commentaire IN VARCHAR2);
END pkg_validation;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY pkg_validation AS

  TYPE t_controle IS RECORD (
    regle_id NUMBER, code VARCHAR2(30), resultat VARCHAR2(5), points NUMBER, detail VARCHAR2(300));
  TYPE t_controles IS TABLE OF t_controle INDEX BY PLS_INTEGER;

  -- ---------- utilitaires prives ----------

  PROCEDURE hist(p_table IN VARCHAR2, p_id IN NUMBER, p_old IN VARCHAR2, p_new IN VARCHAR2,
                 p_type IN VARCHAR2, p_motif IN VARCHAR2, p_auteur IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    INSERT INTO historique_decision
      (table_cible, ligne_id, ancienne_valeur, nouvelle_valeur, type_auteur, auteur, motif)
    VALUES
      (p_table, p_id, p_old, p_new, p_type,
       NVL(p_auteur, NVL(SYS_CONTEXT('USERENV','CLIENT_IDENTIFIER'), SYS_CONTEXT('USERENV','SESSION_USER'))),
       SUBSTR(p_motif, 1, 400));
  END hist;

  PROCEDURE noter(p_controles IN OUT NOCOPY t_controles, p_regle_id IN NUMBER, p_code IN VARCHAR2,
                  p_penalite IN NUMBER, p_bloquant IN VARCHAR2, p_ok IN BOOLEAN, p_detail IN VARCHAR2,
                  p_perdu IN OUT NUMBER, p_bloque IN OUT BOOLEAN) IS
    n PLS_INTEGER := p_controles.COUNT + 1;
  BEGIN
    p_controles(n).regle_id := p_regle_id;
    p_controles(n).code     := p_code;
    IF p_ok THEN
      p_controles(n).resultat := 'OK';
      p_controles(n).points   := 0;
    ELSE
      p_controles(n).resultat := 'ECHEC';
      p_controles(n).points   := p_penalite;
      p_controles(n).detail   := p_detail;
      p_perdu := p_perdu + p_penalite;
      IF p_bloquant = 'O' THEN p_bloque := TRUE; END IF;
    END IF;
  END noter;

  PROCEDURE lire_seuils(p_cible IN VARCHAR2, p_accept OUT NUMBER, p_refus OUT NUMBER) IS
  BEGIN
    SELECT seuil_accept, seuil_refus INTO p_accept, p_refus
    FROM   parametre_validation WHERE cible = p_cible;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20030, 'Seuils de validation non configures');
  END lire_seuils;

  -- 'A' = accepter, 'R' = refuser, 'V' = envoyer en revision
  FUNCTION decider(p_score IN NUMBER, p_bloque IN BOOLEAN, p_accept IN NUMBER, p_refus IN NUMBER)
    RETURN VARCHAR2 IS
  BEGIN
    IF p_bloque OR p_score < p_refus THEN RETURN 'R';
    ELSIF p_score >= p_accept THEN RETURN 'A';
    ELSE RETURN 'V';
    END IF;
  END decider;

  FUNCTION resumer(p_controles IN t_controles, p_score IN NUMBER) RETURN VARCHAR2 IS
    v VARCHAR2(400) := 'Score ' || TO_CHAR(p_score) || '.';
  BEGIN
    FOR i IN 1 .. p_controles.COUNT LOOP
      IF p_controles(i).resultat = 'ECHEC' THEN
        v := v || ' ' || p_controles(i).code || ';';
      END IF;
    END LOOP;
    RETURN SUBSTR(v, 1, 400);
  END resumer;

  -- ---------- evaluation d'un vendeur ----------
  PROCEDURE evaluer_vendeur(p_utilisateur_id IN NUMBER, p_nif IN VARCHAR2, p_tel IN VARCHAR2,
                            p_adresse IN VARCHAR2, p_controles IN OUT NOCOPY t_controles,
                            p_score OUT NUMBER, p_bloque OUT BOOLEAN) IS
    v_ok BOOLEAN; v_detail VARCHAR2(300); v_n NUMBER; v_perdu NUMBER := 0;
  BEGIN
    p_bloque := FALSE;
    FOR r IN (SELECT regle_id, code, type_controle, parametre, penalite, bloquant
              FROM regle_validation WHERE cible = 'VENDEUR' AND actif = 'O' ORDER BY regle_id) LOOP
      v_ok := TRUE; v_detail := NULL;
      IF r.type_controle = 'FORMAT' THEN
        IF r.code = 'V_NIF_FORMAT' THEN
          IF p_nif IS NULL OR NOT REGEXP_LIKE(p_nif, r.parametre) THEN
            v_ok := FALSE; v_detail := 'Format du NIF invalide';
          END IF;
        ELSIF r.code = 'V_TEL_MR' THEN
          IF p_tel IS NULL OR NOT REGEXP_LIKE(p_tel, r.parametre) THEN
            v_ok := FALSE; v_detail := 'Telephone non conforme (+222 et 8 chiffres)';
          END IF;
        END IF;
      ELSIF r.type_controle = 'DOUBLON' THEN
        IF r.parametre = 'NIF' THEN
          SELECT COUNT(*) INTO v_n FROM vendeur
          WHERE nif = p_nif AND statut_validation <> 'REFUSE' AND vendeur_id <> p_utilisateur_id;
          IF v_n > 0 THEN v_ok := FALSE; v_detail := 'NIF deja utilise'; END IF;
        ELSIF r.parametre = 'TELEPHONE' THEN
          SELECT COUNT(*) INTO v_n FROM vendeur
          WHERE telephone = p_tel AND statut_validation <> 'REFUSE' AND vendeur_id <> p_utilisateur_id;
          IF v_n > 0 THEN v_ok := FALSE; v_detail := 'Telephone deja utilise'; END IF;
        END IF;
      ELSIF r.type_controle = 'COMPLETUDE' THEN
        IF r.parametre = 'ADRESSE' AND TRIM(p_adresse) IS NULL THEN
          v_ok := FALSE; v_detail := 'Adresse manquante';
        END IF;
      END IF;
      noter(p_controles, r.regle_id, r.code, r.penalite, r.bloquant, v_ok, v_detail, v_perdu, p_bloque);
    END LOOP;
    p_score := GREATEST(0, 100 - v_perdu);
  END evaluer_vendeur;

  -- ---------- evaluation d'un produit ----------
  PROCEDURE evaluer_produit(p_vendeur_id IN NUMBER, p_boutique_id IN NUMBER, p_nom IN VARCHAR2,
                            p_description IN VARCHAR2, p_prix IN NUMBER,
                            p_prix_min IN NUMBER, p_prix_max IN NUMBER, p_interdite IN VARCHAR2,
                            p_controles IN OUT NOCOPY t_controles,
                            p_score OUT NUMBER, p_bloque OUT BOOLEAN) IS
    v_ok BOOLEAN; v_detail VARCHAR2(300); v_n NUMBER; v_perdu NUMBER := 0;
    v_texte VARCHAR2(2200) := LOWER(p_nom || ' ' || p_description);
  BEGIN
    p_bloque := FALSE;
    FOR r IN (SELECT regle_id, code, type_controle, parametre, penalite, bloquant
              FROM regle_validation WHERE cible = 'PRODUIT' AND actif = 'O' ORDER BY regle_id) LOOP
      v_ok := TRUE; v_detail := NULL;
      IF r.type_controle = 'COMPLETUDE' THEN
        IF LENGTH(TRIM(p_description)) < TO_NUMBER(r.parametre) OR TRIM(p_description) IS NULL THEN
          v_ok := FALSE; v_detail := 'Description trop courte (minimum ' || r.parametre || ' caracteres)';
        END IF;
      ELSIF r.type_controle = 'PLAGE_PRIX' THEN
        IF p_prix < p_prix_min OR p_prix > p_prix_max THEN
          v_ok := FALSE; v_detail := 'Prix hors de la plage de la categorie';
        END IF;
      ELSIF r.type_controle = 'CATEGORIE' THEN
        IF p_interdite = 'O' THEN v_ok := FALSE; v_detail := 'Categorie interdite'; END IF;
      ELSIF r.type_controle = 'DOUBLON' THEN
        IF r.parametre = 'NOM' THEN
          SELECT COUNT(*) INTO v_n
          FROM   produit p JOIN boutique b ON b.boutique_id = p.boutique_id
          WHERE  b.vendeur_id = p_vendeur_id
          AND    p.nom_normalise = LOWER(TRIM(p_nom))
          AND    p.boutique_id <> p_boutique_id;
          IF v_n > 0 THEN v_ok := FALSE; v_detail := 'Meme nom dans une autre boutique du vendeur'; END IF;
        END IF;
      ELSIF r.type_controle = 'MOT_INTERDIT' THEN
        -- mot entier uniquement : "arme" ne bloque pas "alarme"
        IF REGEXP_LIKE(v_texte, '(^|[^a-z])(' || r.parametre || ')([^a-z]|$)') THEN
          v_ok := FALSE; v_detail := 'Mot interdit detecte';
        END IF;
      END IF;
      noter(p_controles, r.regle_id, r.code, r.penalite, r.bloquant, v_ok, v_detail, v_perdu, p_bloque);
    END LOOP;
    p_score := GREATEST(0, 100 - v_perdu);
  END evaluer_produit;

  -- ---------- affectation d'un cas incertain a un superviseur ----------
  -- Priorite aux superviseurs competents dans la categorie, puis a la charge la plus faible.
  PROCEDURE assigner_revision(p_demande_id IN NUMBER, p_produit_id IN NUMBER, p_categorie_id IN NUMBER) IS
    v_sup superviseur.superviseur_id%TYPE;
  BEGIN
    SELECT superviseur_id INTO v_sup FROM (
      SELECT s.superviseur_id
      FROM   superviseur s
      WHERE  s.actif = 'O'
      ORDER  BY CASE WHEN p_categorie_id IS NOT NULL AND EXISTS
                       (SELECT 1 FROM superviseur_categorie sc
                        WHERE sc.superviseur_id = s.superviseur_id AND sc.categorie_id = p_categorie_id)
                     THEN 0 ELSE 1 END,
                pkg_validation.nb_revisions_ouvertes(s.superviseur_id),
                s.superviseur_id)
    WHERE ROWNUM = 1;
    INSERT INTO revision_manuelle (demande_id, produit_id, superviseur_id)
    VALUES (p_demande_id, p_produit_id, v_sup);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20020, 'Aucun superviseur actif disponible');
  END assigner_revision;

  -- ---------- API publique ----------

  FUNCTION nb_revisions_ouvertes(p_superviseur_id IN NUMBER) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v FROM revision_manuelle
    WHERE superviseur_id = p_superviseur_id AND statut_revision = 'ASSIGNEE';
    RETURN v;
  END nb_revisions_ouvertes;

  PROCEDURE soumettre_vendeur(p_utilisateur_id IN NUMBER, p_raison_sociale IN VARCHAR2,
                              p_nif IN VARCHAR2, p_telephone IN VARCHAR2, p_adresse IN VARCHAR2,
                              p_demande_id OUT NUMBER, p_statut OUT VARCHAR2) IS
    v_role utilisateur.role_app%TYPE;
    v_n NUMBER; v_score NUMBER; v_bloque BOOLEAN; v_acc NUMBER; v_ref NUMBER; v_dec VARCHAR2(1);
    v_controles t_controles; v_statut_v vendeur.statut_validation%TYPE; v_motif VARCHAR2(400);
  BEGIN
    SAVEPOINT sp_vendeur;
    BEGIN
      SELECT role_app INTO v_role FROM utilisateur
      WHERE utilisateur_id = p_utilisateur_id AND statut = 'ACTIF';
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20010, 'Utilisateur introuvable ou inactif');
    END;
    IF v_role <> 'VENDEUR' THEN
      RAISE_APPLICATION_ERROR(-20010, 'Cet utilisateur n''a pas le role VENDEUR');
    END IF;
    SELECT COUNT(*) INTO v_n FROM vendeur WHERE vendeur_id = p_utilisateur_id;
    IF v_n > 0 THEN
      RAISE_APPLICATION_ERROR(-20011, 'Une demande a deja ete soumise');
    END IF;

    evaluer_vendeur(p_utilisateur_id, p_nif, p_telephone, p_adresse, v_controles, v_score, v_bloque);
    lire_seuils('VENDEUR', v_acc, v_ref);
    v_dec := decider(v_score, v_bloque, v_acc, v_ref);
    p_statut   := CASE v_dec WHEN 'A' THEN 'ACCEPTEE' WHEN 'R' THEN 'REFUSEE' ELSE 'EN_REVISION' END;
    v_statut_v := CASE v_dec WHEN 'A' THEN 'VALIDE'   WHEN 'R' THEN 'REFUSE'  ELSE 'EN_ATTENTE'  END;
    v_motif    := resumer(v_controles, v_score);

    INSERT INTO vendeur (vendeur_id, raison_sociale, nif, telephone, adresse, statut_validation, date_validation)
    VALUES (p_utilisateur_id, p_raison_sociale, p_nif, p_telephone, p_adresse, v_statut_v,
            CASE WHEN v_dec IN ('A','R') THEN SYSTIMESTAMP END);

    INSERT INTO demande_vendeur (vendeur_id, score_auto, statut, motif, date_decision)
    VALUES (p_utilisateur_id, v_score, p_statut, v_motif,
            CASE WHEN v_dec IN ('A','R') THEN SYSTIMESTAMP END)
    RETURNING demande_id INTO p_demande_id;

    FOR i IN 1 .. v_controles.COUNT LOOP
      INSERT INTO controle_auto (demande_id, regle_id, resultat, points_perdus, detail)
      VALUES (p_demande_id, v_controles(i).regle_id, v_controles(i).resultat,
              v_controles(i).points, v_controles(i).detail);
    END LOOP;

    hist('DEMANDE_VENDEUR', p_demande_id, 'SOUMISE', p_statut, 'AUTO', v_motif);
    IF v_dec = 'V' THEN
      assigner_revision(p_demande_id, NULL, NULL);
    END IF;
    COMMIT;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      ROLLBACK TO sp_vendeur;
      RAISE_APPLICATION_ERROR(-20019, 'NIF deja utilise par un vendeur non refuse');
    WHEN OTHERS THEN
      ROLLBACK TO sp_vendeur;
      RAISE;
  END soumettre_vendeur;

  PROCEDURE creer_boutique(p_vendeur_id IN NUMBER, p_nom IN VARCHAR2, p_description IN VARCHAR2,
                           p_boutique_id OUT NUMBER) IS
    v_statut vendeur.statut_validation%TYPE;
  BEGIN
    BEGIN
      SELECT statut_validation INTO v_statut FROM vendeur WHERE vendeur_id = p_vendeur_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20013, 'Vendeur non valide');
    END;
    IF v_statut <> 'VALIDE' THEN
      RAISE_APPLICATION_ERROR(-20013, 'Vendeur non valide');
    END IF;
    INSERT INTO boutique (vendeur_id, nom, description)
    VALUES (p_vendeur_id, p_nom, p_description)
    RETURNING boutique_id INTO p_boutique_id;
    COMMIT;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      ROLLBACK;
      RAISE_APPLICATION_ERROR(-20021, 'Nom de boutique deja utilise');
  END creer_boutique;

  PROCEDURE ajouter_produit(p_vendeur_id IN NUMBER, p_boutique_id IN NUMBER, p_categorie_id IN NUMBER,
                            p_nom IN VARCHAR2, p_description IN VARCHAR2, p_prix IN NUMBER,
                            p_stock IN NUMBER, p_produit_id OUT NUMBER, p_statut OUT VARCHAR2) IS
    v_statut_v vendeur.statut_validation%TYPE;
    v_n NUMBER; v_prix_min NUMBER; v_prix_max NUMBER; v_interdite CHAR(1);
    v_score NUMBER; v_bloque BOOLEAN; v_acc NUMBER; v_ref NUMBER; v_dec VARCHAR2(1);
    v_controles t_controles; v_motif VARCHAR2(400);
  BEGIN
    SAVEPOINT sp_produit;
    -- 1. controles d'acces et de forme (erreurs : rien n'est enregistre)
    BEGIN
      SELECT statut_validation INTO v_statut_v FROM vendeur WHERE vendeur_id = p_vendeur_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RAISE_APPLICATION_ERROR(-20013, 'Vendeur non valide');
    END;
    IF v_statut_v <> 'VALIDE' THEN
      RAISE_APPLICATION_ERROR(-20013, 'Vendeur non valide');
    END IF;
    SELECT COUNT(*) INTO v_n FROM boutique
    WHERE boutique_id = p_boutique_id AND vendeur_id = p_vendeur_id AND statut = 'ACTIVE';
    IF v_n = 0 THEN
      RAISE_APPLICATION_ERROR(-20014, 'Boutique introuvable, inactive ou appartenant a un autre vendeur');
    END IF;
    BEGIN
      SELECT prix_min, prix_max, interdite INTO v_prix_min, v_prix_max, v_interdite
      FROM   categorie WHERE categorie_id = p_categorie_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RAISE_APPLICATION_ERROR(-20012, 'Categorie introuvable');
    END;
    IF TRIM(p_nom) IS NULL OR TRIM(p_description) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20023, 'Nom et description obligatoires');
    END IF;
    IF p_prix IS NULL OR p_prix <= 0 OR p_stock IS NULL OR p_stock < 0 THEN
      RAISE_APPLICATION_ERROR(-20022, 'Prix ou stock invalide');
    END IF;
    SELECT COUNT(*) INTO v_n FROM produit
    WHERE boutique_id = p_boutique_id AND nom_normalise = LOWER(TRIM(p_nom));
    IF v_n > 0 THEN
      RAISE_APPLICATION_ERROR(-20015, 'Produit deja existant dans cette boutique');
    END IF;

    -- 2. validation automatique
    evaluer_produit(p_vendeur_id, p_boutique_id, p_nom, p_description, p_prix,
                    v_prix_min, v_prix_max, v_interdite, v_controles, v_score, v_bloque);
    lire_seuils('PRODUIT', v_acc, v_ref);
    v_dec := decider(v_score, v_bloque, v_acc, v_ref);
    p_statut := CASE v_dec WHEN 'A' THEN 'ACCEPTE' WHEN 'R' THEN 'REFUSE' ELSE 'EN_REVISION' END;
    v_motif  := resumer(v_controles, v_score);

    -- 3. enregistrement (un produit refuse est conserve avec son statut)
    INSERT INTO produit (boutique_id, categorie_id, nom, description, prix, stock, statut)
    VALUES (p_boutique_id, p_categorie_id, TRIM(p_nom), p_description, p_prix, p_stock, p_statut)
    RETURNING produit_id INTO p_produit_id;

    FOR i IN 1 .. v_controles.COUNT LOOP
      INSERT INTO controle_auto (produit_id, regle_id, resultat, points_perdus, detail)
      VALUES (p_produit_id, v_controles(i).regle_id, v_controles(i).resultat,
              v_controles(i).points, v_controles(i).detail);
    END LOOP;

    hist('PRODUIT', p_produit_id, 'EN_ATTENTE', p_statut, 'AUTO', v_motif);
    IF v_dec = 'V' THEN
      assigner_revision(NULL, p_produit_id, p_categorie_id);
    END IF;
    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK TO sp_produit;
      RAISE;
  END ajouter_produit;

  PROCEDURE decider_revision(p_revision_id IN NUMBER, p_superviseur_id IN NUMBER,
                             p_decision IN VARCHAR2, p_commentaire IN VARCHAR2) IS
    v_rev revision_manuelle%ROWTYPE;
    v_auteur VARCHAR2(40) := 'superviseur#' || p_superviseur_id;
  BEGIN
    SAVEPOINT sp_revision;
    IF p_decision IS NULL OR p_decision NOT IN ('ACCEPTE','REFUSE','ESCALADE')
       OR TRIM(p_commentaire) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20018, 'Decision invalide ou commentaire obligatoire');
    END IF;
    -- verrou : deux superviseurs ne peuvent pas traiter la meme revision en meme temps
    BEGIN
      SELECT * INTO v_rev FROM revision_manuelle WHERE revision_id = p_revision_id FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RAISE_APPLICATION_ERROR(-20016, 'Revision introuvable ou deja traitee');
    END;
    IF v_rev.statut_revision <> 'ASSIGNEE' THEN
      RAISE_APPLICATION_ERROR(-20016, 'Revision introuvable ou deja traitee');
    END IF;
    IF v_rev.superviseur_id <> p_superviseur_id THEN
      RAISE_APPLICATION_ERROR(-20017, 'Revision affectee a un autre superviseur');
    END IF;

    UPDATE revision_manuelle
    SET    statut_revision = CASE WHEN p_decision = 'ESCALADE' THEN 'ESCALADEE' ELSE 'DECIDEE' END,
           decision = p_decision, commentaire = SUBSTR(p_commentaire, 1, 400), date_decision = SYSTIMESTAMP
    WHERE  revision_id = p_revision_id;

    IF p_decision <> 'ESCALADE' THEN
      IF v_rev.demande_id IS NOT NULL THEN
        UPDATE demande_vendeur
        SET    statut = CASE p_decision WHEN 'ACCEPTE' THEN 'ACCEPTEE' ELSE 'REFUSEE' END,
               date_decision = SYSTIMESTAMP, motif = SUBSTR(p_commentaire, 1, 400)
        WHERE  demande_id = v_rev.demande_id;
        UPDATE vendeur
        SET    statut_validation = CASE p_decision WHEN 'ACCEPTE' THEN 'VALIDE' ELSE 'REFUSE' END,
               date_validation = SYSTIMESTAMP
        WHERE  vendeur_id = (SELECT vendeur_id FROM demande_vendeur WHERE demande_id = v_rev.demande_id);
        hist('DEMANDE_VENDEUR', v_rev.demande_id, 'EN_REVISION',
             CASE p_decision WHEN 'ACCEPTE' THEN 'ACCEPTEE' ELSE 'REFUSEE' END,
             'SUPERVISEUR', p_commentaire, v_auteur);
      ELSE
        UPDATE produit
        SET    statut = CASE p_decision WHEN 'ACCEPTE' THEN 'ACCEPTE' ELSE 'REFUSE' END
        WHERE  produit_id = v_rev.produit_id;
        hist('PRODUIT', v_rev.produit_id, 'EN_REVISION', p_decision, 'SUPERVISEUR', p_commentaire, v_auteur);
      END IF;
    ELSE
      hist(CASE WHEN v_rev.demande_id IS NOT NULL THEN 'DEMANDE_VENDEUR' ELSE 'PRODUIT' END,
           NVL(v_rev.demande_id, v_rev.produit_id), 'EN_REVISION', 'ESCALADE',
           'SUPERVISEUR', p_commentaire, v_auteur);
    END IF;
    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK TO sp_revision;
      RAISE;
  END decider_revision;

END pkg_validation;
/
SHOW ERRORS

-- Verification : aucune erreur de compilation
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('PKG_SECURITE','PKG_VALIDATION') ORDER BY object_name, object_type;

-- ------------------------------------------------------------
-- Droits provisoires pour le developpement de l'API (Personne B).
-- Le script final 09_securite.sql (Personne A) reprend et complete ces droits.
-- ------------------------------------------------------------
GRANT EXECUTE ON pkg_securite   TO ecom_app;
GRANT EXECUTE ON pkg_validation TO ecom_app;

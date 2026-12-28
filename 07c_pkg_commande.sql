-- ============================================================
-- 07d_pkg_commande.sql
-- A executer en tant que ECOM_OWNER
-- ============================================================
SET ECHO ON

CREATE OR REPLACE PACKAGE pkg_commande AS

  -- Creer une commande avec plusieurs lignes (produit_id, quantite)
  PROCEDURE creer_commande(
    p_acheteur_id IN  NUMBER,
    p_produit_ids IN  sys.odcinumberlist,
    p_quantites   IN  sys.odcinumberlist,
    p_commande_id OUT NUMBER
  );

  -- Enregistrer un paiement pour une commande
  PROCEDURE enregistrer_paiement(
    p_commande_id  IN NUMBER,
    p_montant      IN NUMBER,
    p_mode         IN VARCHAR2,
    p_paiement_id  OUT NUMBER
  );

  -- Mettre a jour la livraison (expedition ou livraison)
  PROCEDURE maj_livraison(
    p_livraison_id IN NUMBER,
    p_nouveau_statut IN VARCHAR2
  );

END pkg_commande;
/

CREATE OR REPLACE PACKAGE BODY pkg_commande AS

  PROCEDURE creer_commande(
    p_acheteur_id IN  NUMBER,
    p_produit_ids IN  sys.odcinumberlist,
    p_quantites   IN  sys.odcinumberlist,
    p_commande_id OUT NUMBER
  ) IS
    v_total NUMBER := 0;
    v_stock produit.stock%TYPE;
    v_prix  produit.prix%TYPE;
    v_statut produit.statut%TYPE;
    v_role utilisateur.role_app%TYPE;
  BEGIN
    -- Verifier role ACHETEUR
    SELECT role_app INTO v_role FROM utilisateur WHERE utilisateur_id = p_acheteur_id;
    IF v_role <> 'ACHETEUR' THEN
      RAISE_APPLICATION_ERROR(-20060, 'Seul un acheteur peut passer commande');
    END IF;

    -- Creer la commande (statut CONFIRMEE, total 0 pour l'instant)
    INSERT INTO commande (acheteur_id, statut, total)
    VALUES (p_acheteur_id, 'CONFIRMEE', 0)
    RETURNING commande_id INTO p_commande_id;

    -- Traiter chaque ligne
    FOR i IN 1 .. p_produit_ids.COUNT LOOP
      -- Verrouiller le produit pour mise a jour
      SELECT stock, prix, statut
      INTO v_stock, v_prix, v_statut
      FROM produit
      WHERE produit_id = p_produit_ids(i)
      FOR UPDATE;

      IF v_statut <> 'ACCEPTE' THEN
        RAISE_APPLICATION_ERROR(-20061, 'Produit non disponible : ' || p_produit_ids(i));
      END IF;

      IF v_stock < p_quantites(i) THEN
        RAISE_APPLICATION_ERROR(-20062, 'Stock insuffisant pour produit ' || p_produit_ids(i));
      END IF;

      -- Inserer ligne
      INSERT INTO ligne_commande (commande_id, produit_id, quantite, prix_unitaire)
      VALUES (p_commande_id, p_produit_ids(i), p_quantites(i), v_prix);

      -- Mettre a jour stock
      UPDATE produit SET stock = stock - p_quantites(i)
      WHERE produit_id = p_produit_ids(i);

      v_total := v_total + (v_prix * p_quantites(i));
    END LOOP;

    -- Mettre a jour total
    UPDATE commande SET total = v_total WHERE commande_id = p_commande_id;

    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      RAISE;
  END creer_commande;

  PROCEDURE enregistrer_paiement(
    p_commande_id  IN NUMBER,
    p_montant      IN NUMBER,
    p_mode         IN VARCHAR2,
    p_paiement_id  OUT NUMBER
  ) IS
    v_total commande.total%TYPE;
  BEGIN
    SELECT total INTO v_total FROM commande WHERE commande_id = p_commande_id;

    IF p_montant < v_total THEN
      RAISE_APPLICATION_ERROR(-20063, 'Montant insuffisant');
    END IF;

    INSERT INTO paiement (commande_id, montant, mode_paiement, statut)
    VALUES (p_commande_id, p_montant, p_mode, 'REUSSI')
    RETURNING paiement_id INTO p_paiement_id;

    UPDATE commande SET statut = 'PAYEE' WHERE commande_id = p_commande_id;

    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      RAISE;
  END enregistrer_paiement;

  PROCEDURE maj_livraison(
    p_livraison_id IN NUMBER,
    p_nouveau_statut IN VARCHAR2
  ) IS
  BEGIN
    UPDATE livraison
    SET statut = p_nouveau_statut,
        date_expedition = CASE WHEN p_nouveau_statut = 'EXPEDIEE' THEN SYSTIMESTAMP ELSE date_expedition END,
        date_livraison  = CASE WHEN p_nouveau_statut = 'LIVREE' THEN SYSTIMESTAMP ELSE date_livraison END
    WHERE livraison_id = p_livraison_id;

    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20064, 'Livraison introuvable');
    END IF;

    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      RAISE;
  END maj_livraison;

END pkg_commande;
/
SHOW ERRORS
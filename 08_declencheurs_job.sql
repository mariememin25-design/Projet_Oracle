-- ============================================================
-- 08_declencheurs_job.sql
-- A executer en tant que ECOM_OWNER
-- ============================================================
SET ECHO ON

-- 1. Trigger : historique_decision est append-only
CREATE OR REPLACE TRIGGER trg_hist_append_only
BEFORE UPDATE OR DELETE ON historique_decision
FOR EACH ROW
BEGIN
  RAISE_APPLICATION_ERROR(-20070, 'Table historique_decision est en lecture seule');
END;
/

-- 2. Trigger : superviseur doit etre autorise par un DIRECTEUR
CREATE OR REPLACE TRIGGER trg_sup_autorisation
BEFORE INSERT ON superviseur
FOR EACH ROW
DECLARE
  v_role utilisateur.role_app%TYPE;
BEGIN
  SELECT role_app INTO v_role
  FROM utilisateur
  WHERE utilisateur_id = :NEW.autorise_par;

  IF v_role <> 'DIRECTEUR' THEN
    RAISE_APPLICATION_ERROR(-20071, 'Superviseur doit etre autorise par un directeur');
  END IF;
END;
/

-- 3. Trigger : coherence des dates de livraison
CREATE OR REPLACE TRIGGER trg_livraison_dates
BEFORE UPDATE ON livraison
FOR EACH ROW
BEGIN
  IF :NEW.statut = 'EXPEDIEE' AND :NEW.date_expedition IS NULL THEN
    :NEW.date_expedition := SYSTIMESTAMP;
  END IF;
  IF :NEW.statut = 'LIVREE' AND :NEW.date_livraison IS NULL THEN
    :NEW.date_livraison := SYSTIMESTAMP;
  END IF;
END;
/

-- 4. Fonction : etat d'un produit a une date passee
--    (retourne son statut historique le plus recent avant p_date)
CREATE OR REPLACE FUNCTION etat_produit_a_date(
  p_produit_id IN NUMBER,
  p_date       IN TIMESTAMP
) RETURN VARCHAR2 IS
  v_etat produit.statut%TYPE;
BEGIN
  SELECT nouvelle_valeur INTO v_etat
  FROM (
    SELECT nouvelle_valeur, date_operation
    FROM historique_decision
    WHERE table_cible = 'PRODUIT'
      AND ligne_id = p_produit_id
      AND date_operation <= p_date
    ORDER BY date_operation DESC
  )
  WHERE ROWNUM = 1;

  RETURN v_etat;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RETURN NULL;
END etat_produit_a_date;
/

-- 5. Job DBMS_SCHEDULER : nettoyage quotidien des revisions expirees
BEGIN
  DBMS_SCHEDULER.CREATE_JOB(
    job_name        => 'JOB_NETTOYAGE_REVISIONS',
    job_type        => 'PLSQL_BLOCK',
    job_action      => 'BEGIN
      UPDATE revision_manuelle
      SET statut_revision = ''ESCALADEE''
      WHERE statut_revision = ''ASSIGNEE''
        AND date_assignation < SYSTIMESTAMP - INTERVAL ''7'' DAY;
      COMMIT;
    END;',
    start_date      => SYSTIMESTAMP,
    repeat_interval => 'FREQ=DAILY;BYHOUR=2;BYMINUTE=0',
    enabled         => TRUE,
    comments        => 'Escalade automatique des revisions non traitees apres 7 jours'
  );
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('Job deja existant ou erreur : ' || SQLERRM);
END;
/
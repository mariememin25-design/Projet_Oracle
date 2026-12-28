-- ============================================================
-- 03b_ajustements_donnees.sql  (Personne A)
-- A executer en ECOM_OWNER juste APRES 03_donnees.sql (une seule fois).
-- But : ajouter des cas particuliers realistes, sinon trois requetes de 05 ne renvoient rien :
--   * Q1 / Q4 : 6 boutiques recentes, avec 300 produits acceptes, sans AUCUNE vente
--   * Q9      : 8 vendeurs avec beaucoup de produits refuses (taux superieur a 10 %)
-- Donnees FICTIVES. Le script se protege contre une deuxieme execution.
-- ============================================================
SET SERVEROUTPUT ON
SET TIMING ON
DECLARE
  v_deja  NUMBER;
  v_cat   categorie.categorie_id%TYPE;
BEGIN
  SELECT COUNT(*) INTO v_deja FROM boutique WHERE nom LIKE 'Nouvelle boutique %';
  IF v_deja > 0 THEN
    DBMS_OUTPUT.PUT_LINE('Ajustements deja appliques : rien a faire.');
    RETURN;
  END IF;
  SELECT categorie_id INTO v_cat FROM categorie WHERE nom = 'Maison et cuisine';

  -- 1. Six boutiques recentes (vendeurs valides) sans aucune vente, avec 50 produits acceptes chacune
  INSERT INTO boutique (vendeur_id, nom, description, statut, date_creation)
    SELECT vendeur_id, 'Nouvelle boutique ' || vendeur_id, 'Ouverte en decembre 2026, aucune vente pour le moment',
           'ACTIVE', TIMESTAMP '2026-12-15 10:00:00'
    FROM  (SELECT vendeur_id FROM vendeur WHERE statut_validation = 'VALIDE' ORDER BY vendeur_id DESC
           FETCH FIRST 6 ROWS ONLY);

  INSERT INTO produit (boutique_id, categorie_id, nom, description, prix, stock, statut, date_creation)
    SELECT b.boutique_id, v_cat, 'Nouveaute ' || b.boutique_id || '-' || g.n,
           'Produit recemment ajoute a la boutique, etat neuf, vendu avec garantie du vendeur. Reference ' || g.n,
           1000 + g.n * 250, 50 + g.n, 'ACCEPTE', TIMESTAMP '2026-12-16 09:00:00'
    FROM   boutique b CROSS JOIN (SELECT LEVEL n FROM dual CONNECT BY LEVEL <= 50) g
    WHERE  b.nom LIKE 'Nouvelle boutique %';

  -- 2. Huit vendeurs dont 20 produits supplementaires ont ete refuses (surveillance)
  INSERT INTO produit (boutique_id, categorie_id, nom, description, prix, stock, statut, date_creation)
    SELECT x.boutique_id, v_cat, 'Lot suspect ' || x.vendeur_id || '-' || g.n,
           'Description jugee insuffisante par le controle automatique. Reference ' || g.n,
           900 + g.n, 10, 'REFUSE', TIMESTAMP '2026-11-20 09:00:00'
    FROM  (SELECT b.vendeur_id, MIN(b.boutique_id) AS boutique_id
           FROM   boutique b JOIN vendeur v ON v.vendeur_id = b.vendeur_id
           WHERE  v.statut_validation = 'VALIDE' AND b.nom NOT LIKE 'Nouvelle boutique %'
           AND    MOD(b.vendeur_id, 25) = 0
           GROUP  BY b.vendeur_id
           FETCH FIRST 8 ROWS ONLY) x
    CROSS JOIN (SELECT LEVEL n FROM dual CONNECT BY LEVEL <= 20) g;

  COMMIT;
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'PRODUIT', cascade => TRUE);
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'BOUTIQUE', cascade => TRUE);
  DBMS_OUTPUT.PUT_LINE('Ajustements appliques.');
END;
/
SELECT (SELECT COUNT(*) FROM boutique WHERE nom LIKE 'Nouvelle boutique %') AS boutiques_sans_vente,
       (SELECT COUNT(*) FROM produit WHERE nom LIKE 'Nouveaute %')          AS produits_sans_vente,
       (SELECT COUNT(*) FROM produit WHERE nom LIKE 'Lot suspect %')        AS produits_refuses_ajoutes
FROM dual;

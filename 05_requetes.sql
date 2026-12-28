-- ============================================================
-- 05_requetes.sql  (Personne A)
-- 12 requetes avancees qui repondent a de vraies questions de gestion.
-- A executer en ECOM_OWNER apres 03 (donnees). Chaque requete est precedee de
-- sa question de gestion et des notions Oracle qu'elle illustre.
-- Couverture exigee : jointures externes (Q1) | sous-requete correlee (Q2) |
-- EXISTS (Q3) / NOT EXISTS (Q4) | ROLLUP (Q5) / CUBE (Q6) | RANK (Q7) |
-- LAG et SUM OVER (Q8) | WITH (Q7, Q8, Q9) | hierarchique et recursive (Q10) |
-- PIVOT (Q11) | MERGE (Q12).
-- ============================================================
SET LINESIZE 220
SET PAGESIZE 60
SET TIMING ON
COLUMN nom FORMAT A40
COLUMN boutique FORMAT A30
COLUMN categorie FORMAT A28
COLUMN arbre FORMAT A40
COLUMN chemin FORMAT A60
COLUMN chiffre_affaires FORMAT 999G999G999G999G999
COLUMN ca_mois_precedent FORMAT 999G999G999G999G999
COLUMN ca_cumule FORMAT 999G999G999G999G999
COLUMN ca FORMAT 999G999G999G999G999

-- ------------------------------------------------------------
-- Q1. Quelles boutiques n'ont encore AUCUNE vente, malgre des produits acceptes ?
--     Jointures externes (LEFT JOIN) en cascade + HAVING.
-- ------------------------------------------------------------
PROMPT === Q1 : boutiques sans aucune vente ===
SELECT b.boutique_id, b.nom AS boutique,
       COUNT(DISTINCT p.produit_id) AS produits_acceptes,
       COUNT(l.produit_id)          AS lignes_vendues
FROM   boutique b
LEFT JOIN produit p        ON p.boutique_id = b.boutique_id AND p.statut = 'ACCEPTE'
LEFT JOIN ligne_commande l ON l.produit_id  = p.produit_id
GROUP  BY b.boutique_id, b.nom
HAVING COUNT(l.produit_id) = 0
ORDER  BY b.boutique_id
FETCH FIRST 20 ROWS ONLY;

-- ------------------------------------------------------------
-- Q2. Quels produits sont plus chers que la moyenne de leur categorie ?
--     Sous-requete correlee (recalculee pour chaque produit).
-- ------------------------------------------------------------
PROMPT === Q2 : produits plus chers que la moyenne de leur categorie ===
SELECT p.produit_id, p.nom, p.prix,
       (SELECT ROUND(AVG(p2.prix)) FROM produit p2
        WHERE p2.categorie_id = p.categorie_id AND p2.statut = 'ACCEPTE') AS prix_moyen_categorie
FROM   produit p
WHERE  p.statut = 'ACCEPTE'
AND    p.prix > (SELECT AVG(p2.prix) FROM produit p2
                 WHERE p2.categorie_id = p.categorie_id AND p2.statut = 'ACCEPTE')
ORDER  BY p.prix DESC
FETCH FIRST 15 ROWS ONLY;

-- ------------------------------------------------------------
-- Q3. Quels acheteurs ont eu au moins une commande annulee en 2026 ? (relance commerciale)
--     EXISTS.
-- ------------------------------------------------------------
PROMPT === Q3 : acheteurs avec une commande annulee en 2026 ===
SELECT u.utilisateur_id, u.nom_complet, u.email
FROM   utilisateur u
WHERE  u.role_app = 'ACHETEUR'
AND    EXISTS (SELECT 1 FROM commande c
               WHERE  c.acheteur_id = u.utilisateur_id
               AND    c.statut = 'ANNULEE'
               AND    c.date_commande >= TIMESTAMP '2026-01-01 00:00:00')
ORDER  BY u.utilisateur_id
FETCH FIRST 15 ROWS ONLY;

-- ------------------------------------------------------------
-- Q4. Quels produits acceptes n'ont jamais ete commandes ? (stock dormant)
--     NOT EXISTS.
-- ------------------------------------------------------------
PROMPT === Q4 : produits acceptes jamais commandes ===
SELECT p.produit_id, p.nom, p.prix, p.stock
FROM   produit p
WHERE  p.statut = 'ACCEPTE'
AND    NOT EXISTS (SELECT 1 FROM ligne_commande l WHERE l.produit_id = p.produit_id)
ORDER  BY p.stock DESC
FETCH FIRST 15 ROWS ONLY;

-- ------------------------------------------------------------
-- Q5. Quel est le chiffre d'affaires par annee et par mois, avec sous-totaux annuels et total general ?
--     GROUP BY ROLLUP + GROUPING.
-- ------------------------------------------------------------
PROMPT === Q5 : chiffre d'affaires par annee et mois (ROLLUP) ===
SELECT EXTRACT(YEAR FROM date_commande)  AS an,
       EXTRACT(MONTH FROM date_commande) AS mois,
       COUNT(*)                          AS nb_commandes,
       SUM(total)                        AS chiffre_affaires,
       CASE WHEN GROUPING(EXTRACT(YEAR FROM date_commande)) = 1 THEN 'TOTAL GENERAL'
            WHEN GROUPING(EXTRACT(MONTH FROM date_commande)) = 1 THEN 'Sous-total annee' END AS niveau
FROM   commande
WHERE  statut <> 'ANNULEE'
GROUP  BY ROLLUP (EXTRACT(YEAR FROM date_commande), EXTRACT(MONTH FROM date_commande))
ORDER  BY an, mois;

-- ------------------------------------------------------------
-- Q6. Quel est le chiffre d'affaires 2026 par categorie ET par mode de paiement, avec tous les croisements ?
--     GROUP BY CUBE.
-- ------------------------------------------------------------
PROMPT === Q6 : chiffre d'affaires par categorie et mode de paiement (CUBE) ===
SELECT NVL(c.nom, '(toutes categories)')            AS categorie,
       NVL(pa.mode_paiement, '(tous modes)')        AS mode_paiement,
       SUM(l.quantite * l.prix_unitaire)            AS chiffre_affaires
FROM   ligne_commande l
JOIN   produit   p  ON p.produit_id   = l.produit_id
JOIN   categorie c  ON c.categorie_id = p.categorie_id
JOIN   commande  co ON co.commande_id = l.commande_id
JOIN   paiement  pa ON pa.commande_id = co.commande_id
WHERE  co.statut <> 'ANNULEE'
AND    co.date_commande >= TIMESTAMP '2026-01-01 00:00:00'
GROUP  BY CUBE (c.nom, pa.mode_paiement)
ORDER  BY GROUPING(c.nom), c.nom, GROUPING(pa.mode_paiement), pa.mode_paiement;

-- ------------------------------------------------------------
-- Q7. Quelles sont les 3 meilleures boutiques de chaque categorie ?
--     WITH + RANK() OVER (PARTITION BY ...).
-- ------------------------------------------------------------
PROMPT === Q7 : top 3 des boutiques par categorie (RANK) ===
WITH ventes AS (
  SELECT p.categorie_id, p.boutique_id, SUM(l.quantite * l.prix_unitaire) AS ca
  FROM   ligne_commande l JOIN produit p ON p.produit_id = l.produit_id
  GROUP  BY p.categorie_id, p.boutique_id
), classement AS (
  SELECT v.categorie_id, v.boutique_id, v.ca,
         RANK() OVER (PARTITION BY v.categorie_id ORDER BY v.ca DESC) AS rang
  FROM   ventes v
)
SELECT c.nom AS categorie, b.nom AS boutique, k.ca AS chiffre_affaires, k.rang
FROM   classement k
JOIN   categorie c ON c.categorie_id = k.categorie_id
JOIN   boutique  b ON b.boutique_id  = k.boutique_id
WHERE  k.rang <= 3
ORDER  BY c.nom, k.rang;

-- ------------------------------------------------------------
-- Q8. Comment evolue le chiffre d'affaires mois apres mois (variation en % et cumul) ?
--     LAG + SUM() OVER (cumul) dans une clause WITH.
-- ------------------------------------------------------------
PROMPT === Q8 : evolution mensuelle, variation et cumul (LAG, SUM OVER) ===
WITH mensuel AS (
  SELECT TRUNC(date_commande, 'MM') AS mois, SUM(total) AS ca
  FROM   commande WHERE statut <> 'ANNULEE'
  GROUP  BY TRUNC(date_commande, 'MM')
)
SELECT mois, ca,
       LAG(ca) OVER (ORDER BY mois) AS ca_mois_precedent,
       ROUND(100 * (ca - LAG(ca) OVER (ORDER BY mois)) / NULLIF(LAG(ca) OVER (ORDER BY mois), 0), 1) AS variation_pct,
       SUM(ca) OVER (ORDER BY mois ROWS UNBOUNDED PRECEDING) AS ca_cumule
FROM   mensuel
ORDER  BY mois;

-- ------------------------------------------------------------
-- Q9. Quels vendeurs ont un taux de produits refuses superieur a 10 % ? (a surveiller)
--     Clause WITH (expression de table).
-- ------------------------------------------------------------
PROMPT === Q9 : vendeurs au taux de refus eleve (WITH) ===
WITH stats AS (
  SELECT b.vendeur_id, COUNT(*) AS total,
         SUM(CASE WHEN p.statut = 'REFUSE' THEN 1 ELSE 0 END) AS refuses
  FROM   produit p JOIN boutique b ON b.boutique_id = p.boutique_id
  WHERE  p.statut <> 'EN_ATTENTE'
  GROUP  BY b.vendeur_id
)
SELECT v.vendeur_id, v.raison_sociale, s.total, s.refuses,
       ROUND(100 * s.refuses / s.total, 1) AS taux_refus_pct
FROM   stats s JOIN vendeur v ON v.vendeur_id = s.vendeur_id
WHERE  s.refuses / s.total > 0.10
ORDER  BY taux_refus_pct DESC
FETCH FIRST 15 ROWS ONLY;

-- ------------------------------------------------------------
-- Q10. Quelle est l'arborescence des categories, avec le nombre de produits acceptes de chacune ?
--      Requete hierarchique (CONNECT BY) puis version recursive (WITH recursif).
-- ------------------------------------------------------------
PROMPT === Q10a : arbre des categories (CONNECT BY) ===
SELECT LPAD(' ', 2 * (LEVEL - 1)) || c.nom AS arbre,
       LEVEL AS niveau,
       SYS_CONNECT_BY_PATH(c.nom, ' > ') AS chemin,
       (SELECT COUNT(*) FROM produit p
        WHERE p.categorie_id = c.categorie_id AND p.statut = 'ACCEPTE') AS produits_acceptes
FROM   categorie c
START  WITH c.parent_id IS NULL
CONNECT BY PRIOR c.categorie_id = c.parent_id
ORDER  SIBLINGS BY c.nom;

PROMPT === Q10b : meme arbre avec WITH recursif ===
WITH arbre (categorie_id, nom, parent_id, niveau) AS (
  SELECT categorie_id, nom, parent_id, 1 FROM categorie WHERE parent_id IS NULL
  UNION ALL
  SELECT c.categorie_id, c.nom, c.parent_id, a.niveau + 1
  FROM   categorie c JOIN arbre a ON c.parent_id = a.categorie_id
)
SELECT categorie_id, nom, niveau FROM arbre ORDER BY niveau, nom;

-- ------------------------------------------------------------
-- Q11. Combien de produits par categorie et par statut de validation ?
--      PIVOT (tableau croise).
-- ------------------------------------------------------------
PROMPT === Q11 : produits par categorie et statut (PIVOT) ===
SELECT *
FROM  (SELECT c.nom AS categorie, p.statut
       FROM   produit p JOIN categorie c ON c.categorie_id = p.categorie_id)
PIVOT (COUNT(*) FOR statut IN ('ACCEPTE' AS acceptes, 'REFUSE' AS refuses,
                               'EN_REVISION' AS en_revision, 'EN_ATTENTE' AS en_attente))
ORDER BY categorie;

-- ------------------------------------------------------------
-- Q12. Le directeur recharge en lot les plages de prix : mettre a jour celles qui existent,
--      creer les nouvelles categories.  MERGE (annule ensuite pour garder la base intacte).
-- ------------------------------------------------------------
PROMPT === Q12 : mise a jour en lot des plages de prix (MERGE) ===
MERGE INTO categorie c
USING (SELECT 'Electronique' AS nom, 500 AS prix_min, 2500000 AS prix_max FROM dual
       UNION ALL SELECT 'Jouets',     100,  250000 FROM dual
       UNION ALL SELECT 'Jardinage',  100,  400000 FROM dual) s
ON (c.nom = s.nom)
WHEN MATCHED THEN
  UPDATE SET c.prix_min = s.prix_min, c.prix_max = s.prix_max
WHEN NOT MATCHED THEN
  INSERT (nom, prix_min, prix_max) VALUES (s.nom, s.prix_min, s.prix_max);

SELECT nom, prix_min, prix_max FROM categorie WHERE nom IN ('Electronique', 'Jouets', 'Jardinage') ORDER BY nom;
ROLLBACK;

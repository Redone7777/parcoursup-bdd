-- ============================================================================
-- Projet Bases de Données — Parcoursup 2020-2025
-- Les questions et les requêtes SQL qui y répondent.
-- Exécution : psql -f requetes.sql
-- ============================================================================

-- Une vue pour ne pas réécrire les mêmes jointures dans chaque requête :
-- pour chaque formation, son type (BTS, Licence...), sa filière, son nom,
-- son établissement, son département, son académie et son parcours.
-- L'arbre des filières a toujours 3 niveaux : 3 jointures suffisent.
CREATE OR REPLACE VIEW VueFormation AS
SELECT f.code_formation,
       f1.libelle AS type,          -- niveau 1 : BTS, Licence, CPGE...
       f2.libelle AS filiere,       -- niveau 2 : BTS - Production...
       f3.libelle AS formation,     -- niveau 3 : Droit, Informatique...
       e.nom      AS etablissement,
       e.statut,
       d.id_zone  AS id_departement,
       d.nom      AS departement,
       a.nom      AS academie,
       f.detail                     -- précision : parcours, double licence...
FROM Formation f
JOIN Filiere f3      ON f3.id_filiere = f.id_filiere
JOIN Filiere f2      ON f2.id_filiere = f3.id_parent
JOIN Filiere f1      ON f1.id_filiere = f2.id_parent
JOIN Etablissement e ON e.uai = f.uai
JOIN Zone d          ON d.id_zone = e.id_zone       -- département
JOIN Zone a          ON a.id_zone = d.id_parent;    -- académie


-- ============================================================================
-- A. JOINTURES
-- ============================================================================

-- Q1. Quelles formations reçoivent le plus de vœux en 2025 ?
SELECT fi.libelle AS formation, e.nom AS etablissement,
       c.voeux_total AS voeux, c.capacite AS places
FROM Campagne c
JOIN Formation f     ON f.code_formation = c.code_formation
JOIN Filiere fi      ON fi.id_filiere = f.id_filiere
JOIN Etablissement e ON e.uai = f.uai
WHERE c.session = 2025
ORDER BY c.voeux_total DESC
LIMIT 10;

-- Q2. Quels départements n'ont ni licence ni BUT d'informatique ?
--     (aucune formation intitulée « Informatique »)
--     (jointure externe : un département sans formation d'informatique
--      garde une ligne, avec des NULL à droite)
SELECT d.nom AS departement
FROM Zone d
LEFT JOIN VueFormation v ON v.id_departement = d.id_zone
                        AND v.formation = 'Informatique'
WHERE d.niveau = 'departement'
  AND v.code_formation IS NULL
ORDER BY d.nom;

-- Q3. Combien de formations de 2025 n'existaient pas en 2020 ?
--     (jointure externe de Campagne avec elle-même)
SELECT v.type, COUNT(*) AS nouvelles
FROM Campagne c25
JOIN VueFormation v    ON v.code_formation = c25.code_formation
LEFT JOIN Campagne c20 ON c20.code_formation = c25.code_formation
                      AND c20.session = 2020
WHERE c25.session = 2025
  AND c20.code_formation IS NULL
GROUP BY v.type
ORDER BY nouvelles DESC;


-- ============================================================================
-- B. AGRÉGATS (GROUP BY / HAVING)
-- ============================================================================

-- Q4. Quel type de formation est le plus difficile d'accès en 2025 ?
--     Taux de proposition = propositions reçues / vœux envoyés.
SELECT v.type,
       COUNT(*) AS formations,
       ROUND(100.0 * SUM(c.propositions) / SUM(c.voeux_total), 1) AS taux_proposition
FROM Campagne c
JOIN VueFormation v ON v.code_formation = c.code_formation
WHERE c.session = 2025
GROUP BY v.type
ORDER BY taux_proposition;

-- Q5. Les filles et les garçons choisissent-ils les mêmes formations ?
--     Part de femmes parmi les admis 2025, formations d'au moins 3 000 admis.
SELECT v.formation,
       SUM(c.admis) AS admis,
       ROUND(100.0 * SUM(c.admis_femmes) / SUM(c.admis), 1) AS pct_femmes
FROM Campagne c
JOIN VueFormation v ON v.code_formation = c.code_formation
WHERE c.session = 2025
GROUP BY v.formation
HAVING SUM(c.admis) >= 3000
ORDER BY pct_femmes;


-- ============================================================================
-- C. SOUS-REQUÊTES (sous-requête, WITH, NOT EXISTS, CASE)
-- ============================================================================

-- Q6. Quelles académies admettent peu de bacheliers locaux
--     (qui ont passé leur bac dans la même académie) ?
--     Part des admis venant de la même académie, comparée à la moyenne
--     nationale calculée par la sous-requête.
SELECT v.academie,
       ROUND(100.0 * SUM(c.admis_meme_academie) / SUM(c.admis_neobac)) AS pct_locaux
FROM Campagne c
JOIN VueFormation v ON v.code_formation = c.code_formation
WHERE c.session = 2025
GROUP BY v.academie
HAVING 1.0 * SUM(c.admis_meme_academie) / SUM(c.admis_neobac)
     < (SELECT 1.0 * SUM(admis_meme_academie) / SUM(admis_neobac)
        FROM Campagne
        WHERE session = 2025)
ORDER BY pct_locaux;

-- Q7. Quelles formations ont gagné ou perdu des vœux depuis 2020 ?
--     (WITH : on calcule les totaux une fois, puis on les utilise deux fois)
WITH voeux AS (
    SELECT v.type, c.session, SUM(c.voeux_total) AS total
    FROM Campagne c
    JOIN VueFormation v ON v.code_formation = c.code_formation
    GROUP BY v.type, c.session
)
SELECT a.type,
       a.total AS voeux_2020,
       b.total AS voeux_2025,
       ROUND(100.0 * (b.total - a.total) / a.total) AS evolution_pct
FROM voeux a
JOIN voeux b ON b.type = a.type
WHERE a.session = 2020
  AND b.session = 2025
ORDER BY evolution_pct DESC;

-- Q8. Quels établissements n'ont jamais admis un seul bachelier pro ?
--     (NOT EXISTS : la sous-requête dépend de e.uai, elle est corrélée)
SELECT e.nom, e.statut, COUNT(*) AS formations
FROM Etablissement e
JOIN Formation f ON f.uai = e.uai
WHERE NOT EXISTS (
    SELECT *
    FROM Formation f2
    JOIN ParBac p ON p.code_formation = f2.code_formation
    WHERE f2.uai = e.uai
      AND p.code_bac = 'P'
      AND p.admis > 0
)
GROUP BY e.uai, e.nom, e.statut
ORDER BY formations DESC
LIMIT 10;

-- Q9. Le public est-il plus sélectif que le privé ?
--     (CASE : on range chaque formation 2025 dans une catégorie)
SELECT CASE WHEN v.statut = 'Public' THEN 'Public'
            ELSE 'Privé'
       END AS statut,
       CASE WHEN c.propositions < 0.2 * c.voeux_total THEN '1. très sélective'
            WHEN c.propositions < 0.5 * c.voeux_total THEN '2. sélective'
            ELSE '3. peu sélective'
       END AS selectivite,
       COUNT(*) AS formations
FROM Campagne c
JOIN VueFormation v ON v.code_formation = c.code_formation
WHERE c.session = 2025
GROUP BY 1, 2
ORDER BY 1, 2;


-- ============================================================================
-- D. FONCTIONS FENÊTRE
-- ============================================================================

-- Q10. Où se classe la licence d'informatique de notre université
--      (Université Sorbonne Paris Nord, Villetaneuse) en 2025 ?
--      (RANK classe les 65 licences d'informatique par vœux ; le filtre sur
--       le rang se fait à l'extérieur, après le calcul du classement)
SELECT rang, etablissement, detail, voeux
FROM (
    SELECT v.etablissement, v.detail, c.voeux_total AS voeux,
           RANK() OVER (ORDER BY c.voeux_total DESC) AS rang
    FROM Campagne c
    JOIN VueFormation v ON v.code_formation = c.code_formation
    WHERE c.session = 2025
      AND v.type = 'Licence'
      AND v.formation = 'Informatique'
) t
WHERE rang <= 5
   OR etablissement = 'Université Sorbonne Paris Nord'
ORDER BY rang;

-- Q11. La demande pour notre licence d'informatique augmente-t-elle ?   (LAG : la valeur de l'année d'avant)
SELECT c.session, c.voeux_total AS voeux, c.capacite AS places,
       c.voeux_total - LAG(c.voeux_total) OVER (ORDER BY c.session) AS variation
FROM Campagne c
JOIN VueFormation v ON v.code_formation = c.code_formation
WHERE v.etablissement = 'Université Sorbonne Paris Nord'
  AND v.formation = 'Informatique'
  AND v.detail IS NULL            -- la licence simple, pas la double licence
ORDER BY c.session;

-- Q12. Quelle mention au bac ont les admis, selon la formation ?
--      Répartition des admis 2025 par mention, pour chaque type de formation.
--      (SUM OVER : total du type, sans regrouper les lignes)
SELECT type, mention, admis,
       ROUND(100.0 * admis / SUM(admis) OVER (PARTITION BY type)) AS pct
FROM (
    SELECT v.type, m.libelle AS mention, m.rang, SUM(am.admis) AS admis
    FROM AdmisMention am
    JOIN Mention m      ON m.code_mention = am.code_mention
    JOIN VueFormation v ON v.code_formation = am.code_formation
    WHERE am.session = 2025
    GROUP BY v.type, m.libelle, m.rang
) t
ORDER BY type, rang;


-- ============================================================================
-- E. REQUÊTES RÉCURSIVES
-- ============================================================================

-- Q13. Dans quels types de formation peut-on étudier l'informatique ?
--      On part des filières dont le nom contient « informatique » et on
--      remonte l'arbre jusqu'à la racine, en construisant le chemin.
WITH RECURSIVE montee AS (
    SELECT id_filiere, id_parent, libelle AS chemin
    FROM Filiere
    WHERE libelle ILIKE '%informatique%'
    UNION ALL
    SELECT p.id_filiere, p.id_parent, p.libelle || ' > ' || m.chemin
    FROM Filiere p
    JOIN montee m ON p.id_filiere = m.id_parent
)
SELECT chemin
FROM montee
WHERE id_parent IS NULL     -- on ne garde que les chemins complets
ORDER BY chemin;

-- Q14. Combien d'admis en 2025 dans chaque région ?
--      On descend de chaque région à ses académies, puis à ses départements,
--      en gardant l'identifiant de la région de départ.
WITH RECURSIVE descendants AS (
    SELECT id_zone AS region, id_zone, niveau
    FROM Zone
    WHERE niveau = 'region'
    UNION ALL
    SELECT d.region, z.id_zone, z.niveau
    FROM Zone z
    JOIN descendants d ON z.id_parent = d.id_zone
)
SELECT r.nom AS region, SUM(c.admis) AS admis_2025
FROM descendants d
JOIN Zone r          ON r.id_zone = d.region
JOIN Etablissement e ON e.id_zone = d.id_zone
JOIN Formation f     ON f.uai = e.uai
JOIN Campagne c      ON c.code_formation = f.code_formation
WHERE c.session = 2025
GROUP BY r.nom
ORDER BY admis_2025 DESC;


-- ============================================================================
-- F. JSONB
-- ============================================================================

-- Q15. En BUT Informatique, quel rang avait le dernier appelé ?
--      (jsonb_array_elements fait une ligne par groupe de classement,
--       ->> lit un champ)
SELECT v.etablissement, c.voeux_total AS voeux,
       g ->> 'groupe' AS groupe,
       g ->> 'rang_dernier_appele' AS dernier_appele
FROM Campagne c
JOIN VueFormation v ON v.code_formation = c.code_formation
CROSS JOIN jsonb_array_elements(c.groupes) AS g
WHERE c.session = 2025
  AND v.type = 'BUT'
  AND v.formation = 'Informatique'
ORDER BY c.voeux_total DESC
LIMIT 10;

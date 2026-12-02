-- ============================================================================
-- Projet Bases de Données — Parcoursup 2020-2025
-- Les questions et les requêtes SQL qui y répondent.
-- Exécution : psql -f requetes.sql
-- ============================================================================

-- Petite fonction d'aide utilisée plus bas : pour une filière (n'importe quel
-- niveau), elle renvoie la filière de niveau 1 (« BTS », « Licence »...).
-- Elle remonte l'arbre avec une requête récursive.
CREATE OR REPLACE FUNCTION filiere_racine(id INT) RETURNS TEXT AS $$
    WITH RECURSIVE montee AS (
        SELECT id_filiere, libelle, id_parent FROM Filiere WHERE id_filiere = id
        UNION ALL
        SELECT p.id_filiere, p.libelle, p.id_parent
        FROM Filiere p JOIN montee m ON p.id_filiere = m.id_parent
    )
    SELECT libelle FROM montee WHERE id_parent IS NULL;
$$ LANGUAGE sql STABLE;


-- ============================================================================
-- A. JOINTURES
-- ============================================================================

-- Q1. Quelles sont les 10 formations les plus demandées en 2025 ?
--     (jointure de 5 tables)
SELECT c.voeux_total, fi.libelle AS filiere, e.nom AS etablissement,
       d.nom AS departement, c.capacite
FROM Campagne c
JOIN Formation f      ON f.code_formation = c.code_formation
JOIN Filiere fi       ON fi.id_filiere = f.id_filiere
JOIN Etablissement e  ON e.uai = f.uai
JOIN Zone d           ON d.id_zone = e.id_zone
WHERE c.session = 2025
ORDER BY c.voeux_total DESC
LIMIT 10;

-- Q2. Quels départements n'ont aucune classe préparatoire (CPGE) en 2025 ?
--     (jointure EXTERNE : on garde les départements sans correspondance)
WITH departements_avec_cpge AS (
    SELECT DISTINCT e.id_zone
    FROM Formation f
    JOIN Campagne c      ON c.code_formation = f.code_formation AND c.session = 2025
    JOIN Etablissement e ON e.uai = f.uai
    JOIN Filiere f3      ON f3.id_filiere = f.id_filiere      -- niveau 3
    JOIN Filiere f2      ON f2.id_filiere = f3.id_parent      -- niveau 2
    JOIN Filiere f1      ON f1.id_filiere = f2.id_parent      -- niveau 1
    WHERE f1.libelle = 'CPGE'
)
SELECT d.code_dep, d.nom
FROM Zone d
LEFT JOIN departements_avec_cpge x ON x.id_zone = d.id_zone
WHERE d.niveau = 'departement'
  AND x.id_zone IS NULL
ORDER BY d.code_dep;

-- Q3. Combien de formations ouvertes en 2025 n'existaient pas en 2020,
--     par grande filière ?
--     (jointure EXTERNE de la table Campagne avec elle-même)
SELECT filiere_racine(f.id_filiere) AS filiere,
       COUNT(*) AS nouvelles_formations
FROM Campagne c25
JOIN Formation f ON f.code_formation = c25.code_formation
LEFT JOIN Campagne c20
       ON c20.code_formation = c25.code_formation AND c20.session = 2020
WHERE c25.session = 2025
  AND c20.code_formation IS NULL
GROUP BY filiere
ORDER BY nouvelles_formations DESC;


-- ============================================================================
-- B. AGRÉGATIONS (GROUP BY / HAVING)
-- ============================================================================

-- Q4. Quelles filières (niveau 2) sont les plus sélectives en 2025 ?
--     Taux de proposition = propositions envoyées / candidats.
--     On ne garde que les filières d'au moins 30 formations.
SELECT f2.libelle AS filiere,
       COUNT(*) AS nb_formations,
       SUM(c.voeux_total) AS candidats,
       SUM(c.propositions) AS propositions,
       ROUND(100.0 * SUM(c.propositions) / SUM(c.voeux_total), 1) AS taux_proposition
FROM Campagne c
JOIN Formation f ON f.code_formation = c.code_formation
JOIN Filiere f3  ON f3.id_filiere = f.id_filiere
JOIN Filiere f2  ON f2.id_filiere = f3.id_parent
WHERE c.session = 2025
GROUP BY f2.libelle
HAVING COUNT(*) >= 30
ORDER BY taux_proposition
LIMIT 10;

-- Q5. Dans quelles filières (niveau 2) les femmes représentent-elles
--     moins de 25 % des admis en 2025 ?
SELECT f2.libelle AS filiere,
       SUM(c.admis) AS admis,
       ROUND(100.0 * SUM(c.admis_femmes) / SUM(c.admis), 1) AS pct_femmes
FROM Campagne c
JOIN Formation f ON f.code_formation = c.code_formation
JOIN Filiere f3  ON f3.id_filiere = f.id_filiere
JOIN Filiere f2  ON f2.id_filiere = f3.id_parent
WHERE c.session = 2025
GROUP BY f2.libelle
HAVING SUM(c.admis) >= 1000
   AND SUM(c.admis_femmes) < 0.25 * SUM(c.admis)
ORDER BY pct_femmes;


-- ============================================================================
-- C. REQUÊTES IMBRIQUÉES (WITH, EXISTS, CASE, sous-requêtes)
-- ============================================================================

-- Q6. Quelles académies ont une part de boursiers parmi leurs admis
--     inférieure à la moyenne nationale (2025) ?
--     (sous-requête dans le HAVING)
SELECT a.nom AS academie,
       ROUND(100.0 * SUM(c.admis_boursiers) / SUM(c.admis_neobac), 1) AS pct_boursiers
FROM Campagne c
JOIN Formation f     ON f.code_formation = c.code_formation
JOIN Etablissement e ON e.uai = f.uai
JOIN Zone d          ON d.id_zone = e.id_zone       -- département
JOIN Zone a          ON a.id_zone = d.id_parent     -- académie
WHERE c.session = 2025
GROUP BY a.nom
HAVING SUM(c.admis_boursiers)::numeric / SUM(c.admis_neobac) <
       (SELECT SUM(admis_boursiers)::numeric / SUM(admis_neobac)
        FROM Campagne WHERE session = 2025)
ORDER BY pct_boursiers;

-- Q7. Comment la demande a-t-elle évolué entre 2020 et 2025
--     pour chaque grande filière ?   (deux sous-requêtes WITH)
WITH demande AS (
    SELECT filiere_racine(f.id_filiere) AS filiere, c.session,
           SUM(c.voeux_total) AS voeux
    FROM Campagne c
    JOIN Formation f ON f.code_formation = c.code_formation
    WHERE c.session IN (2020, 2025)
    GROUP BY 1, 2
),
comparaison AS (
    SELECT filiere,
           SUM(voeux) FILTER (WHERE session = 2020) AS voeux_2020,
           SUM(voeux) FILTER (WHERE session = 2025) AS voeux_2025
    FROM demande
    GROUP BY filiere
)
SELECT filiere, voeux_2020, voeux_2025,
       ROUND(100.0 * (voeux_2025 - voeux_2020) / voeux_2020, 1) AS evolution_pct
FROM comparaison
WHERE voeux_2020 > 0 AND voeux_2025 IS NOT NULL   -- le DUT a disparu en 2021
ORDER BY evolution_pct DESC;

-- Q8. Quels établissements (au moins 5 formations en 2025) n'ont admis
--     AUCUN bachelier professionnel en 2025 ?   (NOT EXISTS)
SELECT e.nom, e.statut, COUNT(*) AS nb_formations
FROM Etablissement e
JOIN Formation f ON f.uai = e.uai
JOIN Campagne c  ON c.code_formation = f.code_formation AND c.session = 2025
WHERE NOT EXISTS (
    SELECT 1
    FROM Formation f2
    JOIN ParBac p ON p.code_formation = f2.code_formation
    WHERE f2.uai = e.uai
      AND p.session = 2025
      AND p.code_bac = 'P'
      AND p.admis > 0
)
GROUP BY e.uai, e.nom, e.statut
HAVING COUNT(*) >= 5
ORDER BY nb_formations DESC
LIMIT 10;

-- Q9. Répartition des formations 2025 par niveau de sélectivité,
--     selon le statut (public / privé)   (CASE)
SELECT CASE
           WHEN e.statut = 'Public' THEN 'Public'
           ELSE 'Privé'
       END AS statut,
       CASE
           WHEN c.propositions < 0.2 * c.voeux_total THEN '1. très sélective (< 20 %)'
           WHEN c.propositions < 0.5 * c.voeux_total THEN '2. sélective (20-50 %)'
           WHEN c.propositions < c.voeux_total       THEN '3. peu sélective (50-100 %)'
           ELSE '4. tout le monde reçoit une proposition'
       END AS selectivite,
       COUNT(*) AS nb_formations
FROM Campagne c
JOIN Formation f     ON f.code_formation = c.code_formation
JOIN Etablissement e ON e.uai = f.uai
WHERE c.session = 2025 AND c.voeux_total > 0
GROUP BY 1, 2
ORDER BY 1, 2;


-- ============================================================================
-- D. FONCTIONS FENÊTRE
-- ============================================================================

-- Q10. Quelles sont les 3 formations les plus demandées de chaque académie
--      en 2025 ?   (RANK ... OVER PARTITION BY)
SELECT academie, rang, voeux_total, filiere, etablissement
FROM (
    SELECT a.nom AS academie, fi.libelle AS filiere, e.nom AS etablissement,
           c.voeux_total,
           RANK() OVER (PARTITION BY a.id_zone ORDER BY c.voeux_total DESC) AS rang
    FROM Campagne c
    JOIN Formation f     ON f.code_formation = c.code_formation
    JOIN Filiere fi      ON fi.id_filiere = f.id_filiere
    JOIN Etablissement e ON e.uai = f.uai
    JOIN Zone d          ON d.id_zone = e.id_zone
    JOIN Zone a          ON a.id_zone = d.id_parent
    WHERE c.session = 2025
) t
WHERE rang <= 3
ORDER BY academie, rang;

-- Q11. Comment le nombre de vœux évolue-t-il d'une année sur l'autre
--      pour chaque grande filière ?   (LAG)
WITH par_annee AS (
    SELECT filiere_racine(f.id_filiere) AS filiere, c.session,
           SUM(c.voeux_total) AS voeux
    FROM Campagne c
    JOIN Formation f ON f.code_formation = c.code_formation
    GROUP BY 1, 2
)
SELECT filiere, session, voeux,
       voeux - LAG(voeux) OVER w AS variation,
       ROUND(100.0 * (voeux - LAG(voeux) OVER w) / LAG(voeux) OVER w, 1) AS variation_pct
FROM par_annee
WINDOW w AS (PARTITION BY filiere ORDER BY session)
ORDER BY filiere, session;

-- Q12. Pour chaque grande filière, quelle part des admis néo-bacheliers
--      a eu chaque mention au bac en 2025 ?   (SUM ... OVER PARTITION BY)
SELECT filiere, mention, admis,
       ROUND(100.0 * admis / SUM(admis) OVER (PARTITION BY filiere), 1) AS pct
FROM (
    SELECT filiere_racine(f.id_filiere) AS filiere, m.libelle AS mention, m.rang,
           SUM(am.admis) AS admis
    FROM AdmisMention am
    JOIN Mention m   ON m.code_mention = am.code_mention
    JOIN Formation f ON f.code_formation = am.code_formation
    WHERE am.session = 2025
    GROUP BY 1, 2, 3
) t
ORDER BY filiere, rang;


-- ============================================================================
-- E. REQUÊTES RÉCURSIVES
-- ============================================================================

-- Q13. Combien d'admis en 2025 dans chaque branche de la filière « Licence » ?
--      La récursion part des branches juste sous « Licence » et descend
--      l'arbre ; chaque sous-filière garde le nom de sa branche.
WITH RECURSIVE arbre AS (
    -- départ : les branches juste sous « Licence »
    SELECT b.id_filiere, b.libelle AS branche
    FROM Filiere b
    JOIN Filiere l ON l.id_filiere = b.id_parent
    WHERE l.niveau = 1 AND l.libelle = 'Licence'
    UNION ALL
    -- étape : on descend, en gardant le nom de la branche
    SELECT f.id_filiere, a.branche
    FROM Filiere f
    JOIN arbre a ON f.id_parent = a.id_filiere
)
SELECT a.branche, SUM(c.admis) AS admis_2025
FROM arbre a
JOIN Formation fo ON fo.id_filiere = a.id_filiere
JOIN Campagne c   ON c.code_formation = fo.code_formation
                 AND c.session = 2025
GROUP BY a.branche
ORDER BY admis_2025 DESC;

-- Q14. Combien d'admis en 2025 dans chaque région, en cumulant tous ses
--      départements ?   (récursion sur l'arbre géographique)
WITH RECURSIVE descendants AS (
    -- point de départ : chaque région est sa propre « racine »
    SELECT id_zone AS region, id_zone, niveau
    FROM Zone WHERE niveau = 'region'
    UNION ALL
    -- étape : on ajoute les enfants (académies, puis départements)
    SELECT d.region, z.id_zone, z.niveau
    FROM Zone z JOIN descendants d ON z.id_parent = d.id_zone
)
SELECT r.nom AS region,
       COUNT(DISTINCT f.code_formation) AS formations,
       SUM(c.admis) AS admis_2025
FROM descendants d
JOIN Zone r          ON r.id_zone = d.region
JOIN Etablissement e ON e.id_zone = d.id_zone
JOIN Formation f     ON f.uai = e.uai
JOIN Campagne c      ON c.code_formation = f.code_formation AND c.session = 2025
WHERE d.niveau = 'departement'
GROUP BY r.nom
ORDER BY admis_2025 DESC;


-- ============================================================================
-- F. JSONB
-- ============================================================================

-- Q15. Quels groupes de classement les formations utilisent-elles en 2025,
--      et jusqu'à quel rang ont-elles appelé les candidats en moyenne ?
--      (on « déplie » le tableau JSONB avec jsonb_array_elements)
SELECT g ->> 'groupe' AS groupe,
       COUNT(*) AS nb_formations,
       ROUND(AVG((g ->> 'rang_dernier_appele')::int)) AS rang_moyen_dernier_appele
FROM Campagne c
CROSS JOIN LATERAL jsonb_array_elements(c.groupes) AS g
WHERE c.session = 2025
GROUP BY g ->> 'groupe'
HAVING COUNT(*) >= 100
ORDER BY nb_formations DESC;

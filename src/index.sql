-- ============================================================================
-- Projet Bases de Données — Parcoursup : INDEX
-- Pour chaque index : EXPLAIN ANALYZE de la requête AVANT, création de
-- l'index, puis EXPLAIN ANALYZE APRÈS. On compare les « Execution Time ».
-- Exécution : psql -f index.sql
-- ============================================================================

-- On repart d'une base sans ces index (si le script est relancé)
DROP INDEX IF EXISTS idx_campagne_session_voeux;
DROP INDEX IF EXISTS idx_formation_uai;
DROP INDEX IF EXISTS idx_parbac_bac_session;
ANALYZE;

-- ----------------------------------------------------------------------------
-- INDEX 1 : Campagne(session, voeux_total DESC)
-- Requête : les 10 formations les plus demandées d'une session.
-- Sans index : PostgreSQL lit les 82 000 campagnes (Seq Scan), garde 2025,
-- puis trie pour trouver les 10 premières.
-- Avec index : les campagnes 2025 sont déjà rangées par vœux décroissants
-- dans l'index ; il suffit d'en lire les 10 premières entrées.
-- ----------------------------------------------------------------------------
\echo '===== INDEX 1 — AVANT ====='
EXPLAIN ANALYZE
SELECT code_formation, voeux_total
FROM Campagne
WHERE session = 2025
ORDER BY voeux_total DESC
LIMIT 10;

CREATE INDEX idx_campagne_session_voeux ON Campagne (session, voeux_total DESC);
ANALYZE Campagne;

\echo '===== INDEX 1 — APRÈS ====='
EXPLAIN ANALYZE
SELECT code_formation, voeux_total
FROM Campagne
WHERE session = 2025
ORDER BY voeux_total DESC
LIMIT 10;

-- ----------------------------------------------------------------------------
-- INDEX 2 : Formation(uai)
-- Requête : toutes les formations d'un établissement (ici l'Université
-- Sorbonne Paris Nord, campus de Villetaneuse).
-- La clé étrangère Formation.uai n'est PAS indexée automatiquement par
-- PostgreSQL (seule la clé primaire l'est). Sans index : lecture des 16 960
-- formations. Avec index : accès direct aux quelques lignes concernées.
-- ----------------------------------------------------------------------------
\echo '===== INDEX 2 — AVANT ====='
EXPLAIN ANALYZE
SELECT f.code_formation, fi.libelle
FROM Formation f
JOIN Filiere fi ON fi.id_filiere = f.id_filiere
WHERE f.uai = '0931238R';

CREATE INDEX idx_formation_uai ON Formation (uai);
ANALYZE Formation;

\echo '===== INDEX 2 — APRÈS ====='
EXPLAIN ANALYZE
SELECT f.code_formation, fi.libelle
FROM Formation f
JOIN Filiere fi ON fi.id_filiere = f.id_filiere
WHERE f.uai = '0931238R';

-- ----------------------------------------------------------------------------
-- INDEX 3 : ParBac(code_bac, session, admis)
-- Requête : les 10 formations qui ont admis le plus de bacheliers
-- professionnels en 2025.
-- La clé primaire de ParBac commence par code_formation : elle ne sert à
-- rien quand on filtre sur code_bac et session. Sans index : lecture des
-- 328 000 lignes. Avec index : lecture des seules lignes (P, 2025), déjà
-- triées par nombre d'admis.
-- ----------------------------------------------------------------------------
\echo '===== INDEX 3 — AVANT ====='
EXPLAIN ANALYZE
SELECT code_formation, admis
FROM ParBac
WHERE code_bac = 'P' AND session = 2025 AND admis IS NOT NULL
ORDER BY admis DESC
LIMIT 10;

CREATE INDEX idx_parbac_bac_session ON ParBac (code_bac, session, admis DESC);
ANALYZE ParBac;

\echo '===== INDEX 3 — APRÈS ====='
EXPLAIN ANALYZE
SELECT code_formation, admis
FROM ParBac
WHERE code_bac = 'P' AND session = 2025 AND admis IS NOT NULL
ORDER BY admis DESC
LIMIT 10;

-- ----------------------------------------------------------------------------
-- ALGORITHME DE JOINTURE choisi par le planificateur
-- Requête Q4 (filières les plus sélectives) : on regarde le plan.
-- ----------------------------------------------------------------------------
\echo '===== PLAN DE LA REQUÊTE Q4 ====='
EXPLAIN ANALYZE
SELECT f2.libelle AS filiere,
       COUNT(*) AS nb_formations,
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

-- Requête Q1 (top 10 des formations 2025, jointure de 5 tables) : grâce au
-- LIMIT 10 et à l'index 1, le planificateur choisit cette fois des
-- boucles imbriquées (Nested Loop) avec accès par index.
\echo '===== PLAN DE LA REQUÊTE Q1 ====='
EXPLAIN ANALYZE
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

# -*- coding: utf-8 -*-
"""Étape 4 : le schéma de la base (CREATE TABLE) et les petites tables de référence."""

SCHEMA = """
-- ==========================================================================
-- Schéma de la base Parcoursup (généré par parser_parcoursup.py)
-- ==========================================================================
DROP TABLE IF EXISTS AdmisMention, Mention, ParBac, TypeBac, Campagne,
                     Formation, Etablissement, Filiere, Zone CASCADE;

-- Arbre géographique : région > académie > département
CREATE TABLE Zone (
    id_zone      INT PRIMARY KEY,
    nom          TEXT NOT NULL,
    niveau       TEXT NOT NULL CHECK (niveau IN ('region', 'academie', 'departement')),
    code_dep     TEXT UNIQUE,                       -- seulement pour un département
    id_parent    INT REFERENCES Zone(id_zone),      -- NULL pour une région
    UNIQUE (niveau, nom, id_parent),
    CHECK ((niveau = 'region') = (id_parent IS NULL)),
    CHECK ((niveau = 'departement') = (code_dep IS NOT NULL))
);

-- Arbre des filières : filière très agrégée > filière > filière détaillée
CREATE TABLE Filiere (
    id_filiere   INT PRIMARY KEY,
    libelle      TEXT NOT NULL,
    niveau       INT NOT NULL CHECK (niveau BETWEEN 1 AND 3),
    id_parent    INT REFERENCES Filiere(id_filiere),
    UNIQUE (id_parent, libelle),
    CHECK ((niveau = 1) = (id_parent IS NULL))
);

CREATE TABLE Etablissement (
    uai          TEXT PRIMARY KEY,                  -- code national de l'établissement
    nom          TEXT NOT NULL,
    statut       TEXT NOT NULL,                     -- public, privé sous contrat...
    id_zone      INT NOT NULL REFERENCES Zone(id_zone)   -- le département
);

CREATE TABLE Formation (
    code_formation INT PRIMARY KEY,                 -- cod_aff_form, stable d'une année à l'autre
    uai          TEXT NOT NULL REFERENCES Etablissement(uai),
    id_filiere   INT NOT NULL REFERENCES Filiere(id_filiere),
    detail       TEXT,
    selective    BOOLEAN NOT NULL,
    latitude     NUMERIC CHECK (latitude BETWEEN -90 AND 90),
    longitude    NUMERIC CHECK (longitude BETWEEN -180 AND 180)
);

-- Les chiffres d'une formation pour une session donnée
CREATE TABLE Campagne (
    code_formation   INT NOT NULL REFERENCES Formation(code_formation),
    session          INT NOT NULL CHECK (session BETWEEN 2018 AND 2100),
    capacite         INT CHECK (capacite >= 0),
    voeux_total      INT NOT NULL CHECK (voeux_total >= 0),
    voeux_femmes     INT CHECK (voeux_femmes >= 0),
    voeux_pp         INT CHECK (voeux_pp >= 0),     -- phase principale
    voeux_pc         INT CHECK (voeux_pc >= 0),     -- phase complémentaire
    classes_pp       INT CHECK (classes_pp >= 0),
    classes_pc       INT CHECK (classes_pc >= 0),
    propositions     INT NOT NULL CHECK (propositions >= 0),
    admis            INT NOT NULL CHECK (admis >= 0),
    admis_femmes     INT CHECK (admis_femmes >= 0),
    admis_pp         INT CHECK (admis_pp >= 0),
    admis_pc         INT CHECK (admis_pc >= 0),
    admis_boursiers  INT CHECK (admis_boursiers >= 0),
    admis_neobac     INT CHECK (admis_neobac >= 0),
    admis_meme_academie INT CHECK (admis_meme_academie >= 0),
    admis_debut_pp   INT CHECK (admis_debut_pp >= 0),
    groupes          JSONB NOT NULL DEFAULT '[]',   -- groupes de classement
    PRIMARY KEY (code_formation, session),
    CHECK (admis_femmes <= admis),
    CHECK (voeux_femmes <= voeux_total)
);

CREATE TABLE TypeBac (
    code_bac     CHAR(1) PRIMARY KEY,
    libelle      TEXT NOT NULL UNIQUE
);

-- Les chiffres d'une campagne, détaillés par type de bac
CREATE TABLE ParBac (
    code_formation   INT NOT NULL,
    session          INT NOT NULL,
    code_bac         CHAR(1) NOT NULL REFERENCES TypeBac(code_bac),
    voeux_pp         INT CHECK (voeux_pp >= 0),
    voeux_pp_boursiers INT CHECK (voeux_pp_boursiers >= 0),
    voeux_pc         INT CHECK (voeux_pc >= 0),
    classes_pp       INT CHECK (classes_pp >= 0),
    classes_pp_boursiers INT CHECK (classes_pp_boursiers >= 0),
    propositions     INT CHECK (propositions >= 0),
    propositions_boursiers INT CHECK (propositions_boursiers >= 0),
    admis            INT CHECK (admis >= 0),
    admis_avec_mention INT CHECK (admis_avec_mention >= 0),
    PRIMARY KEY (code_formation, session, code_bac),
    FOREIGN KEY (code_formation, session) REFERENCES Campagne(code_formation, session)
);

CREATE TABLE Mention (
    code_mention TEXT PRIMARY KEY,
    libelle      TEXT NOT NULL UNIQUE,
    rang         INT NOT NULL UNIQUE                -- pour trier les mentions
);

CREATE TABLE AdmisMention (
    code_formation   INT NOT NULL,
    session          INT NOT NULL,
    code_mention     TEXT NOT NULL REFERENCES Mention(code_mention),
    admis            INT NOT NULL CHECK (admis >= 0),
    PRIMARY KEY (code_formation, session, code_mention),
    FOREIGN KEY (code_formation, session) REFERENCES Campagne(code_formation, session)
);
"""

TYPES_BAC = [("G", "Bac général"), ("T", "Bac technologique"),
             ("P", "Bac professionnel"), ("A", "Autres candidats")]

MENTIONS = [("NR", "Mention non renseignée", 0), ("SANS", "Sans mention", 1),
            ("AB", "Assez bien", 2), ("B", "Bien", 3), ("TB", "Très bien", 4),
            ("TBF", "Très bien avec félicitations", 5)]

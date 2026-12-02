# -*- coding: utf-8 -*-
"""
Projet Bases de Données — Parcoursup (sessions 2020 à 2025)
Groupe : Sanjai RAMALINGAME, Redwan KHAN, Yanis MEKLAT

Ce script lit les fichiers CSV Parcoursup (un par session) et AFFICHE sur la
sortie standard toutes les commandes SQL qui :
  1. suppriment puis créent les tables (CREATE TABLE avec clés et contraintes) ;
  2. insèrent toutes les données (INSERT INTO ...).

Utilisation (sur les machines de TP), depuis le dossier src/ :
    python3 parser_parcoursup.py > ../data/processed/parcoursup.sql
    psql -f ../data/processed/parcoursup.sql

    - Par défaut, les CSV sont lus dans le dossier ../data/raw (à côté de src/).
      On peut donner un autre dossier : python3 parser_parcoursup.py chemin/vers/csv
    - Seule la bibliothèque standard de Python est utilisée (csv, os, sys, json...).

Ce fichier enchaîne les étapes, rangées dans le dossier parseur/ :
    lecture.py        lecture des CSV
    nettoyage.py      nettoyage des valeurs (fonctions norm_*)
    construction.py   construction des tables en mémoire
    schema.py         le schéma (CREATE TABLE) et les tables de référence
    ecriture.py       écriture des INSERT
"""

import os
import sys

from parseur.lecture import lire_csv
from parseur.construction import construire
from parseur.schema import SCHEMA, TYPES_BAC, MENTIONS
from parseur.ecriture import ecrire_inserts

# Dossier des CSV : donné en argument, sinon ../data/raw par rapport à ce script
# (ainsi le script marche quel que soit le dossier d'où on le lance).
DOSSIER_PAR_DEFAUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data", "raw")
DOSSIER = sys.argv[1] if len(sys.argv) > 1 else DOSSIER_PAR_DEFAUT


def main():
    lignes = lire_csv(DOSSIER)
    t = construire(lignes)
    # On force l'UTF-8 en sortie (accents), quel que soit le système.
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    out = sys.stdout

    out.write("-- Fichier généré automatiquement par parser_parcoursup.py\n")
    out.write("-- %d lignes CSV lues\n" % len(lignes))
    out.write("\\set ON_ERROR_STOP on\n")    # psql s'arrête à la première erreur
    out.write("SET client_encoding = 'UTF8';\n")
    out.write("BEGIN;\n")
    out.write(SCHEMA)

    # L'ordre compte : une table doit être remplie avant celles qui la référencent.
    ecrire_inserts(out, "Zone", ["id_zone", "nom", "niveau", "code_dep", "id_parent"], t["zones"])
    ecrire_inserts(out, "Filiere", ["id_filiere", "libelle", "niveau", "id_parent"], t["filieres"])
    ecrire_inserts(out, "Etablissement", ["uai", "nom", "statut", "id_zone"], t["etablissements"])
    ecrire_inserts(out, "Formation", ["code_formation", "uai", "id_filiere", "detail",
                                      "selective", "latitude", "longitude"], t["formations"])
    ecrire_inserts(out, "Campagne", ["code_formation", "session", "capacite", "voeux_total",
                                     "voeux_femmes", "voeux_pp", "voeux_pc", "classes_pp",
                                     "classes_pc", "propositions", "admis", "admis_femmes",
                                     "admis_pp", "admis_pc", "admis_boursiers", "admis_neobac",
                                     "admis_meme_academie", "admis_debut_pp", "groupes"],
                   t["campagnes"])
    ecrire_inserts(out, "TypeBac", ["code_bac", "libelle"], TYPES_BAC)
    ecrire_inserts(out, "ParBac", ["code_formation", "session", "code_bac", "voeux_pp",
                                   "voeux_pp_boursiers", "voeux_pc", "classes_pp",
                                   "classes_pp_boursiers", "propositions",
                                   "propositions_boursiers", "admis", "admis_avec_mention"],
                   t["parbac"])
    ecrire_inserts(out, "Mention", ["code_mention", "libelle", "rang"], MENTIONS)
    ecrire_inserts(out, "AdmisMention", ["code_formation", "session", "code_mention", "admis"],
                   t["admis_mention"])

    out.write("\nCOMMIT;\n")
    # Met à jour les statistiques utilisées par le planificateur de requêtes
    out.write("ANALYZE;\n")


if __name__ == "__main__":
    main()

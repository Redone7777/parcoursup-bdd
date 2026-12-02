# -*- coding: utf-8 -*-
"""Étape 1 : lecture des fichiers CSV Parcoursup."""

import csv
import glob
import os
import sys


def lire_csv(dossier):
    """Lit tous les fichiers parcoursup_*.csv du dossier.
    Renvoie une liste de dictionnaires (une entrée = une ligne du CSV)."""
    fichiers = sorted(glob.glob(os.path.join(dossier, "parcoursup_*.csv")))
    if not fichiers:
        sys.exit("Aucun fichier parcoursup_*.csv trouvé dans le dossier '%s'" % dossier)
    lignes = []
    for chemin in fichiers:
        # utf-8-sig : enlève le caractère invisible (BOM) en début de fichier
        with open(chemin, encoding="utf-8-sig", newline="") as f:
            for ligne in csv.DictReader(f, delimiter=";"):
                lignes.append(ligne)
    # On trie par session : ainsi, quand une information change d'une année
    # à l'autre (nom d'un établissement...), la dernière lue est la plus récente.
    lignes.sort(key=lambda l: int(l["session"]))
    return lignes

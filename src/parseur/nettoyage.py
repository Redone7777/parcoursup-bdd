# -*- coding: utf-8 -*-
"""Étape 2 : nettoyage des valeurs lues dans les CSV."""

from collections import Counter


def entier(valeur):
    """'358.0' -> 358 ; '' -> None (deviendra NULL en SQL)."""
    valeur = (valeur or "").strip()
    if valeur == "":
        return None
    return int(float(valeur))


# Les noms de région ne sont pas écrits pareil selon les années.
REGIONS = {
    "Grand-Est": "Grand Est",
    "Nouvelle Aquitaine": "Nouvelle-Aquitaine",
    "Pays-de-la-Loire": "Pays de la Loire",
    "Provence Alpes Côte d'Azur": "Provence-Alpes-Côte d'Azur",
    "Provence-Alpes-Côte d’Azur": "Provence-Alpes-Côte d'Azur",
    "Centre": "Centre-Val de Loire",
    "Réunion": "La Réunion",
}

# Même problème pour une académie.
ACADEMIES = {
    "Besancon": "Besançon",
}

# Sélectivité : 4 écritures différentes -> un booléen.
SELECTIVITE = {
    "formation sélective": True,
    "formation selective": True,
    "formation non sélective": False,
    "formation non selec": False,
}


def norm_region(nom):
    nom = (nom or "").strip()
    return REGIONS.get(nom, nom)


def norm_academie(nom):
    nom = (nom or "").strip()
    return ACADEMIES.get(nom, nom)


def norm_departement(code, libelle, uai):
    """La Corse pose problème : certaines lignes ont un code vide ou l'ancien
    code « 20 » (Corse avant 1976). On retrouve le bon département grâce au
    code UAI de l'établissement : 620xxxxx = Corse-du-Sud, 720xxxxx = Haute-Corse."""
    code = (code or "").strip()
    libelle = (libelle or "").strip()
    if code in ("", "20"):
        if uai.startswith("620"):
            code, libelle = "2A", "Corse-du-Sud"
        elif uai.startswith("720"):
            code, libelle = "2B", "Haute-Corse"
    return code, libelle


def majoritaire(compteur):
    """Renvoie la valeur la plus fréquente d'un Counter (en cas d'égalité,
    la première dans l'ordre alphabétique, pour que le résultat soit stable)."""
    return sorted(compteur.items(), key=lambda kv: (-kv[1], kv[0]))[0][0]


def libelle_majoritaire(compteur):
    """Comme majoritaire(), mais sans tenir compte des majuscules :
    'Puy-de-dôme' et 'Puy-de-Dôme' comptent pour le même nom. Parmi les
    écritures possibles, on garde celle qui a le plus de majuscules."""
    par_cle = Counter()
    for texte, n in compteur.items():
        par_cle[texte.lower()] += n
    cle = majoritaire(par_cle)
    variantes = [t for t in compteur if t.lower() == cle]
    return max(variantes, key=lambda t: (sum(ch.isupper() for ch in t), t))


def coordonnees(texte):
    """'43.8186, 4.33113' -> (43.8186, 4.33113) ; vide -> (None, None)."""
    texte = (texte or "").strip()
    if texte == "":
        return None, None
    lat, lon = texte.split(",")
    return float(lat), float(lon)

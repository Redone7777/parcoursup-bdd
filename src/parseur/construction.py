# -*- coding: utf-8 -*-
"""Étape 3 : construction des tables en mémoire (listes et dictionnaires)."""

import json
from collections import Counter, defaultdict

from parseur.nettoyage import (entier, norm_region, norm_academie, norm_departement,
                               majoritaire, libelle_majoritaire, coordonnees, SELECTIVITE)


def construire_zones(lignes):
    """Géographie : Région > Académie > Département.
    Pour chaque académie on compte les régions rencontrées, pour chaque
    département les académies et les libellés : on garde la valeur
    majoritaire (cela corrige aussi les erreurs du fichier, comme les
    Ardennes et l'Ariège inversées certaines années)."""
    region_de_academie = defaultdict(Counter)
    academie_de_dep = defaultdict(Counter)
    libelle_de_dep = defaultdict(Counter)
    for l in lignes:
        aca = norm_academie(l["acad_mies"])
        reg = norm_region(l["region_etab_aff"])
        code, lib = norm_departement(l["dep"], l["dep_lib"], l["cod_uai"].strip())
        if reg:
            region_de_academie[aca][reg] += 1
        academie_de_dep[code][aca] += 1
        libelle_de_dep[code][lib] += 1

    # Une académie sans aucune région connue est rattachée à une région
    # portant son propre nom (cas « Etranger »).
    academies = sorted(set(a for c in academie_de_dep.values() for a in c))
    parent_academie = {}
    for aca in academies:
        if region_de_academie[aca]:
            parent_academie[aca] = majoritaire(region_de_academie[aca])
        else:
            parent_academie[aca] = aca

    # Table Zone : un arbre (id, nom, niveau, code_departement, id_parent)
    zones = []          # liste de tuples prêts à insérer
    id_zone = {}        # (niveau, nom ou code) -> id
    prochain = 1
    for reg in sorted(set(parent_academie.values())):
        id_zone[("region", reg)] = prochain
        zones.append((prochain, reg, "region", None, None))
        prochain += 1
    for aca in academies:
        id_zone[("academie", aca)] = prochain
        zones.append((prochain, aca, "academie", None,
                      id_zone[("region", parent_academie[aca])]))
        prochain += 1
    for code in sorted(academie_de_dep):
        aca = majoritaire(academie_de_dep[code])
        lib = libelle_majoritaire(libelle_de_dep[code])
        id_zone[("departement", code)] = prochain
        zones.append((prochain, lib, "departement", code,
                      id_zone[("academie", aca)]))
        prochain += 1
    return zones, id_zone


def construire_filieres(lignes):
    """Filières : un arbre à 3 niveaux.
    niveau 1 : fili             (ex. "Licence")
    niveau 2 : form_lib_voe_acc (ex. "Licence - Droit-économie-gestion")
    niveau 3 : fil_lib_voe_acc  (ex. "Droit")
    Un même libellé de niveau 2 peut apparaître sous plusieurs niveaux 1
    (Licence, Licence_Las, PASS) : un nœud est donc identifié par son CHEMIN
    complet, ce qui garantit qu'il n'a qu'un seul parent."""
    filieres = []       # (id, libelle, niveau, id_parent)
    id_filiere = {}     # chemin (tuple) -> id
    prochain = 1
    for l in lignes:
        chemin = ()
        for niveau, col in enumerate(["fili", "form_lib_voe_acc", "fil_lib_voe_acc"], 1):
            libelle = l[col].strip()
            parent = id_filiere.get(chemin)
            chemin = chemin + (libelle,)
            if chemin not in id_filiere:
                id_filiere[chemin] = prochain
                filieres.append((prochain, libelle, niveau, parent))
                prochain += 1
    return filieres, id_filiere


def construire_formations(lignes, id_zone, id_filiere):
    """Établissements et formations.
    Les lignes étant triées par session, la dernière valeur écrite dans le
    dictionnaire est celle de la session la plus récente."""
    etablissements = {}  # uai -> (uai, nom, statut, id_zone)
    formations = {}      # code -> (code, uai, id_filiere, detail, selective, lat, lon)
    for l in lignes:
        uai = l["cod_uai"].strip()
        code_dep, _ = norm_departement(l["dep"], l["dep_lib"], l["cod_uai"].strip())
        etablissements[uai] = (uai, l["g_ea_lib_vx"].strip(),
                               l["contrat_etab"].strip(),
                               id_zone[("departement", code_dep)])
        chemin = (l["fili"].strip(), l["form_lib_voe_acc"].strip(),
                  l["fil_lib_voe_acc"].strip())
        lat, lon = coordonnees(l["g_olocalisation_des_formations"])
        code = int(l["cod_aff_form"])
        formations[code] = (code, uai, id_filiere[chemin],
                            l["detail_forma"].strip() or None,
                            SELECTIVITE[l["select_form"].strip()], lat, lon)
    return sorted(etablissements.values()), sorted(formations.values())


def construire_campagnes(lignes):
    """Une ligne de Campagne par (formation, session), avec le détail
    par type de bac (ParBac) et par mention (AdmisMention)."""
    campagnes, parbac, admis_mention = [], [], []
    for l in lignes:
        code, session = int(l["cod_aff_form"]), int(l["session"])

        # Groupes de classement (jusqu'à 3) : stockés en JSONB, car leur
        # nombre varie d'une formation à l'autre.
        groupes = []
        for i in (1, 2, 3):
            nom, rang = l.get("lib_grp%d" % i, ""), entier(l.get("ran_grp%d" % i, ""))
            if nom.strip():
                groupes.append({"groupe": nom.strip(), "rang_dernier_appele": rang})

        campagnes.append((
            code, session,
            entier(l["capa_fin"]),
            entier(l["voe_tot"]), entier(l["voe_tot_f"]),
            entier(l["nb_voe_pp"]), entier(l["nb_voe_pc"]),
            entier(l["nb_cla_pp"]), entier(l["nb_cla_pc"]),
            entier(l["prop_tot"]),
            entier(l["acc_tot"]), entier(l["acc_tot_f"]),
            entier(l["acc_pp"]), entier(l["acc_pc"]),
            entier(l["acc_brs"]), entier(l["acc_neobac"]),
            entier(l["acc_aca_orig"]), entier(l["acc_debutpp"]),
            json.dumps(groupes, ensure_ascii=False),
        ))

        # Détail par type de bac : les 4 types (général, techno, pro, autres)
        # sont 4 groupes de colonnes dans le CSV ; on en fait 4 LIGNES dans ParBac.
        # Pour « autres candidats », boursiers et mentions n'existent pas -> NULL.
        for tb, s in (("G", "bg"), ("T", "bt"), ("P", "bp"), ("A", "at")):
            autre = (tb == "A")
            parbac.append((
                code, session, tb,
                entier(l["nb_voe_pp_" + s]),
                None if autre else entier(l["nb_voe_pp_%s_brs" % s]),
                entier(l["nb_voe_pc_" + s]),
                entier(l["nb_cla_pp_" + s]),
                None if autre else entier(l["nb_cla_pp_%s_brs" % s]),
                entier(l["prop_tot_" + s]),
                None if autre else entier(l["prop_tot_%s_brs" % s]),
                entier(l["acc_" + s]),
                None if autre else entier(l["acc_%s_mention" % s]),
            ))

        # Admis néo-bacheliers par mention.
        # La mention « TB avec félicitations » n'existe pas en 2020.
        for mention, col in (("NR", "acc_mention_nonrenseignee"), ("SANS", "acc_sansmention"),
                             ("AB", "acc_ab"), ("B", "acc_b"), ("TB", "acc_tb"),
                             ("TBF", "acc_tbf")):
            if col in l and l[col] != "":
                admis_mention.append((code, session, mention, entier(l[col])))

    return campagnes, parbac, admis_mention


def construire(lignes):
    """Transforme les lignes du CSV en tables (listes de tuples)."""
    zones, id_zone = construire_zones(lignes)
    filieres, id_filiere = construire_filieres(lignes)
    etablissements, formations = construire_formations(lignes, id_zone, id_filiere)
    campagnes, parbac, admis_mention = construire_campagnes(lignes)
    return {
        "zones": zones,
        "filieres": filieres,
        "etablissements": etablissements,
        "formations": formations,
        "campagnes": campagnes,
        "parbac": parbac,
        "admis_mention": admis_mention,
    }

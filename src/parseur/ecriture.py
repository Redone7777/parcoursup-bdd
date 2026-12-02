# -*- coding: utf-8 -*-
"""Étape 5 : écriture des INSERT en SQL."""

# Nombre de lignes regroupées dans un seul INSERT.
# INSERT INTO t VALUES (...), (...), ... ; est beaucoup plus rapide à charger
# dans psql que des milliers d'INSERT d'une seule ligne.
TAILLE_PAQUET = 500


def sql(valeur):
    """Convertit une valeur Python en littéral SQL."""
    if valeur is None:
        return "NULL"
    if isinstance(valeur, bool):
        return "TRUE" if valeur else "FALSE"
    if isinstance(valeur, (int, float)):
        return repr(valeur)
    # Chaîne : on double les apostrophes (O'Neil -> 'O''Neil')
    return "'" + str(valeur).replace("'", "''") + "'"


def ecrire_inserts(sortie, table, colonnes, lignes):
    """Écrit les INSERT d'une table, par paquets de TAILLE_PAQUET lignes."""
    sortie.write("\n-- %s : %d lignes\n" % (table, len(lignes)))
    entete = "INSERT INTO %s (%s) VALUES\n" % (table, ", ".join(colonnes))
    for debut in range(0, len(lignes), TAILLE_PAQUET):
        paquet = lignes[debut:debut + TAILLE_PAQUET]
        valeurs = ",\n".join("(" + ", ".join(sql(v) for v in ligne) + ")" for ligne in paquet)
        sortie.write(entete + valeurs + ";\n")

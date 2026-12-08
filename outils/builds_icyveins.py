# -*- coding: utf-8 -*-
"""Recopie dans Builds.lua les builds de montee en niveau des guides Icy Veins (WoW Forever).

Source : outils\\builds_icyveins.txt, une ligne par build avec le lien du calculateur du guide.
Donnees : les fichiers du calculateur d'Icy Veins (static.icy-veins.com/r2/icydb/wowf/talents/...) :
chaque talent avec son caractere dans le lien, son numero de sort et son noeud dans l'arbre du jeu.

Pour chaque build :
  1. le lien est lu avec les donnees de la version du guide (celle que l'auteur avait sous les yeux) ;
  2. chaque talent est retrouve dans la derniere version (meme noeud de l'arbre) : numero de sort et
     nom du patch actuel ;
  3. verifications : 51 points, aucun rang au-dela du maximum, et l'ordre respecte les conditions de
     l'arbre du dernier patch (points deja places dans la branche, talent requis).
Le moindre probleme arrete tout : Builds.lua n'est pas modifie.

Le bloc contient aussi, pour chaque classe, la table qui permet a l'addon de lire un lien du calculateur
(/chill talents importer : le build personnel d'un joueur). Les caracteres des liens n'ont jamais change
de talent d'une version des donnees a l'autre (verifie sur les 22 versions au 08/12/2026) : la table du
dernier patch lit aussi les liens plus anciens.

Dans Builds.lua, seul le bloc entre les deux lignes reperes (DEBUT, FIN) est remplace : le reste du
fichier (tes propres builds, avant ou apres le bloc) ne bouge pas.

Lancer avec le Python des tests :
  "%USERPROFILE%\\Documents\\ChillQuest Claude\\venv-tests\\Scripts\\python.exe" outils\\builds_icyveins.py
"""
import json
import os
import sys
import urllib.request

ADDON = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = os.path.join(ADDON, "outils", "builds_icyveins.txt")
BUILDS = os.path.join(ADDON, "Builds.lua")
DONNEES = "https://static.icy-veins.com/r2/icydb/wowf/talents"
GUIDE = "https://www.icy-veins.com/wow-forever/%s-leveling"
DEBUT = "-- >>> builds Icy Veins : bloc écrit par outils\\builds_icyveins.py (ne pas modifier à la main)"
FIN = "-- <<< fin des builds Icy Veins"
POINTS = 51                 # un point par niveau, du niveau 10 au niveau 60
PREMIER_NIVEAU = 10
CLASSES = {"WARRIOR": "warrior", "PALADIN": "paladin", "HUNTER": "hunter", "ROGUE": "rogue",
           "PRIEST": "priest", "SHAMAN": "shaman", "MAGE": "mage", "WARLOCK": "warlock", "DRUID": "druid"}
NOMS_CLASSES = {"WARRIOR": "GUERRIER", "PALADIN": "PALADIN", "HUNTER": "CHASSEUR", "ROGUE": "VOLEUR",
                "PRIEST": "PRÊTRE", "SHAMAN": "CHAMAN", "MAGE": "MAGE", "WARLOCK": "DÉMONISTE", "DRUID": "DRUIDE"}


class Erreur(Exception):
    pass


def lire_source(texte):
    """Les lignes de builds_icyveins.txt -> liste de builds (dict)."""
    builds, cles = [], set()
    for n, ligne in enumerate(texte.splitlines(), 1):
        ligne = ligne.strip()
        if not ligne or ligne.startswith("#"):
            continue
        champs = [c.strip() for c in ligne.split(" | ")]
        if len(champs) != 8:
            raise Erreur("builds_icyveins.txt ligne %d : 8 champs attendus, %d trouves" % (n, len(champs)))
        classe, cle, fr, en, guide, auteur, date, lien = champs
        if classe not in CLASSES:
            raise Erreur("ligne %d : classe inconnue %r" % (n, classe))
        if guide.rsplit("-", 1)[-1] != CLASSES[classe]:
            raise Erreur("ligne %d : le guide %r n'est pas un guide de %s" % (n, guide, classe))
        if (classe, cle) in cles or " " in cle or not cle:
            raise Erreur("ligne %d : cle %r vide, avec espace ou deja prise pour %s" % (n, cle, classe))
        cles.add((classe, cle))
        if "~" not in lien:
            raise Erreur("ligne %d : lien du calculateur sans version (~...)" % n)
        code, version = lien.split("#tc-")[-1].split("~", 1)
        builds.append({"classe": classe, "cle": cle, "fr": fr, "en": en, "guide": guide, "auteur": auteur,
                       "date": date, "code": code, "version": version, "ligne": n})
    return builds


def talents(donnees):
    """Les talents d'une classe : liste de dict (avec la branche 'arbre', 0 a 2, et la liste 'groupe')."""
    liste = []
    for arbre, groupe in enumerate(donnees["talentGroups"]):
        for t in groupe["talents"]:
            if t:
                liste.append(dict(t, arbre=arbre, groupe=groupe["talents"]))
    return liste


def decoder(b, ancien, actuel):
    """Le lien du guide -> les points dans l'ordre (talents de la derniere version)."""
    par_lien = {t["urlId"]: t for t in talents(ancien)}
    par_noeud = {t["nodeId"]: t for t in talents(actuel)}
    points = []
    for c in b["code"]:
        t = par_lien.get(c)
        if not t:
            raise Erreur("%s : caractere %r inconnu dans la version %s" % (b["guide"], c, b["version"]))
        a = par_noeud.get(t["nodeId"])
        if not a:
            raise Erreur("%s : %s n'existe plus au dernier patch" % (b["guide"], t["name"]))
        points.append(a)
    return points


def verifier(b, points):
    """51 points, rangs <= maximum, conditions de l'arbre respectees a chaque point."""
    if len(points) != POINTS:
        raise Erreur("%s : %d points au lieu de %d" % (b["guide"], len(points), POINTS))
    rang, depenses = {}, [0, 0, 0]
    for i, t in enumerate(points):
        niveau = PREMIER_NIVEAU + i
        if depenses[t["arbre"]] < (t.get("requiredPoints") or 0):
            raise Erreur("%s, niveau %d : %s demande %d points dans sa branche (%d places)"
                         % (b["guide"], niveau, t["name"], t["requiredPoints"], depenses[t["arbre"]]))
        requis = t.get("requiredTalent")
        if requis:
            r = t["groupe"][requis["index"]] if requis["index"] < len(t["groupe"]) else None
            if not r or rang.get(r["nodeId"], 0) < requis["rank"]:
                raise Erreur("%s, niveau %d : %s demande %s %d"
                             % (b["guide"], niveau, t["name"], requis.get("name"), requis["rank"]))
        rang[t["nodeId"]] = rang.get(t["nodeId"], 0) + 1
        if rang[t["nodeId"]] > t["maxRank"]:
            raise Erreur("%s, niveau %d : %s au-dela de son rang maximum (%d)"
                         % (b["guide"], niveau, t["name"], t["maxRank"]))
        depenses[t["arbre"]] += 1
    return depenses


def lignes(points):
    """Points -> lignes du build : les points qui se suivent sur un meme talent font une seule ligne."""
    out, rang = [], {}
    for i, t in enumerate(points):
        sort = t["ranks"][0]["id"]
        rang[sort] = rang.get(sort, 0) + 1
        niveau = PREMIER_NIVEAU + i
        if out and out[-1]["sort"] == sort:
            out[-1]["rang"], out[-1]["a"] = rang[sort], niveau
        else:
            out.append({"sort": sort, "rang": rang[sort], "nom": t["name"], "max": t["maxRank"],
                        "de": niveau, "a": niveau})
    return out


def lua_build(b, etapes):
    texte = ["", "-- %s : guide Icy Veins de %s, mis à jour le %s." % (b["fr"], b["auteur"], b["date"]),
             "-- " + GUIDE % b["guide"],
             'Build("%s", "%s", "%s - Icy Veins (%s)", "%s - Icy Veins (%s)", {'
             % (b["classe"], b["cle"], b["fr"], b["auteur"], b["en"], b["auteur"])]
    for e in etapes:
        niv = "niv. %d" % e["de"] if e["de"] == e["a"] else "niv. %d-%d" % (e["de"], e["a"])
        texte.append(("    { %d, %d }," % (e["sort"], e["rang"])).ljust(26)
                     + ("-- %s %d/%d" % (e["nom"], e["rang"], e["max"])).ljust(40) + " (%s)" % niv)
    texte.append("})")
    return texte


def lua_liens(classe, donnees):
    """La table de lecture des liens du calculateur pour une classe : caractere -> { sort, rang max, branche }."""
    cases = ['["%s"] = { %d, %d, %d },' % (t["urlId"], t["ranks"][0]["id"], t["maxRank"], t["arbre"] + 1)
             for t in sorted(talents(donnees), key=lambda t: (t["arbre"], t["urlId"]))]
    texte = ['IcyVeinsLinks("%s", {' % classe]
    for i in range(0, len(cases), 5):
        texte.append("    " + " ".join(cases[i:i + 5]))
    texte.append("})")
    return texte


def bloc_lua(builds, etapes_par_build, version, liens=None):
    texte = [DEBUT,
             "-- Données de talents Icy Veins %s. Noms des talents en anglais (ceux du jeu s'affichent" % version,
             "-- dans la langue du joueur). Pour mettre à jour : outils\\builds_icyveins.txt puis l'outil."]
    classe = None
    for b in builds:
        if b["classe"] != classe:
            classe = b["classe"]
            texte += ["", "-" * 66 + " %s (%s)" % (NOMS_CLASSES[classe], classe)]
        texte += lua_build(b, etapes_par_build[b["cle"], b["classe"]])
    if liens:
        texte += ["", "-" * 66 + " liens du calculateur",
                  "-- Pour lire un lien du calculateur de talents Icy Veins (/chill talents importer) : chaque",
                  "-- caractère après « #tc- » est un point ; ici, caractère -> { numéro du sort, rang max, branche 1-3 }."]
        for c in CLASSES:
            texte += lua_liens(c, liens[c])
    texte += ["", FIN]
    return "\n".join(texte)


def remplacer_bloc(fichier, bloc):
    """Remplace le bloc DEBUT..FIN de Builds.lua (ou l'ajoute a la fin s'il n'y est pas encore)."""
    if DEBUT in fichier:
        if FIN not in fichier:
            raise Erreur("Builds.lua : ligne de debut du bloc Icy Veins sans ligne de fin")
        avant, reste = fichier.split(DEBUT, 1)
        apres = reste.split(FIN, 1)[1]
        return avant + bloc + apres
    return fichier.rstrip("\n") + "\n\n" + bloc + "\n"


def telecharger(url, cache={}):
    if url not in cache:
        req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (ChillQuest builds tool)"})
        with urllib.request.urlopen(req, timeout=30) as r:
            cache[url] = json.loads(r.read().decode("utf-8"))
    return cache[url]


def main():
    with open(SOURCE, encoding="utf-8") as f:
        builds = lire_source(f.read())
    derniere = telecharger(DONNEES + "/index.json")["latest"]
    etapes = {}
    for b in builds:
        slug = CLASSES[b["classe"]]
        ancien = telecharger("%s/%s/%s.json" % (DONNEES, b["version"], slug))
        actuel = telecharger("%s/%s/%s.json" % (DONNEES, derniere, slug))
        points = decoder(b, ancien, actuel)
        branches = verifier(b, points)
        etapes[b["cle"], b["classe"]] = lignes(points)
        print("  %-8s %-18s %-12s %s" % (b["classe"], b["cle"], b["auteur"], "/".join(map(str, branches))))
    liens = {c: telecharger("%s/%s/%s.json" % (DONNEES, derniere, s)) for c, s in CLASSES.items()}
    for c, d in liens.items():
        codes = [t["urlId"] for t in talents(d)]
        if len(codes) != len(set(codes)) or any(len(x) != 1 or not x.isalnum() for x in codes):
            raise Erreur("%s : caracteres de lien en double ou inattendus" % c)
    with open(BUILDS, encoding="utf-8") as f:
        ancien_fichier = f.read()
    nouveau = remplacer_bloc(ancien_fichier, bloc_lua(builds, etapes, derniere, liens))
    if nouveau == ancien_fichier:
        print("Builds.lua est deja a jour (%d builds, donnees %s)." % (len(builds), derniere))
        return
    with open(BUILDS, "w", encoding="utf-8", newline="\n") as f:
        f.write(nouveau)
    print("Builds.lua ecrit : %d builds, donnees Icy Veins %s." % (len(builds), derniere))


if __name__ == "__main__":
    try:
        main()
    except Erreur as e:
        print("ERREUR : %s" % e)
        print("Builds.lua n'a pas ete modifie.")
        sys.exit(1)

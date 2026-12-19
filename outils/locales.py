"""Fabrique les fichiers Locale_de.lua, Locale_es.lua... à partir de outils/traductions.tsv.

traductions.tsv : une ligne par texte, colonnes « en de es it pt ru » séparées par des tabulations ; la colonne
en est le texte anglais exact du code (clé), \\n = retour à la ligne. Une case vide = pas encore traduit (le
texte anglais s'affiche). Les espaces au début et à la fin viennent toujours de la clé.

Vérifications (refus si une ligne est fausse) : mêmes %s/%d dans le même ordre, autant de codes couleur |c / |r
et de retours à la ligne que l'anglais. Les clés qui n'existent plus dans le code sont signalées et laissées de
côté.

    python outils/locales.py            -> écrit les Locale_xx.lua
    python outils/locales.py --verifier -> ne fait que vérifier (code de sortie 1 si erreur)
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import textes  # noqa: E402

ADDON = textes.ADDON
LANGUES = ["de", "es", "it", "pt", "ru"]
NOMS = {"de": "allemand", "es": "espagnol", "it": "italien", "pt": "portugais", "ru": "russe"}
FMT = re.compile(r"%[-+ #0]*\d*(?:\.\d+)?[sdfgixXcq%]")


def deesc(s):
    out, i = [], 0
    while i < len(s):
        if s[i] == "\\" and i + 1 < len(s):
            out.append({"n": "\n", "t": "\t", "\\": "\\"}.get(s[i + 1], s[i + 1]))
            i += 2
        else:
            out.append(s[i])
            i += 1
    return "".join(out)


def lire():
    chemin = os.path.join(ADDON, "outils", "traductions.tsv")
    lignes = open(chemin, encoding="utf-8").read().split("\n")
    entete = lignes[0].split("\t")
    table = {}
    for n, l in enumerate(lignes[1:], 2):
        if not l.strip():
            continue
        c = l.split("\t")
        c += [""] * (len(entete) - len(c))
        en = deesc(c[0])
        table[en] = {entete[k]: deesc(c[k]) for k in range(1, len(entete))}
    return table


def signature(s):
    return (FMT.findall(s), s.count("|c"), s.count("|r"), s.count("\n"))


def avec_espaces(cle, trad):
    debut = cle[:len(cle) - len(cle.lstrip())]
    fin = cle[len(cle.rstrip()):]
    return debut + trad.strip() + fin


def lua(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def main(ecrire):
    code = textes.textes()
    table = lire()
    erreurs = []
    for en, trads in table.items():
        for lg, tr in trads.items():
            if tr and signature(avec_espaces(en, tr)) != signature(en):
                erreurs.append("%s : %r -> %r" % (lg, en, tr))
    obsoletes = [en for en in table if en not in code]
    for e in erreurs:
        print("ERREUR", e)
    if obsoletes:
        print(len(obsoletes), "texte(s) qui n'existent plus dans le code (ignorés) :")
        for en in obsoletes[:20]:
            print("   ", repr(en))
    for lg in LANGUES:
        n = sum(1 for en, t in table.items() if t.get(lg) and en in code)
        print("%s : %d textes traduits" % (lg, n))
    if erreurs:
        return 1
    if ecrire:
        for lg in LANGUES:
            lignes = [
                "-- ChillQuest - textes en %s (fabriqué par outils/locales.py depuis outils/traductions.tsv :" % NOMS[lg],
                "-- ne pas modifier à la main). Clé = texte anglais du code ; texte absent = affiché en anglais.",
                "-- Traduction automatique : corrections bienvenues (page CurseForge, onglet Localization).",
                "local _, CQ = ...",
                "CQ.L = CQ.L or {}",
                "CQ.L.%s = {" % lg,
            ]
            for en in sorted(table):
                tr = table[en].get(lg)
                if tr and en in code:
                    lignes.append("    [%s] = %s," % (lua(en), lua(avec_espaces(en, tr))))
            lignes.append("}")
            with open(os.path.join(ADDON, "Locale_%s.lua" % lg), "w", encoding="utf-8", newline="\r\n") as f:
                f.write("\n".join(lignes) + "\n")
        print("fichiers Locale_xx.lua écrits")
    return 0


if __name__ == "__main__":
    sys.exit(main("--verifier" not in sys.argv))

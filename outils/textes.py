"""Liste des textes anglais de ChillQuest (clés des traductions).

Chaque texte de l'addon est écrit en paire « français, anglais » : T("...", "..."), SetL(obj, "...", "..."),
et les tables de libellés { "...", "..." }. On lit les .lua (sans les fichiers Locale_*), on repère toutes
les paires de chaînes qui se suivent (séparées par une virgule, après avoir recollé les "a" .. "b"), et on
garde la seconde : le texte anglais. Les autres langues sont des tables { [anglais] = traduction }.

    python outils/textes.py            -> outils/textes_en.json (liste triée)
    python outils/textes.py --verifier -> textes manquants / en trop dans chaque Locale_*.lua
"""
import json
import os
import re
import sys

ADDON = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LANGUES = ["de", "es", "it", "pt", "ru"]

ESC = {"n": "\n", "t": "\t", "\\": "\\", '"': '"', "'": "'", "r": "\r", "a": "\a", "b": "\b", "f": "\f", "v": "\v"}


def jetons(src):
    """Chaînes (("S", texte)) et autres jetons ; commentaires ignorés."""
    i, n, out = 0, len(src), []
    while i < n:
        c = src[i]
        if src.startswith("--", i):
            m = re.match(r"--\[(=*)\[", src[i:])
            if m:
                fin = src.find("]" + m.group(1) + "]", i)
                i = n if fin < 0 else fin + len(m.group(1)) + 2
            else:
                fin = src.find("\n", i)
                i = n if fin < 0 else fin
            continue
        if c in "\"'":
            j, buf = i + 1, []
            while j < n and src[j] != c:
                if src[j] == "\\":
                    nx = src[j + 1]
                    if nx.isdigit():
                        m = re.match(r"\d{1,3}", src[j + 1:])
                        buf.append(chr(int(m.group(0))))
                        j += 1 + len(m.group(0))
                        continue
                    buf.append(ESC.get(nx, nx))
                    j += 2
                    continue
                buf.append(src[j])
                j += 1
            out.append(("S", "".join(buf)))
            i = j + 1
            continue
        m = re.match(r"\[(=*)\[", src[i:])
        if m:
            fin = src.find("]" + m.group(1) + "]", i)
            out.append(("S", src[i + len(m.group(0)):fin]))
            i = fin + len(m.group(1)) + 2
            continue
        if src.startswith("..", i):
            out.append(("OP", ".."))
            i += 2
            continue
        if c.isspace():
            i += 1
            continue
        m = re.match(r"[A-Za-z_][A-Za-z_0-9]*|\d+\.?\d*|.", src[i:])
        out.append(("OP", m.group(0)))
        i += len(m.group(0))
    # "a" .. "b" -> une seule chaîne
    plie = []
    for t in out:
        if t[0] == "S" and len(plie) >= 2 and plie[-1] == ("OP", "..") and plie[-2][0] == "S":
            plie.pop()
            s = plie.pop()
            plie.append(("S", s[1] + t[1]))
        else:
            plie.append(t)
    return plie


def technique(s):
    """Chaîne qui n'est pas un texte pour le joueur (événement, chemin, nom de cadre...)."""
    if not re.search(r"[A-Za-z]", s):
        return True
    if re.fullmatch(r"[A-Z0-9_]+", s) and not re.fullmatch(r"[A-Z]{2,6}", s):   # OUI/YES : texte
        return True
    if s.startswith("Interface\\") or "\\Icons\\" in s:
        return True
    if re.fullmatch(r"[A-Za-z]+[A-Z][A-Za-z]*", s) and " " not in s and len(s) > 12:
        return True          # NomDeCadreLong
    return False


def paires(src):
    """Suites de chaînes séparées par des virgules, découpées en paires (français, anglais).
    Une suite impaire commence souvent par une clé (NewPage("combat", "Combat", "Combat", ...)) : on
    l'écarte si elle ressemble à un identifiant, sinon on écarte la dernière."""
    toks = jetons(src)
    res = []
    i = 0
    while i < len(toks):
        if toks[i][0] != "S":
            i += 1
            continue
        run = [toks[i][1]]
        j = i + 1
        while j + 1 < len(toks) and toks[j] == ("OP", ",") and toks[j + 1][0] == "S":
            run.append(toks[j + 1][1])
            j += 2
        i = j
        if len(run) < 2:
            continue
        if len(run) % 2 == 1:
            if re.fullmatch(r"[a-z][A-Za-z0-9_]*", run[0]):
                run = run[1:]
            else:
                run = run[:-1]
        for k in range(0, len(run) - 1, 2):
            fr, en = run[k], run[k + 1]
            if technique(en) or technique(fr):
                continue
            # même mot dans les deux langues (« Combat », « Session ») : un texte aussi, sauf un identifiant
            if fr != en or " " in en or re.fullmatch(r"[A-Z][a-z]+", en):
                res.append((fr, en))
    return res


def textes():
    vus = {}
    for nom in sorted(os.listdir(ADDON)):
        if nom.endswith(".lua") and not nom.startswith("Locale_"):
            with open(os.path.join(ADDON, nom), encoding="utf-8") as f:
                for fr, en in paires(f.read()):
                    vus.setdefault(en, fr)
    return vus


def lire_locale(code):
    chemin = os.path.join(ADDON, "Locale_%s.lua" % code)
    if not os.path.exists(chemin):
        return None
    with open(chemin, encoding="utf-8") as f:
        toks = jetons(f.read())
    table = {}
    for i in range(len(toks) - 4):
        if toks[i] == ("OP", "[") and toks[i + 1][0] == "S" and toks[i + 2] == ("OP", "]") \
                and toks[i + 3] == ("OP", "=") and toks[i + 4][0] == "S":
            table[toks[i + 1][1]] = toks[i + 4][1]
    return table


if __name__ == "__main__":
    t = textes()
    if "--verifier" in sys.argv:
        for code in LANGUES:
            loc = lire_locale(code)
            if loc is None:
                print(code, ": pas de fichier")
                continue
            manque = [k for k in t if k not in loc]
            trop = [k for k in loc if k not in t]
            print("%s : %d traduits, %d manquants, %d en trop" % (code, len(loc), len(manque), len(trop)))
    else:
        out = os.path.join(ADDON, "outils", "textes_en.json")
        with open(out, "w", encoding="utf-8") as f:
            json.dump(sorted(t), f, ensure_ascii=False, indent=0)
        print(len(t), "textes ->", out)

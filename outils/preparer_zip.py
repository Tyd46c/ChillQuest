# -*- coding: utf-8 -*-
"""Prepare le zip de distribution de ChillQuest (pour la guilde / Discord).

Garde-fous, dans l'ordre (le moindre probleme arrete tout, aucun zip n'est produit) :
  1. tous les tests passent ;
  2. le zip ne contient que des fichiers texte autorises (.toc, .lua, .txt) ;
  3. le code ne contient ni fonction d'envoi (tchat, courrier, messages) ni execution de code cache,
     sauf celles listees dans ENVOIS_AUTORISES (vide aujourd'hui : l'addon n'envoie rien) ;
  4. une version deja publiee (notee dans distribution\\versions_publiees.txt apres l'envoi sur Discord)
     n'est jamais remplacee par un contenu different (changer ## Version).
Le zip est reproductible : meme contenu -> meme empreinte SHA-256.

Sortie : Documents\\ChillQuest Claude\\distribution\\
  ChillQuest-<version>.zip, ChillQuest-<version>.sha256.txt, ChillQuest-<version>.discord.txt

Lancer avec le Python des tests :
  "%USERPROFILE%\\Documents\\ChillQuest Claude\\venv-tests\\Scripts\\python.exe" outils\\preparer_zip.py
"""
import hashlib
import os
import re
import subprocess
import sys
import zipfile

ADDON = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SORTIE = os.path.join(os.path.expanduser("~"), "Documents", "ChillQuest Claude", "distribution")
# versions reellement publiees sur Discord ("1.0.0 <empreinte>" par ligne) : celles-la ne changent plus jamais
PUBLIEES = os.path.join(SORTIE, "versions_publiees.txt")
FICHIERS = ["ChillQuest.toc", "ChillQuest.lua", "LISEZMOI.txt", "LICENSE.txt"]
EXTENSIONS = {".toc", ".lua", ".txt"}
DATE_FIXE = (2026, 1, 1, 0, 0, 0)          # dates identiques dans le zip -> empreinte reproductible

# fonctions du jeu qui envoient quelque chose hors de l'addon, ou executent du code construit a la volee
SURVEILLEES = ["SendChatMessage", "SendAddonMessage", "C_ChatInfo.SendAddonMessage", "BNSendWhisper",
               "BNSendGameData", "SendMail", "C_Mail", "RunScript", "loadstring", "setfenv", "getfenv",
               "RegisterAddonMessagePrefix", "C_ChatInfo.RegisterAddonMessagePrefix"]
ENVOIS_AUTORISES = set()                    # a completer (et documenter dans LISEZMOI) si un jour necessaire


def stop(msg):
    print("\n*** ARRET : " + msg)
    sys.exit(1)


def version():
    with open(os.path.join(ADDON, "ChillQuest.toc"), encoding="utf-8") as f:
        m = re.search(r"^## Version:\s*(\S+)", f.read(), re.M)
    if not m:
        stop("pas de ligne ## Version dans ChillQuest.toc")
    return m.group(1)


def etape_tests():
    print("1. tests ...", end=" ", flush=True)
    r = subprocess.run([sys.executable, "-W", "ignore", "-m", "unittest", "discover", "-s", "tests"],
                       cwd=ADDON, capture_output=True, text=True)
    if r.returncode != 0:
        print()
        print(r.stderr[-3000:])
        stop("des tests echouent : pas de zip.")
    print(r.stderr.strip().splitlines()[-3].strip(), "-> OK")


def etape_contenu():
    print("2. contenu ...", end=" ", flush=True)
    for nom in FICHIERS:
        if os.path.splitext(nom)[1].lower() not in EXTENSIONS:
            stop("type de fichier interdit dans le zip : " + nom)
        if not os.path.isfile(os.path.join(ADDON, nom)):
            stop("fichier manquant : " + nom)
    # le .toc ne doit charger que des fichiers presents dans le zip
    with open(os.path.join(ADDON, "ChillQuest.toc"), encoding="utf-8") as f:
        charges = [l.strip() for l in f if l.strip() and not l.startswith("#")]
    for c in charges:
        if c not in FICHIERS:
            stop("le .toc charge un fichier absent du zip : " + c)
    print(", ".join(FICHIERS), "-> OK")


def etape_code():
    print("3. code ...", end=" ", flush=True)
    with open(os.path.join(ADDON, "ChillQuest.lua"), encoding="utf-8") as f:
        src = f.read()
    trouves = sorted({m for m in SURVEILLEES if re.search(r"(?<![\w.])" + re.escape(m) + r"\b", src)})
    interdits = [t for t in trouves if t not in ENVOIS_AUTORISES]
    if interdits:
        stop("fonction d'envoi ou d'execution non autorisee dans le code : " + ", ".join(interdits))
    print("aucune fonction d'envoi ni d'execution cachee -> OK" if not trouves
          else "envois autorises : " + ", ".join(trouves))


def construire(ver):
    os.makedirs(SORTIE, exist_ok=True)
    tmp = os.path.join(SORTIE, "ChillQuest-%s.zip.tmp" % ver)
    with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for nom in FICHIERS:
            info = zipfile.ZipInfo("ChillQuest/" + nom, date_time=DATE_FIXE)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            with open(os.path.join(ADDON, nom), "rb") as f:
                z.writestr(info, f.read())
    with open(tmp, "rb") as f:
        empreinte = hashlib.sha256(f.read()).hexdigest().upper()
    return tmp, empreinte


def main():
    ver = version()
    print("ChillQuest version", ver)
    etape_tests()
    etape_contenu()
    etape_code()
    tmp, empreinte = construire(ver)
    final = os.path.join(SORTIE, "ChillQuest-%s.zip" % ver)
    print("4. version ...", end=" ", flush=True)
    publiees = {}
    if os.path.exists(PUBLIEES):
        with open(PUBLIEES, encoding="utf-8") as f:
            for ligne in f:
                p = ligne.split()
                if len(p) >= 2:
                    publiees[p[0]] = p[1].upper()
    if ver in publiees and publiees[ver] != empreinte:
        os.remove(tmp)
        stop("la version %s a deja ete publiee avec un autre contenu : augmente ## Version dans ChillQuest.toc." % ver)
    os.replace(tmp, final)                   # version pas encore publiee : on peut la refaire
    print("deja publiee, identique -> OK" if ver in publiees else "pas encore publiee -> OK")
    with open(os.path.join(SORTIE, "ChillQuest-%s.sha256.txt" % ver), "w", encoding="utf-8") as f:
        f.write("%s  ChillQuest-%s.zip\n" % (empreinte, ver))
    message = (
        "**ChillQuest %s**\n"
        "Fichier : ChillQuest-%s.zip (ci-joint)\n"
        "Empreinte SHA-256 :\n`%s`\n"
        "Verifier : `Get-FileHash \"$HOME\\Downloads\\ChillQuest-%s.zip\"` dans PowerShell, la ligne Hash doit etre identique.\n"
        "Le zip ne contient que 4 fichiers texte (ChillQuest.toc, ChillQuest.lua, LISEZMOI.txt, LICENSE.txt). "
        "Installation et securite : voir LISEZMOI.txt.\n"
        "Code source lisible : https://github.com/Tyd46c/ChillQuest\n"
        "Source officielle : ce post uniquement (messages de Frederic). Jamais par lien en message prive.\n"
        "Idees et bugs : repondez dans ce post.\n"
    ) % (ver, ver, empreinte, ver)
    with open(os.path.join(SORTIE, "ChillQuest-%s.discord.txt" % ver), "w", encoding="utf-8") as f:
        f.write(message)
    print("\nZip     :", final)
    print("SHA-256 :", empreinte)
    print("Message Discord pret :", os.path.join(SORTIE, "ChillQuest-%s.discord.txt" % ver))


if __name__ == "__main__":
    main()

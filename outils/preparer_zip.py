# -*- coding: utf-8 -*-
"""Prepare le zip de distribution de ChillQuest (pour la guilde / Discord).

Garde-fous, dans l'ordre (le moindre probleme arrete tout, aucun zip n'est produit) :
  1. tous les tests passent ;
  2. le zip ne contient que des fichiers texte autorises (.toc, .lua, .txt, Bindings.xml) ;
  3. le code ne contient ni fonction d'envoi (tchat, courrier, messages) ni execution de code cache,
     sauf celles listees dans ENVOIS_AUTORISES (l'emote /merci, documentee dans les notices) ;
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
NOTICES = ["LISEZMOI.txt", "README.txt", "LICENSE.txt"]     # notice francaise, notice anglaise, licence
AUTRES = ["Bindings.xml"]          # touches du clavier : le jeu le lit tout seul, hors du .toc (1.4.0)
EXTENSIONS = {".toc", ".lua", ".txt", ".xml"}


def fichiers_toc():
    """Les fichiers que le jeu charge, dans l'ordre de ChillQuest.toc."""
    with open(os.path.join(ADDON, "ChillQuest.toc"), encoding="utf-8") as f:
        return [l.strip() for l in f if l.strip() and not l.startswith("#")]


# le zip : le .toc, tous les fichiers qu'il charge, les notices
FICHIERS = ["ChillQuest.toc"] + fichiers_toc() + AUTRES + NOTICES
DATE_FIXE = (2026, 1, 1, 0, 0, 0)          # dates identiques dans le zip -> empreinte reproductible
NOUVEAUTES = os.path.join(ADDON, "outils", "nouveautes")      # <version>.txt : les nouveautes du message Discord
LIMITE_DISCORD = 2000                       # caracteres par message sur Discord (sans Nitro)

# fonctions du jeu qui envoient quelque chose hors de l'addon, ou executent du code construit a la volee
SURVEILLEES = ["SendChatMessage", "SendAddonMessage", "C_ChatInfo.SendAddonMessage", "BNSendWhisper",
               "BNSendGameData", "SendMail", "C_Mail.SendMail", "RunScript", "loadstring", "setfenv", "getfenv",
               "RegisterAddonMessagePrefix", "C_ChatInfo.RegisterAddonMessagePrefix",
               "DoEmote", "C_ChatInfo.PerformEmote"]
# envois autorises, documentes dans LISEZMOI.txt / README.txt (« Ce que ChillQuest envoie ») :
# - l'emote /merci de Thanks.lua (desactivable), visible des joueurs proches ;
# - 1.8.0 : le decompte « Pull » (Pull.lua) dans le tchat du groupe, seulement sur clic du joueur ;
# - 1.8.0 : le partage des recoltes avec la guilde (Gather.lua), canal cache des addons, prefixe
#   « ChillQuest », desactivable (carte, x, y, plante/filon, nom : rien d'autre).
ENVOIS_AUTORISES = {"DoEmote", "C_ChatInfo.PerformEmote", "SendChatMessage",
                    "C_ChatInfo.SendAddonMessage", "C_ChatInfo.RegisterAddonMessagePrefix"}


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
        if "/" in nom or "\\" in nom:
            stop("sous-dossier interdit (tout est a plat dans ChillQuest) : " + nom)
        if not os.path.isfile(os.path.join(ADDON, nom)):
            stop("fichier manquant : " + nom)
    # un .lua du dossier oublie dans le .toc ne serait ni charge par le jeu, ni teste, ni dans le zip
    oublies = sorted(n for n in os.listdir(ADDON) if n.lower().endswith(".lua") and n not in FICHIERS)
    if oublies:
        stop("fichier .lua absent de ChillQuest.toc : " + ", ".join(oublies))
    print("%d fichiers texte (%s) -> OK" % (len(FICHIERS), ", ".join(FICHIERS)))


def etape_code():
    print("3. code ...", end=" ", flush=True)
    src = ""
    for nom in FICHIERS:
        if nom.endswith(".lua"):
            with open(os.path.join(ADDON, nom), encoding="utf-8") as f:
                src += f.read() + "\n"
    trouves = sorted({m for m in SURVEILLEES if re.search(r"(?<![\w.])" + re.escape(m) + r"\b", src)})
    # un envoi appele par son nom ecrit en texte (ex. _G["SendMail"], Api("SendMail")) : refuse aussi
    caches = sorted({m.split(".")[-1] for m in SURVEILLEES if m.split(".")[-1].startswith(("Send", "BNSend"))
                     and re.search(r"[\"']" + re.escape(m.split(".")[-1]) + r"[\"']", src)})
    if caches:
        stop("fonction d'envoi appelee par son nom (texte) dans le code : " + ", ".join(caches))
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


def nouveautes(ver):
    """Ce qui change dans cette version (outils\\nouveautes\\<version>.txt, a la syntaxe de Discord), ou ''."""
    chemin = os.path.join(NOUVEAUTES, ver + ".txt")
    if not os.path.isfile(chemin):
        return ""
    with open(chemin, encoding="utf-8") as f:
        return f.read().strip()


def message_discord(ver, empreinte, mise_a_jour):
    """Le texte a coller dans le post Discord, avec le zip en piece jointe."""
    lignes = [
        "**ChillQuest %s**" % ver,
        "Fichier : ChillQuest-%s.zip (ci-joint)" % ver,
        "Empreinte SHA-256 :",
        "`%s`" % empreinte,
        "Vérifier : `Get-FileHash \"$HOME\\Downloads\\ChillQuest-%s.zip\"` dans PowerShell, "
        "la ligne Hash doit être identique." % ver,
        "",
    ]
    nouv = nouveautes(ver)
    if nouv:
        lignes += [nouv, ""]
    if mise_a_jour:
        lignes.append("Mise à jour : jeu fermé, remplacez le dossier ChillQuest dans AddOns par celui du zip "
                      "(vos réglages sont conservés).")
    lignes += [
        "Le zip ne contient que des fichiers texte (%d : .toc, .lua, .txt, .xml). "
        "Installation et sécurité : voir LISEZMOI.txt." % len(FICHIERS),
        "In English: README.txt in the zip, and /chill language en in game.",
        "Code source lisible : https://github.com/Tyd46c/ChillQuest",
        "Source officielle : ce post uniquement (messages de Frederic). Jamais par lien en message privé.",
        "Idées et bugs : répondez dans ce post.",
    ]
    return "\n".join(lignes) + "\n"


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
    message = message_discord(ver, empreinte, mise_a_jour=bool(publiees))
    with open(os.path.join(SORTIE, "ChillQuest-%s.discord.txt" % ver), "w", encoding="utf-8") as f:
        f.write(message)
    print("\nZip     :", final)
    print("SHA-256 :", empreinte)
    print("Message Discord pret :", os.path.join(SORTIE, "ChillQuest-%s.discord.txt" % ver))
    taille = len(message)
    if taille > LIMITE_DISCORD:
        print("*** ATTENTION : le message fait %d caracteres, Discord en accepte %d sans Nitro : raccourcir "
              "outils\\nouveautes\\%s.txt." % (taille, LIMITE_DISCORD, ver))
    else:
        print("Message Discord : %d caracteres (limite %d) -> OK" % (taille, LIMITE_DISCORD))


if __name__ == "__main__":
    main()

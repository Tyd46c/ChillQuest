# ChillQuest

Addon de confort pour quêter tranquillement sur **WoW Forever** (en français).

## Fonctions

- **Quêtes** : rappel des quêtes à rendre quand on quitte une zone, bouton « prochaine quête » avec l'objectif suivant, flèche TomTom.
- **Bilan de session** : XP, quêtes rendues, argent, zones visitées, meilleur objet.
- **Sorts du maître de classe** : bouton « livre » quand des sorts sont à apprendre (prix, argent manquant), catalogue de la classe (`/chill sorts tous`), bouton « sablier » avec le niveau et le prix du prochain lot de sorts (orange s'il manque de l'argent, vert sinon).
- **Métiers** : pour chaque composant d'une recette, ce que vous avez et où le trouver (vendeurs, monstres, objets du monde) ; un clic pose une flèche TomTom vers le plus proche. Panneau verrouillable, taille du texte et opacité réglables.
- **Flèche TomTom au sol** (`/chill fleche`) : la flèche de TomTom dessinée sous le personnage, avec la distance, ou en « boussole fixe » en bas de l'écran (`/chill fleche fixe`) pour jouer avec la caméra basse. Réglage par boutons. Nécessite TomTom.
- Mode lecture des quêtes, grande horloge et temps de jeu, cadre de portée de l'ennemi.

Commandes : `/chill aide` dans le jeu. Addons conseillés (facultatifs) : **Questie** (base des composants et positions) et **TomTom** (flèches).

## Installation

Copier le dossier `ChillQuest` du zip dans `World of Warcraft\_forever_\Interface\AddOns\`.
Le détail est dans [LISEZMOI.txt](LISEZMOI.txt).

## Sécurité

- Le zip distribué ne contient **que des fichiers texte** : `ChillQuest.toc`, `ChillQuest.lua`, `LISEZMOI.txt`, `LICENSE.txt`. Aucun programme.
- L'addon **n'envoie rien** : aucun message, ni tchat, ni courrier. Il enregistre uniquement vos réglages et ce qu'il a vu en jeu, sur votre ordinateur (`WTF\...\SavedVariables\ChillQuest.lua`).
- Chaque version publiée est accompagnée de son empreinte **SHA-256** pour vérifier le zip (`Get-FileHash` dans PowerShell).
- Le code est lisible ici même : [ChillQuest.lua](ChillQuest.lua).
- Le zip est fabriqué par [outils/preparer_zip.py](outils/preparer_zip.py), qui refuse de le produire si un test échoue, si un fichier autre que du texte s'y glisse ou si le code contient une fonction d'envoi.

## Pour les curieux : les tests

`tests/` contient un simulateur de l'API du jeu et une suite de tests qui joue chaque fonction hors du jeu (Python + [lupa](https://pypi.org/project/lupa/), Lua 5.1 comme le client). Ces fichiers ne sont pas chargés par WoW et ne sont pas dans le zip.

## Licence

[MIT](LICENSE.txt) — © 2026 Tyd46c (Frederic)

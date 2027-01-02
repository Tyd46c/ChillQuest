# ChillQuest

Addon de confort pour quêter tranquillement sur **WoW Forever**, en **français et en anglais**.
*English below.*

## Fonctions

> La liste complète, version par version, est dans [LISEZMOI.txt](LISEZMOI.txt) (anglais : [README.txt](README.txt)). Depuis la 1.6.0, ChillQuest regroupe aussi l'équivalent simple de nombreux addons (sacs et banque, barres d'action, tchat, récoltes, menace...), chacun désactivable. Ci-dessous, les fonctions d'origine.
>
> **1.19.0** : alerte d'enchère dépassée, or de tous les personnages, butin dans le bilan de donjon, curseur de visibilité des fenêtres, astuce du jour, durées de vol, boussole qui clignote.
>
> **1.18.0** : alertes de survie (noyade, élites, quêtes dangereuses), objets de quête mieux rangés, pierre de foyer dans la barre.
>
> **1.17.0** : alerte d'aggro, horloge détachable, aimant entre les cadres, suivi des quêtes redimensionnable, bulles du tchat, banque améliorée.
>
> **1.16.0** : fenêtre « Premiers pas » et « Nouveautés », horloge refaite et discrète, fonds et bords animés au choix, groupes de sacs, bateaux chronométrés et mini-jeux, barre de vol réparée.
>
> **1.14.0** : ancre au coin pour déplacer, une seule barre d'icônes, tchat silencieux, quête suivante proposée, réponses rapides.
>
> **1.13.0** : accès et clés des donjons et des raids, boutons hors combat (mage, secourisme, cuisine, pêche), aides en groupe, suivi des quêtes repliable.
>
> **1.12.0** : suivi des quêtes refait, journal plein, objets marqués « à vendre », format d'écran 4:3 à 32:9, niveaux des zones sur la carte, composants rachetés, « Tout apprendre », aides pour les autres classes (essayées seulement hors du jeu).

- **Quêtes** : rappel des quêtes à rendre quand on quitte une zone, bouton « prochaine quête » avec l'objectif suivant et la distance, flèche TomTom.
- **Mobs de quête en évidence** : cadre doré qui pulse sur la plaque de nom des monstres utiles à une quête, grand « ! » doré qui flotte au-dessus de leur tête, avec ce qu'il reste à faire (« 3/8 », « Patte de gnoll 2/8 »), et une ligne dans leur infobulle. Plaques de Blizzard ou Plater ; avec Questie, aussi les monstres qui lâchent un objet de quête (`/chill mobs liste`). Seul un monstre qui a une plaque de nom peut être mis en évidence : si le jeu ne les affiche que pour la cible, une petite fenêtre à la connexion propose de les afficher pour tous les ennemis, d'un clic (aussi dans les options, ou `/chill mobs plaques`).
- **Bilan de session** : XP, quêtes rendues, argent, zones visitées, meilleur objet.
- **Sorts du maître de classe** : bouton « livre » quand des sorts sont à apprendre (prix, argent manquant), catalogue de la classe (`/chill sorts tous`), bouton « sablier » avec le niveau et le prix du prochain lot de sorts (orange s'il manque de l'argent, vert sinon).
- **Guide de talents** : trois builds de montée en niveau par classe ([Builds.lua](Builds.lua)), repris des [guides Icy Veins](https://www.icy-veins.com/wow-forever/leveling-guides) et crédités à leurs auteurs ; à chaque niveau, le prochain point à placer dans le tchat, et ce talent encadré en vert dans la fenêtre des talents (le joueur clique, l'addon ne place rien). Sans choix du joueur, le guide suit le build le plus proche de ses talents. Chaque joueur peut aussi importer son propre build : le lien du [calculateur de talents Icy Veins](https://www.icy-veins.com/wow-forever/talent-calculator), qui garde l'ordre des points, collé dans la fenêtre du bouton « Importer un build » posé en bas à droite de la fenêtre des talents (importé et suivi dès le collage, nommé d'après ses points par branche, sans doublon ; aussi `/chill <lien>`), ou enregistrer l'arbre d'un personnage pour guider ses autres (`/chill talents enregistrer` ; l'addon note l'ordre dans lequel les points sont placés). `/chill talents export` donne l'arbre de sa classe avec les numéros de sort, pour écrire un build.
- **Métiers** : pour chaque composant d'une recette, ce que vous avez et où le trouver (vendeurs, monstres, objets du monde) ; un clic pose une flèche TomTom vers le plus proche. Panneau verrouillable, taille du texte et opacité réglables.
- **Flèche TomTom au sol** (`/chill fleche`) : la flèche de TomTom dessinée sous le personnage, avec la distance, ou en « boussole fixe » en bas de l'écran (`/chill fleche fixe`) pour jouer avec la caméra basse. Réglage par boutons. Nécessite TomTom.
- **Mort** : la flèche TomTom guide vers le corps, puis revient à la quête.
- Mode lecture des quêtes, grande horloge et temps de jeu, cadre de portée de l'ennemi.
- **Deux langues** : l'addon suit la langue du jeu ; un clic sur « FR / EN » de l'horloge (ou `/chill langue`) pour changer. Les commandes marchent dans les deux langues, avec ou sans accents.
- **Petits services** : abandon des quêtes grises (`/chill abandon`), « merci » aux joueurs qui vous buffent, pêche au double-clic droit, macros de classe (`/chill macros`), alertes (usure, sacs presque pleins, munitions et réactifs : `/chill alertes`), photo à chaque niveau gagné, XP par heure et temps avant le prochain niveau sur l'horloge.
- **Attrape-erreurs** (`/chill erreurs`) : les erreurs Lua de tous les addons, avec un bouton « Tout copier » pour envoyer le relevé.
- **Tout se déplace** : chaque fenêtre et chaque cadre se glisse à la souris et garde sa place (petite ancre au coin : tenir le clic).
- **Tout à la souris** : roue dentée de l'horloge ou bouton de la minicarte pour les options (tous les réglages + bilan, quêtes à rendre, sorts, idées, aide en un clic).

Commandes (facultatives) : `/chill aide` dans le jeu. Addons conseillés (facultatifs) : **Questie** (base des composants et positions) et **TomTom** (flèches).

## Installation

Copier le dossier `ChillQuest` du zip dans `World of Warcraft\_forever_\Interface\AddOns\` (jeu fermé).
Le détail est dans [LISEZMOI.txt](LISEZMOI.txt).

## Le code

Un fichier par fonction, chargés dans l'ordre de [ChillQuest.toc](ChillQuest.toc) :

| Fichier | Rôle |
|---|---|
| [ChillQuest.lua](ChillQuest.lua) | cœur : langue (`T("français", "English")`), réglages, messages, événements, connexion |
| [Quests.lua](Quests.lua) | quêtes à rendre, chaînes, bouton « prochaine quête », parcours TomTom, mode lecture, copie |
| [QuestMobs.lua](QuestMobs.lua) | mobs de quête en évidence (plaque de nom, infobulle) |
| [Session.lua](Session.lua) | bilan de session, horloge et temps de jeu, idées, boutons sous l'horloge |
| [Corpse.lua](Corpse.lua) | mort : flèche vers le corps et distance |
| [GroundArrow.lua](GroundArrow.lua) | flèche TomTom au sol / boussole fixe |
| [Range.lua](Range.lua) | cadre de portée de l'ennemi ciblé |
| [Trainer.lua](Trainer.lua) | sorts du maître de classe (livre, sablier, barres) |
| [Recipes.lua](Recipes.lua) | origine des composants (fenêtre des métiers) |
| [Builds.lua](Builds.lua) | les builds de talents (données : un talent = son numéro de sort et le rang visé) ; le bloc Icy Veins est écrit par [outils/builds_icyveins.py](outils/builds_icyveins.py) à partir de [outils/builds_icyveins.txt](outils/builds_icyveins.txt) |
| [Talents.lua](Talents.lua) | guide de talents (prochain point, cadre dans la fenêtre des talents, export) |
| [Errors.lua](Errors.lua) | attrape-erreurs Lua et relevé à copier |
| [Abandon.lua](Abandon.lua) / [Thanks.lua](Thanks.lua) / [Fishing.lua](Fishing.lua) / [Alerts.lua](Alerts.lua) | quêtes grises, « merci », pêche, alertes et photo au niveau gagné |
| [Options.lua](Options.lua) | fenêtre d'options, aide, commandes `/chill` |

## Sécurité

- Le zip distribué ne contient **que des fichiers texte** : `ChillQuest.toc`, les fichiers `.lua` ci-dessus, `LISEZMOI.txt`, `README.txt`, `LICENSE.txt`. Aucun programme.
- Jamais de courrier, rien hors du jeu. Ce qui se voit ou s'envoie : l'émote « merci » quand on reçoit un buff (désactivable), les pings et le décompte « Pull » lancés par le joueur, et **depuis la 1.8.0 les récoltes partagées avec la guilde** ([Gather.lua](Gather.lua), canal caché des addons, préfixe `ChillQuest` : carte, position, plante ou filon, nom ; désactivable). Le détail est dans [LISEZMOI.txt](LISEZMOI.txt), « Ce que ChillQuest envoie ». L'addon enregistre vos réglages et ce qu'il a vu en jeu, sur votre ordinateur (`WTF\...\SavedVariables\ChillQuest.lua`).
- Chaque version publiée est accompagnée de son empreinte **SHA-256** pour vérifier le zip (`Get-FileHash` dans PowerShell).
- Le zip est fabriqué par [outils/preparer_zip.py](outils/preparer_zip.py), qui refuse de le produire si un test échoue, si un fichier autre que du texte s'y glisse ou si le code contient une fonction d'envoi autre que celles listées et documentées (`ENVOIS_AUTORISES`).

## Pour les curieux : les tests

`tests/` contient un simulateur de l'API du jeu et une suite de tests qui joue chaque fonction hors du jeu, dans les deux langues (Python + [lupa](https://pypi.org/project/lupa/), Lua 5.1 comme le client). Ces fichiers ne sont pas chargés par WoW et ne sont pas dans le zip.

## Licence

[MIT](LICENSE.txt) — © 2026 Tyd46c (Frederic)

Les durées des vols ([FlightData.lua](FlightData.lua)) viennent de [InFlight Taxi Timer](https://github.com/LudiusMaximus/InFlight) (© TotalPackage, Deranjata, LudiusMaximus, licence MIT reproduite dans le fichier). / Flight times come from InFlight Taxi Timer, MIT license, included in the file.

---

## English

A comfort addon for relaxed questing on **WoW Forever**, in **English and French**: quest mobs highlighted on their nameplates (with what is left to do), turn-in reminders, a "next quest" button with distance, session summary, class trainer spells (what to learn, what it costs, next batch), a talent guide (next point to place, framed in the talent window), reagent sources in the professions window, a TomTom arrow drawn on the ground (or as a fixed compass), a corpse arrow when you die, quest reading mode, a big clock and an enemy range frame.

- The addon follows the game's language; click "EN / FR" on the clock (or `/chill language`) to switch. Commands work in both languages.
- Everything is reachable with the mouse: the clock's gear or the minimap button opens the options (all settings, plus one-click summary, quests to turn in, spells, ideas, help).
- Commands (optional): `/chill help` in game. Optional addons: **Questie** and **TomTom**.
- Install: copy the `ChillQuest` folder from the zip into `World of Warcraft\_forever_\Interface\AddOns\` with the game closed. Details in [README.txt](README.txt).
- The full feature list, version by version, is in [README.txt](README.txt).
- Latest (1.19.0): undercut auction alert, gold of all your characters, loot in the dungeon summary, window visibility slider, tip of the day, flight times, blinking compass.
- 1.18.0: survival alerts (drowning, elites, dangerous quests), better sorted quest items, hearthstone in the consumables bar.
- 1.17.0: aggro alert, clock that splits, magnet between frames, resizable quest tracker, chat link tooltips, better bank.
- 1.16.0: getting-started window, new clock that fades, window backgrounds and animated edges, bag groups, boat timer and mini-games, flight bar fixed.
- 1.14.0: corner anchor to move things, single icon bar, quiet chat, next quest offered, quick replies.
- 1.13.0: dungeon and raid attunements and keys, out-of-combat buttons (mage, first aid, cooking, fishing), group helpers, collapsible quest tracker.
- 1.12.0: quest tracker redone, full quest log helper, items marked "to sell", 4:3 to 32:9 screen formats, zone levels on the map, reagent restock, "Train all", helpers for other classes (only tested outside the game).
- The zip only contains text files. Never any mail, nothing outside the game. Seen or sent: the "thank" emote when buffed (can be turned off), the pings and "Pull" countdown you send yourself, and since 1.8.0 your gathering spots shared with your guild (hidden addon channel: map, position, herb or vein, name; can be turned off).

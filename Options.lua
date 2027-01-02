-- ChillQuest - fenêtre d'options, aide, commandes /chill (ou /cq), choix de la langue, accueil à la connexion.
-- Les commandes marchent en français et en anglais, avec ou sans accents, en majuscules ou minuscules :
-- /chill flèche, /chill fleche et /chill arrow font la même chose.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, SetL, Print, safe, On, FmtDur, MakeButton = CQ.T, CQ.SetL, CQ.Print, CQ.safe, CQ.On, CQ.FmtDur, CQ.MakeButton
local DB
CQ.UseDB(function(db) DB = db end)

-- minuscules et sans accents : « Flèche » -> « fleche ». Sans string.lower : selon la langue du système,
-- il peut abîmer les lettres accentuées (UTF-8) ; on remplace d'abord les accents, puis A-Z seulement.
local FOLD = {
    ["à"] = "a", ["â"] = "a", ["ä"] = "a", ["ç"] = "c", ["é"] = "e", ["è"] = "e", ["ê"] = "e", ["ë"] = "e",
    ["î"] = "i", ["ï"] = "i", ["ô"] = "o", ["ö"] = "o", ["ù"] = "u", ["û"] = "u", ["ü"] = "u",
    ["À"] = "a", ["Â"] = "a", ["Ç"] = "c", ["É"] = "e", ["È"] = "e", ["Ê"] = "e", ["Ë"] = "e",
    ["Î"] = "i", ["Ï"] = "i", ["Ô"] = "o", ["Ù"] = "u", ["Û"] = "u", ["Ü"] = "u",
}
local function LowerAscii(c) return string.char(c:byte() + 32) end
local function Fold(s)
    s = s:gsub("\195[\128-\191]", FOLD)
    return (s:gsub("[A-Z]", LowerAscii))
end
CQ.Fold = Fold          -- (aussi pour la recherche dans les sacs)

------------------------------------------------------------------ aide
local function Help()
    local function line(fr, en) Print("  " .. T(fr, en)) end
    Print(T("Tout se fait aussi à la souris : roue dentée de l'horloge ou bouton de la minicarte (fenêtre d'options).",
            "Everything can also be done with the mouse: the clock's gear or the minimap button (options window)."))
    Print(T("commandes (/chill ou /cq) :", "commands (/chill or /cq):"))
    line("|cffffd100bilan|r [dernier]  - bilan de la session (en cours ou précédente)",
         "|cffffd100summary|r [last]  - session summary (current or previous)")
    line("|cffffd100rendre|r  - quêtes terminées à rendre", "|cffffd100turnin|r  - completed quests to turn in")
    line("|cffffd100partager|r / |cffffd100importer|r  - copier tes réglages / coller ceux d'un ami", "|cffffd100share|r / |cffffd100import|r  - copy your settings / paste a friend's")
    line("|cffffd100donner|r  - mage : donner eau et nourriture à ta cible", "|cffffd100give|r  - mage: give water and food to your target")
    line("|cffffd100courses|r [vider]  - liste de courses des métiers (ce qu'il manque)",
         "|cffffd100shopping|r [clear]  - professions shopping list (what's missing)")
    line("|cffffd100sorts|r  - sorts à apprendre chez ton maître (d'après ta dernière visite)",
         "|cffffd100spells|r  - spells to learn from your trainer (from your last visit)")
    line("|cffffd100sorts tous|r  - tous les sorts de ta classe vus chez les maîtres, par niveau",
         "|cffffd100spells all|r  - all your class spells seen at trainers, by level")
    line("|cffffd100sorts prochains|r  - prochains sorts et ce qu'ils coûteront (aussi : bouton sablier)",
         "|cffffd100spells next|r  - next spells and what they will cost (also: hourglass button)")
    line("|cffffd100portee|r  - (ennemi ciblé) ce que le jeu répond pour sa distance  |  |cffffd100portee cadre|r - affiche/cache le cadre",
         "|cffffd100range|r  - (targeted enemy) what the game answers about its distance  |  |cffffd100range frame|r - show/hide the frame")
    line("|cffffd100fleche|r  - flèche au sol sous ton personnage (on/off) ; |cffffd100fleche regler|r : boutons pour la caler ;"
         .. " |cffffd100fleche fixe|r / |cffffd100fleche sol|r : boussole en bas de l'écran, ou retour au sol",
         "|cffffd100arrow|r  - ground arrow under your character (on/off) ; |cffffd100arrow tune|r: buttons to fit it ;"
         .. " |cffffd100arrow fixed|r / |cffffd100arrow ground|r: compass at the bottom of the screen, or back to the ground")
    line("|cffffd100/chill|r (sans rien) ou |cffffd100options|r - fenêtre d'options",
         "|cffffd100/chill|r (alone) or |cffffd100options|r - options window")
    line("|cffffd100chaines|r - étapes de chaînes de tes quêtes", "|cffffd100chains|r - chain steps of your quests")
    line("|cffffd100horloge|r - affiche/cache l'horloge   |  |cffffd100taille|r 1.5  - taille de l'horloge",
         "|cffffd100clock|r - show/hide the clock   |  |cffffd100size|r 1.5  - clock size")
    line("|cffffd10012h|r / |cffffd10024h|r - format de l'heure", "|cffffd10012h|r / |cffffd10024h|r - time format")
    line("|cffffd100prochaine|r - affiche/cache le bouton prochaine quête", "|cffffd100next|r - show/hide the next quest button")
    line("|cffffd100recettes|r - affiche/cache l'origine des composants dans la fenêtre des métiers",
         "|cffffd100recipes|r - show/hide reagent sources in the professions window")
    line("|cffffd100lecture|r - mode lecture on/off   |  |cffffd100lecture|r 1.4 - taille du texte de quête",
         "|cffffd100reading|r - reading mode on/off   |  |cffffd100reading|r 1.4 - quest text size")
    line("|cffffd100mobs|r - mobs de quête en évidence on/off  |  |cffffd100mobs liste|r - ce que je cherche"
         .. "  |  |cffffd100mobs infobulle|r - ligne dans l'infobulle on/off"
         .. "  |  |cffffd100mobs plaques|r [non] - plaques de nom de tous les ennemis  |  |cffffd100mobs rappel|r on/off",
         "|cffffd100mobs|r - highlight quest mobs on/off  |  |cffffd100mobs list|r - what I look for"
         .. "  |  |cffffd100mobs tooltip|r - tooltip line on/off"
         .. "  |  |cffffd100mobs plates|r [off] - nameplates of all enemies  |  |cffffd100mobs reminder|r on/off")
    line("|cffffd100talents|r - guide de talents : prochain point à placer  |  |cffffd100talents liste|r, "
         .. "|cffffd100talents choisir|r N - les builds de ta classe  |  |cffffd100talents off|r / |cffffd100on|r",
         "|cffffd100talents|r - talent guide: next point to place  |  |cffffd100talents list|r, "
         .. "|cffffd100talents choose|r N - your class builds  |  |cffffd100talents off|r / |cffffd100on|r")
    line("|cffffd100talents importer|r - colle un lien du calculateur Icy Veins : importé et suivi (ou |cffffd100/chill|r <lien>)  |  "
         .. "|cffffd100talents enregistrer|r [nom] - l'arbre de ce personnage, pour tes autres  |  "
         .. "|cffffd100talents suppr|r N  |  |cffffd100talents export|r - ton arbre, à copier",
         "|cffffd100talents import|r - paste an Icy Veins calculator link: imported and followed (or |cffffd100/chill|r <link>)  |  "
         .. "|cffffd100talents save|r [name] - this character's tree, for your others  |  "
         .. "|cffffd100talents del|r N  |  |cffffd100talents export|r - your tree, to copy")
    line("|cffffd100route|r - feuille de route (rappels, zones, build, macros)  |  |cffffd100route rappels|r, "
         .. "|cffffd100route zones|r - dans le tchat  |  |cffffd100route macros|r  |  |cffffd100route off|r / |cffffd100on|r - rappels à chaque niveau",
         "|cffffd100route|r - route window (reminders, zones, build, macros)  |  |cffffd100route reminders|r, "
         .. "|cffffd100route zones|r - in the chat  |  |cffffd100route macros|r  |  |cffffd100route off|r / |cffffd100on|r - reminders on level up")
    line("|cffffd100marques|r - barre des marques on/off (clic : sur la cible, clic droit : au sol)  |  |cffffd100marques|r "
         .. "horizontal / vertical / inverser / taille 1.2 / fond 0.3 / reset",
         "|cffffd100marks|r - mark bar on/off (click: on the target, right-click: on the ground)  |  |cffffd100marks|r "
         .. "horizontal / vertical / invert / size 1.2 / background 0.3 / reset")
    line("|cffffd100ping|r - pings à la souris (Alt + clic ; maintenu : la roue)  |  |cffffd100ping|r on / off / barres / "
         .. "alt gauche / ctrl droit / aucun 4 / reset",
         "|cffffd100ping|r - mouse pings (Alt + click; hold: the wheel)  |  |cffffd100ping|r on / off / bars / "
         .. "alt left / ctrl right / none 4 / reset")
    line("|cffffd100marchand|r - réparer tout seul / vendre les gris : où on en est  |  |cffffd100marchand|r "
         .. "reparer / gris - marche ou arrêt  |  |cffffd100tchat|r (ou /tc) - cacher / montrer le tchat",
         "|cffffd100merchant|r - auto repair / sell greys: current state  |  |cffffd100merchant|r "
         .. "repair / grey - on or off  |  |cffffd100chat|r (or /tc) - hide / show the chat")
    line("|cffffd100marchand equipement|r - proposer l'équipement inutile marche/arrêt  |  |cffffd100marchand garder|r - oublier les objets gardés",
         "|cffffd100merchant gear|r - offer useless gear on/off  |  |cffffd100merchant keep|r - forget the kept items")
    line("|cffffd100sacs|r - ouvrir / fermer les sacs (une seule fenêtre)  |  |cffffd100sacs|r on / off / colonnes 12 / "
         .. "taille 1.1 / reset  |  |cffffd100modules|r - allumer / éteindre chaque partie de l'addon",
         "|cffffd100bags|r - open / close the bags (a single window)  |  |cffffd100bags|r on / off / columns 12 / "
         .. "size 1.1 / reset  |  |cffffd100modules|r - turn each part of the addon on / off")
    line("|cffffd100courrier|r - bouton « Tout prendre » on/off  |  |cffffd100rares|r - alerte monstre rare on/off "
         .. "(|cffffd100rares son|r)  |  |cffffd100buffs|r - rappel de buffs on/off (|cffffd100buffs reset|r : sa place)",
         "|cffffd100mail|r - « Take all » button on/off  |  |cffffd100rares|r - rare monster alert on/off "
         .. "(|cffffd100rares sound|r)  |  |cffffd100buffs|r - buff reminder on/off (|cffffd100buffs reset|r: its place)")
    line("|cffffd100barres|r - sorts à corriger sur tes barres  |  |cffffd100barres maj|r - mettre les rangs à jour  |  "
         .. "|cffffd100barres vu|r - oublier les nouveaux sorts",
         "|cffffd100bars|r - spells to fix on your bars  |  |cffffd100bars fix|r - update the ranks  |  "
         .. "|cffffd100bars seen|r - forget the new spells")
    line("|cffffd100abandon|r - abandonner les quêtes grises (avec confirmation)  |  |cffffd100abandon liste|r  |  "
         .. "|cffffd100abandon garder|r N - la mettre de côté  |  |cffffd100macros|r - les macros de ta classe "
         .. "(|cffffd100macros tout|r : toutes créées d'un coup)",
         "|cffffd100abandon|r - abandon the grey quests (asks first)  |  |cffffd100abandon list|r  |  "
         .. "|cffffd100abandon keep|r N - set it aside  |  |cffffd100macros|r - your class macros "
         .. "(|cffffd100macros all|r: all created at once)")
    line("|cffffd100merci|r - remercier les joueurs qui te buffent on/off (|cffffd100merci groupe|r : aussi en groupe)  |  "
         .. "|cffffd100peche|r - pêche au double-clic droit on/off (|cffffd100peche son|r : bouchon plus fort)",
         "|cffffd100thanks|r - thank players who buff you on/off (|cffffd100thanks group|r: also in a group)  |  "
         .. "|cffffd100fishing|r - right double-click fishing on/off (|cffffd100fishing sound|r: louder bobber)")
    line("|cffffd100erreurs|r - les erreurs Lua de tous les addons (bouton « Tout copier » : le relevé à coller)  |  "
         .. "|cffffd100erreurs toutes|r  |  |cffffd100erreurs effacer|r  |  |cffffd100erreurs off|r / |cffffd100on|r",
         "|cffffd100errors|r - every addon's Lua errors (« Copy all » button: the report to paste)  |  "
         .. "|cffffd100errors all|r  |  |cffffd100errors clear|r  |  |cffffd100errors off|r / |cffffd100on|r")
    line("|cffffd100alertes|r - usure, sacs pleins, munitions et réactifs, photo au niveau gagné "
         .. "(|cffffd100alertes usure|r / |cffffd100sacs|r / |cffffd100reactifs|r / |cffffd100photo|r : on/off)",
         "|cffffd100alerts|r - gear wear, full bags, ammo and reagents, level-up screenshot "
         .. "(|cffffd100alerts durability|r / |cffffd100bags|r / |cffffd100reagents|r / |cffffd100screenshot|r: on/off)")
    line("|cffffd100quete|r - détail de la quête affichée (quoi faire, objectifs, chaîne)",
         "|cffffd100quest|r - details of the shown quest (what to do, objectives, chain)")
    line("|cffffd100idee|r [texte] - note une suggestion (ou bouton Idée de l'horloge)  |  |cffffd100idees|r - la liste  |  |cffffd100idee suppr|r N",
         "|cffffd100idea|r [text] - note a suggestion (or the clock's Idea button)  |  |cffffd100ideas|r - the list  |  |cffffd100idea del|r N")
    line("|cffffd100copier|r [question] - copie le texte de la quête (ou celle du PNJ), pour le coller ailleurs",
         "|cffffd100copy|r [question] - copy the quest text (or the NPC's), to paste it elsewhere")
    line("|cffffd100auto|r - parcours TomTom pour toute quête suivie (tracker Blizzard, Questie...) on/off",
         "|cffffd100auto|r - TomTom route for any tracked quest (Blizzard tracker, Questie...) on/off")
    line("|cffffd100rappel|r - rappel des quêtes à rendre on/off   |  |cffffd100son|r - son on/off",
         "|cffffd100reminder|r - turn-in reminder on/off   |  |cffffd100sound|r - sound on/off")
    line("|cffffd100verrou|r - bloque/débloque le déplacement   |  |cffffd100reset|r - positions par défaut",
         "|cffffd100lock|r - lock/unlock moving   |  |cffffd100reset|r - default positions")
    line("|cffffd100langue|r fr / en / de / es / it / pt / ru / auto - langue de l'addon (auto : celle du jeu)",
         "|cffffd100language|r fr / en / de / es / it / pt / ru / auto - addon language (auto: same as the game)")
end

local function OnOff(v)
    return v and ("|cff55ff55" .. T("activé", "on") .. "|r") or ("|cffff5555" .. T("désactivé", "off") .. "|r")
end

-- remet à leur place d'origine tous les cadres déplaçables (horloge, prochaine quête, portée, corps,
-- panneau des composants)
local function ResetPositions()
    local d = CQ.defaults
    for _, k in ipairs({ "clock", "nextq", "range", "corpseUi", "marks", "bags", "buffs" }) do
        DB[k].point, DB[k].x, DB[k].y = d[k].point, d[k].x, d[k].y
    end
    DB.recipes.pos = nil
    CQ.ResetMovables()
    CQ.ApplyMarks()
    CQ.PlaceBuffs()
    CQ.ApplyBags()
    CQ.ApplyClock()
    CQ.ApplyNext()
    CQ.ApplyRange()
    CQ.ApplyCorpsePos()
    safe("recettes", CQ.RenderRecipePanel)
    Print(T("Positions remises par défaut.", "Positions reset to default."))
end

------------------------------------------------------------------ les parties de l'addon (onglet « Tout »)
-- Une ligne par partie de l'addon : id, nom, explication (bulle d'aide), lire l'état, le changer.
-- Les onglets reprennent les mêmes lignes (même nom partout) ; l'onglet « Tout d'un coup d'œil » les montre toutes.
local ApplyMinimapButton      -- (plus bas : le bouton de la minicarte)

local MODULES = {
    { "Horloge et boutons", "Clock and buttons", "L'horloge, le temps de jeu, les boutons dessous.",
      "The clock, time played, the buttons below it.",
      function() return DB.clock.shown end, function(v) DB.clock.shown = v; CQ.ApplyClock() end, id = "clock" },
    { "Bouton prochaine quête", "Next quest button", "Le bouton qui montre la quête à faire ensuite.",
      "The button showing the quest to do next.",
      function() return DB.nextq.shown end, function(v) DB.nextq.shown = v; CQ.ApplyNext() end, id = "nextq" },
    { "Rappel des quêtes à rendre", "Turn-in reminder", "Un message quand une quête est finie.",
      "A message when a quest is complete.",
      function() return DB.remind end, function(v) DB.remind = v end, id = "remind" },
    { "Chaînes de quêtes", "Quest chains", "L'étape de la chaîne à chaque quête (ex. : étape 2 sur 5).",
      "The chain step of each quest (e.g. step 2 of 5).",
      function() return DB.chains end, function(v) DB.chains = v end, id = "chains" },
    { "Mode lecture", "Reading mode", "Texte des quêtes plus grand.", "Bigger quest text.",
      function() return DB.read.enabled end, function(v) DB.read.enabled = v end, id = "read" },
    { "Parcours TomTom auto", "Automatic TomTom route",
      "La flèche de l'addon TomTom montre tout seul le chemin de la quête suivie.",
      "The TomTom addon's arrow shows the way to the tracked quest by itself.",
      function() return DB.auto end, function(v) DB.auto = v end, id = "auto" },
    { "Flèche vers le corps", "Corpse arrow", "À ta mort, une flèche vers ton corps.", "When you die, an arrow to your body.",
      function() return DB.corpse ~= false end, function(v) DB.corpse = v end, id = "corpse" },
    { "Flèche au sol / boussole", "Ground arrow / compass",
      "La flèche TomTom posée sous ton personnage (ou fixe en bas de l'écran).",
      "The TomTom arrow under your character (or fixed at the bottom of the screen).",
      function() return DB.arrowFeet.on end, function(v) if v ~= DB.arrowFeet.on then CQ.GroundCommand("") end end,
      id = "ground" },
    { "Portée de l'ennemi", "Enemy range", "Un petit cadre avec la distance de ta cible.",
      "A small frame with your target's distance.",
      function() return DB.range.shown end, function(v) DB.range.shown = v; CQ.UpdateRange() end, id = "range" },
    { "Mobs de quête en évidence", "Quest mobs highlighted", "Un cadre sur les monstres de tes quêtes.",
      "A frame on the monsters of your quests.",
      function() return DB.mobs.on end, function(v) DB.mobs.on = v; CQ.RefreshMobs() end, id = "mobs" },
    { "Composants des métiers", "Profession reagents", "D'où viennent les composants (fenêtre des métiers).",
      "Where reagents come from (professions window).",
      function() return DB.recipes.shown end, function(v) DB.recipes.shown = v; safe("recettes", CQ.RenderRecipePanel) end,
      id = "recipes" },
    { "Guide de talents", "Talent guide", "Le prochain point de talent à placer brille dans l'arbre.",
      "The next talent point to place glows in the tree.",
      function() return DB.talents.on end, function(v) DB.talents.on = v; CQ.RefreshTalentGlow() end, id = "talents" },
    { "Feuille de route : rappels", "Route: reminders", "À chaque niveau, un rappel de quoi faire et des zones conseillées.",
      "On each level up, a reminder of what to do and the advised zones.",
      function() return DB.route.remind end, function(v) DB.route.remind = v end, id = "route" },
    { "Barre des marques", "Mark bar", "Tête de mort, lune, carré... sur la cible ou au sol.",
      "Skull, moon, square... on the target or the ground.",
      function() return DB.marks.shown end, function(v) DB.marks.shown = v; CQ.ApplyMarks() end, id = "marks" },
    { "Pings à la souris", "Mouse pings", "Alt + clic pour montrer un endroit à ton groupe.",
      "Alt + click to show a spot to your group.",
      function() return DB.ping.on end, function(v) DB.ping.on = v; CQ.ApplyPings() end, id = "pings" },
    { "Marchand : réparer", "Merchant: repair", "Répare tout seul avec ton argent chez un marchand.",
      "Repairs by itself with your money at a merchant.",
      function() return DB.merchant.repair end, function(v) DB.merchant.repair = v end, id = "repair" },
    { "Marchand : vendre les gris", "Merchant: sell greys", "Vend tout seul les objets gris chez un marchand.",
      "Sells grey items by itself at a merchant.",
      function() return DB.merchant.sellJunk end, function(v) DB.merchant.sellJunk = v end, id = "junk" },
    { "Marchand : équipement inutile", "Merchant: useless gear", "Chez un marchand, une liste des armes et armures liées qui ne te servent plus (ta classe ne peut pas les porter, ou plus faibles que ce que tu portes) : rien n'est vendu sans ton clic. Jamais de bleu ni de violet.",
      "At a merchant, a list of bound weapons and armor you no longer need (your class can't use them, or weaker than what you wear): nothing is sold without your click. Never blue or purple.",
      function() return DB.merchant.sellGear end, function(v) DB.merchant.sellGear = v end, id = "gear" },
    { "Sacs dans une seule fenêtre", "Bags in one window", "Tous tes sacs ensemble : recherche, tri, places libres, argent.",
      "All your bags together: search, sort, free slots, money.",
      function() return DB.bags.on end, function(v) DB.bags.on = v; CQ.ApplyBags() end, id = "bags" },
    { "Courrier : tout prendre", "Mail: take all", "Un bouton à la boîte aux lettres : argent et objets d'un clic.",
      "A mailbox button: money and items in one click.",
      function() return DB.mail.on end, function(v) DB.mail.on = v end, id = "mail" },
    { "Alerte monstre rare", "Rare monster alert", "Message et son quand un rare apparaît près de toi.",
      "A message and a sound when a rare appears near you.",
      function() return DB.rares.on end, function(v) DB.rares.on = v end, id = "rares" },
    { "Buff qui va finir", "Buff running out", "Un message et un petit son quand un de tes buffs (même donné par un autre) va bientôt se terminer.",
      "A message and a small sound when one of your buffs (even one given by someone else) is about to end.",
      function() return DB.buffs.expire end, function(v) DB.buffs.expire = v; CQ.CheckExpiringBuffs() end, id = "buffexpire" },
    { "Rappel de buffs", "Buff reminder", "Hors combat, une icône à cliquer quand un buff de ta classe manque.",
      "Out of combat, an icon to click when one of your class buffs is missing.",
      function() return DB.buffs.on end, function(v) DB.buffs.on = v; CQ.UpdateBuffs() end, id = "buffs" },
    { "Dissipation du groupe", "Group dispel", "Un carré par membre du groupe, qui s'allume quand tu peux retirer son debuff : un clic lance le bon sort. Se déplace avec l'ancre au coin.",
      "One square per group member, lit when you can remove their debuff: a click casts the right spell. Move it with the corner anchor.",
      function() return DB.decurse.on end, function(v) DB.decurse.on = v; CQ.UpdateDecurse() end, id = "decurse" },
    { "Barres d'action ChillQuest", "ChillQuest action bars", "Remplace les barres du jeu : jusqu'à 10 barres à placer où tu veux, en ligne, colonne ou grille, rondes ou carrées. Effet complet après /reload.",
      "Replaces the game's bars: up to 10 bars placed where you want, in a row, column or grid, round or square. Fully applied after /reload.",
      function() return DB.actionbars.on end, function(v) DB.actionbars.on = v; CQ.UpdateBars() end, id = "actionbars" },
    { "Tiroir de la minicarte", "Minimap drawer", "Les boutons des addons autour de la minicarte sont rangés dans un tiroir, ouvert d'un clic sur le petit sac.",
      "Addon buttons around the minimap are put away in a drawer, opened by clicking the small bag.",
      function() return DB.minibag.on end, function(v) DB.minibag.on = v; CQ.UpdateMinibag() end, id = "minibag" },
    { "Fenêtres déplaçables", "Movable windows", "Glisser une fenêtre du jeu (personnage, sorts, quêtes...) la déplace. Ctrl + molette : sa taille. Maj + clic droit : sa place d'origine.",
      "Drag a game window (character, spells, quests...) to move it. Ctrl + wheel: its size. Shift + right-click: its original place.",
      function() return DB.move.on end, function(v) DB.move.on = v; CQ.UpdateMove() end, id = "move" },
    { "Alt + clic sur un objet", "Alt + click on an item", "Alt + survol d'un objet des sacs, puis clic : désenchanter (enchanteur), crocheter un coffre (voleur), nourrir le familier (chasseur).",
      "Alt + hover an item in your bags, then click: disenchant (enchanter), pick a lockbox (rogue), feed your pet (hunter).",
      function() return DB.salvage.on end, function(v) DB.salvage.on = v end, id = "salvage" },
    { "Score des objets", "Item score", "Dans l'infobulle d'une arme ou armure : son score pour ta spécialisation, et de combien elle est meilleure ou moins bonne que ce que tu portes.",
      "In a weapon or armor tooltip: its score for your specialization, and how much better or worse it is than what you wear.",
      function() return DB.score.on end, function(v) DB.score.on = v end, id = "score" },
    { "Entrées des donjons", "Dungeon entrances", "Sur la carte du monde, une icône à l'entrée de chaque donjon (positions de Questie). Clic : la flèche vers l'entrée.",
      "On the world map, an icon at each dungeon entrance (Questie's positions). Click: the arrow to the entrance.",
      function() return DB.mappins.on end, function(v) DB.mappins.on = v; CQ.RefreshMapPins() end, id = "mappins" },
    { "Butin rapide", "Fast loot", "Le butin est pris d'un coup dès l'ouverture, et une petite liste montre ce qui a été ramassé (ancre au coin).",
      "Loot is taken at once when it opens, and a small list shows what was picked up (corner anchor).",
      function() return DB.loot.on end, function(v) DB.loot.on = v end, id = "loot" },
    { "Bonheur du familier", "Pet happiness", "Chasseur : au survol de l'humeur du familier, son état et la nourriture qu'il accepte ; un clic le nourrit. Message s'il devient mécontent.",
      "Hunter: hover the pet's mood to see its state and the food it accepts; a click feeds it. A message if it becomes unhappy.",
      function() return DB.pet.on end, function(v) DB.pet.on = v; CQ.UpdatePet() end, id = "pet" },
    { "Objets de quête (infobulle)", "Quest items (tooltip)", "Au survol d'un objet de quête des sacs : le titre de sa quête, en cours, prête à rendre ou déjà faite.",
      "Hovering a quest item in your bags: its quest title, in progress, ready to turn in or already done.",
      function() return DB.questtip.on end, function(v) DB.questtip.on = v end, id = "questtip" },
    { "Sors de là !", "Get out!", "Une alarme et un bord d'écran rouge quand tu perds beaucoup de vie très vite sans bouger (feu, poison au sol...). Version simple de GTFO.",
      "An alarm and a red screen edge when you lose a lot of health very fast while standing still (fire, poison on the ground...). Simple version of GTFO.",
      function() return DB.danger.on end, function(v) DB.danger.on = v end, id = "danger" },
    { "Plaques de nom", "Nameplates", "Les plaques au-dessus des monstres plus lisibles : barre lisse, couleur de menace, pourcentage de vie, cible entourée de blanc. Version simple de Plater.",
      "Clearer plates above monsters: smooth bar, threat colour, health percent, target outlined in white. Simple version of Plater.",
      function() return DB.plates.on end, function(v) DB.plates.on = v; CQ.UpdatePlates() end, id = "plates" },
    { "Sert à fabriquer", "Used to craft", "Dans l'infobulle d'un composant, les recettes qui l'utilisent. ChillQuest les apprend quand tu ouvres une fenêtre de métier (pour chacun de tes personnages).",
      "In a reagent's tooltip, the recipes that use it. ChillQuest learns them when you open a profession window (for each of your characters).",
      function() return DB.usedin.on end, function(v) DB.usedin.on = v end, id = "usedin" },
    { "Barre des consommables", "Consumables bar", "Une petite barre avec la meilleure nourriture, boisson, potion et bandage de tes sacs : un clic l'utilise. Se déplace avec l'ancre au coin.",
      "A small bar with the best food, drink, potion and bandage in your bags: one click uses it. Move it with the corner anchor.",
      function() return DB.cons.on end, function(v) DB.cons.on = v; CQ.UpdateConsBar() end, id = "cons" },
    { "Suivi des quêtes", "Quest tracker", "Les quêtes du journal par zone (la tienne en premier), triées par niveau, avec objectifs et bouton d'objet. Se déplace avec l'ancre au coin.",
      "Your log's quests by zone (yours first), sorted by level, with objectives and item button. Move it with the corner anchor.",
      function() return DB.tracker.on end, function(v) DB.tracker.on = v; CQ.UpdateTracker() end, id = "tracker" },
    { "Quêtes de groupe dans le tchat", "Group quests in chat", "Quand quelqu'un parle dans le tchat d'une quête de groupe de ton journal, un message avec son nom cliquable.",
      "When someone in chat mentions a group quest from your log, a message with their clickable name.",
      function() return DB.groupwatch.on end, function(v) DB.groupwatch.on = v end, id = "groupwatch" },
    { "Barres d'action à jour", "Action bars up to date", "Signale les sorts d'un rang trop bas et les nouveaux sorts absents des barres.",
      "Points out spells at too low a rank and new spells missing from your bars.",
      function() return DB.bars.on end, function(v) DB.bars.on = v; if CQ.RefreshBarsBtn then CQ.RefreshBarsBtn() end end,
      id = "bars" },
    { "Merci pour les buffs", "Thanks for buffs", "Un joueur te donne un buff : ton personnage le remercie (/merci).",
      "A player gives you a buff: your character thanks them (/thank).",
      function() return DB.thanks.on end, function(v) DB.thanks.on = v end, id = "thanks" },
    { "Pêche au double-clic", "Double-click fishing", "Canne en main : double-clic droit pour lancer et ramener.",
      "Pole in hand: right double-click to cast and reel in.",
      function() return DB.fishing.on end, function(v) DB.fishing.on = v end, id = "fishing" },
    { "Alerte d'usure", "Wear alert", "Prévient quand ton équipement est presque cassé.",
      "Warns when your gear is almost broken.",
      function() return DB.alerts.durability end, function(v) DB.alerts.durability = v end, id = "durability" },
    { "Alerte sacs pleins", "Full bags alert", "Prévient quand il reste 2 places ou moins dans tes sacs.",
      "Warns when 2 slots or fewer are left in your bags.",
      function() return DB.alerts.bags end, function(v) DB.alerts.bags = v end, id = "bagsfull" },
    { "Munitions et réactifs", "Ammo and reagents", "Prévient quand il te reste peu de flèches, fragments, poudres...",
      "Warns when you're low on arrows, shards, powders...",
      function() return DB.alerts.reagents end, function(v) DB.alerts.reagents = v end, id = "reagents" },
    { "Provisions du mage", "Mage supplies", "Mage : prévient quand l'eau ou la nourriture invoquée descend sous 10, quand il manque une gemme de mana, et en quittant une ville si tu es à court.",
      "Mage: warns when conjured water or food drops below 10, when a mana gem is missing, and when leaving a town if you're short.",
      function() return DB.alerts.mage end, function(v) DB.alerts.mage = v end, id = "mage" },
    { "Rappel de détection", "Tracking reminder", "Si tu connais une détection (plantes, minerais, trésors, pistage) et qu'aucune n'est allumée, une icône la rallume d'un clic. Le jeu l'éteint à chaque mort.",
      "If you know a tracking spell (herbs, minerals, treasure, beasts...) and none is on, an icon turns it back on in one click. The game turns it off every time you die.",
      function() return DB.buffs.tracking end, function(v) DB.buffs.tracking = v if CQ.UpdateBuffs then CQ.UpdateBuffs() end end, id = "tracking" },
    { "Vie et mana critiques", "Critical health and mana", "Un voyant clignote à côté de ton portrait, comme dans une voiture : potion rouge = vie basse, potion bleue = mana basse. Se déplace avec l'ancre au coin.",
      "A warning light flashes next to your portrait, like in a car: red potion = low health, blue potion = low mana. Move it with the corner anchor.",
      function() return DB.alerts.low end, function(v) DB.alerts.low = v if CQ.CheckLow then CQ.CheckLow() end end, id = "low" },
    { "Alerte de debuffs", "Debuff alert", "Prévient quand un poison, une maladie, une malédiction ou un effet magique t'atteint, et dit si ta classe peut le retirer.",
      "Warns when a poison, disease, curse or magic effect hits you, and says if your class can remove it.",
      function() return DB.alerts.debuffs end, function(v) DB.alerts.debuffs = v end, id = "debuffs" },
    { "Photo au niveau gagné", "Level-up screenshot", "Une capture d'écran à chaque niveau, en souvenir.",
      "A screenshot on every level up, as a keepsake.",
      function() return DB.alerts.shot end, function(v) DB.alerts.shot = v end, id = "shot" },
    { "XP par heure (horloge)", "XP per hour (clock)", "Ton rythme d'XP et le temps avant le prochain niveau, sous l'horloge.",
      "Your XP pace and the time left to the next level, under the clock.",
      function() return DB.clock.xph end, function(v) DB.clock.xph = v end, id = "xph" },
    { "Pierre de foyer (horloge)", "Hearthstone (clock)", "Sous l'horloge : l'auberge où te ramène ta pierre de foyer, et dans combien de temps elle est prête.",
      "Under the clock: the inn your hearthstone takes you to, and how long until it's ready.",
      function() return DB.clock.hearth end, function(v) DB.clock.hearth = v end, id = "hearth" },
    { "Prix de vente (infobulle)", "Vendor price (tooltip)", "Au survol d'un objet : ce que le marchand en donne, pour toute la pile. Si Auctionator est chargé, il le montre déjà.",
      "Hovering an item: what the vendor pays for it, for the whole stack. If Auctionator is loaded, it already shows it.",
      function() return DB.sellprice.on end, function(v) DB.sellprice.on = v end, id = "sellprice" },
    { "Prix de l'hôtel des ventes", "Auction house prices", "ChillQuest retient les prix vus à l'hôtel des ventes et les montre dans l'infobulle. La liste de courses s'ouvre à côté de l'hôtel des ventes, avec un bouton HV par composant et le coût estimé.",
      "ChillQuest remembers the prices seen at the auction house and shows them in the tooltip. The shopping list opens next to the auction house, with an AH button per reagent and the estimated cost.",
      function() return DB.ah.on end, function(v) DB.ah.on = v end, id = "ah" },
    { "Objets de tes personnages", "Your characters' items", "Au survol d'un objet : qui d'autre parmi tes personnages en a, dans ses sacs ou sa banque. Chaque personnage est noté à sa connexion, sa banque à chaque visite.",
      "Hovering an item: which of your other characters has it, in bags or bank. Each character is recorded when it logs in, its bank on each visit.",
      function() return DB.alts.on end, function(v) DB.alts.on = v; if v and CQ.AltsSave then CQ.AltsSave() end end, id = "alts" },
    { "Portails du mage", "Mage portals", "Mage : un bouton qui ouvre la liste de tes téléportations et portails ; un clic lance le sort. Les runes qu'il te reste sont écrites dessous. Glisser pour le déplacer.",
      "Mage: a button that opens the list of your teleports and portals; one click casts it. Your remaining runes are written below. Drag to move it.",
      function() return DB.ports.on end, function(v) DB.ports.on = v; CQ.UpdatePorts() end, id = "ports" },
    { "Réputation", "Reputation", "À chaque gain de réputation, une barre à l'écran : la faction, le gain, ton rang et où tu en es. Elle disparaît une minute après. Se déplace avec l'ancre au coin.",
      "On every reputation gain, a bar on screen: the faction, the gain, your standing and your progress. It fades a minute later. Move it with the corner anchor.",
      function() return DB.rep.on end, function(v) DB.rep.on = v end, id = "rep" },
    { "Portraits ChillQuest", "ChillQuest portraits", "Remplace les portraits du joueur et de la cible : barre de vie en couleur, pourcentage, mana, Élite / Rare, bord rouge en combat. Se déplace avec l'ancre au coin.",
      "Replaces the player and target portraits: coloured health bar, percent, mana, Elite / Rare, red edge in combat. Move it with the corner anchor.",
      function() return DB.frames.on end, function(v) DB.frames.on = v; CQ.UpdateUnitFrames() end, id = "frames" },
    { "Sorts du maître de classe", "Class trainer spells", "Sous l'horloge : le livre (sorts à apprendre maintenant) et la montre (prochain lot et son prix) ; un message quand tu as assez d'argent.",
      "Under the clock: the book (spells to learn now) and the watch (next batch and its price); a message when you have enough money.",
      function() return DB.trainerUi.on end, function(v) DB.trainerUi.on = v; if CQ.RefreshTrainerButtons then CQ.RefreshTrainerButtons() end end,
      id = "trainer" },
    { "Attrape-erreurs Lua", "Lua error catcher", "Garde les erreurs de tous les addons, à lire et copier (/chill erreurs).",
      "Keeps every addon's errors, to read and copy (/chill errors).",
      function() return DB.bugs.on end, function(v) DB.bugs.on = v end, id = "bugs" },
    { "Bouton de la minicarte", "Minimap button", "Ouvre ces options d'un clic, même l'horloge cachée.",
      "Opens these options in one click, even with the clock hidden.",
      function() return DB.minimap.shown end, function(v) DB.minimap.shown = v; ApplyMinimapButton() end, id = "minimap" },
    { "Mage : donner eau et nourriture", "Mage: give water and food",
      "Un bouton quand tu cibles un joueur ami : un clic ouvre l'échange avec un tas d'eau et de nourriture du bon niveau.",
      "A button when you target a friendly player: one click opens a trade with a stack of water and food of the right level.",
      function() return DB.give.on end, function(v) DB.give.on = v; CQ.UpdateMageGive() end, id = "give" },
    { "Règle des 5 secondes", "Five-second rule",
      "Classes à mana : après un sort qui coûte de la mana, une petite barre compte les 5 secondes pendant lesquelles ta mana ne remonte presque pas. Se déplace avec l'ancre au coin.",
      "Mana classes: after a spell that costs mana, a small bar counts the 5 seconds during which your mana barely comes back. Move it with the corner anchor.",
      function() return DB.fsr.on end, function(v) DB.fsr.on = v; if not v then CQ.FiveSecondBar:Hide() end end, id = "fsr" },
    { "Désenchantement (infobulle)", "Disenchanting (tooltip)",
      "Au survol d'une arme ou d'une armure verte, bleue ou violette : ce que le désenchantement donnerait (poussière, essence, éclat), et sa valeur à l'hôtel des ventes si ChillQuest en connaît les prix.",
      "Hovering a green, blue or purple weapon or armor: what disenchanting would give (dust, essence, shard), and its auction house value if ChillQuest knows the prices.",
      function() return DB.detip.on end, function(v) DB.detip.on = v end, id = "detip" },
    { "Profit des métiers", "Crafting profit",
      "Dans le panneau des composants : ce que coûtent les composants à l'hôtel des ventes, ce que vaut l'objet fabriqué, et le gain ou la perte. Il faut d'abord regarder les prix à l'hôtel des ventes.",
      "In the reagents panel: what the reagents cost at the auction house, what the crafted item is worth, and the profit or loss. Look at the auction house prices first.",
      function() return DB.ah.profit ~= false end, function(v) DB.ah.profit = v; safe("recettes", CQ.RenderRecipePanel) end, id = "profit" },
    { "Enchères dépassées", "Undercut auctions", "Te prévient quand quelqu'un vend moins cher que toi. Ouvre tes enchères, puis cherche l'objet.",
      "Tells you when someone sells cheaper than you. Open your auctions, then search for the item.",
      function() return DB.ah.under ~= false end, function(v) DB.ah.under = v end, id = "under" },
    { "Caractéristiques (horloge)", "Stats (clock)",
      "Au survol de l'horloge : tes chances de critique et de toucher, ta puissance d'attaque ou des sorts, esquive, parade, blocage, armure, mana par seconde.",
      "Hovering the clock: your crit and hit chances, your attack or spell power, dodge, parry, block, armor, mana per second.",
      function() return DB.stats.on end, function(v) DB.stats.on = v end, id = "stats" },
    { "Compte à rebours (Pull)", "Countdown (Pull)",
      "En groupe, un petit bouton « Pull » : un clic lance 10 secondes de décompte pour tout le groupe avant d'attaquer, clic droit l'annule. Glisser pour le déplacer.",
      "In a group, a small « Pull » button: one click starts a 10-second countdown for the whole group before attacking, right-click cancels it. Drag to move it.",
      function() return DB.pull.on end, function(v) DB.pull.on = v; CQ.UpdatePull() end, id = "pull" },
    { "Équipement des autres joueurs", "Other players' gear",
      "Au survol d'un joueur proche : le niveau moyen de son équipement, et le tien pour comparer. Pratique pour un groupe de donjon.",
      "Hovering a nearby player: the average level of their gear, and yours to compare. Handy for a dungeon group.",
      function() return DB.inspect.on end, function(v) DB.inspect.on = v end, id = "inspect" },
    { "Barres du jeu qui s'effacent", "Game bars fade out",
      "Les barres d'action du jeu deviennent transparentes hors combat, et reviennent en combat, au survol de la souris ou avec un sort à poser. Les touches marchent toujours. (Les barres ChillQuest ont leur propre réglage.)",
      "The game's action bars become transparent out of combat, and come back in combat, on mouse hover or with a spell to place. Keys still work. (ChillQuest bars have their own setting.)",
      function() return DB.fadebars.on end, function(v) DB.fadebars.on = v; CQ.UpdateFadeBars() end, id = "fadebars" },
    { "Fête du Voile d'hiver", "Feast of Winter Veil",
      "Pendant la fête (15 décembre - 2 janvier) : un message à la connexion et une fenêtre avec les quêtes de la fête, faites ou à faire ; un clic met la flèche sur leur donneur. Il faut la base QuestieDB.",
      "During the festival (December 15 - January 2): a message at login and a window with the festival quests, done or to do; a click puts the arrow on their giver. Needs the QuestieDB database.",
      function() return DB.winterveil.on end, function(v) DB.winterveil.on = v end, id = "winterveil" },
    { "Quêtes des donjons", "Dungeon quests",
      "Une fenêtre avec les quêtes de chaque donjon : à prendre (et où), dans ton journal, déjà faites. Clic droit sur l'entrée d'un donjon (carte du monde) : ses quêtes. Il faut la base QuestieDB.",
      "A window with each dungeon's quests: to pick up (and where), in your log, already done. Right-click a dungeon entrance (world map): its quests. Needs the QuestieDB database.",
      function() return DB.dungeonq.on end, function(v) DB.dungeonq.on = v end, id = "dungeonq" },
    { "Plantes et filons récoltés", "Gathered herbs and veins",
      "Chaque plante cueillie et chaque filon miné est noté, puis montré sur la carte du monde et la minicarte. Clic sur un point : la flèche ; clic droit : l'oublier.",
      "Every herb picked and every vein mined is recorded, then shown on the world map and the minimap. Click a point: the arrow; right-click: forget it.",
      function() return DB.gather.on end, function(v) DB.gather.on = v; CQ.GatherRefresh() end, id = "gather" },
    { "Limite des donjons", "Dungeon limit",
      "Le jeu n'accepte que 5 donjons par heure : ChillQuest compte tes entrées, prévient quand tu approches de la limite et quand une place se libère, et fait le bilan de chaque passage (durée, or, XP).",
      "The game only allows 5 dungeons per hour: ChillQuest counts your entries, warns when you get close to the limit and when a slot frees up, and sums up each run (time, gold, XP).",
      function() return DB.inst.on end, function(v) DB.inst.on = v end, id = "inst" },
    { "Coordonnées sur la carte", "Coordinates on the map",
      "En bas de la carte du monde : tes coordonnées et celles de la souris, comme dans les guides.",
      "At the bottom of the world map: your coordinates and the mouse's, like in guides.",
      function() return DB.mapcoords.on end, function(v) DB.mapcoords.on = v; CQ.UpdateMapCoords() end, id = "mapcoords" },
    { "Menace sur ta cible", "Threat on your target",
      "En groupe et en combat : une petite barre avec ta menace sur ta cible, et une alerte quand tu vas reprendre le monstre au tank. Se déplace avec l'ancre au coin.",
      "In a group and in combat: a small bar with your threat on your target, and a warning when you're about to pull aggro from the tank. Move it with the corner anchor.",
      function() return DB.threat.on end, function(v) DB.threat.on = v; CQ.UpdateThreat() end, id = "threat" },
    { "Macro manger / boire", "Eat / drink macro",
      "Une macro « CQ Repas » qui utilise ta meilleure boisson (classes à mana) ou nourriture, et l'autre avec Maj. Elle se tient à jour toute seule : pose-la une fois sur une barre.",
      "A « CQ Repas » macro that uses your best drink (mana classes) or food, and the other one with Shift. It keeps itself up to date: put it on a bar once.",
      function() return DB.foodmacro.on end, function(v) DB.foodmacro.on = v; if v then CQ.UpdateFoodMacro(true) end end, id = "foodmacro" },
    { "Refuser les duels", "Decline duels",
      "Les demandes de duel sont refusées toutes seules ; un message dit qui t'a défié.",
      "Duel requests are declined automatically; a message says who challenged you.",
      function() return DB.comfort.noDuel end, function(v) DB.comfort.noDuel = v end, id = "noduel" },
    { "Caméra plus loin", "Camera farther away",
      "La molette recule la caméra plus loin que d'habitude, pour mieux voir autour de toi. Éteindre remet le réglage d'avant.",
      "The mouse wheel pulls the camera farther back than usual, to see more around you. Turning it off restores the previous setting.",
      function() return DB.comfort.farCamera end, function(v) DB.comfort.farCamera = v; CQ.ApplyCamera() end, id = "farcam" },
    { "Points de combo", "Combo points",
      "Voleur et druide : 5 grosses pastilles qui s'allument avec tes points de combo, rouges à 5. Se déplace avec l'ancre au coin.",
      "Rogue and druid: 5 big dots that light up with your combo points, red at 5. Move it with the corner anchor.",
      function() return DB.combo.on end, function(v) DB.combo.on = v; CQ.UpdateCombo() end, id = "combo" },
    { "Sons", "Sounds", "Les petits sons de l'addon (alertes, quête finie...).", "The addon's little sounds (alerts, quest done...).",
      function() return DB.sound end, function(v) DB.sound = v end, id = "sound" },
}
CQ.MODULES = MODULES
CQ.ModuleList = function() return MODULES end   -- (pour les tests)
local MOD = {}
for _, m in ipairs(MODULES) do MOD[m.id] = m end

------------------------------------------------------------------ accueil (suggestion du 20/12)
-- Au tout premier lancement, une petite fenêtre propose trois façons de commencer : tout, l'essentiel, ou
-- le minimum. Chaque partie reste réglable ensuite dans les options. /chill accueil la rouvre.
local KEEP_MIN = { clock = true, nextq = true, remind = true, corpse = true, repair = true, junk = true, bags = true,
    mail = true, durability = true, bagsfull = true, bugs = true, minimap = true, sound = true, questtip = true,
    sellprice = true }
local OFF_ESSENTIAL = { actionbars = true, plates = true, frames = true, decurse = true, groupwatch = true, marks = true,
    pings = true, minibag = true, move = true, salvage = true, score = true, mappins = true, thanks = true, fishing = true,
    shot = true, tracking = true, rep = true, buffs = true, read = true, auto = true, ground = true, bars = true,
    danger = true, pet = true, cons = true, loot = true, debuffs = true, pull = true, inspect = true, fadebars = true }
-- goûts personnels (macro créée, duels refusés, caméra, barres du jeu effacées) : l'accueil n'y touche pas
local NO_PRESET = { foodmacro = true, noduel = true, farcam = true, fadebars = true }
local function ApplyPreset(kind)
    for _, m in ipairs(MODULES) do
        if not NO_PRESET[m.id] then
            local want = true
            if kind == "min" then want = KEEP_MIN[m.id] == true
            elseif kind == "essential" then want = not OFF_ESSENTIAL[m.id] end
            local ok, cur = pcall(m[5])
            if ok and (cur and true or false) ~= want then safe("accueil", m[6], want) end
        end
    end
end
CQ.ApplyPreset = ApplyPreset

local welcome
local function ShowWelcome()
    if not welcome then
        welcome = CreateFrame("Frame", "ChillQuestWelcome", UIParent)
        welcome:SetSize(440, 246)
        welcome:SetPoint("CENTER", 0, 80)
        welcome:SetFrameStrata("DIALOG")
        welcome:EnableMouse(true)
        welcome.bg = welcome:CreateTexture(nil, "BACKGROUND")
        welcome.bg:SetAllPoints()
        welcome.bg:SetColorTexture(0.05, 0.05, 0.07, 0.95)
        CQ.Skin(welcome, true)
        local title = welcome:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOP", 0, -18)
        SetL(title, "Bienvenue dans ChillQuest !", "Welcome to ChillQuest!")
        local txt = welcome:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        txt:SetPoint("TOP", 0, -48)
        txt:SetWidth(400)
        SetL(txt, "L'addon fait beaucoup de choses. Par quoi veux-tu commencer ?",
            "The addon does a lot of things. How do you want to start?")
        local choices = {
            { "all", "Tout", "Everything", "Toutes les parties de l'addon.", "Every part of the addon.", 0.2, 0.45, 0.2 },
            { "essential", "L'essentiel", "The essentials", "Quêtes, sacs, alertes, horloge : sans les barres, plaques, cadres ni le groupe.",
              "Quests, bags, alerts, clock: without bars, nameplates, frames or group tools.", 0.2, 0.35, 0.55 },
            { "min", "Minimum", "Minimum", "Juste l'horloge, la prochaine quête, les sacs et le marchand.",
              "Just the clock, the next quest, the bags and the merchant.", 0.35, 0.3, 0.3 },
        }
        for i, c in ipairs(choices) do
            local b = MakeButton(welcome, c[2], c[3], 128, c[6], c[7], c[8])
            b:SetHeight(28)
            b:SetPoint("TOPLEFT", 14 + (i - 1) * 140, -92)
            local d = welcome:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            d:SetPoint("TOP", b, "BOTTOM", 0, -6)
            d:SetWidth(128)
            SetL(d, c[4], c[5])
            b:SetScript("OnClick", function()
                ApplyPreset(c[1])
                DB.welcomed = true
                welcome:Hide()
                Print(T("C'est parti ! Tout se règle dans les options (la roue dentée de l'horloge).",
                    "Let's go! Everything can be changed in the options (the clock's gear)."))
            end)
            welcome["choice_" .. c[1]] = b
        end
        local foot = welcome:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        foot:SetPoint("BOTTOM", 0, 14)
        foot:SetWidth(410)
        foot:SetWordWrap(true)
        SetL(foot, "Tu pourras tout changer plus tard dans les options (roue dentée de l'horloge).",
            "You can change everything later in the options (the clock's gear).")
        welcome:SetScript("OnHide", function()
            DB.welcomed = true
            if CQ.freshInstall and not DB.newsSeen and CQ.ShowNews then
                DB.newsSeen = true
                safe("nouveautés", CQ.ShowNews, "guide")
            end
        end)
    end
    welcome:Show()
end
CQ.ShowWelcome = ShowWelcome
On("PLAYER_LOGIN", function()
    if DB.welcomed then return end
    if not CQ.freshInstall then DB.welcomed = true return end      -- joueurs d'avant : rien ne change
    C_Timer.After(3, function() if not DB.welcomed then safe("accueil", ShowWelcome) end end)
end)

------------------------------------------------------------------ fenêtre d'options (/chill)
-- Une seule fenêtre à onglets, comme les options du jeu : à gauche les sujets, à droite les réglages du
-- sujet choisi (chacun a sa bulle d'aide au survol), puis les boutons qui écrivent dans le tchat.
-- Elle s'ouvre avec la roue dentée de l'horloge, le bouton de la minicarte, ou /chill.
-- Refaite le 21/12 (demandé : « tous les réglages, chaque onglet pratique, sans qu'on s'y perde ») : fenêtre
-- plus large (pas plus haute : elle doit tenir sur l'écran), les onglets sur deux colonnes (plus de noms
-- tassés), chaque page défile à la molette (plus rien ne déborde), une recherche en haut à gauche qui trouve
-- un réglage dans tous les onglets et y emmène, une ligne d'aide en bas.
local OPT_W, OPT_H = 904, 520
local optFrame = CreateFrame("Frame", "ChillQuestOptions", UIParent)
optFrame:SetSize(OPT_W, OPT_H)
optFrame:SetPoint("CENTER", 0, 40)
optFrame:SetFrameStrata("FULLSCREEN_DIALOG")
optFrame:EnableMouse(true)
optFrame:SetMovable(true)
optFrame:SetClampedToScreen(true)
optFrame:RegisterForDrag("LeftButton")
optFrame:SetScript("OnDragStart", function(self) self:StartMoving() end)
optFrame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
optFrame.bg = optFrame:CreateTexture(nil, "BACKGROUND")
optFrame.bg:SetAllPoints()
optFrame.bg:SetColorTexture(0, 0, 0, 0.9)
optFrame.title = optFrame:CreateFontString(nil, "OVERLAY")
optFrame.title:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
optFrame.title:SetPoint("TOP", 0, -10)
optFrame.title:SetTextColor(1, 0.82, 0)
optFrame.title:SetText("ChillQuest - Options")
optFrame:Hide()
table.insert(UISpecialFrames, "ChillQuestOptions") -- Échap ferme la fenêtre
CQ.Skin(optFrame, true)
if CQ.AddEdge then CQ.AddEdge(optFrame) end
-- allure (21/12, « esthétiquement pas terrible ») : fond sombre et opaque sous la texture du jeu (on ne voit
-- plus le paysage au travers), un panneau plus sombre pour les onglets, un filet doré entre eux et la page
optFrame.under = optFrame:CreateTexture(nil, "BACKGROUND", nil, -8)
optFrame.under:SetPoint("TOPLEFT", 5, -5)
optFrame.under:SetPoint("BOTTOMRIGHT", -5, 5)
optFrame.under:SetColorTexture(0.035, 0.035, 0.045, 0.97)
-- l'opacité du fond se choisit (demandé le 21/12) : 1 = opaque, 0.3 = on voit le jeu au travers ;
-- un curseur à glisser en bas à gauche de la fenêtre, toujours sous la main (plus bas)
local function ApplyOptAlpha()
    local a = tonumber(DB and DB.optAlpha) or 0.97
    optFrame.under:SetColorTexture(0.035, 0.035, 0.045, a)
    if optFrame.bg then optFrame.bg:SetAlpha(a) end
end
CQ.ApplyOptAlpha = ApplyOptAlpha
optFrame:HookScript("OnShow", ApplyOptAlpha)

local TOP = -40                                 -- sous le titre
local SIDE_X, SIDE_W = 14, 304                  -- les onglets, à gauche, sur deux colonnes
local TAB_W, TAB_STEP = 150, 32                 -- un onglet : largeur, place en hauteur (deux lignes de texte)
local TABS_TOP = TOP - 30                       -- les onglets commencent sous la recherche
local PAGE_X = SIDE_X + SIDE_W + 12             -- début de la page, à droite
local HOLDER_W = OPT_W - PAGE_X - 14            -- largeur de la page (avec sa barre de défilement)
local HOLDER_H = OPT_H + TOP - 30               -- hauteur de la page (la ligne d'aide en dessous)
local PAGE_W = HOLDER_W - 26                    -- largeur d'une ligne de réglage
local HALF_W = math.floor((PAGE_W - 8) / 2)     -- largeur d'un bouton quand il y en a deux par ligne

do
    local side = optFrame:CreateTexture(nil, "BACKGROUND", nil, 1)
    side:SetPoint("TOPLEFT", SIDE_X - 6, TOP + 8)
    side:SetPoint("BOTTOMLEFT", SIDE_X - 6, 12)
    side:SetWidth(SIDE_W + 12)
    side:SetColorTexture(0, 0, 0, 0.35)
    local line = optFrame:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", PAGE_X - 7, TOP + 8)
    line:SetPoint("BOTTOMLEFT", PAGE_X - 7, 12)
    line:SetWidth(1)
    line:SetColorTexture(1, 0.82, 0, 0.25)
end

-- couleurs de la fenêtre
local GOLD = { 1, 0.82, 0 }
local ROW_BG = { 1, 1, 1, 0.035 }               -- fond d'une ligne de réglage, à peine visible
local ACTION = { 0.16, 0.30, 0.50 }             -- boutons qui font quelque chose (bleu sourd)

-- bouton « plat » : sans liseré ni lueur du jeu, juste un léger éclaircissement au survol
local function Flat(b, bg)
    if b.edge then b.edge:Hide() end
    b.bg:SetColorTexture(unpack(bg or ROW_BG))
    if b.hl then
        b.hl:SetTexture(nil)
        b.hl:SetColorTexture(1, 1, 1, 0.07)
        if b.hl.SetBlendMode then b.hl:SetBlendMode("BLEND") end
    end
    return b
end

local optRows = {}
local function RefreshOptions()
    for _, r in ipairs(optRows) do r.refresh() end
end

local function YesNo(v)
    return v and ("|cff55ff55" .. T("OUI", "YES") .. "|r") or ("|cffff5555" .. T("NON", "NO") .. "|r")
end

-- bulle d'aide au survol : le nom en doré, l'explication en blanc
local function SetHelp(w, fr, en, tfr, ten)
    if not tfr then return end
    w:SetScript("OnEnter", function(self)
        CQ.Tip(self, T(fr, en), 1, 0.82, 0, "ANCHOR_RIGHT")
        GameTooltip:AddLine(T(tfr, ten), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    w:SetScript("OnLeave", CQ.TipHide)
end

local function Label(parent, size, r, g, b)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    fs:SetTextColor(r, g, b)
    return fs
end

-- une page par onglet ; p.y = où poser la ligne suivante, p.col = 1 si un bouton attend son voisin à droite
local pages, tabs = {}, {}
local searchIndex = {}     -- chaque réglage : { page, w = son cadre, fr, en, tfr, ten, y } (pour la recherche)
local results              -- la page des résultats de la recherche (plus bas)

-- note un réglage dans l'index de la recherche (pas ceux de « Tout d'un coup d'œil » : ce sont des doubles)
local function Index(p, w, fr, en, tfr, ten, y, kind)
    local page = rawget(p, "page") or (rawget(p, "key") and p)
    if not page or page.key == "all" then return end
    searchIndex[#searchIndex + 1] = { page = page, w = w, fr = fr, en = en, tfr = tfr, ten = ten, y = y, kind = kind }
end

local function ShowTab(key)
    local found = false
    for _, p in ipairs(pages) do if p.key == key then found = true end end
    if not found then key = pages[1].key end
    if results then results:Hide() end
    for i, p in ipairs(pages) do
        local on = p.key == key
        p:SetShown(on)
        local t = tabs[i]
        if on then t.bg:SetColorTexture(0.45, 0.34, 0.06, 0.45) else t.bg:SetColorTexture(0, 0, 0, 0) end
        if t.mark then t.mark:SetShown(on) end
        t.txt:SetTextColor(on and 1 or 0.86, on and 0.82 or 0.86, on and 0 or 0.86)
        -- la barre de défilement seulement si la page ne tient pas
        if on and p.scroll and p.body then
            local sb = p.scroll.ScrollBar
            if type(sb) == "table" and sb.SetShown then sb:SetShown(p.body:GetHeight() > p.scroll:GetHeight() + 2) end
        end
    end
    optFrame.tab = key
    if DB then DB.optTab = key end
end

-- onglets par ordre alphabétique dans la langue choisie (demandé le 20/12), sauf « Tout d'un coup d'œil » puis
-- « Raccourcis », toujours en dernier ; refait à chaque ouverture (la langue a pu changer)
local TAIL = { all = 1, keys = 2 }
local TAIL_ICONS = { all = "Interface\\Icons\\INV_Misc_Spyglass_02", keys = "Interface\\Icons\\INV_Misc_Key_03" }
-- et une icône pour chaque onglet (21/12) : on repère un sujet d'un coup d'œil
local TAB_ICONS = {
    general = "INV_Misc_Gear_01", clock = "INV_Misc_PocketWatch_01", quests = "INV_Misc_Note_01",
    dungeons = "INV_Misc_Head_Dragon_01", arrows = "Ability_Hunter_Pathfinding", combat = "Ability_DualWield",
    group = "Spell_Holy_WordFortitude", bags = "INV_Misc_Bag_08", progress = "INV_Misc_Book_09",
    alerts = "Ability_Warrior_BattleShout", chat = "INV_Letter_01", chatlook = "INV_Feather_01",
    ui = "Trade_Engineering", minimap = "INV_Misc_Map_01", hud = "Trade_Herbalism", plus = "INV_Box_01",
    conso = "INV_Drink_05", perso = "INV_Chest_Cloth_17", plates = "Ability_Hunter_SniperShot",
    actionbars = "Ability_Rogue_Sprint", barconf = "INV_Misc_Wrench_01",
}
local ACCENTS = { ["à"] = "a", ["â"] = "a", ["ä"] = "a", ["á"] = "a", ["ç"] = "c", ["é"] = "e", ["è"] = "e", ["ê"] = "e",
    ["ë"] = "e", ["î"] = "i", ["ï"] = "i", ["í"] = "i", ["ô"] = "o", ["ö"] = "o", ["ó"] = "o", ["ù"] = "u", ["û"] = "u",
    ["ü"] = "u", ["ú"] = "u", ["ñ"] = "n", ["É"] = "e", ["À"] = "a", ["Ç"] = "c" }
local function SortKey(s)
    s = s:gsub("[\195][\128-\191]", function(c) return ACCENTS[c] or c end)
    return s:lower()
end
local function SortTabs()
    local order = {}
    for i, p in ipairs(pages) do order[i] = { p = p, t = tabs[i], k = SortKey(T(p.fr, p.en)) } end
    table.sort(order, function(a, b)
        local ta, tb = TAIL[a.p.key], TAIL[b.p.key]
        if ta or tb then
            if ta and tb then return ta < tb end
            return tb ~= nil
        end
        return a.k < b.k
    end)
    for i, o in ipairs(order) do
        pages[i], tabs[i] = o.p, o.t
        o.t:ClearAllPoints()
        -- deux colonnes, de haut en bas puis à droite ; beaucoup d'onglets : on les resserre
        local rows = math.ceil(#order / 2)
        local step = math.min(TAB_STEP, math.floor((OPT_H + TABS_TOP - 40) / rows))   -- (en bas : le curseur d'opacité)
        local col, row = math.floor((i - 1) / rows), (i - 1) % rows
        o.t:SetSize(TAB_W, step - 2)
        o.t:SetPoint("TOPLEFT", SIDE_X + col * (TAB_W + 4), TABS_TOP - row * step)
        o.t.txt:SetWidth(TAB_W - 8)
        if o.t.txt.SetWordWrap then o.t.txt:SetWordWrap(true) end
        -- les deux onglets spéciaux (récapitulatifs) : une icône devant (demandé le 20/12) ; les autres ont
        -- la leur depuis le 21/12, plus petite et à demi éteinte quand l'onglet n'est pas choisi
        local icon = TAIL_ICONS[o.p.key]
        if icon and not o.t.cqIcon then
            o.t.cqIcon = o.t:CreateTexture(nil, "OVERLAY")
            o.t.cqIcon:SetSize(16, 16)
            o.t.cqIcon:SetPoint("LEFT", 6, 0)
            o.t.cqIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            o.t.cqIcon:SetTexture(icon)
        elseif not icon and TAB_ICONS[o.p.key] and not o.t.icon then
            o.t.icon = o.t:CreateTexture(nil, "OVERLAY")
            o.t.icon:SetSize(16, 16)
            o.t.icon:SetPoint("LEFT", 6, 0)
            o.t.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            o.t.icon:SetTexture("Interface\\Icons\\" .. TAB_ICONS[o.p.key])
        end
        o.t.txt:ClearAllPoints()                          -- le texte à gauche, après l'icône
        o.t.txt:SetPoint("LEFT", 27, 0)
        o.t.txt:SetPoint("RIGHT", -4, 0)
        o.t.txt:SetJustifyH("LEFT")
        o.t.txt:SetFont(STANDARD_TEXT_FONT, 11, "")
    end
end
CQ.OptionTabOrder = function()
    local out = {}
    for i, p in ipairs(pages) do out[i] = p.key end
    return out
end

-- la molette fait défiler une page (pas de 48 points, sans dépasser le bas)
local function Wheel(sf, child)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, d)
        local max = math.max(0, child:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(max, (self:GetVerticalScroll() or 0) - d * 48)))
    end)
end

-- une page : son titre et sa phrase restent en haut ; dessous, les réglages défilent à la molette.
-- Renvoie le cadre où poser les réglages (p.page = la page) ; fixed : la page fait son défilement elle-même.
local function NewPage(key, fr, en, dfr, den, fixed)
    local p = CreateFrame("Frame", nil, optFrame)
    p:SetPoint("TOPLEFT", PAGE_X, TOP)
    p:SetSize(HOLDER_W, HOLDER_H)
    p:Hide()
    p.key = key
    -- en-tête de page (02/01) : l'icône de l'onglet, un titre plus grand, un trait doré sous la phrase
    local h = Label(p, 15, 1, 0.82, 0)
    h:SetPoint("TOPLEFT", 24, 0)
    SetL(h, fr, en)
    local icon = p:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("TOPLEFT", 1, 2)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetTexture(TAIL_ICONS[key] or ("Interface\\Icons\\" .. (TAB_ICONS[key] or "INV_Misc_Gear_01")))
    local rule = p:CreateTexture(nil, "ARTWORK")
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", 0, -34)
    rule:SetWidth(PAGE_W)
    rule:SetColorTexture(1, 1, 1, 1)
    if not (CreateColor and rule.SetGradient and pcall(rule.SetGradient, rule, "HORIZONTAL",
        CreateColor(1, 0.78, 0.25, 0.8), CreateColor(1, 0.78, 0.25, 0))) then
        rule:SetColorTexture(1, 0.78, 0.25, 0.3)
    end
    local d = Label(p, 11, 0.75, 0.75, 0.75)
    d:SetPoint("TOPLEFT", 2, -18)
    d:SetWidth(HOLDER_W - 4)
    d:SetJustifyH("LEFT")
    SetL(d, dfr, den)
    p.y, p.col = -40, 0
    p.fr, p.en, p.dfr, p.den = fr, en, dfr, den
    pages[#pages + 1] = p
    local t = Flat(MakeButton(optFrame, fr, en, TAB_W, 0, 0, 0), { 0, 0, 0, 0 })
    t:SetPoint("TOPLEFT", SIDE_X, TABS_TOP - (#pages - 1) * TAB_STEP)
    t.card = t:CreateTexture(nil, "BACKGROUND", nil, -2)      -- chaque onglet sur sa petite carte (02/01)
    t.card:SetAllPoints()
    t.card:SetColorTexture(1, 1, 1, 0.05)
    t.mark = t:CreateTexture(nil, "ARTWORK")
    t.mark:SetPoint("TOPLEFT", 0, 0)
    t.mark:SetPoint("BOTTOMLEFT", 0, 0)
    t.mark:SetWidth(3)
    t.mark:SetColorTexture(unpack(GOLD))
    t.mark:Hide()
    t:SetScript("OnClick", function() ShowTab(key) end)
    SetHelp(t, fr, en, dfr, den)
    tabs[#tabs + 1] = t
    if fixed then return p end
    local sf = CreateFrame("ScrollFrame", nil, p, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 0, -38)
    sf:SetPoint("BOTTOMRIGHT", -24, 0)
    sf:SetSize(HOLDER_W - 24, HOLDER_H - 38)
    local c = CreateFrame("Frame", nil, sf)
    c:SetSize(PAGE_W, 10)
    if sf.SetScrollChild then sf:SetScrollChild(c) end
    c.key, c.page = key, p
    c.y, c.col = -2, 0
    Wheel(sf, c)
    p.body, p.scroll = c, sf
    return c
end

local function EndLine(p)
    if p.col == 1 then p.y, p.col = p.y - 26, 0 end
end

-- petit titre doré dans une page
local function Heading(p, fr, en)
    EndLine(p)
    p.y = p.y - 4
    p.y = p.y - 4
    local fs = Label(p, 12, 1, 0.82, 0)
    fs:SetPoint("TOPLEFT", 2, p.y)
    SetL(fs, fr, en)
    local line = p:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("LEFT", fs, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", p, "TOPLEFT", PAGE_W, p.y - 7)
    line:SetColorTexture(1, 1, 1, 1)
    if not (CreateColor and line.SetGradient and pcall(line.SetGradient, line, "HORIZONTAL",
        CreateColor(1, 0.78, 0.25, 0.65), CreateColor(1, 0.78, 0.25, 0))) then
        line:SetColorTexture(1, 0.82, 0, 0.22)
    end
    p.y = p.y - 20
end

-- ligne cliquable : libellé à gauche, état à droite
-- check : pour un oui / non, la fonction qui dit s'il est allumé (une case à cocher au lieu de « OUI / NON »)
local function Row(p, fr, en, state, click, tfr, ten, x, w, check)
    EndLine(p)
    local b = Flat(MakeButton(p, fr, en, w or PAGE_W, 0, 0, 0))
    b:SetPoint("TOPLEFT", x or 0, p.y)
    b.txt:ClearAllPoints()
    b.txt:SetPoint("LEFT", 8, 0)
    b.txt:SetPoint("RIGHT", -60, 0)
    b.txt:SetJustifyH("LEFT")
    b.txt:SetFont(STANDARD_TEXT_FONT, 12, "")
    b.state = Label(b, 12, 1, 1, 1)
    b.state:SetPoint("RIGHT", -8, 0)
    if check then
        b.box = b:CreateTexture(nil, "ARTWORK")
        b.box:SetSize(22, 22)
        b.box:SetPoint("LEFT", 2, 0)
        b.box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
        b.tick = b:CreateTexture(nil, "OVERLAY")
        b.tick:SetAllPoints(b.box)
        b.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        b.txt:SetPoint("LEFT", 28, 0)
        b.txt:SetPoint("RIGHT", -8, 0)
        b.state:Hide()                                  -- (gardé pour le texte, plus montré)
    else
        b.state:SetTextColor(unpack(GOLD))
    end
    b.refresh = function()
        b.state:SetText(state())
        if check then
            local on = check() and true or false
            b.tick:SetShown(on)
            b.txt:SetTextColor(on and 1 or 0.72, on and 1 or 0.72, on and 1 or 0.72)
        end
    end
    b:SetScript("OnClick", function() click() RefreshOptions() end)
    SetHelp(b, fr, en, tfr, ten)
    optRows[#optRows + 1] = b
    Index(p, b, fr, en, tfr, ten, p.y)
    p.y = p.y - 26
    return b
end

local function Toggle(p, fr, en, get, set, tfr, ten)
    return Row(p, fr, en, function() return YesNo(get()) end, function() set(not get()) end, tfr, ten, nil, nil, get)
end

-- une aide allumée au départ (DB.assist[key]) ; la barre d'actions est remise à jour
local function Helper(p, key, fr, en, tfr, ten)
    return Toggle(p, fr, en, function() return DB.assist[key] ~= false end,
        function(v) DB.assist[key] = v; if CQ.UpdateExtras then CQ.UpdateExtras() end end, tfr, ten)
end

-- une partie de l'addon (même nom et même aide que dans l'onglet « Tout »)
local MOD_PAGE = {}   -- id du module -> la page où il a son interrupteur (pour ranger « Tout d'un coup d'œil »)
local function Mod(p, id)
    local m = MOD[id]
    MOD_PAGE[id] = MOD_PAGE[id] or p
    return Toggle(p, m[1], m[2], m[5], function(v) safe("options", m[6], v) end, m[3], m[4])
end

-- réglage chiffré : - valeur +
local function Stepper(p, fr, en, get, set, step, lo, hi, tfr, ten, fmt)
    EndLine(p)
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(PAGE_W, 22)
    row:SetPoint("TOPLEFT", 0, p.y)
    row:EnableMouse(true)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.bg:SetColorTexture(unpack(ROW_BG))
    local fs = Label(row, 12, 1, 1, 1)
    fs:SetFont(STANDARD_TEXT_FONT, 12, "")
    fs:SetPoint("LEFT", 8, 0)
    SetL(fs, fr, en)
    local plus = Flat(MakeButton(row, "+", "+", 22, 0, 0, 0), { 1, 1, 1, 0.1 })
    plus:SetHeight(18)
    plus:SetPoint("RIGHT", -4, 0)
    local val = Label(row, 12, 1, 0.82, 0)
    val:SetPoint("RIGHT", plus, "LEFT", -4, 0)
    val:SetWidth(52)
    val:SetJustifyH("CENTER")
    local minus = Flat(MakeButton(row, "-", "-", 22, 0, 0, 0), { 1, 1, 1, 0.1 })
    minus:SetHeight(18)
    minus:SetPoint("RIGHT", val, "LEFT", -4, 0)
    local function change(d)
        local n = math.floor(((get() or 1) + d * step) * 100 + 0.5) / 100
        set(math.max(lo, math.min(hi, n)))
        RefreshOptions()
    end
    plus:SetScript("OnClick", function() change(1) end)
    minus:SetScript("OnClick", function() change(-1) end)
    SetHelp(row, fr, en, tfr, ten)
    SetHelp(plus, fr, en, tfr, ten)
    SetHelp(minus, fr, en, tfr, ten)
    optRows[#optRows + 1] = { refresh = function() val:SetText(type(fmt) == "function" and fmt(get() or 0) or string.format(fmt or (step % 1 == 0 and "%.0f" or "%.2f"), get() or 1)) end }
    Index(p, row, fr, en, tfr, ten, p.y)
    p.y = p.y - 26
end

-- bouton d'action, deux par ligne (wide = toute la largeur) ; le résultat s'affiche dans le tchat
local function Action(p, fr, en, fn, tfr, ten, wide, r, g, b)
    if wide then EndLine(p) end
    local btn = MakeButton(p, fr, en, wide and PAGE_W or HALF_W, r or ACTION[1], g or ACTION[2], b or ACTION[3])
    btn:SetPoint("TOPLEFT", (p.col == 1) and (HALF_W + 8) or 0, p.y)
    btn:SetScript("OnClick", function() safe("options", fn) end)
    SetHelp(btn, fr, en, tfr, ten)
    Index(p, btn, fr, en, tfr, ten, p.y, "action")
    if wide or p.col == 1 then p.y, p.col = p.y - 26, 0 else p.col = 1 end
    return btn
end

-- choix de la langue : "fr", "en", "de"... ou nil = celle du jeu ; tout est réécrit tout de suite
local function SwitchLanguage(choice)
    DB.lang = choice
    CQ.SetLang(choice, true)
    local name = CQ.LANG_NAMES[CQ.Lang()] or CQ.Lang()
    if choice then
        Print(string.format(T("Langue : %s.", "Language: %s."), name))
    else
        Print(string.format(T("Langue : celle du jeu (%s).", "Language: same as the game (%s)."), name))
    end
end

-- langue suivante dans la liste (ligne « Langue » des options)
local function NextLanguage()
    local list, cur = {}, CQ.Lang()
    for _, l in ipairs(CQ.LANGS) do list[#list + 1] = l end
    for i, l in ipairs(list) do
        if l == cur then return list[i % #list + 1] end
    end
    return "en"
end

-- clic sur « FR / EN » de l'horloge ou clic droit sur la minicarte : anglais <-> la langue du jeu
-- (français si le jeu est en anglais) ; les autres langues : ligne « Langue » des options ou /chill langue
local function OtherLanguage()
    if CQ.Lang() ~= "en" then return SwitchLanguage("en") end
    local client = CQ.ClientLang()
    SwitchLanguage(client ~= "en" and client or "fr")
end

local function Hide(fn) return function() optFrame:Hide(); fn() end end

------------------------------------------------------------------ recherche d'un réglage (21/12)
-- On tape un mot (sans se soucier des accents ni des majuscules) : la liste des réglages qui en parlent,
-- dans tous les onglets (le nom ou l'explication). Un clic emmène à l'onglet, fait défiler jusqu'au réglage
-- et le fait briller un instant. Entrée : le premier ; Échap : effacer.
local MAX_RESULTS = 20
local search = CreateFrame("EditBox", "ChillQuestOptionsSearch", optFrame, "InputBoxTemplate")
search:SetSize(SIDE_W - 10, 20)
search:SetPoint("TOPLEFT", SIDE_X + 8, TOP + 2)
search:SetAutoFocus(false)
search:SetMaxLetters(40)
search.hint = Label(search, 11, 0.55, 0.55, 0.55)
search.hint:SetPoint("LEFT", 2, 0)
SetL(search.hint, "Rechercher un réglage...", "Search a setting...")
SetHelp(search, "Rechercher un réglage", "Search a setting",
    "Tape un mot (par exemple « pêche », « taille », « tchat ») : tous les réglages qui en parlent, dans tous les onglets. Un clic t'y emmène.",
    "Type a word (for example « fishing », « size », « chat »): every setting about it, in every tab. One click takes you there.")

results = CreateFrame("Frame", nil, optFrame)
results:SetPoint("TOPLEFT", PAGE_X, TOP)
results:SetSize(HOLDER_W, HOLDER_H)
results:Hide()
results.title = Label(results, 13, 1, 0.82, 0)
results.title:SetPoint("TOPLEFT", 2, 0)
results.sub = Label(results, 11, 0.75, 0.75, 0.75)
results.sub:SetPoint("TOPLEFT", 2, -18)
results.sub:SetWidth(HOLDER_W - 4)
results.sub:SetJustifyH("LEFT")
results.rows = {}

local function Flash(w)
    if not w then return end
    if not w.cqFlash then
        w.cqFlash = w:CreateTexture(nil, "OVERLAY")
        w.cqFlash:SetAllPoints()
        w.cqFlash:SetColorTexture(1, 0.82, 0, 0.35)
    end
    w.cqFlash:Show()
    C_Timer.After(1.5, function() w.cqFlash:Hide() end)
end

local Search
-- emmène au réglage : son onglet, défilé pour qu'il soit en vue, et il brille
local function GoTo(e)
    search:SetText("")
    search:ClearFocus()
    Search("")
    ShowTab(e.page.key)
    local sf, body = e.page.scroll, e.page.body
    if sf and e.y then
        local view = sf:GetHeight()
        local max = math.max(0, body:GetHeight() - view)
        sf:SetVerticalScroll(math.max(0, math.min(max, -e.y - view / 3)))
    end
    Flash(e.w)
end
CQ.OptionsGoTo = GoTo

local function ResultRow(i)
    local b = results.rows[i]
    if b then return b end
    b = MakeButton(results, nil, nil, HOLDER_W - 4, 0.2, 0.2, 0.24)
    b:SetPoint("TOPLEFT", 0, -40 - (i - 1) * 24)
    b.txt:ClearAllPoints()
    b.txt:SetPoint("LEFT", 8, 0)
    b.txt:SetPoint("RIGHT", -8, 0)
    b.txt:SetJustifyH("LEFT")
    b:SetScript("OnClick", function(self) if self.e then GoTo(self.e) end end)
    b:SetScript("OnEnter", function(self)
        local e = self.e
        if not e then return end
        CQ.Tip(self, T(e.fr, e.en), 1, 0.82, 0, "ANCHOR_RIGHT")
        if e.tfr then GameTooltip:AddLine(T(e.tfr, e.ten), 1, 1, 1, true) end
        GameTooltip:AddLine(T("Clic : y aller", "Click: go there"), 0.6, 0.8, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", CQ.TipHide)
    results.rows[i] = b
    return b
end

-- les réglages qui parlent de ce mot : d'abord ceux dont le NOM le contient, puis ceux dont l'aide en parle
local function Find(q)
    local byName, byHelp = {}, {}
    for _, e in ipairs(searchIndex) do
        e.nameKey = e.nameKey or Fold(e.fr .. " " .. (e.en or ""))
        e.helpKey = e.helpKey or Fold((e.tfr or "") .. " " .. (e.ten or ""))
        if e.nameKey:find(q, 1, true) then byName[#byName + 1] = e
        elseif e.helpKey:find(q, 1, true) then byHelp[#byHelp + 1] = e end
    end
    for _, e in ipairs(byHelp) do byName[#byName + 1] = e end
    return byName
end
CQ.OptionsFind = function(text) return Find(Fold(text)) end

Search = function(text)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    search.hint:SetShown(text == "" and not (search.HasFocus and search:HasFocus()))
    if #text < 2 then
        if results:IsShown() then results:Hide() ShowTab(optFrame.tab) end
        return
    end
    local found = Find(Fold(text))
    for _, p in ipairs(pages) do p:Hide() end
    for _, t in ipairs(tabs) do               -- aucun onglet choisi pendant la recherche
        t.bg:SetColorTexture(0, 0, 0, 0)
        if t.mark then t.mark:Hide() end
        t.txt:SetTextColor(0.86, 0.86, 0.86)
    end
    results.title:SetText(string.format(T("Recherche : « %s »", "Search: « %s »"), text))
    if #found == 0 then
        results.sub:SetText(T("Aucun réglage ne correspond. Essaie un autre mot, ou survole les onglets à gauche.",
            "No setting matches. Try another word, or hover the tabs on the left."))
    elseif #found > MAX_RESULTS then
        results.sub:SetText(string.format(T("%d réglages trouvés, voici les %d premiers : précise ta recherche pour les autres.",
            "%d settings found, here are the first %d: be more precise for the others."), #found, MAX_RESULTS))
    else
        results.sub:SetText(string.format(T("%d réglage(s) trouvé(s). Un clic : y aller.", "%d setting(s) found. One click: go there."), #found))
    end
    for i = 1, math.min(#found, MAX_RESULTS) do
        local e, b = found[i], ResultRow(i)
        b.e = e
        b.txt:SetText("|cffaaaaaa" .. T(e.page.fr, e.page.en) .. "  >|r  " .. T(e.fr, e.en))
        b:Show()
    end
    for i = math.min(#found, MAX_RESULTS) + 1, #results.rows do results.rows[i]:Hide() end
    results:Show()
end
CQ.OptionsSearch = function(text) search:SetText(text or "") Search(text) end

search:SetScript("OnTextChanged", function(self) Search(self:GetText()) end)
search:SetScript("OnEditFocusGained", function() search.hint:Hide() end)
search:SetScript("OnEditFocusLost", function(self) search.hint:SetShown((self:GetText() or "") == "") end)
search:SetScript("OnEscapePressed", function(self)
    if (self:GetText() or "") ~= "" then self:SetText("") Search("") else self:ClearFocus() end
end)
search:SetScript("OnEnterPressed", function(self)
    local first = results:IsShown() and results.rows[1] and results.rows[1]:IsShown() and results.rows[1].e
    if first then GoTo(first) else self:ClearFocus() end
end)
optFrame:HookScript("OnHide", function() search:SetText("") search:ClearFocus() Search("") end)

-- en bas : de quoi ne pas se perdre
local foot = Label(optFrame, 10, 0.6, 0.6, 0.6)
foot:SetPoint("BOTTOMLEFT", PAGE_X, 10)
foot:SetWidth(HOLDER_W)
foot:SetJustifyH("LEFT")
SetL(foot, "Survole un réglage : son explication. Molette : faire défiler. Échap : fermer.",
    "Hover a setting: its explanation. Mouse wheel: scroll. Esc: close.")

-- le curseur d'opacité, en bas à gauche sous les onglets : on glisse, la fenêtre change tout de suite
do
    local lbl = Label(optFrame, 11, 0.86, 0.86, 0.86)
    lbl:SetFont(STANDARD_TEXT_FONT, 11, "")
    lbl:SetPoint("BOTTOMLEFT", SIDE_X + 2, 16)
    SetL(lbl, "Opacité", "Opacity")
    local sl = CreateFrame("Slider", "ChillQuestOptionsAlpha", optFrame)
    sl:SetOrientation("HORIZONTAL")
    sl:SetSize(SIDE_W - 110, 16)
    sl:SetPoint("BOTTOMLEFT", SIDE_X + 62, 14)
    sl:SetMinMaxValues(0.3, 1)
    sl:SetValueStep(0.01)
    if sl.SetObeyStepOnDrag then sl:SetObeyStepOnDrag(true) end
    sl:EnableMouse(true)
    local track = sl:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT", 0, 0)
    track:SetPoint("RIGHT", 0, 0)
    track:SetHeight(4)
    track:SetColorTexture(1, 1, 1, 0.18)
    sl.fill = sl:CreateTexture(nil, "ARTWORK")
    sl.fill:SetPoint("LEFT", 0, 0)
    sl.fill:SetHeight(4)
    sl.fill:SetColorTexture(1, 0.82, 0, 0.7)
    local thumb = sl:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(10, 16)
    thumb:SetColorTexture(1, 0.86, 0.3, 1)
    sl:SetThumbTexture(thumb)
    sl.val = Label(optFrame, 11, 1, 0.82, 0)
    sl.val:SetFont(STANDARD_TEXT_FONT, 11, "")
    sl.val:SetPoint("LEFT", sl, "RIGHT", 8, 0)
    local function Show(v)
        sl.val:SetText(math.floor(v * 100 + 0.5) .. " %")
        sl.fill:SetWidth(math.max(1, (SIDE_W - 110) * (v - 0.3) / 0.7))
    end
    sl:SetScript("OnValueChanged", function(_, v)
        v = math.floor((tonumber(v) or 0.97) * 100 + 0.5) / 100
        if DB then DB.optAlpha = v end
        ApplyOptAlpha()
        Show(v)
    end)
    sl:SetScript("OnMouseWheel", function(self, d)
        local v = math.max(0.3, math.min(1, (tonumber(DB and DB.optAlpha) or 0.97) + d * 0.05))
        self:SetValue(v)
        self:GetScript("OnValueChanged")(self, v)
    end)
    sl:EnableMouseWheel(true)
    SetHelp(sl, "Opacité du fond", "Background opacity",
        "Glisse vers la gauche pour voir le jeu à travers la fenêtre, à droite pour un fond tout à fait opaque. La molette marche aussi.",
        "Slide left to see the game through the window, right for a fully opaque background. The mouse wheel works too.")
    optFrame:HookScript("OnShow", function()
        local v = tonumber(DB and DB.optAlpha) or 0.97
        sl:SetValue(v)
        Show(v)
    end)
    CQ.OptionsAlphaSlider = sl
end

local function BuildOptions()
    if optFrame.built then return end
    optFrame.built = true
    local p

    ---------------------------------------------------------------- Général
    p = NewPage("general", "Général", "General", "La langue, les sons, et les petits plus de tous les jours.",
        "Language, sounds, and the little everyday extras.")
    -- langue : liste déroulante sous la ligne (« celle du jeu » + chaque langue, coche = le choix en cours)
    local langList
    local langRow = Row(p, "Langue / Language", "Langue / Language",
        function() return "|cffffd100" .. (CQ.LANG_NAMES[CQ.Lang()] or CQ.Lang()) .. "|r  v" end,
        function() if langList:IsShown() then langList:Hide() else langList:Open() end end,
        "Un clic : la liste des langues (français, anglais, allemand, espagnol, italien, portugais). Tous les textes de l'addon changent tout de suite.",
        "One click: the list of languages (French, English, German, Spanish, Italian, Portuguese). Every text of the addon changes at once.")
    langList = CreateFrame("Frame", nil, langRow, BackdropTemplateMixin and "BackdropTemplate" or nil)
    langList:SetToplevel(true)
    langList:SetPoint("TOPRIGHT", langRow, "BOTTOMRIGHT", 0, -2)
    langList:SetWidth(200)
    langList.bg = langList:CreateTexture(nil, "BACKGROUND")
    langList.bg:SetAllPoints()
    langList.bg:SetColorTexture(0.05, 0.05, 0.07, 0.97)
    langList:EnableMouse(true)
    langList:Hide()
    langList.items = {}
    local choices = { false }                 -- false = celle du jeu
    for _, l in ipairs(CQ.LANGS) do choices[#choices + 1] = l end
    for i, code in ipairs(choices) do
        local name = code and (CQ.LANG_NAMES[code] or code)
        local it = MakeButton(langList, name, name, 196, 0.15, 0.15, 0.18)
        it:SetHeight(20)
        it.txt:ClearAllPoints()
        it.txt:SetPoint("LEFT", 8, 0)
        it.code = code
        if not code then
            optRows[#optRows + 1] = { refresh = function()
                local c = CQ.ClientLang()
                it.txt:SetText(string.format(T("Celle du jeu (%s)", "Same as the game (%s)"), CQ.LANG_NAMES[c] or c))
            end }
        end
        it:SetScript("OnClick", function()
            langList:Hide()
            SwitchLanguage(code or nil)
            RefreshOptions()
        end)
        SetHelp(it, "Langue / Language", "Langue / Language", "Un clic : choisir cette langue.", "One click: choose this language.")
        langList.items[i] = it
    end
    function langList:Open()
        local y, cur = -2, DB.lang or false
        for _, it in ipairs(self.items) do
            local show = true
            it:SetShown(show)
            if show then
                it:ClearAllPoints()
                it:SetPoint("TOPLEFT", 2, y)
                y = y - 21
                it.bg:SetColorTexture(it.code == cur and 0.55 or 0.15, it.code == cur and 0.42 or 0.15,
                    it.code == cur and 0.08 or 0.18, 0.95)
            end
        end
        self:SetHeight(-y + 2)
        -- au-dessus des lignes d'en dessous : même couche que la fenêtre, mais bien plus haut dans la pile
        self:SetFrameStrata(optFrame:GetFrameStrata())
        self:SetFrameLevel(optFrame:GetFrameLevel() + 100)
        self:Show()
        self:Raise()
    end
    optFrame:HookScript("OnHide", function() langList:Hide() end)
    langRow:HookScript("OnHide", function() langList:Hide() end)
    Toggle(p, "Réglages propres à ce personnage", "Settings for this character only", function() return CQ.OwnSettings() end,
        function(v)
            CQ.SetOwnSettings(v)
            StaticPopupDialogs.CHILLQUEST_RELOAD = StaticPopupDialogs.CHILLQUEST_RELOAD or {
                button1 = YES or "Oui", button2 = NO or "Non", OnAccept = function() ReloadUI() end,
                timeout = 0, whileDead = true, hideOnEscape = true,
            }
            StaticPopupDialogs.CHILLQUEST_RELOAD.text = T("ChillQuest : recharger l'interface maintenant pour appliquer ce choix ?",
                "ChillQuest: reload the interface now to apply this choice?")
            if StaticPopup_Show then StaticPopup_Show("CHILLQUEST_RELOAD") end
        end,
        "OUI : ce personnage a ses propres réglages (il part d'une copie des réglages actuels). NON : les mêmes pour tous. "
            .. "La liste de courses, la langue et ce qui est appris (recettes, inventaires) restent communs. Demande un /reload.",
        "YES: this character has its own settings (starting from a copy of the current ones). NO: the same for all. "
            .. "The shopping list, the language and what is learnt (recipes, inventories) stay shared. Needs a /reload.")
    Mod(p, "sound")
    Toggle(p, "Éléments à l'écran verrouillés", "On-screen elements locked", function() return DB.clock.locked end,
        function(v) DB.clock.locked = v end,
        "OUI : l'horloge, les marques, la portée, les buffs et les messages ne bougent plus quand on les tire. "
            .. "Les fenêtres (comme celle-ci) se déplacent toujours.",
        "YES: the clock, marks, range, buffs and messages no longer move when dragged. "
            .. "Windows (like this one) can always be moved.")
    Toggle(p, "Tchat silencieux", "Quiet chat", function() return DB.quietChat ~= false end, function(v) DB.quietChat = v end,
    "ChillQuest n'écrit plus de lui-même dans la fenêtre de discussion (les alertes à l'écran restent). Tes clics et tes commandes reçoivent toujours leur réponse.",
    "ChillQuest no longer writes in the chat window on its own (on-screen alerts stay). Your clicks and commands are still answered.")
    Toggle(p, "Argent avec les pièces", "Money with coins", function() return DB.coinIcons ~= false end,
        function(v) DB.coinIcons = v; if CQ.ApplyLanguage then CQ.ApplyLanguage(true) end end,
        "OUI : les petites pièces d'or, d'argent et de cuivre, comme dans le jeu. NON : « 12 po 3 pa 4 pc » en lettres.",
        "YES: the small gold, silver and copper coins, like in the game. NO: \"12g 3s 4c\" in letters.")
    Mod(p, "bugs")
    Heading(p, "Petits plus", "Little extras")
    Mod(p, "mail")
    Mod(p, "thanks")
    Toggle(p, "Merci : aussi en groupe", "Thanks: also in a group", function() return DB.thanks.group end,
        function(v) DB.thanks.group = v end,
        "OUI : remercier aussi les buffs reçus en groupe (sinon seulement en solo).", "YES: also thank buffs received in a group (otherwise solo only).")
    Mod(p, "fishing")
    Toggle(p, "Pêche : son du bouchon renforcé", "Fishing: louder bobber sound", function() return DB.fishing.sound end,
        function(v) DB.fishing.sound = v end,
        "Le bruit du bouchon qui plonge est plus fort pendant la pêche.", "The splash of the bobber is louder while fishing.")
    Heading(p, "Dans le tchat (un clic) :", "In the chat (one click):")
    Action(p, "Positions par défaut", "Default positions", ResetPositions,
        "Remet chaque cadre de l'addon à sa place d'origine.", "Puts every frame of the addon back in its original place.",
        false, 0.27, 0.27, 0.3)
    Action(p, "Erreurs Lua (relevé)", "Lua errors (report)", Hide(function() CQ.ErrorsCommand("") end),
        "La fenêtre des erreurs, avec « Tout copier » pour me les envoyer.", "The errors window, with « Copy all » to send them.")
    Action(p, "Écrire une idée", "Write an idea", Hide(function() CQ.ToggleIdeaBox() end),
        "Note une idée d'amélioration pour plus tard.", "Note an improvement idea for later.")
    Action(p, "Mes idées", "My ideas", function() CQ.PrintIdeas() end,
        "La liste de tes idées notées.", "The list of the ideas you noted.")
    Action(p, "Aide (commandes)", "Help (commands)", Help,
        "Toutes les commandes /chill, pour ceux qui préfèrent taper.", "Every /chill command, for those who prefer typing.")

    ---------------------------------------------------------------- Horloge
    Toggle(p, "Aimant entre les fenêtres", "Snap windows together", function() return DB.magnet ~= false end,
        function(v) DB.magnet = v end,
        "Un cadre de ChillQuest lâché près d'un autre se colle à lui ou s'aligne sur lui.",
        "A ChillQuest frame dropped near another one sticks to it or lines up with it.")
    Toggle(p, "Astuce du jour", "Tip of the day", function() return DB.tips ~= false end,
        function(v) DB.tips = v end,
        "À la connexion, une petite carte te fait découvrir une fonction. Une fois par jour.",
        "At login, a small card shows you one feature. Once a day.")
    Action(p, "Voir une astuce", "Show a tip", Hide(function() CQ.ShowTip() end),
        "Affiche l'astuce suivante tout de suite.", "Shows the next tip right away.", true)
    p = NewPage("clock","Horloge", "Clock", "L'horloge en haut de l'écran et ce qu'elle affiche.",
        "The clock at the top of the screen and what it shows.")
    Mod(p, "clock")
    Toggle(p, "Heure au format 24h", "24-hour time", function() return DB.clock.h24 end, function(v) DB.clock.h24 = v end,
        "OUI : 14:30. NON : 2:30 PM.", "YES: 14:30. NO: 2:30 PM.")
    Stepper(p, "Taille de l'horloge", "Clock size", function() return DB.clock.scale end,
        function(v) DB.clock.scale = v; CQ.ApplyClock() end, 0.25, 0.5, 3,
        "Plus petite ou plus grande (de 0,5 à 3).", "Smaller or bigger (from 0.5 to 3).")
    Stepper(p, "Visibilité sans la souris (%)", "Visibility without the mouse (%)", function() return DB.clock.idle or 50 end,
        function(v) DB.clock.idle = v; CQ.ClockVeil() end, 10, 20, 100,
        "L'horloge s'efface tant que la souris n'est pas dessus. 100 : toujours bien visible.",
        "The clock fades while the mouse is not on it. 100: always fully visible.")
    local function Split(key, fr, en, tfr, ten)
        Toggle(p, fr, en, function() return DB.clock[key] and true or false end,
            function(v) DB.clock[key] = v; CQ.ApplyClockSplit() end, tfr, ten)
    end
    Split("splitInfo", "Lignes à part de l'horloge", "Lines apart from the clock",
        "Les lignes (XP, or, foyer...) forment un bloc à part, qu'on déplace et redimensionne seul.",
        "The lines (XP, gold, hearth...) make their own block, moved and resized on its own.")
    Split("splitButtons", "Boutons à part de l'horloge", "Buttons apart from the clock",
        "Les boutons forment un bloc à part, qu'on déplace et redimensionne seul.",
        "The buttons make their own block, moved and resized on its own.")
    Heading(p, "Lignes sous l'horloge", "Lines under the clock")
    Toggle(p, "XP de repos", "Rested XP", function() return DB.clock.rested end, function(v) DB.clock.rested = v end,
        "Une ligne sous l'horloge : ton XP de repos (bonus quand tu t'es déconnecté à l'auberge).",
        "A line under the clock: your rested XP (bonus after logging out at an inn).")
    Mod(p, "xph")
    Mod(p, "hearth")
    Mod(p, "stats")
    Toggle(p, "Or gagné par heure", "Gold earned per hour", function() return DB.clock.gph ~= false end,
        function(v) DB.clock.gph = v end,
        "Une ligne sous l'horloge : l'or gagné par heure depuis le début de la session (dépenses déduites).",
        "A line under the clock: gold earned per hour since the session started (spending deducted).")
    Heading(p, "Icônes sous l'horloge", "Icons under the clock")
    local function ClockBtn(key, fr, en, tfr, ten)
        Toggle(p, fr, en, function() return DB.clock[key] ~= false end,
            function(v) DB.clock[key] = v; CQ.LayoutClockRow1() end, tfr, ten)
    end
    ClockBtn("btnHybris", "Icône : Hybris Guild Manager", "Icon: Hybris Guild Manager",
        "Ouvre cet addon de guilde. Visible seulement s'il est installé et que tu es dans une guilde.",
        "Opens that guild addon. Shown only if it is installed and you are in a guild.")
    ClockBtn("btnReload", "Icône : recharger (/reload)", "Icon: reload (/reload)",
        "La petite flèche sous l'horloge qui recharge l'interface.", "The small arrow under the clock that reloads the interface.")
    ClockBtn("btnCopy", "Icône : copier le texte de la quête", "Icon: copy the quest text",
        "Pour coller le texte de la quête ailleurs (comme /chill copier).", "To paste the quest text elsewhere (same as /chill copy).")
    ClockBtn("btnIdea", "Icône : boîte à idées", "Icon: idea box",
        "Noter une idée pour l'addon (clic droit : la liste).", "Note an idea for the addon (right-click: the list).")
    ClockBtn("btnChat", "Icône : cacher / montrer le tchat", "Icon: hide / show the chat",
        "Cache tout le tchat du jeu d'un clic (comme /tc).", "Hides the whole game chat in one click (same as /tc).")
    ClockBtn("btnKeys", "Icône : clé (accès et clés)", "Icon: key (attunements and keys)",
        "Ce qu'il faut pour entrer dans les donjons et les raids, coché tout seul.",
        "What you need to enter dungeons and raids, ticked automatically.")
    ClockBtn("btnFind", "Icône : loupe (rechercher partout)", "Icon: magnifier (search everywhere)",
        "Une fenêtre où l'on tape : objets de tous tes personnages, quêtes, réglages et actions de ChillQuest.",
        "A window where you type: items of all your characters, quests, ChillQuest settings and actions.")
    ClockBtn("btnTalk", "Icône : lettre (conversations)", "Icon: letter (conversations)",
        "Tes chuchotements, une conversation par joueur, avec le nombre de messages non lus.",
        "Your whispers, one conversation per player, with the number of unread messages.")
    Heading(p, "Dans le tchat (un clic) :", "In the chat (one click):")
    Action(p, "Bilan de la session", "Session summary", function() CQ.PrintSummary(false) end,
        "Temps joué, niveaux, quêtes et argent depuis la connexion.", "Time played, levels, quests and money since logging in.")
    Action(p, "Dernière session", "Last session", function() CQ.PrintSummary(true) end,
        "Le même bilan, pour ta session précédente.", "The same summary, for your previous session.")

    ---------------------------------------------------------------- Quêtes et flèches
    p = NewPage("quests", "Quêtes", "Quests", "Suivre tes quêtes : la prochaine, le suivi, celles à rendre, les chaînes, le groupe, le mode lecture.",
        "Follow your quests: the next one, the tracker, those to turn in, chains, the group, reading mode.")
    Heading(p, "Suivre tes quêtes", "Following your quests")
    Mod(p, "nextq")
    Mod(p, "remind")
    Mod(p, "tracker")
    Toggle(p, "Suivi : cacher celui du jeu", "Tracker: hide the game's", function() return DB.tracker.hideBlizzard end, function(v) DB.tracker.hideBlizzard = v; CQ.UpdateTracker() end,
        "Cache le suivi de quêtes du jeu (/reload pour le remettre).", "Hides the game's quest tracker (/reload to bring it back).")
    Toggle(p, "Suivi : seulement cette zone", "Tracker: this zone only", function() return DB.tracker.zoneOnly end, function(v) DB.tracker.zoneOnly = v; CQ.UpdateTracker() end,
        "Ne montre que les quêtes de la zone où tu es (aussi : bouton loupe en haut du suivi).", "Only shows quests of the zone you are in (also: the magnifier button at the top of the tracker).")
        Stepper(p, "Suivi : format d'écran", "Tracker: screen format", function() return DB.tracker.screen or 0 end,
        function(v) CQ.ScreenFormat(v) end, 1, 0, 6,
        "Taille du suivi selon ton écran, au bord droit : Auto, 4:3, 16:10, 16:9, 21:9 ou 32:9. Non : sa place d'avant. La minicarte se déplace dans le jeu (Échap > Mode Édition).",
        "Tracker size for your screen, on the right edge: Auto, 4:3, 16:10, 16:9, 21:9 or 32:9. Off: back where it was. Move the minimap with the game (Escape > Edit Mode).",
        function(v) return CQ.ScreenFormatName(v) end)
    Stepper(p, "Suivi : lignes au plus", "Tracker: max lines", function() return DB.tracker.max end, function(v) DB.tracker.max = v; CQ.UpdateTracker() end, 5, 10, 60,
        "Le suivi s'arrête après ce nombre de lignes.", "The tracker stops after this many lines.", "%d")
    Heading(p, "Quête terminée", "Quest complete")
    Toggle(p, "Quête terminée : message et son", "Quest complete: message and sound", function() return DB.questReady ~= false end,
        function(v) DB.questReady = v end,
        "Quand le dernier objectif d'une quête est rempli : un grand message, une ligne dans le tchat et un petit son.",
        "When a quest's last objective is done: a big message, a chat line and a small sound.")
    Toggle(p, "Quête terminée : flèche vers le donneur", "Quest complete: arrow to the giver", function() return DB.questReadyArrow ~= false end,
        function(v) DB.questReadyArrow = v end,
        "La flèche part vers celui qui reprend la quête.", "The arrow points to whoever takes the quest back.")
    Toggle(p, "Quête terminée : proposer la suivante", "Quest complete: offer the next one", function() return DB.questNext ~= false end,
        function(v) DB.questNext = v end,
        "Deux boutons : la plus proche, ou la première de ton suivi (ton tri, tes filtres).",
        "Two buttons: the nearest, or the first one in your tracker (your order, your filters).")
    Heading(p, "Tout seul", "Automatic")
    Toggle(p, "Prendre les quêtes tout seul", "Accept quests automatically", function() return DB.autoq.accept end,
        function(v) DB.autoq.accept = v end,
        "En parlant à un personnage, ses quêtes sont acceptées (pas les grises ni les répétables). Shift enfoncé : rien d'automatique.",
        "When you talk to a character, its quests are accepted (not grey or repeatable ones). Hold Shift: nothing automatic.")
    Toggle(p, "Rendre les quêtes tout seul", "Turn in quests automatically", function() return DB.autoq.turnin end,
        function(v) DB.autoq.turnin = v end,
        "Les quêtes finies sont rendues. S'il faut choisir, ChillQuest prend la récompense conseillée. Shift enfoncé : rien d'automatique.",
        "Completed quests are turned in. If there is a choice, ChillQuest takes the advised reward. Hold Shift: nothing automatic.")
    Heading(p, "Chaînes et groupe", "Chains and group")
    Mod(p, "chains")
    Mod(p, "groupwatch")
    Toggle(p, "Quêtes du groupe : son", "Group quests: sound", function() return DB.groupwatch.sound end, function(v) DB.groupwatch.sound = v end,
        "Un petit son quand un membre du groupe avance dans une quête que tu as aussi.", "A small sound when a group member progresses a quest you also have.")

    Heading(p, "Mode lecture", "Reading mode")
    Mod(p, "read")
    Stepper(p, "Mode lecture : taille de la fenêtre", "Reading mode: window size", function() return DB.read.scale end,
        function(v) DB.read.scale = v end, 0.1, 1, 2,
        "Quand le mode lecture est allumé, la fenêtre de quête (texte, boutons, récompenses) grossit : 1 = taille normale, 2 = deux fois plus grande. Sans effet si le mode lecture est éteint.",
        "When reading mode is on, the quest window (text, buttons, rewards) grows: 1 = normal size, 2 = twice as big. No effect while reading mode is off.")
    Stepper(p, "Mode lecture : fond assombri", "Reading mode: darkened background", function() return DB.read.dim end,
        function(v) DB.read.dim = v end, 0.05, 0, 0.9,
        "À quel point l'écran s'assombrit derrière la quête (0 = pas du tout, 0,9 = presque noir).",
        "How dark the screen gets behind the quest (0 = not at all, 0.9 = almost black).")
    Heading(p, "Dans le tchat (un clic) :", "In the chat (one click):")
    Action(p, "Quêtes à rendre", "Quests to turn in", function() CQ.PrintReady() end,
        "Les quêtes finies de ton journal, à rendre.", "The completed quests in your log, to turn in.")
    Action(p, "Où en sont mes chaînes", "My quest chains", function() CQ.PrintChains() end,
        "Où tu en es dans chaque suite de quêtes.", "Where you are in each quest chain.")
    Action(p, "Abandonner les quêtes grises", "Abandon grey quests", function() CQ.AbandonCommand("") end,
        "Les quêtes trop faciles (grises) : l'addon demande avant d'abandonner.",
        "Quests that are too easy (grey): the addon asks before abandoning.")
    Action(p, "Quêtes grises (liste)", "Grey quests (list)", function() CQ.AbandonCommand("liste") end,
        "Juste la liste des quêtes grises, sans rien abandonner.", "Just the list of grey quests, abandoning nothing.")

    ---------------------------------------------------------------- Donjons et fêtes
    p = NewPage("dungeons", "Donjons et fêtes", "Dungeons and festivals", "Les quêtes de chaque donjon, la limite de 5 donjons par heure, la fête du moment.",
        "Each dungeon's quests, the 5 dungeons per hour limit, the current festival.")
    Mod(p, "winterveil")
    Action(p, "Voile d'hiver : voir les quêtes", "Winter Veil: see the quests", function() CQ.WinterVeilOpen() end,
        "La fenêtre des quêtes de la fête : faites, en cours, à faire.", "The festival quests window: done, in progress, to do.")
    Mod(p, "dungeonq")
    Action(p, "Quêtes des donjons : la fenêtre", "Dungeon quests: the window", function() CQ.DungeonQuestsOpen() end,
        "Les quêtes du donjon le plus proche de ton niveau ; les flèches < > changent de donjon.",
        "The quests of the dungeon closest to your level; the < > arrows change dungeon.")
    Action(p, "Accès et clés : la fenêtre", "Attunements and keys: the window", function() CQ.AttuneToggle() end,
        "Donjons et raids : les clés et les quêtes d'accès, cochées toutes seules.",
        "Dungeons and raids: keys and attunement quests, ticked automatically.")
    Mod(p, "inst")

    ---------------------------------------------------------------- Flèches
    Helper(p, "raids", "Raids verrouillés dans l'horloge", "Locked raids in the clock",
        "Dans l'infobulle de l'horloge, avec le temps restant.", "In the clock tooltip, with the time left.")
    p = NewPage("arrows", "Flèches", "Arrows", "Trouver ton chemin : flèche vers la quête, vers ton corps, au sol.",
        "Find your way: arrow to the quest, to your corpse, on the ground.")
    Mod(p, "auto")
    Mod(p, "corpse")
    Mod(p, "ground")
    Toggle(p, "Flèche au sol : clignote en approchant", "Ground arrow: blinks as you get close",
        function() return DB.arrowFeet.blink ~= false end, function(v) DB.arrowFeet.blink = v end,
        "À moins de 500 m, la flèche clignote, de plus en plus vite.", "Within 500 yd, the arrow blinks, faster and faster.")
    Mod(p, "mapcoords")
    Stepper(p, "Flèche en haut de l'écran : taille", "Arrow at the top of the screen: size", function() return DB.nav.scale end,
        function(v) DB.nav.scale = v; if ChillQuestNavArrow then ChillQuestNavArrow:SetScale(v) end end, 0.1, 0.5, 2,
        "La flèche en haut de l'écran (sans TomTom). Sans effet quand la boussole est allumée.", "The arrow at the top of the screen (without TomTom). No effect while the compass is on.")
    Action(p, "Régler la boussole (forme, couleur...)", "Compass settings (shape, color...)",
        Hide(function() CQ.GroundCommand("regler") end),
        "Des boutons pour placer la flèche et choisir sa taille.", "Buttons to place the arrow and choose its size.", true)

    ---------------------------------------------------------------- Combat
    p = NewPage("combat", "Combat", "Combat", "Repérer les monstres (de quête et rares), marquer les cibles.",
        "Spot monsters (quest and rare ones), mark targets.")
    Heading(p, "Monstres de quête", "Quest mobs")
    Mod(p, "mobs")
    Toggle(p, "Mobs de quête : ligne d'infobulle", "Quest mobs: tooltip line", function() return DB.mobs.tip end,
        function(v) DB.mobs.tip = v end,
        "Au survol d'un monstre : pour quelle quête il compte.", "When hovering a monster: which quest it counts for.")
    Toggle(p, "Mobs de quête : rappel des plaques", "Quest mobs: nameplates reminder", function() return DB.mobs.hint ~= false end,
        function(v) DB.mobs.hint = v end,
        "À la connexion, un rappel si les plaques de nom des ennemis sont éteintes (sans elles, pas de mise en évidence).",
        "At login, a reminder if enemy nameplates are off (without them, no highlighting).")
    Toggle(p, "Plaques de nom de tous les ennemis", "Nameplates of all enemies", CQ.AllPlatesShown,
        function(v) CQ.SetAllPlates(v) end,
        "Réglage du jeu : le nom au-dessus de chaque ennemi. Sans lui, les mobs de quête ne peuvent pas être mis en évidence.",
        "Game setting: the name above every enemy. Without it, quest mobs can't be highlighted.")
    Heading(p, "Pendant le combat", "During combat")
    Mod(p, "range")
    Mod(p, "fsr")
    Mod(p, "threat")
    Toggle(p, "Aggro : grande alerte", "Aggro: big alert", function() return DB.threat.aggro ~= false end,
        function(v) DB.threat.aggro = v end,
        "En groupe, un grand texte rouge et un son dès qu'un monstre est sur toi. Rien si tu es tank.",
        "In a group, a big red text and a sound as soon as a monster is on you. Nothing if you are the tank.")
    Action(p, "Aggro : voir l'alerte", "Aggro: see the alert", function() CQ.AggroTest() end,
        "Montre l'alerte une fois, pour voir où elle apparaît.", "Shows the alert once, to see where it appears.")
    Mod(p, "combo")
    Heading(p, "Marques de cible", "Target marks")
    Mod(p, "marks")
    Toggle(p, "Marques : barre horizontale", "Marks: horizontal bar", function() return DB.marks.horizontal end,
        function(v) DB.marks.horizontal = v; CQ.ApplyMarks() end,
        "OUI : les marques en ligne. NON : en colonne.", "YES: marks in a row. NO: in a column.")
    Toggle(p, "Marques : tête de mort en premier", "Marks: skull first", function() return DB.marks.inverted end,
        function(v) DB.marks.inverted = v; CQ.ApplyMarks() end,
        "L'ordre des marques dans la barre.", "The order of the marks in the bar.")
    Stepper(p, "Marques : taille", "Marks: size", function() return DB.marks.scale end,
        function(v) DB.marks.scale = v; CQ.ApplyMarks() end, 0.1, 0.5, 3,
        "Plus petite ou plus grande (de 0,5 à 3).", "Smaller or bigger (from 0.5 to 3).")
    Stepper(p, "Marques : opacité du fond", "Marks: background opacity", function() return DB.marks.alpha end,
        function(v) DB.marks.alpha = v; CQ.ApplyMarks() end, 0.1, 0, 1,
        "Le fond derrière les marques : 0 = invisible, 1 = noir.", "The background behind the marks: 0 = invisible, 1 = black.")
    -- (rares déplacé ici : la page Alertes débordait)
    Heading(p, "Monstres rares", "Rare monsters")
    Mod(p, "rares")
    Toggle(p, "Monstre rare : son", "Rare monster: sound", function() return DB.rares.sound end, function(v) DB.rares.sound = v end,
        "Un son d'alerte quand un monstre rare est repéré (si le son général est allumé).", "A warning sound when a rare monster is spotted (if the general sound is on).")

    ---------------------------------------------------------------- Groupe et buffs
    p = NewPage("group", "Groupe et buffs", "Group and buffs", "Rappel de buffs, debuffs, dissipation du groupe et pings.",
        "Buff reminder, debuffs, group dispel and pings.")
    Heading(p, "Buffs", "Buffs")
    Mod(p, "buffs")
    Stepper(p, "Rappel de buffs : taille", "Buff reminder: size", function() return DB.buffs.scale end,
        function(v) DB.buffs.scale = v; CQ.UpdateBuffs() end, 0.1, 0.5, 3,
        "La taille de l'icône du buff qui manque.", "The size of the missing buff icon.")
    Toggle(p, "Combat sans tes buffs : alerte", "Fighting without your buffs: alert", function() return DB.buffs.combat ~= false end,
        function(v) DB.buffs.combat = v end,
        "Au début d'un combat, un grand message et un son disent quel buff ou bouclier manque.",
        "When a fight starts, a big message and a sound tell which buff or shield is missing.")
    Toggle(p, "Mage : rappeler Barrière de glace", "Mage: remind Ice Barrier", function() return DB.buffs.barrier ~= false end,
        function(v) DB.buffs.barrier = v; CQ.UpdateBuffs() end,
        "Hors combat, l'icône propose Barrière de glace quand le bouclier n'est plus là et que le sort est prêt.",
        "Out of combat, the icon offers Ice Barrier when the shield is gone and the spell is ready.")
    Mod(p, "buffexpire")
    Stepper(p, "Buff qui va finir : prévenir à", "Buff running out: warn at", function() return DB.buffs.expireSec end,
        function(v) DB.buffs.expireSec = v; CQ.CheckExpiringBuffs() end, 30, 30, 300,
        "Combien de secondes avant la fin du buff (pour les buffs d'au moins 5 minutes).", "How many seconds before the buff ends (for buffs of at least 5 minutes).", "%d s")
    Toggle(p, "Buff qui va finir : son", "Buff running out: sound", function() return DB.buffs.expireSound end,
        function(v) DB.buffs.expireSound = v end, "Un petit son avec le message (si le son général est allumé).", "A small sound with the message (if the general sound is on).")
    Heading(p, "Debuffs et dissipation", "Debuffs and dispel")
    Mod(p, "debuffs")
    Mod(p, "decurse")
    Toggle(p, "Dissipation : familiers", "Dispel: pets", function() return DB.decurse.pets end,
        function(v) DB.decurse.pets = v; CQ.UpdateDecurse() end,
        "Une ligne de carrés pour les familiers (chasseur, démoniste...), chacun sous son maître.",
        "A row of squares for pets (hunter, warlock...), each under its owner.")
    Toggle(p, "Dissipation : son", "Dispel: sound", function() return DB.decurse.sound end,
        function(v) DB.decurse.sound = v end,
        "Un son quand un membre du groupe reçoit un debuff que tu peux retirer.",
        "A sound when a group member gets a debuff you can remove.")
    Toggle(p, "Dissipation : gros texte", "Dispel: big text", function() return DB.decurse.shout ~= false end,
        function(v) DB.decurse.shout = v end,
        "Quand un membre du groupe reçoit un debuff que tu peux retirer : son nom en gros au centre de l'écran, et son carré clignote en jaune.",
        "When a group member gets a debuff you can remove: their name in big letters in the middle of the screen, and their square flashes yellow.")
    Stepper(p, "Dissipation : taille", "Dispel: size", function() return DB.decurse.scale end,
        function(v) DB.decurse.scale = v; CQ.UpdateDecurse() end, 0.1, 0.5, 3,
        "La taille des carrés du groupe.", "The size of the group squares.")
    Heading(p, "En groupe", "In a group")
    Mod(p, "pull")
    Stepper(p, "Pull : durée du décompte", "Pull: countdown length", function() return DB.pull.sec or 10 end,
        function(v) DB.pull.sec = v end, 1, 3, 20,
        "Combien de secondes entre le clic sur « Pull » et l'attaque (de 3 à 20).",
        "How many seconds between clicking « Pull » and the attack (from 3 to 20).", "%d s")
    Mod(p, "inspect")
    Mod(p, "give")
    Heading(p, "Pings", "Pings")
    Mod(p, "pings")
    Row(p, "Ping avec", "Ping with", function() return "|cffffd100" .. CQ.PingComboText() .. "|r" end,
        function() CQ.NextPingCombo() end,
        "Un clic : change la touche à tenir avec le clic pour faire un ping.",
        "One click: changes the key to hold with the click to ping.")
    Toggle(p, "Ping sur les barres d'action", "Ping on action bars", function() return DB.ping.actionBars end,
        function(v) DB.ping.actionBars = v; CQ.ApplyPings() end,
        "Le ping marche aussi en cliquant sur un sort de tes barres (pour dire « je l'ai » / « il est prêt »).",
        "Pings also work by clicking a spell on your bars (to say « I have it » / « it's ready »).")

    ---------------------------------------------------------------- Sacs et marchand
    Heading(p, "Entre joueurs", "Between players")
    Helper(p, "ask", "Mage : portail ou eau demandés", "Mage: portal or water requests",
        "Chuchoté « portail Forgefer » ou « de l'eau » : une icône lance le sort, invite et répond.",
        "Whispered \"portal Ironforge\" or \"water\": an icon casts, invites and answers.")
    Helper(p, "roll", "Tirage de butin : mieux que le mien ?", "Loot roll: better than mine?",
        "Pendant Besoin / Cupidité. Le choix reste le tien.", "During Need / Greed. The choice is still yours.")
    Helper(p, "ready", "En entrant dans un donjon : ce qu'il manque", "Entering a dungeon: what is missing",
        "Réparation, place dans les sacs, eau, composants.", "Repair, bag space, water, reagents.")
    Helper(p, "ding", "Niveau gagné : proposer de le dire à la guilde", "Level up: offer to tell the guild",
        "Un bouton pendant 30 secondes ; rien ne part sans clic.", "A button for 30 seconds; nothing is sent without a click.")
    Helper(p, "mates", "Compagnons de route : me prévenir", "Travel companions: tell me",
        "Un message quand tu regroupes avec quelqu'un déjà croisé.", "A message when you group again with someone you know.")
    Action(p, "Compagnons de route : la liste", "Travel companions: the list", function() CQ.MatesToggle() end,
        "Avec qui tu as groupé : une étoile et une note.", "Who you grouped with: a star and a note.")
    p = NewPage("bags", "Sacs et marchand", "Bags and merchant", "Tes sacs, ce que portent tes autres personnages, le marchand et les métiers.",
        "Your bags, what your other characters carry, the merchant and professions.")
    Heading(p, "Sacs", "Bags")
    Mod(p, "bags")
    Toggle(p, "Sacs : rangés par groupes", "Bags: sorted by groups", function() return DB.bags.groups end,
        function(v) DB.bags.groups = v; CQ.ApplyBags() end,
        "OUI : Équipement, Consommables, Quêtes, Métiers, Divers, Gris, puis les places libres. NON : sac par sac. Aussi : bouton en haut de la fenêtre des sacs.",
        "YES: Equipment, Consumables, Quests, Trade goods, Misc, Grey, then free slots. NO: bag by bag. Also: button at the top of the bag window.")
    Toggle(p, "Sacs : groupe « Nouveaux »", "Bags: « New » group", function() return DB.bags.newGroup ~= false end,
        function(v) DB.bags.newGroup = v; CQ.ApplyBags() end,
        "Ce que tu viens de ramasser est montré en tête, jusqu'à la fermeture des sacs.",
        "What you just picked up is shown first, until you close the bags.")
    Toggle(p, "Sacs : places vides en une case", "Bags: free slots as one", function() return DB.bags.compact ~= false end,
        function(v) DB.bags.compact = v; CQ.ApplyBags() end,
        "Une seule case avec le nombre de places libres (avec le rangement par groupes).",
        "A single slot with the number of free slots (when sorted by groups).")
    Toggle(p, "Sacs : sacs spéciaux à part", "Bags: special bags apart", function() return DB.bags.special end,
        function(v) DB.bags.special = v; CQ.ApplyBags() end,
        "OUI : le contenu d'une bourse d'herbes, d'un carquois, d'un sac d'âmes... forme son propre groupe. NON : mêlé aux autres groupes.",
        "YES: the contents of an herb pouch, quiver, soul bag... get their own group. NO: mixed into the other groups.")
    Row(p, "Sacs : colonnes", "Bags: columns", function() return "|cffffd100" .. DB.bags.columns .. "|r" end,
        function() CQ.NextBagColumns() end,
        "Un clic : le nombre de cases par ligne dans la fenêtre des sacs (ou tirer le coin de la fenêtre).",
        "One click: the number of slots per row in the bag window (or drag the window corner).")
    Stepper(p, "Sacs : taille", "Bags: size", function() return DB.bags.scale end,
        function(v) DB.bags.scale = v; CQ.ApplyBags() end, 0.05, 0.5, 2,
        "Plus petite ou plus grande (de 0,5 à 2).", "Smaller or bigger (from 0.5 to 2).")
    Action(p, "Ouvrir les sacs", "Open the bags", Hide(function() CQ.BagsCommand("") end),
        "Ouvre la fenêtre des sacs.", "Opens the bag window.", true)
    Mod(p, "alts")
    Heading(p, "Marchand", "Merchant")
    Mod(p, "repair")
    Mod(p, "junk")
    Mod(p, "gear")
    Heading(p, "Métiers", "Professions")
    Mod(p, "recipes")
    Stepper(p, "Origine des composants : texte", "Reagent sources: text", function() return DB.recipes.size end,
        function(v) DB.recipes.size = v; safe("recettes", CQ.RenderRecipePanel) end, 1, 9, 24,
        "La taille du texte du panneau, à côté de la fenêtre des métiers.", "The text size of the panel next to the professions window.", "%d")
    Stepper(p, "Origine des composants : opacité", "Reagent sources: opacity", function() return DB.recipes.alpha end,
        function(v) DB.recipes.alpha = v; safe("recettes", CQ.RenderRecipePanel) end, 0.1, 0.1, 1,
        "Le fond du panneau : 0,1 = presque transparent, 1 = opaque.", "The panel's background: 0.1 = almost see-through, 1 = opaque.")
    Action(p, "Liste de courses", "Shopping list", function() CQ.ShopPrint() end,
        "Ce qu'il te manque pour les recettes ajoutées avec « + Courses » (sacs, banque et autres personnages comptés).",
        "What you still need for the recipes added with \"+ Shopping\" (bags, bank and other characters counted).")

    ---------------------------------------------------------------- Progression
    p = NewPage("progress", "Progression", "Progression", "Talents, sorts à apprendre, feuille de route et macros.",
        "Talents, spells to learn, route and macros.")
    Mod(p, "talents")
    Mod(p, "route")
    Mod(p, "bars")
    Mod(p, "trainer")
    Toggle(p, "Bouton montre : niveau et prix", "Watch button: level and price", function() return DB.nextLine end,
        function(v) DB.nextLine = v end,
        "OUI : « Niv 24 - 2 po 58 pa » sous l'horloge. NON : juste le niveau.", "YES: « Lvl 24 - 2g 58s » under the clock. NO: just the level.")
    Toggle(p, "Bouton montre : trois niveaux", "Watch button: three levels", function() return DB.nextLevels ~= 1 end,
        function(v) DB.nextLevels = v and 3 or 1 end,
        "Au survol du bouton montre : les sorts des trois prochains niveaux (NON : du prochain seulement).",
        "Hovering the watch button: the spells of the next three levels (NO: the next one only).")
    Heading(p, "Feuille de route", "Route")
    Action(p, "Feuille de route", "Route", Hide(function() CQ.ToggleRoute() end),
        "La fenêtre : quoi faire à ton niveau, où aller, ton build.", "The window: what to do at your level, where to go, your build.",
        false, 0.18, 0.49, 0.29)
    Action(p, "Rappels de mon niveau", "Reminders for my level", function() CQ.PrintRouteReminders() end,
        "Dans le tchat : les rappels pour ton niveau.", "In the chat: the reminders for your level.")
    Action(p, "Zones pour mon niveau", "Zones for my level", function() CQ.PrintRouteZones() end,
        "Dans le tchat : les zones conseillées pour ton niveau.", "In the chat: the zones advised for your level.")
    Action(p, "Créer mes macros de classe", "Create my class macros", function() CQ.MakeAllMacros() end,
        "Crée d'un coup les macros utiles de ta classe (hors combat).", "Creates your class's useful macros at once (out of combat).")
    Heading(p, "Sorts", "Spells")
    Action(p, "Sorts à apprendre", "Spells to learn", function() CQ.PrintLearnable(false, false) end,
        "Ce que ton maître peut t'apprendre maintenant.", "What your trainer can teach you now.")
    Action(p, "Prochains sorts", "Next spells", function() CQ.PrintNextSpells() end,
        "Les sorts des prochains niveaux et leur prix.", "The spells of the next levels and their price.")
    Action(p, "Tous les sorts de la classe", "All class spells", function() CQ.PrintClassCatalog() end,
        "Tous les sorts de ta classe vus chez les maîtres, par niveau.", "Every class spell seen at trainers, by level.")
    Heading(p, "Talents", "Talents")
    Action(p, "Prochain talent", "Next talent", function() CQ.PrintTalents() end,
        "Le prochain point à placer d'après ton build.", "The next point to place according to your build.")
    Action(p, "Changer de build", "Switch build", function() CQ.CycleBuild() end,
        "Passe au build suivant de ta classe.", "Switches to your class's next build.")
    Action(p, "Liste des builds", "Build list", function() CQ.PrintTalentBuilds() end,
        "Les builds connus pour ta classe.", "The known builds for your class.")
    Action(p, "Importer un build", "Import a build", Hide(function() CQ.ImportBuildBox() end),
        "Colle un lien du calculateur Icy Veins.", "Paste an Icy Veins calculator link.")
    Action(p, "Enregistrer mon arbre", "Save my tree", function() CQ.SaveTalentTree() end,
        "Garde l'arbre de ce personnage, pour tes autres personnages.", "Keeps this character's tree, for your other characters.")
    Action(p, "Exporter mon arbre", "Export my tree", Hide(function() CQ.ExportTalents() end),
        "Ton arbre en texte, à copier.", "Your tree as text, to copy.")

    ---------------------------------------------------------------- Alertes
    p = NewPage("alerts", "Alertes", "Alerts", "Être prévenu à temps : un message, un son, et un grand texte à l'écran.",
        "Be warned in time: a message, a sound, and big text on the screen.")
    Mod(p, "durability")
    Mod(p, "bagsfull")
    Mod(p, "reagents")
    Mod(p, "mage")
    Stepper(p, "Mage : eau invoquée, minimum", "Mage: conjured water, minimum", function() return DB.alerts.waterMin end,
        function(v) DB.alerts.waterMin = v end, 5, 5, 80,
        "Prévenir quand il te reste moins d'eau invoquée que ce nombre.", "Warn when you have less conjured water than this.")
    Stepper(p, "Mage : nourriture invoquée, minimum", "Mage: conjured food, minimum", function() return DB.alerts.foodMin end,
        function(v) DB.alerts.foodMin = v end, 5, 5, 80,
        "Prévenir quand il te reste moins de nourriture invoquée que ce nombre.", "Warn when you have less conjured food than this.")
    Mod(p, "tracking")
    Mod(p, "shot")
    Heading(p, "Dans le tchat (un clic) :", "In the chat (one click):")
    Action(p, "État des alertes", "Alerts status", function() CQ.AlertsCommand("") end,
        "Quelles alertes sont allumées.", "Which alerts are on.")

    ---------------------------------------------------------------- Tchat
    Heading(p, "En jouant", "While playing")
    Helper(p, "gear", "Alerte : mauvais équipement en combat", "Warning: wrong gear in combat",
        "Canne à pêche en main ou carotte encore équipée.", "Fishing pole in hand or carrot still equipped.")
    Helper(p, "hearth", "Rappel du foyer dans une auberge", "Hearth reminder at an inn",
        "Dans une auberge loin de ton foyer, une fois par endroit.", "At an inn far from your hearth, once per place.")
    Helper(p, "mailexp", "Courrier qui va expirer", "Mail about to expire",
        "Objets ou argent à moins de 3 jours, vu à ta dernière visite à la boîte.", "Items or money under 3 days, as seen on your last mailbox visit.")
    p = NewPage("chat", "Tchat", "Chat", "Copier, liens web, couleurs, canaux courts, heure (si Prat est chargé, il garde la main).",
        "Copy, web links, colours, short channels, time (if Prat is loaded, it stays in charge).")
    local function ChatToggle(key, fr, en, tfr, ten)
        Toggle(p, fr, en, function() return DB.chat[key] end, function(v) DB.chat[key] = v; CQ.ApplyChat() if CQ.ChatPlusApply then CQ.ChatPlusApply() end end, tfr, ten)
    end
    Heading(p, "Confort", "Comfort")
    ChatToggle("copy", "Bouton copier", "Copy button", "Une petite icône en haut à droite de chaque fenêtre de tchat : son texte, prêt à copier.",
        "A small icon at the top right of each chat window: its text, ready to copy.")
    ChatToggle("urls", "Liens web cliquables", "Clickable web links", "Les adresses web deviennent des liens bleus : un clic pour les copier.",
        "Web addresses become blue links: one click to copy them.")
    ChatToggle("classColors", "Noms en couleur de classe", "Names in class colours", "Réglage du jeu : le nom des joueurs dans la couleur de leur classe.",
        "Game setting: player names in their class colour.")
    ChatToggle("short", "Canaux courts", "Short channels", "[1. Général - Hurlevent] devient [G] (les nouveaux messages).",
        "[1. General - Stormwind] becomes [G] (new messages).")
    ChatToggle("time", "Heure devant les messages", "Time before messages", "Réglage du jeu : l'heure (14:05) devant chaque message.",
        "Game setting: the time (14:05) before each message.")
    ChatToggle("arrows", "Flèches sans Alt", "Arrows without Alt", "Dans la zone de saisie, les flèches déplacent le curseur et rappellent tes messages, sans tenir Alt.",
        "In the input box, arrows move the cursor and recall your messages, without holding Alt.")
    ChatToggle("tab", "Tab complète les pseudos", "Tab completes names",
        "Tape le début d'un pseudo puis Tab : ChillQuest le complète (gens qui ont parlé, groupe, guilde, amis). Tab encore : le suivant.",
        "Type the start of a name then Tab: ChillQuest completes it (people who spoke, group, guild, friends). Tab again: the next one.")
    Heading(p, "Discuter au clavier", "Chatting with the keyboard")
    ChatToggle("replyInfo", "Chuchotement : « Réponse à... »", "Whisper: \"Reply to...\"",
        "Au-dessus de la zone de saisie : à qui tu réponds, son dernier message et depuis quand.",
        "Above the input box: who you're replying to, their last message and how long ago.")
    ChatToggle("chanTab", "Tab (zone vide) : canal suivant", "Tab (empty box): next channel",
        "Dire, Groupe, Raid, Guilde, puis les derniers à t'avoir chuchoté. Une bande de la couleur du canal à gauche de la zone.",
        "Say, Party, Raid, Guild, then the last people who whispered to you. A strip in the channel's colour on the left of the box.")
    ChatToggle("bigInput", "Zone de saisie plus grosse", "Bigger input box",
        "Texte plus gros, et un compteur quand tu approches des 255 caractères.", "Bigger text, and a counter when you get close to 255 characters.")
    ChatToggle("history", "Garder mes messages", "Keep my messages",
        "Flèche haut rappelle tes derniers messages, même après un /reload.", "Up arrow recalls your last messages, even after a /reload.")
    ChatToggle("fix", "Remettre les accents (ca → ça)", "Put accents back (French)",
        "En tapant : ca, deja, voila, tres, apres, meme... deviennent ça, déjà, voilà, très, après, même.",
        "While typing (French only): ca, deja, voila... become ça, déjà, voilà...")
    ChatToggle("quick", "Réponses rapides", "Quick replies",
        "Un chiffre puis Tab (« 2 » + Tab = « J'arrive ! »), ou le petit bouton dans la zone de saisie. La liste se modifie depuis ce bouton.",
        "A digit then Tab (\"2\" + Tab = \"On my way!\"), or the small button in the input box. Edit the list from that button.")
    Heading(p, "Mieux qu'au micro", "Better than voice chat")
    ChatToggle("talk", "Conversations", "Conversations",
        "Une fenêtre façon messagerie : une conversation par joueur qui t'a chuchoté, gardée d'une session à l'autre (icône lettre sous l'horloge).",
        "A messenger-like window: one conversation per player who whispered to you, kept from one session to the next (letter icon under the clock).")
    Action(p, "Ouvrir mes conversations", "Open my conversations", Hide(function() CQ.TalkToggle() end),
        "Tes chuchotements reçus et envoyés, par joueur.", "Your whispers received and sent, per player.")
    ChatToggle("missed", "Messages manqués", "Missed messages",
        "Pendant un combat, un chargement ou une absence : chuchotements, groupe et ton nom cité sont gardés, puis montrés au retour.",
        "During a fight, a loading screen or while away: whispers, group and your name mentioned are kept, then shown when you're back.")
    ChatToggle("toast", "Bulle de réponse aux chuchotements", "Whisper reply bubble",
        "Quand on te chuchote : Oui, Non, J'arrive !, Après le combat ! en un clic, même en plein combat.",
        "When someone whispers to you: Yes, No, On my way!, After this fight! in one click, even mid-fight.")
    ChatToggle("speakWhisper", "Lire les chuchotements à voix haute", "Read whispers aloud",
        "La voix du jeu (celle de Windows) lit le message : tu l'entends sans quitter l'action des yeux.",
        "The game's voice (Windows's) reads the message: you hear it without looking away from the action.")
    Toggle(p, "Lire aussi le groupe à voix haute", "Also read the group aloud", function() return DB.chat.speakGroup == true end,
        function(v) DB.chat.speakGroup = v end,
        "Les messages du groupe, du raid et de l'instance.", "Party, raid and instance messages.")
    Action(p, "Tester la voix", "Test the voice", function() CQ.ChatSpeakTest() end,
        "Une phrase lue à voix haute, pour vérifier le son.", "A sentence read aloud, to check the sound.")
    ChatToggle("here", "Bouton « je suis ici »", "\"I'm here\" button",
        "Dans la zone de saisie : ta position (zone et coordonnées), avec un repère sur la carte quand le jeu le permet.",
        "In the input box: your position (zone and coordinates), with a map pin when the game allows it.")
    ChatToggle("whoTip", "Infos en survolant un nom", "Info when hovering a name",
        "Dans le tchat : classe, niveau, zone, guilde, ami, et votre dernier échange.",
        "In the chat: class, level, zone, guild, friend, and your last exchange.")
    ChatToggle("linkTip", "Bulle en survolant un objet", "Tooltip when hovering an item",
        "Dans le tchat : objet, sort ou quête survolé, avec le prix de vente. Un clic donne aussi Wowhead.",
        "In the chat: hovered item, spell or quest, with its vendor price. A click also offers Wowhead.")
    Action(p, "Mots qui me préviennent", "Words that alert me", Hide(function() CQ.ChatKeywordsEditor() end),
        "Comme ton nom : « Gnomeregan », « tank »... passent en orange avec un petit son.",
        "Like your name: \"Gnomeregan\", \"tank\"... turn orange with a small sound.")
    ChatToggle("scroll", "Maj + molette", "Shift + wheel", "Maj + molette : tout en haut ou tout en bas du tchat.",
        "Shift + wheel: to the very top or bottom of the chat.")
    ChatToggle("lines", "Garder 1000 lignes", "Keep 1000 lines", "Plus de messages gardés pour remonter le tchat (à la prochaine connexion).",
        "More messages kept to scroll back (from the next login).")
    Heading(p, "Messages", "Messages")
    ChatToggle("levels", "Niveau des joueurs", "Players' level", "Le niveau devant le nom ([40:Agla]), en couleur de difficulté : ta guilde, ton groupe, tes amis et les joueurs ciblés ou survolés.",
        "The level before the name ([40:Agla]), in difficulty colour: your guild, group, friends and players you target or hover.")
    ChatToggle("mention", "Ton nom cité", "Your name mentioned", "Quand quelqu'un écrit ton nom : il passe en orange, avec un petit son.",
        "When someone writes your name: it turns orange, with a small sound.")
    ChatToggle("whisperSound", "Son des chuchotements", "Whisper sound", "Un petit son quand on te chuchote.", "A small sound when someone whispers to you.")
    Heading(p, "Anti-spam", "Anti-spam")
    ChatToggle("spam", "Cacher les vendeurs d'or", "Hide gold sellers",
        "Les pubs pour de l'or ou du « boost » contre de l'argent (un site ou un prix en euros ET un mot de vente). Jamais ta guilde, tes amis ni ton groupe.",
        "Ads for gold or \"boosts\" for real money (a website or a real-money price AND a selling word). Never your guild, friends or group.")
    ChatToggle("repeats", "Cacher les messages répétés", "Hide repeated messages",
        "Le même message du même joueur, répété dans la minute (canaux publics, dire, crier).",
        "The same message from the same player, repeated within a minute (public channels, say, yell).")
    Action(p, "Voir les messages cachés", "See hidden messages", function() CQ.ShowChatHidden() end,
        "Ce que le filtre a caché depuis la connexion, pour vérifier qu'il ne cache rien d'important.",
        "What the filter hid since login, to check it hides nothing important.")

    ---------------------------------------------------------------- Tchat : apparence
    p = NewPage("chatlook", "Tchat : apparence", "Chat: look", "Police, taille, contour, ombre, espace entre les lignes.",
        "Font, size, outline, shadow, line spacing.")
    Stepper(p, "Taille de police du tchat", "Chat font size", function() return DB.chat.fontSize end,
        function(v) DB.chat.fontSize = v; CQ.ApplyChat() end, 1, 0, 32,
        "0 : la taille réglée dans le jeu. Sinon, la taille de toutes les fenêtres de tchat.",
        "0: the size set in the game. Otherwise, the size of every chat window.", "%d")
    Row(p, "Police", "Font", function()
            for _, f in ipairs(CQ.CHAT_FONTS) do if f[1] == (DB.chat.font or "game") then return "|cffffd100" .. T(f[2], f[3]) .. "|r" end end
            return "?"
        end,
        function()
            local list, cur = CQ.CHAT_FONTS, 1
            for i, f in ipairs(list) do if f[1] == (DB.chat.font or "game") then cur = i end end
            DB.chat.font = list[cur % #list + 1][1]
            CQ.ApplyChat()
        end,
        "Un clic : la police suivante (celles livrées avec le jeu).", "One click: the next font (those shipped with the game).")
    Row(p, "Contour des lettres", "Letter outline", function()
            for _, o in ipairs(CQ.CHAT_OUTLINES) do if o[1] == DB.chat.outline then return "|cffffd100" .. T(o[2], o[3]) .. "|r" end end
            return "|cffffd100" .. T("Celui du jeu", "Game's") .. "|r"
        end,
        function()
            local list, cur = CQ.CHAT_OUTLINES, 0
            for i, o in ipairs(list) do if o[1] == DB.chat.outline then cur = i end end
            DB.chat.outline = list[cur % #list + 1][1]
            CQ.ApplyChat()
        end,
        "Un clic : aucun, fin, épais.", "One click: none, thin, thick.")
    Toggle(p, "Ombre des lettres", "Letter shadow", function() return DB.chat.shadow ~= false end,
        function(v) DB.chat.shadow = v; CQ.ApplyChat() end, "Une petite ombre derrière les lettres : plus lisible sur fond clair.",
        "A small shadow behind letters: easier to read on a bright background.")
    Stepper(p, "Espace entre les lignes", "Line spacing", function() return DB.chat.spacing or 0 end,
        function(v) DB.chat.spacing = v; CQ.ApplyChat() end, 1, 0, 10,
        "En pixels. (Le jeu ne permet pas de régler l'espace entre les lettres.)",
        "In pixels. (The game doesn't allow changing the space between letters.)", "%d")
    Toggle(p, "Messages qui restent", "Messages stay", function() return DB.chat.noFade end,
        function(v) DB.chat.noFade = v; CQ.ApplyChat() end, "OUI : les messages ne s'effacent plus au bout d'un moment.",
        "YES: messages no longer fade out after a while.")
    Toggle(p, "Cacher les boutons du tchat", "Hide chat buttons", function() return DB.chat.hideButtons end,
        function(v) DB.chat.hideButtons = v; CQ.ApplyChat() end, "Les boutons sur le côté du tchat (menu, canaux, amis) deviennent invisibles.",
        "The buttons beside the chat (menu, channels, friends) become invisible.")

    ---------------------------------------------------------------- Interface (les petits addons absorbés)
    p = NewPage("ui", "Interface", "Interface", "Fenêtres du jeu, Alt + clic sur les objets, score des objets, export SimulationCraft.",
        "Game windows, Alt + click on items, item score, SimulationCraft export.")
    Heading(p, "Fenêtres du jeu", "Game windows")
    Mod(p, "move")
    Toggle(p, "Garder la place des fenêtres", "Keep window places", function() return DB.move.keep end, function(v) DB.move.keep = v end,
        "Oui : les fenêtres gardent leur place d'une connexion à l'autre. Non : jusqu'à la déconnexion.",
        "Yes: windows keep their place from one login to the next. No: until you log out.")
    Toggle(p, "Fenêtres : par l'ancre seulement", "Windows: anchor only", function() return DB.move.shift end, function(v) DB.move.shift = v end,
        "Oui : il faut tenir Maj pour déplacer une fenêtre (pas de déplacement par erreur).",
        "Yes: hold Shift to move a window (no moving by mistake).")
    Heading(p, "Objets et carte", "Items and map")
    Mod(p, "salvage")
    Mod(p, "mappins")
    Toggle(p, "Carte : niveaux des zones", "Map: zone levels", function() return DB.mappins.levels ~= false end,
        function(v) DB.mappins.levels = v; CQ.RefreshMapOverlay() end,
        "Sur la carte du monde : les niveaux de chaque zone, en vert si elle est pour toi.",
        "On the world map: each zone's levels, green if it suits you.")
    Toggle(p, "Carte : bateaux et tram", "Map: boats and tram", function() return DB.mappins.boats ~= false end,
        function(v) DB.mappins.boats = v; CQ.RefreshMapOverlay() end,
        "Sur la carte du monde : les quais des bateaux, zeppelins et du tram (positions approximatives).",
        "On the world map: boat, zeppelin and tram docks (approximate positions).")
    Mod(p, "score")
    Row(p, "Score : spécialisation", "Score: specialization", function() return "|cffffd100" .. CQ.ScoreSpecName(DB.score.spec or 0) .. "|r" end,
        function() DB.score.spec = ((DB.score.spec or 0) + 1) % 4 end,
        "Un clic : le score pour les trois spécialisations de ta classe, ou pour une seule.",
        "One click: the score for all three specializations of your class, or just one.")
    Toggle(p, "Quête rendue : récompense conseillée", "Quest turn-in: advised reward", function() return DB.score.reward ~= false end,
        function(v) DB.score.reward = v end,
        "À la fin d'une quête à choix : la récompense qui améliore le plus ton équipement pour ta spé est encadrée en vert ; sinon celle qui se vend le plus cher, en jaune.",
        "When finishing a quest with a choice: the reward that improves your gear the most for your spec gets a green frame; otherwise the one that sells for the most, in yellow.")
    Heading(p, "Partager et importer", "Share and import")
    Action(p, "Export SimulationCraft", "SimulationCraft export", function() CQ.SimcCommand() end,
        "Le texte de ton personnage (talents, équipement) à coller dans SimulationCraft ou Raidbots (/chill simc).",
        "Your character's text (talents, gear) to paste into SimulationCraft or Raidbots (/chill simc).", true)
    Action(p, "Partager mes réglages", "Share my settings", function() CQ.ShowExportSettings() end,
        "Un code à copier (Ctrl+C) : un ami le colle avec « Importer des réglages » et retrouve ta configuration.",
        "A code to copy (Ctrl+C): a friend pastes it with \"Import settings\" and gets your setup.")
    Action(p, "Importer des réglages", "Import settings", function() CQ.ShowImportSettings() end,
        "Coller le code d'un ami (ou de ton autre compte).", "Paste a friend's code (or your other account's).")
    Toggle(p, "Bords animés des fenêtres", "Animated window edges", function()
        for _, style in pairs(DB.edges or {}) do if style ~= 1 then return true end end
        return DB.newsEdge ~= 1
    end,
        function(v)
            if v then
                DB.newsEdge, DB.edges = DB.edgeLast, DB.edgesLast
                if DB.newsEdge == 1 then DB.newsEdge = 2 end
            else
                DB.edgeLast, DB.edgesLast = DB.newsEdge, DB.edges
                DB.newsEdge, DB.edges = 1, nil
            end
            if CQ.ApplyEdges then CQ.ApplyEdges() end
        end,
        "Braises ou éclairs, à choisir fenêtre par fenêtre avec son bouton. NON : aucune animation.",
        "Embers or lightning, chosen window by window with its button. NO: no animation.")
    Action(p, "Guide et nouveautés", "Guide and news", function() CQ.ShowNews("guide") end,
        "La fenêtre « Premiers pas » et « Nouveautés ». Elle revient toute seule à chaque nouvelle version.",
        "The « Getting started » and « What's new » window. It comes back with each new version.")
    Action(p, "Fenêtre d'accueil", "Welcome window", function() ShowWelcome() end,
        "Rouvre le choix du premier lancement : tout, l'essentiel ou le minimum.",
        "Reopens the first-launch choice: everything, the essentials or the minimum.")

    Heading(p, "Confort", "Comfort")
    Mod(p, "noduel")
    Mod(p, "farcam")

    ---------------------------------------------------------------- Minicarte (demandé le 20/12)
    p = NewPage("minimap", "Minicarte", "Minimap", "Ta minicarte : rotation, points cardinaux, boutons des addons.",
        "Your minimap: rotation, compass points, addon buttons.")
    Toggle(p, "Minicarte : tourne avec toi", "Minimap: turns with you", function() return GetCVar and GetCVar("rotateMinimap") == "1" end,
        function(v)
            if CQ.HudShown and CQ.HudShown() then CQ.ToggleHud(false) end      -- le HUD remettrait l'ancien réglage en se fermant
            if SetCVar then SetCVar("rotateMinimap", v and "1" or "0") end
            if Minimap_UpdateRotationSetting then pcall(Minimap_UpdateRotationSetting) end
            if CQ.RefreshMinimapLetters then CQ.RefreshMinimapLetters() end
        end,
        "Réglage du jeu : OUI = le haut de ta minicarte est toujours devant toi. NON = le nord en haut. (Le HUD a son propre réglage.)",
        "Game setting: YES = the top of your minimap is always in front of you. NO = north on top. (The HUD has its own setting.)")
    Toggle(p, "Minicarte : lettres N, E, S, O", "Minimap: N, E, S, W letters", function() return DB.hud.mmLetters ~= false end,
        function(v) DB.hud.mmLetters = v; CQ.RefreshMinimapLetters() end,
        "Les points cardinaux sur le bord de ta minicarte (ils tournent avec elle si elle tourne).",
        "The compass points on the edge of your minimap (they turn with it if it turns).")
    Mod(p, "minimap")
    Heading(p, "Tiroir des addons", "Addon drawer")
    Mod(p, "minibag")
    Stepper(p, "Tiroir : boutons par ligne", "Drawer: buttons per row", function() return DB.minibag.perRow end,
        function(v) DB.minibag.perRow = v; CQ.UpdateMinibag() end, 1, 1, 12,
        "Combien de boutons d'addons côte à côte dans le tiroir.", "How many addon buttons side by side in the drawer.", "%d")
    Toggle(p, "Tiroir : aussi le bouton ChillQuest", "Drawer: ChillQuest's button too", function() return DB.minibag.own end,
        function(v) DB.minibag.own = v; CQ.UpdateMinibag() end,
        "Range aussi le bouton ChillQuest dans le tiroir (/reload pour le ressortir).", "Also puts ChillQuest's button in the drawer (/reload to take it out).")
    Toggle(p, "Tiroir : dans l'horloge", "Drawer: in the clock", function() return DB.minibag.clock ~= false end,
        function(v) DB.minibag.clock = v; CQ.UpdateMinibag() end,
        "OUI : le bouton du tiroir est dans l'horloge, en haut à gauche. NON : au bord de la minicarte (ancre au coin).",
        "YES: the drawer button sits in the clock, top left. NO: at the edge of the minimap (corner anchor).")

    ---------------------------------------------------------------- HUD de récolte
    p = NewPage("hud", "HUD de récolte", "Gathering HUD", "La minicarte en grand au milieu de l'écran, pour les plantes et les filons.",
        "The minimap, big in the middle of the screen, for herbs and veins.")
    Heading(p, "HUD de récolte", "Gathering HUD")
    Action(p, "Allumer / éteindre le HUD", "Turn the HUD on / off", function() CQ.ToggleHud() end,
        "La minicarte en grand et transparente au centre de l'écran : plantes et filons sans quitter le jeu des yeux (/chill hud, ou une touche).",
        "The minimap, big and transparent in the middle of the screen: herbs and veins without looking away (/chill hud, or a key).")
    Action(p, "Touche du HUD...", "HUD key...", function() if CQ.OpenKeybindings then CQ.OpenKeybindings() end end,
        "Choisir une touche pour le HUD dans les raccourcis du jeu (AddOns > ChillQuest).", "Pick a key for the HUD in the game's key bindings (AddOns > ChillQuest).")
    Toggle(p, "HUD : la carte tourne avec toi", "HUD: map turns with you", function() return DB.hud.rotate end,
        function(v) DB.hud.rotate = v; if CQ.HudShown() then CQ.ToggleHud(false) CQ.ToggleHud(true) end end,
        "Oui : le haut du HUD est toujours devant toi. Non : le nord en haut.", "Yes: the top of the HUD is always in front of you. No: north on top.")
    Stepper(p, "HUD : taille", "HUD: size", function() return DB.hud.size end, function(v) DB.hud.size = v; CQ.UpdateHud() end, 0.05, 0.4, 1,
        "La part de l'écran que prend le HUD (0,8 = 80 % de la hauteur).", "How much of the screen the HUD takes (0.8 = 80% of the height).")
    Stepper(p, "HUD : zoom de la carte", "HUD: map zoom", function() return DB.hud.scale end, function(v) DB.hud.scale = v; CQ.UpdateHud() end, 0.1, 0.5, 3,
        "Plus grand = les points (plantes, filons) plus gros et plus espacés.", "Bigger = the dots (herbs, veins) larger and more spread out.")
    Toggle(p, "Cercle au sol : lettres N, E, S, O", "Ground circle: N, E, S, W letters", function() return DB.hud.groundLetters ~= false end,
        function(v) DB.hud.groundLetters = v end,
        "Les points cardinaux autour du cercle sous tes pieds.", "The compass points around the circle under your feet.")
    Toggle(p, "HUD : lettres N, E, S, O", "HUD: N, E, S, W letters", function() return DB.hud.cardinal end, function(v) DB.hud.cardinal = v end,
        "Les points cardinaux autour du HUD.", "The compass points around the HUD.")
    Toggle(p, "HUD : coordonnées", "HUD: coordinates", function() return DB.hud.coords end, function(v) DB.hud.coords = v end,
        "Ta position (x, y) au centre du HUD.", "Your position (x, y) in the middle of the HUD.")
    Stepper(p, "HUD : opacité de la carte", "HUD: map opacity", function() return DB.hud.alpha end, function(v) DB.hud.alpha = v; CQ.UpdateHud() end, 0.1, 0, 1,
        "0 : seuls les points (plantes, filons, groupe) se voient. 1 : la carte entière.", "0: only the dots (herbs, veins, group) show. 1: the whole map.")

    Heading(p, "Plantes et filons", "Herbs and veins")
    Mod(p, "gather")
    Toggle(p, "Plantes et filons : minicarte", "Herbs and veins: minimap", function() return DB.gather.mini ~= false end,
        function(v) DB.gather.mini = v; CQ.GatherRefresh() end,
        "Les plantes et filons déjà récoltés apparaissent aussi sur la minicarte.", "Herbs and veins you already gathered also show on the minimap.")
    Toggle(p, "Plantes et filons : repères creux", "Herbs and veins: hollow markers", function() return DB.gather.hollow ~= false end,
        function(v) DB.gather.hollow = v; CQ.GatherRefresh() end,
        "OUI : un anneau (vert : plante, orange : filon), on voit au milieu si elle est là. NON : une image.",
        "YES: a ring (green: herb, orange: vein), you can see in the middle if it is there. NO: a picture.")
    Stepper(p, "Plantes et filons : points sur la minicarte", "Herbs and veins: minimap points", function() return DB.gather.miniMax or 15 end,
        function(v) DB.gather.miniMax = v; CQ.GatherRefresh() end, 5, 5, 40,
        "Seulement les plus proches, ce nombre au plus (celles cueillies il y a moins de 10 min restent très pâles).",
        "Only the nearest ones, at most this many (those gathered less than 10 min ago stay very faint).", "%d")
    Toggle(p, "Plantes et filons : clignotement lent", "Herbs and veins: slow blink", function() return DB.gather.blink ~= false end,
        function(v) DB.gather.blink = v; CQ.GatherRefresh() end,
        "Les points de la minicarte clignotent doucement : on voit dessous les vraies plantes et filons du pistage du jeu.",
        "Minimap points blink slowly: you see the game's real tracked herbs and veins underneath.")
    Toggle(p, "Plantes et filons : partager avec la guilde", "Herbs and veins: share with the guild", function() return DB.gather.share ~= false end,
        function(v) DB.gather.share = v end,
        "Tes nouvelles récoltes sont envoyées aux membres de ta guilde qui ont ChillQuest, et tu reçois les leurs (en vert sur la carte).",
        "Your new gathering spots are sent to guild members who have ChillQuest, and you get theirs (green on the map).")
    Action(p, "Envoyer mes récoltes à la guilde", "Send my gathering spots to the guild", function() CQ.GatherShareAll() end,
        "Toutes les plantes et tous les filons que tu as notés, d'un coup, pour remplir les cartes de ta guilde.",
        "Every herb and vein you recorded, all at once, to fill your guild's maps.")
    Toggle(p, "Plantes et filons : lire GatherMate2", "Herbs and veins: read GatherMate2", function() return DB.gather.gm ~= false end,
        function(v) DB.gather.gm = v; CQ.GatherRefresh() end,
        "Si GatherMate2 et GatherMate2_Data sont installés, leurs emplacements s'affichent aussi (un peu pâles). Rien n'est recopié dans ChillQuest.",
        "If GatherMate2 and GatherMate2_Data are installed, their spots show too (a bit faded). Nothing is copied into ChillQuest.")


    ---------------------------------------------------------------- Petits plus (Plumber)
    p = NewPage("plus", "Butin et familier", "Loot and pet", "Ramassage rapide, liste du butin, bonheur du familier, objets de quête.",
        "Fast looting, loot list, pet happiness, quest items.")
    Heading(p, "Butin", "Loot")
    Mod(p, "loot")
    Toggle(p, "Butin : ramassage éclair", "Loot: instant pickup", function() return DB.loot.fast end, function(v) DB.loot.fast = v end,
        "Oui : tout est pris d'un coup, sans attendre l'ouverture de la fenêtre de butin.", "Yes: everything is taken at once, without waiting for the loot window.")
    Toggle(p, "Butin : toujours tout ramasser", "Loot: always take everything", function() return DB.loot.force end, function(v) DB.loot.force = v end,
        "Oui : tout est ramassé même sans le ramassage automatique du jeu (la touche du jeu qui l'inverse reste valable).",
        "Yes: everything is looted even without the game's auto loot (the game's key that reverses it still works).")
    Toggle(p, "Butin : liste de ce qui est ramassé", "Loot: list of what you pick up", function() return DB.loot.list end, function(v) DB.loot.list = v end,
        "Une petite liste à côté du personnage : icône, nom et quantité de ce qui vient d'être ramassé.",
        "A small list next to your character: icon, name and quantity of what you just picked up.")
    Toggle(p, "Butin : objet spécial à garder", "Loot: special item to keep", function() return DB.loot.special ~= false end,
        function(v) DB.loot.special = v end,
        "Alerte quand tu ramasses un objet unique qu'on peut utiliser ; les sacs le rangent avec les quêtes.",
        "Alert when you pick up a unique item you can use; the bags file it with quest items.")
    Action(p, "Essayer la liste", "Try the list", function()
        CQ.LootFeedAdd(T("Lin", "Linen Cloth"), 132889, 1, 3)
        CQ.LootFeedAdd(T("Épée de démonstration", "Demo sword"), 135274, 3, 1)
    end, "Montre la liste avec deux objets pour la placer (ancre au coin).", "Shows the list with two items so you can place it (corner anchor).", true)
    Heading(p, "Familier et infobulles", "Pet and tooltips")
    Mod(p, "pet")
    Mod(p, "questtip")
    Toggle(p, "Infobulle : où se procurer un objet", "Tooltip: where to get an item", function() return DB.whereTip ~= false end,
        function(v) DB.whereTip = v end,
        "Composants, consommables... : qui le vend et sur quoi il tombe (ce que tu as vu, et Questie).",
        "Reagents, consumables...: who sells it and what drops it (what you have seen, and Questie).")
    Heading(p, "Danger", "Danger")
    Mod(p, "danger")
    Toggle(p, "Sors de là : son", "Get out: sound", function() return DB.danger.sound end, function(v) DB.danger.sound = v end,
        "Un son en plus du message à l'écran.", "A sound on top of the on-screen message.")
    Stepper(p, "Sors de là : vie perdue en 2 s", "Get out: health lost in 2 s", function() return DB.danger.drop end, function(v) DB.danger.drop = v end, 5, 5, 50,
        "Le pourcentage de vie perdu en 2 secondes, à l'arrêt, qui déclenche l'alarme.", "The share of health lost in 2 seconds, standing still, that sets off the alarm.", "%d %%")
    Action(p, "Essayer l'alarme", "Try the alarm", function() CQ.DangerTest() end, "Fait sonner l'alarme une fois.", "Sounds the alarm once.", true)
    Heading(p, "Survie", "Survival")
    Toggle(p, "Survie : respiration et fatigue", "Survival: breath and fatigue", function() return DB.surv.breath end,
        function(v) DB.surv.breath = v end,
        "Alarme quand il reste 20 puis 8 secondes sous l'eau, ou en eaux profondes.",
        "Alarm with 20 then 8 seconds left under water, or in deep water.")
    Toggle(p, "Survie : ennemi dangereux", "Survival: dangerous enemy", function() return DB.surv.foe end,
        function(v) DB.surv.foe = v end,
        "Avertit quand tu cibles un élite ou un monstre d'au moins 4 niveaux de plus que toi.",
        "Warns when you target an elite or a monster at least 4 levels above you.")
    Toggle(p, "Survie : élite repéré de loin", "Survival: elite spotted from afar", function() return DB.surv.near end,
        function(v) DB.surv.near = v end,
        "La même alerte dès que sa barre de vie apparaît, avant de le cibler (hors donjon).",
        "The same alert as soon as its health bar appears, before you target it (outside dungeons).")
    Toggle(p, "Survie : quête dangereuse", "Survival: dangerous quest", function() return DB.surv.quest end,
        function(v) DB.surv.quest = v end,
        "Avertit quand tu acceptes une quête de groupe, ou d'au moins 4 niveaux de plus que toi.",
        "Warns when you accept a group quest, or one at least 4 levels above you.")
    Toggle(p, "Survie : prêt à repartir", "Survival: ready to go", function() return DB.surv.full end,
        function(v) DB.surv.full = v end,
        "Un son quand ta vie et ta mana sont pleines pendant que tu manges ou bois.",
        "A sound when your health and mana are full while you eat or drink.")
    Toggle(p, "Survie : avant de partir", "Survival: before you leave", function() return DB.surv.town end,
        function(v) DB.surv.town = v end,
        "En quittant une ville ou une auberge, rappelle s'il te manque une potion de soins ou un bandage.",
        "When you leave a town or an inn, reminds you if you lack a healing potion or a bandage.")

    ---------------------------------------------------------------- Consommables et métiers
    p = NewPage("conso", "Consommables et métiers", "Consumables and crafting", "Barre des consommables, macro manger / boire, et ce que valent tes objets (prix, profit, désenchantement).",
        "Consumables bar, eat / drink macro, and what your items are worth (prices, profit, disenchanting).")
    Heading(p, "Consommables", "Consumables")
    Mod(p, "cons")
    Mod(p, "foodmacro")
    Action(p, "Prendre la macro CQ Repas", "Pick up the CQ Repas macro", function() CQ.PickupFoodMacro() end,
        "La macro « manger / boire » sous la souris : pose-la sur une barre d'action.",
        "The « eat / drink » macro on your cursor: drop it on an action bar.")
    Toggle(p, "Mage : boutons d'invocation", "Mage: conjure buttons", function() return DB.cons.mage end, function(v) DB.cons.mage = v; CQ.UpdateConsBar() end,
        "Ajoute Invocation d'eau et de nourriture (plus haut rang connu) à la barre.", "Adds Conjure Water and Food (highest known rank) to the bar.")
    Toggle(p, "Barre : pierre de foyer", "Bar: hearthstone", function() return DB.cons.hearth end, function(v) DB.cons.hearth = v; CQ.UpdateConsBar() end,
        "Ajoute ta pierre de foyer à la barre, avec sa recharge.", "Adds your hearthstone to the bar, with its cooldown.")
    Heading(p, "Barre d'actions et métiers", "Action bar and professions")
    Helper(p, "stock", "Mage : réserves à refaire", "Mage: supplies to conjure",
        "Eau, nourriture, gemmes : des icônes à cliquer au lieu du message.", "Water, food, gems: icons to click instead of the message.")
    Helper(p, "aid", "Secourisme : faire des bandages", "First aid: make bandages",
        "Peu de bandages et assez de tissu : une icône ouvre le métier.", "Few bandages and enough cloth: an icon opens the profession.")
    Helper(p, "cook", "Cuisine : des ingrédients à cuire", "Cooking: ingredients to cook",
        "5 viandes ou poissons crus : une icône ouvre le métier.", "5 raw meats or fish: an icon opens the profession.")
    Helper(p, "lure", "Pêche : mettre un appât", "Fishing: put a lure",
        "Canne en main sans appât : une icône le met.", "Pole in hand with no lure: an icon puts one.")
    Helper(p, "skillup", "Métiers : ce qui fait encore monter", "Professions: what still gives skill",
        "Fenêtre du métier ouverte : les recettes réalisables qui donnent encore des points.", "Profession window open: craftable recipes that still give points.")
    Heading(p, "Ma liste de souhaits", "My wishlist")
    Action(p, "Ouvrir ma liste de souhaits", "Open my wishlist", function() CQ.WishToggle() end,
        "Maj + clic sur un objet pendant qu'elle est ouverte : il est ajouté. ChillQuest te prévient quand il le voit dans un butin, une récompense de quête ou chez un marchand.",
        "Shift + click an item while it is open: it is added. ChillQuest tells you when it sees it in loot, a quest reward or at a merchant.", true)
    Heading(p, "Voyage et souvenirs", "Travel and memories")
    Action(p, "Ouvrir mon journal d'aventure", "Open my adventure journal", function() CQ.JournalToggle() end,
        "Écrit tout seul : chaque niveau, la première visite de chaque zone et donjon, chaque objet bleu ou mieux, chaque palier de métier.",
        "Written by itself: each level, the first visit of each zone and dungeon, each blue item or better, each profession milestone.", true)
    Toggle(p, "Passe-temps pendant les trajets", "Pastime during trips", function() return DB.pastime ~= false end,
        function(v) DB.pastime = v end,
        "Sous la barre de vol ou de traversée, un bouton ouvre Memory ou le Taquin.",
        "Under the flight or crossing bar, a button opens Memory or the 15-puzzle.")
    Toggle(p, "Compte à rebours en vol", "Flight countdown", function() return DB.flight ~= false end,
        function(v) DB.flight = v end,
        "En vol, en bateau ou en zeppelin, une barre donne le temps restant. La première fois, le trajet est chronométré, puis retenu.",
        "Flying, sailing or on a zeppelin, a bar shows the time left. The first time, the trip is timed, then remembered.")
    Toggle(p, "Donner mon buff aux autres", "Give my buff to others", function() return DB.buffOthers ~= false end,
        function(v) DB.buffOthers = v; CQ.BuffOtherUpdate() end,
        "Hors combat, sous ta cible : un bouton « Lui donner » quand il manque ton buff à un joueur ami (mage, prêtre, druide).",
        "Out of combat, under your target: a « Give » button when a friendly player lacks your buff (mage, priest, druid).")
    Toggle(p, "Quête lue à voix haute : bouton", "Read quests aloud: button", function() return DB.questVoice ~= false end,
        function(v) DB.questVoice = v; if CQ.QuestVoiceButton then CQ.QuestVoiceButton:SetShown(v) end end,
        "Un bouton sur la fenêtre du donneur de quête lit le texte avec la voix de synthèse de l'ordinateur.",
        "A button on the quest giver window reads the text with your computer's synthetic voice.")
    Toggle(p, "Ennemi en vue : alerte", "Enemy nearby: alert", function() return DB.enemyNear ~= false end,
        function(v) DB.enemyNear = v end,
        "Hors des instances, un joueur de la faction adverse qui apparaît est annoncé (plaques de nom ennemies allumées).",
        "Outside instances, an enemy faction player who shows up is announced (enemy nameplates on).")
    Toggle(p, "Suivi : marquer les nouvelles quêtes", "Tracker: flag new quests", function() return DB.tracker.fresh ~= false end,
        function(v) DB.tracker.fresh = v end,
        "Les quêtes prises depuis moins de 15 minutes portent la mention « Nouveau ».",
        "Quests picked up in the last 15 minutes are flagged as new.")
    Toggle(p, "Compteur de récolte", "Gathering counter", function() return DB.gatherRate ~= false end,
        function(v) DB.gatherRate = v end,
        "Le compte de la séance pour tes métiers (plantes, filons, peaux, pêche), et le rythme par heure.",
        "This session's count for your professions (herbs, veins, skins, fishing), and the hourly rate.")
    Toggle(p, "Grande icône « occasion ! »", "Big « now! » icon", function() return DB.procs ~= false end,
        function(v) DB.procs = v end,
        "Sort gratuit ou sort à lancer tout de suite (bordure allumée par le jeu) : grande icône au milieu de l'écran.",
        "Free spell, or a spell to cast right now (lit by the game): a big icon in the middle of the screen.")
    Toggle(p, "Rappel des événements du jour", "Today's events reminder", function() return DB.events ~= false end,
        function(v) DB.events = v end,
        "Une fois par jour, à l'écran : foire de Sombrelune, fêtes... La liste complète est sur le bouton sous l'horloge.",
        "Once a day, on screen: Darkmoon Faire, holidays... The full list is on the button under the clock.")
    Toggle(p, "Grande icône quand un sort est prêt", "Big icon when a spell is ready", function() return DB.pulse ~= false end,
        function(v) DB.pulse = v end,
        "Un sort à long temps de recharge (10 s ou plus) redevient disponible : sa grande icône apparaît un instant au centre de l'écran.",
        "A spell with a long cooldown (10 s or more) is ready again: its big icon shows for a moment in the middle of the screen.")
    Heading(p, "Aides de jeu", "Play helpers")
    local function A(key) return function() return DB.assist[key] ~= false end, function(v) DB.assist[key] = v end end
    local g, s = A("kills")
    Toggle(p, "Combien avant le niveau", "How many until level", g, function(v) s(v) CQ.KillsToLevelUpdate() end,
        "Au-dessus du cadre de la cible : combien de monstres comme lui il te faut encore pour le niveau suivant.",
        "Above the target frame: how many monsters like it you still need for the next level.")
    g, s = A("cc")
    Toggle(p, "Minuteur des contrôles", "Crowd control timer", g, s,
        "Métamorphose, Assommer, Peur, Entraves, Hibernation, Nova de givre : une barre avec le temps restant, et un avertissement 5 s avant le réveil.",
        "Polymorph, Sap, Fear, Shackle, Hibernate, Frost Nova: a bar with the time left, and a warning 5 s before it wakes.")
    g, s = A("interrupt")
    Toggle(p, "Signal d'interruption", "Interrupt signal", g, s,
        "Ta cible lance un sort interruptible et ton interruption est prête (Contresort, Coup de pied, Volée de coups, Horion de terre) : un gros texte au centre.",
        "Your target casts an interruptible spell and your interrupt is ready (Counterspell, Kick, Pummel, Earth Shock): a big text in the middle.")
    Action(p, "Voir l'alerte d'interruption", "Show the interrupt alert", function() CQ.KickPreview() end,
        "Elle s'affiche 5 secondes : prends son ancre au coin pour la placer.",
        "Shown for 5 seconds: use its corner anchor to place it.")
    g, s = A("mobs")
    Toggle(p, "Trop de monstres sur toi", "Too many monsters on you", g, s,
        "En combat, 3 monstres ou plus te ciblent : un avertissement (barres de vie au-dessus des têtes allumées).",
        "In combat, 3 or more monsters target you: a warning (nameplates turned on).")
    g, s = A("camp")
    Toggle(p, "Rappel d'XP reposée", "Rested XP reminder", g, s,
        "En te déconnectant hors d'une auberge ou d'une ville : un rappel que l'XP reposée y monte 4 fois moins vite.",
        "When you log out outside an inn or a city: a reminder that rested XP builds 4 times slower there.")
    g, s = A("skills")
    Toggle(p, "Compétences d'arme", "Weapon skills", g, s,
        "Dans l'infobulle de l'horloge : tes compétences d'arme pas au maximum ; et un rappel (une fois par niveau) quand celle d'une arme que tu portes a 25 points de retard.",
        "In the clock tooltip: your weapon skills not at max; and a reminder (once per level) when a weapon you wear is 25 points behind.")
    g, s = A("best")
    Toggle(p, "Les monstres qui rapportent le plus", "Monsters that pay best", g, s,
        "Dans l'infobulle de l'horloge : les 3 monstres de la zone qui t'ont donné le plus d'XP par minute de combat.",
        "In the clock tooltip: the 3 monsters of the zone that gave you the most XP per minute of combat.")
    Toggle(p, "Accepter les invitations des amis", "Accept invites from friends", function() return DB.assist.invite == true end,
        function(v) DB.assist.invite = v end,
        "Une invitation de groupe d'un ami ou de ta guilde est acceptée toute seule. Celles des inconnus restent comme avant.",
        "A group invite from a friend or your guild is accepted by itself. Those from strangers stay as before.")
    g, s = A("profcd")
    Toggle(p, "Recharges de métier", "Profession cooldowns", g, s,
        "Transmutation, Étoffe lunaire, Sel raffiné : un message quand elles sont de nouveau prêtes, et celles de tous tes personnages dans l'infobulle de l'horloge.",
        "Transmute, Mooncloth, Refined salt: a message when they are ready again, and those of all your characters in the clock tooltip.")
    g, s = A("death")
    Toggle(p, "Pourquoi je suis mort", "Why I died", g, function(v) s(v) CQ.DeathRecapOn() end,
        "À ta mort : qui t'a tué et ses derniers coups (si le jeu donne le journal de combat aux addons).",
        "When you die: who killed you and the last hits (if the game gives the combat log to addons).")
    g, s = A("drink")
    Toggle(p, "« Bois d'abord ! »", "« Drink first! »", g, function(v) s(v) CQ.DrinkCheck() end,
        "Hors combat, un monstre ciblé et moins de 40 % de mana : un bouton avec ta meilleure boisson, un clic la boit.",
        "Out of combat, a monster targeted and under 40% mana: a button with your best drink, one click drinks it.")
    Toggle(p, "Combat discret", "Quiet combat", function() return DB.assist.fight ~= false end,
        function(v) DB.assist.fight = v; CQ.CombatFade(v and InCombatLockdown()) end,
        "En combat, l'horloge, le suivi des quêtes et « Prochaine quête » deviennent presque transparents.",
        "In combat, the clock, the quest tracker and \"Next quest\" become nearly transparent.")
    local HELP = "Chez un marchand qui en vend, ChillQuest achète ce qui manque. 0 : rien n'est acheté."
    local HELPEN = "At a merchant who sells them, ChillQuest buys what is missing. 0: nothing is bought."
    local _, myClass = UnitClass("player")          -- chaque classe ne voit que ses composants
    if myClass == "MAGE" then
        Stepper(p, "Runes de téléportation à garder", "Runes of Teleportation to keep", function() return DB.merchant.runesTP or 0 end,
            function(v) DB.merchant.runesTP = v end, 1, 0, 20, HELP, HELPEN)
        Stepper(p, "Runes des portails à garder", "Runes of Portals to keep", function() return DB.merchant.runesPortal or 0 end,
            function(v) DB.merchant.runesPortal = v end, 1, 0, 20, HELP, HELPEN)
        Stepper(p, "Poudre des arcanes à garder", "Arcane Powder to keep", function() return DB.merchant.powder or 0 end,
            function(v) DB.merchant.powder = v end, 5, 0, 100, HELP, HELPEN)
        Stepper(p, "Plumes légères à garder", "Light Feathers to keep", function() return DB.merchant.feathers or 0 end,
            function(v) DB.merchant.feathers = v end, 5, 0, 100, HELP, HELPEN)
    elseif myClass == "PRIEST" then
        Stepper(p, "Bougies sacrées à garder", "Holy Candles to keep", function() return DB.merchant.holy or 0 end,
            function(v) DB.merchant.holy = v end, 5, 0, 100, HELP, HELPEN)
        Stepper(p, "Bougies bénites à garder", "Sacred Candles to keep", function() return DB.merchant.sacred or 0 end,
            function(v) DB.merchant.sacred = v end, 5, 0, 100, HELP, HELPEN)
        Stepper(p, "Plumes légères à garder", "Light Feathers to keep", function() return DB.merchant.feathers or 0 end,
            function(v) DB.merchant.feathers = v end, 5, 0, 100, HELP, HELPEN)
    elseif myClass == "PALADIN" then
        Stepper(p, "Symboles des rois à garder", "Symbols of Kings to keep", function() return DB.merchant.kings or 0 end,
            function(v) DB.merchant.kings = v end, 20, 0, 300, HELP, HELPEN)
        Stepper(p, "Symboles de divinité à garder", "Symbols of Divinity to keep", function() return DB.merchant.divinity or 0 end,
            function(v) DB.merchant.divinity = v end, 1, 0, 20, HELP, HELPEN)
    elseif myClass == "DRUID" then
        Stepper(p, "Baies sauvages à garder", "Wild Berries to keep", function() return DB.merchant.berries or 0 end,
            function(v) DB.merchant.berries = v end, 5, 0, 100, HELP, HELPEN)
        Stepper(p, "Ronces sauvages à garder", "Wild Thornroot to keep", function() return DB.merchant.thornroot or 0 end,
            function(v) DB.merchant.thornroot = v end, 5, 0, 100, HELP, HELPEN)
        Stepper(p, "Graines d'érable à garder", "Maple Seeds to keep", function() return DB.merchant.maple or 0 end,
            function(v) DB.merchant.maple = v end, 1, 0, 20, HELP, HELPEN)
        Stepper(p, "Graines de Strangleronce à garder", "Stranglethorn Seeds to keep", function() return DB.merchant.stranglethorn or 0 end,
            function(v) DB.merchant.stranglethorn = v end, 1, 0, 20, HELP, HELPEN)
        Stepper(p, "Graines de frêne à garder", "Ashwood Seeds to keep", function() return DB.merchant.ashwood or 0 end,
            function(v) DB.merchant.ashwood = v end, 1, 0, 20, HELP, HELPEN)
        Stepper(p, "Graines de charme à garder", "Hornbeam Seeds to keep", function() return DB.merchant.hornbeam or 0 end,
            function(v) DB.merchant.hornbeam = v end, 1, 0, 20, HELP, HELPEN)
        Stepper(p, "Graines de bois-de-fer à garder", "Ironwood Seeds to keep", function() return DB.merchant.ironwood or 0 end,
            function(v) DB.merchant.ironwood = v end, 1, 0, 20, HELP, HELPEN)
    elseif myClass == "SHAMAN" then
        Stepper(p, "Ankhs à garder", "Ankhs to keep", function() return DB.merchant.ankh or 0 end,
            function(v) DB.merchant.ankh = v end, 1, 0, 20, HELP, HELPEN)
    elseif myClass == "ROGUE" then
        Stepper(p, "Poudres éclipsantes à garder", "Flash Powder to keep", function() return DB.merchant.flash or 0 end,
            function(v) DB.merchant.flash = v end, 5, 0, 100, HELP, HELPEN)
        Stepper(p, "Poudres aveuglantes à garder", "Blinding Powder to keep", function() return DB.merchant.blind or 0 end,
            function(v) DB.merchant.blind = v end, 5, 0, 100, HELP, HELPEN)
    end
    Toggle(p, "Totems du chaman", "Shaman totems", function() return DB.assist.totems ~= false end,
        function(v) DB.assist.totems = v; CQ.UpdateTotems() end,
        "Chaman : l'icône de chaque totem posé et le temps qui lui reste (ancre au coin).",
        "Shaman: an icon for each totem down and its time left (corner anchor).")
    Toggle(p, "Clignoter dans la barre des tâches", "Flash in the taskbar", function() return DB.assist.flash ~= false end,
        function(v) DB.assist.flash = v end,
        "Quand tu es sur une autre fenêtre : fin de vol, invocation, invitation, chuchotement, résurrection, appel.",
        "When you are in another window: flight end, summon, invite, whisper, resurrection, ready check.")
    Toggle(p, "Images par seconde et latence", "Frames per second and latency", function() return DB.assist.perf == true end,
        function(v) DB.assist.perf = v; CQ.PerfLine() end,
        "Une petite ligne à gauche de l'horloge.", "A small line left of the clock.")
    Toggle(p, "Bouton « Tout apprendre »", "Train all button", function() return DB.merchant.trainAll ~= false end,
        function(v) DB.merchant.trainAll = v end,
        "Sous la fenêtre du maître : un clic apprend tout ce qui est disponible, le prix est écrit dessus.",
        "Under the trainer window: one click learns everything available, the price is written on it.")
    Toggle(p, "Objets de quête qui scintillent", "Sparkling quest items", function() return DB.assist.sparkle == true end,
        function(v) DB.assist.sparkle = v; CQ.QuestSparkle() end,
        "Change un réglage du jeu pour faire scintiller les objets de quête au sol.",
        "Changes a game setting so quest objects on the ground sparkle.")
    Toggle(p, "Mot à taper pour jeter", "Fill in the delete word", function() return DB.assist.delword ~= false end,
        function(v) DB.assist.delword = v end,
        "Quand le jeu demande d'écrire un mot pour jeter un objet rare, ChillQuest l'écrit. Le clic de confirmation reste à toi.",
        "When the game asks you to type a word to delete a rare item, ChillQuest types it. The confirm click is still yours.")
    Toggle(p, "Passer les cinématiques déjà vues", "Skip seen cinematics", function() return DB.assist.cine ~= false end,
        function(v) DB.assist.cine = v end,
        "La première fois tu regardes ; ensuite la même cinématique est passée toute seule.",
        "You watch it the first time; after that the same cinematic is skipped.")
    Toggle(p, "Refuser les guildes et chartes", "Decline guilds and charters", function() return DB.assist.noguild == true end,
        function(v) DB.assist.noguild = v end,
        "Les invitations de guilde et les chartes à signer des autres joueurs sont refusées toutes seules.",
        "Guild invites and other players' charters are declined automatically.")
    Toggle(p, "Résurrection et invocation", "Resurrection and summon", function() return DB.assist.offer ~= false end,
        function(v) DB.assist.offer = v end,
        "Gros texte et son quand on te propose une résurrection ou une invocation.",
        "Big text and sound when you are offered a resurrection or a summon.")
    Toggle(p, "Émote « à sec de mana »", "Out of mana emote", function() return DB.assist.oom == true end,
        function(v) DB.assist.oom = v end,
        "En groupe, quand un sort échoue faute de mana : ton personnage fait /pdm tout seul (au plus une fois toutes les 30 s).",
        "In a group, when a spell fails for lack of mana: your character does /oom by itself (once every 30 s at most).")
    g, s = A("dungeon")
    Toggle(p, "Résumé du donjon", "Dungeon summary", g, s,
        "En entrant dans un donjon : ses quêtes que tu as dans ton journal, et combien tu aurais pu en prendre.",
        "When entering a dungeon: its quests in your log, and how many more you could have taken.")
    Toggle(p, "Rappel de pause", "Break reminder", function() return DB.assist.pause == true end,
        function(v) DB.assist.pause = v end,
        "Toutes les 2 heures de jeu, un petit message doux propose une pause.",
        "Every 2 hours of play, a gentle little message suggests a break.")
    Heading(p, "Objets : prix et infobulles", "Items: prices and tooltips")
    Mod(p, "usedin")
    Mod(p, "sellprice")
    Mod(p, "ah")
    Mod(p, "profit")
    Mod(p, "under")
    Mod(p, "detip")


    ---------------------------------------------------------------- Personnage : portraits, réputation, portails
    p = NewPage("perso", "Personnage", "Character", "Portraits, vie et mana critiques, réputation, portails du mage.",
        "Portraits, critical health and mana, reputation, mage portals.")
    Heading(p, "Portraits", "Portraits")
    Mod(p, "frames")
    Toggle(p, "Portraits : cible de la cible", "Portraits: target of target", function() return DB.frames.tot ~= false end,
        function(v) DB.frames.tot = v; CQ.UpdateUnitFrames() end,
        "Un petit portrait sous ta cible : qui ta cible regarde (le tank, toi, un soigneur...).",
        "A small portrait under your target: who your target is looking at (the tank, you, a healer...).")
    Action(p, "Placer la cible de la cible", "Place the target of target", function() CQ.PlaceToT() end,
        "Elle ne s'affiche qu'en combat, où elle ne peut pas bouger : un cadre bleu prend sa place, glisse-le où tu veux (clic droit : annuler).",
        "It only shows in combat, where it cannot move: a blue frame takes its place, drag it where you want (right-click: cancel).", true)
    Toggle(p, "Portraits : buffs et debuffs de la cible", "Portraits: target's buffs and debuffs", function() return DB.frames.auras ~= false end,
        function(v) DB.frames.auras = v; CQ.UpdateTargetAuras() end,
        "Sous le portrait de la cible : ses debuffs (les tiens plus grands, bord à la couleur du type), puis ses buffs. Survol : leur description.",
        "Under the target's portrait: its debuffs (yours bigger, border in the type's colour), then its buffs. Hover: their description.")
    Toggle(p, "Portraits : infos autour de la cible", "Portraits: info around the target", function() return DB.frames.info ~= false end,
        function(v) DB.frames.info = v end,
        "Son sort en cours (rouge : interruptible), sa marque, la distance, ta menace en groupe, ce qu'elle t'apporte pour tes quêtes, son type (ou classe, guilde, JcJ), tes points de combo.",
        "Its current cast (red: interruptible), its mark, the distance, your threat in a group, what it gives for your quests, its type (or class, guild, PvP), your combo points.")
    Toggle(p, "Portraits : debuffs à refaire", "Portraits: debuffs to reapply", function() return DB.frames.debuffs ~= false end,
        function(v) DB.frames.debuffs = v end,
        "En combat : quand un debuff que tu as posé sur la cible disparaît (ou va finir), son icône clignote à gauche du cadre, avec un son.",
        "In combat: when a debuff you put on the target fades (or is about to), its icon flashes left of the frame, with a sound.")
    Toggle(p, "Portraits : debuffs ennemis sur toi", "Portraits: enemy debuffs on you", function() return DB.frames.myDebuffs ~= false end,
        function(v) DB.frames.myDebuffs = v; CQ.MyDebuffsUpdate() end,
        "Au-dessus de ton portrait, les debuffs que les ennemis t'ont mis (bord à la couleur : magie, malédiction, maladie, poison). Ceux que ta classe peut enlever clignotent, avec un son.",
        "Above your portrait, the debuffs enemies put on you (border by type: magic, curse, disease, poison). Those your class can remove flash, with a sound.")
    Toggle(p, "Portraits : buffs à retirer à la cible", "Portraits: target buffs to strip", function() return DB.frames.strip ~= false end,
        function(v) DB.frames.strip = v end,
        "Prêtre, chaman, démoniste : les buffs magiques de la cible ennemie. Chasseur : ses enragers. À droite du cadre, ils clignotent avec un son.",
        "Priest, shaman, warlock: the enemy target's magic buffs. Hunter: its enrages. Right of the frame, they flash with a sound.")
    Toggle(p, "Portraits : cacher ceux du jeu", "Portraits: hide the game's", function() return DB.frames.hideBlizzard end,
        function(v) DB.frames.hideBlizzard = v; CQ.UpdateUnitFrames() end,
        "Cache les portraits du jeu quand ceux de ChillQuest sont allumés (/reload pour les remettre).",
        "Hides the game's portraits while ChillQuest's are on (/reload to bring them back).")
    Stepper(p, "Portraits : taille", "Portraits: size", function() return DB.frames.scale end,
        function(v) DB.frames.scale = v; CQ.UpdateUnitFrames() end, 0.05, 0.6, 2,
        "1 : taille normale. Change hors combat seulement.", "1: normal size. Changes out of combat only.")
    Heading(p, "Vie et mana critiques", "Critical health and mana")
    Mod(p, "low")
    Stepper(p, "Vie critique sous (%)", "Critical health below (%)", function() return DB.alerts.lowHealth end,
        function(v) DB.alerts.lowHealth = v if CQ.CheckLow then CQ.CheckLow() end end, 5, 10, 60,
        "Le voyant rouge s'allume sous cette part de ta vie.", "The red light turns on below this share of your health.")
    Stepper(p, "Mana critique sous (%)", "Critical mana below (%)", function() return DB.alerts.lowMana end,
        function(v) DB.alerts.lowMana = v if CQ.CheckLow then CQ.CheckLow() end end, 5, 5, 60,
        "Le voyant bleu s'allume sous cette part de ta mana.", "The blue light turns on below this share of your mana.")
    local function LowToggle(key, fr, en, tfr, ten)
        Toggle(p, fr, en, function() return DB.alerts[key] ~= false end,
            function(v) DB.alerts[key] = v if CQ.CheckLow then CQ.CheckLow() end end, tfr, ten)
    end
    LowToggle("frameHealth", "Vie critique : cadre rouge autour du portrait", "Critical health: red frame around the portrait",
        "Un cadre rouge clignote autour de ton portrait quand ta vie est critique.",
        "A red frame flashes around your portrait when your health is critical.")
    LowToggle("frameMana", "Mana critique : cadre bleu autour du portrait", "Critical mana: blue frame around the portrait",
        "Un cadre bleu clignote autour de ton portrait quand ta mana est critique.",
        "A blue frame flashes around your portrait when your mana is critical.")
    LowToggle("lowIcons", "Vie et mana critiques : voyants (potions)", "Critical health and mana: lights (potions)",
        "Les deux potions qui clignotent à côté du portrait. Éteintes : seulement les cadres.",
        "The two flashing potions next to the portrait. Off: only the frames.")
    Heading(p, "Réputation", "Reputation")
    Mod(p, "rep")
    Toggle(p, "Réputation : barre à l'écran", "Reputation: on-screen bar", function() return DB.rep.bar end,
        function(v) DB.rep.bar = v end,
        "Une barre fine par faction qui vient de bouger (5 au plus).", "One thin bar per faction that just moved (5 at most).")
    Toggle(p, "Réputation : aussi dans le tchat", "Reputation: also in the chat", function() return DB.rep.chat end,
        function(v) DB.rep.chat = v end,
        "Une ligne dans le tchat pour chaque faction qui bouge.", "A chat line for each faction that moves.")
    Toggle(p, "Réputation : la barre suit la faction", "Reputation: bar follows the faction", function() return DB.rep.watch end,
        function(v) DB.rep.watch = v end,
        "La barre de réputation du jeu passe sur la dernière faction qui a progressé.",
        "The game's reputation bar switches to the last faction that went up.")
    Heading(p, "Mage", "Mage")
    Mod(p, "ports")
    Toggle(p, "Portails : dans l'horloge", "Portals: in the clock", function() return DB.ports.clock ~= false end,
        function(v) DB.ports.clock = v; CQ.UpdatePorts() end,
        "OUI : le bouton des portails est dans l'horloge, la liste s'ouvre dessous. NON : un bouton à part, à placer où tu veux (glisser).",
        "YES: the portals button sits in the clock, the list opens below. NO: a separate button, to place where you like (drag).")

    ---------------------------------------------------------------- Plaques de nom (comme Plater)
    p = NewPage("plates", "Plaques de nom", "Nameplates", "Les barres de vie au-dessus des monstres.", "The health bars above monsters.")
    Mod(p, "plates")
    Toggle(p, "Couleur de menace", "Threat colour", function() return DB.plates.threat end, function(v) DB.plates.threat = v; CQ.UpdatePlates() end,
        "Vert : le monstre tape un autre. Orange : il hésite. Rouge : il te tape (l'inverse si tu es tank).",
        "Green: the monster hits someone else. Orange: it hesitates. Red: it hits you (the reverse if you tank).")
    Toggle(p, "Pourcentage de vie", "Health percent", function() return DB.plates.percent end, function(v) DB.plates.percent = v; CQ.UpdatePlates() end,
        "Le pourcentage de vie écrit sur la barre.", "The health percent written on the bar.")
    Toggle(p, "Joueurs : couleur de classe", "Players: class colour", function() return DB.plates.classColor end,
        function(v) DB.plates.classColor = v; CQ.UpdatePlates() end,
        "La barre et le nom des joueurs à la couleur de leur classe (mage bleu clair, paladin rose...).",
        "Players' bar and name in their class colour (mage light blue, paladin pink...).")
    Toggle(p, "Joueurs : icône de classe", "Players: class icon", function() return DB.plates.classIcon end,
        function(v) DB.plates.classIcon = v; CQ.UpdatePlates() end,
        "Une petite icône de la classe devant la barre des joueurs.", "A small class icon in front of players' bars.")
    Stepper(p, "Opacité des autres plaques", "Other plates opacity", function() return math.floor(DB.plates.otherAlpha * 100 + 0.5) end,
        function(v) DB.plates.otherAlpha = v / 100; CQ.UpdatePlates() end, 10, 20, 100,
        "Quand tu as une cible, les autres plaques deviennent plus transparentes.", "When you have a target, other plates become more transparent.", "%d %%")

    ---------------------------------------------------------------- Barres d'action (comme Bartender)
    p = NewPage("actionbars", "Barres d'action", "Action bars", "Tes barres à toi : placement, touches, lisibilité (si Bartender est chargé, il garde la main).",
        "Your own bars: placement, keys, readability (if Bartender is loaded, it stays in charge).")
    Heading(p, "Barres ChillQuest", "ChillQuest bars")
    Mod(p, "actionbars")
    local function BarToggle(key, fr, en, tfr, ten)
        Toggle(p, fr, en, function() return DB.actionbars[key] end, function(v) DB.actionbars[key] = v; CQ.UpdateBars() end, tfr, ten)
    end
    BarToggle("hideBlizzard", "Cacher les barres du jeu", "Hide the game's bars", "Les barres de Blizzard et leurs griffons disparaissent (/reload pour les retrouver).",
        "Blizzard's bars and their gryphons disappear (/reload to get them back).")
    BarToggle("locked", "Barres verrouillées", "Bars locked", "Verrouillées : Maj + glisser pour sortir un sort d'un bouton (pas de sort perdu par erreur).",
        "Locked: Shift + drag to take a spell off a button (no spell lost by mistake).")
    BarToggle("hotkeys", "Afficher les touches", "Show keys", "La touche de chaque bouton, en haut à droite.", "Each button's key, at the top right.")
    BarToggle("shortKeys", "Touches abrégées", "Short keys", "Maj-1 devient S1, bouton 4 de la souris M4, pavé numérique N...",
        "Shift-1 becomes S1, mouse button 4 M4, numpad N...")
    BarToggle("colors", "Rouge hors de portée, bleu sans mana", "Red out of range, blue without mana", "L'icône se colore : rouge si la cible est trop loin, bleu s'il manque du mana, gris si inutilisable.",
        "The icon is tinted: red if the target is too far, blue if mana is missing, grey if unusable.")
    BarToggle("cdNumbers", "Chiffres de recharge", "Cooldown numbers", "Le temps de recharge restant écrit sur le bouton.", "The cooldown left written on the button.")
    BarToggle("macroNames", "Noms des macros", "Macro names", "Le nom de la macro en bas du bouton.", "The macro's name at the bottom of the button.")
    BarToggle("grid", "Cases vides visibles", "Show empty slots", "Les boutons sans sort restent visibles (sinon seulement quand tu glisses un sort).",
        "Buttons without a spell stay visible (otherwise only while you drag a spell).")
    Action(p, "Placer les barres", "Move the bars", function() CQ.SetBarsUnlocked(not CQ.BarsUnlocked()) end,
        "Chaque barre devient un cadre vert : glisse-le. Clic droit : régler cette barre. Recliquer pour finir.",
        "Each bar becomes a green frame: drag it. Right-click: set that bar up. Click again when done.")
    Action(p, "Assigner les touches", "Assign keys", function() CQ.SetBindMode(not CQ.bindMode) end,
        "Survole un bouton et appuie sur une touche. Suppr : enlever. Échap : terminer.",
        "Hover a button and press a key. Delete: remove. Esc: done.")

    Heading(p, "Barres du jeu (barres ChillQuest éteintes)", "Game bars (ChillQuest bars off)")
    Mod(p, "fadebars")
    Stepper(p, "Barres effacées : transparence", "Faded bars: transparency", function() return DB.fadebars.alpha or 0 end,
        function(v) DB.fadebars.alpha = v; CQ.UpdateFadeBars() end, 0.1, 0, 0.8,
        "Ce qui reste visible des barres du jeu hors combat : 0 = elles disparaissent, 0,8 = presque normales.",
        "How much of the game bars stays visible out of combat: 0 = they disappear, 0.8 = almost normal.", "%.1f")
    ---------------------------------------------------------------- Réglage d'une barre
    p = NewPage("barconf", "Barres d'action : réglage", "Action bars: setup", "Chaque barre à sa façon : nombre de boutons, colonnes, taille, forme, quand elle se montre.",
        "Each bar its own way: number of buttons, columns, size, shape, when it shows.")
    local function Cur() return CQ.BarDB(CQ.BarsSelected()) end
    local function Set(key) return function(v) Cur()[key] = v; CQ.UpdateBars() end end
    Row(p, "Barre réglée", "Bar being set", function() return string.format("%d / 10", CQ.BarsSelected()) end, function() CQ.BarsNext() end,
        "Clic : la barre suivante. Barre 1 : change de page avec les postures et formes. Barres 7 à 10 : emplacements des postures de certaines classes.",
        "Click: next bar. Bar 1: changes page with stances and forms. Bars 7 to 10: some classes' stance slots.")
    Toggle(p, "Affichée", "Shown", function() return Cur().shown end, Set("shown"), "Afficher ou cacher cette barre.", "Show or hide this bar.")
    Stepper(p, "Boutons", "Buttons", function() return Cur().buttons end, Set("buttons"), 1, 1, 12,
        "Combien de boutons sur cette barre (1 à 12).", "How many buttons on this bar (1 to 12).", "%d")
    Row(p, "Disposition", "Layout", function() return CQ.BarsLayoutName(Cur().layout) end, function() CQ.BarsNextLayout(Cur()); CQ.UpdateBars() end,
        "Un clic : en ligne ou en grille (voir Colonnes), en arc de cercle, ou en cercle.", "One click: in a row or grid (see Columns), in an arc, or in a circle.")
    Stepper(p, "Colonnes", "Columns", function() return Cur().columns end, Set("columns"), 1, 1, 12,
        "12 : une ligne ; 1 : une colonne ; 4 : une grille de 4 de large. (Disposition « ligne / grille » seulement.)",
        "12: a row; 1: a column; 4: a grid 4 wide. (« row / grid » layout only.)", "%d")
    Stepper(p, "Taille", "Size", function() return Cur().scale end, Set("scale"), 0.05, 0.5, 2,
        "La taille des boutons (1 = taille du jeu).", "Button size (1 = game size).")
    Stepper(p, "Espacement", "Spacing", function() return Cur().spacing end, Set("spacing"), 1, 0, 20,
        "L'écart entre les boutons, en points.", "The gap between buttons, in points.", "%d")
    Stepper(p, "Opacité", "Opacity", function() return Cur().alpha end, Set("alpha"), 0.1, 0.1, 1,
        "1 : opaque ; 0,5 : à moitié transparente.", "1: opaque; 0.5: half transparent.")
    Row(p, "Visible", "Visible", function() return CQ.BarsModeName(Cur().mode) end, function() CQ.BarsNextMode(Cur()); CQ.UpdateBars() end,
        "Toujours, seulement au survol de la souris, seulement en combat, ou les deux.", "Always, only on mouse hover, only in combat, or both.")
    Row(p, "Forme des cases", "Slot shape", function() return CQ.BarsShapeName(Cur().shape) end, function() CQ.BarsNextShape(Cur()); CQ.UpdateBars() end,
        "Carré, rond, losange ou rectangle.", "Square, round, diamond or rectangle.")
    Action(p, "Même réglage partout", "Same setup everywhere", function() CQ.BarsCopyToAll(CQ.BarsSelected()); CQ.UpdateBars() end,
        "Recopie ce réglage (boutons, colonnes, taille, forme, visibilité) sur toutes les barres. Leur place ne change pas.",
        "Copies this setup (buttons, columns, size, shape, visibility) to every bar. Their position doesn't change.", true)

    ---------------------------------------------------------------- Tout d'un coup d'œil (l'ancienne fenêtre des modules)
    p = NewPage("all", "Tout d'un coup d'œil", "At a glance", "Chaque partie de l'addon : un clic l'allume ou l'éteint.",
        "Every part of the addon: one click turns it on or off.", true)
    -- rangée par onglet (dans l'ordre des onglets), deux colonnes, et la molette pour défiler (demandé le 20/12 :
    -- 60 lignes serrées dans une page, ce n'était plus lisible)
    do
        local sf = CreateFrame("ScrollFrame", nil, p, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 0, p.y + 4)
        sf:SetPoint("BOTTOMRIGHT", -24, 0)
        local CW = PAGE_W - 26
        local cw2 = math.floor((CW - 8) / 2)
        local c = CreateFrame("Frame", nil, sf)
        c:SetSize(CW, 10)
        if sf.SetScrollChild then sf:SetScrollChild(c) end
        c.y, c.col = -4, 0
        local groups, seen = {}, {}
        for _, pg in ipairs(pages) do
            if pg.key ~= "all" and pg.key ~= "keys" then
                local g = { fr = pg.fr, en = pg.en, list = {} }
                for _, m in ipairs(MODULES) do
                    if MOD_PAGE[m.id] and MOD_PAGE[m.id] == (pg.body or pg) then g.list[#g.list + 1] = m seen[m] = true end
                end
                if #g.list > 0 then groups[#groups + 1] = g end
            end
        end
        table.sort(groups, function(a, b) return SortKey(T(a.fr, a.en)) < SortKey(T(b.fr, b.en)) end)
        local rest = { fr = "Autres", en = "Others", list = {} }
        for _, m in ipairs(MODULES) do if not seen[m] then rest.list[#rest.list + 1] = m end end
        if #rest.list > 0 then groups[#groups + 1] = rest end
        for _, g in ipairs(groups) do
            Heading(c, g.fr, g.en)
            for i, m in ipairs(g.list) do
                local col = (i - 1) % 2
                local y = c.y
                Row(c, m[1], m[2], function() return YesNo(m[5]()) end, function() safe("modules", m[6], not m[5]()) end,
                    m[3], m[4], col * (cw2 + 8), cw2, m[5])
                if col == 0 and i < #g.list then c.y = y end      -- la suivante sur la même ligne, à droite
            end
            c.y = c.y - 6
        end
        c:SetHeight(-c.y + 4)
        sf:EnableMouseWheel(true)
        sf:SetScript("OnMouseWheel", function(self, d)
            local max = math.max(0, c:GetHeight() - self:GetHeight())
            local v = math.max(0, math.min(max, (self:GetVerticalScroll() or 0) - d * 48))
            self:SetVerticalScroll(v)
        end)
        p.allScroll, p.allChild = sf, c
    end
    ---------------------------------------------------------------- Raccourcis (1.4.0)
    -- rappel de tout ce qui se fait au clavier et à la souris ; les touches choisies dans le menu du jeu
    -- (Bindings.xml) s'affichent à jour à chaque ouverture de la page
    p = NewPage("keys", "Raccourcis", "Shortcuts", "Les touches et les clics de ChillQuest, au même endroit.",
        "ChillQuest's keys and clicks, all in one place.")
    -- colonne de gauche (dorée) : ce qu'on fait ou sur quoi on clique ; à droite : ce qui se passe
    local KEY_W, STEP = 150, 14
    local function Cell(x, w, r, g, b)
        local fs = Label(p, 11, r, g, b)
        fs:SetPoint("TOPLEFT", x, p.y)
        fs:SetSize(w, 14)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        return fs
    end
    local function Dynamic(fs, fn)
        local row = { refresh = function() fs:SetText(fn()) end }
        optRows[#optRows + 1] = row
        row.refresh()
    end
    -- kfr/ken : colonne de gauche (nil = vide, suite de la ligne d'avant) ; dfr/den : ce qui se passe ;
    -- tfr/ten : bulle au survol (où est l'élément, à quoi il sert), reprise par les lignes de suite
    local lastKey, lastTip
    local function KeyLine(kfr, ken, dfr, den, tfr, ten)
        local k = Cell(6, KEY_W, 1, 0.82, 0)
        if kfr then SetL(k, kfr, ken) lastKey, lastTip = { kfr, ken }, tfr and { tfr, ten } end
        SetL(Cell(KEY_W + 12, PAGE_W - KEY_W - 16, 1, 1, 1), dfr, den)
        if lastTip then
            local zone = CreateFrame("Frame", nil, p)
            zone:SetPoint("TOPLEFT", 0, p.y + 1)
            zone:SetSize(PAGE_W, STEP)
            zone:EnableMouse(true)
            SetHelp(zone, lastKey[1], lastKey[2], lastTip[1], lastTip[2])
            -- aussi dans la recherche : « Pêche > Double-clic droit : pêcher »
            Index(p, zone, lastKey[1] .. " : " .. dfr, lastKey[2] .. ": " .. den, lastTip[1], lastTip[2], p.y)
        end
        p.y = p.y - STEP
    end
    Heading(p, "Touches du clavier", "Keyboard")
    local hint = Cell(6, PAGE_W - 150, 0.7, 0.7, 0.7)
    SetL(hint, "À choisir dans le jeu : Échap > Options > Raccourcis > AddOns.",
        "Choose them in the game: Esc > Options > Keybindings > AddOns.")
    local choose = MakeButton(p, "Choisir mes touches", "Choose my keys", 136, 0.2, 0.35, 0.5)
    choose:SetPoint("TOPRIGHT", -2, p.y + 4)
    choose:SetScript("OnClick", function() CQ.OpenKeybindings() end)
    SetHelp(choose, "Choisir mes touches", "Choose my keys", "Ouvre le menu des raccourcis du jeu, à la rubrique des addons.",
        "Opens the game's keybindings menu, at the addons section.")
    p.y = p.y - STEP - 4
    for _, b in ipairs(CQ.BINDINGS) do
        local action = Cell(6, PAGE_W - 150, 1, 1, 1)
        SetL(action, b[3], b[4])
        Dynamic(Cell(PAGE_W - 140, 136, 1, 1, 1), function()
            local key = GetBindingKey and GetBindingKey("CHILLQUEST_" .. b[1])
            return key and ("|cffffd100" .. key .. "|r") or ("|cff888888" .. T("à choisir", "not set") .. "|r")
        end)
        p.y = p.y - STEP
    end

    Heading(p, "Souris (survole une ligne pour savoir où c'est)", "Mouse (hover a line to see where it is)")
    local ping = Cell(6, KEY_W, 1, 0.82, 0)
    SetL(ping, "Partout", "Anywhere")
    Dynamic(Cell(KEY_W + 12, PAGE_W - KEY_W - 16, 1, 1, 1), function()
        return string.format(T("%s : ping pour ton groupe", "%s: ping for your group"),
            CQ.PingKeyText and CQ.PingKeyText() or "Alt + clic")
    end)
    p.y = p.y - STEP
    KeyLine("Horloge, marques...", "Clock, marks...", "Glisser : déplacer", "Drag: move",
        "L'horloge, la barre des marques, la portée, le fil de messages : tire-les où tu veux.",
        "The clock, the mark bar, the range frame, the message feed: drag them anywhere.")
    KeyLine("Voyants vie et mana", "Health and mana lights", "Ancre au coin : déplacer", "Corner anchor: move",
        "Les potions rouge et bleue qui clignotent quand ta vie ou ta mana est basse.",
        "The red and blue potions that flash when your health or mana is low.")
    KeyLine("Horloge", "Clock", "Clic droit : 12 h / 24 h", "Right-click: 12h / 24h",
        "L'horloge en haut de l'écran.", "The clock at the top of the screen.")
    KeyLine("Canne à pêche en main", "Fishing pole in hand", "Double-clic droit : pêcher", "Right double-click: fish",
        "Équipe ta canne, puis double-clic droit dans l'eau : lancer, puis ramener.",
        "Equip your pole, then right double-click the water: cast, then reel in.")
    KeyLine("Prochaine quête", "Next quest", "Clic : ouvrir la quête + la route", "Click: open the quest + the route",
        "Le bouton sous l'horloge avec le nom de la quête à faire ensuite.",
        "The button under the clock with the name of the next quest to do.")
    KeyLine(nil, nil, "Maj + clic : effacer la route", "Shift + click: clear the route")
    KeyLine(nil, nil, "Clic droit : la quête suivante", "Right-click: the next quest")
    KeyLine("Bouton montre (horloge)", "Watch button (clock)", "Tes prochains sorts chez le maître et leur prix", "Your next trainer spells and their price",
        "Le bouton bleu avec une montre, sous l'horloge : le niveau de ton prochain lot de sorts et ce qu'il coûtera, pour mettre de côté.",
        "The blue button with a watch, under the clock: the level of your next batch of spells and its cost, to save up.")
    KeyLine(nil, nil, "Clic droit : avec ou sans le prix", "Right-click: with or without the price")
    KeyLine(nil, nil, "Maj + clic : 1 ou 3 niveaux dans la bulle", "Shift + click: 1 or 3 levels in the tooltip")
    KeyLine("Bouton rouge (horloge)", "Red button (clock)", "Un sort de tes barres n'est pas au bon rang", "A spell on your bars is not at the right rank",
        "Le bouton rouge avec un chiffre, sous l'horloge. Il n'apparaît que s'il y a un souci : un sort de tes barres d'action à un rang trop bas, ou un sort appris qui n'est sur aucune barre.",
        "The red button with a number, under the clock. It only shows up when something is off: a spell on your action bars at too low a rank, or a learned spell on no bar.")
    KeyLine(nil, nil, "Maj + clic : tout mettre au meilleur rang", "Shift + click: set everything to the best rank")
    KeyLine("Barre des marques", "Mark bar", "Clic : sur la cible ; clic droit : au sol", "Click: on the target; right-click: on the ground",
        "La barre des marques de raid (tête de mort, croix...) : une marque sur ta cible, ou au sol.",
        "The raid mark bar (skull, cross...): a mark on your target, or on the ground.")
    KeyLine("Icônes des sacs", "Bag icons", "Clic : montrer / cacher ; Maj : ce sac seul", "Click: show / hide; Shift: this bag only",
        "Les petits sacs en bas de la fenêtre des sacs de ChillQuest.", "The small bags at the bottom of ChillQuest's bag window.")
    KeyLine("Provisions du mage", "Mage supplies", "Clic : eau ; clic droit : nourriture", "Click: water; right-click: food",
        "L'icône qui apparaît quand tu manques d'eau ou de nourriture invoquée.", "The icon that shows up when you run low on conjured water or food.")
    KeyLine("Bouton Idée", "Idea button", "Clic : écrire ; clic droit : la liste", "Click: write; right-click: the list",
        "Le bouton Idée sous l'horloge : note une idée pour améliorer ChillQuest.", "The Idea button under the clock: write down an idea to improve ChillQuest.")
    KeyLine("Minicarte", "Minimap", "Clic : options ; clic droit : langue", "Click: options; right-click: language",
        "Le bouton ChillQuest au bord de la minicarte.", "The ChillQuest button on the edge of the minimap.")

    -- chaque page défilante : la hauteur de ses réglages (la molette s'arrête au dernier)
    for _, pg in ipairs(pages) do
        local c = pg.body
        if c then
            EndLine(c)
            c:SetHeight(-c.y + 8)
        end
    end
end

-- tab : l'onglet à montrer (sinon le dernier ouvert) ; la fenêtre ouverte sur un autre onglet y passe
local function OpenOptions(tab)
    BuildOptions()
    SortTabs()
    ShowTab(tab or (DB and DB.optTab) or "general")
    RefreshOptions()
    optFrame:Show()
end

local function ToggleOptions()
    if optFrame:IsShown() then optFrame:Hide() return end
    OpenOptions()
end

local function ToggleModules()
    if optFrame:IsShown() and optFrame.tab == "all" then optFrame:Hide() return end
    OpenOptions("all")
end
CQ.ToggleModules, CQ.OpenOptions = ToggleModules, OpenOptions
-- pour « Rechercher partout » (Search.lua) : chercher dans les réglages sans ouvrir la fenêtre (q : texte
-- déjà sans accents ni majuscules), puis ouvrir les options sur l'un d'eux
CQ.OptionsIndexFind = function(q) BuildOptions() SortTabs() return Find(q) end
CQ.OptionsOpenAt = function(e) OpenOptions(e.page.key) GoTo(e) end

CQ.OnLanguage(RefreshOptions)

------------------------------------------------------------------ bouton de la minicarte
-- Toujours à portée de souris, même l'horloge cachée : clic = options, clic droit = l'autre langue,
-- glisser = le déplacer autour de la minicarte (l'angle est gardé). Se cache dans les options.
local mini

local function PlaceMini()
    local a = math.rad(DB.minimap.angle or 200)
    local r = (tonumber(Minimap:GetWidth()) or 140) / 2 + 10
    mini:ClearAllPoints()
    mini:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

-- pendant un glisser : l'angle suit la souris (seul moment où ce bouton travaille à chaque image)
local function FollowCursor()
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local s = Minimap:GetEffectiveScale() or 1
    if not (mx and my and cx and cy) then return end
    DB.minimap.angle = math.floor(math.deg(math.atan2(cy / s - my, cx / s - mx)) + 0.5) % 360
    PlaceMini()
end

local function BuildMinimapButton()
    mini = CreateFrame("Button", "ChillQuestMinimapButton", Minimap)
    mini:SetSize(31, 31)
    mini:SetFrameStrata("MEDIUM")
    mini:SetFrameLevel(8)
    mini:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    mini:RegisterForDrag("LeftButton")
    mini:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    mini.bg = mini:CreateTexture(nil, "BACKGROUND")
    mini.bg:SetSize(20, 20)
    mini.bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    mini.bg:SetPoint("TOPLEFT", 7, -5)
    mini.icon = mini:CreateTexture(nil, "ARTWORK")
    mini.icon:SetSize(17, 17)
    mini.icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
    mini.icon:SetPoint("TOPLEFT", 7, -6)
    mini.border = mini:CreateTexture(nil, "OVERLAY")
    mini.border:SetSize(53, 53)
    mini.border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    mini.border:SetPoint("TOPLEFT")
    mini:SetScript("OnClick", function(_, button)
        if button == "RightButton" then OtherLanguage() else ToggleOptions() end
    end)
    mini:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", FollowCursor) end)
    mini:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        safe("minicarte", FollowCursor)
    end)
    mini:SetScript("OnEnter", function(self)
        CQ.Tip(self, "ChillQuest", 0.4, 0.8, 1, "ANCHOR_LEFT")
        GameTooltip:AddLine(T("Clic : options", "Click: options"), 1, 1, 1)
        GameTooltip:AddLine(T("Clic droit : changer de langue (anglais / langue du jeu)",
            "Right-click: switch language (English / game language)"), 1, 1, 1)
        GameTooltip:AddLine(T("Glisser : déplacer autour de la minicarte", "Drag: move around the minimap"), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    mini:SetScript("OnLeave", CQ.TipHide)
end

ApplyMinimapButton = function()
    if not (Minimap and DB) then return end
    if not mini then
        if not DB.minimap.shown then return end      -- jamais demandé : pas besoin de le créer
        BuildMinimapButton()
    end
    PlaceMini()
    mini:SetShown(DB.minimap.shown and true or false)
end

------------------------------------------------------------------ commandes
-- commands[mot] = function(arg, msg) ; arg : la suite, en minuscules sans accents ; msg : le texte tapé
local commands = {}
local function Cmd(words, fn)
    for w in words:gmatch("%S+") do commands[w] = fn end
end

-- le texte tapé après la commande, tel quel (majuscules et accents gardés)
local function Rest(msg) return (msg:match("^%s*%S+%s*(.-)%s*$")) or "" end

Cmd("options option config", ToggleOptions)
commands[""] = ToggleOptions
Cmd("aide help ?", Help)
Cmd("accueil welcome", function() ShowWelcome() end)
Cmd("donner give", function() CQ.MageGive() end)
Cmd("partager share export", function() CQ.ShowExportSettings() end)
Cmd("importer import", function() CQ.ShowImportSettings() end)
Cmd("courses shopping liste", function(arg)
    if arg == "vider" or arg == "clear" then CQ.ShopClear() else CQ.ShopPrint() end
end)
Cmd("bilan summary session", function(arg)
    CQ.PrintSummary(arg == "dernier" or arg == "derniere" or arg == "last" or arg == "previous")
end)
Cmd("portee range", function(arg)
    if arg == "cadre" or arg == "frame" then
        DB.range.shown = not DB.range.shown
        CQ.UpdateRange()
        Print(T("Cadre de portée de l'ennemi ", "Enemy range frame ") .. OnOff(DB.range.shown))
    else
        CQ.PrintRangeDebug()
    end
end)
Cmd("fleche arrow", function(arg) CQ.GroundCommand(arg) end)
Cmd("dissipation dispel decurse decursive", function(arg) CQ.DecurseCommand(arg) end)
Cmd("tchat chat", function(arg) CQ.ChatCommand(arg) end)
Cmd("actionbars bartender", function(arg) CQ.BarsCommand(arg) end)
Cmd("tiroir drawer minibag", function(arg) CQ.MinibagCommand(arg) end)
Cmd("fenetres windows move blizzmove", function(arg) CQ.MoveCommand(arg) end)
Cmd("simc simulationcraft", function() CQ.SimcCommand() end)
Cmd("hud farmhud", function() CQ.ToggleHud() end)
Cmd("way", function(_, msg) CQ.WayCommand(Rest(msg)) end)
Cmd("rendre turnin ready", function() CQ.PrintReady() end)
Cmd("sorts sort maitre spells spell trainer", function(arg)
    if arg == "tous" or arg == "tout" or arg == "classe" or arg == "all" or arg == "class" then
        CQ.PrintClassCatalog()
    elseif arg == "prochains" or arg == "prochain" or arg == "cout" or arg == "next" or arg == "cost" then
        CQ.PrintNextSpells()
    elseif arg == "debug" then
        CQ.TrainerDebug()
    else
        CQ.PrintLearnable(false, false)
    end
end)
Cmd("chaines chaine chains chain", function() CQ.PrintChains() end)
Cmd("horloge clock", function()
    DB.clock.shown = not DB.clock.shown
    CQ.ApplyClock()
    Print(T("Horloge ", "Clock ") .. OnOff(DB.clock.shown))
end)
Cmd("taille size", function(arg)
    local n = tonumber(arg)
    if n and n >= 0.5 and n <= 3 then
        DB.clock.scale = n
        CQ.ApplyClock()
        Print(T("Taille de l'horloge : ", "Clock size: ") .. n)
    else
        Print(T("Utilisation : /chill taille 1.5   (entre 0.5 et 3)", "Usage: /chill size 1.5   (between 0.5 and 3)"))
    end
end)
Cmd("12h", function() DB.clock.h24 = false end)
Cmd("24h", function() DB.clock.h24 = true end)
Cmd("recettes recette composants recipes recipe reagents", function(arg)
    if arg == "reset" then
        DB.recipes.pos = nil
        Print(T("Position du panneau des composants remise par défaut.", "Reagent panel position reset."))
    else
        DB.recipes.shown = not DB.recipes.shown
        Print(T("Origine des composants (fenêtre des métiers) ", "Reagent sources (professions window) ") .. OnOff(DB.recipes.shown))
    end
    safe("recettes", CQ.RenderRecipePanel)
end)
Cmd("prochaine next", function()
    DB.nextq.shown = not DB.nextq.shown
    CQ.ApplyNext()
    Print(T("Bouton prochaine quête ", "Next quest button ") .. OnOff(DB.nextq.shown))
end)
Cmd("lecture reading read", function(arg)
    local n = tonumber(arg)
    if n then
        if n >= 1 and n <= 2 then
            DB.read.scale = n
            Print(T("Mode lecture : taille de la fenêtre : ", "Reading mode: window size: ") .. n)
        else
            Print(T("Utilisation : /chill lecture 1.4   (entre 1 et 2)", "Usage: /chill reading 1.4   (between 1 and 2)"))
        end
    else
        DB.read.enabled = not DB.read.enabled
        Print(T("Mode lecture ", "Reading mode ") .. OnOff(DB.read.enabled))
    end
end)
Cmd("quete quoi quest what", function() CQ.PrintQuestDetails() end)
Cmd("route feuille roadmap", function(arg) CQ.RouteCommand(arg) end)
Cmd("marques marque marks mark", function(arg) CQ.MarksCommand(arg) end)
Cmd("ping pings", function(arg) CQ.PingCommand(arg) end)
Cmd("marchand merchant vendeur", function(arg) CQ.MerchantCommand(arg) end)
Cmd("tchat chat", function() CQ.ToggleChat() end)
Cmd("sacs sac bags bag", function(arg) CQ.BagsCommand(arg) end)
Cmd("modules module", function() ToggleModules() end)
Cmd("rares rare", function(arg) CQ.RaresCommand(arg) end)
Cmd("buffs buff", function(arg) CQ.BuffsCommand(arg) end)
Cmd("barres bars", function(arg)
    local NEW = { on = true, off = true, deverrouiller = true, unlock = true, placer = true, move = true,
                  touches = true, keys = true, bind = true, options = true }
    if NEW[arg] then
        if arg == "options" then CQ.OpenOptions("actionbars") else CQ.BarsCommand(arg) end
        return
    end
    if arg == "maj" or arg == "fix" or arg == "corriger" then CQ.FixBarRanks()
    elseif arg == "vu" or arg == "vus" or arg == "seen" then CQ.DismissNewSpells()
    else
        local old, unb = CQ.BarIssues()
        if #old + #unb == 0 then Print("|cff55ff55" .. T("Tes barres sont à jour.", "Your action bars are up to date.") .. "|r") end
        for _, e in ipairs(old) do
            Print(string.format(T("  - %s : rang %s sur la barre, tu connais le rang %s", "  - %s: rank %s on the bar, you know rank %s"),
                e.name, tostring(e.current), tostring(e.highest)))
        end
        for _, e in ipairs(unb) do Print(string.format(T("  - %s : nouveau, sur aucune barre", "  - %s: new, on no bar"), e.name)) end
    end
    if CQ.RefreshBarsBtn then CQ.RefreshBarsBtn() end
end)
Cmd("courrier mail", function()
    DB.mail.on = not DB.mail.on
    Print(T("Courrier : bouton « Tout prendre » ", "Mail: « Take all » button ") .. OnOff(DB.mail.on))
end)
Cmd("abandon abandonner", function(arg) CQ.AbandonCommand(arg) end)
Cmd("erreurs erreur errors error bugs bug", function(arg) CQ.ErrorsCommand(arg) end)
Cmd("merci thanks thank", function(arg) CQ.ThanksCommand(arg) end)
Cmd("peche fishing fish", function(arg) CQ.FishingCommand(arg) end)
Cmd("alertes alerte alerts alert", function(arg) CQ.AlertsCommand(arg) end)
Cmd("macros macro", function(arg)
    if arg == "" then CQ.RouteCommand("macros") else CQ.MakeAllMacros() end
end)
Cmd("mobs mob monstres", function(arg) CQ.MobsCommand(arg) end)
Cmd("talents talent guide", function(arg, msg) CQ.TalentsCommand(arg, Rest(msg)) end)   -- un lien garde sa casse
Cmd("idee idea", function(_, msg)
    local txt = Rest(msg)
    local n = Fold(txt):match("^suppr%s+(%d+)$") or Fold(txt):match("^del%s+(%d+)$")
        or Fold(txt):match("^delete%s+(%d+)$") or Fold(txt):match("^remove%s+(%d+)$")
    if n then
        CQ.DeleteIdea(tonumber(n))
    elseif txt == "" then
        CQ.ToggleIdeaBox()
    else
        CQ.AddIdea(txt)
    end
end)
Cmd("idees ideas", function() CQ.PrintIdeas() end)
Cmd("copier claude copy", function(_, msg) CQ.ShowCopy(Rest(msg)) end)   -- on garde la casse de la question
Cmd("auto", function()
    DB.auto = not DB.auto
    Print(T("Parcours TomTom automatique (toute quête suivie) ", "Automatic TomTom route (any tracked quest) ") .. OnOff(DB.auto))
end)
Cmd("rappel reminder remind", function()
    DB.remind = not DB.remind
    Print(T("Rappel des quêtes à rendre ", "Turn-in reminder ") .. OnOff(DB.remind))
end)
Cmd("son sound", function()
    DB.sound = not DB.sound
    Print(T("Son ", "Sound ") .. OnOff(DB.sound))
end)
Cmd("verrou lock", function()
    DB.clock.locked = not DB.clock.locked
    Print(T("Déplacement ", "Moving ") .. (DB.clock.locked and ("|cffff5555" .. T("verrouillé", "locked") .. "|r")
        or ("|cff55ff55" .. T("possible", "allowed") .. "|r")))
end)
Cmd("reset", ResetPositions)
Cmd("langue lang language langage", function(arg)
    local NAMES = { francais = "fr", french = "fr", anglais = "en", english = "en", allemand = "de", german = "de",
                    deutsch = "de", espagnol = "es", spanish = "es", espanol = "es", italien = "it", italian = "it",
                    italiano = "it", portugais = "pt", portuguese = "pt", portugues = "pt" }
    local code = NAMES[arg] or arg
    if CQ.LANG_NAMES[code] then
        SwitchLanguage(code)
    elseif arg == "auto" then
        SwitchLanguage(nil)
    elseif arg == "" then
        OtherLanguage()                                     -- sans rien : anglais <-> langue du jeu
    else
        Print(T("Utilisation : /chill langue fr | en | de | es | it | pt | auto",
                "Usage: /chill language fr | en | de | es | it | pt | auto"))
    end
end)

SLASH_CHILLQUEST1 = "/chill"
SLASH_CHILLQUEST2 = "/cq"
SlashCmdList["CHILLQUEST"] = function(msg)
    if not DB then Print(T("pas encore chargé, réessaie dans un instant.", "not loaded yet, try again in a moment.")) return end
    msg = msg or ""
    local cmd, arg = Fold(msg):match("^%s*(%S*)%s*(.-)%s*$")
    local fn = commands[cmd or ""]
    if fn then fn(arg or "", msg)
    elseif msg:find("#tc%-") then CQ.TalentsCommand("importer", "importer " .. msg)   -- « /chill <lien Icy Veins> »
    else Help() end
end

------------------------------------------------------------------ accueil à la connexion
On("PLAYER_LOGIN", function()
    safe("minicarte", ApplyMinimapButton)
    C_Timer.After(6, function()
        if DB.last then
            Print(string.format(T("Dernière session : %s, %d niveau(x), %d quête(s) rendue(s).  ",
                "Last session: %s, %d level(s), %d quest(s) turned in.  "),
                FmtDur(DB.last.dur), DB.last.levels, DB.last.quests)
                .. CQ.Link("Détail", "Details", "lastsession", function() CQ.PrintSummary(true) end))
        end
        local n = CQ.ReadyCount()
        if n > 0 then
            Print(string.format(T("%d quête(s) à rendre dans ton journal.  ", "%d quest(s) to turn in in your quest log.  "), n)
                .. CQ.Link("Voir", "Show", "readylist", function() CQ.PrintReady() end))
        end
        safe("sorts", CQ.PrintLearnable, true, false)
    end)
end)

------------------------------------------------------------------ touches du clavier (1.4.0)
-- Bindings.xml déclare les touches ; le joueur les choisit dans le menu du jeu (Échap > Options >
-- Raccourcis > AddOns > ChillQuest). Chaque touche lance la commande /chill correspondante.
-- { nom, commande, libellé français, libellé anglais }
CQ.BINDINGS = {
    { "OPTIONS", "options", "Ouvrir / fermer les options", "Open / close the options" },
    { "BAGS", "sacs", "Ouvrir / fermer les sacs", "Open / close the bags" },
    { "ROUTE", "route", "Feuille de route", "Route window" },
    { "SPELLS", "sorts", "Sorts à apprendre (dans le tchat)", "Spells to learn (in the chat)" },
    { "IDEA", "idee", "Écrire une idée", "Write an idea" },
    { "CHAT", "tchat", "Cacher / montrer le tchat", "Hide / show the chat" },
    { "HUD", "hud", "HUD de récolte (minicarte en grand)", "Gathering HUD (big minimap)" },
    { "FIND", nil, "Rechercher partout (la loupe)", "Search everywhere (the magnifier)" },
    { "QUICK", nil, "Réponses rapides du tchat", "Chat quick replies" },
    { "TALK", nil, "Conversations (chuchotements)", "Conversations (whispers)" },
}
local function BindingNames()
    BINDING_HEADER_CHILLQUEST = "ChillQuest"
    for _, b in ipairs(CQ.BINDINGS) do _G["BINDING_NAME_CHILLQUEST_" .. b[1]] = T(b[3], b[4]) end
end
BindingNames()
CQ.OnLanguage(BindingNames)
CQ.UseDB(function() BindingNames() end)

-- bouton « Choisir mes touches » : ouvre le menu des raccourcis du jeu (client récent : Settings ;
-- ancien client : KeyBindingFrame) ; sinon, le chemin dans le tchat
CQ.OpenKeybindings = function()
    local ok = false
    if not (InCombatLockdown and InCombatLockdown()) then
        if Settings and Settings.OpenToCategory and Settings.KEYBINDINGS_CATEGORY_ID then
            ok = pcall(Settings.OpenToCategory, Settings.KEYBINDINGS_CATEGORY_ID)
        elseif KeyBindingFrame_LoadUI then
            ok = pcall(function() KeyBindingFrame_LoadUI() ShowUIPanel(KeyBindingFrame) end)
        end
    end
    if ok then
        optFrame:Hide()
        Print(T("Raccourcis du jeu : la rubrique ChillQuest est dans « AddOns », tout en bas.",
            "Game keybindings: the ChillQuest section is under \"AddOns\", at the bottom."))
    else
        Print(T("Pour choisir tes touches : Échap > Options > Raccourcis > AddOns > ChillQuest (hors combat).",
            "To choose your keys: Esc > Options > Keybindings > AddOns > ChillQuest (out of combat)."))
    end
end

-- appelée par Bindings.xml
function ChillQuest_Binding(name)
    for _, b in ipairs(CQ.BINDINGS) do
        if b[1] == name then
            if not b[2] then                                  -- action d'un autre fichier (loupe, réponses rapides)
                local fn = CQ.BindingActions and CQ.BindingActions[b[1]]
                if fn then fn() end
                return
            end
            SlashCmdList["CHILLQUEST"](b[2]) return
        end
    end
end

-- pour les boutons de l'horloge (Session.lua) : roue dentée = options, FR/EN = l'autre langue
CQ.ToggleOptions, CQ.OtherLanguage = ToggleOptions, OtherLanguage

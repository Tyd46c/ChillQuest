-- ChillQuest - feuille de route : la fenêtre « Route » (parchemin dans l'horloge, options, /chill route).
-- Tout suit le niveau du personnage, lu dans le jeu. Deux pages :
--   * Mon niveau : rappels de la classe (maintenant et bientôt), zones pour ton niveau, build de talents suivi ;
--   * Macros    : les macros utiles de la classe, créées d'un clic (ou copiées).
-- Au passage de niveau, les rappels et les zones qui commencent à ce niveau s'affichent dans le tchat.
--
-- Les sorts sont désignés par leur NUMÉRO : le nom vient du jeu, dans la langue du joueur, avec ses
-- accents (une macro dont le nom de sort est mal écrit ne fait rien). Le nom écrit ici ne sert que si le
-- jeu ne le donne pas.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, SetL, Print, safe, On, MakeButton, Tip, TipHide = CQ.T, CQ.SetL, CQ.Print, CQ.safe, CQ.On, CQ.MakeButton,
    CQ.Tip, CQ.TipHide
local DB
CQ.UseDB(function(db) DB = db end)

------------------------------------------------------------------ données : les sorts
-- clé -> { numéro du sort (rang 1), nom français, nom anglais }
local SP = {
    arcaneInt  = { 1459, "Intelligence des arcanes", "Arcane Intellect" },
    frostArmor = { 168, "Armure de givre", "Frost Armor" },
    iceArmor   = { 7302, "Armure de glace", "Ice Armor" },
    frostbolt  = { 116, "Éclair de givre", "Frostbolt" },
    iceLance   = { 1312002, "Javelot de glace", "Ice Lance" },
    frostNova  = { 122, "Nova de givre", "Frost Nova" },
    coneOfCold = { 120, "Cône de froid", "Cone of Cold" },
    blizzard   = { 10, "Blizzard", "Blizzard" },
    polymorph  = { 118, "Métamorphose", "Polymorph" },
    counter    = { 2139, "Contresort", "Counterspell" },
    blink      = { 1953, "Transfert", "Blink" },
    iceBlock   = { 11958, "Bloc de glace", "Ice Block" },
    iceBarrier = { 11426, "Barrière de glace", "Ice Barrier" },
    water      = { 5504, "Invocation d'eau", "Conjure Water" },
    food       = { 587, "Invocation de nourriture", "Conjure Food" },
    -- paladin (idées de PaladinMacros)
    sealRight  = { 21084, "Sceau de piété", "Seal of Righteousness" },
    judgement  = { 20271, "Jugement", "Judgement" },
    holyLight  = { 635, "Lumière sacrée", "Holy Light" },
    purify     = { 1152, "Purification", "Purify" },
    blessMight = { 19740, "Bénédiction de puissance", "Blessing of Might" },
    blessWis   = { 19742, "Bénédiction de sagesse", "Blessing of Wisdom" },
    blessProt  = { 1022, "Bénédiction de protection", "Blessing of Protection" },
    hammer     = { 853, "Marteau de la justice", "Hammer of Justice" },
    layOnHands = { 633, "Imposition des mains", "Lay on Hands" },
    divineProt = { 498, "Protection divine", "Divine Protection" },
    holyStrike = { nil, "Frappe sacrée", "Holy Strike" },      -- sort propre à WoW Forever : pas de numéro connu
    -- guerrier
    charge     = { 100, "Charge", "Charge" },
    heroic     = { 78, "Frappe héroïque", "Heroic Strike" },
    rend       = { 772, "Pourfendre", "Rend" },
    thunder    = { 6343, "Coup de tonnerre", "Thunder Clap" },
    hamstring  = { 1715, "Brise-genou", "Hamstring" },
    overpower  = { 7384, "Fulgurance", "Overpower" },
    execute    = { 5308, "Exécution", "Execute" },
    taunt      = { 355, "Provocation", "Taunt" },
    shieldBash = { 72, "Coup de bouclier", "Shield Bash" },
    battleShout = { 6673, "Cri de guerre", "Battle Shout" },
    -- prêtre
    fortitude  = { 1243, "Mot de pouvoir : Robustesse", "Power Word: Fortitude" },
    pwShield   = { 17, "Mot de pouvoir : Bouclier", "Power Word: Shield" },
    lesserHeal = { 2050, "Soins inférieurs", "Lesser Heal" },
    renew      = { 139, "Rénovation", "Renew" },
    swPain     = { 589, "Mot de l'ombre : Douleur", "Shadow Word: Pain" },
    mindBlast  = { 8092, "Attaque mentale", "Mind Blast" },
    smite      = { 585, "Châtiment", "Smite" },
    scream     = { 8122, "Cri psychique", "Psychic Scream" },
    dispel     = { 527, "Dissipation de la magie", "Dispel Magic" },
    fade       = { 586, "Oubli", "Fade" },
    -- voleur
    sinister   = { 1752, "Attaque pernicieuse", "Sinister Strike" },
    eviscerate = { 2098, "Éviscération", "Eviscerate" },
    stealth    = { 1784, "Camouflage", "Stealth" },
    sap        = { 6770, "Assommer", "Sap" },
    gouge      = { 1776, "Suriner", "Gouge" },
    kick       = { 1766, "Coup de pied", "Kick" },
    pickPocket = { 921, "Vol à la tire", "Pick Pocket" },
    sprint     = { 2983, "Sprint", "Sprint" },
    evasion    = { 5277, "Évasion", "Evasion" },
    vanish     = { 1856, "Disparition", "Vanish" },
    -- démoniste
    shadowBolt = { 686, "Trait de l'ombre", "Shadow Bolt" },
    immolate   = { 348, "Immolation", "Immolate" },
    corruption = { 172, "Corruption", "Corruption" },
    agony      = { 980, "Malédiction d'agonie", "Curse of Agony" },
    fear       = { 5782, "Peur", "Fear" },
    lifeTap    = { 1454, "Connexion", "Life Tap" },
    drainLife  = { 689, "Drain de vie", "Drain Life" },
    drainSoul  = { 1120, "Siphon d'âme", "Drain Soul" },
    funnel     = { 755, "Captation de vie", "Health Funnel" },
    -- chasseur
    hunterMark = { 1130, "Marque du chasseur", "Hunter's Mark" },
    autoShot   = { 75, "Tir automatique", "Auto Shot" },
    arcaneShot = { 3044, "Tir des arcanes", "Arcane Shot" },
    serpent    = { 1978, "Morsure de serpent", "Serpent Sting" },
    concussive = { 5116, "Trait de choc", "Concussive Shot" },
    raptor     = { 2973, "Attaque du raptor", "Raptor Strike" },
    wingClip   = { 2974, "Coupure d'ailes", "Wing Clip" },
    mendPet    = { 136, "Guérison du familier", "Mend Pet" },
    callPet    = { 883, "Appel du familier", "Call Pet" },
    revivePet  = { 982, "Ressusciter le familier", "Revive Pet" },
    feignDeath = { 5384, "Feindre la mort", "Feign Death" },
    -- chaman
    lightning  = { 403, "Éclair", "Lightning Bolt" },
    earthShock = { 8042, "Horion de terre", "Earth Shock" },
    flameShock = { 8050, "Horion de flammes", "Flame Shock" },
    frostShock = { 8056, "Horion de givre", "Frost Shock" },
    healWave   = { 331, "Vague de soins", "Healing Wave" },
    lesserWave = { 8004, "Vague de soins inférieurs", "Lesser Healing Wave" },
    purge      = { 370, "Purge", "Purge" },
    ghostWolf  = { 2645, "Loup fantôme", "Ghost Wolf" },
    -- druide
    wrath      = { 5176, "Colère", "Wrath" },
    moonfire   = { 8921, "Éclat lunaire", "Moonfire" },
    healTouch  = { 5185, "Toucher guérisseur", "Healing Touch" },
    rejuv      = { 774, "Récupération", "Rejuvenation" },
    regrowth   = { 8936, "Rétablissement", "Regrowth" },
    roots      = { 339, "Sarments", "Entangling Roots" },
    motw       = { 1126, "Marque du fauve", "Mark of the Wild" },
    thorns     = { 467, "Épines", "Thorns" },
    bear       = { 5487, "Forme d'ours", "Bear Form" },
    cat        = { 768, "Forme de félin", "Cat Form" },
}

------------------------------------------------------------------ données : les rappels
-- { premier niveau, dernier niveau, texte français, texte anglais, { sorts (clés de SP) pour les %s },
--   vérification (clé de CHECKS, plus bas) }
-- Avec une vérification, le rappel ne s'affiche que si elle répond oui ; ce qu'elle renvoie en plus
-- remplit les %s qui suivent ceux des sorts.
-- « tous » : pour toutes les classes ; puis par classe (UnitClass, 2e valeur).
local REMIND = {
    tous = {
        { 1, 59, "Déconnecte-toi dans une auberge ou une capitale : tu gagnes de l'XP de repos.",
                 "Log out in an inn or a capital city: you earn rested XP." },
    },
    MAGE = {
        { 1, 29, "Garde %s et %s actifs : relance-les après chaque mort.",
                 "Keep %s and %s up: recast them after every death.", { "arcaneInt", "frostArmor" } },
        { 30, 60, "Garde %s et %s actifs : relance-les après chaque mort.",
                  "Keep %s and %s up: recast them after every death.", { "arcaneInt", "iceArmor" } },
        { 30, 31, "Nouveau au niveau 30 : %s remplace %s (plus d'armure).",
                  "New at level 30: %s replaces %s (more armor).", { "iceArmor", "frostArmor" } },
        { 5, 60, "Pas de baguette équipée : elle achève les monstres sans dépenser de mana.",
                 "No wand equipped: it finishes off monsters without spending mana.", nil, "wand" },
        -- pas de rappel d'eau / nourriture invoquées : l'addon ForeverConsumables le fait déjà
        { 20, 20, "Niveau 20 : grand palier chez ton maître de classe (%s, entre autres).",
                  "Level 20: big step at your class trainer (%s, among others).", { "blizzard" } },
        { 20, 24, "%s : seulement sur des monstres bien groupés, sinon ils sortent de la zone.",
                  "%s: only on tightly packed monsters, otherwise they walk out of it.", { "blizzard" } },
    },
}

-- build de talents conseillé par la feuille de route (Builds.lua), par classe
local SUGGEST = { MAGE = "givre-solo" }

------------------------------------------------------------------ données : les macros
-- { nom français, nom anglais, lignes (%1, %2 = noms des sorts), sorts (clés de SP), rang 1 ?, note fr, note en }
-- Noms de macro : 16 caractères au plus (limite du jeu).
local MACROS = {
    MAGE = {
        { "M_EclairDeGivre", "M_Frostbolt", "#showtooltip %1\n/cast %1", { "frostbolt" } },
        { "M_EclairR1", "M_FrostboltR1", "#showtooltip %1\n/cast %1", { "frostbolt" }, true,
          "rang 1 : ralentir à bas coût quand tu fuis", "rank 1: cheap slow when you run away" },
        { "M_JavelotDeGlace", "M_IceLance", "#showtooltip %1\n/cast %1", { "iceLance" } },
        { "M_NovaDeGivre", "M_FrostNova", "#showtooltip %1\n/cast %1", { "frostNova" } },
        { "M_ConeDeFroid", "M_ConeOfCold", "#showtooltip %1\n/cast %1", { "coneOfCold" } },
        { "M_Blizzard", "M_Blizzard", "#showtooltip %1\n/cast %1", { "blizzard" } },
        { "M_Metamorphose", "M_Polymorph", "#showtooltip %1\n/cast [@mouseover,harm,nodead][harm,nodead] %1",
          { "polymorph" }, false, "sur l'ennemi sous la souris", "on the enemy under the mouse" },
        { "M_Contresort", "M_Counterspell",
          "#showtooltip %1\n/stopcasting\n/cast [@mouseover,harm,nodead][harm,nodead] %1",
          { "counter" }, false, "sur l'ennemi sous la souris", "on the enemy under the mouse" },
        { "M_Transfert", "M_Blink", "#showtooltip %1\n/cast %1", { "blink" } },
        { "M_BlocDeGlace", "M_IceBlock", "#showtooltip %1\n/stopcasting\n/cancelaura %1\n/cast %1", { "iceBlock" },
          false, "2e clic : annule le bloc", "2nd click: cancels the block" },
        { "M_EauNourriture", "M_WaterFood", "#showtooltip\n/cast [btn:1] %1; [btn:2] %2", { "water", "food" },
          false, "clic gauche : eau, clic droit : nourriture", "left-click: water, right-click: food" },
        { "M_BarriereGlace", "M_IceBarrier", "#showtooltip %1\n/cast %1", { "iceBarrier" }, false,
          "talent du niveau 40", "level 40 talent" },
    },
    -- les macros de PaladinMacros (/pala), mêmes noms : « Refaire » met à jour celles déjà créées
    PALADIN = {
        { "P_Sceau", "P_Seal", "#showtooltip %1\n/cast %1", { "sealRight" } },
        { "P_Jugement", "P_Judgement", "#showtooltip %1\n/startattack\n/cast %1", { "judgement" }, false,
          "lance aussi l'attaque", "also starts attacking" },
        { "P_Soin", "P_Heal", "#showtooltip %1\n/cast [@mouseover,help,nodead][help,nodead][@player] %1", { "holyLight" },
          false, "sur l'allié sous la souris, sinon sur toi", "on the ally under the mouse, else on you" },
        { "P_Purif", "P_Purify", "#showtooltip %1\n/cast [@mouseover,help,nodead][help,nodead][@player] %1", { "purify" },
          false, "sur l'allié sous la souris, sinon sur toi", "on the ally under the mouse, else on you" },
        { "P_Benedic", "P_Blessing", "#showtooltip\n/cast [mod:shift] %2; [mod:ctrl] %3; %1",
          { "blessMight", "blessWis", "blessProt" }, false, "Maj : sagesse, Ctrl : protection",
          "Shift: wisdom, Ctrl: protection" },
        { "P_Marteau", "P_Hammer", "#showtooltip %1\n/cast [@mouseover,harm,nodead][harm,nodead] %1", { "hammer" },
          false, "sur l'ennemi sous la souris", "on the enemy under the mouse" },
        { "P_Imposition", "P_LayOnHands",
          "#showtooltip %1\n/stopcasting\n/cast [@mouseover,help,nodead][help,nodead][@player] %1", { "layOnHands" },
          false, "coupe le sort en cours", "stops the current cast" },
        { "P_Panique", "P_Panic", "#showtooltip %1\n/stopcasting\n/cast %1", { "divineProt" }, false,
          "coupe le sort en cours", "stops the current cast" },
        { "P_Frappe", "P_HolyStrike", "#showtooltip %1\n/startattack\n/cast %1", { "holyStrike" } },
    },
    WARRIOR = {
        { "G_Charge", "W_Charge", "#showtooltip %1\n/startattack\n/cast %1", { "charge" } },
        { "G_FrappeHero", "W_HeroicStrike", "#showtooltip %1\n/startattack\n/cast %1", { "heroic" } },
        { "G_Pourfendre", "W_Rend", "#showtooltip %1\n/startattack\n/cast %1", { "rend" } },
        { "G_Tonnerre", "W_ThunderClap", "#showtooltip %1\n/cast %1", { "thunder" } },
        { "G_BriseGenou", "W_Hamstring", "#showtooltip %1\n/startattack\n/cast %1", { "hamstring" } },
        { "G_Fulgurance", "W_Overpower", "#showtooltip %1\n/startattack\n/cast %1", { "overpower" } },
        { "G_Execution", "W_Execute", "#showtooltip %1\n/startattack\n/cast %1", { "execute" } },
        { "G_Provocation", "W_Taunt", "#showtooltip %1\n/cast [@mouseover,harm,nodead][harm,nodead] %1", { "taunt" },
          false, "sur l'ennemi sous la souris", "on the enemy under the mouse" },
        { "G_CoupBouclier", "W_ShieldBash", "#showtooltip %1\n/cast [@mouseover,harm,nodead][harm,nodead] %1",
          { "shieldBash" }, false, "coupe le sort de l'ennemi sous la souris", "interrupts the enemy under the mouse" },
        { "G_CriDeGuerre", "W_BattleShout", "#showtooltip %1\n/cast %1", { "battleShout" } },
    },
    PRIEST = {
        { "Pr_Robustesse", "Pr_Fortitude", "#showtooltip %1\n/cast [@mouseover,help,nodead][help,nodead][@player] %1",
          { "fortitude" }, false, "sur l'allié sous la souris, sinon sur toi", "on the ally under the mouse, else on you" },
        { "Pr_Bouclier", "Pr_Shield", "#showtooltip %1\n/cast [@mouseover,help,nodead][help,nodead][@player] %1",
          { "pwShield" }, false, "sur l'allié sous la souris, sinon sur toi", "on the ally under the mouse, else on you" },
        { "Pr_Soin", "Pr_Heal", "#showtooltip %1\n/cast [@mouseover,help,nodead][help,nodead][@player] %1",
          { "lesserHeal" }, false, "sur l'allié sous la souris, sinon sur toi", "on the ally under the mouse, else on you" },
        { "Pr_Renovation", "Pr_Renew", "#showtooltip %1\n/cast [@mouseover,help,nodead][help,nodead][@player] %1",
          { "renew" }, false, "sur l'allié sous la souris, sinon sur toi", "on the ally under the mouse, else on you" },
        { "Pr_Douleur", "Pr_Pain", "#showtooltip %1\n/cast [@mouseover,harm,nodead][harm,nodead] %1", { "swPain" },
          false, "sur l'ennemi sous la souris", "on the enemy under the mouse" },
        { "Pr_Attaque", "Pr_MindBlast", "#showtooltip %1\n/cast %1", { "mindBlast" } },
        { "Pr_Chatiment", "Pr_Smite", "#showtooltip %1\n/cast %1", { "smite" } },
        { "Pr_Cri", "Pr_Scream", "#showtooltip %1\n/stopcasting\n/cast %1", { "scream" }, false,
          "coupe le sort en cours", "stops the current cast" },
        { "Pr_Dissiper", "Pr_Dispel", "#showtooltip %1\n/cast [@mouseover,exists,nodead][exists,nodead][@player] %1",
          { "dispel" }, false, "allié : enlève la magie ; ennemi : enlève ses buffs", "ally: removes magic; enemy: removes its buffs" },
        { "Pr_Oubli", "Pr_Fade", "#showtooltip %1\n/cast %1", { "fade" } },
    },
    ROGUE = {
        { "V_Pernicieuse", "R_Sinister", "#showtooltip %1\n/startattack\n/cast %1", { "sinister" } },
        { "V_Evisceration", "R_Eviscerate", "#showtooltip %1\n/startattack\n/cast %1", { "eviscerate" } },
        { "V_Camouflage", "R_Stealth", "#showtooltip %1\n/cast !%1", { "stealth" }, false,
          "ne t'en fait pas sortir par erreur", "never takes you out of it by mistake" },
        { "V_Assommer", "R_Sap", "#showtooltip %1\n/cast [@mouseover,harm,nodead][harm,nodead] %1", { "sap" }, false,
          "sur l'ennemi sous la souris", "on the enemy under the mouse" },
        { "V_Suriner", "R_Gouge", "#showtooltip %1\n/startattack\n/cast %1", { "gouge" } },
        { "V_CoupDePied", "R_Kick", "#showtooltip %1\n/cast [@mouseover,harm,nodead][harm,nodead] %1", { "kick" },
          false, "coupe le sort de l'ennemi sous la souris", "interrupts the enemy under the mouse" },
        { "V_VolTire", "R_PickPocket", "#showtooltip %1\n/cast [@mouseover,harm,nodead][harm,nodead] %1",
          { "pickPocket" }, false, "sur l'ennemi sous la souris", "on the enemy under the mouse" },
        { "V_Sprint", "R_Sprint", "#showtooltip %1\n/cast %1", { "sprint" } },
        { "V_Evasion", "R_Evasion", "#showtooltip %1\n/cast %1", { "evasion" } },
        { "V_Disparition", "R_Vanish", "#showtooltip %1\n/stopattack\n/cast %1", { "vanish" }, false,
          "arrête d'abord l'attaque", "stops attacking first" },
    },
    WARLOCK = {
        { "D_TraitOmbre", "Wl_ShadowBolt", "#showtooltip %1\n/cast %1", { "shadowBolt" } },
        { "D_Immolation", "Wl_Immolate", "#showtooltip %1\n/cast %1", { "immolate" } },
        { "D_Corruption", "Wl_Corruption", "#showtooltip %1\n/cast [@mouseover,harm,nodead][harm,nodead] %1",
          { "corruption" }, false, "sur l'ennemi sous la souris", "on the enemy under the mouse" },
        { "D_Agonie", "Wl_Agony", "#showtooltip %1\n/cast [@mouseover,harm,nodead][harm,nodead] %1", { "agony" },
          false, "sur l'ennemi sous la souris", "on the enemy under the mouse" },
        { "D_Peur", "Wl_Fear", "#showtooltip %1\n/cast [@mouseover,harm,nodead][harm,nodead] %1", { "fear" }, false,
          "sur l'ennemi sous la souris", "on the enemy under the mouse" },
        { "D_Connexion", "Wl_LifeTap", "#showtooltip %1\n/cast %1", { "lifeTap" } },
        { "D_DrainVie", "Wl_DrainLife", "#showtooltip %1\n/cast %1", { "drainLife" } },
        { "D_SiphonAme", "Wl_DrainSoul", "#showtooltip %1\n/cast %1", { "drainSoul" }, false,
          "à la fin du combat : un fragment d'âme", "at the end of a fight: a soul shard" },
        { "D_Captation", "Wl_Funnel", "#showtooltip %1\n/cast %1", { "funnel" }, false, "soigne ton démon",
          "heals your demon" },
        { "D_Attaque", "Wl_PetAttack", "#showtooltip\n/petattack [@mouseover,harm,nodead][harm,nodead]", {}, false,
          "ton démon attaque l'ennemi sous la souris", "your demon attacks the enemy under the mouse" },
    },
    HUNTER = {
        { "C_Marque", "H_Mark", "#showtooltip %1\n/cast [@mouseover,harm,nodead][harm,nodead] %1", { "hunterMark" },
          false, "sur l'ennemi sous la souris", "on the enemy under the mouse" },
        { "C_Ouverture", "H_Opener", "#showtooltip %1\n/petattack\n/cast %1", { "autoShot" }, false,
          "ton familier attaque, tu tires", "your pet attacks, you shoot" },
        { "C_TirArcanes", "H_ArcaneShot", "#showtooltip %1\n/cast %1", { "arcaneShot" } },
        { "C_Serpent", "H_Serpent", "#showtooltip %1\n/cast %1", { "serpent" } },
        { "C_TraitChoc", "H_Concussive", "#showtooltip %1\n/cast %1", { "concussive" } },
        { "C_Raptor", "H_Raptor", "#showtooltip %1\n/startattack\n/cast %1", { "raptor" } },
        { "C_Coupure", "H_WingClip", "#showtooltip %1\n/startattack\n/cast %1", { "wingClip" } },
        { "C_Familier", "H_Pet", "#showtooltip\n/cast [nopet] %2; [@pet,dead] %3; %1", { "mendPet", "callPet", "revivePet" },
          false, "appelle, ressuscite ou soigne ton familier", "calls, revives or heals your pet" },
        { "C_FeindreMort", "H_FeignDeath", "#showtooltip %1\n/stopattack\n/cast %1", { "feignDeath" } },
    },
    SHAMAN = {
        { "Ch_Eclair", "S_Lightning", "#showtooltip %1\n/cast %1", { "lightning" } },
        { "Ch_HorionTerre", "S_EarthShock", "#showtooltip %1\n/cast [@mouseover,harm,nodead][harm,nodead] %1",
          { "earthShock" }, false, "coupe le sort de l'ennemi sous la souris", "interrupts the enemy under the mouse" },
        { "Ch_HorionFlamme", "S_FlameShock", "#showtooltip %1\n/cast %1", { "flameShock" } },
        { "Ch_HorionGivre", "S_FrostShock", "#showtooltip %1\n/cast %1", { "frostShock" } },
        { "Ch_Soin", "S_Heal", "#showtooltip %1\n/cast [@mouseover,help,nodead][help,nodead][@player] %1", { "healWave" },
          false, "sur l'allié sous la souris, sinon sur toi", "on the ally under the mouse, else on you" },
        { "Ch_SoinRapide", "S_LesserHeal", "#showtooltip %1\n/cast [@mouseover,help,nodead][help,nodead][@player] %1",
          { "lesserWave" }, false, "sur l'allié sous la souris, sinon sur toi", "on the ally under the mouse, else on you" },
        { "Ch_Purge", "S_Purge", "#showtooltip %1\n/cast [@mouseover,harm,nodead][harm,nodead] %1", { "purge" }, false,
          "sur l'ennemi sous la souris", "on the enemy under the mouse" },
        { "Ch_Loup", "S_GhostWolf", "#showtooltip %1\n/cast %1", { "ghostWolf" } },
    },
    DRUID = {
        { "Dr_Colere", "Dr_Wrath", "#showtooltip %1\n/cast %1", { "wrath" } },
        { "Dr_EclatLunaire", "Dr_Moonfire", "#showtooltip %1\n/cast [@mouseover,harm,nodead][harm,nodead] %1",
          { "moonfire" }, false, "sur l'ennemi sous la souris", "on the enemy under the mouse" },
        { "Dr_Toucher", "Dr_HealTouch", "#showtooltip %1\n/cast [@mouseover,help,nodead][help,nodead][@player] %1",
          { "healTouch" }, false, "sur l'allié sous la souris, sinon sur toi", "on the ally under the mouse, else on you" },
        { "Dr_Recuperation", "Dr_Rejuv", "#showtooltip %1\n/cast [@mouseover,help,nodead][help,nodead][@player] %1",
          { "rejuv" }, false, "sur l'allié sous la souris, sinon sur toi", "on the ally under the mouse, else on you" },
        { "Dr_Retablir", "Dr_Regrowth", "#showtooltip %1\n/cast [@mouseover,help,nodead][help,nodead][@player] %1",
          { "regrowth" }, false, "sur l'allié sous la souris, sinon sur toi", "on the ally under the mouse, else on you" },
        { "Dr_Sarments", "Dr_Roots", "#showtooltip %1\n/cast [@mouseover,harm,nodead][harm,nodead] %1", { "roots" },
          false, "sur l'ennemi sous la souris", "on the enemy under the mouse" },
        { "Dr_Marque", "Dr_MarkWild", "#showtooltip %1\n/cast [@mouseover,help,nodead][help,nodead][@player] %1",
          { "motw" }, false, "sur l'allié sous la souris, sinon sur toi", "on the ally under the mouse, else on you" },
        { "Dr_Epines", "Dr_Thorns", "#showtooltip %1\n/cast [@mouseover,help,nodead][help,nodead][@player] %1",
          { "thorns" }, false, "sur l'allié sous la souris, sinon sur toi", "on the ally under the mouse, else on you" },
        { "Dr_Ours", "Dr_Bear", "#showtooltip %1\n/cast !%1", { "bear" }, false,
          "ne t'en fait pas sortir par erreur", "never takes you out of it by mistake" },
        { "Dr_Felin", "Dr_Cat", "#showtooltip %1\n/cast !%1", { "cat" }, false,
          "ne t'en fait pas sortir par erreur", "never takes you out of it by mistake" },
    },
}

------------------------------------------------------------------ données : les zones
-- { numéro de carte, niveau min, niveau max, camp } ; camp : "A" Alliance, "H" Horde, "C" les deux.
-- Le nom vient du jeu (C_Map.GetMapInfo), dans la langue du joueur. Les niveaux : ceux du jeu
-- (C_Map.GetMapLevels) s'il les donne, sinon ceux d'ici (tranches habituelles de WoW classique).
local ZONES = {
    { 1429, 1, 10, "A" }, { 1426, 1, 10, "A" }, { 1438, 1, 10, "A" },          -- Elwynn, Dun Morogh, Teldrassil
    { 1411, 1, 10, "H" }, { 1412, 1, 10, "H" }, { 1420, 1, 10, "H" },          -- Durotar, Mulgore, Tirisfal
    { 1436, 10, 20, "A" }, { 1432, 10, 20, "A" }, { 1439, 10, 20, "A" },       -- Marche de l'Ouest, Loch Modan, Sombrivage
    { 1413, 10, 25, "H" }, { 1421, 10, 20, "H" },                              -- Tarides, Forêt des Pins-Argentés
    { 1433, 15, 25, "A" }, { 1442, 15, 27, "C" }, { 1440, 18, 30, "C" },       -- Les Carmines, Serres-Rocheuses, Orneval
    { 1431, 18, 30, "A" }, { 1424, 20, 30, "C" }, { 1437, 20, 30, "A" },       -- Bois de la Pénombre, Contreforts, Paluns
    { 1441, 25, 35, "C" }, { 1416, 30, 40, "C" }, { 1417, 30, 40, "C" },       -- Mille pointes, Alterac, Arathi
    { 1443, 30, 40, "C" }, { 1434, 30, 45, "C" }, { 1445, 35, 45, "C" },       -- Désolace, Strangleronce, Marécage d'Âprefange
    { 1418, 35, 45, "C" }, { 1435, 35, 45, "C" }, { 1444, 40, 50, "C" },       -- Terres ingrates, Marais des Chagrins, Féralas
    { 1425, 40, 50, "C" }, { 1446, 40, 50, "C" }, { 1427, 43, 50, "C" },       -- Hinterlands, Tanaris, Gorge des Vents brûlants
    { 1447, 45, 55, "C" }, { 1419, 45, 55, "C" }, { 1449, 48, 55, "C" },       -- Azshara, Terres foudroyées, Un'Goro
    { 1448, 48, 55, "C" }, { 1428, 50, 58, "C" }, { 1422, 51, 58, "C" },       -- Gangrebois, Steppes ardentes, Maleterres de l'Ouest
    { 1423, 53, 60, "C" }, { 1452, 53, 60, "C" }, { 1451, 55, 60, "C" },       -- Maleterres de l'Est, Berceau-de-l'Hiver, Silithus
    { 1430, 55, 60, "C" },                                                     -- Défilé de Deuillevent
}
local MAX_ZONES = 8           -- zones affichées au plus dans la fenêtre
local AHEAD = 3               -- « bientôt » : jusqu'à 3 niveaux au-dessus du niveau actuel

------------------------------------------------------------------ petits outils
local function ClassToken()
    local _, token = UnitClass("player")
    return token
end

-- niveau du personnage ; juste après un passage de niveau, le jeu peut encore donner l'ancien : on garde
-- celui annoncé par l'événement
local levelSeen = 0
local function Level() return math.max(UnitLevel("player") or 1, levelSeen) end

-- nom d'un sort dans la langue du jeu ; sinon celui écrit dans SP
local function SpellName(key)
    local s = SP[key]
    if not s then return key end
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, s[1])
        if ok and type(n) == "string" and n ~= "" then return n end
    end
    if GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, s[1])
        if ok and type(n) == "string" and n ~= "" then return n end
    end
    return T(s[2], s[3])
end

-- le joueur connaît-il ce sort ? nil : le jeu ne sait pas répondre
local function Known(key)
    local id = SP[key] and SP[key][1]
    if not id then return nil end
    for _, fn in ipairs({ IsPlayerSpell, IsSpellKnown }) do
        if type(fn) == "function" then
            local ok, v = pcall(fn, id)
            if ok and v then return true end
        end
    end
    if type(IsPlayerSpell) == "function" or type(IsSpellKnown) == "function" then return false end
    return nil
end

------------------------------------------------------------------ vérifications
-- baguette : un mage ne peut mettre qu'une baguette dans l'emplacement à distance (18). nil : on ne sait pas
local function HasWand()
    if not GetInventoryItemID then return nil end
    local ok, id = pcall(GetInventoryItemID, "player", 18)
    if not ok then return nil end
    return id ~= nil
end

-- clé -> function() : afficher le rappel ?, valeurs pour les %s
local CHECKS = {
    wand = function() return HasWand() ~= true end,       -- on ne sait pas : on le rappelle, comme avant
}

------------------------------------------------------------------ rappels
-- le rappel s'applique-t-il en ce moment ? 2e valeur : son texte
local function Reminder(r)
    local extra = {}
    if r[6] then
        local show, v = CHECKS[r[6]]()
        if not show then return false end
        extra[1] = v
    end
    local args = {}
    for i, key in ipairs(r[5] or {}) do args[i] = "|cffffd100" .. SpellName(key) .. "|r" end
    for _, v in ipairs(extra) do args[#args + 1] = v end
    return true, string.format(T(r[3], r[4]), unpack(args))
end

local function ReminderText(r) return select(2, Reminder(r)) end

-- rappels de ce niveau (now) et de ceux qui arrivent (soon : ils commencent dans 1 à AHEAD niveaux)
local function Reminders(level)
    local now, soon = {}, {}
    for _, list in ipairs({ REMIND.tous, REMIND[ClassToken() or ""] or {} }) do
        for _, r in ipairs(list) do
            if level >= r[1] and level <= r[2] then
                local show, text = Reminder(r)
                if show then now[#now + 1] = text end
            elseif r[1] > level and r[1] <= level + AHEAD and not r[6] then   -- vérifié : seulement le moment venu
                soon[#soon + 1] = { r[1], ReminderText(r) }
            end
        end
    end
    table.sort(soon, function(a, b) return a[1] < b[1] end)
    return now, soon
end

------------------------------------------------------------------ zones
local function Side()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    if f == "Alliance" then return "A" end
    if f == "Horde" then return "H" end
end

-- niveaux d'une zone : ceux du jeu s'il les donne (3e valeur : true), sinon ceux de ZONES
local function ZoneLevels(z)
    if C_Map and C_Map.GetMapLevels then
        local ok, lo, hi = pcall(C_Map.GetMapLevels, z[1])
        if ok and type(lo) == "number" and type(hi) == "number" and lo > 0 and hi >= lo then return lo, hi, true end
    end
    return z[2], z[3], false
end

-- pour la carte du monde (MapPins.lua) : { { map, lo, hi }, ... }
CQ.MapZoneLevels = function()
    local out = {}
    for _, z in ipairs(ZONES) do
        local lo, hi = ZoneLevels(z)
        out[#out + 1] = { map = z[1], lo = lo, hi = hi }
    end
    return out
end

local function ZoneName(id)
    if not (C_Map and C_Map.GetMapInfo) then return nil end
    local ok, info = pcall(C_Map.GetMapInfo, id)
    if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then return info.name end
end

-- zones de ton camp (ou des deux) qui vont avec ce niveau : jusqu'à AHEAD niveaux au-dessus.
-- { {id=, name=, lo=, hi=, here=}, ... } triées par niveau ; 2e valeur : true si le jeu a donné les niveaux
local function ZonesFor(level)
    local side, here = Side(), C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local out, fromGame = {}, false
    for _, z in ipairs(ZONES) do
        if z[4] == "C" or not side or z[4] == side then
            local lo, hi, game = ZoneLevels(z)
            if hi >= level and lo <= level + AHEAD then
                local name = ZoneName(z[1])
                if name then
                    out[#out + 1] = { id = z[1], name = name, lo = lo, hi = hi, here = (z[1] == here) }
                    fromGame = fromGame or game
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.lo ~= b.lo then return a.lo < b.lo end
        return a.name < b.name
    end)
    return out, fromGame
end

local function ZoneLine(z, level)
    local color = (z.lo > level) and "|cffff9933" or "|cff55ff55"      -- orange : un peu haut pour toi
    return string.format("%s%s|r |cff999999(%d-%d)|r%s", color, z.name, z.lo, z.hi,
        z.here and (" |cff66ccff" .. T("<- tu es ici", "<- you are here") .. "|r") or "")
end

------------------------------------------------------------------ macros
local function MacroName(m) return T(m[1], m[2]) end

-- le texte de la macro, avec les noms des sorts du jeu (rang 1 : « Nom(Rang 1) »)
local function MacroBody(m)
    local names = {}
    for i, key in ipairs(m[4]) do
        local n = SpellName(key)
        if m[5] then
            local sub
            local fn = (C_Spell and C_Spell.GetSpellSubtext) or GetSpellSubtext
            if fn then
                local ok, s = pcall(fn, SP[key][1])
                if ok and type(s) == "string" and s:find("1") then sub = s end
            end
            n = n .. "(" .. (sub or T("Rang 1", "Rank 1")) .. ")"
        end
        names[i] = n
    end
    return (m[3]:gsub("%%(%d)", function(d) return names[tonumber(d)] or "" end))
end

-- index de la macro du joueur qui porte ce nom (français ou anglais), sinon nil
local function MacroIndex(m)
    if not GetMacroIndexByName then return nil end
    for _, name in ipairs({ m[1], m[2] }) do
        local ok, idx = pcall(GetMacroIndexByName, name)
        if ok and type(idx) == "number" and idx > 0 then return idx end
    end
end

local function Red(s) return "|cffff5555" .. s .. "|r" end

-- crée la macro (pour ce personnage), ou la met à jour si elle existe déjà
-- quiet : pas de message si tout va bien (création de toutes les macros) ; renvoie "created", "updated" ou nil
local function MakeMacro(m, quiet)
    if InCombatLockdown and InCombatLockdown() then
        Print(Red(T("Pas en combat : réessaie après.", "Not in combat: try again afterwards.")))
        return
    end
    if not (CreateMacro and GetMacroIndexByName) then
        Print(Red(T("Ce jeu ne laisse pas les addons créer de macro : utilise le bouton Copier.",
            "This game does not let addons create macros: use the Copy button.")))
        return
    end
    local name, body = MacroName(m), MacroBody(m)
    local idx = MacroIndex(m)
    if idx then
        local ok = pcall(EditMacro, idx, nil, nil, body)
        if not ok then
            Print(Red(T("Impossible de modifier cette macro.", "Could not change this macro.")))
            return
        end
        if not quiet then Print(string.format(T("Macro |cffffd100%s|r mise à jour.", "Macro |cffffd100%s|r updated."), name)) end
        return "updated"
    end
    local _, perChar = 0, 0
    if GetNumMacros then _, perChar = GetNumMacros() end
    if (perChar or 0) >= (MAX_CHARACTER_MACROS or 18) then
        Print(Red(string.format(T("Tes macros de personnage sont pleines (%d) : supprimes-en une dans /macro.",
            "Your character macros are full (%d): delete one in /macro."), MAX_CHARACTER_MACROS or 18)))
        return
    end
    local ok = pcall(CreateMacro, name, "INV_MISC_QUESTIONMARK", body, true)
    if not ok then
        Print(Red(T("Le jeu a refusé de créer la macro.", "The game refused to create the macro.")))
        return
    end
    if not quiet then
        Print(string.format(T("Macro |cffffd100%s|r créée. Ouvre /macro (onglet de ton personnage) et glisse-la sur ta barre.",
            "Macro |cffffd100%s|r created. Open /macro (your character's tab) and drag it to your bar."), name))
    end
    return "created"
end

-- toutes les macros de la classe d'un coup (comme /pala de PaladinMacros) ; s'arrête au premier refus
local function MakeAllMacros()
    local list = MACROS[ClassToken() or ""] or {}
    if #list == 0 then
        Print(T("Pas encore de macros pour ta classe.", "No macros for your class yet."))
        return
    end
    local made, updated = 0, 0
    for _, m in ipairs(list) do
        local r = MakeMacro(m, true)
        if not r then break end
        if r == "created" then made = made + 1 else updated = updated + 1 end
    end
    if made + updated > 0 then
        Print(string.format(T("Macros de ta classe : %d créées, %d mises à jour. Ouvre /macro (onglet de ton personnage) et glisse-les sur tes barres.",
            "Your class macros: %d created, %d updated. Open /macro (your character's tab) and drag them to your bars."),
            made, updated))
    end
end

------------------------------------------------------------------ la fenêtre
local W, H = 500, 520
local win = CreateFrame("Frame", "ChillQuestRoute", UIParent)
win:SetSize(W, H)
win:SetPoint("CENTER", 0, 40)
win:SetFrameStrata("DIALOG")
win:EnableMouse(true)
win:SetMovable(true)
win:SetClampedToScreen(true)
win:RegisterForDrag("LeftButton")
win:SetScript("OnDragStart", function(self) self:StartMoving() end)
win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
win.bg = win:CreateTexture(nil, "BACKGROUND")
win.bg:SetAllPoints()
win.bg:SetColorTexture(0, 0, 0, 0.9)
win.title = win:CreateFontString(nil, "OVERLAY")
win.title:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
win.title:SetPoint("TOPLEFT", 12, -10)
win.title:SetTextColor(1, 0.82, 0)
win:Hide()
table.insert(UISpecialFrames, "ChillQuestRoute")      -- Échap ferme la fenêtre
CQ.Skin(win)                                           -- habillage commun (bouton Fermer en haut à droite)

local function Text(parent, size, x, y, w)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    fs:SetPoint("TOPLEFT", x, y)
    if w then fs:SetWidth(w) end
    fs:SetJustifyH("LEFT")
    return fs
end

local closeBtn = MakeButton(win, "Fermer", "Close", 70, 0.18, 0.49, 0.29)
closeBtn:SetPoint("TOPRIGHT", -8, -8)
closeBtn:SetScript("OnClick", function() win:Hide() end)

-- onglets
local pages, tabs, current = {}, {}, "level"
local Refresh

local function ShowPage(name)
    current = name
    for k, p in pairs(pages) do p:SetShown(k == name) end
    for k, b in pairs(tabs) do b.bg:SetColorTexture(k == name and 0.23 or 0.2, k == name and 0.44 or 0.2,
        k == name and 0.83 or 0.24, 0.9) end
    safe("route", Refresh)
end

local function Tab(key, fr, en, x)
    local b = MakeButton(win, fr, en, 110, 0.2, 0.2, 0.24)
    b:SetPoint("TOPLEFT", x, -36)
    b:SetScript("OnClick", function() ShowPage(key) end)
    tabs[key] = b
    local p = CreateFrame("Frame", nil, win)
    p:SetPoint("TOPLEFT", 0, -64)
    p:SetPoint("BOTTOMRIGHT", 0, 0)
    pages[key] = p
    return p
end

------------------------------------------------------------------ page « Mon niveau »
local pLevel = Tab("level", "Mon niveau", "My level", 12)
local levelText = Text(pLevel, 12, 14, -6, W - 28)
levelText:SetSpacing(3)

local talentText = Text(pLevel, 12, 14, -380, W - 28)
local nextTalentBtn = MakeButton(pLevel, "Prochain talent", "Next talent", 150, 0.23, 0.44, 0.83)
nextTalentBtn:SetPoint("TOPLEFT", 12, -404)
nextTalentBtn:SetScript("OnClick", function() safe("talents", CQ.PrintTalents) end)
local suggestBtn = MakeButton(pLevel, nil, nil, 250, 0.18, 0.49, 0.29)
suggestBtn:SetPoint("LEFT", nextTalentBtn, "RIGHT", 8, 0)
suggestBtn:SetScript("OnClick", function()
    local key = SUGGEST[ClassToken() or ""]
    if key and CQ.ChooseBuildKey then safe("talents", CQ.ChooseBuildKey, key) end
    safe("route", Refresh)
end)
suggestBtn:SetScript("OnEnter", function(self)
    Tip(self, T("Suivre le build de la feuille de route", "Follow the route's build"))
    GameTooltip:AddLine(T("Le cadre vert de la fenêtre des talents montrera ses points, niveau par niveau.",
        "The green frame in the talent window will show its points, level by level."), 1, 1, 1)
    GameTooltip:AddLine(T("Tu peux revenir à un autre build dans les options (Changer de build).",
        "You can go back to another build in the options (Switch build)."), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
suggestBtn:SetScript("OnLeave", TipHide)

local function SuggestedName(key)
    for _, b in ipairs((CQ.BUILDS or {})[ClassToken() or ""] or {}) do
        if b.key == key then return T(b.fr, b.en) end
    end
end

local function RefreshLevel()
    local level = Level()
    local lines = {}
    local now, soon = Reminders(level)
    lines[#lines + 1] = "|cffffd100" .. T("Rappels", "Reminders") .. "|r"
    for _, s in ipairs(now) do lines[#lines + 1] = "  - " .. s end
    if #now == 0 then lines[#lines + 1] = "  |cff999999" .. T("Rien de spécial à ce niveau.", "Nothing special at this level.") .. "|r" end
    for _, s in ipairs(soon) do
        lines[#lines + 1] = string.format("  |cff999999" .. T("Niveau %d :", "Level %d:") .. "|r %s", s[1], s[2])
    end
    lines[#lines + 1] = " "
    local zones, fromGame = ZonesFor(level)
    lines[#lines + 1] = "|cffffd100" .. T("Zones pour ton niveau", "Zones for your level") .. "|r"
    for i = 1, math.min(#zones, MAX_ZONES) do lines[#lines + 1] = "  - " .. ZoneLine(zones[i], level) end
    if #zones == 0 then lines[#lines + 1] = "  |cff999999" .. T("Aucune zone trouvée.", "No zone found.") .. "|r" end
    if #zones > 0 then
        lines[#lines + 1] = "  |cff999999" .. (fromGame and T("Niveaux donnés par le jeu.", "Levels given by the game.")
            or T("Niveaux habituels de WoW classique (le jeu ne les donne pas).",
                 "Usual WoW Classic levels (the game does not give them).")) .. "|r"
    end
    levelText:SetText(table.concat(lines, "\n"))

    -- talents
    local key, name
    if CQ.CurrentBuildInfo then
        local ok, k, n = pcall(CQ.CurrentBuildInfo)
        if ok then key, name = k, n end
    end
    if name then
        talentText:SetText("|cffffd100" .. T("Talents", "Talents") .. "|r  " .. T("build suivi : ", "build followed: ")
            .. "|cffffffff" .. name .. "|r")
    else
        talentText:SetText("|cffffd100" .. T("Talents", "Talents") .. "|r  |cff999999"
            .. T("pas de build pour ta classe.", "no build for your class.") .. "|r")
    end
    local want = SUGGEST[ClassToken() or ""]
    local wantName = want and SuggestedName(want)
    if wantName and key ~= want and key ~= "givre-aoe" then
        suggestBtn.txt:SetText(T("Suivre ", "Follow ") .. wantName)
        suggestBtn:Show()
    else
        suggestBtn:Hide()
    end
end

------------------------------------------------------------------ page « Macros »
local pMacro = Tab("macros", "Macros", "Macros", 128)
local macroHelp = Text(pMacro, 11, 14, -4, W - 28)
SetL(macroHelp, "Créer : la macro est faite pour ce personnage, avec les noms de sorts du jeu. Ensuite : /macro, glisse-la sur ta barre.",
    "Create: the macro is made for this character, with the game's spell names. Then: /macro, drag it to your bar.")
local macroEmpty = Text(pMacro, 12, 14, -40, W - 28)
SetL(macroEmpty, "Pas encore de macros pour ta classe.", "No macros for your class yet.")

local copyBox = CreateFrame("EditBox", "ChillQuestRouteCopy", pMacro)
copyBox:SetMultiLine(true)
copyBox:SetAutoFocus(false)
copyBox:SetFont(STANDARD_TEXT_FONT, 12, "")
copyBox:SetPoint("BOTTOMLEFT", 14, 12)
copyBox:SetSize(W - 28, 62)
copyBox:SetTextColor(1, 1, 1)
copyBox.bg = copyBox:CreateTexture(nil, "BACKGROUND")
copyBox.bg:SetAllPoints()
copyBox.bg:SetColorTexture(0.12, 0.12, 0.15, 1)
copyBox:Hide()
local copyText = ""
copyBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() self:Hide() end)
copyBox:SetScript("OnTextChanged", function(self, user)
    if user and self:GetText() ~= copyText then self:SetText(copyText) self:HighlightText() end   -- lecture seule
end)
copyBox:SetScript("OnKeyUp", function(self, key)
    if key == "C" and IsControlKeyDown() then
        self:ClearFocus()
        self:Hide()
        Print(T("Macro copiée : dans /macro, crée une macro et colle-la (Ctrl+V).",
            "Macro copied: in /macro, create a macro and paste it (Ctrl+V)."))
    end
end)

local function ShowCopy(m)
    copyText = MacroBody(m)
    copyBox:SetText(copyText)
    copyBox:Show()
    copyBox:SetFocus()
    copyBox:HighlightText()
    Print(T("Ctrl+C pour copier la macro.", "Ctrl+C to copy the macro."))
end

local rows = {}
local function MacroRow(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, pMacro)
    r:SetSize(W - 24, 26)
    r:SetPoint("TOPLEFT", 12, -36 - (i - 1) * 28)
    r.name = Text(r, 12, 2, -2, 300)
    r.note = Text(r, 10, 2, -15, 300)
    r.note:SetTextColor(0.6, 0.6, 0.6)
    r.make = MakeButton(r, "Créer", "Create", 70, 0.18, 0.49, 0.29)
    r.make:SetPoint("TOPRIGHT", -78, -2)
    r.make:SetScript("OnClick", function() if r.m then safe("macro", MakeMacro, r.m) safe("route", Refresh) end end)
    r.copy = MakeButton(r, "Copier", "Copy", 70, 0.23, 0.44, 0.83)
    r.copy:SetPoint("TOPRIGHT", 0, -2)
    r.copy:SetScript("OnClick", function() if r.m then safe("macro", ShowCopy, r.m) end end)
    r.make:SetScript("OnEnter", function(self)
        if not r.m then return end
        Tip(self, MacroName(r.m))
        for line in (MacroBody(r.m) .. "\n"):gmatch("(.-)\n") do GameTooltip:AddLine(line, 1, 1, 1) end
        GameTooltip:Show()
    end)
    r.make:SetScript("OnLeave", TipHide)
    rows[i] = r
    return r
end

local function RefreshMacros()
    local list = MACROS[ClassToken() or ""] or {}
    macroEmpty:SetShown(#list == 0)
    for i, m in ipairs(list) do
        local r = MacroRow(i)
        r.m = m
        local spells = {}
        for _, key in ipairs(m[4]) do spells[#spells + 1] = SpellName(key) end
        local known = Known(m[4][1])
        local state = ""
        if MacroIndex(m) then
            state = "  |cff55ff55" .. T("(déjà dans tes macros)", "(already in your macros)") .. "|r"
        elseif known == false then
            state = "  |cff999999" .. T("(sort pas encore appris)", "(spell not learned yet)") .. "|r"
        end
        r.name:SetText("|cffffd100" .. MacroName(m) .. "|r  " .. table.concat(spells, " / ") .. state)
        r.note:SetText(m[6] and T(m[6], m[7]) or "")
        r.make.txt:SetText(MacroIndex(m) and T("Refaire", "Redo") or T("Créer", "Create"))
        r:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide() rows[i].m = nil end
end

------------------------------------------------------------------ rafraîchir, ouvrir
Refresh = function()
    if not (DB and win:IsShown()) then return end
    local cls = UnitClass("player")
    win.title:SetText(string.format(T("Feuille de route - niveau %d", "Route - level %d"), Level())
        .. (cls and ("  |cff999999" .. cls .. "|r") or ""))
    if current == "level" then RefreshLevel() else RefreshMacros() end
end

local function ToggleRoute(page)
    if win:IsShown() and (not page or page == current) then win:Hide() return end
    win:Show()
    ShowPage(page or current)
end

CQ.OnLanguage(function() safe("route", Refresh) end)

------------------------------------------------------------------ dans le tchat
local function PrintReminders(level, onlyNew)
    level = level or Level()
    local now, soon = Reminders(level)
    local printed = false
    for _, list in ipairs({ REMIND.tous, REMIND[ClassToken() or ""] or {} }) do
        for _, r in ipairs(list) do
            if (onlyNew and r[1] == level) or (not onlyNew and level >= r[1] and level <= r[2]) then
                local show, text = Reminder(r)
                if show then
                    local say = onlyNew and CQ.Notify or Print        -- niveau gagné : rappel à voir
                    say(T("Route : ", "Route: ") .. text)
                    printed = true
                end
            end
        end
    end
    if not onlyNew then
        if not printed then Print(T("Route : rien de spécial à ce niveau.", "Route: nothing special at this level.")) end
        for _, s in ipairs(soon) do
            Print(string.format(T("Route, niveau %d : ", "Route, level %d: "), s[1]) .. s[2])
        end
    end
    return printed, now
end

local function PrintZones(level, onlyNew)
    level = level or Level()
    local zones = ZonesFor(level)
    local names = {}
    for _, z in ipairs(zones) do
        if not onlyNew or z.lo == level then names[#names + 1] = ZoneLine(z, level) end
    end
    if #names > 0 then
        Print((onlyNew and T("Nouvelles zones pour ton niveau : ", "New zones for your level: ")
            or T("Zones pour ton niveau : ", "Zones for your level: ")) .. table.concat(names, ", "))
    elseif not onlyNew then
        Print(T("Aucune zone trouvée pour ton niveau.", "No zone found for your level."))
    end
end

local function RouteCommand(arg)
    if arg == "rappels" or arg == "rappel" or arg == "reminders" or arg == "reminder" then
        PrintReminders()
    elseif arg == "zones" or arg == "zone" then
        PrintZones()
    elseif arg == "macros tout" or arg == "macros all" or arg == "macro tout" or arg == "macro all" then
        MakeAllMacros()
    elseif arg == "macros" or arg == "macro" then
        ToggleRoute("macros")
    elseif arg == "on" or arg == "oui" or arg == "off" or arg == "non" then
        DB.route.remind = (arg == "on" or arg == "oui")
        Print(T("Rappels de la route au passage de niveau ", "Route reminders on level up ")
            .. (DB.route.remind and ("|cff55ff55" .. T("activés", "on") .. "|r") or ("|cffff5555" .. T("désactivés", "off") .. "|r")))
    else
        ToggleRoute()
    end
end

------------------------------------------------------------------ bouton dans l'horloge (parchemin, à gauche de la roue dentée)
local routeBtn = CreateFrame("Button", nil, CQ.clock)
routeBtn:SetSize(16, 16)
routeBtn:SetPoint("TOPRIGHT", -24, -4)
routeBtn.icon = routeBtn:CreateTexture(nil, "ARTWORK")
routeBtn.icon:SetAllPoints()
routeBtn.icon:SetTexture("Interface\\Icons\\INV_Scroll_03")
routeBtn:SetAlpha(0.7)
routeBtn:SetScript("OnClick", function() ToggleRoute() end)
routeBtn:SetScript("OnEnter", function(self)
    self:SetAlpha(1)
    Tip(self, T("Feuille de route", "Route"))
    GameTooltip:AddLine(T("Rappels, zones pour ton niveau, build de talents, macros.",
        "Reminders, zones for your level, talent build, macros."), 1, 1, 1)
    GameTooltip:AddLine(T("Clic : ouvrir / fermer", "Click: open / close"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
routeBtn:SetScript("OnLeave", function(self) self:SetAlpha(0.7) TipHide() end)

------------------------------------------------------------------ événements
-- niveau gagné : le jeu donne le nouveau niveau (UnitLevel peut encore donner l'ancien)
On("PLAYER_LEVEL_UP", function(level)
    if not DB then return end
    level = tonumber(level) or Level()
    levelSeen = level
    if DB.route.remind then
        C_Timer.After(4, function()       -- après les messages du maître et du guide de talents
            safe("route", PrintReminders, level, true)
            safe("route", PrintZones, level, true)
        end)
    end
    safe("route", Refresh)
end)
On("ZONE_CHANGED_NEW_AREA", function() safe("route", Refresh) end)
On("PLAYER_EQUIPMENT_CHANGED", function() if win:IsShown() and current == "level" then safe("route", Refresh) end end)
On("SPELLS_CHANGED", function() if win:IsShown() and current == "macros" then safe("route", Refresh) end end)
On("UPDATE_MACROS", function() if win:IsShown() and current == "macros" then safe("route", Refresh) end end)

------------------------------------------------------------------ ce que les autres fichiers utilisent
CQ.ToggleRoute, CQ.RouteCommand, CQ.PrintRouteReminders, CQ.PrintRouteZones = ToggleRoute, RouteCommand,
    function() PrintReminders() end, function() PrintZones() end
CQ.RouteMakeMacro = function(i) MakeMacro((MACROS[ClassToken() or ""] or {})[i]) end
CQ.MakeAllMacros = function() safe("macro", MakeAllMacros) safe("route", Refresh) end
CQ.RouteMacroBody = function(i) return MacroBody((MACROS[ClassToken() or ""] or {})[i]) end

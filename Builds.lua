-- ChillQuest - les builds de talents : un fichier de données.
--
-- Deux sortes de builds :
--   * ceux des guides de montée en niveau d'Icy Veins (icy-veins.com/wow-forever), crédités à leurs
--     auteurs : le bloc en bas du fichier, écrit par outils\builds_icyveins.py (ne pas le modifier à la
--     main : changer outils\builds_icyveins.txt puis relancer l'outil, qui vérifie chaque build) ;
--   * les nôtres, écrits à la main au format ci-dessous, avant ou après ce bloc.
--
-- Un build = les talents dans l'ordre où l'on place les points, un point par niveau à partir du
-- niveau 10 (51 points jusqu'au niveau 60). Une ligne par talent :
--     { numéro du sort, rang visé },   -- nom en clair (pour nous : le jeu ne lit pas ce commentaire)
-- « rang visé » : on monte ce talent jusqu'à ce rang. { 11070, 2 } puis plus loin { 11070, 5 } :
-- deux points, d'autres talents, puis les trois derniers points.
--
-- Les talents sont désignés par leur NUMÉRO de sort, le même dans toutes les langues : le nom affiché
-- vient du jeu, dans la langue du joueur. Pour avoir les numéros de ta classe : dans le jeu,
-- /chill talents export, puis Ctrl+C. Chaque talent y est déjà écrit sous cette forme, rangé par
-- arbre et par rangée, avec son nom dans la langue de ton jeu.
--
-- Build(classe, clé, nom français, nom anglais, { talents })
--   classe : WARRIOR, PALADIN, HUNTER, ROGUE, PRIEST, SHAMAN, MAGE, WARLOCK, DRUID
--   clé    : un mot court sans espace, unique pour la classe ; le choix du joueur est gardé sous ce
--            mot (ne pas le changer d'une version à l'autre).
-- Tant que le joueur n'a pas choisi (/chill talents liste, puis choisir N), le guide suit le build le plus
-- proche des talents déjà placés ; sans aucun talent placé, le premier build de la classe.
local ADDON, CQ = ...

local builds = {}       -- [classe] = { {key, fr, en, steps}, ... } dans l'ordre du fichier
local links = {}        -- [classe] = { [caractère d'un lien Icy Veins] = { sort, rang max } }

local function Build(class, key, fr, en, steps)
    builds[class] = builds[class] or {}
    table.insert(builds[class], { key = key, fr = fr, en = en, steps = steps })
end

local function IcyVeinsLinks(class, t) links[class] = t end

CQ.BUILDS, CQ.Build, CQ.ICYVEINS_LINKS = builds, Build, links

-- Modèle (à recopier sans les tirets du début des lignes, avec les numéros donnés par l'export) :
--
-- Build("MAGE", "givre", "Givre (montée en niveau)", "Frost (leveling)", {
--     { 11071, 2 },   -- Morsure du givre 2/2            (niveaux 10-11)
--     { 11070, 5 },   -- Éclair de givre amélioré 5/5    (niveaux 12-16)
--     { 11189, 2 },   -- Gardien de glace 2/2            (niveaux 17-18)
--     -- ...
-- })

------------------------------------------------------------------ les builds

-- >>> builds Icy Veins : bloc écrit par outils\builds_icyveins.py (ne pas modifier à la main)
-- Données de talents Icy Veins 71309-de92effd. Noms des talents en anglais (ceux du jeu s'affichent
-- dans la langue du joueur). Pour mettre à jour : outils\builds_icyveins.txt puis l'outil.

------------------------------------------------------------------ DRUIDE (DRUID)

-- Combat farouche : guide Icy Veins de Meyra, mis à jour le 15/11/2026.
-- https://www.icy-veins.com/wow-forever/feral-druid-leveling
Build("DRUID", "iv-feral", "Combat farouche - Icy Veins (Meyra)", "Feral - Icy Veins (Meyra)", {
    { 16934, 5 },         -- Ferocity 5/5                          (niv. 10-14)
    { 16947, 3 },         -- Feral Instinct 3/3                    (niv. 15-17)
    { 17002, 2 },         -- Feral Swiftness 2/2                   (niv. 18-19)
    { 1238122, 1 },       -- Feral Charge 1/1                      (niv. 20)
    { 16998, 2 },         -- Savage Fury 2/2                       (niv. 21-22)
    { 16942, 2 },         -- Sharpened Claws 2/2                   (niv. 23-24)
    { 1328617, 1 },       -- Lacerate 1/1                          (niv. 25)
    { 16958, 2 },         -- Blood Frenzy 2/2                      (niv. 26-27)
    { 1328613, 1 },       -- Predatory Discipline 1/1              (niv. 28)
    { 16972, 1 },         -- Predatory Strikes 1/3                 (niv. 29)
    { 17007, 1 },         -- Leader of the Pack 1/1                (niv. 30)
    { 1223242, 2 },       -- Natural Instinct 2/2                  (niv. 31-32)
    { 16972, 3 },         -- Predatory Strikes 3/3                 (niv. 33-34)
    { 1223246, 5 },       -- Rend and Tear 5/5                     (niv. 35-39)
    { 407995, 1 },        -- Primal Bite 1/1                       (niv. 40)
    { 1322605, 1 },       -- Shifting Power 1/1                    (niv. 41)
    { 17003, 5 },         -- Heart of the Wild 5/5                 (niv. 42-46)
    { 17069, 5 },         -- Naturalist 5/5                        (niv. 47-51)
    { 1223081, 5 },       -- Genesis 5/5                           (niv. 52-56)
    { 16819, 2 },         -- Nature's Reach 2/2                    (niv. 57-58)
    { 1223082, 2 },       -- Nature's Majesty 2/2                  (niv. 59-60)
})

-- Équilibre : guide Icy Veins de Voulk, mis à jour le 04/11/2026.
-- https://www.icy-veins.com/wow-forever/balance-druid-leveling
Build("DRUID", "iv-balance", "Équilibre - Icy Veins (Voulk)", "Balance - Icy Veins (Voulk)", {
    { 16814, 5 },         -- Starlight Wrath 5/5                   (niv. 10-14)
    { 16819, 2 },         -- Nature's Reach 2/2                    (niv. 15-16)
    { 16845, 1 },         -- Moonglow 1/3                          (niv. 17)
    { 1223082, 2 },       -- Nature's Majesty 2/2                  (niv. 18-19)
    { 1223083, 1 },       -- Nature's Splendor 1/1                 (niv. 20)
    { 16845, 3 },         -- Moonglow 3/3                          (niv. 21-22)
    { 1223081, 2 },       -- Genesis 2/5                           (niv. 23-24)
    { 5570, 1 },          -- Insect Swarm 1/1                      (niv. 25)
    { 17063, 5 },         -- Nature's Focus 5/5                    (niv. 26-30)
    { 17106, 3 },         -- Reflection 3/3                        (niv. 31-33)
    { 1223081, 5 },       -- Genesis 5/5                           (niv. 34-36)
    { 16821, 1 },         -- Moon and Stars 1/2                    (niv. 37)
    { 16880, 1 },         -- Nature's Grace 1/1                    (niv. 38)
    { 408248, 3 },        -- Eclipse 3/3                           (niv. 39-41)
    { 16821, 2 },         -- Moon and Stars 2/2                    (niv. 42)
    { 16850, 2 },         -- Improved Starfire 2/2                 (niv. 43-44)
    { 16909, 3 },         -- Vengeance 3/5                         (niv. 45-47)
    { 24858, 1 },         -- Moonkin Form 1/1                      (niv. 48)
    { 16909, 5 },         -- Vengeance 5/5                         (niv. 49-50)
    { 17069, 2 },         -- Naturalist 2/5                        (niv. 51-52)
    { 1328621, 1 },       -- Bloom 1/1                             (niv. 53)
    { 17069, 5 },         -- Naturalist 5/5                        (niv. 54-56)
    { 17003, 4 },         -- Heart of the Wild 4/5                 (niv. 57-60)
})

-- Restauration : guide Icy Veins de Voulk, mis à jour le 04/11/2026.
-- https://www.icy-veins.com/wow-forever/restoration-druid-leveling
Build("DRUID", "iv-resto", "Restauration - Icy Veins (Voulk)", "Restoration - Icy Veins (Voulk)", {
    { 16814, 5 },         -- Starlight Wrath 5/5                   (niv. 10-14)
    { 17063, 5 },         -- Nature's Focus 5/5                    (niv. 15-19)
    { 17106, 3 },         -- Reflection 3/3                        (niv. 20-22)
    { 16819, 2 },         -- Nature's Reach 2/2                    (niv. 23-24)
    { 1223082, 2 },       -- Nature's Majesty 2/2                  (niv. 25-26)
    { 16845, 1 },         -- Moonglow 1/3                          (niv. 27)
    { 1223083, 1 },       -- Nature's Splendor 1/1                 (niv. 28)
    { 16845, 3 },         -- Moonglow 3/3                          (niv. 29-30)
    { 1223081, 2 },       -- Genesis 2/5                           (niv. 31-32)
    { 5570, 1 },          -- Insect Swarm 1/1                      (niv. 33)
    { 17069, 2 },         -- Naturalist 2/5                        (niv. 34-35)
    { 1328621, 1 },       -- Bloom 1/1                             (niv. 36)
    { 17069, 5 },         -- Naturalist 5/5                        (niv. 37-39)
    { 17104, 1 },         -- Gift of Nature 1/5                    (niv. 40)
    { 18562, 1 },         -- Swiftmend 1/1                         (niv. 41)
    { 17104, 5 },         -- Gift of Nature 5/5                    (niv. 42-45)
    { 17116, 1 },         -- Nature's Swiftness 1/1                (niv. 46)
    { 1309631, 3 },       -- Living Spirit 3/3                     (niv. 47-49)
    { 17111, 3 },         -- Improved Rejuvenation 3/3             (niv. 50-52)
    { 17074, 5 },         -- Improved Regrowth 5/5                 (niv. 53-57)
    { 408120, 1 },        -- Wild Growth 1/1                       (niv. 58)
    { 1223081, 4 },       -- Genesis 4/5                           (niv. 59-60)
})

------------------------------------------------------------------ CHASSEUR (HUNTER)

-- Maîtrise des bêtes : guide Icy Veins de Impakt, mis à jour le 16/11/2026.
-- https://www.icy-veins.com/wow-forever/beast-mastery-hunter-leveling
Build("HUNTER", "iv-bm", "Maîtrise des bêtes - Icy Veins (Impakt)", "Beast Mastery - Icy Veins (Impakt)", {
    { 19552, 5 },         -- Deadly Aspects 5/5                    (niv. 10-14)
    { 1223755, 2 },       -- Focused Fire 2/2                      (niv. 15-16)
    { 24443, 2 },         -- Improved Revive Pet 2/2               (niv. 17-18)
    { 19583, 1 },         -- Endurance Training 1/5                (niv. 19)
    { 19559, 2 },         -- Pathfinding 2/2                       (niv. 20-21)
    { 19596, 1 },         -- Bestial Swiftness 1/1                 (niv. 22)
    { 19616, 2 },         -- Unleashed Fury 2/5                    (niv. 23-24)
    { 1293241, 1 },       -- Summon Hawk 1/1                       (niv. 25)
    { 19616, 5 },         -- Unleashed Fury 5/5                    (niv. 26-28)
    { 19598, 1 },         -- Ferocity 1/5                          (niv. 29)
    { 19590, 2 },         -- Bestial Discipline 2/2                (niv. 30-31)
    { 19598, 5 },         -- Ferocity 5/5                          (niv. 32-35)
    { 19577, 1 },         -- Intimidation 1/1                      (niv. 36)
    { 19621, 3 },         -- Frenzy 3/5                            (niv. 37-39)
    { 19574, 1 },         -- Bestial Wrath 1/1                     (niv. 40)
    { 19621, 4 },         -- Frenzy 4/5                            (niv. 41)
    { 19426, 5 },         -- Lethal Attacks 5/5                    (niv. 42-46)
    { 1223984, 5 },       -- Careful Aim 5/5                       (niv. 47-51)
    { 415405, 2 },        -- Rapid Killing 2/2                     (niv. 52-53)
    { 24293, 5 },         -- Improved Tracking 5/5                 (niv. 54-58)
    { 1310661, 2 },       -- Improved Stings 2/3                   (niv. 59-60)
})

-- Précision : guide Icy Veins de Impakt, mis à jour le 16/11/2026.
-- https://www.icy-veins.com/wow-forever/marksmanship-hunter-leveling
Build("HUNTER", "iv-mm", "Précision - Icy Veins (Impakt)", "Marksmanship - Icy Veins (Impakt)", {
    { 19426, 5 },         -- Lethal Attacks 5/5                    (niv. 10-14)
    { 1223984, 5 },       -- Careful Aim 5/5                       (niv. 15-19)
    { 415405, 2 },        -- Rapid Killing 2/2                     (niv. 20-21)
    { 1310661, 3 },       -- Improved Stings 3/3                   (niv. 22-24)
    { 1299346, 1 },       -- Trueshot Aura 1/1                     (niv. 25)
    { 19485, 4 },         -- Mortal Shots 4/5                      (niv. 26-29)
    { 1223987, 2 },       -- Rapid Recuperation 2/2                (niv. 30-31)
    { 19485, 5 },         -- Mortal Shots 5/5                      (niv. 32)
    { 19461, 2 },         -- Barrage 2/3                           (niv. 33-34)
    { 19507, 5 },         -- Ranged Weapon Specialization 5/5      (niv. 35-39)
    { 1310687, 1 },       -- Sniper Shot 1/1                       (niv. 40)
    { 19552, 5 },         -- Deadly Aspects 5/5                    (niv. 41-45)
    { 1223755, 2 },       -- Focused Fire 2/2                      (niv. 46-47)
    { 24443, 2 },         -- Improved Revive Pet 2/2               (niv. 48-49)
    { 19583, 1 },         -- Endurance Training 1/5                (niv. 50)
    { 19559, 2 },         -- Pathfinding 2/2                       (niv. 51-52)
    { 19596, 1 },         -- Bestial Swiftness 1/1                 (niv. 53)
    { 19461, 3 },         -- Barrage 3/3                           (niv. 54)
    { 19616, 2 },         -- Unleashed Fury 2/5                    (niv. 55-56)
    { 1293241, 1 },       -- Summon Hawk 1/1                       (niv. 57)
    { 19616, 5 },         -- Unleashed Fury 5/5                    (niv. 58-60)
})

-- Survie : guide Icy Veins de Impakt, mis à jour le 20/11/2026.
-- https://www.icy-veins.com/wow-forever/survival-hunter-leveling
Build("HUNTER", "iv-survival", "Survie - Icy Veins (Impakt)", "Survival - Icy Veins (Impakt)", {
    { 24293, 5 },         -- Improved Tracking 5/5                 (niv. 10-14)
    { 19159, 2 },         -- Savage Strikes 2/2                    (niv. 15-16)
    { 19255, 3 },         -- Survivalist 3/5                       (niv. 17-19)
    { 19290, 3 },         -- Surefooted 3/3                        (niv. 20-22)
    { 19239, 2 },         -- Clever Traps 2/2                      (niv. 23-24)
    { 1310627, 5 },       -- Predator's Edge 5/5                   (niv. 25-29)
    { 1317257, 1 },       -- Strider Kick 1/1                      (niv. 30)
    { 440529, 2 },        -- Resourcefulness 2/2                   (niv. 31-32)
    { 1310532, 2 },       -- Expose Prey 2/2                       (niv. 33-34)
    { 19552, 5 },         -- Deadly Aspects 5/5                    (niv. 35-39)
    { 1223755, 2 },       -- Focused Fire 2/2                      (niv. 40-41)
    { 19426, 5 },         -- Lethal Attacks 5/5                    (niv. 42-46)
    { 1223984, 5 },       -- Careful Aim 5/5                       (niv. 47-51)
    { 19168, 5 },         -- Lightning Reflexes 5/5                (niv. 52-56)
    { 1310533, 1 },       -- Lacerating Strikes 1/1                (niv. 57)
    { 19376, 2 },         -- Survival Tactics 2/2                  (niv. 58-59)
    { 1310496, 1 },       -- Survivalist's Discipline 1/2          (niv. 60)
})

------------------------------------------------------------------ MAGE (MAGE)

-- Givre : guide Icy Veins de Teloril, mis à jour le 17/11/2026.
-- https://www.icy-veins.com/wow-forever/frost-mage-leveling
Build("MAGE", "iv-frost", "Givre - Icy Veins (Teloril)", "Frost - Icy Veins (Teloril)", {
    { 29438, 2 },         -- Precision 2/3                         (niv. 10-11)
    { 11070, 3 },         -- Improved Frostbolt 3/5                (niv. 12-14)
    { 11071, 3 },         -- Frostbite 3/3                         (niv. 15-17)
    { 11070, 5 },         -- Improved Frostbolt 5/5                (niv. 18-19)
    { 1312002, 1 },       -- Ice Lance 1/1                         (niv. 20)
    { 11207, 4 },         -- Ice Shards 4/5                        (niv. 21-24)
    { 11170, 3 },         -- Shatter 3/3                           (niv. 25-27)
    { 11207, 5 },         -- Ice Shards 5/5                        (niv. 28)
    { 11958, 1 },         -- Ice Block 1/1                         (niv. 29)
    { 400647, 2 },        -- Fingers of Frost 2/2                  (niv. 30-31)
    { 12472, 1 },         -- Cold Snap 1/1                         (niv. 32)
    { 11190, 3 },         -- Improved Cone of Cold 3/3             (niv. 33-35)
    { 11160, 3 },         -- Frost Channeling 3/3                  (niv. 36-38)
    { 11185, 1 },         -- Improved Blizzard 1/3                 (niv. 39)
    { 11426, 1 },         -- Ice Barrier 1/1                       (niv. 40)
    { 29438, 3 },         -- Precision 3/3                         (niv. 41)
    { 11180, 5 },         -- Winter's Chill 5/5                    (niv. 42-46)
    { 16757, 2 },         -- Arctic Reach 2/2                      (niv. 47-48)
    { 11175, 2 },         -- Permafrost 2/3                        (niv. 49-50)
    { 11185, 3 },         -- Improved Blizzard 3/3                 (niv. 51-52)
    { 11189, 1 },         -- Frost Warding 1/2                     (niv. 53)
    { 28574, 3 },         -- Arcane Resilience 3/3                 (niv. 54-56)
    { 6057, 2 },          -- Wand Specialization 2/2               (niv. 57-58)
    { 11210, 2 },         -- Arcane Subtlety 2/2                   (niv. 59-60)
})

-- Feu : guide Icy Veins de Farmerfarms, mis à jour le 19/11/2026.
-- https://www.icy-veins.com/wow-forever/fire-mage-leveling
Build("MAGE", "iv-fire", "Feu - Icy Veins (Farmerfarms)", "Fire - Icy Veins (Farmerfarms)", {
    { 6057, 2 },          -- Wand Specialization 2/2               (niv. 10-11)
    { 11237, 3 },         -- Improved Channeling 3/5               (niv. 12-14)
    { 400588, 2 },        -- Missile Barrage 2/2                   (niv. 15-16)
    { 11213, 3 },         -- Arcane Concentration 3/5              (niv. 17-19)
    { 400574, 1 },        -- Arcane Blast 1/1                      (niv. 20)
    { 29438, 2 },         -- Precision 2/3                         (niv. 21-22)
    { 11237, 5 },         -- Improved Channeling 5/5               (niv. 23-24)
    { 11213, 5 },         -- Arcane Concentration 5/5              (niv. 25-26)
    { 18462, 3 },         -- Arcane Meditation 3/3                 (niv. 27-29)
    { 18459, 5 },         -- Incineration 5/5                      (niv. 30-34)
    { 11069, 5 },         -- Accelerant 5/5                        (niv. 35-39)
    { 11078, 2 },         -- Improved Fire Blast 2/2               (niv. 40-41)
    { 11119, 2 },         -- Ignite 2/5                            (niv. 42-43)
    { 11366, 1 },         -- Pyroblast 1/1                         (niv. 44)
    { 400624, 1 },        -- Heating Up 1/1                        (niv. 45)
    { 11119, 5 },         -- Ignite 5/5                            (niv. 46-48)
    { 11095, 1 },         -- Improved Scorch 1/3                   (niv. 49)
    { 11113, 1 },         -- Blast Wave 1/1                        (niv. 50)
    { 11115, 3 },         -- Critical Mass 3/3                     (niv. 51-53)
    { 11095, 2 },         -- Improved Scorch 2/3                   (niv. 54)
    { 11124, 3 },         -- Fire Power 3/3                        (niv. 55-57)
    { 11095, 3 },         -- Improved Scorch 3/3                   (niv. 58)
    { 29074, 1 },         -- Master of Elements 1/3                (niv. 59)
    { 11129, 1 },         -- Combustion 1/1                        (niv. 60)
})

-- Arcanes : guide Icy Veins de Farmerfarms, mis à jour le 19/11/2026.
-- https://www.icy-veins.com/wow-forever/arcane-mage-leveling
Build("MAGE", "iv-arcane", "Arcanes - Icy Veins (Farmerfarms)", "Arcane - Icy Veins (Farmerfarms)", {
    { 6057, 2 },          -- Wand Specialization 2/2               (niv. 10-11)
    { 11237, 3 },         -- Improved Channeling 3/5               (niv. 12-14)
    { 400588, 2 },        -- Missile Barrage 2/2                   (niv. 15-16)
    { 11213, 3 },         -- Arcane Concentration 3/5              (niv. 17-19)
    { 400574, 1 },        -- Arcane Blast 1/1                      (niv. 20)
    { 29438, 2 },         -- Precision 2/3                         (niv. 21-22)
    { 11237, 5 },         -- Improved Channeling 5/5               (niv. 23-24)
    { 11213, 5 },         -- Arcane Concentration 5/5              (niv. 25-26)
    { 1326079, 1 },       -- Arcane Wrath 1/1                      (niv. 27)
    { 18462, 3 },         -- Arcane Meditation 3/3                 (niv. 28-30)
    { 11210, 1 },         -- Arcane Subtlety 1/2                   (niv. 31)
    { 12043, 1 },         -- Presence of Mind 1/1                  (niv. 32)
    { 11232, 5 },         -- Arcane Mind 5/5                       (niv. 33-37)
    { 15058, 3 },         -- Arcane Instability 3/3                (niv. 38-40)
    { 11210, 2 },         -- Arcane Subtlety 2/2                   (niv. 41)
    { 12042, 1 },         -- Arcane Power 1/1                      (niv. 42)
    { 18459, 5 },         -- Incineration 5/5                      (niv. 43-47)
    { 11069, 5 },         -- Accelerant 5/5                        (niv. 48-52)
    { 11078, 2 },         -- Improved Fire Blast 2/2               (niv. 53-54)
    { 11119, 2 },         -- Ignite 2/5                            (niv. 55-56)
    { 11366, 1 },         -- Pyroblast 1/1                         (niv. 57)
    { 400624, 1 },        -- Heating Up 1/1                        (niv. 58)
    { 11119, 3 },         -- Ignite 3/5                            (niv. 59)
    { 29438, 3 },         -- Precision 3/3                         (niv. 60)
})

------------------------------------------------------------------ PALADIN (PALADIN)

-- Vindicte : guide Icy Veins de Meyra, mis à jour le 15/11/2026.
-- https://www.icy-veins.com/wow-forever/retribution-paladin-leveling
Build("PALADIN", "iv-ret", "Vindicte - Icy Veins (Meyra)", "Retribution - Icy Veins (Meyra)", {
    { 20060, 5 },         -- Deflection 5/5                        (niv. 10-14)
    { 25956, 2 },         -- Improved Judgement 2/2                (niv. 15-16)
    { 20117, 3 },         -- Conviction 3/3                        (niv. 17-19)
    { 26022, 2 },         -- Pursuit of Justice 2/2                (niv. 20-21)
    { 20375, 1 },         -- Seal of Command 1/1                   (niv. 22)
    { 1311074, 2 },       -- Sanctified Judgement 2/3              (niv. 23-24)
    { 1311087, 1 },       -- Sacred Arbiter 1/1                    (niv. 25)
    { 20111, 3 },         -- Two-Handed Weapon Specialization 3/3  (niv. 26-28)
    { 1311074, 3 },       -- Sanctified Judgement 3/3              (niv. 29)
    { 20049, 3 },         -- Vengeance 3/3                         (niv. 30-32)
    { 20066, 1 },         -- Repentance 1/1                        (niv. 33)
    { 9452, 1 },          -- Vindication 1/3                       (niv. 34)
    { 1311084, 5 },       -- Champion of the Light 5/5             (niv. 35-39)
    { 1310735, 1 },       -- Unsealed Wrath 1/1                    (niv. 40)
    { 20262, 5 },         -- Divine Strength 5/5                   (niv. 41-45)
    { 1310899, 2 },       -- Reverence 2/2                         (niv. 46-47)
    { 20224, 3 },         -- Improved Seals 3/5                    (niv. 48-50)
    { 1237268, 2 },       -- Holy Conduit 2/2                      (niv. 51-52)
    { 20224, 5 },         -- Improved Seals 5/5                    (niv. 53-54)
    { 429144, 2 },        -- Purifying Power 2/2                   (niv. 55-56)
    { 1310904, 2 },       -- Divine Precision 2/2                  (niv. 57-58)
    { 9452, 3 },          -- Vindication 3/3                       (niv. 59-60)
})

-- Protection : guide Icy Veins de Mytholxgy, mis à jour le 16/11/2026.
-- https://www.icy-veins.com/wow-forever/protection-paladin-leveling
Build("PALADIN", "iv-prot", "Protection - Icy Veins (Mytholxgy)", "Protection - Icy Veins (Mytholxgy)", {
    { 20101, 5 },         -- Benediction 5/5                       (niv. 10-14)
    { 20117, 3 },         -- Conviction 3/3                        (niv. 15-17)
    { 25956, 2 },         -- Improved Judgement 2/2                (niv. 18-19)
    { 26022, 2 },         -- Pursuit of Justice 2/2                (niv. 20-21)
    { 20127, 5 },         -- Redoubt 5/5                           (niv. 22-26)
    { 20189, 3 },         -- Precision 3/3                         (niv. 27-29)
    { 1224697, 2 },       -- Sacred Duty 2/2                       (niv. 30-31)
    { 20150, 2 },         -- Shield Specialization 2/2             (niv. 32-33)
    { 1311015, 1 },       -- Templar's Bulwark 1/1                 (niv. 34)
    { 20143, 2 },         -- Toughness 2/5                         (niv. 35-36)
    { 1310994, 1 },       -- Swift Judgement 1/1                   (niv. 37)
    { 20468, 3 },         -- Improved Righteous Fury 3/3           (niv. 38-40)
    { 20096, 1 },         -- Anticipation 1/5                      (niv. 41)
    { 20925, 1 },         -- Holy Shield 1/1                       (niv. 42)
    { 20177, 5 },         -- Reckoning 5/5                         (niv. 43-47)
    { 1311034, 3 },       -- Iron Creed 3/3                        (niv. 48-50)
    { 20096, 2 },         -- Anticipation 2/5                      (niv. 51)
    { 1328544, 1 },       -- Shieldsworn 1/1                       (niv. 52)
    { 20096, 5 },         -- Anticipation 5/5                      (niv. 53-55)
    { 1311074, 3 },       -- Sanctified Judgement 3/3              (niv. 56-58)
    { 1311087, 1 },       -- Sacred Arbiter 1/1                    (niv. 59)
    { 20143, 3 },         -- Toughness 3/5                         (niv. 60)
})

-- Sacré : guide Icy Veins de Mytholxgy, mis à jour le 16/11/2026.
-- https://www.icy-veins.com/wow-forever/holy-paladin-leveling
Build("PALADIN", "iv-holy", "Sacré - Icy Veins (Mytholxgy)", "Holy - Icy Veins (Mytholxgy)", {
    { 20101, 5 },         -- Benediction 5/5                       (niv. 10-14)
    { 20117, 3 },         -- Conviction 3/3                        (niv. 15-17)
    { 25956, 2 },         -- Improved Judgement 2/2                (niv. 18-19)
    { 26022, 2 },         -- Pursuit of Justice 2/2                (niv. 20-21)
    { 20205, 5 },         -- Spiritual Focus 5/5                   (niv. 22-26)
    { 1310899, 2 },       -- Reverence 2/2                         (niv. 27-28)
    { 20237, 3 },         -- Healing Light 3/3                     (niv. 29-31)
    { 20210, 5 },         -- Illumination 5/5                      (niv. 32-36)
    { 1328548, 1 },       -- Oath of Light 1/1                     (niv. 37)
    { 426065, 2 },        -- Infusion of Light 2/2                 (niv. 38-39)
    { 1237268, 2 },       -- Holy Conduit 2/2                      (niv. 40-41)
    { 1311606, 1 },       -- Holy Shock 1/1                        (niv. 42)
    { 1328550, 2 },       -- Boundless Light 2/2                   (niv. 43-44)
    { 20216, 1 },         -- Divine Favor 1/1                      (niv. 45)
    { 1310905, 1 },       -- Consecrated Ground 1/2                (niv. 46)
    { 5923, 5 },          -- Holy Power 5/5                        (niv. 47-51)
    { 1310911, 1 },       -- Light's Vigil 1/1                     (niv. 52)
    { 20257, 5 },         -- Divine Intellect 5/5                  (niv. 53-57)
    { 1310905, 2 },       -- Consecrated Ground 2/2                (niv. 58)
    { 20224, 2 },         -- Improved Seals 2/5                    (niv. 59-60)
})

------------------------------------------------------------------ PRÊTRE (PRIEST)

-- Ombre : guide Icy Veins de Anshlun, mis à jour le 17/11/2026.
-- https://www.icy-veins.com/wow-forever/shadow-priest-leveling
Build("PRIEST", "iv-shadow", "Ombre - Icy Veins (Anshlun)", "Shadow - Icy Veins (Anshlun)", {
    { 14524, 2 },         -- Wand Specialization 2/2               (niv. 10-11)
    { 15270, 5 },         -- Spirit Tap 5/5                        (niv. 12-16)
    { 15275, 2 },         -- Improved Shadow Word: Pain 2/2        (niv. 17-18)
    { 15273, 3 },         -- Improved Mind Blast 3/5               (niv. 19-21)
    { 15407, 1 },         -- Mind Flay 1/1                         (niv. 22)
    { 1225139, 2 },       -- Improved Mind Flay 2/2                (niv. 23-24)
    { 15273, 4 },         -- Improved Mind Blast 4/5               (niv. 25)
    { 15260, 1 },         -- Shadow Focus 1/5                      (niv. 26)
    { 15286, 1 },         -- Vampiric Embrace 1/1                  (niv. 27)
    { 1326159, 5 },       -- Dark Inspiration 5/5                  (niv. 28-32)
    { 1309950, 2 },       -- Devouring Contagion 2/2               (niv. 33-34)
    { 15257, 2 },         -- Shadow Weaving 2/3                    (niv. 35-36)
    { 15259, 5 },         -- Darkness 5/5                          (niv. 37-41)
    { 15473, 1 },         -- Shadowform 1/1                        (niv. 42)
    { 1225132, 5 },       -- Twin Disciplines 5/5                  (niv. 43-47)
    { 18551, 3 },         -- Mental Strength 3/5                   (niv. 48-50)
    { 14521, 3 },         -- Meditation 3/3                        (niv. 51-53)
    { 14913, 3 },         -- Twilight Focus 3/3                    (niv. 54-56)
    { 15257, 3 },         -- Shadow Weaving 3/3                    (niv. 57)
    { 15487, 1 },         -- Silence 1/1                           (niv. 58)
    { 15260, 3 },         -- Shadow Focus 3/5                      (niv. 59-60)
})

-- Discipline : guide Icy Veins de Rainy, mis à jour le 16/11/2026.
-- https://www.icy-veins.com/wow-forever/discipline-priest-leveling
Build("PRIEST", "iv-disc", "Discipline - Icy Veins (Rainy)", "Discipline - Icy Veins (Rainy)", {
    { 14524, 2 },         -- Wand Specialization 2/2               (niv. 10-11)
    { 15270, 5 },         -- Spirit Tap 5/5                        (niv. 12-16)
    { 14913, 3 },         -- Twilight Focus 3/3                    (niv. 17-19)
    { 1309969, 5 },       -- Power in Light 5/5                    (niv. 20-24)
    { 18551, 3 },         -- Mental Strength 3/5                   (niv. 25-27)
    { 14521, 3 },         -- Meditation 3/3                        (niv. 28-30)
    { 18551, 5 },         -- Mental Strength 5/5                   (niv. 31-32)
    { 14748, 3 },         -- Improved Power Word: Shield 3/3       (niv. 33-35)
    { 402000, 1 },        -- Soul Warding 1/1                      (niv. 36)
    { 14520, 1 },         -- Mental Agility 1/3                    (niv. 37)
    { 402174, 1 },        -- Penance 1/1                           (niv. 38)
    { 425280, 4 },        -- Renewed Hope 4/5                      (niv. 39-42)
    { 431622, 1 },        -- Divine Aegis 1/3                      (niv. 43)
    { 425280, 5 },        -- Renewed Hope 5/5                      (niv. 44)
    { 431622, 3 },        -- Divine Aegis 3/3                      (niv. 45-46)
    { 14520, 2 },         -- Mental Agility 2/3                    (niv. 47)
    { 10060, 1 },         -- Power Infusion 1/1                    (niv. 48)
    { 14889, 5 },         -- Holy Specialization 5/5               (niv. 49-53)
    { 18530, 5 },         -- Divine Fury 5/5                       (niv. 54-58)
    { 14520, 3 },         -- Mental Agility 3/3                    (niv. 59)
    { 14751, 1 },         -- Inner Focus 1/1                       (niv. 60)
})

-- Sacré : guide Icy Veins de Rainy, mis à jour le 16/11/2026.
-- https://www.icy-veins.com/wow-forever/holy-priest-leveling
Build("PRIEST", "iv-holy", "Sacré - Icy Veins (Rainy)", "Holy - Icy Veins (Rainy)", {
    { 14524, 2 },         -- Wand Specialization 2/2               (niv. 10-11)
    { 15270, 5 },         -- Spirit Tap 5/5                        (niv. 12-16)
    { 14913, 3 },         -- Twilight Focus 3/3                    (niv. 17-19)
    { 14908, 3 },         -- Improved Renew 3/3                    (niv. 20-22)
    { 1225132, 3 },       -- Twin Disciplines 3/5                  (niv. 23-25)
    { 18551, 5 },         -- Mental Strength 5/5                   (niv. 26-30)
    { 14521, 3 },         -- Meditation 3/3                        (niv. 31-33)
    { 18530, 4 },         -- Divine Fury 4/5                       (niv. 34-37)
    { 15237, 1 },         -- Holy Nova 1/1                         (niv. 38)
    { 14892, 1 },         -- Inspiration 1/3                       (niv. 39)
    { 18530, 5 },         -- Divine Fury 5/5                       (niv. 40)
    { 14889, 2 },         -- Holy Specialization 2/5               (niv. 41-42)
    { 14909, 2 },         -- Searing Light 2/2                     (niv. 43-44)
    { 14912, 3 },         -- Improved Healing 3/3                  (niv. 45-47)
    { 20711, 1 },         -- Spirit of Redemption 1/1              (niv. 48)
    { 1317006, 2 },       -- Litany of Light 2/2                   (niv. 49-50)
    { 14901, 2 },         -- Spiritual Guidance 2/5                (niv. 51-52)
    { 14898, 3 },         -- Spiritual Healing 3/3                 (niv. 53-55)
    { 14901, 4 },         -- Spiritual Guidance 4/5                (niv. 56-57)
    { 401859, 1 },        -- Prayer of Mending 1/1                 (niv. 58)
    { 14901, 5 },         -- Spiritual Guidance 5/5                (niv. 59)
    { 14751, 1 },         -- Inner Focus 1/1                       (niv. 60)
})

------------------------------------------------------------------ VOLEUR (ROGUE)

-- Combat : guide Icy Veins de Sellin, mis à jour le 30/11/2026.
-- https://www.icy-veins.com/wow-forever/combat-rogue-leveling
Build("ROGUE", "iv-combat", "Combat - Icy Veins (Sellin)", "Combat - Icy Veins (Sellin)", {
    { 13732, 2 },         -- Efficient Strikes 2/2                 (niv. 10-11)
    { 14162, 3 },         -- Coup de Grace 3/3                     (niv. 12-14)
    { 13705, 2 },         -- Precision 2/3                         (niv. 15-16)
    { 13713, 3 },         -- Deflection 3/3                        (niv. 17-19)
    { 14251, 1 },         -- Riposte 1/1                           (niv. 20)
    { 13705, 3 },         -- Precision 3/3                         (niv. 21)
    { 1329265, 2 },       -- Composure 2/2                         (niv. 22-23)
    { 13742, 1 },         -- Endurance 1/2                         (niv. 24)
    { 1310711, 1 },       -- Flawless Execution 1/1                (niv. 25)
    { 30919, 2 },         -- Weapon Expertise 2/2                  (niv. 26-27)
    { 18427, 2 },         -- Aggression 2/3                        (niv. 28-29)
    { 13877, 1 },         -- Blade Flurry 1/1                      (niv. 30)
    { 13960, 4 },         -- Hack and Slash 4/5                    (niv. 31-34)
    { 1329284, 5 },       -- Flash of Steel 5/5                    (niv. 35-39)
    { 13750, 1 },         -- Adrenaline Rush 1/1                   (niv. 40)
    { 13960, 5 },         -- Hack and Slash 5/5                    (niv. 41)
    { 18427, 3 },         -- Aggression 3/3                        (niv. 42)
    { 13715, 2 },         -- Dual Wield Specialization 2/2         (niv. 43-44)
    { 14144, 2 },         -- Remorseless Attacks 2/2               (niv. 45-46)
    { 14138, 3 },         -- Malice 3/5                            (niv. 47-49)
    { 14156, 3 },         -- Ruthlessness 3/3                      (niv. 50-52)
    { 14138, 5 },         -- Malice 5/5                            (niv. 53-54)
    { 1329256, 1 },       -- Blood Splatter 1/1                    (niv. 55)
    { 14128, 2 },         -- Lethality 2/2                         (niv. 56-57)
    { 14165, 2 },         -- Improved Slice and Dice 2/3           (niv. 58-59)
    { 14177, 1 },         -- Cold Blood 1/1                        (niv. 60)
})

-- Assassinat : guide Icy Veins de Sellin, mis à jour le 30/11/2026.
-- https://www.icy-veins.com/wow-forever/assassination-rogue-leveling
Build("ROGUE", "iv-assassination", "Assassinat - Icy Veins (Sellin)", "Assassination - Icy Veins (Sellin)", {
    { 14144, 2 },         -- Remorseless Attacks 2/2               (niv. 10-11)
    { 14138, 3 },         -- Malice 3/5                            (niv. 12-14)
    { 14156, 3 },         -- Ruthlessness 3/3                      (niv. 15-17)
    { 14138, 5 },         -- Malice 5/5                            (niv. 18-19)
    { 1329256, 1 },       -- Blood Splatter 1/1                    (niv. 20)
    { 14128, 2 },         -- Lethality 2/2                         (niv. 21-22)
    { 14165, 2 },         -- Improved Slice and Dice 2/3           (niv. 23-24)
    { 14177, 1 },         -- Cold Blood 1/1                        (niv. 25)
    { 16513, 4 },         -- Vile Poisons 4/5                      (niv. 26-29)
    { 1329328, 1 },       -- Venom 1/1                             (niv. 30)
    { 14179, 4 },         -- Relentless Strikes 4/5                (niv. 31-34)
    { 14186, 3 },         -- Seal Fate 3/3                         (niv. 35-37)
    { 14179, 5 },         -- Relentless Strikes 5/5                (niv. 38)
    { 16513, 5 },         -- Vile Poisons 5/5                      (niv. 39)
    { 399956, 1 },        -- Mutilate 1/1                          (niv. 40)
    { 14057, 5 },         -- Opportunity 5/5                       (niv. 41-45)
    { 14162, 3 },         -- Coup de Grace 3/3                     (niv. 46-48)
    { 13712, 2 },         -- Lightning Reflexes 2/5                (niv. 49-50)
    { 13705, 3 },         -- Precision 3/3                         (niv. 51-53)
    { 1224716, 3 },       -- Puncturing Wounds 3/3                 (niv. 54-56)
    { 1329265, 2 },       -- Composure 2/2                         (niv. 57-58)
    { 13742, 2 },         -- Endurance 2/2                         (niv. 59-60)
})

-- Finesse : guide Icy Veins de Seliathan, mis à jour le 04/11/2026.
-- https://www.icy-veins.com/wow-forever/subtlety-rogue-leveling
Build("ROGUE", "iv-subtlety", "Finesse - Icy Veins (Seliathan)", "Subtlety - Icy Veins (Seliathan)", {
    { 14057, 5 },         -- Opportunity 5/5                       (niv. 10-14)
    { 13975, 3 },         -- Camouflage 3/3                        (niv. 15-17)
    { 14082, 2 },         -- Dirty Deeds 2/2                       (niv. 18-19)
    { 14183, 1 },         -- Premeditation 1/1                     (niv. 20)
    { 13976, 3 },         -- Initiative 3/3                        (niv. 21-23)
    { 14171, 1 },         -- Serrated Blades 1/3                   (niv. 24)
    { 14278, 1 },         -- Ghostly Strike 1/1                    (niv. 25)
    { 14171, 3 },         -- Serrated Blades 3/3                   (niv. 26-27)
    { 13958, 2 },         -- Master of Deception 2/3               (niv. 28-29)
    { 16511, 1 },         -- Hemorrhage 1/1                        (niv. 30)
    { 14185, 1 },         -- Preparation 1/1                       (niv. 31)
    { 13983, 3 },         -- Setup 3/3                             (niv. 32-34)
    { 1329286, 5 },       -- Boot Knife 5/5                        (niv. 35-39)
    { 1316709, 1 },       -- Death Mark 1/1                        (niv. 40)
    { 13732, 2 },         -- Efficient Strikes 2/2                 (niv. 41-42)
    { 14138, 5 },         -- Malice 5/5                            (niv. 43-47)
    { 14156, 3 },         -- Ruthlessness 3/3                      (niv. 48-50)
    { 14165, 2 },         -- Improved Slice and Dice 2/3           (niv. 51-52)
    { 1329256, 1 },       -- Blood Splatter 1/1                    (niv. 53)
    { 14162, 3 },         -- Coup de Grace 3/3                     (niv. 54-56)
    { 13705, 3 },         -- Precision 3/3                         (niv. 57-59)
    { 14165, 3 },         -- Improved Slice and Dice 3/3           (niv. 60)
})

------------------------------------------------------------------ CHAMAN (SHAMAN)

-- Amélioration : guide Icy Veins de Wordup, mis à jour le 21/11/2026.
-- https://www.icy-veins.com/wow-forever/enhancement-shaman-leveling
Build("SHAMAN", "iv-enh", "Amélioration - Icy Veins (Wordup)", "Enhancement - Icy Veins (Wordup)", {
    { 16255, 5 },         -- Thundering Strikes 5/5                (niv. 10-14)
    { 415140, 3 },        -- Mental Dexterity 3/3                  (niv. 15-17)
    { 17485, 2 },         -- Ancestral Knowledge 2/5               (niv. 18-19)
    { 1223030, 1 },       -- Shamanistic Focus 1/1                 (niv. 20)
    { 16266, 3 },         -- Elemental Weapons 3/3                 (niv. 21-23)
    { 17485, 3 },         -- Ancestral Knowledge 3/5               (niv. 24)
    { 17364, 1 },         -- Stormstrike 1/1                       (niv. 25)
    { 16262, 2 },         -- Improved Ghost Wolf 2/2               (niv. 26-27)
    { 16256, 2 },         -- Flurry 2/5                            (niv. 28-29)
    { 1223031, 2 },       -- Improved Stormstrike 2/2              (niv. 30-31)
    { 16268, 1 },         -- Spirit Weapons 1/1                    (niv. 32)
    { 16179, 5 },         -- Tidal Focus 5/5                       (niv. 33-37)
    { 1223033, 3 },       -- Mindfulness 3/3                       (niv. 38-40)
    { 30812, 2 },         -- Mental Quickness 2/2                  (niv. 41-42)
    { 408498, 1 },        -- Maelstrom Weapon 1/5                  (niv. 43)
    { 16173, 2 },         -- Totemic Focus 2/5                     (niv. 44-45)
    { 408510, 1 },        -- Water Shield 1/1                      (niv. 46)
    { 16035, 5 },         -- Concussion 5/5                        (niv. 47-51)
    { 30160, 3 },         -- Elemental Devastation 3/3             (niv. 52-54)
    { 16038, 2 },         -- Call of Flame 2/3                     (niv. 55-56)
    { 16164, 1 },         -- Elemental Focus 1/1                   (niv. 57)
    { 16256, 5 },         -- Flurry 5/5                            (niv. 58-60)
})

-- Élémentaire : guide Icy Veins de Seksixeny, mis à jour le 20/11/2026.
-- https://www.icy-veins.com/wow-forever/elemental-shaman-leveling
Build("SHAMAN", "iv-ele", "Élémentaire - Icy Veins (Seksixeny)", "Elemental - Icy Veins (Seksixeny)", {
    { 16035, 5 },         -- Concussion 5/5                        (niv. 10-14)
    { 16578, 3 },         -- Elemental Alacrity 3/3                (niv. 15-17)
    { 16038, 2 },         -- Call of Flame 2/3                     (niv. 18-19)
    { 16164, 1 },         -- Elemental Focus 1/1                   (niv. 20)
    { 16038, 3 },         -- Call of Flame 3/3                     (niv. 21)
    { 16039, 3 },         -- Convection 3/5                        (niv. 22-24)
    { 1222988, 1 },       -- Earthbound 1/1                        (niv. 25)
    { 16086, 2 },         -- Trial by Fire 2/2                     (niv. 26-27)
    { 29062, 2 },         -- Eye of the Storm 2/3                  (niv. 28-29)
    { 16120, 1 },         -- Call of Thunder 1/1                   (niv. 30)
    { 408438, 3 },        -- Lightning Overload 3/3                (niv. 31-33)
    { 29062, 3 },         -- Eye of the Storm 3/3                  (niv. 34)
    { 16089, 5 },         -- Elemental Fury 5/5                    (niv. 35-39)
    { 16166, 1 },         -- Lightning Mastery 1/1                 (niv. 40)
    { 16179, 5 },         -- Tidal Focus 5/5                       (niv. 41-45)
    { 1223033, 3 },       -- Mindfulness 3/3                       (niv. 46-48)
    { 16184, 2 },         -- Improved Reincarnation 2/2            (niv. 49-50)
    { 408510, 1 },        -- Water Shield 1/1                      (niv. 51)
    { 16255, 5 },         -- Thundering Strikes 5/5                (niv. 52-56)
    { 16039, 5 },         -- Convection 5/5                        (niv. 57-58)
    { 17485, 2 },         -- Ancestral Knowledge 2/5               (niv. 59-60)
})

-- Restauration : guide Icy Veins de Seksixeny, mis à jour le 16/11/2026.
-- https://www.icy-veins.com/wow-forever/restoration-shaman-leveling
Build("SHAMAN", "iv-resto", "Restauration - Icy Veins (Seksixeny)", "Restoration - Icy Veins (Seksixeny)", {
    { 16179, 5 },         -- Tidal Focus 5/5                       (niv. 10-14)
    { 1223033, 3 },       -- Mindfulness 3/3                       (niv. 15-17)
    { 16182, 2 },         -- Improved Healing Wave 2/5             (niv. 18-19)
    { 408510, 1 },        -- Water Shield 1/1                      (niv. 20)
    { 16182, 5 },         -- Improved Healing Wave 5/5             (niv. 21-23)
    { 16181, 1 },         -- Healing Focus 1/3                     (niv. 24)
    { 16190, 1 },         -- Mana Tide Totem 1/1                   (niv. 25)
    { 16194, 4 },         -- Tidal Mastery 4/5                     (niv. 26-29)
    { 16188, 1 },         -- Nature's Swiftness 1/1                (niv. 30)
    { 29206, 3 },         -- Healing Way 3/3                       (niv. 31-33)
    { 16194, 5 },         -- Tidal Mastery 5/5                     (niv. 34)
    { 16178, 5 },         -- Purification 5/5                      (niv. 35-39)
    { 408521, 1 },        -- Riptide 1/1                           (niv. 40)
    { 16181, 3 },         -- Healing Focus 3/3                     (niv. 41-42)
    { 16176, 3 },         -- Ancestral Healing 3/3                 (niv. 43-45)
    { 16255, 5 },         -- Thundering Strikes 5/5                (niv. 46-50)
    { 16187, 5 },         -- Restorative Totems 5/5                (niv. 51-55)
    { 17485, 5 },         -- Ancestral Knowledge 5/5               (niv. 56-60)
})

------------------------------------------------------------------ DÉMONISTE (WARLOCK)

-- Affliction : guide Icy Veins de Abide, mis à jour le 16/11/2026.
-- https://www.icy-veins.com/wow-forever/affliction-warlock-leveling
Build("WARLOCK", "iv-affli", "Affliction - Icy Veins (Abide)", "Affliction - Icy Veins (Abide)", {
    { 18174, 4 },         -- Suppression 4/5                       (niv. 10-13)
    { 17810, 5 },         -- Improved Corruption 5/5               (niv. 14-18)
    { 18218, 1 },         -- Grim Reach 1/2                        (niv. 19)
    { 18827, 2 },         -- Improved Bane of Agony 2/2            (niv. 20-21)
    { 427712, 3 },        -- Pandemic 3/3                          (niv. 22-24)
    { 18094, 2 },         -- Nightfall 2/2                         (niv. 25-26)
    { 1310949, 3 },       -- Malevolence 3/5                       (niv. 27-29)
    { 18265, 1 },         -- Siphon Life 1/1                       (niv. 30)
    { 18697, 5 },         -- Demonic Embrace 5/5                   (niv. 31-35)
    { 1235316, 2 },       -- Demonic Aegis 2/2                     (niv. 36-37)
    { 18731, 3 },         -- Fel Vitality 3/3                      (niv. 38-40)
    { 18788, 1 },         -- Demonic Sacrifice 1/1                 (niv. 41)
    { 1310949, 5 },       -- Malevolence 5/5                       (niv. 42-43)
    { 18218, 2 },         -- Grim Reach 2/2                        (niv. 44)
    { 18182, 1 },         -- Improved Life Tap 1/2                 (niv. 45)
    { 18271, 5 },         -- Shadow Mastery 5/5                    (niv. 46-50)
    { 1316697, 1 },       -- Wrack 1/1                             (niv. 51)
    { 18182, 2 },         -- Improved Life Tap 2/2                 (niv. 52)
    { 17804, 3 },         -- Soul Siphon 3/3                       (niv. 53-55)
    { 403511, 3 },        -- Improved Drains 3/3                   (niv. 56-58)
    { 17783, 2 },         -- Fel Concentration 2/3                 (niv. 59-60)
})

-- Démonologie : guide Icy Veins de Abide, mis à jour le 16/11/2026.
-- https://www.icy-veins.com/wow-forever/demonology-warlock-leveling
Build("WARLOCK", "iv-demono", "Démonologie - Icy Veins (Abide)", "Demonology - Icy Veins (Abide)", {
    { 18769, 5 },         -- Unholy Power 5/5                      (niv. 10-14)
    { 1225214, 2 },       -- Demonic Energies 2/2                  (niv. 15-16)
    { 18731, 3 },         -- Fel Vitality 3/3                      (niv. 17-19)
    { 18709, 2 },         -- Master Summoner 2/2                   (niv. 20-21)
    { 18705, 3 },         -- Improved Voidwalker 3/3               (niv. 22-24)
    { 1293695, 3 },       -- Demonic Brand 3/3                     (niv. 25-27)
    { 18708, 1 },         -- Fel Domination 1/1                    (niv. 28)
    { 18788, 1 },         -- Demonic Sacrifice 1/1                 (niv. 29)
    { 19028, 1 },         -- Soul Link 1/1                         (niv. 30)
    { 412732, 3 },        -- Demonic Knowledge 3/3                 (niv. 31-33)
    { 1235316, 1 },       -- Demonic Aegis 1/2                     (niv. 34)
    { 23785, 5 },         -- Master Demonologist 5/5               (niv. 35-39)
    { 425464, 1 },        -- Demonic Pact 1/1                      (niv. 40)
    { 18174, 4 },         -- Suppression 4/5                       (niv. 41-44)
    { 17810, 5 },         -- Improved Corruption 5/5               (niv. 45-49)
    { 18182, 1 },         -- Improved Life Tap 1/2                 (niv. 50)
    { 18827, 2 },         -- Improved Bane of Agony 2/2            (niv. 51-52)
    { 427712, 3 },        -- Pandemic 3/3                          (niv. 53-55)
    { 1310949, 5 },       -- Malevolence 5/5                       (niv. 56-60)
})

-- Destruction : guide Icy Veins de Abide, mis à jour le 16/11/2026.
-- https://www.icy-veins.com/wow-forever/destruction-warlock-leveling
Build("WARLOCK", "iv-destru", "Destruction - Icy Veins (Abide)", "Destruction - Icy Veins (Abide)", {
    { 17788, 5 },         -- Bane 5/5                              (niv. 10-14)
    { 18119, 5 },         -- Aftermath 5/5                         (niv. 15-19)
    { 17877, 1 },         -- Shadowburn 1/1                        (niv. 20)
    { 17917, 2 },         -- Destructive Reach 2/2                 (niv. 21-22)
    { 17959, 2 },         -- Ruin 2/5                              (niv. 23-24)
    { 1293817, 1 },       -- Conflagrate 1/1                       (niv. 25)
    { 18135, 3 },         -- Intensity 3/3                         (niv. 26-28)
    { 17927, 1 },         -- Agonizing Flames 1/3                  (niv. 29)
    { 412751, 3 },        -- Fire and Brimstone 3/3                (niv. 30-32)
    { 1225228, 1 },       -- Bane of Havoc 1/1                     (niv. 33)
    { 17927, 2 },         -- Agonizing Flames 2/3                  (niv. 34)
    { 426316, 5 },        -- Shadow and Flame 5/5                  (niv. 35-39)
    { 412758, 1 },        -- Incinerate 1/1                        (niv. 40)
    { 17927, 3 },         -- Agonizing Flames 3/3                  (niv. 41)
    { 18174, 4 },         -- Suppression 4/5                       (niv. 42-45)
    { 18697, 5 },         -- Demonic Embrace 5/5                   (niv. 46-50)
    { 1235316, 2 },       -- Demonic Aegis 2/2                     (niv. 51-52)
    { 18731, 3 },         -- Fel Vitality 3/3                      (niv. 53-55)
    { 18788, 1 },         -- Demonic Sacrifice 1/1                 (niv. 56)
    { 18182, 2 },         -- Improved Life Tap 2/2                 (niv. 57-58)
    { 17959, 4 },         -- Ruin 4/5                              (niv. 59-60)
})

------------------------------------------------------------------ GUERRIER (WARRIOR)

-- Armes : guide Icy Veins de Abide, mis à jour le 16/11/2026.
-- https://www.icy-veins.com/wow-forever/arms-warrior-leveling
Build("WARRIOR", "iv-arms", "Armes - Icy Veins (Abide)", "Arms - Icy Veins (Abide)", {
    { 12286, 3 },         -- Improved Rend 3/3                     (niv. 10-12)
    { 16462, 2 },         -- Deflection 2/5                        (niv. 13-14)
    { 12290, 2 },         -- Improved Overpower 2/2                (niv. 15-16)
    { 12285, 2 },         -- Improved Charge 2/2                   (niv. 17-18)
    { 12295, 3 },         -- Improved Tactical Mastery 3/3         (niv. 19-21)
    { 12296, 1 },         -- Anger Management 1/1                  (niv. 22)
    { 12834, 2 },         -- Deep Wounds 2/3                       (niv. 23-24)
    { 1310222, 1 },       -- Spearing Strike 1/1                   (niv. 25)
    { 12163, 3 },         -- Two-Handed Weapon Specialization 3/3  (niv. 26-28)
    { 12834, 3 },         -- Deep Wounds 3/3                       (niv. 29)
    { 12292, 1 },         -- Sweeping Strikes 1/1                  (niv. 30)
    { 1289682, 2 },       -- Bloodthrill 2/2                       (niv. 31-32)
    { 1290261, 2 },       -- Weaponmaster 2/5                      (niv. 33-34)
    { 12862, 2 },         -- Improved Slam 2/2                     (niv. 35-36)
    { 1290261, 5 },       -- Weaponmaster 5/5                      (niv. 37-39)
    { 12294, 1 },         -- Mortal Strike 1/1                     (niv. 40)
    { 12320, 5 },         -- Cruelty 5/5                           (niv. 41-45)
    { 1323964, 5 },       -- Lingering Rage 5/5                    (niv. 46-50)
    { 12317, 5 },         -- Enrage 5/5                            (niv. 51-55)
    { 1329555, 1 },       -- Reckless Swings 1/1                   (niv. 56)
    { 12301, 2 },         -- Improved Bloodrage 2/2                (niv. 57-58)
    { 16493, 2 },         -- Impale 2/2                            (niv. 59-60)
})

-- Fureur : guide Icy Veins de Abide, mis à jour le 16/11/2026.
-- https://www.icy-veins.com/wow-forever/fury-warrior-leveling
Build("WARRIOR", "iv-fury", "Fureur - Icy Veins (Abide)", "Fury - Icy Veins (Abide)", {
    { 12320, 5 },         -- Cruelty 5/5                           (niv. 10-14)
    { 12322, 5 },         -- Unbridled Wrath 5/5                   (niv. 15-19)
    { 1323963, 3 },       -- Furious Precision 3/3                 (niv. 20-22)
    { 16487, 2 },         -- Blood Craze 2/3                       (niv. 23-24)
    { 23584, 5 },         -- Dual Wield Specialization 5/5         (niv. 25-29)
    { 12328, 1 },         -- Death Wish 1/1                        (niv. 30)
    { 16487, 3 },         -- Blood Craze 3/3                       (niv. 31)
    { 1323967, 2 },       -- Gore Drinker 2/2                      (niv. 32-33)
    { 1329555, 1 },       -- Reckless Swings 1/1                   (niv. 34)
    { 1310315, 2 },       -- Improved Whirlwind 2/2                (niv. 35-36)
    { 12319, 3 },         -- Flurry 3/3                            (niv. 37-39)
    { 23881, 1 },         -- Bloodthirst 1/1                       (niv. 40)
    { 20500, 2 },         -- Improved Berserker Rage 2/2           (niv. 41-42)
    { 16462, 5 },         -- Deflection 5/5                        (niv. 43-47)
    { 12285, 2 },         -- Improved Charge 2/2                   (niv. 48-49)
    { 12295, 3 },         -- Improved Tactical Mastery 3/3         (niv. 50-52)
    { 12296, 1 },         -- Anger Management 1/1                  (niv. 53)
    { 12301, 2 },         -- Improved Bloodrage 2/2                (niv. 54-55)
    { 12317, 5 },         -- Enrage 5/5                            (niv. 56-60)
})

-- Protection : guide Icy Veins de Abide, mis à jour le 16/11/2026.
-- https://www.icy-veins.com/wow-forever/protection-warrior-leveling
Build("WARRIOR", "iv-prot", "Protection - Icy Veins (Abide)", "Protection - Icy Veins (Abide)", {
    { 12298, 5 },         -- Shield Specialization 5/5             (niv. 10-14)
    { 12797, 3 },         -- Improved Revenge 3/3                  (niv. 15-17)
    { 12287, 2 },         -- Improved Thunder Clap 2/3             (niv. 18-19)
    { 1310316, 2 },       -- Master of Defense 2/2                 (niv. 20-21)
    { 12287, 3 },         -- Improved Thunder Clap 3/3             (niv. 22)
    { 12975, 1 },         -- Last Stand 1/1                        (niv. 23)
    { 12792, 1 },         -- Defiance 1/3                          (niv. 24)
    { 1310317, 1 },       -- Vanguard 1/1                          (niv. 25)
    { 12308, 3 },         -- Improved Sunder Armor 3/3             (niv. 26-28)
    { 12792, 2 },         -- Defiance 2/3                          (niv. 29)
    { 29787, 3 },         -- Focused Rage 3/3                      (niv. 30-32)
    { 12809, 1 },         -- Concussion Blow 1/1                   (niv. 33)
    { 12792, 3 },         -- Defiance 3/3                          (niv. 34)
    { 16538, 5 },         -- Bastion 5/5                           (niv. 35-39)
    { 23922, 1 },         -- Shield Slam 1/1                       (niv. 40)
    { 12286, 3 },         -- Improved Rend 3/3                     (niv. 41-43)
    { 12320, 5 },         -- Cruelty 5/5                           (niv. 44-48)
    { 12322, 5 },         -- Unbridled Wrath 5/5                   (niv. 49-53)
    { 12317, 5 },         -- Enrage 5/5                            (niv. 54-58)
    { 1329555, 1 },       -- Reckless Swings 1/1                   (niv. 59)
    { 16462, 1 },         -- Deflection 1/5                        (niv. 60)
})

------------------------------------------------------------------ liens du calculateur
-- Pour lire un lien du calculateur de talents Icy Veins (/chill talents importer) : chaque
-- caractère après « #tc- » est un point ; ici, caractère -> { numéro du sort, rang max, branche 1-3 }.
IcyVeinsLinks("WARRIOR", {
    ["0"] = { 12282, 3, 1 }, ["1"] = { 16462, 5, 1 }, ["2"] = { 12286, 3, 1 }, ["3"] = { 12285, 2, 1 }, ["4"] = { 12295, 3, 1 },
    ["5"] = { 12290, 2, 1 }, ["6"] = { 12296, 1, 1 }, ["7"] = { 12834, 3, 1 }, ["8"] = { 1310222, 1, 1 }, ["9"] = { 12163, 3, 1 },
    ["a"] = { 16493, 2, 1 }, ["b"] = { 1289682, 2, 1 }, ["c"] = { 12292, 1, 1 }, ["d"] = { 1290261, 5, 1 }, ["e"] = { 12862, 2, 1 },
    ["f"] = { 12289, 3, 1 }, ["g"] = { 12294, 1, 1 }, ["Q"] = { 1329555, 1, 2 }, ["h"] = { 12321, 5, 2 }, ["i"] = { 12320, 5, 2 },
    ["j"] = { 1323964, 5, 2 }, ["k"] = { 12322, 5, 2 }, ["l"] = { 1323963, 3, 2 }, ["m"] = { 12323, 1, 2 }, ["n"] = { 16487, 3, 2 },
    ["o"] = { 23584, 5, 2 }, ["p"] = { 1310315, 2, 2 }, ["q"] = { 12317, 5, 2 }, ["r"] = { 20502, 2, 2 }, ["s"] = { 20500, 2, 2 },
    ["t"] = { 12328, 1, 2 }, ["u"] = { 20504, 2, 2 }, ["v"] = { 12319, 3, 2 }, ["w"] = { 1323967, 2, 2 }, ["x"] = { 23881, 1, 2 },
    ["A"] = { 12962, 5, 3 }, ["B"] = { 12297, 5, 3 }, ["C"] = { 12797, 3, 3 }, ["D"] = { 12287, 3, 3 }, ["E"] = { 12975, 1, 3 },
    ["F"] = { 1310316, 2, 3 }, ["G"] = { 12313, 3, 3 }, ["H"] = { 12792, 3, 3 }, ["I"] = { 12308, 3, 3 }, ["J"] = { 1310317, 1, 3 },
    ["K"] = { 12311, 2, 3 }, ["L"] = { 12312, 2, 3 }, ["M"] = { 12809, 1, 3 }, ["N"] = { 29787, 3, 3 }, ["O"] = { 16538, 5, 3 },
    ["P"] = { 23922, 1, 3 }, ["y"] = { 12301, 2, 3 }, ["z"] = { 12298, 5, 3 },
})
IcyVeinsLinks("PALADIN", {
    ["2"] = { 20237, 3, 1 }, ["3"] = { 20205, 5, 1 }, ["4"] = { 20224, 5, 1 }, ["6"] = { 1328548, 1, 1 }, ["7"] = { 1310899, 2, 1 },
    ["8"] = { 429144, 2, 1 }, ["9"] = { 426065, 2, 1 }, ["A"] = { 1237268, 2, 1 }, ["O"] = { 20262, 5, 1 }, ["P"] = { 1328550, 2, 1 },
    ["a"] = { 20210, 5, 1 }, ["b"] = { 20216, 1, 1 }, ["c"] = { 1310904, 2, 1 }, ["d"] = { 1311606, 1, 1 }, ["e"] = { 1310905, 2, 1 },
    ["f"] = { 5923, 5, 1 }, ["g"] = { 1310911, 1, 1 }, ["0"] = { 1328546, 2, 2 }, ["1"] = { 20257, 5, 2 }, ["h"] = { 20143, 5, 2 },
    ["i"] = { 20127, 5, 2 }, ["j"] = { 20189, 3, 2 }, ["k"] = { 20174, 2, 2 }, ["l"] = { 20096, 5, 2 }, ["m"] = { 1328544, 1, 2 },
    ["n"] = { 20468, 3, 2 }, ["o"] = { 20150, 2, 2 }, ["p"] = { 1224697, 2, 2 }, ["q"] = { 1310994, 1, 2 }, ["s"] = { 20487, 3, 2 },
    ["t"] = { 1311015, 1, 2 }, ["u"] = { 20177, 5, 2 }, ["v"] = { 1311034, 3, 2 }, ["w"] = { 20925, 1, 2 }, ["5"] = { 9453, 2, 3 },
    ["B"] = { 20117, 3, 3 }, ["C"] = { 9452, 3, 3 }, ["D"] = { 1311074, 3, 3 }, ["E"] = { 20375, 1, 3 }, ["F"] = { 26022, 2, 3 },
    ["G"] = { 9799, 2, 3 }, ["H"] = { 1311087, 1, 3 }, ["I"] = { 20111, 3, 3 }, ["J"] = { 20049, 3, 3 }, ["K"] = { 20066, 1, 3 },
    ["L"] = { 1311084, 5, 3 }, ["N"] = { 1310735, 1, 3 }, ["Q"] = { 1328370, 2, 3 }, ["x"] = { 20060, 5, 3 }, ["y"] = { 20101, 5, 3 },
    ["z"] = { 25956, 2, 3 },
})
IcyVeinsLinks("HUNTER", {
    ["0"] = { 19552, 5, 1 }, ["1"] = { 19583, 5, 1 }, ["2"] = { 1223755, 2, 1 }, ["3"] = { 19549, 3, 1 }, ["4"] = { 19559, 2, 1 },
    ["5"] = { 24443, 2, 1 }, ["6"] = { 19596, 1, 1 }, ["7"] = { 19616, 5, 1 }, ["8"] = { 19572, 2, 1 }, ["9"] = { 19598, 5, 1 },
    ["a"] = { 1293241, 1, 1 }, ["b"] = { 19578, 2, 1 }, ["c"] = { 19577, 1, 1 }, ["d"] = { 19590, 2, 1 }, ["e"] = { 19621, 5, 1 },
    ["f"] = { 19574, 1, 1 }, ["g"] = { 19498, 3, 2 }, ["h"] = { 19407, 5, 2 }, ["i"] = { 19426, 5, 2 }, ["j"] = { 1310661, 3, 2 },
    ["k"] = { 19416, 5, 2 }, ["l"] = { 1223984, 5, 2 }, ["m"] = { 415405, 2, 2 }, ["n"] = { 19454, 5, 2 }, ["o"] = { 415370, 1, 2 },
    ["p"] = { 1299346, 1, 2 }, ["q"] = { 19485, 5, 2 }, ["r"] = { 1223987, 2, 2 }, ["s"] = { 19461, 3, 2 }, ["t"] = { 19503, 1, 2 },
    ["u"] = { 19507, 5, 2 }, ["v"] = { 1310687, 1, 2 }, ["A"] = { 19255, 5, 3 }, ["B"] = { 19228, 3, 3 }, ["C"] = { 19239, 2, 3 },
    ["D"] = { 19290, 3, 3 }, ["E"] = { 19263, 1, 3 }, ["F"] = { 19376, 2, 3 }, ["G"] = { 1310627, 5, 3 }, ["H"] = { 19306, 1, 3 },
    ["I"] = { 440529, 2, 3 }, ["J"] = { 1310532, 2, 3 }, ["K"] = { 1310496, 2, 3 }, ["L"] = { 1317257, 1, 3 }, ["M"] = { 19168, 5, 3 },
    ["N"] = { 1310533, 1, 3 }, ["w"] = { 24293, 5, 3 }, ["x"] = { 19295, 5, 3 }, ["y"] = { 19184, 5, 3 }, ["z"] = { 19159, 2, 3 },
})
IcyVeinsLinks("ROGUE", {
    ["0"] = { 13741, 3, 1 }, ["1"] = { 14144, 2, 1 }, ["2"] = { 14138, 5, 1 }, ["3"] = { 14156, 3, 1 }, ["4"] = { 14983, 2, 1 },
    ["5"] = { 14165, 3, 1 }, ["7"] = { 14168, 2, 1 }, ["8"] = { 14128, 2, 1 }, ["9"] = { 16513, 5, 1 }, ["R"] = { 14179, 5, 1 },
    ["a"] = { 14177, 1, 1 }, ["b"] = { 14113, 5, 1 }, ["c"] = { 1329256, 1, 1 }, ["d"] = { 399956, 1, 1 }, ["e"] = { 14174, 2, 1 },
    ["f"] = { 14186, 3, 1 }, ["g"] = { 1329328, 1, 1 }, ["6"] = { 1329265, 2, 2 }, ["S"] = { 13715, 2, 2 }, ["h"] = { 14162, 3, 2 },
    ["i"] = { 13732, 2, 2 }, ["j"] = { 13712, 5, 2 }, ["k"] = { 1224716, 3, 2 }, ["l"] = { 13713, 3, 2 }, ["m"] = { 13705, 3, 2 },
    ["n"] = { 13742, 2, 2 }, ["o"] = { 14251, 1, 2 }, ["p"] = { 13743, 2, 2 }, ["q"] = { 13754, 2, 2 }, ["r"] = { 1310711, 1, 2 },
    ["s"] = { 1329284, 5, 2 }, ["t"] = { 13877, 1, 2 }, ["u"] = { 13960, 5, 2 }, ["v"] = { 30919, 2, 2 }, ["w"] = { 18427, 3, 2 },
    ["x"] = { 13750, 1, 2 }, ["A"] = { 14057, 5, 3 }, ["B"] = { 13983, 3, 3 }, ["C"] = { 13981, 2, 3 }, ["D"] = { 1224782, 2, 3 },
    ["E"] = { 14079, 3, 3 }, ["F"] = { 13976, 3, 3 }, ["G"] = { 14278, 1, 3 }, ["I"] = { 30894, 2, 3 }, ["J"] = { 14183, 1, 3 },
    ["K"] = { 14171, 3, 3 }, ["L"] = { 14082, 2, 3 }, ["M"] = { 14185, 1, 3 }, ["N"] = { 16511, 1, 3 }, ["O"] = { 1310728, 2, 3 },
    ["P"] = { 1329286, 5, 3 }, ["Q"] = { 1316709, 1, 3 }, ["y"] = { 13975, 3, 3 }, ["z"] = { 13958, 3, 3 },
})
IcyVeinsLinks("PRIEST", {
    ["0"] = { 1309969, 5, 1 }, ["1"] = { 14524, 2, 1 }, ["2"] = { 1225132, 5, 1 }, ["3"] = { 14523, 3, 1 }, ["4"] = { 1309957, 3, 1 },
    ["5"] = { 18551, 5, 1 }, ["6"] = { 14531, 2, 1 }, ["7"] = { 14520, 3, 1 }, ["8"] = { 14751, 1, 1 }, ["9"] = { 14748, 3, 1 },
    ["a"] = { 14521, 3, 1 }, ["b"] = { 14747, 3, 1 }, ["c"] = { 14750, 2, 1 }, ["d"] = { 402000, 1, 1 }, ["e"] = { 402174, 1, 1 },
    ["f"] = { 425280, 5, 1 }, ["g"] = { 431622, 3, 1 }, ["h"] = { 10060, 1, 1 }, ["i"] = { 14913, 3, 2 }, ["j"] = { 14908, 3, 2 },
    ["k"] = { 14889, 5, 2 }, ["l"] = { 27900, 5, 2 }, ["m"] = { 18530, 5, 2 }, ["n"] = { 15237, 1, 2 }, ["o"] = { 27811, 3, 2 },
    ["p"] = { 14892, 3, 2 }, ["q"] = { 27789, 2, 2 }, ["r"] = { 14912, 3, 2 }, ["s"] = { 14909, 2, 2 }, ["t"] = { 1328569, 1, 2 },
    ["u"] = { 1317006, 2, 2 }, ["v"] = { 20711, 1, 2 }, ["w"] = { 14901, 5, 2 }, ["x"] = { 14898, 3, 2 }, ["y"] = { 401859, 1, 2 },
    ["A"] = { 15326, 5, 3 }, ["B"] = { 15270, 5, 3 }, ["C"] = { 15273, 5, 3 }, ["D"] = { 15275, 2, 3 }, ["E"] = { 17322, 2, 3 },
    ["F"] = { 15392, 2, 3 }, ["G"] = { 15407, 1, 3 }, ["H"] = { 1225139, 2, 3 }, ["I"] = { 1326159, 5, 3 }, ["J"] = { 15286, 1, 3 },
    ["K"] = { 15257, 3, 3 }, ["L"] = { 15487, 1, 3 }, ["M"] = { 1309950, 2, 3 }, ["N"] = { 1310076, 2, 3 }, ["O"] = { 15259, 5, 3 },
    ["P"] = { 15473, 1, 3 }, ["z"] = { 15260, 5, 3 },
})
IcyVeinsLinks("SHAMAN", {
    ["0"] = { 16039, 5, 1 }, ["1"] = { 16035, 5, 1 }, ["2"] = { 30160, 3, 1 }, ["3"] = { 16040, 5, 1 }, ["4"] = { 16578, 3, 1 },
    ["5"] = { 16038, 3, 1 }, ["6"] = { 16164, 1, 1 }, ["7"] = { 28996, 3, 1 }, ["8"] = { 16086, 2, 1 }, ["9"] = { 29062, 3, 1 },
    ["a"] = { 1222988, 1, 1 }, ["b"] = { 28999, 2, 1 }, ["c"] = { 16120, 1, 1 }, ["d"] = { 408438, 3, 1 }, ["e"] = { 16089, 5, 1 },
    ["f"] = { 16166, 1, 1 }, ["g"] = { 16043, 2, 2 }, ["h"] = { 16255, 5, 2 }, ["i"] = { 17485, 5, 2 }, ["j"] = { 16258, 2, 2 },
    ["k"] = { 415140, 3, 2 }, ["l"] = { 16262, 2, 2 }, ["m"] = { 16261, 3, 2 }, ["n"] = { 16266, 3, 2 }, ["o"] = { 1223030, 1, 2 },
    ["p"] = { 16254, 3, 2 }, ["q"] = { 16252, 5, 2 }, ["r"] = { 16256, 5, 2 }, ["s"] = { 17364, 1, 2 }, ["t"] = { 16268, 1, 2 },
    ["u"] = { 30812, 2, 2 }, ["v"] = { 1223031, 2, 2 }, ["w"] = { 408498, 5, 2 }, ["x"] = { 425336, 1, 2 }, ["A"] = { 1223033, 3, 3 },
    ["B"] = { 29187, 3, 3 }, ["C"] = { 16173, 5, 3 }, ["D"] = { 16184, 2, 3 }, ["E"] = { 16176, 3, 3 }, ["F"] = { 16181, 3, 3 },
    ["G"] = { 408510, 1, 3 }, ["H"] = { 16194, 5, 3 }, ["I"] = { 16187, 5, 3 }, ["J"] = { 16190, 1, 3 }, ["K"] = { 29206, 3, 3 },
    ["L"] = { 16188, 1, 3 }, ["M"] = { 16178, 5, 3 }, ["N"] = { 408521, 1, 3 }, ["y"] = { 16182, 5, 3 }, ["z"] = { 16179, 5, 3 },
})
IcyVeinsLinks("MAGE", {
    ["0"] = { 6057, 2, 1 }, ["2"] = { 11237, 5, 1 }, ["3"] = { 28574, 3, 1 }, ["4"] = { 11210, 2, 1 }, ["5"] = { 29441, 2, 1 },
    ["6"] = { 11213, 5, 1 }, ["7"] = { 400588, 2, 1 }, ["8"] = { 11247, 2, 1 }, ["9"] = { 11242, 3, 1 }, ["a"] = { 400574, 1, 1 },
    ["b"] = { 11252, 2, 1 }, ["c"] = { 11255, 2, 1 }, ["d"] = { 18462, 3, 1 }, ["e"] = { 1326079, 1, 1 }, ["f"] = { 12043, 1, 1 },
    ["g"] = { 11232, 5, 1 }, ["h"] = { 15058, 3, 1 }, ["i"] = { 12042, 1, 1 }, ["j"] = { 11078, 2, 2 }, ["k"] = { 18459, 5, 2 },
    ["l"] = { 11069, 5, 2 }, ["m"] = { 11119, 5, 2 }, ["n"] = { 11100, 2, 2 }, ["o"] = { 11103, 3, 2 }, ["p"] = { 11083, 3, 2 },
    ["q"] = { 11108, 3, 2 }, ["r"] = { 11366, 1, 2 }, ["s"] = { 11095, 3, 2 }, ["t"] = { 11094, 2, 2 }, ["u"] = { 400624, 1, 2 },
    ["v"] = { 29074, 3, 2 }, ["w"] = { 11115, 3, 2 }, ["x"] = { 11113, 1, 2 }, ["y"] = { 11124, 3, 2 }, ["z"] = { 11129, 1, 2 },
    ["A"] = { 11189, 2, 3 }, ["B"] = { 11070, 5, 3 }, ["C"] = { 29438, 3, 3 }, ["D"] = { 11207, 5, 3 }, ["E"] = { 11071, 3, 3 },
    ["F"] = { 11165, 2, 3 }, ["G"] = { 11175, 3, 3 }, ["H"] = { 11160, 3, 3 }, ["I"] = { 11185, 3, 3 }, ["J"] = { 1312002, 1, 3 },
    ["K"] = { 16757, 2, 3 }, ["L"] = { 11958, 1, 3 }, ["M"] = { 11170, 3, 3 }, ["N"] = { 11190, 3, 3 }, ["O"] = { 12472, 1, 3 },
    ["P"] = { 400647, 2, 3 }, ["Q"] = { 11180, 5, 3 }, ["R"] = { 11426, 1, 3 },
})
IcyVeinsLinks("WARLOCK", {
    ["0"] = { 18182, 2, 1 }, ["1"] = { 18174, 5, 1 }, ["2"] = { 17810, 5, 1 }, ["3"] = { 18218, 2, 1 }, ["4"] = { 437032, 2, 1 },
    ["5"] = { 403511, 3, 1 }, ["6"] = { 18827, 2, 1 }, ["7"] = { 17783, 3, 1 }, ["8"] = { 18288, 1, 1 }, ["9"] = { 427712, 3, 1 },
    ["a"] = { 1310949, 5, 1 }, ["b"] = { 18094, 2, 1 }, ["c"] = { 18223, 1, 1 }, ["d"] = { 18265, 1, 1 }, ["e"] = { 17804, 3, 1 },
    ["f"] = { 18271, 5, 1 }, ["g"] = { 1316697, 1, 1 }, ["h"] = { 18703, 2, 2 }, ["i"] = { 18694, 3, 2 }, ["j"] = { 18697, 5, 2 },
    ["k"] = { 18769, 5, 2 }, ["l"] = { 1235316, 2, 2 }, ["m"] = { 18705, 3, 2 }, ["n"] = { 18731, 3, 2 }, ["o"] = { 1225214, 2, 2 },
    ["p"] = { 18754, 3, 2 }, ["q"] = { 18788, 1, 2 }, ["r"] = { 18709, 2, 2 }, ["s"] = { 440870, 2, 2 }, ["t"] = { 18708, 1, 2 },
    ["u"] = { 1293695, 3, 2 }, ["v"] = { 1225217, 3, 2 }, ["w"] = { 19028, 1, 2 }, ["x"] = { 412732, 3, 2 }, ["y"] = { 23785, 5, 2 },
    ["z"] = { 425464, 1, 2 }, ["A"] = { 17917, 2, 3 }, ["B"] = { 17793, 5, 3 }, ["C"] = { 17788, 5, 3 }, ["D"] = { 1225220, 5, 3 },
    ["E"] = { 17778, 3, 3 }, ["F"] = { 18119, 5, 3 }, ["G"] = { 17959, 5, 3 }, ["H"] = { 17877, 1, 3 }, ["I"] = { 18135, 3, 3 },
    ["J"] = { 17927, 3, 3 }, ["K"] = { 1293817, 1, 3 }, ["L"] = { 18073, 2, 3 }, ["M"] = { 1225228, 1, 3 }, ["N"] = { 412751, 3, 3 },
    ["O"] = { 426316, 5, 3 }, ["P"] = { 412758, 1, 3 },
})
IcyVeinsLinks("DRUID", {
    ["0"] = { 16814, 5, 1 }, ["1"] = { 1223081, 5, 1 }, ["2"] = { 16845, 3, 1 }, ["3"] = { 16821, 2, 1 }, ["4"] = { 1223082, 2, 1 },
    ["5"] = { 16819, 2, 1 }, ["6"] = { 16918, 3, 1 }, ["7"] = { 1223083, 1, 1 }, ["8"] = { 5570, 1, 1 }, ["9"] = { 16909, 5, 1 },
    ["a"] = { 16850, 2, 1 }, ["b"] = { 17245, 2, 1 }, ["c"] = { 16880, 1, 1 }, ["d"] = { 408248, 3, 1 }, ["e"] = { 408258, 5, 1 },
    ["f"] = { 24858, 1, 1 }, ["g"] = { 16934, 5, 2 }, ["h"] = { 17056, 5, 2 }, ["i"] = { 17002, 2, 2 }, ["j"] = { 16947, 3, 2 },
    ["k"] = { 16940, 2, 2 }, ["l"] = { 16929, 3, 2 }, ["m"] = { 16966, 3, 2 }, ["n"] = { 16998, 2, 2 }, ["o"] = { 1238122, 1, 2 },
    ["p"] = { 16942, 2, 2 }, ["q"] = { 1328613, 1, 2 }, ["r"] = { 1328617, 1, 2 }, ["s"] = { 16972, 3, 2 }, ["t"] = { 16958, 2, 2 },
    ["u"] = { 1322605, 1, 2 }, ["v"] = { 17007, 1, 2 }, ["w"] = { 1223242, 2, 2 }, ["x"] = { 417051, 5, 2 }, ["y"] = { 1223246, 5, 2 },
    ["z"] = { 407995, 1, 2 }, ["A"] = { 17063, 5, 3 }, ["B"] = { 17003, 5, 3 }, ["C"] = { 17069, 5, 3 }, ["D"] = { 17106, 3, 3 },
    ["E"] = { 16833, 3, 3 }, ["F"] = { 17118, 3, 3 }, ["G"] = { 17104, 5, 3 }, ["H"] = { 1328621, 1, 3 }, ["I"] = { 24968, 5, 3 },
    ["J"] = { 17111, 3, 3 }, ["K"] = { 18562, 1, 3 }, ["L"] = { 17116, 1, 3 }, ["M"] = { 1309631, 3, 3 }, ["N"] = { 17123, 2, 3 },
    ["O"] = { 17074, 5, 3 }, ["P"] = { 408120, 1, 3 },
})

-- <<< fin des builds Icy Veins

------------------------------------------------------------------ nos builds
-- Après le bloc Icy Veins : le build proposé par défaut (premier de la classe) reste celui d'Icy Veins.
-- Ordre vérifié le 18/12/2026 sur les données de talents Icy Veins 71427-116dcc74 (dernier patch) :
-- 51 points, rangs, points déjà placés dans la branche et talent requis à chaque niveau.

-- Mage Givre pour monter seul : Morsure de givre complet dès le niveau 17, Javelot de glace au 20,
-- Blizzard amélioré au 41, Concentration des arcanes 5/5. 38 Givre / 13 Arcanes.
Build("MAGE", "givre-solo", "Givre solo (ChillQuest)", "Frost solo (ChillQuest)", {
    { 11070, 5 },         -- Improved Frostbolt 5/5                (niv. 10-14)
    { 11071, 3 },         -- Frostbite 3/3                         (niv. 15-17)
    { 29438, 2 },         -- Precision 2/3                         (niv. 18-19)
    { 1312002, 1 },       -- Ice Lance 1/1                         (niv. 20)
    { 11207, 4 },         -- Ice Shards 4/5                        (niv. 21-24)
    { 11958, 1 },         -- Ice Block 1/1                         (niv. 25)
    { 11170, 3 },         -- Shatter 3/3                           (niv. 26-28)
    { 11207, 5 },         -- Ice Shards 5/5                        (niv. 29)
    { 400647, 2 },        -- Fingers of Frost 2/2                  (niv. 30-31)
    { 12472, 1 },         -- Cold Snap 1/1                         (niv. 32)
    { 11190, 2 },         -- Improved Cone of Cold 2/3             (niv. 33-34)
    { 11160, 3 },         -- Frost Channeling 3/3                  (niv. 35-37)
    { 16757, 2 },         -- Arctic Reach 2/2                      (niv. 38-39)
    { 11426, 1 },         -- Ice Barrier 1/1                       (niv. 40)
    { 11185, 3 },         -- Improved Blizzard 3/3                 (niv. 41-43)
    { 11165, 2 },         -- Improved Frost Nova 2/2               (niv. 44-45)
    { 11190, 3 },         -- Improved Cone of Cold 3/3             (niv. 46)
    { 29438, 3 },         -- Precision 3/3                         (niv. 47)
    { 11237, 5 },         -- Improved Channeling 5/5               (niv. 48-52)
    { 11213, 5 },         -- Arcane Concentration 5/5              (niv. 53-57)
    { 400588, 2 },        -- Missile Barrage 2/2                   (niv. 58-59)
    { 11210, 1 },         -- Arcane Subtlety 1/2                   (niv. 60)
})

-- Même build pour tuer des groupes de monstres : Blizzard amélioré dès le niveau 20 (niveaux 20-29 et
-- 41-43 changés, le reste identique).
Build("MAGE", "givre-aoe", "Givre AoE (ChillQuest)", "Frost AoE (ChillQuest)", {
    { 11070, 5 },         -- Improved Frostbolt 5/5                (niv. 10-14)
    { 11071, 3 },         -- Frostbite 3/3                         (niv. 15-17)
    { 29438, 2 },         -- Precision 2/3                         (niv. 18-19)
    { 11185, 1 },         -- Improved Blizzard 1/3                 (niv. 20)
    { 1312002, 1 },       -- Ice Lance 1/1                         (niv. 21)
    { 11207, 3 },         -- Ice Shards 3/5                        (niv. 22-24)
    { 11958, 1 },         -- Ice Block 1/1                         (niv. 25)
    { 11170, 3 },         -- Shatter 3/3                           (niv. 26-28)
    { 11207, 4 },         -- Ice Shards 4/5                        (niv. 29)
    { 400647, 2 },        -- Fingers of Frost 2/2                  (niv. 30-31)
    { 12472, 1 },         -- Cold Snap 1/1                         (niv. 32)
    { 11190, 2 },         -- Improved Cone of Cold 2/3             (niv. 33-34)
    { 11160, 3 },         -- Frost Channeling 3/3                  (niv. 35-37)
    { 16757, 2 },         -- Arctic Reach 2/2                      (niv. 38-39)
    { 11426, 1 },         -- Ice Barrier 1/1                       (niv. 40)
    { 11185, 3 },         -- Improved Blizzard 3/3                 (niv. 41-42)
    { 11207, 5 },         -- Ice Shards 5/5                        (niv. 43)
    { 11165, 2 },         -- Improved Frost Nova 2/2               (niv. 44-45)
    { 11190, 3 },         -- Improved Cone of Cold 3/3             (niv. 46)
    { 29438, 3 },         -- Precision 3/3                         (niv. 47)
    { 11237, 5 },         -- Improved Channeling 5/5               (niv. 48-52)
    { 11213, 5 },         -- Arcane Concentration 5/5              (niv. 53-57)
    { 400588, 2 },        -- Missile Barrage 2/2                   (niv. 58-59)
    { 11210, 1 },         -- Arcane Subtlety 1/2                   (niv. 60)
})

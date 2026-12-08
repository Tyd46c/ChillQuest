-- ChillQuest - les builds de talents : un fichier de données, rempli par l'auteur de l'addon.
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
-- Le premier build d'une classe est celui proposé par défaut ; /chill talents liste montre les autres.
local ADDON, CQ = ...

local builds = {}       -- [classe] = { {key, fr, en, steps}, ... } dans l'ordre du fichier

local function Build(class, key, fr, en, steps)
    builds[class] = builds[class] or {}
    table.insert(builds[class], { key = key, fr = fr, en = en, steps = steps })
end

CQ.BUILDS, CQ.Build = builds, Build

-- Modèle (à recopier sans les tirets du début des lignes, avec les numéros donnés par l'export) :
--
-- Build("MAGE", "givre", "Givre (montée en niveau)", "Frost (leveling)", {
--     { 11071, 2 },   -- Morsure du givre 2/2            (niveaux 10-11)
--     { 11070, 5 },   -- Éclair de givre amélioré 5/5    (niveaux 12-16)
--     { 11189, 2 },   -- Gardien de glace 2/2            (niveaux 17-18)
--     -- ...
-- })

------------------------------------------------------------------ les builds

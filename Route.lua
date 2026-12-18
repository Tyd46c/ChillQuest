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
    water      = { 5504, "Invocation d'eau", "Conjure Water" },
    food       = { 587, "Invocation de nourriture", "Conjure Food" },
}

-- eau et nourriture invoquées (tous les rangs, numéros d'objet)
local WATER = { 5350, 2288, 2136, 3772, 8077, 8078, 8079 }
local FOOD = { 5349, 1113, 1114, 1487, 8075, 8076 }
local LOW = 10                -- en dessous : « invoque-en avant de partir »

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
        { 4, 60, "%s : seulement %s dans tes sacs, invoque-en avant de partir.",
                 "%s: only %s in your bags, conjure some before you leave.", { "water" }, "water" },
        { 6, 60, "%s : seulement %s dans tes sacs, invoque-en avant de partir.",
                 "%s: only %s in your bags, conjure some before you leave.", { "food" }, "food" },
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
-- nombre d'objets dans les sacs (tous les numéros de la liste) ; nil si le jeu ne sait pas répondre
local function Count(ids)
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not fn then return nil end
    local n = 0
    for _, id in ipairs(ids) do
        local ok, c = pcall(fn, id)
        if ok and type(c) == "number" then n = n + c end
    end
    return n
end

-- baguette : un mage ne peut mettre qu'une baguette dans l'emplacement à distance (18). nil : on ne sait pas
local function HasWand()
    if not GetInventoryItemID then return nil end
    local ok, id = pcall(GetInventoryItemID, "player", 18)
    if not ok then return nil end
    return id ~= nil
end

local function LowStock(ids)
    local n = Count(ids)
    if n and n < LOW then return true, "|cffffffff" .. n .. "|r" end
    return false
end

-- clé -> function() : afficher le rappel ?, valeurs pour les %s
local CHECKS = {
    wand  = function() return HasWand() ~= true end,      -- on ne sait pas : on le rappelle, comme avant
    water = function() return LowStock(WATER) end,
    food  = function() return LowStock(FOOD) end,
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
local function MakeMacro(m)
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
        if ok then
            Print(string.format(T("Macro |cffffd100%s|r mise à jour.", "Macro |cffffd100%s|r updated."), name))
        else
            Print(Red(T("Impossible de modifier cette macro.", "Could not change this macro.")))
        end
        return
    end
    local _, perChar = 0, 0
    if GetNumMacros then _, perChar = GetNumMacros() end
    if (perChar or 0) >= (MAX_CHARACTER_MACROS or 18) then
        Print(Red(string.format(T("Tes macros de personnage sont pleines (%d) : supprimes-en une dans /macro.",
            "Your character macros are full (%d): delete one in /macro."), MAX_CHARACTER_MACROS or 18)))
        return
    end
    local ok = pcall(CreateMacro, name, "INV_MISC_QUESTIONMARK", body, true)
    if ok then
        Print(string.format(T("Macro |cffffd100%s|r créée. Ouvre /macro (onglet de ton personnage) et glisse-la sur ta barre.",
            "Macro |cffffd100%s|r created. Open /macro (your character's tab) and drag it to your bar."), name))
    else
        Print(Red(T("Le jeu a refusé de créer la macro.", "The game refused to create the macro.")))
    end
end

------------------------------------------------------------------ la fenêtre
local W, H = 500, 500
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
                    Print(T("Route : ", "Route: ") .. text)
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
    GameTooltip:AddLine(T("Clic : ouvrir / fermer (comme /chill route)", "Click: open / close (same as /chill route)"), 0.6, 0.6, 0.6)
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
On("BAG_UPDATE_DELAYED", function() if win:IsShown() and current == "level" then safe("route", Refresh) end end)

-- en quittant une auberge ou une ville (fin du repos) : rappels vérifiés (eau, nourriture...) s'ils
-- s'appliquent, au plus une fois toutes les 10 minutes
local wasResting, lastLeave = nil, -1e9
local function LeaveReminders()
    local level = Level()
    for _, r in ipairs(REMIND[ClassToken() or ""] or {}) do
        if (r[6] == "water" or r[6] == "food") and level >= r[1] and level <= r[2] then
            local show, text = Reminder(r)
            if show then Print(T("Route : ", "Route: ") .. text) end
        end
    end
end
On("PLAYER_LOGIN", function() wasResting = IsResting and IsResting() and true or false end)
On("PLAYER_UPDATE_RESTING", function()
    if not (DB and IsResting) then return end
    local now = IsResting() and true or false
    if wasResting and not now and DB.route.remind and GetTime() - lastLeave > 600 then
        lastLeave = GetTime()
        safe("route", LeaveReminders)
    end
    wasResting = now
end)
On("SPELLS_CHANGED", function() if win:IsShown() and current == "macros" then safe("route", Refresh) end end)
On("UPDATE_MACROS", function() if win:IsShown() and current == "macros" then safe("route", Refresh) end end)

------------------------------------------------------------------ ce que les autres fichiers utilisent
CQ.ToggleRoute, CQ.RouteCommand, CQ.PrintRouteReminders, CQ.PrintRouteZones = ToggleRoute, RouteCommand,
    function() PrintReminders() end, function() PrintZones() end
CQ.RouteMakeMacro = function(i) MakeMacro((MACROS[ClassToken() or ""] or {})[i]) end
CQ.RouteMacroBody = function(i) return MacroBody((MACROS[ClassToken() or ""] or {})[i]) end

-- ChillQuest - cadre de portée de l'ennemi ciblé.
-- Le jeu ne donne PAS la distance exacte d'un ennemi (seulement « à portée ou non » d'un objet, d'un sort
-- ou d'une interaction) : on teste plusieurs portées croissantes pour encadrer la distance. Tout est
-- protégé par pcall et par un test de type, car ce client peut renvoyer des valeurs secrètes.
-- Un objet inconnu du client est simplement ignoré.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, Print, safe, On, TrendText = CQ.T, CQ.Print, CQ.safe, CQ.On, CQ.TrendText
local SavePos, ApplyPos = CQ.SavePos, CQ.ApplyPos
local DB
CQ.UseDB(function(db) DB = db end)

local rangeTiers = { { 5, 37727 }, { 8, 34368 }, { 10, 32321 }, { 15, 33069 }, { 20, 10645 }, { 25, 24268 },
                     { 30, 835 }, { 35, 24269 }, { 40, 28767 }, { 45, 23836 }, { 60, 32825 }, { 80, 35278 } }

-- Le client ne répond pour un objet que s'il l'a déjà en mémoire : on les demande tous au démarrage
-- (sinon seuls quelques paliers répondent et la fourchette est grossière, ex. « entre 20 et 30 m »).
local function PreloadRangeItems()
    for _, t in ipairs(rangeTiers) do
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, t[2]) end
        local gi = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        if gi then pcall(gi, t[2]) end
    end
end

local function ItemRange(item, unit)
    local fn = (C_Item and C_Item.IsItemInRange) or IsItemInRange
    if not fn then return nil end
    local ok, r = pcall(fn, item, unit)
    if not ok then return nil end
    if r == true or r == 1 then return true end
    if r == false or r == 0 then return false end
    return nil
end

-- Sur un client « vanilla » (WoW Forever), la plupart des objets ci-dessus n'existent pas (ils viennent des
-- extensions). On mesure donc aussi avec :
--   - les distances d'interaction du jeu (duel 10, échange 11, suivre 28), valables pour tous ;
--   - les sorts du livre du joueur : le jeu dit toujours si la cible est à portée d'un sort.
local interactTiers = { { 10, 3 }, { 11, 2 }, { 28, 4 } }
local allTiers        -- tous les paliers triés par distance : { d =, kind = "item"|"interact"|"spell", ... }

local function SpellMaxRange(id)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, id)
        if ok and type(info) == "table" and type(info.maxRange) == "number" then return info.maxRange, info.name end
    end
    if GetSpellInfo then
        local ok, name, _, _, _, _, mx = pcall(GetSpellInfo, id)
        if ok and type(mx) == "number" then return mx, name end
    end
end

local function ForEachSpellbookSpell(fn)
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookItemInfo then
        local found = 0
        pcall(function()
            local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
            for i = 1, C_SpellBook.GetNumSpellBookSkillLines() do
                local line = C_SpellBook.GetSpellBookSkillLineInfo(i)
                if line then
                    for j = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
                        local it = C_SpellBook.GetSpellBookItemInfo(j, bank)
                        if it and it.spellID and not it.isPassive then found = found + 1 fn(it.spellID) end
                    end
                end
            end
        end)
        if found > 0 then return end
    end
    if GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemInfo then
        pcall(function()
            for i = 1, GetNumSpellTabs() do
                local _, _, offset, num = GetSpellTabInfo(i)
                for j = offset + 1, offset + num do
                    local kind, id = GetSpellBookItemInfo(j, BOOKTYPE_SPELL or "spell")
                    if kind == "SPELL" and id then fn(id) end
                end
            end
        end)
    end
end

local function BuildRangeTiers()
    allTiers = {}
    for _, t in ipairs(rangeTiers) do allTiers[#allTiers + 1] = { d = t[1], kind = "item", key = t[2] } end
    for _, t in ipairs(interactTiers) do allTiers[#allTiers + 1] = { d = t[1], kind = "interact", key = t[2] } end
    -- sorts : jusqu'à 4 sorts par portée (certains ne visent que les amis : on essaie le suivant)
    local byRange = {}
    ForEachSpellbookSpell(function(id)
        local mx, name = SpellMaxRange(id)
        if type(mx) == "number" and mx >= 5 and mx <= 60 and name then
            local r = math.floor(mx + 0.5)
            local tier = byRange[r]
            if not tier then
                tier = { d = r, kind = "spell", spells = {} }
                byRange[r] = tier
                allTiers[#allTiers + 1] = tier
            end
            if #tier.spells < 4 then tier.spells[#tier.spells + 1] = { id = id, name = name } end
        end
    end)
    -- « Attaque » (auto-attaque, connue de toutes les classes) : portée de mêlée, environ 5
    local meleeName = select(2, SpellMaxRange(6603))
    if meleeName then allTiers[#allTiers + 1] = { d = 5, kind = "spell", spells = { { id = 6603, name = meleeName } } } end
    table.sort(allTiers, function(a, b) return a.d < b.d end)
end

local function SpellInRange(sp, unit)
    if C_Spell and C_Spell.IsSpellInRange then
        local ok, r = pcall(C_Spell.IsSpellInRange, sp.id, unit)
        if ok and (r == true or r == false) then return r end
    end
    if IsSpellInRange then
        local ok, r = pcall(IsSpellInRange, sp.name, unit)
        if ok then
            if r == 1 or r == true then return true end
            if r == 0 or r == false then return false end
        end
    end
    return nil
end

-- true / false / nil (on ne sait pas mesurer avec ce palier)
local function TierInRange(t, unit)
    if t.kind == "item" then return ItemRange(t.key, unit) end
    if t.kind == "interact" then
        if not CheckInteractDistance then return nil end
        local ok, r = pcall(CheckInteractDistance, unit, t.key)
        if not ok then return nil end
        if r == true or r == 1 then return true end
        if r == false or r == 0 then return false end
        return nil
    end
    for _, sp in ipairs(t.spells) do                 -- sort : le premier qui donne une réponse
        local r = SpellInRange(sp, unit)
        if r ~= nil then return r end
    end
    return nil
end

-- renvoie : (distance maxi, distance mini) : « entre 8 et 10 » = (10, 8) ; plus loin que tout ce qu'on sait
-- mesurer = (99, dernière portée dépassée) ; nil si on ne sait pas mesurer
local function MeasureRange(unit)
    if not allTiers then BuildRangeTiers() end
    local lastOut
    for _, t in ipairs(allTiers) do
        local r = TierInRange(t, unit)
        if r == true then return t.d, lastOut or 0 end
        if r == false then lastOut = t.d end
    end
    if lastOut then return 99, lastOut end
    return nil
end

-- distance exacte si le client donne la position de la cible (UnitPosition : normalement réservé aux
-- membres du groupe ; on essaie quand même, tout est protégé car les valeurs peuvent être « secrètes »)
local function ExactDistanceRaw(unit)
    local py, px, _, pi = UnitPosition("player")
    local ty, tx, _, ti = UnitPosition(unit)
    if type(px) ~= "number" or type(py) ~= "number" or type(tx) ~= "number" or type(ty) ~= "number" then
        return nil
    end
    if pi ~= nil and ti ~= nil and pi ~= ti then return nil end
    return math.sqrt((px - tx) ^ 2 + (py - ty) ^ 2)
end

local function ExactDistance(unit)
    if not UnitPosition then return nil end
    local ok, d = pcall(ExactDistanceRaw, unit)
    if ok and type(d) == "number" then return d end
    return nil
end

local function HasTarget()
    return UnitExists("target") and true or false
end

local function TargetAttackable()
    return UnitCanAttack("player", "target") and not UnitIsDead("target")
end

-- mot parlant, couleur (r, g, b) selon la distance maxi
local function RangeWord(d)
    if d <= 5 then return T("Au contact", "Melee range"), 0.33, 1, 0.33 end
    if d <= 10 then return T("Tout près", "Very close"), 0.66, 1, 0.27 end
    if d <= 20 then return T("Proche", "Close"), 1, 1, 0.27 end
    if d <= 30 then return T("Distance de sort", "Spell range"), 1, 0.8, 0.2 end
    if d <= 40 then return T("Limite de portée", "Edge of range"), 1, 0.6, 0.2 end
    return T("Trop loin", "Too far"), 1, 0.33, 0.33
end

-- pour le cadre de la cible (TargetInfo.lua) : le mot et sa couleur, ou nil
CQ.UnitRangeWord = function(unit)
    local ok, d = pcall(MeasureRange, unit)
    if not (ok and d) then return nil end
    return RangeWord(d)
end

-- la fourchette en mots : « entre 20 et 25 m », « moins de 5 m », « plus de 30 m »
local function SpanText(d, from)
    if d == 99 then return string.format(T("plus de %d m", "more than %d yd"), from) end
    if from > 0 then return string.format(T("entre %d et %d m", "between %d and %d yd"), from, d) end
    return string.format(T("moins de %d m", "less than %d yd"), d)
end

local rangeFrame = CreateFrame("Frame", "ChillQuestRange", UIParent)
rangeFrame:SetSize(230, 58)
rangeFrame:SetFrameStrata("MEDIUM")
rangeFrame:SetClampedToScreen(true)
rangeFrame:SetMovable(true)
rangeFrame:EnableMouse(true)
rangeFrame:RegisterForDrag("LeftButton")
rangeFrame.bg = rangeFrame:CreateTexture(nil, "BACKGROUND")
rangeFrame.bg:SetAllPoints()
rangeFrame.bg:SetColorTexture(0.04, 0.04, 0.06, 0.7)
-- fine bordure de 1 pixel, de la couleur du verdict (vert au contact, orange à distance de sort, rouge trop loin...)
rangeFrame.edges = {}
for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", "h" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "h" },
                     { "TOPLEFT", "BOTTOMLEFT", "w" }, { "TOPRIGHT", "BOTTOMRIGHT", "w" } }) do
    local t = rangeFrame:CreateTexture(nil, "BORDER")
    t:SetPoint(e[1])
    t:SetPoint(e[2])
    if e[3] == "h" then t:SetHeight(1) else t:SetWidth(1) end
    t:SetColorTexture(0.5, 0.5, 0.5, 0.9)
    rangeFrame.edges[#rangeFrame.edges + 1] = t
end
-- ce qui est affiché : à chaque mesure, on ne réécrit que ce qui a changé
local drawn = {}
local function SetText(fs, key, text)
    if drawn[key] ~= text then
        drawn[key] = text
        fs:SetText(text)
    end
end
local function SetColor(r, g, b)              -- couleur du verdict : texte + bordure
    if drawn.r == r and drawn.g == g and drawn.b == b then return end
    drawn.r, drawn.g, drawn.b = r, g, b
    rangeFrame.state:SetTextColor(r, g, b)
    for _, t in ipairs(rangeFrame.edges) do t:SetColorTexture(r, g, b, 0.9) end
end
rangeFrame.name = rangeFrame:CreateFontString(nil, "OVERLAY")
rangeFrame.name:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
rangeFrame.name:SetPoint("TOP", 0, -5)
rangeFrame.name:SetWidth(220)
rangeFrame.name:SetWordWrap(false)
rangeFrame.state = rangeFrame:CreateFontString(nil, "OVERLAY")
rangeFrame.state:SetFont(STANDARD_TEXT_FONT, 15, "OUTLINE")
rangeFrame.state:SetPoint("TOP", 0, -22)
rangeFrame.trend = rangeFrame:CreateFontString(nil, "OVERLAY")
rangeFrame.trend:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
rangeFrame.trend:SetPoint("BOTTOM", 0, 5)
rangeFrame:Hide()
rangeFrame:SetScript("OnShow", function() if CQ.KillsHide then CQ.KillsHide(true) end end)
rangeFrame:SetScript("OnHide", function() if CQ.KillsHide then CQ.KillsHide(false) end end)
rangeFrame:SetScript("OnDragStart", function(self)
    if not DB.clock.locked then self:StartMoving() end
end)
rangeFrame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    SavePos(self, DB.range)
end)
if CQ.Grip then CQ.Grip(rangeFrame) end

-- la mesure, 5 fois par seconde, seulement quand une cible existe (cadre caché sinon : le jeu n'appelle
-- pas OnUpdate d'un cadre caché, le cadre de portée ne coûte donc rien sans cible)
local rangeAcc = 0
local rangeDriver = CreateFrame("Frame")
rangeDriver:Hide()

local rangeLastD, rangeLastName, rangeTrend
local function UpdateRange()
    if not (DB and DB.range and DB.range.shown) then
        rangeFrame:Hide()
        rangeDriver:Hide()
        return
    end
    local okx, exists = pcall(HasTarget)
    if not (okx and exists) then                    -- pas de cible : plus rien à mesurer
        rangeFrame:Hide()
        rangeDriver:Hide()
        rangeLastD, rangeTrend = nil, nil
        return
    end
    if not rangeDriver:IsShown() then rangeDriver:Show() end
    local ok, show = pcall(TargetAttackable)
    if not (ok and show == true) then               -- cible amie ou morte : rien à afficher
        rangeFrame:Hide()
        rangeLastD, rangeTrend = nil, nil
        return
    end
    local okn, nm = pcall(UnitName, "target")
    nm = okn and type(nm) == "string" and nm or T("Cible", "Target")
    SetText(rangeFrame.name, "name", nm)
    if nm ~= rangeLastName then rangeLastName, rangeLastD, rangeTrend = nm, nil, nil end
    local exact = ExactDistance("target")
    local d, from = MeasureRange("target")
    if exact then
        -- distance exacte, à l'unité près
        local word, r, g, b = RangeWord(exact)
        SetColor(r, g, b)
        SetText(rangeFrame.state, "state", string.format(T("%d m - %s", "%d yd - %s"), math.floor(exact + 0.5), word))
        if rangeLastD and math.abs(exact - rangeLastD) >= 2 then rangeTrend = exact < rangeLastD and -1 or 1 end
        if not rangeLastD or math.abs(exact - rangeLastD) >= 2 then rangeLastD = exact end
        SetText(rangeFrame.trend, "trend", "|cffdddddd" .. T("distance exacte", "exact distance") .. "|r  " .. TrendText(rangeTrend))
    elseif d == nil then
        SetText(rangeFrame.state, "state", T("Distance inconnue", "Unknown distance"))
        SetColor(0.7, 0.7, 0.7)
        SetText(rangeFrame.trend, "trend", "")
    else
        local word, r, g, b = RangeWord(d)
        -- au-delà du dernier palier mesurable (30 sur certains clients) : on ne sait pas si c'est 35 ou 100,
        -- donc pas de « Trop loin » tant qu'on n'a pas dépassé 40
        if d == 99 and from < 40 then word, r, g, b = T("Loin", "Far"), 1, 0.6, 0.2 end
        SetColor(r, g, b)
        SetText(rangeFrame.state, "state", word)
        if rangeLastD and d ~= rangeLastD then rangeTrend = d < rangeLastD and -1 or 1 end
        rangeLastD = d
        -- la distance exacte n'existe pas pour un ennemi : on donne la fourchette mesurée
        -- avec « encore X monstres » sur la même ligne (sinon les deux textes s'empilaient, 27/12)
        local k = CQ.KillsShort and CQ.KillsShort()
        SetText(rangeFrame.trend, "trend", "|cffdddddd" .. SpanText(d, from) .. "|r  "
            .. (k and ("|cffb3d9ff" .. k .. "|r") or TrendText(rangeTrend)))
    end
    if not rangeFrame:IsShown() then rangeFrame:Show() end
end

rangeDriver:SetScript("OnUpdate", function(_, el)
    rangeAcc = rangeAcc + el
    if rangeAcc < 0.2 then return end
    rangeAcc = 0
    safe("portee", UpdateRange)
end)

local function ApplyRange()
    ApplyPos(rangeFrame, DB.range)
    UpdateRange()
end

-- /chill portee : ce que le client répond pour la cible (pour savoir si la distance exacte est possible)
local function PrintRangeDebug()
    if not (UnitExists and UnitExists("target")) then
        Print(T("Cible d'abord un ennemi.", "Target an enemy first."))
        return
    end
    local function show(v)
        local ok, s = pcall(function() return type(v) == "number" and string.format("%.1f", v) or tostring(v) end)
        return ok and s or T("(valeur secrète)", "(secret value)")
    end
    local _, py, px, _, pi = pcall(UnitPosition or function() end, "player")
    local _, ty, tx, _, ti = pcall(UnitPosition or function() end, "target")
    Print(string.format(T("UnitPosition joueur : %s, %s (instance %s)", "UnitPosition player: %s, %s (instance %s)"),
        show(px), show(py), show(pi)))
    Print(string.format(T("UnitPosition cible  : %s, %s (instance %s)", "UnitPosition target: %s, %s (instance %s)"),
        show(tx), show(ty), show(ti)))
    local ex = ExactDistance("target")
    Print(T("Distance exacte : ", "Exact distance: ")
        .. (ex and string.format(T("|cff55ff55%d m|r (le client la donne)", "|cff55ff55%d yd|r (the client gives it)"), math.floor(ex + 0.5))
            or T("|cffff9955indisponible|r (le client ne donne pas la position d'un ennemi)",
                 "|cffff9955unavailable|r (the client does not give an enemy's position)")))
    if not allTiers then BuildRangeTiers() end
    local okT, badT, seenOk, seenBad, spellsUsed = {}, {}, {}, {}, {}
    for _, t in ipairs(allTiers) do
        if TierInRange(t, "target") == nil then
            if not seenBad[t.d] then seenBad[t.d] = true badT[#badT + 1] = t.d end
        elseif not seenOk[t.d] then
            seenOk[t.d] = true
            okT[#okT + 1] = t.d
        end
        if t.kind == "spell" then
            for _, sp in ipairs(t.spells) do                   -- le sort qui mesure vraiment (pas un sort d'ami)
                if SpellInRange(sp, "target") ~= nil then
                    spellsUsed[#spellsUsed + 1] = string.format(T("%s (%d m)", "%s (%d yd)"), sp.name, t.d)
                    break
                end
            end
        end
    end
    for i = #badT, 1, -1 do if seenOk[badT[i]] then table.remove(badT, i) end end    -- mesuré par un autre moyen
    local none, unit = T("aucun", "none"), T(" m", " yd")
    Print(T("Paliers qui répondent : ", "Steps that answer: ") .. (#okT > 0 and (table.concat(okT, ", ") .. unit) or none)
        .. T("  |  sans réponse : ", "  |  no answer: ") .. (#badT > 0 and (table.concat(badT, ", ") .. unit) or none))
    Print(T("Sorts utilisés : ", "Spells used: ") .. (#spellsUsed > 0 and table.concat(spellsUsed, ", ") or none))
    local d, from = MeasureRange("target")
    Print(T("Fourchette mesurée : ", "Measured range: ") .. (d and SpanText(d, from or 0) or T("inconnue", "unknown")))
end

On("PLAYER_LOGIN", function()
    for _, delay in ipairs({ 1, 6, 20 }) do                  -- les données arrivent peu à peu du serveur
        C_Timer.After(delay, function() safe("paliers", PreloadRangeItems) end)
    end
    ApplyRange()
end)

-- nouvelle cible (ou plus de cible) : la mesure démarre ou s'arrête
On("PLAYER_TARGET_CHANGED", function() UpdateRange() end)

-- nouveaux sorts appris : la liste des paliers sera refaite à la prochaine mesure
On("SPELLS_CHANGED", function() allTiers = nil end)

CQ.OnLanguage(function()
    drawn = {}                         -- tout sera réécrit dans la nouvelle langue
    UpdateRange()
end)
CQ.ApplyRange, CQ.UpdateRange, CQ.PrintRangeDebug = ApplyRange, UpdateRange, PrintRangeDebug

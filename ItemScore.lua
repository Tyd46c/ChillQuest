-- ChillQuest - score des objets (comme Pawn) : dans l'infobulle d'une arme ou d'une armure, son score pour
-- chaque spécialisation de ta classe, et de combien il est meilleur (vert) ou moins bon (rouge) que ce que
-- tu portes au même endroit.
--   * score = somme des caractéristiques de l'objet × leur poids pour la spé (force, intelligence, toucher...).
--     Les poids sont des approximations raisonnables écrites pour ChillQuest (pas ceux de Pawn) : ils
--     classent bien les objets entre eux, sans prétendre au calcul exact d'un simulateur ;
--   * réglage « Score : spécialisation » : les trois, ou une seule ;
--   * deux places possibles (anneaux, bijoux, armes à une main) : comparé au moins bon des deux.
-- Idée de Pawn (Vger), écrite pour ChillQuest : rien n'y est recopié.
-- Si Pawn est chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, safe = CQ.T, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

-- clé de C_Item.GetItemStats -> nom court des poids
local STAT = {
    ITEM_MOD_STRENGTH_SHORT = "str", ITEM_MOD_AGILITY_SHORT = "agi", ITEM_MOD_STAMINA_SHORT = "sta",
    ITEM_MOD_INTELLECT_SHORT = "int", ITEM_MOD_SPIRIT_SHORT = "spi",
    ITEM_MOD_ATTACK_POWER_SHORT = "ap", ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "rap",
    ITEM_MOD_SPELL_POWER_SHORT = "sp", ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "sp", ITEM_MOD_SPELL_HEALING_DONE_SHORT = "heal",
    ITEM_MOD_CRIT_RATING_SHORT = "crit", ITEM_MOD_CRIT_SPELL_RATING_SHORT = "crit", ITEM_MOD_CRIT_MELEE_RATING_SHORT = "crit",
    ITEM_MOD_CRIT_RANGED_RATING_SHORT = "crit",
    ITEM_MOD_HIT_RATING_SHORT = "hit", ITEM_MOD_HIT_SPELL_RATING_SHORT = "hit", ITEM_MOD_HIT_MELEE_RATING_SHORT = "hit",
    ITEM_MOD_HIT_RANGED_RATING_SHORT = "hit",
    ITEM_MOD_HASTE_RATING_SHORT = "haste", ITEM_MOD_MANA_REGENERATION_SHORT = "mp5", ITEM_MOD_POWER_REGEN0_SHORT = "mp5",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "def", ITEM_MOD_DODGE_RATING_SHORT = "dodge", ITEM_MOD_PARRY_RATING_SHORT = "parry",
    ITEM_MOD_BLOCK_RATING_SHORT = "block", ITEM_MOD_BLOCK_VALUE_SHORT = "blockv", RESISTANCE0_NAME = "armor",
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "dps",
}

-- poids par classe et spécialisation (1 = la caractéristique principale de la spé)
local MELEE = { str = 1, agi = 0.7, sta = 0.25, ap = 0.5, crit = 0.9, hit = 1, haste = 0.7, dps = 2.5, armor = 0.005 }
local function With(base, more)
    local t = {}
    for k, v in pairs(base) do t[k] = v end
    for k, v in pairs(more or {}) do t[k] = v end
    return t
end
local TANK = { sta = 1, armor = 0.04, def = 1.2, dodge = 1, parry = 0.9, block = 0.6, blockv = 0.35, str = 0.5,
               agi = 0.6, hit = 0.4, dps = 0.5 }
local CASTER = { sp = 1, int = 0.45, spi = 0.15, sta = 0.2, crit = 0.8, hit = 1, haste = 0.8, mp5 = 0.6 }
local HEALER = { heal = 1, sp = 1, int = 0.65, spi = 0.45, mp5 = 1, sta = 0.15, crit = 0.5, haste = 0.6 }
local W = {
    WARRIOR = { { "Armes", "Arms", MELEE }, { "Fureur", "Fury", With(MELEE, { dps = 2 }) }, { "Protection", "Protection", TANK } },
    ROGUE = {
        { "Assassinat", "Assassination", With(MELEE, { agi = 1, str = 0.55, ap = 0.45 }) },
        { "Combat", "Combat", With(MELEE, { agi = 1, str = 0.55, ap = 0.45, dps = 2.8 }) },
        { "Finesse", "Subtlety", With(MELEE, { agi = 1, str = 0.55, ap = 0.45 }) },
    },
    HUNTER = {
        { "Maîtrise des bêtes", "Beast Mastery", { agi = 1, rap = 0.45, ap = 0.3, int = 0.35, sta = 0.2, crit = 0.9, hit = 1, dps = 2, mp5 = 0.4 } },
        { "Précision", "Marksmanship", { agi = 1, rap = 0.45, ap = 0.3, int = 0.3, sta = 0.2, crit = 1, hit = 1.1, dps = 2.4, mp5 = 0.4 } },
        { "Survie", "Survival", { agi = 1.1, rap = 0.45, ap = 0.3, int = 0.3, sta = 0.25, crit = 0.9, hit = 1, dps = 2, mp5 = 0.4 } },
    },
    MAGE = { { "Arcanes", "Arcane", With(CASTER, { int = 0.6, spi = 0.3 }) }, { "Feu", "Fire", With(CASTER, { crit = 0.95 }) },
             { "Givre", "Frost", CASTER } },
    WARLOCK = { { "Affliction", "Affliction", With(CASTER, { sta = 0.35, crit = 0.5 }) },
                { "Démonologie", "Demonology", With(CASTER, { sta = 0.4, int = 0.4 }) },
                { "Destruction", "Destruction", With(CASTER, { crit = 0.9 }) } },
    PRIEST = { { "Discipline", "Discipline", HEALER }, { "Sacré", "Holy", With(HEALER, { spi = 0.6 }) },
               { "Ombre", "Shadow", With(CASTER, { spi = 0.3, sta = 0.3, crit = 0.5 }) } },
    DRUID = { { "Équilibre", "Balance", With(CASTER, { spi = 0.3 }) },
              { "Combat farouche", "Feral", { agi = 1, str = 1, ap = 0.45, sta = 0.45, armor = 0.02, crit = 0.9, hit = 1, def = 0.4, dodge = 0.5 } },
              { "Restauration", "Restoration", With(HEALER, { spi = 0.6 }) } },
    PALADIN = { { "Sacré", "Holy", With(HEALER, { int = 0.85, spi = 0.2, crit = 0.65 }) },
                { "Protection", "Protection", With(TANK, { sp = 0.4, int = 0.2 }) },
                { "Vindicte", "Retribution", With(MELEE, { int = 0.2, sp = 0.2, dps = 3 }) } },
    SHAMAN = { { "Élémentaire", "Elemental", With(CASTER, { mp5 = 0.7 }) },
               { "Amélioration", "Enhancement", With(MELEE, { agi = 0.8, int = 0.2, dps = 3 }) },
               { "Restauration", "Restoration", With(HEALER, { int = 0.7, mp5 = 1.1, spi = 0.2 }) } },
}

-- emplacements où va un objet (deux : anneaux, bijoux, armes à une main)
local SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPON = { 16, 17 },
    INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_WEAPONOFFHAND = { 17 },
    INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}

local function Deferred() return CQ.AddOnLoaded("Pawn") end

local function Stats(link)
    local fn = (C_Item and C_Item.GetItemStats) or GetItemStats
    if not fn then return nil end
    local ok, s = pcall(fn, link)
    if ok and type(s) == "table" then return s end
end

local function Score(link, w)
    local s = Stats(link)
    if not s then return nil end
    local total = 0
    for key, value in pairs(s) do
        local k = STAT[key]
        if k and w[k] and type(value) == "number" then total = total + value * w[k] end
    end
    return total
end

local function Specs()
    local _, class = UnitClass("player")
    return W[class]
end

-- le score de ce que tu portes là où l'objet irait (le plus faible des deux places) ; nil : place vide
-- vu le 23/12 : « Conseillé » sur un orbe de main gauche alors que le joueur porte un bâton à deux mains
-- (la main gauche était « vide »). Avec une arme à deux mains, un objet de main gauche ou à une main la
-- remplace : on le compare donc au bâton. Et une arme à deux mains se compare aux deux mains réunies.
local function EquipOf(l)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok, e = pcall(function() return select(9, get(l)) end)
    return ok and e or nil
end
local function WornScore(slots, w, link, equip)
    local main = GetInventoryItemLink("player", 16)
    if main == link then return nil end
    local mainIs2H = main and EquipOf(main) == "INVTYPE_2HWEAPON"
    if mainIs2H and equip ~= "INVTYPE_2HWEAPON" and (slots[1] == 16 or slots[1] == 17) then
        return Score(main, w) or 0
    end
    if equip == "INVTYPE_2HWEAPON" and main and not mainIs2H then
        local off = GetInventoryItemLink("player", 17)
        return (Score(main, w) or 0) + (off and Score(off, w) or 0)
    end
    local low
    for _, s in ipairs(slots) do
        local worn = GetInventoryItemLink("player", s)
        if not worn then return 0 end
        if worn == link then return nil end                      -- c'est l'objet porté lui-même
        local sc = Score(worn, w) or 0
        if not low or sc < low then low = sc end
    end
    return low
end

local function AddLines(tip, link)
    if not (DB and DB.score.on) or Deferred() then return end
    local equip = select(9, C_Item.GetItemInfo(link))
    local slots = equip and SLOTS[equip]
    local specs = Specs()
    if not (slots and specs) then return end
    local first = true
    for i, spec in ipairs(specs) do
        if DB.score.spec == 0 or DB.score.spec == i then
            local w = spec[3]
            local sc = Score(link, w)
            if sc and sc > 0 then
                local worn = WornScore(slots, w, link, equip)
                local diff = ""
                if worn and worn > 0 then
                    local pct = (sc - worn) / worn * 100
                    if pct >= 0.5 then diff = string.format("  |cff20ff20+%d %%|r", math.floor(pct + 0.5))
                    elseif pct <= -0.5 then diff = string.format("  |cffff4040%d %%|r", math.floor(pct - 0.5)) end
                elseif worn == 0 then
                    diff = "  |cff20ff20" .. T("(place vide)", "(empty slot)") .. "|r"
                end
                -- (capture du 28/12) « Givre : 16.9 +16 % » se lisait comme un bonus de givre
                if diff ~= "" and worn > 0 then
                    diff = "  (" .. diff:sub(3) .. " " .. T("que l'objet porté", "vs worn item") .. ")"
                end
                if first then tip:AddLine(" ") first = false end
                tip:AddLine(string.format("|cff9fd5ff" .. T("Note %s", "%s score") .. "|r : %.1f%s", T(spec[1], spec[2]), sc, diff), 1, 1, 1)
            end
        end
    end
    if not first then tip:Show() end
end

-- pour le tirage de butin (Social.lua) : "empty", "better" (+ pourcentage), "worse", ou nil si on ne sait pas
CQ.LootVerdict = function(link)
    local specs = Specs()
    if not (specs and DB) then return nil end
    local pick = DB.score.spec
    local best, sum = specs[pick], nil
    if not best then                                   -- la spé pour laquelle ton équipement est le meilleur
        for _, spec in ipairs(specs) do
            local total = 0
            for slot = 1, 18 do
                local l = GetInventoryItemLink("player", slot)
                if l then total = total + (Score(l, spec[3]) or 0) end
            end
            if not sum or total > sum then best, sum = spec, total end
        end
    end
    local equip = select(9, ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(link))
    local slots = equip and SLOTS[equip]
    if not (best and slots) then return nil end
    local sc = Score(link, best[3])
    if not sc or sc <= 0 then return nil end
    local worn = WornScore(slots, best[3], link, equip)
    if not worn then return nil end
    if worn == 0 then return "empty" end
    local pct = math.floor((sc - worn) / worn * 100 + 0.5)
    if pct > 0 then return "better", pct end
    return "worse"
end

CQ.ItemScore = function(link, specIndex)
    local specs = Specs()
    if not (specs and specs[specIndex or 1]) then return nil end
    return Score(link, specs[specIndex or 1][3])
end
CQ.ScoreSpecName = function(i)
    if i == 0 then return T("les trois", "all three") end
    local specs = Specs()
    local s = specs and specs[i]
    return s and T(s[1], s[2]) or "?"
end

------------------------------------------------------------------ quelle récompense prendre (demandé le 20/12)
-- En rendant une quête à choix : la récompense qui améliore le plus ton équipement pour ta spé est
-- marquée (cadre vert) et annoncée ; s'il n'y en a aucune, c'est celle qui se vend le plus cher.
--   * ta spé : celle choisie dans « Score : spécialisation », sinon celle pour laquelle ton équipement
--     actuel est le meilleur (un guerrier en plaques de tank reste conseillé en tank) ;
--   * seuls les objets que tu peux porter comptent (le jeu les montre en rouge sinon).
local function MySpec()
    local specs = Specs()
    if not specs then return nil end
    local pick = DB.score.spec
    if pick and pick > 0 and specs[pick] then return specs[pick], pick end
    local best, bestI, bestSum
    for i, spec in ipairs(specs) do
        local sum = 0
        for slot = 1, 18 do
            local l = GetInventoryItemLink("player", slot)
            if l then sum = sum + (Score(l, spec[3]) or 0) end
        end
        if not bestSum or sum > bestSum then best, bestI, bestSum = spec, i, sum end
    end
    return best, bestI
end

local function SellPrice(link)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok, p = pcall(function() return select(11, get(link)) end)
    return (ok and tonumber(p)) or 0
end

local function RewardButton(i)
    local rf = QuestInfoRewardsFrame
    return (rf and rf.RewardButtons and rf.RewardButtons[i]) or _G["QuestInfoRewardsFrameQuestInfoItem" .. i]
end

local marks = {}
-- label : l'icône posée sur l'objet (coche verte : conseillé ; pièce d'or : à vendre, quand rien ne t'améliore :
-- vu le 22/12, « Conseillé » sur une masse qu'un mage ne peut pas porter laissait croire à une erreur)
local function Mark(i, r, g, b, label)
    for _, m in pairs(marks) do m:Hide() end
    local btn = i and RewardButton(i)
    if not btn then return end
    local m = marks[btn]
    if not m then
        m = CreateFrame("Frame", nil, btn)
        m:SetAllPoints()
        m:SetFrameLevel(btn:GetFrameLevel() + 5)
        m.edges = {}
        for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 2 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 2 },
                             { "TOPLEFT", "BOTTOMLEFT", 2, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 2, nil } }) do
            local tx = m:CreateTexture(nil, "OVERLAY")
            tx:SetPoint(e[1])
            tx:SetPoint(e[2])
            if e[3] then tx:SetWidth(e[3]) else tx:SetHeight(e[4]) end
            m.edges[#m.edges + 1] = tx
        end
        m.tag = m:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        m.tag:SetPoint("TOPLEFT", 1, -1)   -- sur l'icône : un texte recouvrait le nom de l'objet (vu le 27/12)
        marks[btn] = m
    end
    for _, tx in ipairs(m.edges) do tx:SetColorTexture(r, g, b, 1) end
    m.tag:SetText(label or "|TInterface\\RaidFrame\\ReadyCheck-Ready:20:20|t")
    m.cqSell = label ~= nil               -- « à vendre » : un autre addon peut éviter de le redire
    m:Show()
end
CQ.RewardMarkText = function(i)
    local btn = RewardButton(i)
    local m = btn and marks[btn]
    return m and m:IsShown() and m.tag:GetText() or nil
end

local adviceTries = 0
local function AdviseReward()
    if not (DB and DB.score.reward ~= false) then return end
    local n = GetNumQuestChoices and GetNumQuestChoices() or 0
    if n < 2 then Mark(nil) return end
    local spec = MySpec()
    local bestUp, bestGain, bestPct, cash, cashPrice, missing = nil, 0, 0, nil, -1, false
    local links = {}
    for i = 1, n do
        local link = GetQuestItemLink and GetQuestItemLink("choice", i)
        local _, _, count, _, usable = GetQuestItemInfo("choice", i)
        if not link then missing = true
        else
            links[i] = link
            local price = SellPrice(link) * (count or 1)
            if price > cashPrice then cash, cashPrice = i, price end
            local equip = select(9, ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(link))
            local slots = equip and SLOTS[equip]
            if spec and slots and usable ~= false then
                local sc = Score(link, spec[3])
                if sc == nil then missing = true
                elseif sc > 0 then
                    local worn = WornScore(slots, spec[3], link, equip) or sc
                    local gain = sc - worn
                    if gain > bestGain then
                        bestUp, bestGain = i, gain
                        bestPct = worn > 0 and math.floor(gain / worn * 100 + 0.5) or nil
                    end
                end
            end
        end
    end
    if missing and adviceTries < 4 then              -- objets pas encore chargés : on relit un peu après
        adviceTries = adviceTries + 1
        C_Timer.After(0.5, function() safe("récompense", AdviseReward) end)
        return
    end
    adviceTries = 0
    if CQ.OnRewardAdvised and (bestUp or cash) then         -- rendre tout seul (AutoQuest.lua)
        safe("rendre", CQ.OnRewardAdvised, bestUp or cash, links[bestUp or cash])
    end
    if bestUp then
        Mark(bestUp, 0.1, 0.9, 0.1)
        CQ.Print(string.format(T("Récompense conseillée : %s  |cff20ff20%s|r pour %s.", "Advised reward: %s  |cff20ff20%s|r for %s."),
            links[bestUp], bestPct and ("+" .. bestPct .. " %") or T("place vide", "empty slot"), T(spec[1], spec[2])))
    elseif cash then
        Mark(cash, 1, 0.82, 0, "|TInterface\\MoneyFrame\\UI-GoldIcon:18:18|t")
        CQ.Print(string.format(T("Aucune récompense ne t'améliore : prends %s pour la vendre, c'est la plus chère (%s).",
            "No reward is an upgrade: take %s to sell it, it's worth the most (%s)."), links[cash], CQ.Money(cashPrice)))
    end
end
CQ.AdviseReward = function() adviceTries = 0 safe("récompense", AdviseReward) end
CQ.On("QUEST_COMPLETE", CQ.AdviseReward)
CQ.On("QUEST_FINISHED", function() Mark(nil) end)

if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip)
        if tip ~= GameTooltip and tip ~= ItemRefTooltip then return end
        local ok, _, link = pcall(tip.GetItem, tip)
        if ok and type(link) == "string" then safe("score", AddLines, tip, link) end
    end)
end

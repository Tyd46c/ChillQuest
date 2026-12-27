-- ChillQuest - petites alertes pour ne rien découvrir trop tard : équipement presque cassé, sacs presque
-- pleins, munitions et réactifs de classe qui manquent, eau / nourriture / gemmes du mage ; et une photo d'écran à chaque niveau gagné.
-- Chaque alerte ne sonne qu'au moment où on passe le seuil (pas en boucle), et revient après réparation,
-- vidage des sacs ou achat.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, Print, On, Toast = CQ.T, CQ.Print, CQ.On, CQ.Toast
local DB
CQ.UseDB(function(db) DB = db end)

local function Say(msg)
    Print(msg)
    Toast(msg)
    if DB and DB.sound and PlaySound then pcall(PlaySound, 8959) end    -- petit son d'alerte du jeu
end

------------------------------------------------------------------ usure de l'équipement
local WORN, BROKEN = 20, 5          -- en %
local wornState                     -- nil (pas encore lu), "ok", "worn", "broken"

local function LowestDurability()
    if not GetInventoryItemDurability then return nil end
    local low
    for slot = 1, 18 do
        local ok, cur, max = pcall(GetInventoryItemDurability, slot)
        if ok and type(cur) == "number" and type(max) == "number" and max > 0 then
            local pct = cur * 100 / max
            if not low or pct < low then low = pct end
        end
    end
    return low
end

local function CheckDurability()
    if not (DB and DB.alerts.durability) then return end
    local low = LowestDurability()
    if not low then return end
    local state = (low <= BROKEN and "broken") or (low <= WORN and "worn") or "ok"
    if state ~= wornState and state ~= "ok" and (wornState ~= "broken" or state == "broken") then
        if state == "broken" then
            Say("|cffff5555" .. string.format(T("Équipement presque cassé (%d %%) : va réparer !",
                "Gear almost broken (%d%%): go and repair!"), math.floor(low)) .. "|r")
        else
            Say("|cffffd100" .. string.format(T("Équipement usé (%d %%) : pense à réparer.",
                "Gear worn (%d%%): remember to repair."), math.floor(low)) .. "|r")
        end
    end
    wornState = state
end
On("UPDATE_INVENTORY_DURABILITY", CheckDurability)

------------------------------------------------------------------ sacs presque pleins
local FEW = 2
local bagState                      -- nil, "ok", "few", "full"

local function CheckBags()
    if not (DB and DB.alerts.bags and CQ.FreeBagSlots) then return end
    local free = CQ.FreeBagSlots()
    local state = (free == 0 and "full") or (free <= FEW and "few") or "ok"
    if state ~= bagState and state ~= "ok" and (bagState ~= "full" or state == "full") then
        if state == "full" then
            Say("|cffff5555" .. T("Sacs pleins : le butin ne rentrera plus.", "Bags full: loot won't fit any more.") .. "|r")
        else
            Say("|cffffd100" .. string.format(T("Sacs presque pleins : %d place(s) libre(s).",
                "Bags almost full: %d free slot(s)."), free) .. "|r")
        end
    end
    bagState = state
end
On("BAG_UPDATE_DELAYED", CheckBags)

------------------------------------------------------------------ munitions et réactifs
-- réactifs de classe : { objet, seuil } ; on ne prévient que pour un objet déjà porté une fois
-- (DB.alerts.seen) : un personnage qui n'a pas encore le sort n'est pas dérangé
local REAGENTS = {
    WARLOCK = { { 6265, 2 } },                                      -- fragment d'âme
    MAGE    = { { 17031, 1 }, { 17032, 1 }, { 17020, 5 } },         -- runes de téléportation et de portail, poudre arcanique
    ROGUE   = { { 5140, 3 } },                                      -- poudre éclipsante (Disparition)
    PRIEST  = { { 17028, 3 }, { 17029, 3 } },                       -- bougies (Prière de robustesse / d'esprit)
    PALADIN = { { 17033, 1 }, { 21177, 20 } },                      -- symbole de divinité, symbole des rois
    SHAMAN  = { { 17030, 1 } },                                     -- ankh (Réincarnation)
    DRUID   = { { 17034, 1 }, { 17035, 1 }, { 17036, 1 }, { 17037, 1 }, { 17038, 1 },   -- graines (Renaissance)
                { 17021, 5 }, { 17026, 5 } },                       -- baies et racines (Don du fauve)
}
local AMMO_FEW = 200
local lowItems = {}                 -- lowItems[objet] = true : déjà prévenu, en attendant le réapprovisionnement
local ammoLow

local function Count(id)
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not fn then return 0 end
    local ok, n = pcall(fn, id)
    return (ok and tonumber(n)) or 0
end

local function ItemName(id)
    local fn = (C_Item and C_Item.GetItemNameByID) or (GetItemInfo and function(i) return (GetItemInfo(i)) end)
    local ok, name = pcall(fn or function() end, id)
    return (ok and type(name) == "string" and name) or ("#" .. id)
end

local function AmmoCount()
    local slot = 0
    if GetInventorySlotInfo then
        local ok, s = pcall(GetInventorySlotInfo, "AmmoSlot")
        if ok and type(s) == "number" then slot = s end
    end
    if not (GetInventoryItemID and GetInventoryItemCount) then return nil end
    local okI, item = pcall(GetInventoryItemID, "player", slot)
    if not (okI and item) then return nil end                       -- pas de munitions équipées
    local okC, n = pcall(GetInventoryItemCount, "player", slot)
    return okC and tonumber(n) or nil
end

local function CheckReagents()
    if not (DB and DB.alerts.reagents) then return end
    local _, class = UnitClass("player")
    for _, r in ipairs(REAGENTS[class] or {}) do
        local id, few = r[1], r[2]
        local n = Count(id)
        if n > few then
            DB.alerts.seen[id] = true
            lowItems[id] = nil
        elseif DB.alerts.seen[id] and not lowItems[id] then
            lowItems[id] = true
            Say("|cffffd100" .. string.format(T("Il te reste %d %s : pense à en racheter.",
                "Only %d %s left: remember to buy more."), n, ItemName(id)) .. "|r")
        end
    end
    if class == "HUNTER" then
        local n = AmmoCount()
        if n and n > AMMO_FEW then
            ammoLow = nil
        elseif n and not ammoLow then
            ammoLow = true
            Say("|cffffd100" .. string.format(T("Plus que %d munitions : pense à en racheter.",
                "Only %d rounds of ammo left: remember to buy more."), n) .. "|r")
        end
    end
end
On("BAG_UPDATE_DELAYED", CheckReagents)
On("UNIT_INVENTORY_CHANGED", function(unit) if unit == "player" then CheckReagents() end end)

------------------------------------------------------------------ provisions du mage
-- eau et nourriture invoquées (tous les rangs) et gemmes de mana. Seulement pour un mage qui connaît le
-- sort (ou qui en a déjà porté) ; jamais en combat (vérifié à la sortie) ; et un rappel en quittant une
-- ville ou une auberge s'il est à court, pour invoquer avant de partir.
local WATER = { 5350, 2288, 2136, 3772, 8077, 8078, 8079 }
local FOOD = { 5349, 1113, 1114, 1487, 8075, 8076 }
local WATER_SPELL, FOOD_SPELL = 5504, 587
local GEMS = {                      -- { objet, sort qui l'invoque, nom fr, nom en, sort fr, sort en }
    { 5514, 759, "Agate de mana", "Mana Agate", "Invocation d'une agate de mana", "Conjure Mana Agate" },
    { 5513, 3552, "Jade de mana", "Mana Jade", "Invocation d'une jade de mana", "Conjure Mana Jade" },
    { 8007, 10053, "Citrine de mana", "Mana Citrine", "Invocation d'une citrine de mana", "Conjure Mana Citrine" },
    { 8008, 10054, "Rubis de mana", "Mana Ruby", "Invocation d'un rubis de mana", "Conjure Mana Ruby" },
}
local SUPPLY_LOW = 10              -- seuil par défaut ; réglable : DB.alerts.waterMin / foodMin
local supplyState = {}              -- supplyState.water / .food : "ok", "low", "empty" ; .gemCount : gemmes manquantes

local function KnowsSpell(id)
    for _, fn in ipairs({ IsPlayerSpell, IsSpellKnown }) do
        if fn then
            local ok, known = pcall(fn, id)
            if ok and known then return true end
        end
    end
    return false
end

-- Forever (vu le 20/12) : le numéro du sort ne suffit pas toujours (gemmes jamais signalées alors que le
-- mage connaît le sort) ; le nom du sort, lu dans le grimoire, sert de repli
local function KnowsSpellName(name)
    if type(name) ~= "string" or name == "" then return false end
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        if ok and info ~= nil then return true end
    end
    if GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, name)
        if ok and n ~= nil then return true end
    end
    return false
end

local function CountAll(ids)
    local n = 0
    for _, id in ipairs(ids) do n = n + Count(id) end
    return n
end

-- ce qui manque maintenant : liste de textes (vide = tout va bien) ; states = état de chaque provision
local function MageSupplies()
    local _, class = UnitClass("player")
    if class ~= "MAGE" then return {}, { gemCount = 0 } end
    local lines, states = {}, {}
    for _, s in ipairs({
        { "water", WATER, WATER_SPELL, "Eau invoquée", "Conjured water" },
        { "food", FOOD, FOOD_SPELL, "Nourriture invoquée", "Conjured food" },
    }) do
        local key, ids, spell = s[1], s[2], s[3]
        local n = CountAll(ids)
        if n > 0 then DB.alerts.seen[key] = true end
        if KnowsSpell(spell) or DB.alerts.seen[key] then
            local min = DB.alerts[key .. "Min"] or SUPPLY_LOW
            local state = (n == 0 and "empty") or (n < min and "low") or "ok"
            states[key] = state
            if state == "empty" then
                lines[#lines + 1] = string.format(T("%s : plus rien !", "%s: none left!"), T(s[4], s[5]))
            elseif state == "low" then
                lines[#lines + 1] = string.format(T("%s : plus que %d.", "%s: only %d left."), T(s[4], s[5]), n)
            end
        end
    end
    local missing = {}
    for _, g in ipairs(GEMS) do
        -- connu par le numéro, par le nom, ou déjà porté une fois (comme l'eau et la nourriture)
        local n = Count(g[1])
        if n > 0 then DB.alerts.seen["gem" .. g[1]] = true end
        local known = KnowsSpell(g[2]) or DB.alerts.seen["gem" .. g[1]] or KnowsSpellName(T(g[5], g[6]))
        if known and n == 0 then missing[#missing + 1] = T(g[3], g[4]) end
    end
    states.gemCount = #missing
    if #missing > 0 then
        lines[#lines + 1] = string.format(T("Gemme de mana à invoquer : %s.", "Mana gem to conjure: %s."),
            table.concat(missing, ", "))
    end
    return lines, states
end

-- pour la carte des réserves (Extras.lua) : { spell, item (icône), count (nil : gemme), name }
CQ.MageMissing = function()
    local out = {}
    local _, class = UnitClass("player")
    if not (DB and DB.alerts.mage and class == "MAGE") then return out end
    for _, s in ipairs({
        { "water", WATER, WATER_SPELL, "Eau invoquée", "Conjured water" },
        { "food", FOOD, FOOD_SPELL, "Nourriture invoquée", "Conjured food" },
    }) do
        local n = CountAll(s[2])
        if KnowsSpell(s[3]) and n < (DB.alerts[s[1] .. "Min"] or SUPPLY_LOW) then
            out[#out + 1] = { spell = s[3], count = n, name = T(s[4], s[5]) }
        end
    end
    for _, g in ipairs(GEMS) do
        if Count(g[1]) == 0 and (KnowsSpell(g[2]) or KnowsSpellName(T(g[5], g[6]))) then
            out[#out + 1] = { spell = g[2], spellName = T(g[5], g[6]), item = g[1], name = T(g[3], g[4]) }
        end
    end
    return out
end

local RANK = { ok = 0, low = 1, empty = 2 }
local function CheckMage()
    if not (DB and DB.alerts.mage) then return end
    if InCombatLockdown and InCombatLockdown() then return end       -- revu à la sortie du combat
    local _, states = MageSupplies()
    local worse = {}
    for _, key in ipairs({ "water", "food" }) do
        local new, old = states[key], supplyState[key]
        if new and new ~= "ok" and (old == nil or RANK[new] > RANK[old]) then worse[#worse + 1] = key end
        supplyState[key] = new
    end
    local gemsWorse = states.gemCount > (supplyState.gemCount or 0)       -- une gemme de plus vient de manquer
    supplyState.gemCount = states.gemCount
    if #worse == 0 and not gemsWorse then return end
    if CQ.SupplyCard and CQ.SupplyCard() then return end       -- la carte à icônes le montre déjà
    local lines = MageSupplies()
    Say("|cffffd100" .. table.concat(lines, " ") .. "|r")
end
On("BAG_UPDATE_DELAYED", CheckMage)
On("PLAYER_REGEN_ENABLED", CheckMage)
On("SPELLS_CHANGED", function() C_Timer.After(1, function() CQ.safe("alertes", CheckMage) end) end)

-- en quittant une ville ou une auberge : rappel s'il manque quelque chose (au plus toutes les 10 minutes)
local wasResting, lastLeave = nil, -1e9
On("PLAYER_UPDATE_RESTING", function()
    if not IsResting then return end
    local now = IsResting() and true or false
    if wasResting and not now and DB and DB.alerts.mage and GetTime() - lastLeave > 600 then
        local lines = MageSupplies()
        if #lines > 0 and not (CQ.SupplyCard and CQ.SupplyCard()) then
            lastLeave = GetTime()
            Say("|cffffd100" .. T("Avant de partir : ", "Before you leave: ") .. table.concat(lines, " ") .. "|r")
        end
    end
    wasResting = now
end)

-- un premier coup d'œil peu après l'arrivée en jeu (le temps que les sacs soient lus)
On("PLAYER_ENTERING_WORLD", function()
    if IsResting then wasResting = IsResting() and true or false end
    C_Timer.After(8, function()
        CQ.safe("alertes", CheckDurability)
        CQ.safe("alertes", CheckBags)
        CQ.safe("alertes", CheckReagents)
        CQ.safe("alertes", CheckMage)
    end)
end)

------------------------------------------------------------------ photo au niveau gagné
On("PLAYER_LEVEL_UP", function(level)
    if not (DB and DB.alerts.shot and Screenshot) then return end
    -- petite attente : l'animation et le message « Niveau gagné » sont sur la photo
    C_Timer.After(1.2, function()
        if pcall(Screenshot) then
            Print(string.format(T("Photo du niveau %s prise (dossier Screenshots du jeu).",
                "Level %s screenshot taken (game's Screenshots folder)."), tostring(level or "?")))
        end
    end)
end)

------------------------------------------------------------------ vie et mana critiques : voyants
-- Deux voyants qui clignotent, comme sur le tableau de bord d'une voiture : potion rouge = vie basse,
-- potion bleue = mana basse. À côté du portrait, déplaçables. Pas pour l'énergie ni la rage (elles bougent
-- sans cesse).
-- Forever (vu le 19/12) : la vie et la mana sont des valeurs « secrètes », même hors combat ; un addon ne
-- peut ni les comparer ni calculer avec. Mais le jeu sait les passer à travers une « courbe » qu'on lui
-- donne : UnitHealthPercent(unité, false, courbe) rend directement la transparence voulue (1 sous le seuil,
-- 0 au-dessus), et SetAlpha l'accepte sans qu'on la lise : c'est le jeu qui allume le voyant (vu en jeu
-- pour la mana). Sur un client où la vie se lit, on compare nous-mêmes.
local LOW_ICONS = {
    health = { icon = "Interface\\Icons\\INV_Potion_54", fr = "Vie basse", en = "Low health" },
    mana = { icon = "Interface\\Icons\\INV_Potion_76", fr = "Mana basse", en = "Low mana" },
}
local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local ICON = 36

local lowHolder = CreateFrame("Frame", "ChillQuestLowIcons", UIParent)
lowHolder:SetSize(ICON * 2 + 6, ICON)
lowHolder:SetFrameStrata("MEDIUM")         -- pas au-dessus de la carte du monde (vu le 21/12)
lowHolder:Hide()

local gates = {}                   -- gates.health / gates.mana : voyant dont la transparence dit s'il est allumé
for i, key in ipairs({ "health", "mana" }) do
    local d = LOW_ICONS[key]
    local gate = CreateFrame("Frame", nil, lowHolder)
    gate:SetSize(ICON, ICON)
    gate:SetPoint("LEFT", (i - 1) * (ICON + 6), 0)
    local f = CreateFrame("Frame", nil, gate)              -- l'intérieur clignote, la transparence reste au voyant
    f:SetAllPoints()
    f.glow = f:CreateTexture(nil, "BACKGROUND")
    f.glow:SetPoint("TOPLEFT", -3, 3)
    f.glow:SetPoint("BOTTOMRIGHT", 3, -3)
    if key == "health" then f.glow:SetColorTexture(1, 0.1, 0.1, 0.9) else f.glow:SetColorTexture(0.2, 0.5, 1, 0.9) end
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints()
    f.icon:SetTexture(d.icon)
    local ag = f:CreateAnimationGroup()
    ag:SetLooping("BOUNCE")
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.2)
    a:SetDuration(0.45)
    a:SetSmoothing("IN_OUT")
    gate.anim, gate.inner = ag, f
    gate:SetAlpha(0)
    gates[key] = gate
end

-- Cadre lumineux autour du portrait (demandé le 20/12) : rouge pour la vie, bleu pour la mana, chacun
-- réglable. Même principe que les voyants : le jeu donne la transparence (valeur peut-être secrète).
-- Le cadre de la vie est à l'extérieur, celui de la mana juste dedans : les deux se voient ensemble.
local borders = {}
local THICK = 3
for i, key in ipairs({ "health", "mana" }) do
    local b = CreateFrame("Frame", nil, UIParent)
    b:SetFrameStrata("MEDIUM")
    b:Hide()
    local inner = CreateFrame("Frame", nil, b)               -- l'intérieur clignote, la transparence reste au cadre
    inner:SetAllPoints()
    local r, g, bl = 1, 0.1, 0.1
    if key == "mana" then r, g, bl = 0.2, 0.5, 1 end
    for _, p in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
                         { "TOPLEFT", "BOTTOMLEFT", false }, { "TOPRIGHT", "BOTTOMRIGHT", false } }) do
        local e = inner:CreateTexture(nil, "OVERLAY")
        e:SetColorTexture(r, g, bl, 0.95)
        e:SetPoint(p[1], inner, p[1])
        e:SetPoint(p[2], inner, p[2])
        if p[3] then e:SetHeight(THICK) else e:SetWidth(THICK) end
    end
    local ag = inner:CreateAnimationGroup()
    ag:SetLooping("BOUNCE")
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.25)
    a:SetDuration(0.45)
    a:SetSmoothing("IN_OUT")
    b.anim, b.out = ag, (i == 1) and (THICK + 2) or 1         -- écart autour du portrait
    b:SetAlpha(0)
    borders[key] = b
end
CQ.LowBorders = borders

local function BorderOn(key)
    local a = DB and DB.alerts
    return a ~= nil and (key == "health" and a.frameHealth or key == "mana" and a.frameMana) or false
end

-- autour du portrait de ChillQuest s'il est affiché, sinon autour de celui du jeu
local function PlaceBorders()
    local p = _G.ChillQuestPlayerFrame
    if not (p and p.IsShown and p:IsShown()) then p = PlayerFrame end
    for key, b in pairs(borders) do
        if p and p.IsShown and p:IsShown() and BorderOn(key) then
            b:ClearAllPoints()
            -- au niveau du portrait, juste devant lui : la carte du monde ouverte le cache avec le
            -- portrait (vu le 21/12 : le cadre bleu restait seul au milieu de la carte)
            if p.GetFrameStrata then b:SetFrameStrata(p:GetFrameStrata() or "MEDIUM") end
            if p.GetFrameLevel then b:SetFrameLevel((p:GetFrameLevel() or 1) + 5) end
            b:SetPoint("TOPLEFT", p, "TOPLEFT", -b.out, b.out)
            b:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", b.out, -b.out)
            if not b:IsShown() then b:Show() b.anim:Play() end
        else
            b.anim:Stop()
            b:Hide()
        end
    end
end

-- place par défaut : à droite du portrait ; ensuite là où le joueur l'a glissé (Alt + glisser, comme le fil)
local function PlaceIcons()
    lowHolder:ClearAllPoints()
    if PlayerFrame and PlayerFrame.IsShown and PlayerFrame:IsShown() then
        lowHolder:SetPoint("LEFT", PlayerFrame, "RIGHT", 6, 0)
    else
        lowHolder:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 240, -40)
    end
end
if CQ.Movable then CQ.Movable(lowHolder, "lowIcons", true) end

local lowRead = { ok = 0, secret = 0 }     -- lectures réussies / refusées par le jeu (pour savoir)

local function Diag()
    local a = DB and DB.alerts
    if not a then return nil end
    a.lowDiag = a.lowDiag or {}
    a.lowDiag.v = 2
    return a.lowDiag
end

-- part en % (0 à 100) ; nil si le jeu ne le dit pas
local function Percent(cur, max)
    local ok, pct = pcall(function()
        local c, m = cur(), max()
        if m and m > 0 then
            local p = c * 100 / m
            if p <= 100 or p > 100 then return p end    -- comparer ici : une valeur « secrète » échoue dans le pcall
        end
    end)
    local diag = Diag()
    if ok then
        if pct then lowRead.ok = lowRead.ok + 1 if diag then diag.ok = (diag.ok or 0) + 1 end end
        return pct
    end
    lowRead.secret = lowRead.secret + 1
    if diag then diag.secret = (diag.secret or 0) + 1 diag.err = tostring(pct):sub(1, 200) end
    return nil
end

local function CurveMode()
    return UnitHealthPercent ~= nil and C_CurveUtil ~= nil and C_CurveUtil.CreateCurve ~= nil
end

-- 1 sous le seuil, 0 au-dessus. On ne sait pas si le jeu compte de 0 à 1 ou de 0 à 100 : la courbe
-- couvre les deux (de 0 à 1 : seuil t ; au-delà de 1 : seuil 100 t).
local function MakeCurve(pct)
    local t = pct / 100
    local c = C_CurveUtil.CreateCurve()
    if c.SetType and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step then
        pcall(c.SetType, c, Enum.LuaCurveType.Step)
    end
    for _, p in ipairs({ { 0, 1 }, { t, 1 }, { t + 0.0001, 0 }, { 1, 0 }, { 1.0001, 1 }, { pct, 1 },
                         { pct + 0.01, 0 }, { 100, 0 } }) do
        c:AddPoint(p[1], p[2])
    end
    return c
end
local curves, curveSeen = {}, {}

local function Threshold(key)
    return key == "health" and (DB.alerts.lowHealth or 30) or (DB.alerts.lowMana or 20)
end

-- transparence du voyant : la valeur (peut-être secrète) donnée par le jeu, ou 1 / 0 si on sait lire
local function Light(key)
    if CurveMode() then
        local pct = Threshold(key)
        if curveSeen[key] ~= pct then curves[key] = MakeCurve(pct) curveSeen[key] = pct end
        local ok, err = pcall(function()
            local v
            if key == "health" then v = UnitHealthPercent("player", false, curves[key])
            else v = UnitPowerPercent("player", MANA, false, curves[key]) end
            gates[key]:SetAlpha(v)
            borders[key]:SetAlpha(v)
        end)
        local diag = Diag()
        if diag then
            diag.mode = "courbe"
            if ok then diag[key .. "Ok"] = (diag[key .. "Ok"] or 0) + 1 else diag[key .. "Err"] = tostring(err):sub(1, 200) end
        end
        if ok then return end
    end
    local pct
    if key == "health" then
        pct = Percent(function() return UnitHealth("player") end, function() return UnitHealthMax("player") end)
    else
        pct = Percent(function() return UnitPower("player", MANA) end, function() return UnitPowerMax("player", MANA) end)
    end
    local lit = (pct and pct <= Threshold(key)) and 1 or 0
    gates[key]:SetAlpha(lit)
    borders[key]:SetAlpha(lit)
end

local testing = false
local function CheckLow()
    if testing then return end
    local on = DB and DB.alerts.low and not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))
    if not on then
        for _, g in pairs(gates) do g.anim:Stop() end
        lowHolder:Hide()
        for _, b in pairs(borders) do b.anim:Stop() b:Hide() end
        return
    end
    PlaceBorders()
    if DB.alerts.lowIcons == false then                    -- voyants éteints : seulement les cadres
        for _, g in pairs(gates) do g.anim:Stop() end
        lowHolder:Hide()
    elseif not lowHolder:IsShown() then
        if not (DB.pos and DB.pos.lowIcons) then PlaceIcons() end
        lowHolder:Show()
        for _, g in pairs(gates) do g.anim:Play() end
    end
    Light("health")
    Light("mana")
end

-- /chill alertes test : les deux voyants s'allument 15 secondes, pour voir où ils sont et les placer
local function TestFlash()
    testing = true
    if not (DB.pos and DB.pos.lowIcons) then PlaceIcons() end
    lowHolder:Show()
    for _, g in pairs(gates) do g:SetAlpha(1) g.anim:Play() end
    PlaceBorders()
    for _, b in pairs(borders) do b:SetAlpha(1) end
    Print(T("Test : les voyants vie (rouge) et mana (bleu) clignotent 15 secondes : Alt + glisser pour les placer où tu veux.",
        "Test: the health (red) and mana (blue) lights flash for 15 seconds: Alt + drag to place them where you like."))
    C_Timer.After(15, function()
        testing = false
        lowHolder:Hide()
        CQ.safe("vie basse", CheckLow)
    end)
end

local lowWatch = CreateFrame("Frame")
for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
    if lowWatch.RegisterUnitEvent then lowWatch:RegisterUnitEvent(e, "player") else lowWatch:RegisterEvent(e) end
end
lowWatch:SetScript("OnEvent", CQ.Auto(function(_, _, unit) if unit == "player" then CQ.safe("vie basse", CheckLow) end end))
On("PLAYER_ENTERING_WORLD", function() CQ.safe("vie basse", CheckLow) end)
On("PLAYER_DEAD", function() CQ.safe("vie basse", CheckLow) end)
On("PLAYER_ALIVE", function() CQ.safe("vie basse", CheckLow) end)

------------------------------------------------------------------ debuffs qu'on peut retirer
-- Un poison, une maladie, une malédiction ou un effet magique arrive sur toi : message, son et grand
-- texte, avec le type (couleur du jeu) et « tu peux le retirer » si ta classe le sait. Un seul rappel
-- par debuff toutes les 20 s (les mobs qui empoisonnent à chaque coup ne font pas sonner en boucle).
-- Le jeu peut cacher ces informations (valeurs « secrètes », en combat surtout) : on ne dit alors rien.
local DEBUFF_AGAIN = 20
local DEBUFF_SETTLE = 5            -- secondes de calme après un écran de chargement
local debuffSeen, debuffQuiet = {}, 0
local debuffDone, debuffCount = {}, 0   -- [auraInstanceID] = déjà annoncé
local DISPEL_NAMES = {
    Magic = { "Magie", "Magic" }, Curse = { "Malédiction", "Curse" },
    Disease = { "Maladie", "Disease" }, Poison = { "Poison", "Poison" },
}
local DISPEL_COLORS = {            -- si le jeu ne donne pas DebuffTypeColor
    Magic = { 0.2, 0.6, 1 }, Curse = { 0.6, 0, 1 }, Disease = { 0.6, 0.4, 0 }, Poison = { 0, 0.6, 0 },
}
local CAN_DISPEL = {               -- ce que chaque classe sait retirer sur elle-même (sorts de base)
    PALADIN = { Magic = true, Poison = true, Disease = true },
    PRIEST = { Magic = true, Disease = true },
    DRUID = { Curse = true, Poison = true },
    MAGE = { Curse = true },
    SHAMAN = { Poison = true, Disease = true },
}

local Plain = CQ.Plain                 -- valeur lisible (ni « secrète » ni interdite) : ChillQuest.lua

local function ConsiderDebuff(aura)
    if type(aura) ~= "table" then return end
    local harmful, kind, name = aura.isHarmful, aura.dispelName, aura.name
    if not (Plain(harmful) and harmful == true) then return end
    if not (Plain(kind) and type(kind) == "string" and DISPEL_NAMES[kind]) then return end
    if not (Plain(name) and type(name) == "string" and name ~= "") then return end
    local now = GetTime()
    local id = aura.auraInstanceID
    if not (Plain(id) and type(id) == "number") then id = nil end
    if id and debuffDone[id] then return end                          -- déjà annoncé (lecture directe)
    if debuffSeen[name] and now - debuffSeen[name] < DEBUFF_AGAIN then return end
    debuffSeen[name] = now
    if id then
        debuffCount = debuffCount + 1
        if debuffCount > 200 then debuffDone, debuffCount = {}, 1 end
        debuffDone[id] = true
    end
    local c = (DebuffTypeColor and DebuffTypeColor[kind]) or nil
    local r, g, b
    if c and c.r then r, g, b = c.r, c.g, c.b else r, g, b = unpack(DISPEL_COLORS[kind]) end
    local label = string.format("|cff%02x%02x%02x%s|r", r * 255, g * 255, b * 255, T(DISPEL_NAMES[kind][1], DISPEL_NAMES[kind][2]))
    local msg = string.format("%s : %s", label, name)
    local _, class = UnitClass("player")
    if CAN_DISPEL[class] and CAN_DISPEL[class][kind] then
        msg = msg .. T(" (tu peux le retirer)", " (you can remove it)")
    end
    Say(msg)
end

local debuffWatch = CreateFrame("Frame")
if debuffWatch.RegisterUnitEvent then debuffWatch:RegisterUnitEvent("UNIT_AURA", "player") else debuffWatch:RegisterEvent("UNIT_AURA") end
debuffWatch:SetScript("OnEvent", CQ.Auto(function(_, _, unit, info)
    if unit ~= "player" or not (DB and DB.alerts.debuffs) or GetTime() < debuffQuiet then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
    -- l'événement dit ce qui vient d'arriver ; en combat, le jeu le cache souvent (valeurs « secrètes ») :
    -- on lit alors directement tes debuffs (chacun n'est annoncé qu'une fois)
    local full, added
    if type(info) == "table" and Plain(info) then
        local ok, f, a = pcall(function() return info.isFullUpdate, info.addedAuras end)
        if ok then full, added = f, a end
    end
    if Plain(full) and full == true then return end                   -- tout recompté : rien de nouveau
    if Plain(added) and type(added) == "table" then
        for _, aura in ipairs(added) do pcall(ConsiderDebuff, aura) end
        return
    end
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return end
    for i = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HARMFUL")
        if not ok or not Plain(aura) or type(aura) ~= "table" then break end
        pcall(ConsiderDebuff, aura)
    end
end))
On("PLAYER_ENTERING_WORLD", function() debuffQuiet = GetTime() + DEBUFF_SETTLE end)

------------------------------------------------------------------ commande /chill alertes
local KEYS = {
    usure = "durability", durability = "durability", reparer = "durability",
    sacs = "bags", sac = "bags", bags = "bags",
    reactifs = "reagents", munitions = "reagents", reagents = "reagents", ammo = "reagents",
    photo = "shot", screenshot = "shot", shot = "shot",
    mage = "mage", eau = "mage", water = "mage", gemmes = "mage", gems = "mage",
    vie = "low", mana = "low", health = "low", low = "low", critique = "low",
    debuffs = "debuffs", debuff = "debuffs", poison = "debuffs",
}
local NAMES = {
    durability = { "usure de l'équipement", "gear wear" }, bags = { "sacs presque pleins", "bags almost full" },
    reagents = { "munitions et réactifs", "ammo and reagents" }, shot = { "photo au niveau gagné", "level-up screenshot" },
    mage = { "provisions du mage (eau, nourriture, gemmes)", "mage supplies (water, food, gems)" },
    low = { "vie et mana critiques (voyants qui clignotent)", "critical health and mana (flashing lights)" },
    debuffs = { "debuffs (poison, maladie, malédiction, magie)", "debuffs (poison, disease, curse, magic)" },
}
local ORDER = { "durability", "bags", "reagents", "mage", "low", "debuffs", "shot" }

local function AlertsCommand(arg)
    local key = KEYS[(arg or ""):lower()]
    if (arg or ""):lower() == "test" then
        TestFlash()
        return
    end
    if key then
        DB.alerts[key] = not DB.alerts[key]
        if key == "durability" then wornState = nil end
        if key == "bags" then bagState = nil end
        if key == "mage" then supplyState = {} end
        if key == "low" then CheckLow() end
    elseif arg and arg ~= "" then
        Print(T("Alertes : /chill alertes [usure | sacs | reactifs | mage | vie | debuffs | photo] (allume ou éteint).",
            "Alerts: /chill alerts [durability | bags | reagents | mage | health | debuffs | screenshot] (turns on or off)."))
    end
    for _, k in ipairs(ORDER) do
        Print(string.format("  %s : %s", T(NAMES[k][1], NAMES[k][2]),
            DB.alerts[k] and ("|cff55ff55" .. T("oui", "on") .. "|r") or ("|cffff5555" .. T("non", "off") .. "|r")))
    end
    if lowRead.secret > 0 then             -- le jeu a caché la vie ou la mana : on le dit franchement
        Print("|cffff9900" .. string.format(T("Vie / mana : le jeu en a caché %d lecture(s) sur %d (en combat ?) : les voyants ne peuvent pas s'allumer à ces moments-là.",
            "Health / mana: the game hid %d reading(s) out of %d (in combat?): the lights can't flash at those times."),
            lowRead.secret, lowRead.secret + lowRead.ok) .. "|r")
    end
end
CQ.AlertsCommand = AlertsCommand
CQ.CheckAlerts = function() CheckDurability() CheckBags() CheckReagents() CheckMage() end
CQ.MageSupplies, CQ.CheckLow, CQ.LowGates = MageSupplies, CheckLow, gates

-- ChillQuest - petites alertes pour ne rien découvrir trop tard : équipement presque cassé, sacs presque
-- pleins, munitions et réactifs de classe qui manquent, eau / nourriture / gemmes du mage ; et une photo d'écran à chaque niveau gagné.
-- Chaque alerte ne sonne qu'au moment où on passe le seuil (pas en boucle), et revient après réparation,
-- vidage des sacs ou achat.
local ADDON, CQ = ...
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
local GEMS = {                      -- { objet, sort qui l'invoque, nom fr, nom en }
    { 5514, 759, "Agate de mana", "Mana Agate" },
    { 5513, 3552, "Jade de mana", "Mana Jade" },
    { 8007, 10053, "Citrine de mana", "Mana Citrine" },
    { 8008, 10054, "Rubis de mana", "Mana Ruby" },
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
        if KnowsSpell(g[2]) and Count(g[1]) == 0 then missing[#missing + 1] = T(g[3], g[4]) end
    end
    states.gemCount = #missing
    if #missing > 0 then
        lines[#lines + 1] = string.format(T("Gemme de mana à invoquer : %s.", "Mana gem to conjure: %s."),
            table.concat(missing, ", "))
    end
    return lines, states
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
        if #lines > 0 then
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

------------------------------------------------------------------ vie et mana critiques : cadre qui clignote
-- Un cadre rouge (vie) ou bleu (mana) clignote autour de ton portrait sous le seuil. Pas pour l'énergie ni
-- la rage (elles bougent sans cesse). Sur Forever, le jeu peut cacher la vie aux addons en combat (valeurs
-- « secrètes ») : si on ne peut pas la lire, on ne montre rien et on le note (/chill alertes vie).
local flash = CreateFrame("Frame", "ChillQuestLowFlash", UIParent)
flash:SetFrameStrata("HIGH")
flash:Hide()
flash.edges = {}
for _, s in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" },
                     { "TOPRIGHT", "BOTTOMRIGHT" } }) do
    local t = flash:CreateTexture(nil, "OVERLAY")
    t:SetPoint(s[1])
    t:SetPoint(s[2])
    if s[1] == "TOPLEFT" and s[2] == "BOTTOMLEFT" or s[1] == "TOPRIGHT" then t:SetWidth(4) else t:SetHeight(4) end
    flash.edges[#flash.edges + 1] = t
end
flash.fill = flash:CreateTexture(nil, "BACKGROUND")
flash.fill:SetAllPoints()
flash.anim = flash:CreateAnimationGroup()
flash.anim:SetLooping("BOUNCE")
do
    local a = flash.anim:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.15)
    a:SetDuration(0.45)
    a:SetSmoothing("IN_OUT")
end

local lowRead = { ok = 0, secret = 0 }     -- lectures réussies / refusées par le jeu (pour savoir)

-- part en % (0 à 100) ; nil si le jeu ne le dit pas
local function Percent(cur, max)
    local ok, pct = pcall(function()
        local c, m = cur(), max()
        if m and m > 0 then
            local p = c * 100 / m
            if p <= 100 or p > 100 then return p end    -- comparer ici : une valeur « secrète » échoue dans le pcall
        end
    end)
    -- relevé gardé dans la sauvegarde (ChillQuestDB.alerts.lowDiag), pour comprendre à distance
    local diag = DB and DB.alerts
    if diag then
        diag.lowDiag = diag.lowDiag or {}
        diag = diag.lowDiag
        diag.v = 1
    end
    if ok then
        if pct then
            lowRead.ok = lowRead.ok + 1
            if diag then diag.ok = (diag.ok or 0) + 1 diag.last = math.floor(pct) end
        elseif diag then
            diag.empty = (diag.empty or 0) + 1                       -- lu, mais maximum à 0 ou absent
        end
        return pct
    end
    lowRead.secret = lowRead.secret + 1
    if diag then diag.secret = (diag.secret or 0) + 1 diag.err = tostring(pct):sub(1, 200) end
    return nil
end

local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local lowState                     -- nil, "health", "mana"

-- Forever (vu le 19/12) : la vie et la mana sont des valeurs « secrètes », même hors combat ; un addon ne
-- peut ni les comparer ni calculer avec. Mais le jeu sait les passer à travers une « courbe » qu'on lui
-- donne : UnitHealthPercent(unité, false, courbe) rend directement la transparence voulue (1 sous le seuil,
-- 0 au-dessus), et SetAlpha l'accepte sans qu'on la lise. C'est le jeu qui décide si le cadre se voit.
local gates = {}                   -- gates.health / gates.mana : cadre dont la transparence suit la courbe
local curves = {}                  -- curves.health / curves.mana, refaites quand le seuil change
local curveSeen = {}               -- seuil de chaque courbe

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

local function NewGate(r, g, b)
    local gate = CreateFrame("Frame", nil, UIParent)
    gate:SetFrameStrata("HIGH")
    local f = CreateFrame("Frame", nil, gate)
    f:SetAllPoints()
    for _, s in ipairs({ { "TOPLEFT", "TOPRIGHT", "h" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "h" },
                         { "TOPLEFT", "BOTTOMLEFT", "w" }, { "TOPRIGHT", "BOTTOMRIGHT", "w" } }) do
        local tx = f:CreateTexture(nil, "OVERLAY")
        tx:SetPoint(s[1])
        tx:SetPoint(s[2])
        if s[3] == "w" then tx:SetWidth(4) else tx:SetHeight(4) end
        tx:SetColorTexture(r, g, b, 0.95)
    end
    local fill = f:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(r, g, b, 0.18)
    local ag = f:CreateAnimationGroup()          -- le clignotement, sur le cadre intérieur
    ag:SetLooping("BOUNCE")
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.15)
    a:SetDuration(0.45)
    a:SetSmoothing("IN_OUT")
    gate.anim = ag
    gate:SetAlpha(0)
    gate:Hide()
    return gate
end

local function PlaceOn(frame)
    frame:ClearAllPoints()
    if PlayerFrame and PlayerFrame.IsShown and PlayerFrame:IsShown() then
        frame:SetPoint("TOPLEFT", PlayerFrame, "TOPLEFT", -4, 4)
        frame:SetPoint("BOTTOMRIGHT", PlayerFrame, "BOTTOMRIGHT", 4, -4)
    else
        frame:SetSize(220, 80)
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -20)
    end
end

local function CurveUpdate()
    local on = DB and DB.alerts.low and not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))
    local diag = DB and DB.alerts
    if diag then diag.lowDiag = diag.lowDiag or {} diag = diag.lowDiag diag.mode = "courbe" end
    for _, key in ipairs({ "mana", "health" }) do       -- vie en dernier : dessinée par-dessus
        local gate = gates[key]
        if not gate then
            gate = key == "health" and NewGate(1, 0.1, 0.1) or NewGate(0.2, 0.5, 1)
            gates[key] = gate
        end
        if not on then
            gate.anim:Stop()
            gate:Hide()
        else
            local pct = key == "health" and (DB.alerts.lowHealth or 30) or (DB.alerts.lowMana or 20)
            if curveSeen[key] ~= pct then curves[key] = MakeCurve(pct) curveSeen[key] = pct end
            local ok, err = pcall(function()
                local v
                if key == "health" then v = UnitHealthPercent("player", false, curves[key])
                else v = UnitPowerPercent("player", MANA, false, curves[key]) end
                gate:SetAlpha(v)
            end)
            if ok then
                if not gate:IsShown() then PlaceOn(gate) gate:Show() gate.anim:Play() end
                if diag then diag.curveOk = (diag.curveOk or 0) + 1 end
            else
                gate:Hide()
                if diag then diag.curveErr = tostring(err):sub(1, 200) end
            end
        end
    end
end

local function CheckLow()
    if CurveMode() then CurveUpdate() return end
    local state
    if DB and DB.alerts.low and not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then
        local hp = Percent(function() return UnitHealth("player") end, function() return UnitHealthMax("player") end)
        if DB.alerts.lowDiag then
            DB.alerts.lowDiag.hp = hp and math.floor(hp) or "?"
            DB.alerts.lowDiag.combat = (InCombatLockdown and InCombatLockdown()) and true or false
        end
        if hp and hp <= (DB.alerts.lowHealth or 30) then
            state = "health"
        else
            local mp = Percent(function() return UnitPower("player", MANA) end,
                function() return UnitPowerMax("player", MANA) end)
            if mp and mp <= (DB.alerts.lowMana or 20) then state = "mana" end
        end
    end
    if state == lowState then return end
    lowState = state
    if not state then
        flash.anim:Stop()
        flash:Hide()
        return
    end
    local r, g, b = 1, 0.1, 0.1
    if state == "mana" then r, g, b = 0.2, 0.5, 1 end
    for _, t in ipairs(flash.edges) do t:SetColorTexture(r, g, b, 0.95) end
    flash.fill:SetColorTexture(r, g, b, 0.18)
    local target = PlayerFrame
    flash:ClearAllPoints()
    if target and target.IsShown and target:IsShown() then
        flash:SetPoint("TOPLEFT", target, "TOPLEFT", -4, 4)
        flash:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 4, -4)
    else
        flash:SetSize(220, 80)
        flash:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -20)
    end
    flash:Show()
    flash.anim:Play()
    if DB.alerts.lowDiag then DB.alerts.lowDiag.shown = (DB.alerts.lowDiag.shown or 0) + 1 end
end

-- /chill alertes test : le cadre rouge clignote 4 secondes, pour voir où il est et s'il se voit
local function TestFlash()
    lowState = nil
    local saved = DB.alerts.lowHealth
    DB.alerts.lowHealth = 101
    local okRead = pcall(CheckLow)
    DB.alerts.lowHealth = saved
    if not flash:IsShown() then                         -- la vie n'a pas pu être lue : on le montre quand même
        for _, t in ipairs(flash.edges) do t:SetColorTexture(1, 0.1, 0.1, 0.95) end
        flash.fill:SetColorTexture(1, 0.1, 0.1, 0.18)
        flash:ClearAllPoints()
        if PlayerFrame and PlayerFrame:IsShown() then
            flash:SetPoint("TOPLEFT", PlayerFrame, "TOPLEFT", -4, 4)
            flash:SetPoint("BOTTOMRIGHT", PlayerFrame, "BOTTOMRIGHT", 4, -4)
        else
            flash:SetSize(220, 80)
            flash:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -20)
        end
        flash:Show()
        flash.anim:Play()
        if CurveMode() then
            Print(T("Test : le cadre clignote 4 secondes autour de ton portrait.", "Test: the frame flashes for 4 seconds around your portrait."))
        else
            Print("|cffff9900" .. T("Test : ta vie n'a pas pu être lue (le jeu la cache ?). Le cadre est montré quand même.",
                "Test: your health could not be read (hidden by the game?). The frame is shown anyway.") .. "|r")
        end
    else
        Print(T("Test : le cadre clignote 4 secondes autour de ton portrait.", "Test: the frame flashes for 4 seconds around your portrait."))
    end
    C_Timer.After(4, function()
        lowState = nil
        flash.anim:Stop()
        flash:Hide()
        CQ.safe("vie basse", CheckLow)
    end)
    return okRead
end

local lowWatch = CreateFrame("Frame")
for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
    if lowWatch.RegisterUnitEvent then lowWatch:RegisterUnitEvent(e, "player") else lowWatch:RegisterEvent(e) end
end
lowWatch:SetScript("OnEvent", function(_, _, unit) if unit == "player" then CQ.safe("vie basse", CheckLow) end end)
On("PLAYER_ENTERING_WORLD", function() CQ.safe("vie basse", CheckLow) end)
On("PLAYER_DEAD", function() CQ.safe("vie basse", CheckLow) end)
On("PLAYER_ALIVE", function() CQ.safe("vie basse", CheckLow) end)

------------------------------------------------------------------ commande /chill alertes
local KEYS = {
    usure = "durability", durability = "durability", reparer = "durability",
    sacs = "bags", sac = "bags", bags = "bags",
    reactifs = "reagents", munitions = "reagents", reagents = "reagents", ammo = "reagents",
    photo = "shot", screenshot = "shot", shot = "shot",
    mage = "mage", eau = "mage", water = "mage", gemmes = "mage", gems = "mage",
    vie = "low", mana = "low", health = "low", low = "low", critique = "low",
}
local NAMES = {
    durability = { "usure de l'équipement", "gear wear" }, bags = { "sacs presque pleins", "bags almost full" },
    reagents = { "munitions et réactifs", "ammo and reagents" }, shot = { "photo au niveau gagné", "level-up screenshot" },
    mage = { "provisions du mage (eau, nourriture, gemmes)", "mage supplies (water, food, gems)" },
    low = { "vie et mana critiques (cadre qui clignote)", "critical health and mana (flashing frame)" },
}
local ORDER = { "durability", "bags", "reagents", "mage", "low", "shot" }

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
        if key == "low" then lowState = false CheckLow() end
    elseif arg and arg ~= "" then
        Print(T("Alertes : /chill alertes [usure | sacs | reactifs | mage | vie | photo] (allume ou éteint).",
            "Alerts: /chill alerts [durability | bags | reagents | mage | health | screenshot] (turns on or off)."))
    end
    for _, k in ipairs(ORDER) do
        Print(string.format("  %s : %s", T(NAMES[k][1], NAMES[k][2]),
            DB.alerts[k] and ("|cff55ff55" .. T("oui", "on") .. "|r") or ("|cffff5555" .. T("non", "off") .. "|r")))
    end
    if lowRead.secret > 0 then             -- le jeu a caché la vie ou la mana : on le dit franchement
        Print("|cffff9900" .. string.format(T("Vie / mana : le jeu en a caché %d lecture(s) sur %d (en combat ?) : le cadre ne peut pas clignoter à ces moments-là.",
            "Health / mana: the game hid %d reading(s) out of %d (in combat?): the frame can't flash at those times."),
            lowRead.secret, lowRead.secret + lowRead.ok) .. "|r")
    end
end
CQ.AlertsCommand = AlertsCommand
CQ.CheckAlerts = function() CheckDurability() CheckBags() CheckReagents() CheckMage() end
CQ.MageSupplies, CQ.CheckLow, CQ.LowGates = MageSupplies, CheckLow, gates

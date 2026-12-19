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
local SUPPLY_LOW = 10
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
            local state = (n == 0 and "empty") or (n < SUPPLY_LOW and "low") or "ok"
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

------------------------------------------------------------------ commande /chill alertes
local KEYS = {
    usure = "durability", durability = "durability", reparer = "durability",
    sacs = "bags", sac = "bags", bags = "bags",
    reactifs = "reagents", munitions = "reagents", reagents = "reagents", ammo = "reagents",
    photo = "shot", screenshot = "shot", shot = "shot",
    mage = "mage", eau = "mage", water = "mage", gemmes = "mage", gems = "mage",
}
local NAMES = {
    durability = { "usure de l'équipement", "gear wear" }, bags = { "sacs presque pleins", "bags almost full" },
    reagents = { "munitions et réactifs", "ammo and reagents" }, shot = { "photo au niveau gagné", "level-up screenshot" },
    mage = { "provisions du mage (eau, nourriture, gemmes)", "mage supplies (water, food, gems)" },
}
local ORDER = { "durability", "bags", "reagents", "mage", "shot" }

local function AlertsCommand(arg)
    local key = KEYS[(arg or ""):lower()]
    if key then
        DB.alerts[key] = not DB.alerts[key]
        if key == "durability" then wornState = nil end
        if key == "bags" then bagState = nil end
        if key == "mage" then supplyState = {} end
    elseif arg and arg ~= "" then
        Print(T("Alertes : /chill alertes [usure | sacs | reactifs | mage | photo] (allume ou éteint).",
            "Alerts: /chill alerts [durability | bags | reagents | mage | screenshot] (turns on or off)."))
    end
    for _, k in ipairs(ORDER) do
        Print(string.format("  %s : %s", T(NAMES[k][1], NAMES[k][2]),
            DB.alerts[k] and ("|cff55ff55" .. T("oui", "on") .. "|r") or ("|cffff5555" .. T("non", "off") .. "|r")))
    end
end
CQ.AlertsCommand = AlertsCommand
CQ.CheckAlerts = function() CheckDurability() CheckBags() CheckReagents() CheckMage() end
CQ.MageSupplies = MageSupplies

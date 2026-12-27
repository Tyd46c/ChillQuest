-- ChillQuest - une macro « manger / boire » qui se tient à jour (idée du 21/12, comme Enhance QoL) :
-- une macro de personnage « CQ Repas » utilise ta meilleure boisson (classes à mana) ou ta meilleure
-- nourriture ; avec Maj, l'autre. Elle change toute seule quand tes sacs changent (hors combat : le jeu
-- interdit de toucher aux macros en combat). Tu la poses une seule fois sur une barre, avec sa touche.
-- Éteint au départ : allumer l'option crée la macro ; le bouton « Prendre la macro » la met sous la souris.
-- La meilleure nourriture et la meilleure boisson sont celles de la barre des consommables (Consumables.lua).
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, safe, On, Print = CQ.T, CQ.safe, CQ.On, CQ.Print
local DB
CQ.UseDB(function(db) DB = db end)

local NAME, ICON = "CQ Repas", "INV_MISC_QUESTIONMARK"
local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0

local function Busy() return InCombatLockdown and InCombatLockdown() end

local MANA_CLASS = { MAGE = true, PRIEST = true, WARLOCK = true, DRUID = true, SHAMAN = true, PALADIN = true, HUNTER = true }
local function UsesMana()
    local _, class = UnitClass("player")
    if class == "DRUID" then return true end            -- même en forme d'ours ou de félin
    if UnitPowerType then
        local ok, p = pcall(UnitPowerType, "player")
        if ok and CQ.Plain(p) and type(p) == "number" then return p == MANA end
    end
    return MANA_CLASS[class or ""] == true
end

-- le texte de la macro (nil : ni nourriture ni boisson dans les sacs)
local function Body()
    local best = CQ.ConsScan and CQ.ConsScan() or {}
    local food, drink = best.food and best.food.id, best.drink and best.drink.id
    local first, second = food, drink
    if UsesMana() then first, second = drink, food end
    first, second = first or second, (first and second) or nil
    if not first then return nil end
    if second then
        return "#showtooltip\n/use [mod:shift] item:" .. second .. "; item:" .. first
    end
    return "#showtooltip\n/use item:" .. first
end
CQ.FoodMacroBody = Body

local pending = false
local function Update(announce)
    if not (DB and DB.foodmacro and DB.foodmacro.on) then return end
    if Busy() then pending = true return end
    pending = false
    if not (GetMacroIndexByName and CreateMacro and EditMacro) then return end
    local body = Body()
    local idx = GetMacroIndexByName(NAME) or 0
    if idx == 0 then
        local ok = pcall(CreateMacro, NAME, ICON, body or "#showtooltip", true)
        if ok then
            Print(string.format(T("Macro « %s » créée : pose-la sur une barre (options, bouton « Prendre la macro »).",
                "Macro « %s » created: put it on a bar (options, « Pick up the macro » button)."), NAME))
        else
            Print(T("Impossible de créer la macro : tes macros de personnage sont peut-être pleines.",
                "Couldn't create the macro: your character macros may be full."))
        end
        return
    end
    if body then
        local _, _, old = GetMacroInfo(idx)
        if old ~= body then pcall(EditMacro, idx, nil, nil, body) end
    elseif announce then
        Print(T("Ni nourriture ni boisson dans tes sacs : la macro attend.", "No food or drink in your bags: the macro is waiting."))
    end
end
CQ.UpdateFoodMacro = function(announce) safe("macro repas", Update, announce) end

-- un clic dans les options : la macro sous la souris, à poser sur une barre
CQ.PickupFoodMacro = function()
    if not (DB.foodmacro.on) then DB.foodmacro.on = true end
    Update(true)
    if Busy() then Print(T("Pas en combat.", "Not in combat.")) return end
    if PickupMacro and GetMacroIndexByName and (GetMacroIndexByName(NAME) or 0) > 0 then PickupMacro(NAME) end
end

local timerSet = false
local function Soon()
    if timerSet then return end
    timerSet = true
    C_Timer.After(1, function() timerSet = false CQ.UpdateFoodMacro() end)      -- les sacs bougent par rafales
end
On("PLAYER_LOGIN", function() C_Timer.After(5, CQ.UpdateFoodMacro) end)
On("BAG_UPDATE_DELAYED", Soon)
On("PLAYER_LEVEL_UP", Soon)
On("PLAYER_REGEN_ENABLED", function() if pending then CQ.UpdateFoodMacro() end end)

-- ChillQuest - pêche au double-clic droit : canne à pêche en main, un double-clic droit lance la ligne ;
-- pendant la pêche, un double-clic droit ramène le bouchon (le jeu vise le bouchon tout seul).
-- Pendant la pêche, la musique et les bruits d'ambiance se taisent et les effets sont au maximum : on
-- entend bien le « plouf ». Tout revient comme avant à la fin (et à la déconnexion).
-- Idée de BetterFishing, en simple. Le lancer passe par un bouton sécurisé du jeu (un addon ne peut pas
-- lancer un sort autrement) : rien ne se fait en combat. Si BetterFishing est encore chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local T, Print, safe, On = CQ.T, CQ.Print, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local FISHING = { [7620] = true, [7731] = true, [7732] = true, [18248] = true, [33095] = true, [51294] = true,
                  [88868] = true, [131474] = true, [131476] = true, [131490] = true, [110410] = true, [158743] = true }
local DOUBLE_MIN, DOUBLE_MAX = 0.04, 0.4     -- écart entre deux clics pour un double-clic (secondes)
local POLE = 20                              -- sous-classe d'arme « canne à pêche »

local function Active() return DB ~= nil and DB.fishing.on and not CQ.AddOnLoaded("BetterFishing") end

local function Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    return ok and v
end

local function FishingName()
    local n = C_Spell and Call(C_Spell.GetSpellName, 7620)
    if type(n) == "string" and n ~= "" then return n end
    return T("Pêche", "Fishing")
end

local function KnowsFishing()
    for id in pairs(FISHING) do
        if Call(IsPlayerSpell, id) or (C_SpellBook and Call(C_SpellBook.IsSpellKnown, id)) then return true end
    end
    return false
end

local function PoleEquipped()
    local id = Call(GetInventoryItemID, "player", 16)
    if not id then return false end
    local sub = C_Item and C_Item.GetItemInfoInstant and select(7, C_Item.GetItemInfoInstant(id))
    return sub == POLE
end

-- un numéro de sort caché par le jeu ne peut pas servir de clé : la lecture reste dans un pcall
local function IsFishingSpell(id)
    local ok, v = pcall(function() return FISHING[id] == true end)
    return ok and v
end

local function IsFishing()
    if type(UnitChannelInfo) ~= "function" then return false end
    local ok, _, _, _, _, _, _, _, spell = pcall(UnitChannelInfo, "player")
    return ok and IsFishingSpell(spell)
end

local function CanCast()
    if InCombatLockdown() or IsFishing() or not KnowsFishing() or not PoleEquipped() then return false end
    for _, fn in ipairs({ IsPlayerMoving, IsMounted, IsFlying, IsFalling, IsSwimming, IsStealthed, UnitOnTaxi }) do
        if Call(fn, "player") then return false end
    end
    if type(HasFullControl) == "function" and not HasFullControl() then return false end
    return true
end

------------------------------------------------------------------ le bouton qui lance la ligne
local owner = CreateFrame("Frame")           -- propriétaire des raccourcis provisoires
local button

local function KeyDown() return type(GetCVarBool) == "function" and GetCVarBool("ActionButtonUseKeyDown") end

local function Button()
    if button then return button end
    button = CreateFrame("Button", "ChillQuestFishButton", UIParent, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyDown", "AnyUp")
    button:SetAttribute("type", "spell")
    -- le clic droit rendu au jeu tout de suite (la caméra ne tourne pas pendant le lancer)
    button:SetScript("PostClick", function(_, _, down)
        if MouselookStart then MouselookStart() end
        if down and KeyDown() then
            if not InCombatLockdown() then ClearOverrideBindings(owner) end
            return
        end
        if down then return end
        if MouselookStop then MouselookStop() end
        if not InCombatLockdown() then ClearOverrideBindings(owner) end
    end)
    return button
end

------------------------------------------------------------------ sons et visée du bouchon pendant la pêche
local SOUND = { Sound_MusicVolume = "0", Sound_EnableAmbience = "0", Sound_SFXVolume = "1", Sound_EnableSFX = "1",
                Sound_EnableAllSound = "1" }
local AIM = { SoftTargetInteract = "3", SoftTargetInteractArc = "2", SoftTargetInteractRange = "60" }
local saved

local function Boost()
    if saved then return end
    saved = {}
    local function apply(list)
        for k, v in pairs(list) do
            local old = GetCVar(k)
            if old ~= nil then saved[k] = old SetCVar(k, v) end
        end
    end
    apply(AIM)
    if DB.fishing.sound then apply(SOUND) end
end

local function Restore()
    if not saved then return end
    for k, v in pairs(saved) do SetCVar(k, v) end
    saved = nil
end

------------------------------------------------------------------ le double-clic droit
local lastClick, interact, casting = 0, false, false

local events = CreateFrame("Frame")
events:RegisterEvent("GLOBAL_MOUSE_DOWN")
events:RegisterEvent("GLOBAL_MOUSE_UP")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
events:SetScript("OnEvent", CQ.Auto(function(_, event, a, _, spell)
    if event == "UNIT_SPELLCAST_CHANNEL_START" then
        if IsFishingSpell(spell) and Active() then safe("pêche", Boost) end
        return
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if IsFishingSpell(spell) then safe("pêche", Restore) end
        return
    end
    if a ~= "RightButton" or not Active() or InCombatLockdown() then return end
    if event == "GLOBAL_MOUSE_UP" then
        -- bouton relâché : on enlève toujours le raccourci provisoire (même si le clic n'a rien lancé)
        if casting and MouselookStop then MouselookStop() end
        if interact or casting then interact, casting = false, false ClearOverrideBindings(owner) end
        return
    end
    if (IsMouseButtonDown and IsMouseButtonDown("LeftButton")) or (GetNumLootItems and GetNumLootItems() > 0) then return end
    local now = GetTime()
    local gap = now - lastClick
    lastClick = now
    if gap < DOUBLE_MIN or gap > DOUBLE_MAX then return end
    lastClick = 0
    if IsFishing() then
        interact = true                                  -- ramener le bouchon : le jeu le vise tout seul
        SetOverrideBinding(owner, true, "BUTTON2", "INTERACTTARGET")
    elseif CanCast() then
        local b = Button()
        b:SetAttribute("spell", FishingName())
        casting = true
        SetOverrideBindingClick(owner, true, "BUTTON2", "ChillQuestFishButton")
    end
end))

On("PLAYER_LOGOUT", function() Restore() end)

-- /chill peche [son]
local function FishingCommand(arg)
    if arg == "son" or arg == "sound" then
        DB.fishing.sound = not DB.fishing.sound
    else
        DB.fishing.on = not DB.fishing.on
    end
    local function yes(v) return v and T("|cff55ff55oui|r", "|cff55ff55yes|r") or T("|cffff5555non|r", "|cffff5555no|r") end
    Print(string.format(T("Pêche au double-clic droit : %s (son du bouchon renforcé : %s).",
        "Fishing with a right double-click: %s (louder bobber sound: %s)."), yes(DB.fishing.on), yes(DB.fishing.sound)))
end

CQ.FishingCommand = FishingCommand

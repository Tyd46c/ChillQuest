-- ChillQuest - pings à la souris : Alt + clic gauche (réglable) = le système de pings normal du jeu.
--   * clic rapide       -> ping selon ce qui est sous la souris (unité, objet, point du monde)
--   * clic maintenu     -> roue des pings ; bouger la souris puis lâcher pour choisir
--   * sur un bouton des barres d'action : ping de ce sort (prêt / en recharge) ; sur un cadre d'unité
--     (joueur, cible, groupe...) : ping de cette unité, même en combat.
--
-- Fonctionnement repris de l'addon PingAltClick 2.7 (Rybun, licence MIT : « Copyright (c) 2026 Rybun »),
-- réécrit pour ChillQuest, avec la même mécanique parce que tout passe par des fonctions protégées :
--   * Monde : la touche de ping du jeu (TOGGLEPINGLISTENER, protégée) est attribuée à la combinaison
--     choisie (ex. ALT-BUTTON1) par un raccourci prioritaire (override binding), en mode « maintenir la
--     touche » (CVar pingMode = 0).
--   * Barres d'action et cadres d'unité : les clics sur un cadre n'arrivent pas aux raccourcis. Leur OnClick
--     est enveloppé d'un petit bout de code sécurisé : avec la combinaison, le clic devient un bouton
--     virtuel « cqping » qui exécute /ping. Le reste (Alt + raccourci clavier, Clique...) ne change pas.
--   * Cadres d'unité hors combat : combinaison tenue = leurs clics coupés (pas le survol), le clic tombe
--     dans le monde et le jeu repère le cadre sous la souris, roue comprise. En combat, un pilote d'état
--     sécurisé ([mod:...]) coupe leur souris avec EnableMouse, permis en code sécurisé.
-- Si l'addon PingAltClick est encore chargé, ce module ne fait rien (pas de doublon).
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, Print, safe, On = CQ.T, CQ.Print, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local ACTION = "TOGGLEPINGLISTENER"
local PING_MODE_KEY_DOWN = (Enum and Enum.PingMode and Enum.PingMode.KeyDown) or 0
local PING_CMD = SLASH_PING1 or "/ping"

-- ordre des modificateurs dans les raccourcis du jeu : ALT-CTRL-SHIFT. « NONE » : boutons 3 à 5 seulement
local MODIFIERS = { "ALT", "CTRL", "SHIFT", "ALT-CTRL", "ALT-SHIFT", "CTRL-SHIFT", "NONE" }
local BUTTON_KEYS = { LeftButton = "BUTTON1", RightButton = "BUTTON2", MiddleButton = "BUTTON3",
                      Button4 = "BUTTON4", Button5 = "BUTTON5" }
local NEEDS_MODIFIER = { LeftButton = true, RightButton = true }    -- sans modificateur : casserait le clic
-- combinaisons proposées par la ligne des options (un clic = la suivante)
local CYCLE = { { "ALT", "LeftButton" }, { "CTRL", "LeftButton" }, { "SHIFT", "LeftButton" },
                { "ALT", "RightButton" }, { "NONE", "MiddleButton" }, { "NONE", "Button4" }, { "NONE", "Button5" } }

local function Busy() return InCombatLockdown and InCombatLockdown() end
local function Off() return not (DB and DB.ping.on) or CQ.AddOnLoaded("PingAltClick") end

local function cfg() return DB and DB.ping or CQ.defaults.ping end
local function hasMod(part) return ("-" .. cfg().modifier .. "-"):find("-" .. part .. "-", 1, true) ~= nil end
local function noModifier() return cfg().modifier == "NONE" end

local function bindingKey()
    if noModifier() then return BUTTON_KEYS[cfg().button] end
    return cfg().modifier .. "-" .. BUTTON_KEYS[cfg().button]
end

local MOD_TEXT = { ALT = { "Alt", "Alt" }, CTRL = { "Ctrl", "Ctrl" }, SHIFT = { "Maj", "Shift" } }
local BUTTON_TEXT = { LeftButton = { "clic gauche", "left-click" }, RightButton = { "clic droit", "right-click" },
                      MiddleButton = { "clic de la molette", "middle click" }, Button4 = { "bouton 4", "button 4" },
                      Button5 = { "bouton 5", "button 5" } }

local function ComboText()
    local b = BUTTON_TEXT[cfg().button]
    local btn = T(b[1], b[2])
    if noModifier() then return btn end
    local parts = {}
    for part in cfg().modifier:gmatch("[^-]+") do parts[#parts + 1] = T(MOD_TEXT[part][1], MOD_TEXT[part][2]) end
    return table.concat(parts, " + ") .. " + " .. btn
end

-- condition du pilote d'état : exactement ces modificateurs, sans les autres
local function stateCondition()
    if noModifier() or Off() then return "0" end
    local c = {}
    for _, part in ipairs({ "ALT", "CTRL", "SHIFT" }) do
        c[#c + 1] = (hasMod(part) and "mod:" or "nomod:") .. part:lower()
    end
    return "[" .. table.concat(c, ",") .. "] 1; 0"
end

local function modifiersMatch()
    return (not IsAltKeyDown()) == (not hasMod("ALT"))
        and (not IsControlKeyDown()) == (not hasMod("CTRL"))
        and (not IsShiftKeyDown()) == (not hasMod("SHIFT"))
end

------------------------------------------------------------------ partie sécurisée
local f = CreateFrame("Frame")          -- propriétaire du raccourci prioritaire
local header = CreateFrame("Frame", "ChillQuestPingHeader", UIParent, "SecureHandlerStateTemplate")
header:SetAttribute("nunits", 0)
-- combinaison tenue en combat : la souris des cadres d'unité est coupée, le clic passe au monde
header:SetAttribute("_onstate-cqping", [[
    local total = self:GetAttribute("nunits") or 0
    local enable = tostring(newstate) ~= "1"
    if not enable and not PlayerInCombat() then
        total = 0
    end
    for i = 1, total do
        local frame = self:GetFrameRef("unit" .. i)
        if frame then
            if enable then
                if self:GetAttribute("disabled" .. i) then
                    frame:EnableMouse(true)
                    self:SetAttribute("disabled" .. i, nil)
                end
            elseif not self:GetAttribute("disabled" .. i) then
                frame:EnableMouse(false)
                self:SetAttribute("disabled" .. i, true)
            end
        end
    end
]])

-- la combinaison est lue dans les attributs du bouton (posés par SetFrameConfig). Un raccourci clavier
-- (ex. Alt+1) arrive aussi comme LeftButton : ping seulement si la souris est vraiment sur le bouton.
local PRE_CLICK = [[
    if self:GetAttribute("cqping-enabled")
        and button == self:GetAttribute("cqping-button")
        and (not IsAltKeyDown()) == (not self:GetAttribute("cqping-alt"))
        and (not IsControlKeyDown()) == (not self:GetAttribute("cqping-ctrl"))
        and (not IsShiftKeyDown()) == (not self:GetAttribute("cqping-shift"))
        and self:IsUnderMouse(true) then
        return "cqping"
    end
]]

local wrapped, pending, unitFrames, clickDisabled, secureUnits = {}, {}, {}, {}, {}
local pendingConfig = false

local function SetFrameConfig(frame)
    -- cadres d'unité : toujours ; boutons d'action : selon l'option
    local on = not Off() and (unitFrames[frame] or cfg().actionBars)
    frame:SetAttribute("cqping-enabled", on and true or nil)
    frame:SetAttribute("cqping-button", cfg().button)
    frame:SetAttribute("cqping-alt", hasMod("ALT") or nil)
    frame:SetAttribute("cqping-ctrl", hasMod("CTRL") or nil)
    frame:SetAttribute("cqping-shift", hasMod("SHIFT") or nil)
end

local function Hook(frame)
    if not frame or wrapped[frame] then return end
    if not (frame.IsProtected and frame:IsProtected()) then return end
    if Busy() then pending[frame] = true return end
    frame:SetAttribute("*type-cqping", "macro")
    frame:SetAttribute("*macrotext-cqping", PING_CMD)
    SetFrameConfig(frame)
    header:WrapScript(frame, "OnClick", PRE_CLICK)
    wrapped[frame] = true
end

local ACTION_BARS = { "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton",
                      "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button" }

local function HookActionButtons()
    for _, prefix in ipairs(ACTION_BARS) do
        for i = 1, 12 do Hook(_G[prefix .. i]) end
    end
    local LAB = LibStub and LibStub("LibActionButton-1.0", true)
    if LAB then
        for button in pairs(LAB:GetAllButtons()) do Hook(button) end
    end
end

local function Usable(frame) return not frame:IsForbidden() and frame:IsProtected() end

local function HookUnit(frame)
    if not frame then return end
    local ok, yes = pcall(Usable, frame)          -- plaques de nom et cadres interdits : on n'y touche pas
    if not (ok and yes) then return end
    unitFrames[frame] = true
    if wrapped[frame] and not Busy() then SetFrameConfig(frame) end
    Hook(frame)
    if not secureUnits[frame] and wrapped[frame] and not Busy() then
        local n = (header:GetAttribute("nunits") or 0) + 1
        secureUnits[frame] = n
        header:SetFrameRef("unit" .. n, frame)
        header:SetAttribute("nunits", n)
    end
end

local function HookUnitFrames()
    for _, name in ipairs({ "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame", "TargetFrameToT", "FocusFrameToT" }) do
        HookUnit(_G[name])
    end
    for i = 1, 4 do
        HookUnit(_G["PartyMemberFrame" .. i])
        if PartyFrame and PartyFrame["MemberFrame" .. i] then HookUnit(PartyFrame["MemberFrame" .. i]) end
    end
    for i = 1, 5 do HookUnit(_G["CompactPartyFrameMember" .. i]) end
    for i = 1, 40 do HookUnit(_G["CompactRaidFrame" .. i]) end
end

-- barres et cadres d'autres addons (noms à eux) : reconnus par leurs attributs sécurisés
local function Classify(frame)
    if frame:IsForbidden() or not frame:IsObjectType("Button") or not frame:IsProtected() then return end
    -- nos boutons de marques (le bouton « effacer » porte unit = target) et l'icône de buff (unit = player) :
    -- ce ne sont pas des cadres d'unité
    local name = frame:GetName()
    if name and (name:find("^ChillQuestMark") or name:find("^ChillQuestBuff")) then return end
    if frame:GetAttribute("action") ~= nil or frame:GetAttribute("type") == "action" then return "action" end
    if frame:GetAttribute("*type1") == "target" or frame:GetAttribute("type1") == "target"
        or (frame:GetAttribute("unit") ~= nil and frame:IsMouseEnabled()) then return "unit" end
end

local lastScan = 0
local function ScanFrames()
    if Busy() or not EnumerateFrames then return end
    lastScan = GetTime()
    local frame = EnumerateFrames()
    while frame do
        if not wrapped[frame] then
            local ok, kind = pcall(Classify, frame)    -- certains cadres du jeu refusent tout appel
            if ok and kind == "action" then Hook(frame) elseif ok and kind == "unit" then HookUnit(frame) end
        end
        frame = EnumerateFrames(frame)
    end
end

local UpdateUnitClicks
local scanQueued
local function QueueScan()
    if scanQueued or Off() then return end
    scanQueued = true
    C_Timer.After(1, function()
        scanQueued = false
        ScanFrames()
        UpdateUnitClicks()
    end)
end

local function ApplyBinding()
    ClearOverrideBindings(f)
    if Off() then return end
    if GetCVar("pingMode") ~= tostring(PING_MODE_KEY_DOWN) then SetCVar("pingMode", PING_MODE_KEY_DOWN) end
    SetOverrideBinding(f, true, bindingKey(), ACTION)
end

-- hors combat, combinaison tenue : seul ce bouton passe à travers les cadres d'unité (SetPassThroughButtons) ;
-- si le jeu refuse, tous leurs clics sont coupés le temps de la combinaison
local PASS = { "LeftButton", "RightButton", "MiddleButton", "Button4", "Button5" }
local function SetPassThrough(frame, button)
    if not (frame.SetPassThroughButtons and frame.ShouldButtonPassThrough) then return end
    local prev, list = {}, {}
    for _, b in ipairs(PASS) do
        if frame:ShouldButtonPassThrough(b) then prev[#prev + 1] = b list[#list + 1] = b end
    end
    if frame:ShouldButtonPassThrough(button) then return prev end
    list[#list + 1] = button
    if pcall(frame.SetPassThroughButtons, frame, unpack(list)) and frame:ShouldButtonPassThrough(button) then
        return prev
    end
end

local function RestoreUnitClicks(keepPermanent)
    for frame, state in pairs(clickDisabled) do
        if not (keepPermanent and state ~= true) then
            clickDisabled[frame] = nil
            if state == true then
                frame:SetMouseClickEnabled(true)
            else
                pcall(frame.SetPassThroughButtons, frame, unpack(state))
            end
        end
    end
end

UpdateUnitClicks = function()
    if Busy() then return end
    if Off() or not (noModifier() or modifiersMatch()) then RestoreUnitClicks() return end
    -- cadres créés plus tard ; la fouille de toute l'interface est lourde : au plus toutes les 30 s ici
    -- (connexion, changement de zone et de groupe la relancent déjà)
    if GetTime() - lastScan > 30 then ScanFrames() end
    for frame in pairs(unitFrames) do
        if not clickDisabled[frame] then
            local prev = SetPassThrough(frame, cfg().button)
            if prev then
                clickDisabled[frame] = prev
            elseif not noModifier() and frame:IsMouseClickEnabled() then
                clickDisabled[frame] = true
                frame:SetMouseClickEnabled(false)
            end
        end
    end
end

-- applique combinaison, barres d'action, marche/arrêt (hors combat ; sinon à la sortie du combat)
local function ApplyConfig()
    if Busy() then pendingConfig = true return false end
    pendingConfig = false
    RegisterStateDriver(header, "cqping", stateCondition())
    for frame in pairs(wrapped) do SetFrameConfig(frame) end
    ApplyBinding()
    RestoreUnitClicks()
    UpdateUnitClicks()
    return true
end

------------------------------------------------------------------ réglages, commande
local function Conflict()
    if not GetBindingAction then return nil end
    local action = GetBindingAction(bindingKey())
    if action and action ~= "" and action ~= ACTION then
        local name = _G["BINDING_NAME_" .. action] or action
        return string.format(T("|cffff8040%s|r servait à « %s » : le ping passe avant.",
            "|cffff8040%s|r was bound to \"%s\": the ping takes priority."), ComboText(), name)
    end
end

local function Status()
    if CQ.AddOnLoaded("PingAltClick") then
        Print(T("Pings : l'addon PingAltClick est chargé, c'est lui qui s'en occupe.",
            "Pings: the PingAltClick addon is loaded, it handles them."))
        return
    end
    if not DB.ping.on then
        Print(T("Pings à la souris |cffff5555désactivés|r  ", "Mouse pings |cffff5555off|r  ")
            .. CQ.Link("Rallumer", "Turn back on", "pingon", function() CQ.PingCommand("on") end))
        return
    end
    Print(string.format(T("Ping avec : |cffffd100%s|r  (clic rapide : ping ; maintenu : la roue). Barres d'action : %s",
        "Ping with: |cffffd100%s|r  (quick click: ping; hold: the wheel). Action bars: %s"), ComboText(),
        DB.ping.actionBars and T("oui", "yes") or T("non", "no")))
    local c = Conflict()
    if c then Print(c) end
end

local function Changed()
    -- sans modificateur : seulement les boutons 3 à 5
    if DB.ping.modifier == "NONE" and NEEDS_MODIFIER[DB.ping.button] then DB.ping.modifier = "ALT" end
    if not ApplyConfig() then
        Print(T("Pings : changement fait à la sortie du combat.", "Pings: change applied after combat."))
    end
end

local function SetCombo(modifier, button)
    DB.ping.modifier, DB.ping.button = modifier or DB.ping.modifier, button or DB.ping.button
    Changed()
    Status()
end

-- ligne des options : la combinaison suivante
local function NextCombo()
    local idx = 0
    for i, c in ipairs(CYCLE) do
        if c[1] == DB.ping.modifier and c[2] == DB.ping.button then idx = i end
    end
    local c = CYCLE[idx % #CYCLE + 1]
    SetCombo(c[1], c[2])
end

local BUTTON_WORDS = { gauche = "LeftButton", left = "LeftButton", droit = "RightButton", droite = "RightButton",
                       right = "RightButton", molette = "MiddleButton", milieu = "MiddleButton", middle = "MiddleButton",
                       ["3"] = "MiddleButton", ["4"] = "Button4", ["5"] = "Button5" }
local MOD_WORDS = { alt = "ALT", ctrl = "CTRL", control = "CTRL", maj = "SHIFT", shift = "SHIFT" }

local function ParseModifier(token)
    if token == "aucun" or token == "none" or token == "rien" then return "NONE" end
    local have = {}
    for part in token:gmatch("[^%+%-]+") do
        local m = MOD_WORDS[part]
        if not m then return nil end
        have[m] = true
    end
    local parts = {}
    for _, m in ipairs({ "ALT", "CTRL", "SHIFT" }) do if have[m] then parts[#parts + 1] = m end end
    local r = table.concat(parts, "-")
    for _, v in ipairs(MODIFIERS) do if v == r then return r end end
end

-- /chill ping [on | off | barres | alt gauche | ctrl+alt droit | aucun 4 | reset]
local function PingCommand(arg)
    arg = arg or ""
    if arg == "" then Status() return end
    if arg == "on" or arg == "oui" or arg == "off" or arg == "non" then
        DB.ping.on = (arg == "on" or arg == "oui")
        Changed()
        Status()
        return
    end
    if arg == "barres" or arg == "barre" or arg == "bars" or arg == "actionbars" then
        DB.ping.actionBars = not DB.ping.actionBars
        Changed()
        Status()
        return
    end
    if arg == "reset" then
        local d = CQ.defaults.ping
        DB.ping.actionBars = d.actionBars
        SetCombo(d.modifier, d.button)
        return
    end
    local modifier, button
    for token in arg:gmatch("%S+") do
        if BUTTON_WORDS[token] then
            button = BUTTON_WORDS[token]
        elseif ParseModifier(token) then
            modifier = ParseModifier(token)
        else
            modifier, button = nil, nil
            break
        end
    end
    if not (modifier or button) then
        Print(T("Utilisation : /chill ping [on | off | barres | alt gauche | ctrl droit | aucun 4 | reset]",
            "Usage: /chill ping [on | off | bars | alt left | ctrl right | none 4 | reset]"))
        return
    end
    SetCombo(modifier, button)
end

------------------------------------------------------------------ événements
local function HookAll()
    if Off() then return end
    HookActionButtons()
    HookUnitFrames()
end

if CompactUnitFrame_SetUpFrame then
    hooksecurefunc("CompactUnitFrame_SetUpFrame", function(frame) if not Off() then HookUnit(frame) end end)
end

On("PLAYER_LOGIN", function()
    if DB.ping.modifier == "NONE" and NEEDS_MODIFIER[DB.ping.button] then DB.ping.modifier = "ALT" end
    HookAll()
    ApplyConfig()
    local LAB = LibStub and LibStub("LibActionButton-1.0", true)
    if LAB and LAB.RegisterCallback then
        LAB.RegisterCallback(f, "OnButtonCreated", function(_, button) if not Off() then Hook(button) end end)
    end
end)
On("PLAYER_ENTERING_WORLD", function() if DB then HookAll() QueueScan() end end)
On("GROUP_ROSTER_UPDATE", function() if DB then HookAll() QueueScan() end end)
On("MODIFIER_STATE_CHANGED", function() if DB then UpdateUnitClicks() end end)
On("PLAYER_REGEN_DISABLED", function()
    if not DB then return end
    -- dernière occasion avant le verrou du combat : le pilote sécurisé prend le relais
    RestoreUnitClicks(noModifier())
    header:SetAttribute("state-cqping", "0")
end)
On("PLAYER_REGEN_ENABLED", function()
    if not DB then return end
    local list = pending
    pending = {}
    for frame in pairs(list) do
        if unitFrames[frame] then HookUnit(frame) else Hook(frame) end
    end
    if pendingConfig then ApplyConfig() else UpdateUnitClicks() end
    QueueScan()
end)

CQ.PingCommand, CQ.PingComboText, CQ.NextPingCombo = PingCommand, ComboText, NextCombo
CQ.ApplyPings = function() safe("ping", Changed) end

-- pour l'onglet Raccourcis des options : la combinaison choisie, en clair
CQ.PingKeyText = ComboText

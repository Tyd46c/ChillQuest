-- ChillQuest - portraits du joueur et de la cible (une version simple des cadres d'unité) : portrait, nom,
-- niveau, barre de vie (couleur de classe, ou rouge / jaune / vert selon la cible), pourcentage de vie, barre
-- de mana / rage / énergie ; « Élite » ou « Rare » pour la cible ; bord rouge en combat.
--   * clic gauche : cibler ; clic droit : le menu du jeu ; Maj + glisser (hors combat) : déplacer ;
--   * éteints tant qu'on ne les allume pas (ils remplacent ceux du jeu) ; cacher ceux du jeu se défait au /reload ;
--   * Forever : la vie et la mana sont des valeurs « secrètes » pour les addons. Les barres et le pourcentage
--     les reçoivent sans que ChillQuest les lise : c'est le jeu qui les dessine.
local ADDON, CQ = ...
local T, safe = CQ.T, CQ.safe
local Plain = CQ.Plain
local DB
CQ.UseDB(function(db) DB = db end)

local W, H, PORTRAIT = 232, 58, 50
local TEX = "Interface\\TargetingFrame\\UI-StatusBar"

local function Busy() return InCombatLockdown and InCombatLockdown() end
local function Active() return DB ~= nil and DB.frames.on end

------------------------------------------------------------------ un cadre
local frames = {}

local function Bar(parent, height)
    local b = CreateFrame("StatusBar", nil, parent)
    b:SetHeight(height)
    b:SetStatusBarTexture(TEX)
    b:SetMinMaxValues(0, 1)
    b:SetValue(1)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(0, 0, 0, 0.5)
    b.text = b:CreateFontString(nil, "OVERLAY")
    b.text:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    b.text:SetPoint("CENTER")
    return b
end

local function NewFrame(unit, name, key, point, x, y)
    local f = CreateFrame("Button", name, UIParent, "SecureUnitButtonTemplate")
    f.unit = unit
    f:SetSize(W, H)
    f:SetPoint(point, UIParent, point, x, y)
    f:SetFrameStrata("LOW")
    f:SetAttribute("unit", unit)
    f:SetAttribute("type1", "target")
    f:SetAttribute("type2", "togglemenu")
    f:RegisterForClicks("AnyUp")
    f:Hide()

    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(0, 0, 0, 0.55)
    f.edges = {}                                   -- bord : noir, rouge en combat
    for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local e = f:CreateTexture(nil, "BORDER")
        e:SetColorTexture(0, 0, 0, 1)
        e:SetPoint(p[1]) e:SetPoint(p[2])
        if i <= 2 then e:SetHeight(1) else e:SetWidth(1) end
        f.edges[i] = e
    end

    f.portrait = f:CreateTexture(nil, "ARTWORK")
    f.portrait:SetSize(PORTRAIT, PORTRAIT)
    f.portrait:SetPoint("LEFT", 4, 0)

    f.name = f:CreateFontString(nil, "OVERLAY")
    f.name:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    f.name:SetPoint("TOPLEFT", f.portrait, "TOPRIGHT", 6, 0)
    f.name:SetWidth(W - PORTRAIT - 50)                -- la place du niveau reste libre à droite
    f.name:SetJustifyH("LEFT")
    if f.name.SetWordWrap then f.name:SetWordWrap(false) end

    f.level = f:CreateFontString(nil, "OVERLAY")
    f.level:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    f.level:SetPoint("TOPRIGHT", -5, -4)

    f.class = f:CreateFontString(nil, "OVERLAY")       -- « Élite », « Rare »
    f.class:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
    f.class:SetPoint("TOPRIGHT", f.level, "BOTTOMRIGHT", 0, -1)
    f.class:SetTextColor(1, 0.82, 0)

    f.health = Bar(f, 16)
    f.health:SetPoint("LEFT", f.portrait, "RIGHT", 6, 0)
    f.health:SetPoint("RIGHT", -5, 0)
    f.health:SetPoint("TOP", f.name, "BOTTOM", 0, -3)

    f.power = Bar(f, 9)
    f.power:SetPoint("TOPLEFT", f.health, "BOTTOMLEFT", 0, -2)
    f.power:SetPoint("TOPRIGHT", f.health, "BOTTOMRIGHT", 0, -2)
    f.power.text:SetFont(STANDARD_TEXT_FONT, 8, "OUTLINE")

    -- Maj + glisser (ou Alt Gr), hors combat seulement (un cadre sécurisé ne bouge pas en combat). Pas Alt seul :
    -- Alt + clic sur un portrait, c'est le ping, qui prenait le dessus (vu le 20/12)
    if CQ.Movable then CQ.Movable(f, key) end
    local start = f:GetScript("OnDragStart")
    f:SetScript("OnDragStart", function(self)
        local shift = IsShiftKeyDown and IsShiftKeyDown()
        local altGr = IsAltKeyDown and IsAltKeyDown() and IsControlKeyDown and IsControlKeyDown()
        if (shift or altGr) and not Busy() and start then start(self) end
    end)
    f:SetScript("OnEnter", function(self)
        if GameTooltip_SetDefaultAnchor then GameTooltip_SetDefaultAnchor(GameTooltip, self) else GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT") end
        if GameTooltip.SetUnit then pcall(GameTooltip.SetUnit, GameTooltip, self.unit) end
        GameTooltip:AddLine(T("Maj + glisser : déplacer (hors combat)", "Shift + drag: move (out of combat)"), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frames[#frames + 1] = f
    return f
end

------------------------------------------------------------------ les valeurs
local function Color(unit)
    local okP, isPlayer = pcall(UnitIsPlayer, unit)
    if okP and Plain(isPlayer) and isPlayer then
        local _, class = UnitClass(unit)
        local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if c and c.r then return c.r, c.g, c.b end
    end
    local okT, tapped = pcall(function() return UnitIsTapDenied and UnitIsTapDenied(unit) end)
    if okT and Plain(tapped) and tapped then return 0.5, 0.5, 0.5 end
    local okR, r = pcall(UnitReaction, unit, "player")
    if okR and Plain(r) and r then
        if r <= 3 then return 0.85, 0.15, 0.1 elseif r == 4 then return 0.95, 0.8, 0.1 end
        return 0.1, 0.8, 0.2
    end
    return 0.1, 0.8, 0.2
end

local function SetPercent(fs, unit)
    local done = pcall(function()                     -- valeur cachée : le jeu l'écrit lui-même
        local v = UnitHealthPercent(unit, true, CurveConstants and CurveConstants.ScaleTo100)
        fs:SetFormattedText("%d%%", v)
    end)
    if done then return end
    local ok, txt = pcall(function()
        local c, m = UnitHealth(unit), UnitHealthMax(unit)
        if Plain(c) and Plain(m) and m > 0 then return string.format("%d%%", c * 100 / m) end
    end)
    fs:SetText(ok and txt or "")
end

local function UpdateHealth(f)
    local unit = f.unit
    pcall(function()
        f.health:SetMinMaxValues(0, UnitHealthMax(unit))
        f.health:SetValue(UnitHealth(unit))
    end)
    local okD, dead = pcall(UnitIsDeadOrGhost, unit)
    if okD and Plain(dead) and dead then f.health.text:SetText(T("Mort", "Dead")) else SetPercent(f.health.text, unit) end
end

local function UpdatePower(f)
    local unit = f.unit
    local okT, ptype, token = pcall(UnitPowerType, unit)
    local c = okT and token and PowerBarColor and PowerBarColor[token]
    if c and c.r then f.power:SetStatusBarColor(c.r, c.g, c.b) else f.power:SetStatusBarColor(0.2, 0.4, 1) end
    local okM, has = pcall(function()
        local m = UnitPowerMax(unit, ptype)
        f.power:SetMinMaxValues(0, m)
        f.power:SetValue(UnitPower(unit, ptype))
        return not Plain(m) or m > 0
    end)
    f.power:SetShown(okM and has and true or false)
end

local function UpdateInfo(f)
    local unit = f.unit
    if not UnitExists(unit) then return end
    pcall(SetPortraitTexture, f.portrait, unit)
    local okN, name = pcall(UnitName, unit)
    f.name:SetText(okN and name or "")
    local okL, lvl = pcall(UnitLevel, unit)
    if okL and Plain(lvl) then
        if lvl and lvl < 0 then
            f.level:SetText("|cffff2020??|r")
        else
            local col = GetQuestDifficultyColor and unit ~= "player" and GetQuestDifficultyColor(lvl)
            local hex = (type(col) == "table" and col.r) and string.format("|cff%02x%02x%02x", col.r * 255, col.g * 255, col.b * 255) or "|cffffd100"
            f.level:SetText(hex .. tostring(lvl or "") .. "|r")
        end
    else
        f.level:SetText("")
    end
    local okC, cl = pcall(UnitClassification, unit)
    local label = ""
    if okC and Plain(cl) then
        if cl == "elite" or cl == "worldboss" then label = T("Élite", "Elite")
        elseif cl == "rareelite" then label = T("Rare élite", "Rare elite")
        elseif cl == "rare" then label = T("Rare", "Rare") end
    end
    f.class:SetText(unit == "player" and "" or label)
    f.health:SetStatusBarColor(Color(unit))
    UpdateHealth(f)
    UpdatePower(f)
end

local function UpdateCombat(f)
    local okC, fight = pcall(UnitAffectingCombat, f.unit)
    local red = okC and Plain(fight) and fight
    for _, e in ipairs(f.edges) do e:SetColorTexture(red and 0.9 or 0, red and 0.1 or 0, red and 0.1 or 0, 1) end
end

------------------------------------------------------------------ cacher ceux du jeu
local hidden = CreateFrame("Frame")
hidden:Hide()
local blizzHidden = false
local function HideBlizzard()
    if blizzHidden or Busy() or not (Active() and DB.frames.hideBlizzard) then return end
    blizzHidden = true
    for _, name in ipairs({ "PlayerFrame", "TargetFrame", "ComboFrame" }) do
        local f = _G[name]
        if type(f) == "table" then
            pcall(f.UnregisterAllEvents, f)
            if UnregisterUnitWatch then pcall(UnregisterUnitWatch, f) end
            pcall(f.Hide, f)
            pcall(f.SetParent, f, hidden)
        end
    end
end

------------------------------------------------------------------ mise en place
local player = NewFrame("player", "ChillQuestPlayerFrame", "uf_player", "CENTER", -250, -160)
local target = NewFrame("target", "ChillQuestTargetFrame", "uf_target", "CENTER", 250, -160)
-- cible de ta cible (idée du 21/12, comme X-Perl) : en plus petit, sous la cible. Le jeu ne prévient pas quand
-- elle change : mise à jour 3 fois par seconde, seulement quand elle est affichée.
local tot = NewFrame("targettarget", "ChillQuestToTFrame", "uf_tot", "CENTER", 330, -225)
tot.small = true
do
    local acc = 0
    tot:SetScript("OnUpdate", function(self, dt)
        acc = acc + dt
        if acc < 0.3 then return end
        acc = 0
        if UnitExists("targettarget") then safe("portraits", UpdateInfo, self) safe("portraits", UpdateCombat, self) end
    end)
end
CQ.ToTFrame = tot
local watched, totWatched = false, false

local dirty = false
local function Apply()
    if Busy() then dirty = true return end
    dirty = false
    for _, f in ipairs(frames) do f:SetScale((DB.frames.scale or 1) * (f.small and 0.65 or 1)) end
    if Active() then
        player:Show()
        if not watched and RegisterUnitWatch then RegisterUnitWatch(target) watched = true end   -- montré / caché par le jeu, même en combat
        if not RegisterUnitWatch then target:SetShown(UnitExists("target") and true or false) end
        local wantTot = DB.frames.tot ~= false
        if RegisterUnitWatch then
            if wantTot and not totWatched then RegisterUnitWatch(tot) totWatched = true
            elseif not wantTot and totWatched then UnregisterUnitWatch(tot) totWatched = false tot:Hide() end
        else
            tot:SetShown(wantTot and UnitExists("targettarget") and true or false)
        end
        for _, f in ipairs(frames) do UpdateInfo(f) UpdateCombat(f) end
        HideBlizzard()
    else
        if watched and UnregisterUnitWatch then UnregisterUnitWatch(target) watched = false end
        if totWatched and UnregisterUnitWatch then UnregisterUnitWatch(tot) totWatched = false end
        tot:Hide()
        player:Hide()
        target:Hide()
    end
end
CQ.UpdateUnitFrames = function() safe("portraits", Apply) end
CQ.UnitFrame = function(unit) return unit == "target" and target or player end

local byUnit = { player = player, target = target }
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
    "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_PORTRAIT_UPDATE",
    "UNIT_NAME_UPDATE", "UNIT_LEVEL", "UNIT_FACTION", "UNIT_FLAGS", "UNIT_CLASSIFICATION_CHANGED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then CQ.UpdateUnitFrames() return end
    if event == "PLAYER_REGEN_ENABLED" and dirty then CQ.UpdateUnitFrames() end
    if not Active() then return end
    if event == "PLAYER_TARGET_CHANGED" then
        if not RegisterUnitWatch and not Busy() then target:SetShown(UnitExists("target") and true or false) end
        safe("portraits", UpdateInfo, target) safe("portraits", UpdateCombat, target)
    elseif event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_REGEN_DISABLED" then
        for _, f in ipairs(frames) do safe("portraits", UpdateCombat, f) end
    elseif unit and byUnit[unit] then
        local f = byUnit[unit]
        if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then safe("portraits", UpdateHealth, f)
        elseif event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" or event == "UNIT_DISPLAYPOWER" then safe("portraits", UpdatePower, f)
        elseif event == "UNIT_FLAGS" then safe("portraits", UpdateCombat, f)
        else safe("portraits", UpdateInfo, f) end
    end
end)

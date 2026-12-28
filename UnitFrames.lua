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
local AURA_BOX_H = 50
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
    if CQ.Dress then CQ.Dress(f.bg, 0.7, true) end      -- allure commune (24/12)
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
    if CQ.Movable then CQ.Movable(f, key) CQ.Grip(f, key) end     -- avec l'ancre, pas besoin de Maj
    local start = f:GetScript("OnDragStart")
    f:SetScript("OnDragStart", function(self)
        local shift = IsShiftKeyDown and IsShiftKeyDown()
        local altGr = IsAltKeyDown and IsAltKeyDown() and IsControlKeyDown and IsControlKeyDown()
        if (shift or altGr) and not Busy() and start then start(self) end
    end)
    f:SetScript("OnEnter", function(self)
        if GameTooltip_SetDefaultAnchor then GameTooltip_SetDefaultAnchor(GameTooltip, self) else GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT") end
        if GameTooltip.SetUnit then pcall(GameTooltip.SetUnit, GameTooltip, self.unit) end
        GameTooltip:AddLine(T("Ancre au coin : déplacer (hors combat)", "Corner anchor: move (out of combat)"), 0.6, 0.6, 0.6)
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
-- demandé le 22/12 : qu'on ne la confonde pas avec les autres cadres. Fond violet, bande violette à gauche,
-- un titre au-dessus (« Cible de la cible »), qui devient rouge « Elle te cible ! » quand c'est toi.
tot.bg:SetColorTexture(0.12, 0.04, 0.2, 0.75)
tot.stripe = tot:CreateTexture(nil, "BORDER", nil, 2)
tot.stripe:SetPoint("TOPLEFT", 1, -1)
tot.stripe:SetPoint("BOTTOMLEFT", 1, 1)
tot.stripe:SetWidth(3)
tot.stripe:SetColorTexture(0.65, 0.35, 1, 1)
tot.title = tot:CreateFontString(nil, "OVERLAY")
tot.title:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
tot.title:SetPoint("BOTTOMLEFT", tot, "TOPLEFT", 2, 2)
local function UpdateToTTitle(f)
    local ok, me = pcall(UnitIsUnit, "targettarget", "player")
    if ok and Plain(me) and me then
        f.title:SetText(T("Elle te cible !", "It's targeting you!"))
        f.title:SetTextColor(1, 0.25, 0.2)
        f.stripe:SetColorTexture(1, 0.25, 0.2, 1)
    else
        f.title:SetText(T("Cible de la cible", "Target of target"))
        f.title:SetTextColor(0.75, 0.55, 1)
        f.stripe:SetColorTexture(0.65, 0.35, 1, 1)
    end
end
CQ.UpdateToTTitle = function() UpdateToTTitle(tot) end
UpdateToTTitle(tot)
do
    local acc = 0
    tot:SetScript("OnUpdate", function(self, dt)
        acc = acc + dt
        if acc < 0.3 then return end
        acc = 0
        if UnitExists("targettarget") then
            safe("portraits", UpdateInfo, self) safe("portraits", UpdateCombat, self) safe("portraits", UpdateToTTitle, self)
        end
    end)
end
CQ.ToTFrame = tot
local watched, totWatched = false, false
target.auraBox = CreateFrame("Frame", nil, target)
target.auraBox:SetPoint("TOPLEFT", target, "BOTTOMLEFT", 0, -4)
target.auraBox:SetSize(W, AURA_BOX_H or 50)
target.debuffs, target.buffs = {}, {}

------------------------------------------------------------------ buffs et debuffs de la cible
-- Demandé le 21/12 : sous le portrait de la cible, ses debuffs (bord à la couleur du type : magie, poison...,
-- les tiens un peu plus grands), puis ses buffs. Survol : l'infobulle du jeu. Forever peut cacher certaines
-- valeurs (durée, nombre) : l'icône s'affiche quand même, le reste seulement si le jeu le permet.
local AURA, AURA_GAP, AURA_MAX = 21, 2, 10
local function GetAura(unit, i, filter)
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local ok, d = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
        return ok and type(d) == "table" and d or nil
    end
    if UnitAura then
        local ok, name, icon, count, dtype, duration, expires, source = pcall(UnitAura, unit, i, filter)
        if ok and name then
            return { name = name, icon = icon, applications = count, dispelName = dtype, duration = duration,
                     expirationTime = expires, sourceUnit = source }
        end
    end
end
CQ.GetUnitAura = GetAura
CQ.TargetAura = GetAura

local function AuraButton(parent)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(AURA, AURA)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.edge = b:CreateTexture(nil, "BACKGROUND")
    b.edge:SetAllPoints()
    local okC, cd = pcall(CreateFrame, "Cooldown", nil, b, "CooldownFrameTemplate")
    if okC and cd then
        cd:SetAllPoints(b.icon)
        if cd.SetDrawEdge then cd:SetDrawEdge(false) end
        if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
        cd:SetReverse(true)
        b.cd = cd
    end
    b.count = b:CreateFontString(nil, "OVERLAY")
    b.count:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    b.count:SetPoint("BOTTOMRIGHT", 1, -1)
    b:EnableMouse(true)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        local done = false
        if self.id and GameTooltip.SetUnitAuraByAuraInstanceID then
            done = pcall(GameTooltip.SetUnitAuraByAuraInstanceID, GameTooltip, "target", self.id)
        end
        if not done and GameTooltip.SetUnitAura then pcall(GameTooltip.SetUnitAura, GameTooltip, "target", self.index, self.filter) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function FillAura(b, d, unit, filter, index)
    b.index, b.filter, b.id = index, filter, d.auraInstanceID
    b.icon:SetTexture(d.icon)
    -- bord : couleur du type de debuff (magie bleue, poison vert...), gris sinon ; buff : noir
    local r, g, bl = 0, 0, 0
    if filter == "HARMFUL" then
        r, g, bl = 0.8, 0, 0
        pcall(function()
            local c = d.dispelName and DebuffTypeColor and DebuffTypeColor[d.dispelName]
            if c then r, g, bl = c.r, c.g, c.b end
        end)
    end
    b.edge:SetColorTexture(r, g, bl, 1)
    local okN = pcall(function()
        if d.applications and d.applications > 1 then b.count:SetText(d.applications) else b.count:SetText("") end
    end)
    if not okN then b.count:SetText("") end
    if b.cd then
        local okD = pcall(function()
            if d.duration and d.duration > 0 and d.expirationTime then
                b.cd:SetCooldown(d.expirationTime - d.duration, d.duration)
                b.cd:Show()
            else
                b.cd:Hide()
            end
        end)
        if not okD then                                     -- valeurs cachées : le jeu sait faire sans qu'on lise
            local okO = pcall(function()
                local obj = C_UnitAuras.GetAuraDuration(unit, d.auraInstanceID)
                b.cd:SetCooldownFromDurationObject(obj)
                b.cd:Show()
            end)
            if not okO then b.cd:Hide() end
        end
    end
    -- mes debuffs un peu plus grands : on voit tout de suite les siens
    local mine = false
    pcall(function() mine = filter == "HARMFUL" and (d.isFromPlayerOrPlayerPet or d.sourceUnit == "player") and true or false end)
    b:SetSize(mine and AURA + 4 or AURA, mine and AURA + 4 or AURA)
    b:Show()
end

local function AuraRow(f, list, filter, y)
    local n, x = 0, 0
    for i = 1, 40 do
        if n >= AURA_MAX then break end
        local d = GetAura(f.unit, i, filter)
        if not d then break end
        n = n + 1
        local b = list[n] or AuraButton(f.auraBox)
        list[n] = b
        FillAura(b, d, f.unit, filter, i)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f.auraBox, "TOPLEFT", x, -y)
        x = x + b:GetWidth() + AURA_GAP
    end
    for i = n + 1, #list do list[i]:Hide() end
    return n
end

local function UpdateAuras(f)
    if not f.auraBox then return end
    if not (Active() and DB.frames.auras ~= false and UnitExists(f.unit)) then f.auraBox:Hide() return end
    f.auraBox:Show()
    local nd = AuraRow(f, f.debuffs, "HARMFUL", 0)
    AuraRow(f, f.buffs, "HELPFUL", nd > 0 and (AURA + 6) or 0)
end
CQ.UpdateTargetAuras = function() safe("portraits", UpdateAuras, target) end

------------------------------------------------------------------ placer la cible de la cible
-- Demandé le 21/12 : la cible de la cible ne s'affiche qu'en combat, et un cadre sécurisé ne bouge pas en
-- combat : on ne pouvait jamais la placer. Un bouton des options montre à sa place un « fantôme » de la
-- même taille (pas sécurisé, donc libre) : on le glisse, et la vraie cible de la cible prend sa place.
local ghost = CreateFrame("Frame", "ChillQuestToTGhost", UIParent)
ghost:SetSize(W, H)
ghost:SetFrameStrata("DIALOG")
ghost:SetMovable(true)
ghost:SetClampedToScreen(true)
ghost:EnableMouse(true)
ghost:RegisterForDrag("LeftButton")
ghost.bg = ghost:CreateTexture(nil, "BACKGROUND")
ghost.bg:SetAllPoints()
ghost.bg:SetColorTexture(0.1, 0.4, 0.9, 0.45)
ghost.txt = ghost:CreateFontString(nil, "OVERLAY")
ghost.txt:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
ghost.txt:SetPoint("CENTER")
ghost.txt:SetWidth(W - 10)
ghost:Hide()
local function GhostDone(self)
    self:StopMovingOrSizing()
    self:Hide()
    if Busy() then return end
    local p, _, _, x, y = self:GetPoint(1)
    if not p then return end
    x, y = math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5)
    tot:ClearAllPoints()
    tot:SetPoint(p, UIParent, p, x, y)
    if type(DB.pos) == "table" then DB.pos.uf_tot = { point = p, x = x, y = y } end
end
ghost:SetScript("OnDragStart", function(self) self:StartMoving() end)
ghost:SetScript("OnDragStop", GhostDone)
ghost:SetScript("OnMouseUp", function(self, b) if b == "RightButton" then self:Hide() end end)
CQ.PlaceToT = function()
    if Busy() then CQ.Print(T("Pas en combat.", "Not in combat.")) return end
    ghost:SetScale(tot:GetScale() or 1)
    ghost:ClearAllPoints()
    local p, _, rp, x, y = tot:GetPoint(1)
    ghost:SetPoint(p or "CENTER", UIParent, rp or p or "CENTER", x or 0, y or 0)
    ghost.txt:SetText(T("Cible de la cible\nglisse-moi, puis lâche", "Target of target\ndrag me, then let go"))
    ghost:Show()
end
CQ.ToTGhost = ghost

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
        UpdateAuras(target)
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
    "UNIT_NAME_UPDATE", "UNIT_LEVEL", "UNIT_FACTION", "UNIT_FLAGS", "UNIT_CLASSIFICATION_CHANGED", "UNIT_AURA" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", CQ.Auto(function(_, event, unit)
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then CQ.UpdateUnitFrames() return end
    if event == "PLAYER_REGEN_ENABLED" and dirty then CQ.UpdateUnitFrames() end
    if not Active() then return end
    if event == "PLAYER_TARGET_CHANGED" then
        if not RegisterUnitWatch and not Busy() then target:SetShown(UnitExists("target") and true or false) end
        safe("portraits", UpdateInfo, target) safe("portraits", UpdateCombat, target)
        safe("portraits", UpdateAuras, target)
    elseif event == "UNIT_AURA" then
        if unit == "target" then safe("portraits", UpdateAuras, target) end
    elseif event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_REGEN_DISABLED" then
        for _, f in ipairs(frames) do safe("portraits", UpdateCombat, f) end
    elseif unit and byUnit[unit] then
        local f = byUnit[unit]
        if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then safe("portraits", UpdateHealth, f)
        elseif event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" or event == "UNIT_DISPLAYPOWER" then safe("portraits", UpdatePower, f)
        elseif event == "UNIT_FLAGS" then safe("portraits", UpdateCombat, f)
        else safe("portraits", UpdateInfo, f) end
    end
end))

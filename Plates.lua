-- ChillQuest - plaques de nom plus lisibles (une version simple de Plater) : ChillQuest ne remplace pas les
-- plaques du jeu, il les rhabille :
--   * barre de vie lisse avec un fond sombre et un liseré ;
--   * couleur selon la menace : vert = le monstre tape un autre (le tank l'a), orange = il hésite, rouge = il
--     te tape (pour un tank, c'est l'inverse : rouge = tu l'as perdu) ;
--   * pourcentage de vie écrit sur la barre ;
--   * la cible actuelle entourée de blanc, les autres plaques un peu plus transparentes.
-- Tout est protégé : une plaque « interdite » (amis en donjon) ou une valeur cachée par le jeu est laissée
-- telle quelle.
-- Idée de Plater (Tercio), écrite pour ChillQuest : rien n'y est recopié.
-- Si Plater, Kui ou ElvUI gère déjà les plaques, ChillQuest le laisse faire.
local ADDON, CQ = ...
local T, safe = CQ.T, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local TEX = "Interface\\TargetingFrame\\UI-StatusBar"
local units, deco = {}, {}

local function Deferred()
    return CQ.AddOnLoaded("Plater") or CQ.AddOnLoaded("Kui_Nameplates") or CQ.AddOnLoaded("ElvUI")
end
local function Active() return DB ~= nil and DB.plates.on and not Deferred() end

local Plain = CQ.Plain                 -- valeur lisible (ni « secrète » ni interdite) : ChillQuest.lua

local function BarOf(plate)
    local ok, b = pcall(function()
        if plate:IsForbidden() then return nil end
        local uf = plate.UnitFrame
        return uf and (uf.healthBar or (uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar))
    end)
    return ok and b or nil
end

local function IsTank()
    local ok, role = pcall(UnitGroupRolesAssigned, "player")
    return ok and Plain(role) and role == "TANK"
end

local COLORS = {
    safe = { 0.2, 0.8, 0.2 },         -- vert
    warn = { 1, 0.6, 0 },             -- orange
    bad = { 0.9, 0.1, 0.1 },          -- rouge
}

local function ThreatColor(unit)
    local ok, s = pcall(UnitThreatSituation, "player", unit)
    if not ok or not Plain(s) or s == nil then return nil end
    local tank = IsTank()
    if s == 3 then return tank and COLORS.safe or COLORS.bad end
    if s == 1 or s == 2 then return COLORS.warn end
    return tank and COLORS.bad or COLORS.safe
end

local function Deco(plate, bar)
    local d = deco[plate]
    if d then return d end
    d = CreateFrame("Frame", nil, bar)
    d:SetPoint("TOPLEFT", bar, "TOPLEFT", -1, 1)
    d:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 1, -1)
    d.bg = bar:CreateTexture(nil, "BACKGROUND", nil, -8)
    d.bg:SetAllPoints(bar)
    d.bg:SetColorTexture(0, 0, 0, 0.6)
    d.edge = {}
    for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local e = d:CreateTexture(nil, "OVERLAY")
        e:SetColorTexture(0, 0, 0, 1)
        e:SetPoint(p[1], d, p[1])
        e:SetPoint(p[2], d, p[2])
        if i <= 2 then e:SetHeight(1) else e:SetWidth(1) end
        d.edge[i] = e
    end
    d.pct = d:CreateFontString(nil, "OVERLAY")
    d.pct:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
    d.pct:SetPoint("CENTER", bar, "CENTER", 0, 0)
    d.cls = d:CreateTexture(nil, "OVERLAY")                   -- icône de classe des joueurs, devant la barre
    d.cls:SetSize(16, 16)
    d.cls:SetPoint("RIGHT", bar, "LEFT", -3, 0)
    d.cls:Hide()
    deco[plate] = d
    return d
end

local function SetPercent(d, unit)
    if not DB.plates.percent then d.pct:SetText("") return end
    local done = pcall(function()                 -- valeur cachée : le jeu sait l'écrire lui-même
        local v = UnitHealthPercent(unit, true, CurveConstants and CurveConstants.ScaleTo100)
        d.pct:SetFormattedText("%d%%", v)
    end)
    if done then return end
    local ok, txt = pcall(function()
        local c, m = UnitHealth(unit), UnitHealthMax(unit)
        if Plain(c) and Plain(m) and m > 0 then return string.format("%d%%", c * 100 / m) end
    end)
    d.pct:SetText(ok and txt or "")
end

-- couleur de classe d'un joueur ({ r, g, b }), nil pour un monstre ou une valeur cachée
local function ClassColor(unit)
    local ok, cls = pcall(function()
        if not UnitIsPlayer(unit) then return nil end
        local _, file = UnitClass(unit)
        return file
    end)
    if not ok or not Plain(cls) or type(cls) ~= "string" then return nil end
    local c = (C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(cls))
        or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls])
    if c and c.r then return c end
end
CQ.PlateClassColor = ClassColor
-- l'image des classes du jeu (écran de création) : une case par classe
local CLASS_TEX = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"
local COORDS = {
    WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 }, ROGUE = { 0.49609375, 0.7421875, 0, 0.25 },
    DRUID = { 0.7421875, 0.98828125, 0, 0.25 }, HUNTER = { 0, 0.25, 0.25, 0.5 }, SHAMAN = { 0.25, 0.49609375, 0.25, 0.5 },
    PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 }, WARLOCK = { 0.7421875, 0.98828125, 0.25, 0.5 }, PALADIN = { 0, 0.25, 0.5, 0.75 },
}
local function ClassCoords(unit)
    local ok, cls = pcall(function()
        if not UnitIsPlayer(unit) then return nil end
        local _, file = UnitClass(unit)
        return file
    end)
    if not ok or not Plain(cls) or type(cls) ~= "string" then return nil end
    return (CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cls]) or COORDS[cls]
end
CQ.PlateClassCoords = ClassCoords

local function Style(unit)
    local plate = units[unit]
    if not plate then return end
    local bar = BarOf(plate)
    if not bar then return end
    local d = deco[plate]
    if not Active() then
        if d then d:Hide() d.bg:Hide() end
        return
    end
    d = Deco(plate, bar)
    d:Show() d.bg:Show()
    pcall(bar.SetStatusBarTexture, bar, TEX)
    local okT, isTarget = pcall(UnitIsUnit, "target", unit)
    isTarget = okT and Plain(isTarget) and isTarget == true
    for _, e in ipairs(d.edge) do e:SetColorTexture(isTarget and 1 or 0, isTarget and 1 or 0, isTarget and 1 or 0, 1) end
    pcall(plate.SetAlpha, plate, (isTarget or not (UnitExists and UnitExists("target"))) and 1 or DB.plates.otherAlpha)
    local okA, hostile = pcall(function() return UnitCanAttack("player", unit) and not UnitIsPlayer(unit) end)
    if DB.plates.threat and okA and Plain(hostile) and hostile then
        local c = ThreatColor(unit)
        if c then pcall(bar.SetStatusBarColor, bar, c[1], c[2], c[3]) end
    end
    -- les joueurs à la couleur de leur classe (barre et nom), pour les reconnaître d'un coup d'œil
    -- (demandé le 20/12 : toutes les barres étaient bleues en ville)
    if DB.plates.classColor then
        local c = ClassColor(unit)
        if c then
            pcall(bar.SetStatusBarColor, bar, c.r, c.g, c.b)
            local name = plate.UnitFrame and plate.UnitFrame.name
            if name and name.SetTextColor then pcall(name.SetTextColor, name, c.r, c.g, c.b) end
        end
    end
    -- et une petite icône de classe devant la barre : pas besoin de retenir les couleurs
    local coords = DB.plates.classIcon and ClassCoords(unit)
    if coords then
        d.cls:SetTexture(CLASS_TEX)
        d.cls:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
        d.cls:Show()
    else
        d.cls:Hide()
    end
    SetPercent(d, unit)
end

local function All() for u in pairs(units) do safe("plaques", Style, u) end end
CQ.UpdatePlates = function() safe("plaques", All) end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_TARGET_CHANGED",
    "UNIT_THREAT_LIST_UPDATE", "UNIT_HEALTH" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", CQ.Auto(function(_, event, unit)
    if event == "NAME_PLATE_UNIT_ADDED" then
        units[unit] = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit(unit) or nil
        safe("plaques", Style, unit)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        units[unit] = nil
    elseif event == "PLAYER_TARGET_CHANGED" then
        All()
    elseif event == "UNIT_HEALTH" then                -- très fréquent en groupe : seulement le pourcentage
        local plate = units[unit]
        local d = plate and deco[plate]
        if d and d:IsShown() and Active() then safe("plaques", SetPercent, d, unit) end
    elseif unit and units[unit] then
        safe("plaques", Style, unit)
    end
end))

-- le jeu recolore la barre à chaque changement : on repasse derrière lui
if hooksecurefunc and CompactUnitFrame_UpdateHealthColor then
    hooksecurefunc("CompactUnitFrame_UpdateHealthColor", function(frame)
        local u = type(frame) == "table" and frame.unit
        if u and units[u] and Active() then safe("plaques", Style, u) end
    end)
end

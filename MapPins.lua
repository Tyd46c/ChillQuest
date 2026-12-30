-- ChillQuest - entrées des donjons et raids sur la carte du monde (comme HandyNotes MapNotes) : une icône à
-- l'entrée de chaque donjon, avec son nom au survol ; un clic pose la flèche de ChillQuest dessus.
--   * les positions viennent de la base de Questie (déjà installé) : rien à tenir à jour ici ;
--   * les maîtres de métier, de classe, portails... : Questie sait déjà les montrer (son menu « Habitants »
--     de la minicarte), MapNotes n'est donc plus utile pour ça.
-- Idée de HandyNotes / MapNotes, écrite pour ChillQuest : rien n'y est recopié.
-- Si HandyNotes_MapNotes est chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local T, safe = CQ.T, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local function Deferred() return CQ.AddOnLoaded("HandyNotes_MapNotes") end

local function ZoneDB()
    if not (QuestieLoader and QuestieLoader.ImportModule) then return nil end
    local ok, Z = pcall(QuestieLoader.ImportModule, QuestieLoader, "ZoneDB")
    if ok and type(Z) == "table" then return Z end
end

-- { carte = { {x, y, nom, carteDuPoint}... } }, construit une fois
local byMap
local function Build()
    if byMap then return byMap end
    local Z = ZoneDB()
    if not (Z and Z.GetDungeons and Z.GetUiMapIdByAreaId) then return nil end
    local ok, list = pcall(Z.GetDungeons, Z)
    if not ok or type(list) ~= "table" then return nil end
    byMap = {}
    for areaId, d in pairs(list) do
        local name = (Z.GetLocalizedDungeonName and select(2, pcall(Z.GetLocalizedDungeonName, Z, areaId)))
        if type(name) ~= "string" then name = type(d[1]) == "string" and d[1] or "?" end
        if type(d[4]) == "table" then
            for _, e in ipairs(d[4]) do
                if type(e) == "table" and e[1] and e[2] and e[3] then
                    local okM, m = pcall(Z.GetUiMapIdByAreaId, Z, e[1])
                    if okM and type(m) == "number" then
                        byMap[m] = byMap[m] or {}
                        table.insert(byMap[m], { x = e[2] / 100, y = e[3] / 100, name = name, map = m, area = areaId })
                    end
                end
            end
        end
    end
    return byMap
end

local pins = {}
local function Refresh()
    for _, p in ipairs(pins) do p:Hide() end
    if not (DB and DB.mappins.on) or Deferred() then return end
    local wm = WorldMapFrame
    if not (wm and wm:IsShown() and wm.GetMapID and wm.GetCanvas) then return end
    local data = Build()
    local list = data and data[wm:GetMapID()]
    if not list then return end
    local canvas = wm:GetCanvas()
    local w, h = canvas:GetWidth(), canvas:GetHeight()
    local scale = (wm.GetCanvasScale and wm:GetCanvasScale()) or 1
    for i, d in ipairs(list) do
        local p = pins[i]
        if not p then
            p = CreateFrame("Button", nil, canvas)
            p:SetSize(22, 22)
            p.tex = p:CreateTexture(nil, "OVERLAY")
            p.tex:SetAllPoints()
            p.tex:SetTexture("Interface\\Minimap\\Dungeon")
            if p.tex.SetAtlas then pcall(p.tex.SetAtlas, p.tex, "Dungeon") end
            p:SetScript("OnEnter", function(self)
                CQ.Tip(self, self.d.name, 1, 0.82, 0)
                GameTooltip:AddLine(T("Entrée du donjon. Clic : flèche vers l'entrée.", "Dungeon entrance. Click: arrow to the entrance."), 1, 1, 1, true)
                local todo, log = nil, nil
                if CQ.DungeonQuestCount then todo, log = CQ.DungeonQuestCount(self.d.area) end
                if todo then
                    GameTooltip:AddLine(string.format(T("Quêtes : %d à prendre, %d dans ton journal", "Quests: %d to pick up, %d in your log"), todo, log), 1, 0.82, 0)
                    GameTooltip:AddLine(T("Clic droit : les quêtes de ce donjon", "Right-click: this dungeon's quests"), 0.6, 0.8, 1)
                end
                GameTooltip:Show()
            end)
            p:SetScript("OnLeave", CQ.TipHide)
            p:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            p:SetScript("OnClick", function(self, button)
                local d2 = self.d
                if button == "RightButton" then
                    if CQ.DungeonQuestsOpen and d2.area then CQ.DungeonQuestsOpen(d2.area) end
                    return
                end
                CQ.TomTom:AddWaypoint(d2.map, d2.x, d2.y, { title = d2.name, from = "ChillQuest", persistent = false, crazy = true })
            end)
            pins[i] = p
        end
        p.d = d
        p:SetParent(canvas)
        p:SetFrameLevel(canvas:GetFrameLevel() + 40)
        p:SetScale(1 / scale)
        p:ClearAllPoints()
        p:SetPoint("CENTER", canvas, "TOPLEFT", d.x * w * scale, -d.y * h * scale)
        p:Show()
    end
end
CQ.RefreshMapPins = function() safe("carte", Refresh) end

CQ.On("PLAYER_LOGIN", function()
    local wm = WorldMapFrame
    if not (wm and wm.HookScript) then return end
    wm:HookScript("OnShow", CQ.RefreshMapPins)
    if hooksecurefunc and wm.OnMapChanged then hooksecurefunc(wm, "OnMapChanged", CQ.RefreshMapPins) end
    if hooksecurefunc and wm.OnCanvasScaleChanged then hooksecurefunc(wm, "OnCanvasScaleChanged", CQ.RefreshMapPins) end
end)

------------------------------------------------------------------ niveaux des zones et quais (27/12)
local labels, docks = {}, {}

-- un point d'une zone, ramené sur la carte affichée (la zone elle-même, ou son continent)
local function OnShownMap(shown, map, x, y)
    if map == shown then return x, y end
    if not (C_Map and C_Map.GetMapRectOnMap) then return end
    local ok, x1, x2, y1, y2 = pcall(C_Map.GetMapRectOnMap, map, shown)
    if not (ok and x1 and x2 and y1 and y2) or x2 - x1 <= 0 or x2 - x1 >= 0.9 then return end
    return x1 + x * (x2 - x1), y1 + y * (y2 - y1)
end

local function Place(f, canvas, scale, x, y)
    f:SetParent(canvas)
    f:SetFrameLevel(canvas:GetFrameLevel() + 30)
    f:SetScale(1 / scale)
    f:ClearAllPoints()
    f:SetPoint("CENTER", canvas, "TOPLEFT", x * canvas:GetWidth() * scale, -y * canvas:GetHeight() * scale)
    f:Show()
end

local function Text(pool, i, canvas)
    local f = pool[i]
    if not f then
        f = CreateFrame("Frame", nil, canvas)
        f:SetSize(60, 16)
        f.text = f:CreateFontString(nil, "OVERLAY")
        f.text:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
        f.text:SetPoint("CENTER")
        pool[i] = f
    end
    return f
end

-- au survol des niveaux d'une zone (30/12) : son nom, la pêche et les donjons
-- pêche pour ne presque rien laisser filer (valeurs du jeu d'origine, à confirmer sur Forever)
local FISHING = {}
for skill, maps in pairs({
    [25] = { 1429, 1426, 1438, 1411, 1412, 1420 },
    [75] = { 1436, 1432, 1439, 1413, 1421 },
    [150] = { 1433, 1442, 1440, 1431, 1424, 1437 },
    [225] = { 1441, 1416, 1417, 1443, 1434, 1445, 1435 },
    [300] = { 1444, 1425, 1446, 1447, 1449, 1448, 1422 },
    [425] = { 1428, 1423, 1452, 1451, 1430 },
}) do
    for _, m in ipairs(maps) do FISHING[m] = skill end
end
local function ZoneTip(self)
    local z = self.zone
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(z.map)
    CQ.Tip(self, (info and info.name) or "?", 1, 0.82, 0)
    GameTooltip:AddLine(string.format(T("Niveaux %d à %d", "Levels %d to %d"), z.lo, z.hi), 1, 1, 1)
    if FISHING[z.map] then
        GameTooltip:AddLine(string.format(T("Pêche conseillée : %d", "Fishing advised: %d"), FISHING[z.map]), 0.4, 0.8, 1)
    end
    local data, seen = Build(), {}
    for _, d in ipairs((data and data[z.map]) or {}) do
        if not seen[d.name] then
            seen[d.name] = true
            GameTooltip:AddLine(string.format(T("Donjon : %s", "Dungeon: %s"), d.name), 0.6, 1, 0.6)
        end
    end
    GameTooltip:Show()
end

local function Overlay()
    for _, f in ipairs(labels) do f:Hide() end
    for _, f in ipairs(docks) do f:Hide() end
    local wm = WorldMapFrame
    if not (DB and wm and wm:IsShown() and wm.GetMapID and wm.GetCanvas) then return end
    local shown, canvas = wm:GetMapID(), wm:GetCanvas()
    local scale = (wm.GetCanvasScale and wm:GetCanvasScale()) or 1
    local level = (UnitLevel and UnitLevel("player")) or 1
    local n = 0
    if DB.mappins.levels ~= false and CQ.MapZoneLevels then
        for _, z in ipairs(CQ.MapZoneLevels()) do
            -- sur la zone : en haut ; sur le continent : au milieu de la zone
            local x, y = OnShownMap(shown, z.map, 0.5, z.map == shown and 0.04 or 0.5)
            if x then
                n = n + 1
                local f = Text(labels, n, canvas)
                local color = (z.hi < level - 2 and "|cff999999") or (z.lo > level + 3 and "|cffff6655")
                    or (z.lo > level and "|cffff9933") or "|cff55ff55"
                f.text:SetText(string.format("%s%d-%d|r", color, z.lo, z.hi))
                f.zone = z
                f:EnableMouse(true)
                if f.SetMouseClickEnabled then f:SetMouseClickEnabled(false) end    -- la carte garde les clics
                f:SetScript("OnEnter", function(self) safe("carte : zone", ZoneTip, self) end)
                f:SetScript("OnLeave", CQ.TipHide)
                CQ.MapZoneLabel = CQ.MapZoneLabel or f
                Place(f, canvas, scale, x, y)
            end
        end
    end
    n = 0
    if DB.mappins.boats ~= false and CQ.TravelLinks then
        local side = UnitFactionGroup and UnitFactionGroup("player")
        for _, l in ipairs(CQ.TravelLinks) do
            if l[1] == nil or l[1] == side then
                for _, e in ipairs({ { l[2], l[3], l[4] }, { l[5], l[6], l[7] } }) do
                    local x, y = OnShownMap(shown, e[1], e[2], e[3])
                    if x then
                        n = n + 1
                        local f = Text(docks, n, canvas)
                        local name = T(l[8], l[9])
                        f.text:SetText("|cff66ccff" .. (name:match("^%S+") or name) .. "|r")
                        f.name = name
                        f:EnableMouse(true)
                        f:SetScript("OnEnter", function(self)
                            CQ.Tip(self, self.name, 1, 0.82, 0)
                            GameTooltip:AddLine(T("Position du quai approximative.", "Approximate dock position."), 0.6, 0.6, 0.6)
                            GameTooltip:Show()
                        end)
                        f:SetScript("OnLeave", CQ.TipHide)
                        Place(f, canvas, scale, x, y)
                    end
                end
            end
        end
    end
end
CQ.RefreshMapOverlay = function() safe("carte : niveaux et quais", Overlay) end

CQ.On("PLAYER_LOGIN", function()
    local wm = WorldMapFrame
    if not (wm and wm.HookScript) then return end
    wm:HookScript("OnShow", CQ.RefreshMapOverlay)
    if hooksecurefunc and wm.OnMapChanged then hooksecurefunc(wm, "OnMapChanged", CQ.RefreshMapOverlay) end
    if hooksecurefunc and wm.OnCanvasScaleChanged then hooksecurefunc(wm, "OnCanvasScaleChanged", CQ.RefreshMapOverlay) end
end)

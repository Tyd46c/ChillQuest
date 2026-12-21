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

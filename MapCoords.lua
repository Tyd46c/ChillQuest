-- ChillQuest - coordonnées sur la carte du monde (idée du 21/12, comme Leatrix Maps ou Mapster) :
-- en bas de la carte, tes coordonnées et celles de la souris (« 45.2, 67.8 »), comme dans les guides.
-- Le texte n'est mis à jour que carte ouverte (il vit dans la carte).
local ADDON, CQ = ...
local T, safe, On = CQ.T, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local box

local function Fmt(x, y) return string.format("%.1f, %.1f", x * 100, y * 100) end

-- Questie écrit déjà tes coordonnées en haut de la carte : pas la peine de les répéter (vu le 27/12)
local function Doubled()
    local p = Questie and Questie.db and Questie.db.profile
    return p and p.mapCoordinatesEnabled and true or false
end

local function Text()
    if Doubled() then return "" end
    local wm = WorldMapFrame
    local map = wm.GetMapID and wm:GetMapID()
    local parts = {}
    if map and C_Map and C_Map.GetPlayerMapPosition then
        local ok, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
        if ok and pos then
            local x, y = pos.x, pos.y
            if pos.GetXY then x, y = pos:GetXY() end
            if CQ.Plain(x) and x and y and (x > 0 or y > 0) then
                parts[#parts + 1] = "|cffffd100" .. T("Toi :", "You:") .. "|r " .. Fmt(x, y)
            end
        end
    end
    local sc = wm.ScrollContainer
    if sc and sc.GetNormalizedCursorPosition and sc.IsMouseOver and sc:IsMouseOver() then
        local ok, x, y = pcall(sc.GetNormalizedCursorPosition, sc)
        if ok and x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
            parts[#parts + 1] = "|cff9fd5ff" .. T("Souris :", "Mouse:") .. "|r " .. Fmt(x, y)
        end
    end
    return table.concat(parts, "     ")
end
CQ.MapCoordsText = Text

local function Build()
    local wm = WorldMapFrame
    if box or not wm then return end
    box = CreateFrame("Frame", "ChillQuestMapCoords", wm)
    box:SetSize(360, 18)
    local anchor = wm.ScrollContainer or wm
    box:SetPoint("BOTTOM", anchor, "BOTTOM", 0, 6)
    box:SetFrameLevel((wm:GetFrameLevel() or 1) + 50)
    box.bg = box:CreateTexture(nil, "BACKGROUND")
    box.bg:SetAllPoints()
    box.bg:SetColorTexture(0, 0, 0, 0.55)
    if CQ.Dress then CQ.Dress(box.bg, 0.75) end      -- allure commune (24/12)
    box.txt = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    box.txt:SetPoint("CENTER")
    local acc = 0
    box:SetScript("OnUpdate", function(self, dt)
        acc = acc + dt
        if acc < 0.1 then return end
        acc = 0
        local t = Text()
        self.txt:SetText(t)
        self:SetAlpha(t == "" and 0 or 1)      -- tout le cadre : son liseré restait seul (vu le 27/12)
    end)
end

local function Apply()
    if not (DB and WorldMapFrame) then return end
    if DB.mapcoords.on then Build() end
    if box then box:SetShown(DB.mapcoords.on and true or false) end
end
CQ.UpdateMapCoords = function() safe("coordonnées", Apply) end
On("PLAYER_LOGIN", CQ.UpdateMapCoords)

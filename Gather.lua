-- ChillQuest - le souvenir des plantes et des filons (idée du 21/12, comme GatherMate2, en simple) :
-- chaque plante cueillie et chaque filon miné est noté (nom, endroit), pour tous tes personnages. Ils
-- apparaissent ensuite sur la carte du monde et sur la minicarte : avec le temps, tu sais où repasser.
-- Clic sur un point de la carte : la flèche y va. Clic droit : l'oublier.
-- Rien n'est importé : seulement ce que TU as récolté (pas de base de données à tenir à jour).
local ADDON, CQ = ...
local T, safe, On, Print = CQ.T, CQ.safe, CQ.On, CQ.Print
local DB
CQ.UseDB(function(db) DB = db end)

local HERB = { [2366] = true, [2368] = true, [3570] = true, [11993] = true }      -- Cueillette (rangs)
local MINE = { [2575] = true, [2576] = true, [3564] = true, [10248] = true }      -- Minage (rangs)
local ICONS = { herb = "Interface\\Icons\\INV_Misc_Flower_02", ore = "Interface\\Icons\\INV_Ore_Copper_01" }
local NEAR = 0.004            -- deux récoltes plus proches que ça (en part de carte) : le même endroit
local MAX_PER_MAP = 400

local function Enabled() return DB and DB.gather and DB.gather.on end

local function SpellName(id)
    local n = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
    if not n and GetSpellInfo then n = GetSpellInfo(id) end
    return n
end

-- herbes ou minerai ? (par numéro, sinon par le nom du sort, pour les rangs que la liste ne connaît pas)
local function KindOf(spellID)
    if HERB[spellID] then return "herb" end
    if MINE[spellID] then return "ore" end
    local n = SpellName(spellID)
    if n and n == SpellName(2366) then return "herb" end
    if n and n == SpellName(2575) then return "ore" end
end

local function PlayerSpot()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
    local m = C_Map.GetBestMapForUnit("player")
    if not m then return nil end
    local ok, pos = pcall(C_Map.GetPlayerMapPosition, m, "player")
    if not (ok and pos) then return nil end
    local x, y = pos.x, pos.y
    if pos.GetXY then x, y = pos:GetXY() end
    if not (CQ.Plain(x) and x and y and x > 0 and y > 0) then return nil end
    return m, x, y
end

-- note une récolte : renvoie le point (nouveau ou déjà connu)
local function Note(kind, name, m, x, y)
    DB.gather.nodes = DB.gather.nodes or {}
    local list = DB.gather.nodes[m] or {}
    DB.gather.nodes[m] = list
    for _, p in ipairs(list) do
        if p.n == name and math.abs(p.x - x) < NEAR and math.abs(p.y - y) < NEAR then
            p.c = (p.c or 1) + 1
            p.t = time()
            return p
        end
    end
    if #list >= MAX_PER_MAP then table.remove(list, 1) end
    local p = { x = math.floor(x * 10000 + 0.5) / 10000, y = math.floor(y * 10000 + 0.5) / 10000, n = name, k = kind, c = 1, t = time() }
    list[#list + 1] = p
    return p
end
CQ.GatherNote = Note

------------------------------------------------------------------ repérer une récolte
local pending = {}            -- [castGUID] = { kind, name }
On("UNIT_SPELLCAST_SENT", function(unit, target, castGUID, spellID)
    if unit ~= "player" or not Enabled() then return end
    local kind = KindOf(spellID)
    if kind and type(target) == "string" and target ~= "" and castGUID then pending[castGUID] = { kind, target } end
end)
On("UNIT_SPELLCAST_SUCCEEDED", function(unit, castGUID)
    if unit ~= "player" then return end
    local p = castGUID and pending[castGUID]
    if not p then return end
    pending[castGUID] = nil
    safe("récoltes", function()
        local m, x, y = PlayerSpot()
        if m then Note(p[1], p[2], m, x, y) end
        if CQ.GatherRefresh then CQ.GatherRefresh() end
    end)
end)
On("UNIT_SPELLCAST_FAILED", function(unit, castGUID) if unit == "player" and castGUID then pending[castGUID] = nil end end)

------------------------------------------------------------------ carte du monde
local mapPins = {}
local function Forget(map, p)
    local list = DB.gather.nodes and DB.gather.nodes[map]
    if not list then return end
    for i, q in ipairs(list) do if q == p then table.remove(list, i) break end end
    Print(string.format(T("Oublié : %s.", "Forgotten: %s."), p.n))
    if CQ.GatherRefresh then CQ.GatherRefresh() end
end

local function PinTooltip(self)
    local p = self.p
    CQ.Tip(self, p.n, 1, 0.82, 0)
    GameTooltip:AddLine(string.format(T("Récolté %d fois ici", "Gathered %d time(s) here"), p.c or 1), 1, 1, 1)
    GameTooltip:AddLine(T("Clic : la flèche. Clic droit : l'oublier.", "Click: the arrow. Right-click: forget it."), 0.6, 0.8, 1)
    GameTooltip:Show()
end

local function RefreshMap()
    for _, pin in ipairs(mapPins) do pin:Hide() end
    if not Enabled() then return end
    local wm = WorldMapFrame
    if not (wm and wm:IsShown() and wm.GetMapID and wm.GetCanvas) then return end
    local map = wm:GetMapID()
    local list = DB.gather.nodes and DB.gather.nodes[map]
    if not list then return end
    local canvas = wm:GetCanvas()
    local w, h = canvas:GetWidth(), canvas:GetHeight()
    local scale = (wm.GetCanvasScale and wm:GetCanvasScale()) or 1
    for i, p in ipairs(list) do
        local pin = mapPins[i]
        if not pin then
            pin = CreateFrame("Button", nil, canvas)
            pin:SetSize(14, 14)
            pin.tex = pin:CreateTexture(nil, "OVERLAY")
            pin.tex:SetAllPoints()
            pin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            pin:SetScript("OnEnter", PinTooltip)
            pin:SetScript("OnLeave", CQ.TipHide)
            pin:SetScript("OnClick", function(self, button)
                if button == "RightButton" then Forget(self.map, self.p) return end
                CQ.TomTom:AddWaypoint(self.map, self.p.x, self.p.y, { title = self.p.n, from = "ChillQuest", persistent = false, crazy = true })
            end)
            mapPins[i] = pin
        end
        pin.p, pin.map = p, map
        pin.tex:SetTexture(ICONS[p.k] or ICONS.herb)
        pin:SetParent(canvas)
        pin:SetFrameLevel(canvas:GetFrameLevel() + 35)
        pin:SetScale(1 / scale)
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", canvas, "TOPLEFT", p.x * w * scale, -p.y * h * scale)
        pin:Show()
    end
end

------------------------------------------------------------------ minicarte
-- taille (en mètres / yards) de ce que montre la minicarte en plein air, selon le zoom
local MINI_YARDS = { [0] = 466.67, 400, 333.33, 266.67, 200, 133.33 }

local function MapSize(map)
    if C_Map.GetMapWorldSize then
        local ok, w, h = pcall(C_Map.GetMapWorldSize, map)
        if ok and CQ.Plain(w) and w and w > 0 then return w, h end
    end
    if C_Map.GetWorldPosFromMapPos and CreateVector2D then
        local ok, a, b = pcall(function()
            local _, p0 = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(0, 0))
            local _, p1 = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(1, 1))
            return math.abs(p0.y - p1.y), math.abs(p0.x - p1.x)
        end)
        if ok and a and a > 0 then return a, b end
    end
end

local miniPins = {}
local function MiniPin(i)
    local pin = miniPins[i]
    if pin then return pin end
    pin = CreateFrame("Frame", nil, Minimap)
    pin:SetSize(12, 12)
    pin:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 5)
    pin.tex = pin:CreateTexture(nil, "OVERLAY")
    pin.tex:SetAllPoints()
    pin:EnableMouse(true)
    pin:SetScript("OnEnter", PinTooltip)
    pin:SetScript("OnLeave", CQ.TipHide)
    miniPins[i] = pin
    return pin
end

local function RefreshMini()
    local used = 0
    local m, px, py = PlayerSpot()
    local list = m and DB.gather.nodes and DB.gather.nodes[m]
    local w, h = nil, nil
    if list then w, h = MapSize(m) end
    if list and w and Minimap and Minimap.GetZoom then
        local zoom = Minimap:GetZoom() or 0
        local radius = (MINI_YARDS[zoom] or 200) / 2
        local ppy = (Minimap:GetWidth() or 140) / 2 / radius
        local rot = 0
        if GetCVar and GetCVar("rotateMinimap") == "1" and GetPlayerFacing then
            local okF, f = pcall(GetPlayerFacing)
            if okF and CQ.Plain(f) and f then rot = -f end
        end
        local c, s = math.cos(rot), math.sin(rot)
        for _, p in ipairs(list) do
            local dx, dy = (p.x - px) * w, (p.y - py) * h            -- mètres : vers l'est, vers le sud
            if dx * dx + dy * dy < (radius * 0.92) ^ 2 and used < 40 then
                used = used + 1
                local rx, ry = dx * c - dy * s, dx * s + dy * c
                local pin = MiniPin(used)
                pin.p = p
                pin.tex:SetTexture(ICONS[p.k] or ICONS.herb)
                pin:ClearAllPoints()
                pin:SetPoint("CENTER", Minimap, "CENTER", rx * ppy, -ry * ppy)
                pin:Show()
            end
        end
    end
    for i = used + 1, #miniPins do miniPins[i]:Hide() end
end

-- moteur de la minicarte : tourne seulement s'il y a des récoltes notées sur ta carte
local driver = CreateFrame("Frame", "ChillQuestGatherMini", UIParent)
driver:Hide()
local acc = 0
driver:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    if acc < 0.2 then return end
    acc = 0
    safe("récoltes (minicarte)", RefreshMini)
end)

local function UpdateDriver()
    local on = Enabled() and DB.gather.mini ~= false
    local m = on and PlayerSpot()
    local has = m and DB.gather.nodes and DB.gather.nodes[m] and #DB.gather.nodes[m] > 0
    driver:SetShown(has and true or false)
    if not has then for _, pin in ipairs(miniPins) do pin:Hide() end end
end

CQ.GatherRefresh = function()
    safe("récoltes", RefreshMap)
    safe("récoltes", UpdateDriver)
end
CQ.GatherMiniRefresh = RefreshMini

On("PLAYER_LOGIN", function()
    local wm = WorldMapFrame
    if wm and wm.HookScript then
        wm:HookScript("OnShow", CQ.GatherRefresh)
        if hooksecurefunc and wm.OnMapChanged then hooksecurefunc(wm, "OnMapChanged", CQ.GatherRefresh) end
        if hooksecurefunc and wm.OnCanvasScaleChanged then hooksecurefunc(wm, "OnCanvasScaleChanged", CQ.GatherRefresh) end
    end
    CQ.GatherRefresh()
end)
On("ZONE_CHANGED_NEW_AREA", CQ.GatherRefresh)
On("PLAYER_ENTERING_WORLD", CQ.GatherRefresh)

-- ChillQuest - le souvenir des plantes et des filons (idée du 21/12, comme GatherMate2, en simple) :
-- chaque plante cueillie et chaque filon miné est noté (nom, endroit), pour tous tes personnages. Ils
-- apparaissent ensuite sur la carte du monde et sur la minicarte : avec le temps, tu sais où repasser.
-- Clic sur un point de la carte : la flèche y va. Clic droit : l'oublier.
-- Trois sources, montrées ensemble :
--   * tes récoltes ;
--   * celles de ta guilde : chaque membre qui a ChillQuest envoie ses nouvelles récoltes aux autres (canal
--     caché des addons), et un bouton envoie toutes les tiennes d'un coup ;
--   * celles de GatherMate2 et de GatherMate2_Data, s'ils sont installés : ChillQuest les lit sur place.
--     Rien n'est recopié dans ChillQuest : ces données appartiennent à leurs auteurs.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, safe, On, Print = CQ.T, CQ.safe, CQ.On, CQ.Print
local DB
CQ.UseDB(function(db) DB = db end)

local HERB = { [2366] = true, [2368] = true, [3570] = true, [11993] = true }      -- Cueillette (rangs)
local MINE = { [2575] = true, [2576] = true, [3564] = true, [10248] = true }      -- Minage (rangs)
local ICONS = { herb = "Interface\\Icons\\INV_Misc_Flower_02", ore = "Interface\\Icons\\INV_Ore_Copper_01" }
local NEAR = 0.004            -- deux récoltes plus proches que ça (en part de carte) : le même endroit
local MAX_PER_MAP = 400       -- tes récoltes et celles de la guilde, par carte
local MAX_MAP_PINS = 600      -- points dessinés sur la carte du monde
local PREFIX = "ChillQuest"   -- canal caché des addons (16 lettres au plus)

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

local function Round(v) return math.floor(v * 10000 + 0.5) / 10000 end

-- ajoute (ou retrouve) un point dans une liste ; renvoie le point et s'il est nouveau
local function Add(list, kind, name, x, y, by)
    for _, p in ipairs(list) do
        if p.n == name and math.abs(p.x - x) < NEAR and math.abs(p.y - y) < NEAR then return p, false end
    end
    if #list >= MAX_PER_MAP then table.remove(list, 1) end
    local p = { x = Round(x), y = Round(y), n = name, k = kind, c = 0, t = time(), by = by }
    list[#list + 1] = p
    return p, true
end

local function ListFor(store, m)
    DB.gather[store] = DB.gather[store] or {}
    local list = DB.gather[store][m] or {}
    DB.gather[store][m] = list
    return list
end

local Share     -- plus bas : envoie une récolte à la guilde

-- note une de tes récoltes : renvoie le point (nouveau ou déjà connu)
local function Note(kind, name, m, x, y)
    local p, new = Add(ListFor("nodes", m), kind, name, x, y)
    p.c = (p.c or 0) + 1
    p.t = time()
    if new then Share(m, p) end
    return p
end
CQ.GatherNote = Note

------------------------------------------------------------------ GatherMate2 (lu sur place, jamais recopié)
local GM_TYPES = { Herb = { "Herb Gathering", "herb" }, Mine = { "Mining", "ore" } }
local gmTables          -- { {table, kind, type}, ... } trouvées une fois
local gmCache = {}      -- [carte] = points décodés

local function GMTables()
    if gmTables then return gmTables end
    gmTables = {}
    if type(_G.GatherMate2) ~= "table" then return gmTables end
    for name, t in pairs(_G) do
        if type(name) == "string" and type(t) == "table" then
            local which = name:match("^GatherMate2(%a-)DB")       -- GatherMate2HerbDB, GatherMate2HerbDB<étiquette>...
            local ty = which and GM_TYPES[which]
            if ty then gmTables[#gmTables + 1] = { t, ty[2], ty[1] } end
        end
    end
    return gmTables
end

local function GMNodes(m)
    if DB.gather.gm == false then return nil end
    if gmCache[m] then return gmCache[m] end
    local out, gm = {}, _G.GatherMate2
    for _, e in ipairs(GMTables()) do
        local zone = e[1][m]
        if type(zone) == "table" then
            for coord, id in pairs(zone) do
                if type(coord) == "number" then
                    local x, y = math.floor(coord / 1000000) / 10000, math.floor(coord % 1000000 / 100) / 10000
                    local name
                    if gm and gm.GetNameForNode then
                        local ok, n = pcall(gm.GetNameForNode, gm, e[3], id)
                        if ok and type(n) == "string" then name = n end
                    end
                    out[#out + 1] = { x = x, y = y, n = name or "?", k = e[2], gm = true }
                end
            end
        end
    end
    gmCache[m] = out
    return out
end

-- tous les points d'une carte : les tiens, ceux de la guilde, ceux de GatherMate2
local function Nodes(m)
    local all = {}
    for _, store in ipairs({ "nodes", "shared" }) do
        local list = DB.gather[store] and DB.gather[store][m]
        if list then
            for _, p in ipairs(list) do p.store = store all[#all + 1] = p end
        end
    end
    local gm = GMNodes(m)
    if gm then for _, p in ipairs(gm) do all[#all + 1] = p end end
    return all
end
CQ.GatherNodes = Nodes

------------------------------------------------------------------ la guilde
local function CanShare()
    return Enabled() and DB.gather.share ~= false and IsInGuild and IsInGuild()
        and C_ChatInfo and C_ChatInfo.SendAddonMessage and true or false
end

local function Encode(m, p)
    return string.format("G1|%d|%.4f|%.4f|%s|%s", m, p.x, p.y, p.k == "ore" and "o" or "h", p.n)
end

local queue, sending = {}, false
local function Pump()
    local msg = table.remove(queue, 1)
    if not msg then sending = false return end
    if CanShare() then pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, "GUILD") end
    C_Timer.After(0.3, Pump)                  -- doucement : le jeu coupe ceux qui envoient trop vite
end
local function Send(msg)
    queue[#queue + 1] = msg
    if not sending then sending = true Pump() end
end

Share = function(m, p)
    if CanShare() then Send(Encode(m, p)) end
end

-- un clic dans les options : toutes tes récoltes à la guilde
CQ.GatherShareAll = function()
    if not CanShare() then
        Print(T("Pas de guilde, ou le partage est éteint.", "No guild, or sharing is off."))
        return
    end
    local n = 0
    for m, list in pairs(DB.gather.nodes or {}) do
        for _, p in ipairs(list) do Send(Encode(m, p)) n = n + 1 end
    end
    Print(string.format(T("%d récolte(s) envoyée(s) à la guilde (cela prend %d s).", "%d gathering spot(s) sent to the guild (takes %d s)."),
        n, math.ceil(n * 0.3)))
end

On("CHAT_MSG_ADDON", function(prefix, msg, channel, sender)
    if prefix ~= PREFIX or channel ~= "GUILD" or type(msg) ~= "string" or not Enabled() or DB.gather.share == false then return end
    local who = type(sender) == "string" and sender:match("^[^-]+") or "?"
    if who == UnitName("player") then return end
    local m, x, y, k, name = msg:match("^G1|(%d+)|([%d%.]+)|([%d%.]+)|([ho])|(.+)$")
    m, x, y = tonumber(m), tonumber(x), tonumber(y)
    if not (m and x and y and x > 0 and x < 1 and y > 0 and y < 1 and #name <= 60) then return end
    local p = Add(ListFor("shared", m), k == "o" and "ore" or "herb", name, x, y, who)
    p.c = (p.c or 0) + 1
    if CQ.GatherRefresh then CQ.GatherRefresh() end
end)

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
        if CQ.GatherCount then CQ.GatherCount(p[1]) end
        if CQ.GatherRefresh then CQ.GatherRefresh() end
    end)
end)
On("UNIT_SPELLCAST_FAILED", function(unit, castGUID) if unit == "player" and castGUID then pending[castGUID] = nil end end)

------------------------------------------------------------------ carte du monde
local mapPins = {}
local function Forget(map, p)
    local list = p.store and DB.gather[p.store] and DB.gather[p.store][map]
    if not list then return end
    for i, q in ipairs(list) do if q == p then table.remove(list, i) break end end
    Print(string.format(T("Oublié : %s.", "Forgotten: %s."), p.n))
    if CQ.GatherRefresh then CQ.GatherRefresh() end
end
CQ.GatherForget = Forget

local function PinTooltip(self)
    local p = self.p
    CQ.Tip(self, p.n, 1, 0.82, 0)
    if p.gm then
        GameTooltip:AddLine(T("D'après GatherMate2", "From GatherMate2"), 0.7, 0.7, 0.7)
    elseif p.store == "shared" then
        GameTooltip:AddLine(string.format(T("Partagé par %s (guilde)", "Shared by %s (guild)"), p.by or "?"), 0.25, 1, 0.25)
    else
        GameTooltip:AddLine(string.format(T("Récolté %d fois ici", "Gathered %d time(s) here"), p.c or 1), 1, 1, 1)
    end
    GameTooltip:AddLine(p.gm and T("Clic : la flèche.", "Click: the arrow.")
        or T("Clic : la flèche. Clic droit : l'oublier.", "Click: the arrow. Right-click: forget it."), 0.6, 0.8, 1)
    GameTooltip:Show()
end

local function RefreshMap()
    for _, pin in ipairs(mapPins) do pin:Hide() end
    if not Enabled() or DB.gather.map == false then return end
    local wm = WorldMapFrame
    if not (wm and wm:IsShown() and wm.GetMapID and wm.GetCanvas) then return end
    local map = wm:GetMapID()
    local list = map and Nodes(map)
    if not list or #list == 0 then return end
    local canvas = wm:GetCanvas()
    local w, h = canvas:GetWidth(), canvas:GetHeight()
    local scale = (wm.GetCanvasScale and wm:GetCanvasScale()) or 1
    for i, p in ipairs(list) do
        if i > MAX_MAP_PINS then break end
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
                if button == "RightButton" then if not self.p.gm then Forget(self.map, self.p) end return end
                CQ.TomTom:AddWaypoint(self.map, self.p.x, self.p.y, { title = self.p.n, from = "ChillQuest", persistent = false, crazy = true })
            end)
            mapPins[i] = pin
        end
        pin.p, pin.map = p, map
        pin.tex:SetTexture(ICONS[p.k] or ICONS.herb)
        pin.tex:SetAlpha(p.gm and 0.7 or 1)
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
    pin:SetSize(11, 11)
    pin:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 5)
    pin.tex = pin:CreateTexture(nil, "OVERLAY")
    pin.tex:SetAllPoints()
    -- clignotement lent (demandé le 24/12) : on voit dessous les vraies plantes du pistage du jeu ;
    -- une animation du jeu, rien ne tourne en Lua pour ça
    pin.blink = pin:CreateAnimationGroup()
    local fade = pin.blink:CreateAnimation("Alpha")
    if fade.SetFromAlpha then fade:SetFromAlpha(1) fade:SetToAlpha(0.15) end
    fade:SetDuration(1.4)
    if fade.SetSmoothing then fade:SetSmoothing("IN_OUT") end
    pin.blink:SetLooping("BOUNCE")
    pin:EnableMouse(true)
    pin:SetScript("OnEnter", PinTooltip)
    pin:SetScript("OnLeave", CQ.TipHide)
    miniPins[i] = pin
    return pin
end

local miniMap, miniList          -- liste de la carte en cours, refaite seulement quand la carte change
local wantNear = {}              -- réutilisée à chaque passage (pas de table neuve 5 fois par seconde)
local function RefreshMini()
    local hollow = DB and DB.gather and DB.gather.hollow ~= false
    local used = 0
    local m, px, py = PlayerSpot()
    if m ~= miniMap then miniMap, miniList = m, m and Nodes(m) or nil end
    local list = miniList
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
        local r2 = (radius * 0.92) ^ 2
        -- moins brouillon (demandé le 24/12) : les plus proches seulement (15 au plus), celles cueillies il y a
        -- moins de 10 min cachées (la plante n'y est plus), les lointaines plus pâles, l'icône de pistage du jeu
        local now, near = time(), wantNear
        for k in pairs(near) do near[k] = nil end
        for _, p in ipairs(list) do
            local dx, dy = (p.x - px) * w, (p.y - py) * h                -- mètres : vers l'est, vers le sud
            local d2 = dx * dx + dy * dy
            if d2 < r2 then near[#near + 1] = { p = p, dx = dx, dy = dy, d2 = d2, picked = p.t and now - p.t < 600 } end
        end
        table.sort(near, function(a, b) return a.d2 < b.d2 end)
        local maxPins = (DB.gather.miniMax or 15)
        for _, e in ipairs(near) do
            if used >= maxPins then break end
            used = used + 1
            local p = e.p
            local rx, ry = e.dx * c - e.dy * s, e.dx * s + e.dy * c
            local pin = MiniPin(used)
            pin.p = p
            pin.tex:SetTexture(ICONS[p.k] or ICONS.herb)
            pin.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            pin.tex:SetShown(not hollow)
            pin:SetSize(hollow and 16 or 11, hollow and 16 or 11)
            if not pin.ring then
                pin.ring = {}
                for i = 1, 12 do
                    local d = pin:CreateTexture(nil, "OVERLAY")
                    d:SetSize(2.4, 2.4)
                    d:SetPoint("CENTER", pin, "CENTER", 7 * math.cos(i * math.pi / 6), 7 * math.sin(i * math.pi / 6))
                    pin.ring[i] = d
                end
            end
            local far = math.sqrt(e.d2 / r2)                                 -- 0 = sur toi, 1 = au bord
            -- cueillie il y a moins de 10 min : la plante n'y est plus, le point reste très pâle (sans clignoter)
            local alpha = e.picked and 0.25 or ((p.gm and 0.75 or 1) * (1 - 0.5 * far))
            pin.tex:SetAlpha(alpha)
            for _, d in ipairs(pin.ring) do
                if p.k == "herb" then d:SetColorTexture(0.3, 1, 0.35, alpha) else d:SetColorTexture(1, 0.5, 0.15, alpha) end
                d:SetShown(hollow)
            end
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", Minimap, "CENTER", rx * ppy, -ry * ppy)
            pin:Show()
            local blink = DB.gather.blink ~= false and not e.picked
            if blink and not pin.blink:IsPlaying() then pin.blink:Play() elseif not blink and pin.blink:IsPlaying() then pin.blink:Stop() end
        end
    end
    for i = used + 1, #miniPins do miniPins[i]:Hide() end
end

-- moteur de la minicarte : tourne seulement s'il y a des récoltes connues sur ta carte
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
    local has = m and #Nodes(m) > 0
    driver:SetShown(has and true or false)
    if not has then for _, pin in ipairs(miniPins) do pin:Hide() end end
end

CQ.GatherRefresh = function()
    miniMap, miniList = nil, nil
    gmCache = {}
    safe("récoltes", RefreshMap)
    safe("récoltes", UpdateDriver)
end
CQ.GatherMiniRefresh = RefreshMini

On("PLAYER_LOGIN", function()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
    local wm = WorldMapFrame
    if wm and wm.HookScript then
        wm:HookScript("OnShow", CQ.GatherRefresh)
        if hooksecurefunc and wm.OnMapChanged then hooksecurefunc(wm, "OnMapChanged", CQ.GatherRefresh) end
        if hooksecurefunc and wm.OnCanvasScaleChanged then hooksecurefunc(wm, "OnCanvasScaleChanged", CQ.GatherRefresh) end
    end
    gmTables = nil                -- GatherMate2 et ses données sont chargés maintenant
    CQ.GatherRefresh()
end)
On("ZONE_CHANGED_NEW_AREA", CQ.GatherRefresh)
On("PLAYER_ENTERING_WORLD", CQ.GatherRefresh)

-- ChillQuest - navigation (comme TomTom) : des points sur la carte, une flèche qui montre la direction et la
-- distance, /way pour poser un point, une épingle sur la carte du monde.
--   * ChillQuest s'en sert pour ses propres flèches (quête suivante, corps, composants de métier) : ce module
--     offre les mêmes fonctions que celles de TomTom dont ChillQuest a besoin. Si TomTom est chargé, c'est
--     TomTom qui sert, et ce module ne fait rien ;
--   * la flèche : glisser pour la déplacer (Alt + glisser si les éléments sont verrouillés), clic droit :
--     retirer ce point, Maj + clic droit : retirer tous les points ;
--   * à l'arrivée (15 mètres par défaut), le point disparaît et la flèche passe au plus proche des autres ;
--   * /way 45,2 60,1 Titre  (carte où tu es)   ·   /way #1429 45 60 Titre  (numéro de carte).
-- Idée de TomTom (Cladhaire), écrite pour ChillQuest : rien n'y est recopié.
local ADDON, CQ = ...
local T, Print, safe = CQ.T, CQ.Print, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local Nav = { db = { profile = { arrow = { arrival = 15 } } }, private = {} }
local points = {}                  -- [uid] = true (uid = table { map, x, y, title, persistent })
local target                       -- point visé par la flèche
local callbacks = {}               -- [événement] = { [propriétaire] = fonction }

local function Fire(event, ...)
    for _, fn in pairs(callbacks[event] or {}) do pcall(fn, event, ...) end
end

------------------------------------------------------------------ où est le point, vu d'ici
-- position du joueur et du point dans les coordonnées du monde (x vers le nord, y vers l'ouest)
local function World(map, x, y)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return end
    local ok, cont, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if ok and cont and pos then return cont, pos.x, pos.y end
end

local function PlayerWorld()
    local m, x, y = CQ.PlayerPos()
    if not (m and x and y) then return end
    return World(m, x, y)
end

-- distance (mètres du jeu, « yards ») et direction (radians, 0 = nord, sens inverse des aiguilles)
local function Vector(uid)
    if not (uid and points[uid]) then return end
    local c1, px, py = PlayerWorld()
    local c2, tx, ty = World(uid.map, uid.x, uid.y)
    if not (c1 and c2 and c1 == c2) then return end
    local dn, dw = tx - px, ty - py
    return math.sqrt(dn * dn + dw * dw), math.atan2(dw, dn)
end

------------------------------------------------------------------ les fonctions que ChillQuest utilise
function Nav:AddWaypoint(map, x, y, opts)
    if type(map) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then return nil end
    opts = opts or {}
    local uid = { map = map, x = x, y = y, title = opts.title, persistent = opts.persistent,
                  from = opts.from, arrival = opts.arrivaldistance or opts.cleardistance }
    points[uid] = true
    if opts.crazy ~= false then self:SetCrazyArrow(uid, uid.arrival, opts.title) end
    if CQ.RefreshNavPins then CQ.RefreshNavPins() end
    return uid
end

function Nav:RemoveWaypoint(uid)
    if not (uid and points[uid]) then return end
    points[uid] = nil
    if target == uid then
        target = nil
        Fire("ArrowTargetChanged", nil)
    end
    if CQ.RefreshNavPins then CQ.RefreshNavPins() end
end

function Nav:IsValidWaypoint(uid) return uid ~= nil and points[uid] == true end

function Nav:SetCrazyArrow(uid, arrival, title)
    if not (uid and points[uid]) then return end
    target = uid
    if arrival then uid.arrival = arrival end
    if title then uid.title = title end
    Fire("ArrowTargetChanged", uid)
    if CQ.ShowNavArrow then CQ.ShowNavArrow() end
end

function Nav:GetDistanceToWaypoint(uid) return (Vector(uid)) end
function Nav:GetDirectionToWaypoint(uid) return select(2, Vector(uid)) end

function Nav.RegisterCallback(owner, event, fn)
    callbacks[event] = callbacks[event] or {}
    callbacks[event][owner] = fn
end

function Nav:ShowHideCrazyArrow() if CQ.ShowNavArrow then CQ.ShowNavArrow() end end
function Nav.private.GetCrazyArrowTarget() return target end

-- le plus proche des points restants (après une arrivée)
local function Closest()
    local best, bestD
    for uid in pairs(points) do
        local d = Vector(uid)
        if d and (not bestD or d < bestD) then best, bestD = uid, d end
    end
    return best
end

-- ChillQuest parle à « TomTom » par CQ.TomTom : le vrai s'il est chargé, sinon celui-ci (vérifié à chaque fois)
local function Real()
    local r = rawget(_G, "TomTom")
    if type(r) == "table" and r.AddWaypoint and r ~= Nav then return r end
end
setmetatable(CQ, { __index = function(_, k) if k == "TomTom" then return Real() or Nav end end })
CQ.Nav = Nav
local function Ours() return Real() == nil end

------------------------------------------------------------------ la flèche
local arrow = CreateFrame("Button", "ChillQuestNavArrow", UIParent)
arrow:SetSize(56, 56)
arrow:SetPoint("TOP", UIParent, "TOP", 0, -90)
arrow:SetFrameStrata("MEDIUM")
arrow:RegisterForClicks("RightButtonUp")
arrow:Hide()
arrow.img = arrow:CreateTexture(nil, "ARTWORK")
arrow.img:SetSize(40, 40)
arrow.img:SetPoint("CENTER")
arrow.img:SetTexture("Interface\\Minimap\\MinimapArrow")
arrow.title = arrow:CreateFontString(nil, "OVERLAY")
arrow.title:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
arrow.title:SetPoint("TOP", arrow, "BOTTOM", 0, 2)
arrow.title:SetTextColor(1, 0.82, 0)
arrow.dist = arrow:CreateFontString(nil, "OVERLAY")
arrow.dist:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
arrow.dist:SetPoint("TOP", arrow.title, "BOTTOM", 0, -1)
if CQ.Movable then CQ.Movable(arrow, "navarrow", true) end

local function DistText(yards)
    if CQ.Lang() == "en" then return string.format("%d yd", math.floor(yards + 0.5)) end
    local m = yards * 0.9144
    if m >= 1000 then return (string.format("%.1f km", m / 1000):gsub("%.", ",")) end
    return string.format("%d m", math.floor(m + 0.5))
end

local acc = 0
arrow:SetScript("OnUpdate", function(self, dt)
    acc = acc + dt
    if acc < 0.05 then return end
    acc = 0
    if not target then self:Hide() return end
    local d, dir = Vector(target)
    self.title:SetText(target.title or "")
    local facing = GetPlayerFacing and GetPlayerFacing()
    if not d or type(facing) ~= "number" then
        self.img:SetVertexColor(0.5, 0.5, 0.5)
        self.dist:SetText(T("(autre carte)", "(other map)"))
        return
    end
    local arrival = target.arrival or Nav.db.profile.arrow.arrival or 15
    if d <= arrival then
        local done = target
        Nav:RemoveWaypoint(done)
        local nxt = Closest()
        if nxt then Nav:SetCrazyArrow(nxt) else self:Hide() end
        if DB and DB.sound and PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.MAP_PING) or 3175) end
        return
    end
    self.img:SetRotation(dir - facing)
    -- vert droit devant, rouge derrière
    local off = math.abs(((dir - facing + math.pi) % (2 * math.pi)) - math.pi) / math.pi
    self.img:SetVertexColor(off, 1 - off * 0.7, 0.1)
    self.dist:SetText(DistText(d))
end)
arrow:SetScript("OnClick", function(_, button)
    if button ~= "RightButton" then return end
    if IsShiftKeyDown and IsShiftKeyDown() then
        for uid in pairs(points) do points[uid] = nil end
        target = nil
        Fire("ArrowTargetChanged", nil)
        if CQ.RefreshNavPins then CQ.RefreshNavPins() end
    elseif target then
        Nav:RemoveWaypoint(target)
        local nxt = Closest()
        if nxt then Nav:SetCrazyArrow(nxt) end
    end
end)
arrow:SetScript("OnEnter", function(self)
    CQ.Tip(self, T("Flèche ChillQuest", "ChillQuest arrow"), 1, 0.82, 0)
    GameTooltip:AddLine(T("Clic droit : retirer ce point. Maj + clic droit : tous. Glisser : déplacer.",
        "Right-click: remove this point. Shift + right-click: all. Drag: move."), 1, 1, 1, true)
    GameTooltip:Show()
end)
arrow:SetScript("OnLeave", CQ.TipHide)

CQ.ShowNavArrow = function()
    if not Ours() then return end
    local hidden = DB and DB.arrowFeet and DB.arrowFeet.on      -- la flèche au sol la remplace
    arrow:SetShown(target ~= nil and not hidden)
    if DB then arrow:SetScale(DB.nav.scale or 1) end
end

------------------------------------------------------------------ épingles sur la carte du monde
local pins = {}
CQ.RefreshNavPins = function()
    if not Ours() then return end
    local wm = WorldMapFrame
    if not (wm and wm.GetMapID and wm.GetCanvas) then return end
    for _, p in ipairs(pins) do p:Hide() end
    if not wm:IsShown() then return end
    local map = wm:GetMapID()
    local canvas = wm:GetCanvas()
    if not (map and canvas) then return end
    local w, h = canvas:GetWidth(), canvas:GetHeight()
    local scale = (wm.GetCanvasScale and wm:GetCanvasScale()) or 1
    local i = 0
    for uid in pairs(points) do
        local x, y = uid.x, uid.y
        if uid.map ~= map and C_Map.GetMapPosFromWorldPos then
            local cont, wx, wy = World(uid.map, uid.x, uid.y)
            x, y = nil, nil
            if cont then
                local ok, _, pos = pcall(C_Map.GetMapPosFromWorldPos, cont, CreateVector2D(wx, wy), map)
                if ok and pos then x, y = pos.x, pos.y end
            end
        end
        if x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
            i = i + 1
            local p = pins[i]
            if not p then
                p = CreateFrame("Frame", nil, canvas)
                p:SetSize(20, 20)
                p.tex = p:CreateTexture(nil, "OVERLAY")
                p.tex:SetAllPoints()
                p.tex:SetTexture("Interface\\Minimap\\POIIcons")
                if p.tex.SetAtlas then pcall(p.tex.SetAtlas, p.tex, "Waypoint-MapPin-Untracked") end
                p:EnableMouse(true)
                p:SetScript("OnEnter", function(self)
                    CQ.Tip(self, self.title or T("Point", "Waypoint"), 1, 0.82, 0)
                    GameTooltip:Show()
                end)
                p:SetScript("OnLeave", CQ.TipHide)
                pins[i] = p
            end
            p:SetParent(canvas)
            p:SetFrameLevel(canvas:GetFrameLevel() + 50)
            p:SetScale(1 / scale)
            p:ClearAllPoints()
            p:SetPoint("CENTER", canvas, "TOPLEFT", x * w * scale, -y * h * scale)
            p.title = uid.title
            p:Show()
        end
    end
end

do
    CQ.On("PLAYER_LOGIN", function()
        local wm = WorldMapFrame
        if wm and wm.HookScript then
            wm:HookScript("OnShow", function() safe("carte", CQ.RefreshNavPins) end)
            if hooksecurefunc and wm.OnMapChanged then
                hooksecurefunc(wm, "OnMapChanged", function() safe("carte", CQ.RefreshNavPins) end)
            end
            if hooksecurefunc and wm.OnCanvasScaleChanged then
                hooksecurefunc(wm, "OnCanvasScaleChanged", function() safe("carte", CQ.RefreshNavPins) end)
            end
        end
    end)
end

------------------------------------------------------------------ /way
local function Num(s) return tonumber((tostring(s or ""):gsub(",", "."))) end

local function Way(msg)
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "" or msg == "?" then
        Print(T("/way 45,2 60,1 Titre  ·  /way #1429 45 60 Titre  ·  /way effacer", "/way 45.2 60.1 Title  ·  /way #1429 45 60 Title  ·  /way clear"))
        return
    end
    if msg == "effacer" or msg == "clear" or msg == "reset" then
        for uid in pairs(points) do points[uid] = nil end
        target = nil
        Fire("ArrowTargetChanged", nil)
        CQ.RefreshNavPins()
        Print(T("Tous les points sont retirés.", "All waypoints removed."))
        return
    end
    local map = msg:match("^#(%d+)")
    if map then map = tonumber(map) msg = msg:gsub("^#%d+%s*", "") end
    local a, b, rest = msg:match("^(%d+[%.,]?%d*)[%s,]+(%d+[%.,]?%d*)%s*(.*)$")
    local x, y = Num(a), Num(b)
    if not (x and y) then Print(T("Coordonnées non comprises : ", "Coordinates not understood: ") .. msg) return end
    map = map or CQ.PlayerPos()
    if not map then Print(T("Le jeu ne dit pas sur quelle carte tu es.", "The game doesn't say which map you're on.")) return end
    local title = (rest and rest ~= "") and rest or string.format("%.1f, %.1f", x, y)
    CQ.TomTom:AddWaypoint(map, x / 100, y / 100, { title = title, from = "ChillQuest", persistent = true, crazy = true })
    Print(string.format(T("Point posé : %s", "Waypoint set: %s"), title))
end
CQ.WayCommand = Way

if not Real() then
    SLASH_CHILLQUESTWAY1 = "/way"
    SLASH_CHILLQUESTWAY2 = "/chway"
    SlashCmdList.CHILLQUESTWAY = function(msg) safe("way", Way, msg) end
end

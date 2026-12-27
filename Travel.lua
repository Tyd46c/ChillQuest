-- ChillQuest - le trajet le plus rapide (idée du 23/12, inspirée de Shortest Path Forever : rien n'y est
-- recopié). Un bouton « Trajet » sous la flèche : ChillQuest cherche le chemin le plus rapide jusqu'au point
-- visé, avec :
--   * les points de vol que CE personnage connaît (notés chaque fois que tu ouvres la carte d'un maître de vol) ;
--   * les bateaux, zeppelins et le tram de ta faction (positions des quais approximatives) ;
--   * ta pierre de foyer (l'endroit est noté quand tu la lies chez un aubergiste), si elle est prête ;
--   * les téléportations de mage que tu connais, si tu as une rune.
-- Une petite fenêtre donne les étapes et le temps estimé ; la flèche montre l'étape en cours. Le trajet est
-- recalculé toutes les 2 secondes : si tu prends un autre chemin, il suit. À pied, la flèche va tout droit :
-- un addon ne connaît pas le relief (montagnes, falaises).
local ADDON, CQ = ...
local T, safe, On, Print = CQ.T, CQ.safe, CQ.On, CQ.Print
local DB
CQ.UseDB(function(db) DB = db end)

local FLY_SPEED, FLY_DETOUR, FLY_WAIT = 30, 1.2, 20        -- mètres du jeu par seconde ; les vols font des détours
local BOAT, TRAM, CAST = 180, 90, 35                        -- secondes (attente + trajet, ou incantation + chargement)

------------------------------------------------------------------ données fixes
-- bateaux, zeppelins, tram : { faction, carte A, x, y, carte B, x, y, nom FR, nom EN, durée }
local LINKS = {
    { "Alliance", 1437, 0.046, 0.571, 1445, 0.715, 0.563, "Bateau Menethil - Theramore", "Boat Menethil - Theramore", BOAT },
    { "Alliance", 1437, 0.044, 0.644, 1439, 0.324, 0.438, "Bateau Menethil - Auberdine", "Boat Menethil - Auberdine", BOAT },
    { "Alliance", 1439, 0.332, 0.400, 1438, 0.549, 0.968, "Bateau Auberdine - Rut'theran", "Boat Auberdine - Rut'theran", BOAT },
    { "Alliance", 1453, 0.670, 0.330, 1455, 0.764, 0.510, "Tram des profondeurs", "Deeprun Tram", TRAM },
    { nil,        1434, 0.258, 0.731, 1413, 0.637, 0.386, "Bateau Baie-du-Butin - Cabestan", "Boat Booty Bay - Ratchet", BOAT },
    { "Horde",    1411, 0.508, 0.136, 1420, 0.607, 0.588, "Zeppelin Orgrimmar - Fossoyeuse", "Zeppelin Orgrimmar - Undercity", BOAT },
    { "Horde",    1411, 0.506, 0.126, 1434, 0.316, 0.292, "Zeppelin Orgrimmar - Grom'gol", "Zeppelin Orgrimmar - Grom'gol", BOAT },
    { "Horde",    1420, 0.618, 0.590, 1434, 0.314, 0.302, "Zeppelin Fossoyeuse - Grom'gol", "Zeppelin Undercity - Grom'gol", BOAT },
}
CQ.TravelLinks = LINKS               -- montrés sur la carte du monde (MapPins.lua)
CQ.TravelLinks = LINKS
-- téléportations de mage : numéro du sort, carte de la ville d'arrivée
local TELEPORTS = {
    { 3561, 1453, "Alliance" }, { 3562, 1455, "Alliance" }, { 3565, 1457, "Alliance" },
    { 3567, 1454, "Horde" }, { 3563, 1458, "Horde" }, { 3566, 1456, "Horde" },
}
local RUNE, HEARTHSTONE = 17031, 6948

------------------------------------------------------------------ positions
local function World(map, x, y)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D and map and x and y) then return end
    local ok, cont, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if ok and cont and pos then return cont, pos.x, pos.y end
end
local function Me() return (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "") end
local function Store()
    DB.travel = DB.travel or {}
    DB.travel.taxi = DB.travel.taxi or {}
    DB.travel.hearth = DB.travel.hearth or {}
    DB.travel.taxi[Me()] = DB.travel.taxi[Me()] or {}
    return DB.travel
end

-- les points de vol connus, notés à l'ouverture de la carte d'un maître de vol
local function LearnTaxi()
    if not (C_TaxiMap and C_TaxiMap.GetAllTaxiNodes) then return end
    local map = (GetTaxiMapID and GetTaxiMapID()) or (C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
    if not map then return end
    local ok, nodes = pcall(C_TaxiMap.GetAllTaxiNodes, map)
    if not (ok and type(nodes) == "table") then return end
    local known, unreachable = Store().taxi[Me()], Enum and Enum.FlightPathState and Enum.FlightPathState.Unreachable or 2
    for _, n in ipairs(nodes) do
        if n.nodeID and n.position and n.state ~= unreachable then
            known[n.nodeID] = { n = n.name, m = map, x = n.position.x, y = n.position.y }
        end
    end
end
On("TAXIMAP_OPENED", function() safe("trajet", LearnTaxi) end)
CQ.TravelLearnTaxi = LearnTaxi

-- la pierre de foyer : on note où tu es quand tu la lies
local function LearnHearth()
    local m, x, y = CQ.PlayerPos()
    if m and x and y then Store().hearth[Me()] = { m = m, x = x, y = y, n = GetBindLocation and GetBindLocation() } end
end
On("HEARTHSTONE_BOUND", function() safe("trajet", LearnHearth) end)
On("PLAYER_BINDING_CHANGED", function() safe("trajet", LearnHearth) end)
CQ.TravelLearnHearth = LearnHearth

local function HearthReady()
    local count = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(HEARTHSTONE)) or (GetItemCount and GetItemCount(HEARTHSTONE)) or 0
    if (tonumber(count) or 0) < 1 then return false end
    local cd = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if not cd then return true end
    local ok, start, dur = pcall(cd, HEARTHSTONE)
    if not ok then return true end
    start, dur = tonumber(start) or 0, tonumber(dur) or 0
    return start == 0 or start + dur - GetTime() <= 0
end

local function Known(spell)
    if IsPlayerSpell then local ok, k = pcall(IsPlayerSpell, spell) if ok and k then return true end end
    if IsSpellKnown then local ok, k = pcall(IsSpellKnown, spell) if ok and k then return true end end
    return false
end

------------------------------------------------------------------ le calcul (Dijkstra sur un petit graphe)
-- un point : { c = continent, wx, wy, m, x, y (pour la flèche), label = texte }
local function Point(m, x, y, label)
    local c, wx, wy = World(m, x, y)
    if c then return { c = c, wx = wx, wy = wy, m = m, x = x, y = y, label = label } end
end
local function Dist(a, b) return math.sqrt((a.wx - b.wx) ^ 2 + (a.wy - b.wy) ^ 2) end

local function Plan(goal)
    local pm, px, py = CQ.PlayerPos()
    local start = pm and Point(pm, px, py, T("Ici", "Here"))
    local dest = goal and Point(goal.map, goal.x, goal.y, goal.title or T("Arrivée", "Arrival"))
    if not (start and dest) then return nil end
    local walk = ((UnitLevel("player") or 1) >= 40) and 11 or 7
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local pts, edges = { start, dest }, {}
    local function Add(p) if p then pts[#pts + 1] = p return #pts end end
    local function Edge(a, b, cost, kind, text) edges[#edges + 1] = { a = a, b = b, cost = cost, kind = kind, text = text } end
    -- points de vol
    local taxi = {}
    for _, n in pairs((DB.travel and DB.travel.taxi and DB.travel.taxi[Me()]) or {}) do
        local i = Add(Point(n.m, n.x, n.y, n.n))
        if i then taxi[#taxi + 1] = i end
    end
    for _, i in ipairs(taxi) do
        for _, j in ipairs(taxi) do
            if i ~= j and pts[i].c == pts[j].c then
                Edge(i, j, Dist(pts[i], pts[j]) * FLY_DETOUR / FLY_SPEED + FLY_WAIT, "fly",
                     string.format(T("Vol jusqu'à %s", "Fly to %s"), pts[j].label or "?"))
            end
        end
    end
    -- bateaux, zeppelins, tram
    for _, l in ipairs(LINKS) do
        if l[1] == nil or l[1] == faction then
            local name = T(l[8], l[9])
            local a = Add(Point(l[2], l[3], l[4], name))
            local b = Add(Point(l[5], l[6], l[7], name))
            if a and b then
                Edge(a, b, l[10], "boat", name) Edge(b, a, l[10], "boat", name)
            end
        end
    end
    -- pierre de foyer et téléportations : seulement depuis l'endroit où tu es
    local h = DB.travel and DB.travel.hearth and DB.travel.hearth[Me()]
    if h and HearthReady() then
        local i = Add(Point(h.m, h.x, h.y, h.n or T("ton auberge", "your inn")))
        if i then Edge(1, i, CAST, "hearth", string.format(T("Pierre de foyer : %s", "Hearthstone: %s"), pts[i].label)) end
    end
    -- chaman : Rappel astral (comme la pierre de foyer) ; druide : Reflet-de-Lune (sans rune)
    local function Spell(id)
        return (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id)) or "?"
    end
    if h and Known(556) then
        local i = Add(Point(h.m, h.x, h.y, h.n or T("ton auberge", "your inn")))
        if i then Edge(1, i, CAST, "hearth", Spell(556)) end
    end
    if Known(18960) then
        local i = Add(Point(1450, 0.56, 0.32, Spell(18960)))
        if i then Edge(1, i, CAST, "tp", Spell(18960)) end
    end
    local runes = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(RUNE)) or (GetItemCount and GetItemCount(RUNE)) or 0
    if (tonumber(runes) or 0) > 0 then
        for _, tp in ipairs(TELEPORTS) do
            if tp[3] == faction and Known(tp[1]) then
                local name = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(tp[1])) or (GetSpellInfo and GetSpellInfo(tp[1])) or "?"
                local i = Add(Point(tp[2], 0.5, 0.5, name))
                if i then Edge(1, i, CAST, "tp", name) end
            end
        end
    end
    -- à pied : entre deux points du même continent (jamais vers le point de départ)
    for i = 1, #pts do
        for j = 2, #pts do
            if i ~= j and pts[i].c == pts[j].c then
                Edge(i, j, Dist(pts[i], pts[j]) / walk, "walk",
                     string.format(T("À pied : %s", "Walk: %s"), pts[j].label or "?"))
            end
        end
    end
    -- Dijkstra (une centaine de points au plus : la version simple suffit)
    local out = {}
    for _, e in ipairs(edges) do out[e.a] = out[e.a] or {} table.insert(out[e.a], e) end
    local best, via, done = { [1] = 0 }, {}, {}
    while true do
        local u, du
        for i, d in pairs(best) do if not done[i] and (not du or d < du) then u, du = i, d end end
        if not u or u == 2 then break end
        done[u] = true
        for _, e in ipairs(out[u] or {}) do
            local nd = du + e.cost
            if not best[e.b] or nd < best[e.b] then best[e.b], via[e.b] = nd, e end
        end
    end
    if not best[2] then return nil end
    local steps, k = {}, 2
    while via[k] do
        local e = via[k]
        if not (e.kind == "walk" and Dist(pts[e.a], pts[e.b]) < 30) then          -- tu y es déjà
            table.insert(steps, 1, { kind = e.kind, text = e.text, cost = e.cost, to = pts[e.b] })
        end
        k = e.a
    end
    return { steps = steps, total = best[2] }
end
CQ.TravelPlan = Plan

------------------------------------------------------------------ la fenêtre et la flèche
local MAX_LINES = 8
local win = CreateFrame("Frame", "ChillQuestTravel", UIParent)
win:SetSize(320, 60)
win:SetPoint("TOP", UIParent, "TOP", 0, -200)
win:SetFrameStrata("MEDIUM")
win:Hide()
win.bg = win:CreateTexture(nil, "BACKGROUND")
win.bg:SetAllPoints()
win.bg:SetColorTexture(0.02, 0.02, 0.03, 0.9)
if CQ.Skin then CQ.Skin(win, true) end
if CQ.Movable then CQ.Movable(win, "travel", true) end
win.title = win:CreateFontString(nil, "OVERLAY")
win.title:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
win.title:SetPoint("TOPLEFT", 10, -8)
win.title:SetTextColor(1, 0.82, 0)
win.lines = {}
for i = 1, MAX_LINES do
    local fs = win:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    fs:SetPoint("TOPLEFT", 12, -28 - (i - 1) * 17)
    fs:SetPoint("RIGHT", -12, 0)
    fs:SetJustifyH("LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    win.lines[i] = fs
end
win.foot = win:CreateFontString(nil, "OVERLAY")
win.foot:SetFont(STANDARD_TEXT_FONT, 10, "")
win.foot:SetTextColor(0.6, 0.6, 0.6)

local ICON = { walk = "|TInterface\\Icons\\Ability_Tracking:14|t", fly = "|TInterface\\Icons\\Ability_Mount_Gryphon_01:14|t",
               boat = "|TInterface\\Icons\\INV_Misc_Anchor:14|t", hearth = "|TInterface\\Icons\\INV_Misc_Rune_01:14|t",
               tp = "|TInterface\\Icons\\Spell_Arcane_TeleportStormWind:14|t" }
local function Minutes(s) return s < 60 and T("moins d'une minute", "under a minute") or string.format(T("%d min", "%d min"), math.floor(s / 60 + 0.5)) end

local goal, step                     -- le point visé au départ, et le point d'étape posé pour la flèche
local function Nav() return CQ.Nav end
local function ClearStep()
    if step and Nav() and Nav():IsValidWaypoint(step) then Nav():RemoveWaypoint(step) end
    step = nil
end

local function Stop()
    ClearStep()
    if goal and Nav() and Nav():IsValidWaypoint(goal) then Nav():SetCrazyArrow(goal) end
    goal = nil
    win:Hide()
end
win:SetScript("OnHide", function() if goal then Stop() end end)

local function Refresh()
    if not goal then return end
    if not (Nav() and Nav():IsValidWaypoint(goal)) then              -- arrivé (ou point retiré)
        ClearStep() goal = nil win:Hide()
        return
    end
    if UnitOnTaxi and UnitOnTaxi("player") then
        win.foot:SetText(T("En vol : le trajet reprend à l'atterrissage.", "In flight: the route resumes when you land."))
        return
    end
    local plan = Plan(goal)
    win.title:SetText(string.format(T("Trajet le plus rapide : %s", "Fastest route: %s"), goal.title or "?"))
    for _, fs in ipairs(win.lines) do fs:SetText("") end
    if not plan then
        win.lines[1]:SetText(T("Pas de chemin connu (autre continent sans bateau, ni vol, ni foyer).",
            "No known way (other continent, no boat, flight or hearthstone)."))
        win:SetHeight(28 + 17 + 26)
        win.foot:SetPoint("BOTTOMLEFT", 10, 7)
        return
    end
    for i, s in ipairs(plan.steps) do
        if i > MAX_LINES then break end
        local col = i == 1 and "|cff66ff66" or "|cffdddddd"
        win.lines[i]:SetText((ICON[s.kind] or "") .. " " .. col .. s.text .. "|r")
    end
    local n = math.min(#plan.steps, MAX_LINES)
    win:SetHeight(28 + n * 17 + 26)
    win.foot:SetPoint("BOTTOMLEFT", 10, 7)
    win.foot:SetText(string.format(T("Environ %s   ·   en vert : maintenant", "About %s   ·   green: now"), Minutes(plan.total)))
    -- la flèche : vers le point de l'étape en cours, ou vers l'arrivée s'il ne reste qu'à marcher
    local first = plan.steps[1]
    ClearStep()
    if first and #plan.steps > 1 and first.to then
        step = Nav():AddWaypoint(first.to.m, first.to.x, first.to.y, { title = first.to.label, crazy = true, arrivaldistance = 25 })
    else
        Nav():SetCrazyArrow(goal)
    end
end
CQ.TravelRefresh = function() safe("trajet", Refresh) end

local acc = 0
win:SetScript("OnUpdate", function(_, dt)
    acc = acc + (dt or 0)
    if acc >= 2 then acc = 0 safe("trajet", Refresh) end
end)

local function Start()
    local nav = Nav()
    local t = nav and nav.private and nav.private.GetCrazyArrowTarget and nav.private.GetCrazyArrowTarget()
    if t and t == step then t = goal end
    if not t then
        Print(T("Pose d'abord un point (la flèche) : le trajet va jusqu'à lui.", "Set a point first (the arrow): the route goes to it."))
        return
    end
    goal = t
    win:Show()
    acc = 0
    safe("trajet", Refresh)
end
CQ.TravelStart = Start
CQ.TravelStop = Stop

-- le bouton sous la flèche de ChillQuest
local arrow = ChillQuestNavArrow
if arrow and CQ.MakeButton then
    local b = CQ.MakeButton(arrow, "Trajet", "Route", 54, 0.23, 0.44, 0.83)
    b:SetHeight(18)
    b:SetPoint("TOP", arrow.dist, "BOTTOM", 0, -3)
    b:SetScript("OnClick", function() if goal then Stop() else Start() end end)
    b:SetScript("OnEnter", function(self)
        CQ.Tip(self, T("Le trajet le plus rapide", "The fastest route"), 1, 0.82, 0)
        GameTooltip:AddLine(T("Avec tes points de vol, les bateaux et zeppelins, ta pierre de foyer et tes téléportations. Recliquer : arrêter.",
            "With your flight paths, boats and zeppelins, your hearthstone and your teleports. Click again: stop."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", CQ.TipHide)
    arrow.route = b
end

-- ChillQuest - compte à rebours en vol (idée du 23/12, inspirée d'InFlight : rien n'y est recopié).
-- Quand tu prends un griffon (ou une chauve-souris...), une barre en haut de l'écran donne la destination
-- et le temps restant. Le premier vol d'un trajet est chronométré, puis retenu (pour tous tes personnages) :
-- la fois suivante, ChillQuest sait combien de temps il dure.
local ADDON, CQ = ...
local T, safe, On = CQ.T, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local pending                        -- { from, to } : vol demandé, pas encore décollé
local flight                         -- { key, to, start, dur } : vol en cours

local bar = CreateFrame("StatusBar", "ChillQuestFlight", UIParent)
bar:SetSize(260, 22)
bar:SetPoint("TOP", UIParent, "TOP", 0, -60)
bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
bar:SetStatusBarColor(0.25, 0.55, 0.95)
bar:SetMinMaxValues(0, 1)
bar:Hide()
bar.bg = bar:CreateTexture(nil, "BACKGROUND")
bar.bg:SetAllPoints()
bar.bg:SetColorTexture(0, 0, 0, 0.6)
bar.text = bar:CreateFontString(nil, "OVERLAY")
bar.text:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
bar.text:SetPoint("CENTER")
if CQ.StyleBar then                          -- allure commune (24/12) : barre du jeu, liseré, icône de vol
    CQ.StyleBar(bar)
    bar.icon = bar:CreateTexture(nil, "ARTWORK")
    bar.icon:SetSize(20, 20)
    bar.icon:SetPoint("RIGHT", bar, "LEFT", -6, 0)
    bar.icon:SetTexture("Interface\\Minimap\\Tracking\\FlightMaster")
end
if CQ.Movable then CQ.Movable(bar, "flight") end
CQ.TravelBar = bar                  -- le passe-temps (Pastime.lua) s'accroche dessous
-- le chronomètre tourne sur un cadre à part, toujours montré : le jeu ne fait pas tourner un cadre
-- caché (vu le 30/12 : la barre, cachée au départ, n'apparaissait jamais)
local motor = CreateFrame("Frame", "ChillQuestFlightMotor", UIParent)

local function Times() DB.flights = DB.flights or {} return DB.flights end
local function Clock(s) s = math.max(0, math.floor(s + 0.5)) return string.format("%d:%02d", math.floor(s / 60), s % 60) end
CQ.FlightTimes = Times
local function Say(text)
    bar.text:SetText(text)
    local w = bar.text.GetStringWidth and bar.text:GetStringWidth()
    bar:SetWidth(math.max(260, (tonumber(w) or 0) + 30))
end
-- « Refuge des Marshal, cratère d'Un'Goro » : le premier nom suffit
local function Short(name) return (name and name:match("^[^,]+")) or name or "" end

local function NodeName(i)
    local ok, n = pcall(TaxiNodeName, i)
    return ok and n or nil
end

-- trajet jamais fait (02/01) : sa longueur sur la carte des vols, multipliée par l'allure mesurée sur tes
-- propres vols (secondes par unité de carte, une par continent). Aucune table de durées recopiée.
local function Continent()
    local ok, id = pcall(function() return select(8, GetInstanceInfo()) end)
    return ok and id or "?"
end
local function Dist(x1, y1, x2, y2)
    if not (x1 and y1 and x2 and y2) then return end
    return math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
end
-- la longueur : étape par étape si le jeu les donne, sinon à vol d'oiseau
local function Length(i, current)
    local ok, total = pcall(function()
        local sum = 0
        for r = 1, GetNumRoutes(i) do
            sum = sum + Dist(TaxiGetSrcX(i, r), TaxiGetSrcY(i, r), TaxiGetDestX(i, r), TaxiGetDestY(i, r))
        end
        return sum
    end)
    if ok and total and total > 0 then return total end
    ok, total = pcall(function()
        local x1, y1 = TaxiNodePosition(current)
        local x2, y2 = TaxiNodePosition(i)
        return Dist(x1, y1, x2, y2)
    end)
    if ok and total and total > 0 then return total end
end
local function Pace() DB.flightPace = DB.flightPace or {} return DB.flightPace end

-- durée connue d'avance (FlightData.lua, repris d'InFlight, licence MIT) : par les numéros des points de vol
local function Known(current, i)
    local ok, secs = pcall(function()
        local from, to
        for _, n in ipairs(C_TaxiMap.GetAllTaxiNodes(GetTaxiMapID())) do
            if n.slotIndex == current then from = n.nodeID end
            if n.slotIndex == i then to = n.nodeID end
        end
        return CQ.FlightData[UnitFactionGroup("player")][from][to]
    end)
    if ok then return secs end
end

-- le vol demandé : d'où (le point de vol où tu es) et vers où
local hooked = false
local function HookTaxi()
    if hooked or not (hooksecurefunc and type(TakeTaxiNode) == "function") then return end
    hooked = true
    hooksecurefunc("TakeTaxiNode", function(i)
        if not (DB and DB.flight ~= false) then return end
        local from, current
        for k = 1, (NumTaxiNodes and NumTaxiNodes() or 0) do
            local ok, kind = pcall(TaxiNodeGetType, k)
            if ok and kind == "CURRENT" then from, current = NodeName(k), k break end
        end
        pending = { from = from or "?", to = NodeName(i) or "?", at = GetTime(),
            len = Length(i, current), cont = Continent(), known = Known(current, i) }
        motor:SetScript("OnUpdate", bar.Tick)
    end)
end
HookTaxi()
On("TAXIMAP_OPENED", HookTaxi)

local acc = 0
function bar.Tick(_, dt)
    local self = bar
    acc = acc + (dt or 1)
    if acc < 0.2 then return end                 -- 5 fois par seconde suffit
    acc = 0
    local onTaxi = UnitOnTaxi and UnitOnTaxi("player")
    if pending and onTaxi then                                     -- décollage
        local key = pending.from .. " > " .. pending.to
        flight = { key = key, to = pending.to, start = GetTime(), dur = Times()[key] }
        -- sens jamais fait (02/01) : le même trajet dans l'autre sens donne une bonne idée de la durée
        -- dans l'ordre : ta propre mesure, la durée connue, le sens inverse, puis la longueur du trajet
        if not flight.dur then flight.guess = pending.known or Times()[pending.to .. " > " .. pending.from] end
        flight.len, flight.cont = pending.len, pending.cont
        local pace = flight.len and Pace()[flight.cont]
        if not (flight.dur or flight.guess) and pace then flight.guess = flight.len * pace end
        if bar.icon then bar.icon:Show() end
        pending = nil
        self:Show()
    elseif pending and GetTime() - pending.at > 10 then            -- pas parti (annulé)
        pending = nil
    end
    if flight and not onTaxi then                                  -- atterrissage : on retient la durée
        local d = GetTime() - flight.start
        if d > 5 then
            Times()[flight.key] = math.floor(d + 0.5)
            if flight.len then                       -- l'allure s'affine à chaque vol
                local old, now = Pace()[flight.cont], d / flight.len
                Pace()[flight.cont] = old and (old * 0.7 + now * 0.3) or now
            end
        end
        flight = nil
        self:Hide()
    end
    if not (pending or flight) then motor:SetScript("OnUpdate", nil) return end
    if flight then
        local spent = GetTime() - flight.start
        if flight.dur then
            self:SetValue(math.min(1, spent / flight.dur))
            Say(string.format(T("Vol vers %s : encore %s", "Flying to %s: %s left"), Short(flight.to), Clock(flight.dur - spent)))
        elseif flight.guess then
            self:SetValue(math.min(1, spent / flight.guess))
            Say(string.format(T("Vol vers %s : encore environ %s", "Flying to %s: about %s left"), Short(flight.to),
                Clock(flight.guess - spent)))
        else
            self:SetValue(0)
            Say(string.format(T("Vol vers %s : %s (premier vol)","Flying to %s: %s (first flight)"), Short(flight.to), Clock(spent)))
        end
    end
end
CQ.FlightTick = function() bar.Tick(bar) end

------------------------------------------------------------------ bateaux et zeppelins (demandé le 30/12)
-- Le jeu ne dit pas quand un transport part : on le devine. Tu es porté quand ta position change alors que
-- tu ne marches pas. Parti d'un quai connu (Travel.lua), la traversée est chronométrée puis retenue. Le
-- tram (dans une instance, sans position) n'est pas suivi.
local NEAR, STILL, TOO_LONG = 200, 4, 900      -- mètres du quai ; secondes d'arrêt ; abandon
local ARRIVED, GONE = 600, 15                  -- arrivée : quai large (30/12) ; immobile ailleurs : fini
local ride                                     -- { key, name, start, drift, c, x, y, dur }
local last, carried = nil, 0

local function World(m, x, y)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D and m and x and y) then return end
    local ok, c, pos = pcall(C_Map.GetWorldPosFromMapPos, m, CreateVector2D(x, y))
    if ok and c and pos then return { c = c, x = pos.x, y = pos.y } end
end
local function Far(a, b) return a.c == b.c and math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) or math.huge end

-- le quai où l'on est : la traversée, et le point d'arrivée
local function Dock(p)
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    for _, l in ipairs(CQ.TravelLinks or {}) do
        if (l[1] == nil or l[1] == faction) and l[2] ~= 1453 then      -- 1453 : le tram
            local a, b = World(l[2], l[3], l[4]), World(l[5], l[6], l[7])
            if a and b then
                if Far(p, a) < NEAR then return T(l[8], l[9]), l[8] .. " >", b end
                if Far(p, b) < NEAR then return T(l[8], l[9]), l[8] .. " <", a end
            end
        end
    end
end

local function Stop()
    ride = nil
    bar:Hide()
end

local function Sail()
    if not (DB and DB.flight ~= false) or flight or pending or (UnitOnTaxi and UnitOnTaxi("player")) then
        last = nil
        if ride then Stop() end
        return
    end
    local m, x, y = CQ.PlayerPos()
    local p = World(m, x, y)
    local walking = GetUnitSpeed and (CQ.Plain(GetUnitSpeed("player")) and GetUnitSpeed("player") or 0) > 0
    local now = GetTime()
    local moved = p and last and Far(p, last)
    -- porté : la position change sans marcher ; pendant la traversée, on peut aussi marcher sur le pont :
    -- on avance alors bien plus vite que ses jambes
    local speed = walking and GetUnitSpeed("player") or 0
    local drifting = moved and moved > 2 and moved < 200 and (not walking or (ride ~= nil and moved > speed * 1.5 + 3))
    carried = drifting and carried + 1 or 0
    if not ride then
        if drifting and carried == 1 then
            local name, key, goal = Dock(last)
            if name then ride = { name = name, key = key, goal = goal, start = now - 1, drift = now,
                dur = Times()[key] } end
        elseif drifting and ride == nil then carried = 0 end
    else
        if drifting or (p and last and p.c ~= last.c) then ride.drift = now end
        if p and Far(p, ride.goal) < ARRIVED and now - ride.drift >= STILL then   -- arrivé
            local d = ride.drift - ride.start
            if d > 15 then Times()[ride.key] = math.floor(d + 0.5) end
            Stop()
        elseif now - ride.start > TOO_LONG or (p and now - ride.drift >= GONE) then
            Stop()                                                  -- descendu avant le départ, ou perdu
        end
    end
    if p then last = p end
    -- la barre n'apparaît qu'après quelques secondes portées : pas pour un ascenseur ou un recul
    if ride and now - ride.start >= 4 and ride.drift - ride.start >= 3 then
        local spent = now - ride.start
        if ride.dur then
            bar:SetValue(math.min(1, spent / ride.dur))
            Say(string.format(T("%s : encore %s", "%s: %s left"), ride.name, Clock(ride.dur - spent)))
        else
            bar:SetValue(0)
            Say(string.format(T("%s : %s (première fois)", "%s: %s (first time)"), ride.name, Clock(spent)))
        end
        if bar.icon then bar.icon:Hide() end
        bar:Show()
    end
end
CQ.BoatTick = function() safe("traversée", Sail) end

local function Watch()
    safe("traversée", Sail)
    CQ.Timer.After(1, Watch)
end
On("PLAYER_LOGIN", function() CQ.Timer.After(5, Watch) end)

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
bar:SetSize(260, 18)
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

local function Times() DB.flights = DB.flights or {} return DB.flights end
local function Clock(s) s = math.max(0, math.floor(s + 0.5)) return string.format("%d:%02d", math.floor(s / 60), s % 60) end
CQ.FlightTimes = Times

local function NodeName(i)
    local ok, n = pcall(TaxiNodeName, i)
    return ok and n or nil
end

-- le vol demandé : d'où (le point de vol où tu es) et vers où
local hooked = false
local function HookTaxi()
    if hooked or not (hooksecurefunc and type(TakeTaxiNode) == "function") then return end
    hooked = true
    hooksecurefunc("TakeTaxiNode", function(i)
        if not (DB and DB.flight ~= false) then return end
        local from
        for k = 1, (NumTaxiNodes and NumTaxiNodes() or 0) do
            local ok, kind = pcall(TaxiNodeGetType, k)
            if ok and kind == "CURRENT" then from = NodeName(k) break end
        end
        pending = { from = from or "?", to = NodeName(i) or "?", at = GetTime() }
        bar:SetScript("OnUpdate", bar.Tick)
    end)
end
HookTaxi()
On("TAXIMAP_OPENED", HookTaxi)

local acc = 0
function bar.Tick(self, dt)
    acc = acc + (dt or 1)
    if acc < 0.2 then return end                 -- 5 fois par seconde suffit
    acc = 0
    local onTaxi = UnitOnTaxi and UnitOnTaxi("player")
    if pending and onTaxi then                                     -- décollage
        local key = pending.from .. " > " .. pending.to
        flight = { key = key, to = pending.to, start = GetTime(), dur = Times()[key] }
        pending = nil
        self:Show()
    elseif pending and GetTime() - pending.at > 10 then            -- pas parti (annulé)
        pending = nil
    end
    if flight and not onTaxi then                                  -- atterrissage : on retient la durée
        local d = GetTime() - flight.start
        if d > 5 then Times()[flight.key] = math.floor(d + 0.5) end
        flight = nil
        self:Hide()
    end
    if not (pending or flight) then self:SetScript("OnUpdate", nil) return end
    if flight then
        local spent = GetTime() - flight.start
        if flight.dur then
            self:SetValue(math.min(1, spent / flight.dur))
            self.text:SetText(string.format(T("Vol vers %s : encore %s", "Flying to %s: %s left"), flight.to, Clock(flight.dur - spent)))
        else
            self:SetValue(0)
            self.text:SetText(string.format(T("Vol vers %s : %s (premier vol, chronométré)", "Flying to %s: %s (first flight, timing it)"), flight.to, Clock(spent)))
        end
    end
end
CQ.FlightTick = function() bar.Tick(bar) end

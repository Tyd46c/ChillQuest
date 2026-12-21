-- ChillQuest - l'équipement des autres joueurs (idée du 21/12, comme F1 Forever, en simple) :
-- au survol d'un joueur proche, une ligne dans son infobulle : le niveau moyen de son équipement, et le tien
-- pour comparer. Pratique pour monter un groupe de donjon.
-- Le jeu ne donne l'équipement d'un autre qu'après une « inspection » : ChillQuest la demande au survol
-- (une à la fois, jamais en combat, pas quand ta fenêtre d'inspection est ouverte) et garde le résultat
-- 10 minutes.
local ADDON, CQ = ...
local T, safe, On = CQ.T, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }   -- sans chemise ni tabard
local KEEP, GAP = 600, 1.5

local cache = {}          -- [guid] = { avg =, n =, t = }
local pending, lastAsk = nil, -100

local function Enabled() return DB and DB.inspect and DB.inspect.on end
local function Busy() return InCombatLockdown and InCombatLockdown() end

local function ItemLevel(link)
    if not link then return nil end
    if C_Item and C_Item.GetDetailedItemLevelInfo then
        local ok, v = pcall(C_Item.GetDetailedItemLevelInfo, link)
        if ok and CQ.Plain(v) and tonumber(v) then return tonumber(v) end
    end
    local ok, _, _, _, ilvl = pcall(C_Item.GetItemInfo, link)
    if ok and tonumber(ilvl) then return tonumber(ilvl) end
end

-- niveau moyen de l'équipement porté par une unité, et le nombre de pièces comptées
local function Average(unit)
    local sum, n = 0, 0
    for _, slot in ipairs(SLOTS) do
        local ok, link = pcall(GetInventoryItemLink, unit, slot)
        local v = ok and ItemLevel(link)
        if v and v > 0 then sum, n = sum + v, n + 1 end
    end
    if n == 0 then return nil end
    return sum / n, n
end
CQ.GearAverage = Average

local function Line(tip, e)
    local mine = Average("player")
    local txt = string.format(T("niveau moyen %d (%d pièces)", "average level %d (%d pieces)"), math.floor(e.avg + 0.5), e.n)
    if mine then txt = txt .. string.format(T("  |cff999999toi : %d|r", "  |cff999999you: %d|r"), math.floor(mine + 0.5)) end
    tip:AddDoubleLine(T("Équipement", "Gear"), txt, 1, 0.82, 0, 1, 1, 1)
end

local function TipUnit(tip)
    if not tip.GetUnit then return nil end
    local ok, _, unit = pcall(tip.GetUnit, tip)
    if ok and type(unit) == "string" then return unit end
end

local function UnitToken(guid)
    for _, u in ipairs({ "mouseover", "target", "focus" }) do
        local ok, g = pcall(UnitGUID, u)
        if ok and g == guid then return u end
    end
end

local function Ask(unit, guid)
    if Busy() or (InspectFrame and InspectFrame.IsShown and InspectFrame:IsShown()) then return end
    if GetTime() - lastAsk < GAP then return end
    local okc, can = pcall(CanInspect, unit)
    if not (okc and can) then return end
    lastAsk, pending = GetTime(), guid
    pcall(NotifyInspect, unit)
end

local function OnTip(tip)
    if not Enabled() or tip ~= GameTooltip then return end
    local unit = TipUnit(tip)
    if not unit or not UnitIsPlayer(unit) or unit == "player" or (UnitIsUnit and UnitIsUnit(unit, "player")) then return end
    local guid = UnitGUID(unit)
    if not CQ.Plain(guid) or not guid then return end
    local e = cache[guid]
    if e and time() - e.t < KEEP then
        Line(tip, e)
        tip:Show()
    else
        Ask(unit, guid)
    end
end

On("INSPECT_READY", function(guid)
    if not pending or guid ~= pending then return end
    pending = nil
    local unit = UnitToken(guid)
    if unit then
        local avg, n = Average(unit)
        if avg then cache[guid] = { avg = avg, n = n, t = time() } end
        -- l'infobulle montre encore ce joueur : on ajoute la ligne tout de suite
        local shown = GameTooltip.IsShown and GameTooltip:IsShown()
        local tu = TipUnit(GameTooltip)
        if avg and shown and tu and UnitGUID(tu) == guid then
            safe("équipement", Line, GameTooltip, cache[guid])
            GameTooltip:Show()
        end
    end
    -- ta propre fenêtre d'inspection n'est pas ouverte : on libère l'inspection
    if not (InspectFrame and InspectFrame.IsShown and InspectFrame:IsShown()) and ClearInspectPlayer then
        pcall(ClearInspectPlayer)
    end
end)

if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tip) safe("équipement", OnTip, tip) end)
elseif GameTooltip then
    pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", function(tip) safe("équipement", OnTip, tip) end)
end

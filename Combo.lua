-- ChillQuest - points de combo bien visibles (idée du 21/12, comme NugComboBar) : voleur et druide en forme
-- de félin : 5 grosses pastilles sous ton personnage, qui s'allument une à une ; à 5, elles passent au rouge
-- (c'est le moment de finir). Rien à l'écran sans point de combo. Alt + glisser pour les déplacer.
local ADDON, CQ = ...
local T, safe, On = CQ.T, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local MAX, SIZE, GAP = 5, 16, 5
local COMBO = (Enum and Enum.PowerType and Enum.PowerType.ComboPoints) or 4

local box = CreateFrame("Frame", "ChillQuestCombo", UIParent)
box:SetSize(MAX * SIZE + (MAX - 1) * GAP, SIZE)
box:SetPoint("CENTER", 0, -125)
box:Hide()
CQ.Movable(box, "combo", true)
box.dots = {}
for i = 1, MAX do
    local d = box:CreateTexture(nil, "ARTWORK")
    d:SetSize(SIZE, SIZE)
    d:SetPoint("LEFT", (i - 1) * (SIZE + GAP), 0)
    d:SetTexture("Interface\\COMMON\\Indicator-Gray")
    box.dots[i] = d
end

local function Points()
    local n
    if GetComboPoints then
        local ok, v = pcall(GetComboPoints, "player", "target")
        if ok and CQ.Plain(v) then n = tonumber(v) end
    end
    if not n and UnitPower then
        local ok, v = pcall(UnitPower, "player", COMBO)
        if ok and CQ.Plain(v) then n = tonumber(v) end
    end
    return n or 0
end
CQ.ComboPoints = Points

local function ForMe()
    local _, class = UnitClass("player")
    return class == "ROGUE" or class == "DRUID"
end

local function Update()
    if not (DB and DB.combo and DB.combo.on and ForMe()) then box:Hide() return end
    local n = Points()
    if n <= 0 then box:Hide() return end
    for i, d in ipairs(box.dots) do
        if i <= n then
            d:SetTexture(n >= MAX and "Interface\\COMMON\\Indicator-Red" or "Interface\\COMMON\\Indicator-Yellow")
            d:SetAlpha(1)
        else
            d:SetTexture("Interface\\COMMON\\Indicator-Gray")
            d:SetAlpha(0.5)
        end
    end
    box:Show()
end
CQ.UpdateCombo = function() safe("points de combo", Update) end

for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "UNIT_POWER_FREQUENT", "UNIT_POWER_UPDATE", "PLAYER_LOGIN" }) do
    On(e, function(unit) if not unit or unit == "player" or type(unit) ~= "string" then CQ.UpdateCombo() end end)
end

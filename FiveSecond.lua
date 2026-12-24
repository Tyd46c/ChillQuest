-- ChillQuest - règle des 5 secondes (idée du 21/12, comme FiveSecondRule ou MissingPower) :
-- après un sort qui coûte de la mana, ta mana ne remonte presque plus pendant 5 secondes. Une petite barre
-- se vide pendant ces 5 secondes : quand elle disparaît, ta mana remonte à pleine vitesse.
-- Rien à l'écran le reste du temps. Seulement pour les classes à mana. Alt + glisser pour la déplacer.
-- (Le jeu cache la quantité de mana aux addons sur Forever : la barre ne compte que le temps.)
local ADDON, CQ = ...
local T, safe, On = CQ.T, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local RULE = 5
local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0

local bar = CreateFrame("StatusBar", "ChillQuestFiveSecond", UIParent)
bar:SetSize(140, 8)
bar:SetPoint("CENTER", 0, -150)
bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
bar:SetStatusBarColor(0.25, 0.5, 1)
bar:SetMinMaxValues(0, RULE)
bar.bg = bar:CreateTexture(nil, "BACKGROUND")
bar.bg:SetAllPoints()
bar.bg:SetColorTexture(0, 0, 0, 0.6)
if CQ.StyleBar then CQ.StyleBar(bar) end      -- allure commune (24/12)
bar.txt = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
bar.txt:SetPoint("BOTTOM", bar, "TOP", 0, 1)
bar:Hide()
CQ.Movable(bar, "fsr", true)

local untilT = 0
bar:SetScript("OnUpdate", function(self)
    local left = untilT - GetTime()
    if left <= 0 then self:Hide() return end
    self:SetValue(left)
    self.txt:SetText(string.format(T("Régénération de mana dans %.1f s", "Mana: regen in %.1f s"), left))
end)

-- ce sort coûte-t-il de la mana ? (le montant peut être caché : le type suffit)
local function CostsMana(spellID)
    local get = C_Spell and C_Spell.GetSpellPowerCost or GetSpellPowerCost
    if not (get and spellID) then return false end
    local ok, costs = pcall(get, spellID)
    if not ok or type(costs) ~= "table" then return false end
    for _, c in ipairs(costs) do
        if type(c) == "table" and CQ.Plain(c.type) and c.type == MANA then
            local amount = c.cost or c.minCost
            if not CQ.Plain(amount) or (tonumber(amount) or 0) > 0 then return true end
        end
    end
    return false
end
CQ.FiveSecondCostsMana = CostsMana

local function UsesMana()
    local ok, ptype = pcall(UnitPowerType, "player")
    if ok and CQ.Plain(ptype) and ptype == MANA then return true end
    -- druide en forme d'ours ou de chat : sa mana compte quand même
    local _, class = UnitClass("player")
    return class == "DRUID"
end

On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
    if unit ~= "player" or not (DB and DB.fsr and DB.fsr.on) then return end
    if not UsesMana() or not CostsMana(spellID) then return end
    untilT = GetTime() + RULE
    bar:SetValue(RULE)
    bar:Show()
end)
CQ.FiveSecondBar = bar

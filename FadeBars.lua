-- ChillQuest - les barres d'action du jeu s'effacent hors combat (idée du 21/12, comme Mouseover Action
-- Settings) : elles deviennent transparentes, et reviennent en combat, au survol de la souris, ou quand tu
-- tiens un sort ou un objet à poser. L'écran est plus dégagé pour se promener ou prendre des captures.
-- Les barres ChillQuest (ActionBars.lua) ont déjà leur propre réglage : ce module ne touche qu'aux barres
-- du jeu. Seule l'opacité change (permis en combat) : les touches et les clics marchent toujours.
-- Éteint au départ.
local ADDON, CQ = ...
local T, safe, On = CQ.T, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local NAMES = { "MainMenuBar", "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight",
    "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7", "StanceBar", "StanceBarFrame", "PetActionBar",
    "PetActionBarFrame" }

local function Bars()
    local list = {}
    for _, n in ipairs(NAMES) do
        local f = _G[n]
        if type(f) == "table" and f.SetAlpha then list[#list + 1] = f end
    end
    return list
end

local function Active()
    -- les barres ChillQuest remplacent celles du jeu : rien à faire ici
    return DB and DB.fadebars and DB.fadebars.on and not (DB.actionbars and DB.actionbars.on)
end

local function WantShown(bars)
    if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
    if GetCursorInfo and GetCursorInfo() then return true end
    if SpellBookFrame and SpellBookFrame.IsShown and SpellBookFrame:IsShown() then return true end
    for _, f in ipairs(bars) do
        local okv, vis = pcall(f.IsVisible, f)
        if okv and vis and f.IsMouseOver then
            local ok, over = pcall(f.IsMouseOver, f)
            if ok and over then return true end
        end
    end
    return false
end

local driver = CreateFrame("Frame", "ChillQuestFadeBars", UIParent)
driver:Hide()
local acc, current = 0, nil
driver:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    if acc < 0.1 then return end
    acc = 0
    local bars = Bars()
    local a = WantShown(bars) and 1 or ((DB and DB.fadebars and DB.fadebars.alpha) or 0)
    if a == current then return end
    current = a
    for _, f in ipairs(bars) do pcall(f.SetAlpha, f, a) end
end)

local function Update()
    if Active() then
        current = nil
        driver:Show()
    else
        driver:Hide()
        if current ~= nil then
            for _, f in ipairs(Bars()) do pcall(f.SetAlpha, f, 1) end     -- éteint : les barres reviennent
        end
        current = nil
    end
end
CQ.UpdateFadeBars = function() safe("barres qui s'effacent", Update) end
On("PLAYER_LOGIN", CQ.UpdateFadeBars)

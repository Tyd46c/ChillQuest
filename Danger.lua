-- ChillQuest - « sors de là ! » (version simple de GTFO) : quand tu perds beaucoup de vie très vite sans
-- bouger (feu, poison au sol...), une alarme sonne et le bord de l'écran rougit.
--   * aucune liste de sorts : la règle est « X % de vie perdus en 2 secondes, à l'arrêt » ;
--   * moins précis que GTFO (un gros coup d'un boss peut aussi la déclencher), mais rien à tenir à jour ;
--   * si le jeu cache la vie aux addons (valeurs « secrètes »), l'alarme se tait simplement.
-- Idée de GTFO (Zensunim), écrite pour ChillQuest : rien n'y est recopié.
-- Si GTFO est chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local T, safe = CQ.T, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local WINDOW, COOLDOWN = 2, 4

local function Active() return DB ~= nil and DB.danger.on and not CQ.AddOnLoaded("GTFO") end

local Plain = CQ.Plain                 -- valeur lisible (ni « secrète » ni interdite) : ChillQuest.lua

local function HealthPct()
    local ok, p = pcall(function()
        local c, m = UnitHealth("player"), UnitHealthMax("player")
        if not (Plain(c) and Plain(m)) or not m or m <= 0 then return nil end
        return c * 100 / m
    end)
    if ok then return p end
end

local function Still()
    local ok, speed = pcall(GetUnitSpeed, "player")
    return ok and Plain(speed) and speed == 0
end

------------------------------------------------------------------ bord rouge qui s'efface tout seul
local flash = CreateFrame("Frame", "ChillQuestDangerFlash", UIParent)
flash:SetAllPoints()
flash:SetFrameStrata("FULLSCREEN_DIALOG")
flash:EnableMouse(false)
flash:Hide()
local tex = flash:CreateTexture(nil, "BACKGROUND")
tex:SetAllPoints()
tex:SetTexture("Interface\\FullScreenTextures\\LowHealth")
tex:SetVertexColor(1, 0, 0)
tex:SetBlendMode("ADD")
local anim = flash:CreateAnimationGroup()
local fade = anim:CreateAnimation("Alpha")
fade:SetFromAlpha(1)
fade:SetToAlpha(0)
fade:SetDuration(1.2)
anim:SetScript("OnFinished", function() flash:Hide() end)

local lastAlarm = -100
local function Alarm()
    lastAlarm = GetTime()
    if DB.danger.sound and PlaySound then
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master")
    end
    flash:SetAlpha(1)
    flash:Show()
    anim:Stop()
    anim:Play()
end
CQ.DangerTest = Alarm

------------------------------------------------------------------ surveillance de la vie
local samples = {}                -- { t, pct } des 2 dernières secondes

local function Check()
    if not Active() then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then samples = {} return end
    local pct = HealthPct()
    if not pct then return end
    local now = GetTime()
    table.insert(samples, { t = now, pct = pct })
    while samples[1] and now - samples[1].t > WINDOW do table.remove(samples, 1) end
    local top = pct
    for _, s in ipairs(samples) do if s.pct > top then top = s.pct end end
    if top - pct >= (DB.danger.drop or 15) and Still() and now - lastAlarm > COOLDOWN then
        Alarm()
        samples = {}
    end
end

local ev = CreateFrame("Frame")
if ev.RegisterUnitEvent then ev:RegisterUnitEvent("UNIT_HEALTH", "player") else ev:RegisterEvent("UNIT_HEALTH") end
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", CQ.Auto(function(_, event, unit)
    if event == "PLAYER_REGEN_ENABLED" then samples = {} return end
    if unit == "player" then safe("danger", Check) end
end))

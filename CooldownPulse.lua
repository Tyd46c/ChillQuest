-- ChillQuest - « sort prêt » (idée du 23/12, inspirée de Cooldown Pulse : rien n'y est recopié).
-- Quand un de tes sorts à long temps de recharge (10 secondes ou plus : Nova de givre, Bloc de glace,
-- Évocation...) redevient disponible, sa grande icône apparaît un instant au centre de l'écran, avec son nom.
-- ChillQuest ne surveille que les sorts que tu viens de lancer ; rien ne tourne quand aucun n'est en recharge.
-- Sur Forever, si le jeu cache le temps de recharge aux addons, le sort est simplement ignoré.
local ADDON, CQ = ...
local T, safe, On = CQ.T, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local MIN_CD = 10
local watch = {}                       -- [numéro du sort] = moment où il sera prêt

local pulse = CreateFrame("Frame", "ChillQuestPulse", UIParent)
pulse:SetSize(72, 72)
pulse:SetPoint("CENTER", 0, 120)
pulse:SetFrameStrata("HIGH")
pulse:Hide()
pulse.icon = pulse:CreateTexture(nil, "ARTWORK")
pulse.icon:SetAllPoints()
pulse.name = pulse:CreateFontString(nil, "OVERLAY")
pulse.name:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
pulse.name:SetPoint("TOP", pulse, "BOTTOM", 0, -4)
pulse.name:SetTextColor(0.6, 0.9, 1)
if CQ.Movable then CQ.Movable(pulse, "pulse") end

local function Cooldown(id)
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, cd = pcall(C_Spell.GetSpellCooldown, id)
        if ok and type(cd) == "table" and CQ.Plain(cd.startTime) and CQ.Plain(cd.duration) then return cd.startTime, cd.duration end
    end
    if GetSpellCooldown then
        local ok, s, d = pcall(GetSpellCooldown, id)
        if ok and CQ.Plain(s) and CQ.Plain(d) then return s, d end
    end
end

local function Show(id)
    local name = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id)) or ""
    local icon = (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)) or (GetSpellTexture and GetSpellTexture(id))
    pulse.icon:SetTexture(icon)
    pulse.name:SetText(string.format(T("%s : prêt !", "%s: ready!"), name))
    pulse.shownAt = GetTime()
    pulse:SetAlpha(1)
    pulse:Show()
    if DB and DB.sound ~= false and PlaySound and SOUNDKIT and SOUNDKIT.IG_ABILITY_ICON_DROP then pcall(PlaySound, SOUNDKIT.IG_ABILITY_ICON_DROP) end
end
CQ.PulseShow = Show

local acc = 0
local function Tick(self, dt)
    acc = acc + (dt or 0)
    if pulse:IsShown() and pulse.shownAt then                     -- 1,5 s visible puis s'efface
        local age = GetTime() - pulse.shownAt
        if age > 2 then pulse:Hide() else pulse:SetAlpha(age < 1.5 and 1 or (2 - age) * 2) end
    end
    if acc < 0.2 then return end
    acc = 0
    local now = GetTime()
    for id, ready in pairs(watch) do
        if now >= ready then watch[id] = nil Show(id) end
    end
    if not next(watch) and not pulse:IsShown() then self:SetScript("OnUpdate", nil) end
end
local ticker = CreateFrame("Frame")
CQ.PulseTick = function(dt) Tick(ticker, dt or 1) end

local function OnCast(unit, _, spellID)
    if unit ~= "player" or not (DB and DB.pulse ~= false) or type(spellID) ~= "number" or not CQ.Plain(spellID) then return end
    C_Timer.After(0.2, function()
        local s, d = Cooldown(spellID)
        if type(s) == "number" and type(d) == "number" and d >= MIN_CD and s > 0 then
            watch[spellID] = s + d
            ticker:SetScript("OnUpdate", Tick)
        end
    end)
end
On("UNIT_SPELLCAST_SUCCEEDED", function(...) safe("sort prêt", OnCast, ...) end)
CQ.PulseWatch = function() return watch end

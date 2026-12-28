-- ChillQuest - « sort prêt » (idée du 23/12, inspirée de Cooldown Pulse : rien n'y est recopié).
-- Quand un de tes sorts à long temps de recharge (10 secondes ou plus : Nova de givre, Bloc de glace,
-- Évocation...) redevient disponible, sa grande icône apparaît un instant au centre de l'écran, avec son nom.
-- ChillQuest ne surveille que les sorts que tu viens de lancer ; rien ne tourne quand aucun n'est en recharge.
-- Sur Forever, si le jeu cache le temps de recharge aux addons, le sort est simplement ignoré.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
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
pulse.name:SetShadowOffset(1, -1)
pulse.name:SetShadowColor(0, 0, 0, 1)
pulse.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)               -- allure commune (24/12) : icône rognée, liseré doré,
if CQ.Edge then CQ.Edge(pulse, 1, 0.82, 0.2, 1, 14, 4) end      -- lueur dorée derrière et petit « pop » à l'apparition
pulse.glow = pulse:CreateTexture(nil, "BACKGROUND")
pulse.glow:SetPoint("CENTER")
pulse.glow:SetSize(130, 130)
pulse.glow:SetTexture("Interface\\SpellActivationOverlay\\IconAlert")
pulse.glow:SetTexCoord(0.00781250, 0.50781250, 0.27734375, 0.52734375)
pulse.glow:SetBlendMode("ADD")
pulse.glow:SetVertexColor(1, 0.85, 0.3, 0.8)
if CQ.Pop then CQ.Pop(pulse) end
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

-- (vu le 28/12) une potion lance un sort à l'image passe-partout : on montre l'objet (retenu même épuisé)
local fromItem = {}                    -- [numéro du sort] = { nom, icône } de l'objet qui le lance
local function ScanBags()
    local C = C_Container
    local spellOf = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    local iconOf = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    local nameOf = (C_Item and C_Item.GetItemNameByID) or GetItemInfo
    if not (C and C.GetContainerNumSlots and C.GetContainerItemID and spellOf and iconOf and nameOf) then return end
    for bag = 0, 4 do
        for slot = 1, C.GetContainerNumSlots(bag) or 0 do
            local item = C.GetContainerItemID(bag, slot)
            if item then
                local _, spell = spellOf(item)
                if spell then fromItem[spell] = { nameOf(item), iconOf(item) } end
            end
        end
    end
end
On("PLAYER_ENTERING_WORLD", function() safe("sort prêt", ScanBags) end)
On("BAG_UPDATE_DELAYED", function() safe("sort prêt", ScanBags) end)

local function Show(id)
    local name = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id)) or ""
    local icon = (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)) or (GetSpellTexture and GetSpellTexture(id))
    local it = fromItem[id]
    if it then name, icon = it[1] or name, it[2] or icon end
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

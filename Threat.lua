-- ChillQuest - ta menace sur ta cible (idée du 21/12, comme ThreatClassic2, en simple) : en groupe et en
-- combat, une petite barre dit où tu en es de la menace sur ta cible (100 % = elle te tape). Elle passe au
-- jaune puis au rouge, et un message avec un son te prévient quand tu vas reprendre le monstre au tank.
-- Si c'est toi qui tiens le monstre (tank), la barre est verte et rien ne sonne.
-- Le jeu peut cacher la menace aux addons : alors la barre ne s'affiche pas.
-- Alt + glisser pour la déplacer.
local ADDON, CQ = ...
local T, safe, On, Print = CQ.T, CQ.safe, CQ.On, CQ.Print
local DB
CQ.UseDB(function(db) DB = db end)

local WARN = 90

local bar = CreateFrame("StatusBar", "ChillQuestThreat", UIParent)
bar:SetSize(140, 10)
bar:SetPoint("CENTER", 0, -175)
bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
bar:SetMinMaxValues(0, 100)
bar.bg = bar:CreateTexture(nil, "BACKGROUND")
bar.bg:SetAllPoints()
bar.bg:SetColorTexture(0, 0, 0, 0.6)
if CQ.StyleBar then CQ.StyleBar(bar) end      -- allure commune (24/12)
bar.txt = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
bar.txt:SetPoint("BOTTOM", bar, "TOP", 0, 1)
bar:Hide()
CQ.Movable(bar, "threat", true)

local warned = false

local function InGroup() return (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid()) or false end

local function Read()
    if not UnitDetailedThreatSituation then return nil end
    local ok, tanking, status, pct = pcall(UnitDetailedThreatSituation, "player", "target")
    if not ok or not CQ.Plain(pct) or type(pct) ~= "number" then return nil end
    return pct, tanking and true or false, status
end

local function Update()
    if not (DB and DB.threat and DB.threat.on) then bar:Hide() return end
    local fight = UnitAffectingCombat and UnitAffectingCombat("player")
    local can = UnitCanAttack and UnitCanAttack("player", "target")
    if not (InGroup() and fight and can) then bar:Hide() warned = false return end
    local pct, tanking = Read()
    if not pct then bar:Hide() return end
    pct = math.max(0, math.min(100, pct))
    bar:SetValue(pct)
    if tanking then
        bar:SetStatusBarColor(0.2, 0.8, 0.2)
        bar.txt:SetText(T("Menace : tu tiens le monstre", "Threat: you hold the monster"))
    else
        if pct >= WARN then bar:SetStatusBarColor(0.9, 0.15, 0.1)
        elseif pct >= 70 then bar:SetStatusBarColor(0.95, 0.75, 0.1)
        else bar:SetStatusBarColor(0.3, 0.55, 1) end
        bar.txt:SetText(string.format(T("Menace : %d %%", "Threat: %d%%"), math.floor(pct + 0.5)))
        if pct >= WARN and not warned then
            warned = true
            Print("|cffff5555" .. T("Attention : tu vas reprendre le monstre au tank, ralentis !",
                "Careful: you are about to pull aggro from the tank, slow down!") .. "|r")
            if DB.sound and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING) end
        elseif pct < 70 then
            warned = false
        end
    end
    bar:Show()
end
CQ.UpdateThreat = function() safe("menace", Update) end

On("PLAYER_TARGET_CHANGED", function() warned = false end)      -- (avant la mise à jour)
for _, e in ipairs({ "UNIT_THREAT_LIST_UPDATE", "UNIT_THREAT_SITUATION_UPDATE", "PLAYER_TARGET_CHANGED",
    "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "GROUP_ROSTER_UPDATE" }) do
    On(e, CQ.UpdateThreat)
end
CQ.ThreatBar = bar

------------------------------------------------------------------ « le monstre est sur toi » (demandé le 31/12)
-- En groupe, dès qu'un monstre se tourne vers toi : un grand texte rouge qui bat et un son. Rien pour qui
-- tient les monstres exprès (rôle tank, guerrier en posture défensive, druide en ours), ni en solo.
do
    local box = CreateFrame("Frame", "ChillQuestAggro", UIParent)
    box:SetSize(420, 40)
    box:SetPoint("CENTER", 0, 150)
    box:SetFrameStrata("HIGH")
    box:Hide()
    box.text = box:CreateFontString(nil, "OVERLAY")
    box.text:SetFont(STANDARD_TEXT_FONT, 30, "THICKOUTLINE")
    box.text:SetPoint("CENTER")
    box.text:SetTextColor(1, 0.15, 0.1)
    local had, last, token = false, -10, 0
    box:SetScript("OnUpdate", function(self)            -- ne tourne que pendant que l'alerte est affichée
        self:SetAlpha(0.65 + 0.35 * math.abs(math.sin(GetTime() * 6)))
    end)

    local function Tank()
        if UnitGroupRolesAssigned and UnitGroupRolesAssigned("player") == "TANK" then return true end
        local class = UnitClass and select(2, UnitClass("player"))
        local form = GetShapeshiftForm and GetShapeshiftForm() or 0
        return (class == "WARRIOR" and form == 2) or (class == "DRUID" and form == 1)
    end

    local function Show()
        box.text:SetText(T("AGGRO ! Le monstre est sur toi", "AGGRO! The monster is on you"))
        box:Show()
        token = token + 1
        local mine = token
        CQ.Timer.After(2.5, function() if mine == token then box:Hide() end end)
        if DB.sound ~= false and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then
            pcall(PlaySound, SOUNDKIT.RAID_WARNING)
        end
    end
    CQ.AggroTest = function() safe("aggro", Show) end

    local function Check()
        if not (DB and DB.threat and DB.threat.aggro ~= false and UnitThreatSituation) then had = false return end
        local ok, status = pcall(UnitThreatSituation, "player")
        local on = ok and CQ.Plain(status) and type(status) == "number" and status >= 2
        if not on then had = false return end
        if had or not InGroup() or Tank() then return end
        had = true
        if GetTime() - last < 4 then return end          -- le monstre qui hésite ne fait pas sonner sans arrêt
        last = GetTime()
        Show()
    end
    for _, e in ipairs({ "UNIT_THREAT_SITUATION_UPDATE", "UNIT_THREAT_LIST_UPDATE", "PLAYER_REGEN_ENABLED" }) do
        On(e, function() safe("aggro", Check) end)
    end
end

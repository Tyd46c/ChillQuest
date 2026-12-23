-- ChillQuest - donner ton buff aux autres (idée du 23/12, inspirée de LetMeBuffYou : rien n'y est recopié).
-- Hors combat, quand tu cibles un joueur ami à qui il manque ton buff (mage : Intelligence des arcanes,
-- prêtre : Mot de pouvoir : Robustesse, druide : Marque du fauve), un bouton « Lui donner » apparaît sous
-- ta cible : un clic lance le sort sur lui. Le jeu interdit de le lancer sans ton clic (bouton sécurisé).
local ADDON, CQ = ...
local T, safe, On = CQ.T, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local BUFF = { MAGE = 1459, PRIEST = 1243, DRUID = 1126 }      -- rang 1 : le jeu choisit le rang selon la cible

local function SpellName(id)
    return (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id)) or nil
end
local function Known(id)
    for _, f in ipairs({ IsPlayerSpell, IsSpellKnown }) do
        if type(f) == "function" then local ok, k = pcall(f, id) if ok and k then return true end end
    end
    return false
end
local function Busy() return InCombatLockdown and InCombatLockdown() end

local btn = CreateFrame("Button", "ChillQuestBuffOther", UIParent, "SecureActionButtonTemplate")
btn:SetSize(150, 26)
btn:SetFrameStrata("MEDIUM")
btn:RegisterForClicks("AnyUp", "AnyDown")
btn:SetAttribute("type", "spell")
btn:SetAttribute("unit", "target")
btn:Hide()
btn.bg = btn:CreateTexture(nil, "BACKGROUND")
btn.bg:SetAllPoints()
btn.bg:SetColorTexture(0.1, 0.25, 0.5, 0.9)
btn.icon = btn:CreateTexture(nil, "ARTWORK")
btn.icon:SetSize(22, 22)
btn.icon:SetPoint("LEFT", 2, 0)
btn.txt = btn:CreateFontString(nil, "OVERLAY")
btn.txt:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
btn.txt:SetPoint("LEFT", btn.icon, "RIGHT", 6, 0)
btn.txt:SetPoint("RIGHT", -4, 0)
btn.txt:SetJustifyH("LEFT")
btn:SetScript("OnEnter", function(self)
    if CQ.Tip then CQ.Tip(self, self.spell or "", 1, 0.82, 0) end
    GameTooltip:AddLine(T("Clic : lancer ton buff sur ta cible (il lui manque).", "Click: cast your buff on your target (it's missing)."), 1, 1, 1, true)
    GameTooltip:Show()
end)
btn:SetScript("OnLeave", function() if CQ.TipHide then CQ.TipHide() end end)

local function Place()
    local anchor = (ChillQuestTargetFrame and ChillQuestTargetFrame:IsShown() and ChillQuestTargetFrame) or TargetFrame or UIParent
    btn:ClearAllPoints()
    btn:SetPoint("TOP", anchor, "BOTTOM", 0, -6)
end

local function HasBuff(unit, name)
    local get = CQ.GetUnitAura
    if not get then return true end
    for i = 1, 40 do
        local d = get(unit, i, "HELPFUL")
        if not d then return false end
        if d.name == name then return true end
    end
    return false
end

-- vrai : il faut montrer le bouton (et avec quel sort)
local function Wanted()
    if not (DB and DB.buffOthers ~= false) then return nil end
    local _, class = UnitClass("player")
    local id = BUFF[class or ""]
    if not (id and Known(id)) then return nil end
    if not (UnitExists("target") and UnitIsPlayer("target") and not UnitIsUnit("target", "player")) then return nil end
    local okF, friend = pcall(UnitIsFriend, "player", "target")
    if not (okF and friend) then return nil end
    if UnitIsDeadOrGhost("target") then return nil end
    local name = SpellName(id)
    if not name or HasBuff("target", name) then return nil end
    return name, id
end
CQ.BuffOtherWanted = Wanted

local function Update()
    if Busy() then return end                       -- rien ne bouge en combat (bouton sécurisé)
    local name, id = Wanted()
    if not name then btn:Hide() return end
    btn.spell = name
    btn:SetAttribute("spell", name)
    btn.icon:SetTexture((C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)) or (GetSpellTexture and GetSpellTexture(id)))
    btn.txt:SetText(string.format(T("Lui donner %s", "Give %s"), name))
    Place()
    btn:Show()
end
CQ.BuffOtherUpdate = function() safe("buff pour les autres", Update) end

On("PLAYER_TARGET_CHANGED", function() safe("buff pour les autres", Update) end)
On("UNIT_AURA", function(unit) if unit == "target" then safe("buff pour les autres", Update) end end)
On("PLAYER_REGEN_DISABLED", function() btn:Hide() end)             -- juste avant le verrou du combat
On("PLAYER_REGEN_ENABLED", function() safe("buff pour les autres", Update) end)

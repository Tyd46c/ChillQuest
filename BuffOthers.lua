-- ChillQuest - donner ton buff aux autres (idée du 23/12, inspirée de LetMeBuffYou : rien n'y est recopié).
-- Hors combat, quand tu cibles un joueur ami à qui il manque ton buff (mage : Intelligence des arcanes,
-- prêtre : Mot de pouvoir : Robustesse, druide : Marque du fauve), un bouton « Lui donner » apparaît sous
-- ta cible : un clic lance le sort sur lui. Le jeu interdit de le lancer sans ton clic (bouton sécurisé).
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, safe, On = CQ.T, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local BUFF = { MAGE = 1459, PRIEST = 1243, DRUID = 1126 }      -- rang 1 : le jeu choisit le rang selon la cible
-- version de groupe (demandé le 24/12) : Illumination des Arcanes, Prière de robustesse, Don du fauve ;
-- proposée quand 3 membres ou plus n'ont pas le buff. Sinon, en groupe, un clic = le membre suivant.
local GROUP = { MAGE = 23028, PRIEST = 21562, DRUID = 21849 }

-- paladin : Puissance pour le guerrier et le voleur, Sagesse pour les autres ; on ne propose rien à qui a
-- déjà une bénédiction, quelle qu'elle soit
local MIGHT, WISDOM = 19740, 19742
local MELEE = { WARRIOR = true, ROGUE = true }
local BLESSINGS = { 19740, 19742, 20217, 1038, 19977, 20911, 25782, 25894, 25898, 25895, 25890, 25899 }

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
local function Same(a, b)
    if not UnitIsUnit then return a == b end
    local ok, r = pcall(UnitIsUnit, a, b)
    return ok and CQ.Plain(r) and r and true or false
end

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
if CQ.StyleAction then CQ.StyleAction(btn, 0.1, 0.26, 0.52) end        -- allure commune (24/12)
if CQ.Pop then CQ.Pop(btn) end

local function Place()
    local anchor = (ChillQuestTargetFrame and ChillQuestTargetFrame:IsShown() and ChillQuestTargetFrame) or TargetFrame or UIParent
    btn:ClearAllPoints()
    btn:SetPoint("TOP", anchor, "BOTTOM", 0, -6)
end

-- en raid, ceci est appelé pour 40 joueurs : une seule question au jeu par joueur quand c'est possible.
-- Une valeur que le jeu cache (« secrète ») : on fait comme si le buff était là (pas de bouton au hasard).
local function HasBuff(unit, name)
    if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
        local ok, d = pcall(C_UnitAuras.GetAuraDataBySpellName, unit, name, "HELPFUL")
        if ok then
            if not CQ.Plain(d) then return true end
            return d ~= nil
        end
    end
    local get = CQ.GetUnitAura
    if not get then return true end
    for i = 1, 40 do
        local ok, d = pcall(get, unit, i, "HELPFUL")
        if not ok or not CQ.Plain(d) then return true end
        if not d then return false end
        if not CQ.Plain(d.name) then return true end
        if d.name == name then return true end
    end
    return false
end

-- un joueur ami, vivant, à qui il manque le buff (le sien ou celui de groupe)
local function Lacks(unit, names)
    if not (UnitExists(unit) and UnitIsPlayer(unit)) then return false end
    local okF, friend = pcall(UnitIsFriend, "player", unit)
    if not (okF and friend) or UnitIsDeadOrGhost(unit) then return false end
    if UnitIsConnected and not UnitIsConnected(unit) then return false end
    for _, n in ipairs(names) do if HasBuff(unit, n) then return false end end
    return true
end
local function InRange(unit)
    if not UnitInRange then return true end
    local ok, r, checked = pcall(UnitInRange, unit)
    if not ok or not CQ.Plain(r) then return true end
    return r or not checked
end

-- le bouton à montrer : sort, numéro, unité (nil = rien), et combien de membres il manque
local function Wanted()
    if not (DB and DB.buffOthers ~= false) then return nil end
    local _, class = UnitClass("player")
    local paladin = class == "PALADIN"
    local id = paladin and MIGHT or BUFF[class or ""]
    if not (id and Known(id)) then return nil end
    local name = SpellName(id)
    if not name then return nil end
    local gid = GROUP[class or ""]
    local gname = gid and SpellName(gid)
    local names = { name, gname }
    -- l'élixir « Intelligence supérieure » passe devant le sort, sauf le rang 5 (vu en jeu le 31/12)
    if class == "MAGE" and not Known(10157) then names = { name, gname, SpellName(11396) } end
    if paladin then
        names = {}
        for _, b in ipairs(BLESSINGS) do names[#names + 1] = SpellName(b) end
    end
    local function Pick(unit)                       -- le sort pour ce joueur
        if paladin then
            local _, c = UnitClass(unit)
            if CQ.Plain(c) and c and not MELEE[c] and Known(WISDOM) then return SpellName(WISDOM), WISDOM end
        end
        return name, id
    end
    -- d'abord ta cible
    if not Same("target", "player") and Lacks("target", names) then
        local n2, i2 = Pick("target")
        return n2, i2, "target", 1
    end
    -- puis ton groupe (toi compris : le rappel de buffs s'occupe de toi seul, ici c'est pour tout le monde)
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    if n == 0 then return nil end
    local raid = IsInRaid and IsInRaid()
    local units = {}
    if raid then for i = 1, n do units[#units + 1] = "raid" .. i end
    else units[1] = "player" for i = 1, n - 1 do units[#units + 1] = "party" .. i end end
    local missing = {}
    for _, u in ipairs(units) do
        if Lacks(u, names) and (Same(u, "player") or InRange(u)) then missing[#missing + 1] = u end
    end
    if #missing == 0 then return nil end
    if gid and Known(gid) and gname and #missing >= 3 then return gname, gid, "player", #missing, true end
    local others = {}                                  -- toi seul : c'est le rappel de buffs qui s'en charge
    for _, u in ipairs(missing) do if not Same(u, "player") then others[#others + 1] = u end end
    if #others == 0 then return nil end
    local n2, i2 = Pick(others[1])
    return n2, i2, others[1], #others
end
CQ.BuffOtherWanted = Wanted

local function Update()
    if Busy() then return end                       -- rien ne bouge en combat (bouton sécurisé)
    local name, id, unit, count, group = Wanted()
    if not name then btn:Hide() return end
    btn.spell = name
    btn:SetAttribute("spell", name)
    btn:SetAttribute("unit", unit)
    btn.icon:SetTexture((C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)) or (GetSpellTexture and GetSpellTexture(id)))
    if group then
        btn.txt:SetText(string.format(T("%s au groupe (%d)", "%s to the group (%d)"), name, count))
    elseif unit == "target" then
        btn.txt:SetText(string.format(T("Lui donner %s", "Give %s"), name))
    else
        local who = UnitName(unit) or "?"
        btn.txt:SetText(count > 1 and string.format(T("%s à %s (+%d)", "%s to %s (+%d)"), name, who, count - 1)
            or string.format(T("%s à %s", "%s to %s"), name, who))
    end
    btn:SetWidth(math.max(150, (btn.txt:GetStringWidth() or 0) + 40))
    Place()
    btn:Show()
end
CQ.BuffOtherUpdate = function() safe("buff pour les autres", Update) end

On("PLAYER_TARGET_CHANGED", function() safe("buff pour les autres", Update) end)
-- un buff qui change dans le groupe : on revoit au plus toutes les 0,5 s
local pending
local function Soon()
    if pending then return end
    pending = true
    C_Timer.After(0.5, function() pending = nil safe("buff pour les autres", Update) end)
end
On("UNIT_AURA", function(unit)
    if unit == "target" or unit == "player" or (type(unit) == "string" and (unit:find("^party") or unit:find("^raid"))) then Soon() end
end)
On("GROUP_ROSTER_UPDATE", Soon)
-- portée des membres : revue toutes les 3 s, seulement en groupe et hors combat
if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(3, function()
        if (GetNumGroupMembers and GetNumGroupMembers() or 0) > 0 and not Busy() then safe("buff pour les autres", Update) end
    end)
end
On("PLAYER_REGEN_DISABLED", function() btn:Hide() end)             -- juste avant le verrou du combat
On("PLAYER_REGEN_ENABLED", function() safe("buff pour les autres", Update) end)

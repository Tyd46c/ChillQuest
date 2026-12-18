-- ChillQuest - rappel de buffs : hors combat, une icône apparaît quand un buff de ta classe manque
-- (mage : Intelligence des Arcanes, armure...). Un clic sur l'icône le lance sur toi.
-- Idée de SmartBuff, en simple : seulement tes propres buffs, sans réglage par groupe.
--   * un « groupe » = des buffs qui se remplacent (une seule armure de mage à la fois) : si l'un d'eux est
--     sur toi, rien ne manque ; sinon on propose le premier de la liste que tu connais ;
--   * le sort est lancé par son nom, donc au rang le plus haut que tu connais ;
--   * l'icône est un bouton sécurisé du jeu : elle n'est ni montrée, ni cachée, ni changée en combat
--     (elle se cache quand le combat commence) ;
--   * rien en monture, en vol, mort ou fantôme.
-- Le jeu peut cacher les buffs dans certaines situations : si on ne peut pas les lire, on ne rappelle rien.
-- Si SmartBuff ou vanThosBuffReminder sont encore chargés, ChillQuest les laisse faire.
local ADDON, CQ = ...
local T, Print, safe, On, Tip, TipHide = CQ.T, CQ.Print, CQ.safe, CQ.On, CQ.Tip, CQ.TipHide
local DB
CQ.UseDB(function(db) DB = db end)

-- numéros de sorts (rang 1) ; have = ceux qui comptent comme « déjà là », cast = à lancer, dans l'ordre
local GROUPS = {
    MAGE = {
        { have = { 1459, 23028 }, cast = { 1459 } },                       -- Intelligence / Illumination des Arcanes
        { have = { 7302, 168, 6117 }, cast = { 7302, 168, 6117 } },        -- Armure de glace, de givre, du mage
    },
    PRIEST = {
        { have = { 1243, 21562 }, cast = { 1243 } },                       -- Robustesse / Prière de robustesse
        { have = { 588 }, cast = { 588 } },                                -- Feu intérieur
    },
    DRUID = {
        { have = { 1126, 21849 }, cast = { 1126 } },                       -- Marque / Don du fauve
    },
    WARLOCK = {
        { have = { 706, 687 }, cast = { 706, 687 } },                      -- Armure démoniaque, Peau de démon
    },
    HUNTER = {
        { have = { 13165, 13163, 5118, 13159 }, cast = { 13165, 13163 } }, -- un aspect (faucon, singe, guépard, meute)
    },
    SHAMAN = {
        { have = { 324 }, cast = { 324 } },                                -- Bouclier de foudre
    },
    PALADIN = {
        { have = { 19740, 19742, 20217, 19977, 1038, 20911 }, cast = { 19740, 19742 } }, -- une bénédiction
    },
}

local function Active()
    return DB ~= nil and DB.buffs.on and not CQ.AddOnLoaded("SmartBuff") and not CQ.AddOnLoaded("vanThosBuffReminder")
end
local function Busy() return InCombatLockdown and InCombatLockdown() end

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end
local function SpellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
    if GetSpellInfo then return select(3, GetSpellInfo(id)) end
end

-- le buff (par son nom) est-il sur toi ? nil = impossible à savoir
local function HasAura(name)
    if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
        local ok, data = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
        if not ok then return nil end
        return data ~= nil
    end
    if AuraUtil and AuraUtil.FindAuraByName then
        local ok, found = pcall(AuraUtil.FindAuraByName, name, "player", "HELPFUL")
        if not ok then return nil end
        return found ~= nil
    end
    return nil
end

-- premier buff qui manque : numéro du sort à lancer, ou nil
local function Missing()
    local class = select(2, UnitClass("player"))
    for _, g in ipairs(GROUPS[class] or {}) do
        local spell
        for _, id in ipairs(g.cast) do
            if IsPlayerSpell(id) then spell = id break end
        end
        if spell then
            local present = false
            for _, id in ipairs(g.have) do
                local name = SpellName(id)
                if name then
                    local has = HasAura(name)
                    if has == nil then return nil end         -- buffs illisibles : on ne rappelle rien
                    if has then present = true break end
                end
            end
            if not present then return spell end
        end
    end
end

local function Quiet()
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return true end
    if IsMounted and IsMounted() then return true end
    if UnitOnTaxi and UnitOnTaxi("player") then return true end
    return false
end

------------------------------------------------------------------ l'icône
local holder = CreateFrame("Frame", "ChillQuestBuffs", UIParent)
holder:SetSize(44, 44)
holder:SetMovable(true)
holder:SetClampedToScreen(true)

local btn = CreateFrame("Button", "ChillQuestBuffButton", holder, "SecureActionButtonTemplate")
btn:SetAllPoints()
btn:RegisterForClicks("AnyUp", "AnyDown")
btn:RegisterForDrag("LeftButton")
btn:SetAttribute("type", "spell")
btn:SetAttribute("unit", "player")
btn.icon = btn:CreateTexture(nil, "ARTWORK")
btn.icon:SetAllPoints()
btn.border = btn:CreateTexture(nil, "BACKGROUND")
btn.border:SetPoint("TOPLEFT", -3, 3)
btn.border:SetPoint("BOTTOMRIGHT", 3, -3)
btn.border:SetColorTexture(1, 0.82, 0, 0.9)
btn.label = btn:CreateFontString(nil, "OVERLAY")
btn.label:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
btn.label:SetPoint("TOP", btn, "BOTTOM", 0, -4)
btn.label:SetTextColor(1, 0.82, 0)
holder:Hide()

btn:SetScript("OnDragStart", function()
    if DB and not DB.clock.locked and not Busy() then holder:StartMoving() end
end)
btn:SetScript("OnDragStop", function()
    holder:StopMovingOrSizing()
    if DB then CQ.SavePos(holder, DB.buffs) end
end)
btn:SetScript("OnEnter", function(self)
    if not self.cqSpell then return end
    Tip(self, SpellName(self.cqSpell) or "?", 1, 0.82, 0, "ANCHOR_RIGHT")
    GameTooltip:AddLine(T("Clic : le lancer sur toi.", "Click: cast it on yourself."), 1, 1, 1)
    if DB and not DB.clock.locked then
        GameTooltip:AddLine(T("Glisser : déplacer l'icône", "Drag: move the icon"), 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end)
btn:SetScript("OnLeave", TipHide)

local pending = false
local function Update()
    if not DB then return end
    if Busy() then pending = true return end
    pending = false
    local spell = Active() and not Quiet() and Missing()
    local name = spell and SpellName(spell)
    if not name then
        holder:Hide()
        btn.cqSpell = nil
        return
    end
    if btn.cqSpell ~= spell then
        btn.cqSpell = spell
        btn:SetAttribute("spell", name)
        btn.icon:SetTexture(SpellIcon(spell))
        btn.label:SetText(string.format(T("Manque : %s", "Missing: %s"), name))
    end
    holder:SetScale(DB.buffs.scale or 1)
    holder:Show()
end

-- les changements de buffs arrivent en rafale : on regarde une fois, un instant après
local queued = false
local function Soon()
    if queued then return end
    queued = true
    C_Timer.After(0.3, function() queued = false safe("buffs", Update) end)
end

local function Place()
    if DB and not Busy() then CQ.ApplyPos(holder, DB.buffs) end
end

On("PLAYER_LOGIN", function() Place() C_Timer.After(3, function() safe("buffs", Update) end) end)
-- UNIT_AURA arrive des centaines de fois par seconde en groupe (tous les joueurs, toutes les plaques) :
-- un cadre à part qui ne l'écoute que pour toi
local auraWatch = CreateFrame("Frame")
if auraWatch.RegisterUnitEvent then
    auraWatch:RegisterUnitEvent("UNIT_AURA", "player")
else
    auraWatch:RegisterEvent("UNIT_AURA")
end
auraWatch:SetScript("OnEvent", function(_, _, unit) if unit == "player" then Soon() end end)
On("PLAYER_REGEN_DISABLED", function() holder:Hide() end)       -- dernier moment où le jeu le permet
On("PLAYER_REGEN_ENABLED", Soon)
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED", "PLAYER_MOUNT_DISPLAY_CHANGED", "PLAYER_ALIVE",
                     "PLAYER_UNGHOST", "PLAYER_DEAD", "PLAYER_CONTROL_GAINED", "PLAYER_CONTROL_LOST" }) do
    On(e, Soon)
end

-- /chill buffs : marche / arrêt ; reset : place par défaut
local function BuffsCommand(arg)
    if arg == "reset" then
        local d = CQ.defaults.buffs
        DB.buffs.point, DB.buffs.x, DB.buffs.y = d.point, d.x, d.y
        Place()
    else
        DB.buffs.on = not DB.buffs.on
        Print(T("Rappel de buffs ", "Buff reminder ") .. (DB.buffs.on and T("|cff55ff55activé|r", "|cff55ff55on|r")
            or T("|cffff5555désactivé|r", "|cffff5555off|r")))
    end
    Update()
end

CQ.BuffsCommand, CQ.UpdateBuffs, CQ.PlaceBuffs = BuffsCommand, Update, Place
CQ.BuffButton = btn

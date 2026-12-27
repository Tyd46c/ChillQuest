-- ChillQuest - portails et téléportations du mage : un petit bouton (glisser pour le déplacer) ; un clic
-- ouvre la liste des destinations que tu connais, un clic sur une destination lance le sort. Sur le bouton,
-- les runes qu'il te reste (téléportation | portail).
--   * les sorts sont reconnus par leur numéro, sinon par leur nom dans ton grimoire (sur Forever le numéro
--     ne suffit pas toujours) ;
--   * la liste ne s'ouvre ni ne se met à jour en combat (le jeu l'interdit) : à la fin du combat.
local ADDON, CQ = ...
local T, safe = CQ.T, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local SIZE = 30
local RUNE_TP, RUNE_PORTAL = 17031, 17032
-- { sort, portail ?, faction } : téléportations puis portails (on ne montre que les connus, de ta faction :
-- au cas où la recherche par le nom répondrait aussi pour un sort de l'autre camp)
local SPELLS = {
    { 3561, false, "Alliance" }, { 3562, false, "Alliance" }, { 3565, false, "Alliance" },
    { 3563, false, "Horde" }, { 3567, false, "Horde" }, { 3566, false, "Horde" },
    { 10059, true, "Alliance" }, { 11416, true, "Alliance" }, { 11419, true, "Alliance" },
    { 11418, true, "Horde" }, { 11417, true, "Horde" }, { 11420, true, "Horde" },
}

local function Busy() return InCombatLockdown and InCombatLockdown() end
local function IsMage() local _, c = UnitClass("player") return c == "MAGE" end

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, id)
        if ok and type(n) == "string" and n ~= "" then return n end
    end
    if GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, id)
        if ok and type(n) == "string" and n ~= "" then return n end
    end
end

local function Known(id)
    for _, fn in ipairs({ IsPlayerSpell, IsSpellKnown }) do
        local ok, k = pcall(fn or function() end, id)
        if ok and k then return true end
    end
    local name = SpellName(id)
    if name and C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)       -- par le nom : seulement les sorts du grimoire
        if ok and type(info) == "table" then return true end
    end
    return false
end

-- les destinations connues : { { id, name, portal, icon }, ... }
local function KnownList()
    local out = {}
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    for _, s in ipairs(SPELLS) do
        if (not faction or faction == s[3]) and Known(s[1]) then
            local icon = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(s[1])
            out[#out + 1] = { id = s[1], name = SpellName(s[1]) or tostring(s[1]), portal = s[2] and true or false, icon = icon }
        end
    end
    return out
end
CQ.PortsKnown = KnownList

local function Runes(id)
    local n = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id)) or 0
    return tonumber(n) or 0
end

------------------------------------------------------------------ le bouton et sa liste
local main = CreateFrame("Button", "ChillQuestPorts", UIParent)
main:SetSize(SIZE, SIZE)
main:SetPoint("BOTTOM", UIParent, "BOTTOM", -200, 180)
main:RegisterForClicks("LeftButtonUp")
main:Hide()
main.icon = main:CreateTexture(nil, "ARTWORK")
main.icon:SetAllPoints()
main.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
main.icon:SetTexture("Interface\\Icons\\Spell_Arcane_PortalIronForge")
main.border = main:CreateTexture(nil, "BACKGROUND")
main.border:SetPoint("TOPLEFT", -2, 2)
main.border:SetPoint("BOTTOMRIGHT", 2, -2)
main.border:SetColorTexture(1, 0.82, 0, 0.6)
main.runes = main:CreateFontString(nil, "OVERLAY")
main.runes:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
main.runes:SetPoint("TOP", main, "BOTTOM", 0, -2)
if CQ.Movable then CQ.Movable(main, "ports") end
-- pas en combat : le bouton porte des boutons sécurisés, le jeu refuse alors de le bouger
local startMove = main:GetScript("OnDragStart")
main:SetScript("OnDragStart", function(self)
    if Busy() then return end
    self.cqDragged = true
    if startMove then startMove(self) else self:StartMoving() end
end)

local fly = CreateFrame("Frame", "ChillQuestPortsList", main)
fly:SetPoint("BOTTOM", main, "TOP", 0, 6)
fly:SetSize(SIZE + 8, SIZE)
fly:Hide()
fly.bg = fly:CreateTexture(nil, "BACKGROUND")
fly.bg:SetAllPoints()
fly.bg:SetColorTexture(0, 0, 0, 0.6)
if CQ.Dress then CQ.Dress(fly.bg, 0.8) end      -- allure commune (24/12)

CQ.AutoClose(fly, main, true)

local buttons = {}
local function Button(i)
    local b = buttons[i]
    if b then return b end
    b = CreateFrame("Button", "ChillQuestPortsButton" .. i, fly, "SecureActionButtonTemplate")
    b:SetSize(SIZE, SIZE)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.tag = b:CreateFontString(nil, "OVERLAY")              -- « P » sur un portail : il emmène aussi le groupe
    b.tag:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    b.tag:SetPoint("BOTTOMRIGHT", -1, 1)
    b.tag:SetTextColor(0.6, 0.85, 1)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.spell and GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(self.spell) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:HookScript("PostClick", function() if not Busy() then fly:Hide() end end)
    buttons[i] = b
    return b
end

-- dans l'horloge (demandé le 20/12) : en haut à gauche, à droite du tiroir des addons, la liste s'ouvre dessous ; sinon libre
-- sur l'écran (glisser pour le déplacer). Jamais en combat (boutons sécurisés).
local function Dock()
    local clock = CQ.clock
    if DB.ports.clock ~= false and clock then
        main.inClock = true
        main:SetParent(clock)
        main:SetFrameStrata(clock:GetFrameStrata())
        main:SetFrameLevel((clock:GetFrameLevel() or 1) + 5)
        main:SetSize(16, 16)
        local bag = _G.ChillQuestMinibag
        local x = (bag and bag.inClock and bag:IsShown()) and 52 or 32
        main:ClearAllPoints()
        main:SetPoint("TOPLEFT", clock, "TOPLEFT", x, -4)
        main.border:Hide()
        main.runes:ClearAllPoints()
        main.runes:SetPoint("BOTTOMRIGHT", main, "BOTTOMRIGHT", 3, -3)
        main.runes:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
        main:RegisterForDrag()
        fly:ClearAllPoints()
        fly:SetPoint("TOP", main, "BOTTOM", 0, -4)
    elseif main.inClock then
        main.inClock = nil
        main:SetParent(UIParent)
        main:SetFrameStrata("MEDIUM")
        main:SetSize(SIZE, SIZE)
        main.border:Show()
        main.runes:ClearAllPoints()
        main.runes:SetPoint("TOP", main, "BOTTOM", 0, -2)
        main.runes:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
        main:ClearAllPoints()
        local pos = DB.pos and DB.pos.ports
        if pos and pos.point then main:SetPoint(pos.point, UIParent, pos.point, pos.x or 0, pos.y or 0)
        else main:SetPoint("BOTTOM", UIParent, "BOTTOM", -200, 180) end
        main:RegisterForDrag("LeftButton")
        fly:ClearAllPoints()
        fly:SetPoint("BOTTOM", main, "TOP", 0, 6)
    end
end

local dirty = false
local function Refresh()
    if Busy() then dirty = true return end
    dirty = false
    local list = (DB and DB.ports.on and IsMage()) and KnownList() or {}
    if #list == 0 then
        fly:Hide()
        main:Hide()
        return
    end
    for i, s in ipairs(list) do
        local b = Button(i)
        b.spell = s.id
        b:SetAttribute("type", "spell")
        b:SetAttribute("spell", s.name)
        b.icon:SetTexture(s.icon)
        b.tag:SetText(s.portal and "P" or "")
        b:ClearAllPoints()
        b:SetPoint("BOTTOM", fly, "BOTTOM", 0, 4 + (i - 1) * (SIZE + 4))
        b:Show()
    end
    for i = #list + 1, #buttons do buttons[i]:Hide() end
    fly:SetHeight(#list * (SIZE + 4) + 4)
    main.icon:SetTexture(list[1].icon or "Interface\\Icons\\Spell_Arcane_PortalIronForge")
    Dock()
    if main.inClock then
        main.runes:SetText(string.format("|cffd9b38c%d|r", Runes(RUNE_TP)))      -- petit chiffre dans le coin
    else
        main.runes:SetText(string.format("|cffd9b38c%d|r |cff999999·|r |cff99d9ff%d|r", Runes(RUNE_TP), Runes(RUNE_PORTAL)))
    end
    main:Show()
end
CQ.UpdatePorts = function() safe("portails", Refresh) end

main:SetScript("OnClick", function(self)
    if self.cqDragged then self.cqDragged = nil return end
    if Busy() then return end
    fly:SetShown(not fly:IsShown())
end)
main:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(T("Portails et téléportations", "Portals and teleports"), 1, 0.82, 0)
    GameTooltip:AddLine(string.format(T("Runes de téléportation : %d", "Runes of Teleportation: %d"), Runes(RUNE_TP)), 1, 1, 1)
    GameTooltip:AddLine(string.format(T("Runes des portails : %d", "Runes of Portals: %d"), Runes(RUNE_PORTAL)), 1, 1, 1)
    GameTooltip:AddLine(main.inClock and T("Clic : la liste.", "Click: the list.") or T("Clic : la liste. Glisser : déplacer.", "Click: the list. Drag: move."), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
main:SetScript("OnLeave", function() GameTooltip:Hide() end)

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "SPELLS_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED", "LEARNED_SPELL_IN_TAB" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", CQ.Auto(function(_, event)
    if event == "PLAYER_REGEN_ENABLED" and not dirty then return end
    CQ.UpdatePorts()
end))

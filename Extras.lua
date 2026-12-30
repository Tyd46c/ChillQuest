-- ChillQuest - d'autres petites aides (demandées le 27/12) :
--   1. mage : eau, nourriture ou gemme à refaire : des icônes dans la barre d'actions ;
--   2. mauvais équipement au début d'un combat : canne à pêche en main, carotte encore au cou ;
--   3. secourisme : peu de bandages et assez de tissu : un bouton ouvre le métier ;
--   4. foyer : en arrivant dans une auberge loin de ton foyer, un rappel ;
--   5. raids verrouillés, dans l'infobulle de l'horloge.
-- Les boutons (clic droit : plus tard) n'existent qu'hors combat, comme le veut le jeu.
local ADDON, CQ = ...
local C_Timer = CQ.Timer
local T, safe, On, Tip, TipHide = CQ.T, CQ.safe, CQ.On, CQ.Tip, CQ.TipHide
local DB
CQ.UseDB(function(db) DB = db; DB.assist = DB.assist or {} end)

local function On_(key) return DB and DB.assist and DB.assist[key] ~= false end
local function Busy() return InCombatLockdown and InCombatLockdown() end
local function Count(ids)
    local f, n = (C_Item and C_Item.GetItemCount) or GetItemCount, 0
    for _, id in ipairs(ids) do
        local ok, c = pcall(f, id)
        n = n + (ok and tonumber(c) or 0)
    end
    return n
end
local function SpellName(id)
    return (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id)) or nil
end
local function Known(id)
    for _, f in ipairs({ IsPlayerSpell, IsSpellKnown }) do
        if type(f) == "function" then local ok, k = pcall(f, id) if ok and k then return true end end
    end
    return false
end
local function Alert(msg)
    if UIErrorsFrame and UIErrorsFrame.AddMessage then pcall(UIErrorsFrame.AddMessage, UIErrorsFrame, msg, 1, 0.5, 0.1) end
    if DB and DB.sound ~= false and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING) end
end

------------------------------------------------------------------ sous l'horloge, jamais dessus
-- Vu le 27/12 : la carte à une place fixe recouvrait l'horloge et ses icônes. Sa place est calculée d'après
-- celle de l'horloge (au-dessus si l'horloge est en bas de l'écran), sans l'y accrocher : un bouton de sort
-- accroché à l'horloge la bloquerait en combat. Une carte déplacée à la souris garde sa place.
local ROW = 58                                      -- les rangées d'icônes sous l'horloge
local function UnderClock(f, extra)
    local clock = CQ.clock
    if not clock or f.cqDragging or (f.cqPosKey and DB and DB.pos and DB.pos[f.cqPosKey]) then return end
    local ok, cx, bottom, top, s, us = pcall(function()
        return (clock:GetCenter()), clock:GetBottom(), clock:GetTop(), clock:GetEffectiveScale(), UIParent:GetEffectiveScale()
    end)
    if not (ok and tonumber(cx) and tonumber(bottom) and tonumber(top) and tonumber(s) and tonumber(us) and us > 0) then return end
    local k = s / us
    local x, y = cx * k - UIParent:GetWidth() / 2, bottom * k - ROW - (extra or 0)
    if y - f:GetHeight() < 0 then y = top * k + 8 + (extra or 0) + f:GetHeight() end
    f:ClearAllPoints()
    f:SetPoint("TOP", UIParent, "BOTTOM", x, y)
end
CQ.UnderClock = UnderClock

------------------------------------------------------------------ la barre d'actions
-- (27/12, « ne pas encombrer l'écran ») : tout ce qui se fait d'un clic (portail demandé, eau, nourriture,
-- gemmes, bandages, cuisine, appât) tient dans une seule petite rangée d'icônes, qui n'existe que s'il y a
-- quelque chose à faire. Clic droit sur une icône : plus tard, jusqu'à la zone suivante.
local later = {}
local ICON, GAP = 36, 8
local bar = CreateFrame("Frame", "ChillQuestActions", UIParent)
bar:SetSize(ICON + 2 * GAP, ICON + 14)
bar:SetPoint("TOP", UIParent, "TOP", 0, -150)
bar:Hide()
bar.bg = bar:CreateTexture(nil, "BACKGROUND")
bar.bg:SetAllPoints()
bar.bg:SetColorTexture(0.05, 0.05, 0.08, 0.8)
if CQ.Edge then CQ.Edge(bar, 0.55, 0.5, 0.42, 0.9, 10, 0) end
if CQ.Movable then CQ.Movable(bar, "actions", true) end

local slots = {}
local function Slot(i)
    if slots[i] then return slots[i] end
    local b = CreateFrame("Button", "ChillQuestAction" .. i, bar, "SecureActionButtonTemplate")
    b:SetSize(ICON, ICON)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b.glow = b:CreateTexture(nil, "BACKGROUND")                 -- quelqu'un attend : liseré doré
    b.glow:SetPoint("TOPLEFT", -3, 3)
    b.glow:SetPoint("BOTTOMRIGHT", 3, -3)
    b.glow:SetColorTexture(1, 0.82, 0, 0.9)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.count = b:CreateFontString(nil, "OVERLAY")
    b.count:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
    b.count:SetPoint("BOTTOMRIGHT", 1, 1)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetScript("PostClick", function(self, button, down)
        local e = self.e
        if not e or Busy() then return end
        if button == "RightButton" then
            later[e.key] = true
            CQ.UpdateExtras()
        elseif e.post then
            safe("actions", e.post, button, down)
        end
    end)
    b:SetScript("OnEnter", function(self)
        local e = self.e
        if not e then return end
        Tip(self, e.title, 1, 0.82, 0, "ANCHOR_RIGHT")       -- à côté : le curseur la cachait
        if e.hint then GameTooltip:AddLine(e.hint, 1, 1, 1, true) end
        GameTooltip:AddLine(T("Clic droit : plus tard", "Right-click: later"), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", TipHide)
    slots[i] = b
    return b
end

local function SpellIcon(id) return C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id) end
local function ItemIcon(id) return C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) end

------------------------------------------------------------------ 1. mage : les réserves
CQ.SupplyCard = function() return On_("stock") end
local function Stock(list)
    if not On_("stock") or later.stock then return end
    for _, e in ipairs(CQ.MageMissing and CQ.MageMissing() or {}) do
        list[#list + 1] = { key = "stock", type = "spell", value = e.spellName or SpellName(e.spell) or e.spell,
            icon = (e.item and ItemIcon(e.item)) or SpellIcon(e.spell), title = e.name,
            count = e.count and ((e.count == 0 and "|cffff5050" or "|cffffffff") .. e.count .. "|r"),
            hint = e.count and string.format(T("Il en reste %d. Clic : en invoquer", "%d left. Click: conjure more"), e.count)
                or T("Clic : l'invoquer", "Click: conjure it") }
    end
end

------------------------------------------------------------------ 3. secourisme
-- { compétence nécessaire, tissu du bandage simple }, du meilleur au plus faible
local CLOTH = { { 260, 14047 }, { 210, 4338 }, { 150, 4306 }, { 80, 2592 }, { 1, 2589 } }
local BANDAGES = { 1251, 2581, 3530, 3531, 6450, 6451, 8544, 8545, 14529, 14530 }
local function AidRank()
    local mine = SpellName(3273)                    -- le nom du métier, dans la langue du jeu
    if not (mine and GetNumSkillLines and GetSkillLineInfo) then return nil end
    local ok, n = pcall(GetNumSkillLines)
    for i = 1, ok and tonumber(n) or 0 do
        local okS, name, header, _, rank = pcall(GetSkillLineInfo, i)
        if okS and not header and name == mine then return tonumber(rank), mine end
    end
end
local function FirstAid(list)
    if not On_("aid") or later.aid or Count(BANDAGES) >= 5 then return end
    local rank, name = AidRank()
    if not rank then return end
    for _, c in ipairs(CLOTH) do
        if rank >= c[1] then
            local n = Count({ c[2] })
            if n >= 5 then
                list[#list + 1] = { key = "aid", type = "spell", value = name, icon = SpellIcon(3273), count = n,
                    title = string.format(T("Secourisme : de quoi faire %d bandages", "First aid: cloth for %d bandages"), n) }
                return
            end
        end
    end
end

if CQ.clock and CQ.clock.HookScript then              -- l'horloge grandit ou rétrécit : la barre suit
    CQ.clock:HookScript("OnSizeChanged", function()
        if bar:IsShown() and not Busy() then safe("aides", UnderClock, bar) end
    end)
end

------------------------------------------------------------------ cuisine : de la viande ou du poisson crus
local function RawMeat()
    local n = 0
    if not (C_Container and C_Item and C_Item.GetItemInfoInstant) then return 0 end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                local ok, _, _, _, _, _, classID, subID = pcall(C_Item.GetItemInfoInstant, info.itemID)
                if ok and classID == 7 and subID == 8 then n = n + (info.stackCount or 1) end   -- « viande » (artisanat)
            end
        end
    end
    return n
end
local function Cook(list)
    if not On_("cook") or later.cook then return end
    local name = SpellName(2550)                              -- le métier Cuisine, dans la langue du jeu
    if not (name and Known(2550)) then return end
    local n = RawMeat()
    if n < 5 then return end
    list[#list + 1] = { key = "cook", type = "spell", value = name, icon = SpellIcon(2550), count = n,
        title = string.format(T("Cuisine : %d ingrédients à cuire", "Cooking: %d ingredients to cook"), n) }
end

------------------------------------------------------------------ pêche : la canne n'a plus d'appât
local LURES = { 6533, 6532, 7307, 6811, 6530, 6529 }           -- du meilleur au plus simple
local function Lure(list)
    if not On_("lure") or later.lure or not (GetInventoryItemID and GetWeaponEnchantInfo) then return end
    local main = GetInventoryItemID("player", 16)
    if not (main and C_Item and C_Item.GetItemInfoInstant) then return end
    local ok, _, _, _, _, _, classID, subID = pcall(C_Item.GetItemInfoInstant, main)
    if not (ok and classID == 2 and subID == 20) or GetWeaponEnchantInfo() then return end
    for _, id in ipairs(LURES) do
        if Count({ id }) > 0 then
            list[#list + 1] = { key = "lure", type = "macro", value = "/use item:" .. id .. "\n/use 16",
                icon = ItemIcon(id), title = T("Mettre un appât sur la canne", "Put a lure on the pole") }
            return
        end
    end
end

local ATTR = { spell = "spell1", macro = "macrotext1" }
local function Ask(list)
    local e = not later.ask and CQ.AskEntry and CQ.AskEntry()
    if e then list[#list + 1] = e end
end

local dirty = false
local function Update()
    if Busy() then dirty = true return end
    dirty = false
    local list = {}
    for _, add in ipairs({ Ask, Stock, FirstAid, Cook, Lure }) do add(list) end      -- qui attend d'abord
    for i, e in ipairs(list) do
        local b = Slot(i)
        b.e = e
        b:SetAttribute("type1", e.type)
        b:SetAttribute(ATTR[e.type], e.value)
        b.icon:SetTexture(e.icon)
        b.count:SetText(e.count or "")
        b.glow:SetShown(e.glow and true or false)
        b:ClearAllPoints()
        b:SetPoint("LEFT", bar, "LEFT", GAP + (i - 1) * (ICON + GAP), 0)
        b:Show()
    end
    for i = #list + 1, #slots do slots[i]:Hide() slots[i].e = nil end
    if #list == 0 then bar:Hide() return end
    bar:SetWidth(GAP + #list * (ICON + GAP))
    UnderClock(bar)
    bar:Show()
end
-- l'icône affichée pour une sorte d'action (tests et autres fichiers)
CQ.Action = function(key)
    if not bar:IsShown() then return nil end
    for _, b in ipairs(slots) do if b.e and b.e.key == key and b:IsShown() then return b end end
end
CQ.UpdateExtras = function() safe("aides", Update) end
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "SPELLS_CHANGED", "PLAYER_EQUIPMENT_CHANGED",
        "UNIT_INVENTORY_CHANGED" }) do
    On(e, function() CQ.UpdateExtras() end)
end
On("PLAYER_REGEN_ENABLED", function() if dirty then CQ.UpdateExtras() end CQ.UpdateExtras() end)
On("ZONE_CHANGED_NEW_AREA", function() later.stock, later.aid, later.cook, later.lure, later.ask = nil, nil, nil, nil, nil CQ.UpdateExtras() end)

------------------------------------------------------------------ 2. mauvais équipement
local CARROT, warned = 11122, -60
local function Gear()
    if not On_("gear") or GetTime() - warned < 60 then return end
    local main = GetInventoryItemID and GetInventoryItemID("player", 16)
    if main and C_Item and C_Item.GetItemInfoInstant then
        local ok, _, _, _, _, _, classID, subID = pcall(C_Item.GetItemInfoInstant, main)
        if ok and classID == 2 and subID == 20 then
            warned = GetTime()
            Alert(T("Ta canne à pêche est encore en main !", "Your fishing pole is still in your hand!"))
            return
        end
    end
    if GetInventoryItemID and (GetInventoryItemID("player", 13) == CARROT or GetInventoryItemID("player", 14) == CARROT) then
        warned = GetTime()
        Alert(T("La carotte est encore équipée !", "The carrot is still equipped!"))
    end
end
On("PLAYER_REGEN_DISABLED", function()
    -- à ce moment le jeu permet encore de cacher les boutons
    if not Busy() then bar:Hide() end
    dirty = true
    safe("équipement", Gear)
end)

------------------------------------------------------------------ 4. foyer
local told = {}
local function Hearth()
    if not (On_("hearth") and IsResting and IsResting() and GetBindLocation) then return end
    local bind = GetBindLocation()
    local zone, sub = GetZoneText and GetZoneText(), GetSubZoneText and GetSubZoneText()
    if type(bind) ~= "string" or bind == "" or bind == zone or bind == sub then return end
    local here = (sub and sub ~= "" and sub) or zone
    if not here or told[here] then return end
    told[here] = true
    if CQ.Toast then
        CQ.Toast(string.format(T("Ton foyer est à %s. Tu peux le changer chez l'aubergiste d'ici.",
            "Your hearth is set to %s. You can change it with the innkeeper here."), bind))
    end
end
On("PLAYER_UPDATE_RESTING", function() C_Timer.After(1, function() safe("foyer", Hearth) end) end)

------------------------------------------------------------------ 5. raids verrouillés
local function Left(sec)
    local d, h = math.floor(sec / 86400), math.floor(sec % 86400 / 3600)
    if d > 0 then return string.format(T("%d j %d h", "%dd %dh"), d, h) end
    return string.format(T("%d h %d min", "%dh %dmin"), h, math.floor(sec % 3600 / 60))
end
CQ.RaidTip = function(tip)
    if not (On_("raids") and GetNumSavedInstances and GetSavedInstanceInfo) then return end
    local head = false
    for i = 1, GetNumSavedInstances() or 0 do
        local name, _, reset, _, locked, _, _, isRaid = GetSavedInstanceInfo(i)
        if locked and isRaid and name then
            if not head then tip:AddLine(T("Raids verrouillés", "Locked raids"), 1, 0.82, 0) head = true end
            tip:AddDoubleLine(name, Left(tonumber(reset) or 0), 1, 1, 1, 1, 0.5, 0.5)
        end
    end
end
On("PLAYER_ENTERING_WORLD", function() if RequestRaidInfo then pcall(RequestRaidInfo) end end)

-- ChillQuest - d'autres petites aides (demandées le 27/12) :
--   1. mage : presque plus d'eau ou de nourriture invoquée : un bouton pour en refaire ;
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

------------------------------------------------------------------ les deux boutons
local later = {}                                    -- clic droit : plus tard (jusqu'à la zone suivante)
local function MakeSecure(key, name, y)
    local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
    b:SetSize(230, 30)
    b:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, y)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(0.05, 0.05, 0.08, 0.85)
    if CQ.Edge then CQ.Edge(b, 0.55, 0.5, 0.42, 0.9, 10, 0) end
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(24, 24)
    b.icon:SetPoint("LEFT", 4, 0)
    b.txt = b:CreateFontString(nil, "OVERLAY")
    b.txt:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    b.txt:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
    b.txt:SetPoint("RIGHT", -4, 0)
    b.txt:SetWordWrap(false)
    b:SetScript("PostClick", function(self, button)
        if button == "RightButton" and not Busy() then later[key] = true self:Hide() end
    end)
    b:SetScript("OnEnter", function(self)
        Tip(self, self.txt:GetText() or "", 1, 0.82, 0)
        GameTooltip:AddLine(T("Clic droit : plus tard", "Right-click: later"), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", TipHide)
    b:Hide()
    if CQ.Movable then CQ.Movable(b, key, true) end
    return b
end
local stock = MakeSecure("stock", "ChillQuestStockButton", 260)
local aid = MakeSecure("aid", "ChillQuestAidButton", 294)

local function Offer(b, spell, icon, text)
    b:SetAttribute("type1", "spell")
    b:SetAttribute("spell1", spell)
    b.icon:SetTexture(icon)
    b.txt:SetText(text)
    b:Show()
end

------------------------------------------------------------------ 1. mage : eau et nourriture
local WATER = { 5350, 2288, 2136, 3772, 8077, 8078, 8079 }
local FOOD = { 5349, 1113, 1114, 1487, 8075, 8076 }
local function Stock()
    local _, class = UnitClass("player")
    if class ~= "MAGE" or not On_("stock") or later.stock then return false end
    for _, e in ipairs({ { 5504, WATER, T("Peu d'eau (%d) : en invoquer", "Low on water (%d): conjure") },
            { 587, FOOD, T("Peu de nourriture (%d) : en invoquer", "Low on food (%d): conjure") } }) do
        local n = Count(e[2])
        local name = SpellName(e[1])
        if n < 10 and name and Known(e[1]) then
            local icon = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(e[1])
            Offer(stock, name, icon, string.format(e[3], n))
            return true
        end
    end
    return false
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
local function FirstAid()
    if not On_("aid") or later.aid or Count(BANDAGES) >= 5 then return false end
    local rank, name = AidRank()
    if not rank then return false end
    for _, c in ipairs(CLOTH) do
        if rank >= c[1] then
            local n = Count({ c[2] })
            if n >= 5 then
                local icon = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(3273)
                Offer(aid, name, icon, string.format(T("Secourisme : de quoi faire %d bandages", "First aid: cloth for %d bandages"), n))
                return true
            end
        end
    end
    return false
end

local dirty = false
local function Update()
    if Busy() then dirty = true return end
    dirty = false
    if not Stock() then stock:Hide() end
    if not FirstAid() then aid:Hide() end
end
CQ.UpdateExtras = function() safe("aides", Update) end
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "SPELLS_CHANGED" }) do
    On(e, function() CQ.UpdateExtras() end)
end
On("PLAYER_REGEN_ENABLED", function() if dirty then CQ.UpdateExtras() end CQ.UpdateExtras() end)
On("ZONE_CHANGED_NEW_AREA", function() later.stock, later.aid = nil, nil CQ.UpdateExtras() end)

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
    if not Busy() then stock:Hide() aid:Hide() end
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

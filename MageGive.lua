-- ChillQuest - mage : donner de l'eau et de la nourriture invoquées en un clic (demandé le 20/12).
-- Un petit bouton (verre d'eau) apparaît quand un mage cible un autre joueur ami et qu'il a des provisions
-- invoquées : un clic ouvre l'échange et y pose un tas d'eau et un tas de nourriture, du meilleur rang que
-- l'autre peut utiliser à son niveau. Le joueur n'a plus qu'à cliquer sur « Échanger » (le jeu interdit aux
-- addons de valider un échange). Aussi : /chill donner.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, Print, safe, On = CQ.T, CQ.Print, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

-- du meilleur rang au plus faible
local WATER = { 8079, 8078, 8077, 3772, 2136, 2288, 5350 }
local FOOD = { 8076, 8075, 1487, 1114, 1113, 5349 }

local function IsMage()
    local _, c = UnitClass("player")
    return c == "MAGE"
end
local function Fight() return InCombatLockdown and InCombatLockdown() end

local function MinLevel(id)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not get then return 0 end
    local ok, lvl = pcall(function() return select(5, get(id)) end)
    return (ok and tonumber(lvl)) or 0
end

-- le plus gros tas du meilleur rang utilisable au niveau « level »
local function BestStack(ids, level)
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then return nil end
    for _, id in ipairs(ids) do
        if MinLevel(id) <= level then
            local best
            for bag = 0, (NUM_BAG_SLOTS or 4) do
                for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
                    local info = C_Container.GetContainerItemInfo(bag, slot)
                    if info and info.itemID == id and not info.isLocked
                        and (not best or (info.stackCount or 1) > best.n) then
                        best = { bag = bag, slot = slot, n = info.stackCount or 1, id = id }
                    end
                end
            end
            if best then return best end
        end
    end
    return nil
end

local function HasAny() return BestStack(WATER, 999) ~= nil or BestStack(FOOD, 999) ~= nil end

local function GoodTarget()
    if not (UnitExists and UnitExists("target") and UnitIsPlayer and UnitIsPlayer("target")) then return false end
    if UnitIsUnit and UnitIsUnit("target", "player") then return false end
    if UnitIsFriend and not UnitIsFriend("player", "target") then return false end
    return true
end

local pending
local function FreeTradeSlot(from)
    for i = from, 6 do
        if not (GetTradePlayerItemLink and GetTradePlayerItemLink(i)) then return i end
    end
    return nil
end

local function Fill()
    if not pending then return end
    local lvl = pending.lvl
    pending = nil
    local put, i = 0, 1
    for _, ids in ipairs({ WATER, FOOD }) do
        local s = BestStack(ids, lvl)
        i = FreeTradeSlot(i)
        if s and i then
            C_Container.PickupContainerItem(s.bag, s.slot)
            ClickTradeButton(i)
            if ClearCursor then ClearCursor() end          -- jamais un objet laissé dans la main
            put, i = put + 1, i + 1
        end
    end
    if put > 0 then
        Print(T("Eau et nourriture posées dans l'échange : clique sur « Échanger ».",
            "Water and food placed in the trade: click \"Trade\"."))
    end
end

local function Give()
    if not IsMage() then return end
    if Fight() then Print(T("Pas pendant un combat.", "Not during combat.")) return end
    if not GoodTarget() then
        Print(T("Cible d'abord le joueur à qui donner l'eau et la nourriture.", "Target the player to give water and food to first."))
        return
    end
    if CheckInteractDistance then
        local ok, near = pcall(CheckInteractDistance, "target", 2)
        if ok and near == false then Print(T("Trop loin : rapproche-toi pour l'échange.", "Too far: get closer to trade.")) return end
    end
    local lvl = UnitLevel and UnitLevel("target") or 0
    if not lvl or lvl <= 0 then lvl = 999 end                -- niveau inconnu (??) : tout convient
    if not (BestStack(WATER, lvl) or BestStack(FOOD, lvl)) then
        Print(T("Rien à donner à ce niveau : invoque de l'eau ou de la nourriture d'abord.",
            "Nothing to give at that level: conjure water or food first."))
        return
    end
    pending = { lvl = lvl, t = GetTime() }
    if TradeFrame and TradeFrame:IsShown() then Fill() elseif InitiateTrade then InitiateTrade("target") end
end
CQ.MageGive = function() safe("donner", Give) end

On("TRADE_SHOW", function()
    if pending and GetTime() - pending.t < 15 then
        C_Timer.After(0.2, function() safe("donner", Fill) end)
    else
        pending = nil
    end
end)
On("TRADE_CLOSED", function() pending = nil end)

------------------------------------------------------------------ le bouton
local btn = CreateFrame("Button", "ChillQuestMageGive", UIParent)
btn:SetSize(30, 30)
btn:SetPoint("CENTER", UIParent, "CENTER", 260, 120)
btn:SetFrameStrata("MEDIUM")
btn.icon = btn:CreateTexture(nil, "ARTWORK")
btn.icon:SetAllPoints()
btn.icon:SetTexture("Interface\\Icons\\INV_Drink_18")
btn.food = btn:CreateTexture(nil, "OVERLAY")
btn.food:SetSize(16, 16)
btn.food:SetPoint("BOTTOMRIGHT", 4, -4)
btn.food:SetTexture("Interface\\Icons\\INV_Misc_Food_33")
btn:RegisterForClicks("LeftButtonUp")
btn:SetScript("OnClick", function() CQ.MageGive() end)
btn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(T("Donner eau et nourriture", "Give water and food"), 1, 1, 1)
    GameTooltip:AddLine(T("Clic : ouvre l'échange avec ta cible et y pose un tas de chaque, du bon niveau.",
        "Click: opens a trade with your target and puts one stack of each in it, of the right level."), 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(T("Ancre au coin : déplacer", "Corner anchor: move"), 0.6, 0.8, 1)
    GameTooltip:Show()
end)
btn:SetScript("OnLeave", CQ.TipHide)
btn:Hide()
CQ.Movable(btn, "mageGive", true)

local function Update()
    local show = DB and DB.give.on and IsMage() and not Fight() and GoodTarget() and HasAny()
    btn:SetShown(show and true or false)
end
CQ.UpdateMageGive = function() if DB then safe("donner", Update) end end

for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do
    On(e, CQ.UpdateMageGive)
end
On("PLAYER_LOGIN", CQ.UpdateMageGive)

-- ChillQuest - chez le marchand : réparer tout seul et vendre les objets gris (camelote).
--   * réparation : avec ton argent seulement (comme le mode « ownonly » d'AutoRepair) ; si tu n'as pas assez,
--     un message le dit et rien n'est fait.
--   * vente : tous les objets de qualité grise qui ont un prix, par paquets de 10 (le jeu n'aime pas en
--     recevoir trop d'un coup) ; un résumé dans le tchat. Les gris restent rachetables chez le marchand.
-- Si AutoRepair (réparation) ou Scrap (vente) sont encore chargés, ChillQuest leur laisse cette partie.
local ADDON, CQ = ...
local T, Print, safe, On = CQ.T, CQ.Print, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local POOR = (Enum and Enum.ItemQuality and Enum.ItemQuality.Poor) or 0
local BATCH, PAUSE = 10, 0.3
local open = false                -- fenêtre du marchand ouverte

local function Money(c)
    if GetCoinTextureString then return GetCoinTextureString(c) end
    local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    if g > 0 then return string.format("%d po %d pa %d pc", g, s, k) end
    if s > 0 then return string.format("%d pa %d pc", s, k) end
    return string.format("%d pc", k)
end

------------------------------------------------------------------ réparation
local function Repair()
    if not DB.merchant.repair or CQ.AddOnLoaded("AutoRepair") then return end
    if not (CanMerchantRepair and CanMerchantRepair()) then return end
    local cost, can = GetRepairAllCost()
    if not can or not cost or cost <= 0 then return end
    if cost > GetMoney() then
        Print("|cffff5555" .. string.format(T("Pas assez d'argent pour tout réparer (%s).",
            "Not enough money to repair everything (%s)."), Money(cost)) .. "|r")
        return
    end
    RepairAllItems(false)
    Print(string.format(T("Équipement réparé pour %s.", "Gear repaired for %s."), Money(cost)))
end

------------------------------------------------------------------ vente des objets gris
local Bags = C_Container or {}
local function NumSlots(bag) return (Bags.GetContainerNumSlots or GetContainerNumSlots or function() return 0 end)(bag) or 0 end
local function SlotInfo(bag, slot)
    if Bags.GetContainerItemInfo then return Bags.GetContainerItemInfo(bag, slot) end
end
local function UseItem(bag, slot) (Bags.UseContainerItem or UseContainerItem)(bag, slot) end

local function Price(info)
    local id = info.itemID
    local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local price = id and fn and select(11, fn(id))
    return price or 0
end

-- les objets gris vendables, dans l'ordre des sacs
local function Junk()
    local list = {}
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, NumSlots(bag) do
            local info = SlotInfo(bag, slot)
            if info and info.quality == POOR and not info.hasNoValue and not info.isLocked then
                local price = Price(info)
                if price > 0 then list[#list + 1] = { bag = bag, slot = slot, value = price * (info.stackCount or 1) } end
            end
        end
    end
    return list
end

local selling = false
local function SellJunk()
    if selling or not DB.merchant.sellJunk or CQ.AddOnLoaded("Scrap") then return end
    local list = Junk()
    if #list == 0 then return end
    selling = true
    local sold, total, i = 0, 0, 0
    local function Step()
        local n = 0
        while open and i < #list and n < BATCH do
            i, n = i + 1, n + 1
            local it = list[i]
            local info = SlotInfo(it.bag, it.slot)            -- toujours le même objet gris ?
            if info and info.quality == POOR and not info.isLocked then
                UseItem(it.bag, it.slot)
                sold, total = sold + 1, total + it.value
            end
        end
        if open and i < #list then
            C_Timer.After(PAUSE, function() safe("vente", Step) end)
            return
        end
        selling = false
        if sold > 0 then
            Print(string.format(T("%d objet(s) gris vendu(s) pour %s.", "%d grey item(s) sold for %s."), sold, Money(total)))
        end
    end
    Step()
end

On("MERCHANT_SHOW", function()
    open = true
    safe("réparation", Repair)
    safe("vente", SellJunk)
end)
On("MERCHANT_CLOSED", function() open = false end)

-- /chill marchand [reparer | gris]
local function MerchantCommand(arg)
    arg = arg or ""
    if arg == "reparer" or arg == "repair" then
        DB.merchant.repair = not DB.merchant.repair
    elseif arg == "gris" or arg == "grey" or arg == "gray" or arg == "junk" then
        DB.merchant.sellJunk = not DB.merchant.sellJunk
    end
    local function yes(v) return v and T("|cff55ff55oui|r", "|cff55ff55yes|r") or T("|cffff5555non|r", "|cffff5555no|r") end
    Print(string.format(T("Chez le marchand : réparer tout seul %s, vendre les objets gris %s.",
        "At the merchant: auto repair %s, sell grey items %s."), yes(DB.merchant.repair), yes(DB.merchant.sellJunk)))
end

CQ.MerchantCommand = MerchantCommand

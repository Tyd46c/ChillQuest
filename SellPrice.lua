-- ChillQuest - prix de vente dans l'infobulle : au survol d'un objet, ce que le marchand en donne (pour la
-- pile entière quand c'est une pile des sacs, avec le prix d'une unité à côté). Pratique pour faire de la
-- place dans des sacs pleins sans aller voir le marchand.
--   * rien pour un objet invendable (prix 0) ;
--   * si le jeu écrit déjà le prix (chez le marchand), ChillQuest ne le répète pas ;
--   * si Auctionator est chargé, il montre déjà le prix du marchand : ChillQuest le laisse faire.
local ADDON, CQ = ...
local T, safe = CQ.T, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local function Deferred() return CQ.AddOnLoaded("Auctionator") end

-- prix de vente d'une unité (en pièces de cuivre), 0 si invendable ou inconnu
local function UnitPrice(id)
    if not id then return 0 end
    local ok, price = pcall(function() return select(11, C_Item.GetItemInfo(id)) end)
    return (ok and tonumber(price)) or 0
end
CQ.SellUnitPrice = UnitPrice

-- nombre d'objets de la pile survolée : la case des sacs ou de la banque, sinon 1
local function StackCount(tip)
    local info = tip.processingInfo
    if info and info.getterName == "GetBagItem" and info.getterArgs and C_Container.GetContainerItemInfo then
        local ok, item = pcall(C_Container.GetContainerItemInfo, info.getterArgs[1], info.getterArgs[2])
        if ok and type(item) == "table" and tonumber(item.stackCount) then return item.stackCount end
    end
    return 1
end

-- le jeu a-t-il déjà mis un prix dans cette infobulle ?
local function AlreadyPriced(tip)
    local label = SELL_PRICE
    if type(label) ~= "string" or label == "" or not tip.NumLines then return false end
    local name = tip.GetName and tip:GetName()
    if not name then return false end
    for i = 1, tip:NumLines() do
        local line = _G[name .. "TextLeft" .. i]
        local txt = line and line.GetText and line:GetText()
        if type(txt) == "string" and txt:find(label, 1, true) then return true end
    end
    return false
end

-- la ligne à ajouter (ou nil) : « Vente : 1 po 20 pa (24 pa l'unité) »
local function PriceLine(id, count)
    local unit = UnitPrice(id)
    if unit <= 0 then return nil end
    count = math.max(1, tonumber(count) or 1)
    local txt = CQ.Money(unit * count)
    if count > 1 then txt = txt .. "  |cff999999(" .. string.format(T("%s l'unité", "%s each"), CQ.Money(unit)) .. ")|r" end
    return txt
end
CQ.SellPriceLine = PriceLine

local function AddPrice(tip, data)
    if not (DB and DB.sellprice.on) or Deferred() then return end
    local id = type(data) == "table" and data.id
    if not id and tip.GetItem then
        local ok, _, link = pcall(tip.GetItem, tip)
        id = ok and link and tonumber(link:match("item:(%d+)"))
    end
    if not id or AlreadyPriced(tip) then return end
    local line = PriceLine(id, StackCount(tip))
    if not line then return end
    tip:AddDoubleLine(T("Vente au marchand", "Vendor price"), line, 1, 0.82, 0, 1, 1, 1)
    tip:Show()
end

if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
        if tip == GameTooltip or tip == ItemRefTooltip then safe("prix de vente", AddPrice, tip, data) end
    end)
end

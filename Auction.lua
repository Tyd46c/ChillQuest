-- ChillQuest - hôtel des ventes (idée du 21/12, comme Auctionator, en simple) :
--   * quand tu regardes l'hôtel des ventes, ChillQuest retient le prix le plus bas de chaque objet vu
--     (pour tous tes personnages) ;
--   * au survol d'un objet, ce prix dans l'infobulle, avec son âge (« il y a 3 j ») ;
--   * la liste de courses s'ouvre à côté de l'hôtel des ventes s'il te manque des composants : un bouton
--     « HV » par composant lance la recherche, et le coût de ce qui manque est estimé.
-- Marche avec l'hôtel des ventes moderne (C_AuctionHouse) et l'ancien (GetAuctionItemInfo).
-- Si Auctionator est chargé, il montre déjà les prix : ChillQuest ne double pas la ligne.
local ADDON, CQ = ...
local T, safe, On, Print = CQ.T, CQ.safe, CQ.On, CQ.Print
local DB
CQ.UseDB(function(db) DB = db end)

local function Enabled() return DB and DB.ah and DB.ah.on end
local function Now() return (time and time()) or 0 end

-- « quelqu'un vend moins cher que toi » (demandé le 01/01) : mes prix, lus dans « mes enchères » ; un prix
-- vu sous le mien (récent : moins d'une heure) est annoncé une fois. Les objets à équiper sont laissés de
-- côté : le même numéro couvre des objets différents (« de l'Aigle », « de l'Ours »...).
local mine, told = {}, {}

local function Under(id)
    local my = mine[id]
    local e = my and DB and DB.ah and DB.ah.prices and DB.ah.prices[id]
    if not (e and DB.ah.under ~= false and Now() - (e.t or 0) < 3600 and e.p < my) then return end
    if told[id] == e.p then return end
    told[id] = e.p
    local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id))
        or (GetItemInfo and GetItemInfo(id)) or ("#" .. id)
    CQ.Notify(string.format(T("Quelqu'un vend moins cher que toi : %s (%s, toi %s).",
        "Someone is selling cheaper than you: %s (%s, you %s)."), name, CQ.Money(e.p), CQ.Money(my)))
end

local function Wearable(id)
    local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local loc = fn and select(4, fn(id))
    return type(loc) == "string" and loc ~= "" and loc ~= "INVTYPE_NON_EQUIP_IGNORE" and loc ~= "INVTYPE_NON_EQUIP"
end

local function Mine(id, unit)
    id, unit = tonumber(id), tonumber(unit)
    if not (id and unit and unit > 0) or Wearable(id) then return end
    unit = math.floor(unit + 0.5)
    if not mine[id] or unit < mine[id] then mine[id] = unit end
end

local function ReadOwned()
    local A = C_AuctionHouse
    if not (A and A.GetOwnedAuctions) then return end
    mine = {}
    for _, a in ipairs(A.GetOwnedAuctions() or {}) do
        -- status 0 : encore en vente ; buyoutAmount : le prix à l'unité
        if type(a) == "table" and a.itemKey and (a.status or 0) == 0 and CQ.Plain(a.buyoutAmount) then
            Mine(a.itemKey.itemID, a.buyoutAmount)
        end
    end
    for id in pairs(mine) do Under(id) end
end

local function ReadOwnedClassic()
    if not (GetNumAuctionItems and GetAuctionItemInfo) then return end
    mine = {}
    for i = 1, GetNumAuctionItems("owner") or 0 do
        local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, sold, id = GetAuctionItemInfo("owner", i)
        if id and buyout and buyout > 0 and sold ~= 1 then Mine(id, buyout / math.max(1, count or 1)) end
    end
    for id in pairs(mine) do Under(id) end
end

local function Note(id, unit)
    id, unit = tonumber(id), tonumber(unit)
    if not (id and unit and unit > 0) then return end
    DB.ah.prices = DB.ah.prices or {}
    local old = DB.ah.prices[id]
    -- même scan (moins de 2 min) : on garde le plus bas ; sinon le nouveau prix remplace l'ancien
    if old and Now() - (old.t or 0) < 120 and old.p <= unit then return end
    DB.ah.prices[id] = { p = math.floor(unit + 0.5), t = Now() }
    Under(id)
end
CQ.AHNote = Note

local function Price(id)
    local e = DB and DB.ah and DB.ah.prices and DB.ah.prices[tonumber(id) or 0]
    if e then return e.p, e.t end
end
CQ.AHPrice = Price

------------------------------------------------------------------ lire les prix
local function ReadBrowse()
    local A = C_AuctionHouse
    if not (A and A.GetBrowseResults) then return end
    for _, r in ipairs(A.GetBrowseResults() or {}) do
        if type(r) == "table" and r.itemKey and CQ.Plain(r.minPrice) then Note(r.itemKey.itemID, r.minPrice) end
    end
end

local function ReadCommodity(id)
    local A = C_AuctionHouse
    if not (A and A.GetCommoditySearchResultInfo and id) then return end
    local r = A.GetCommoditySearchResultInfo(id, 1)
    if type(r) == "table" then Note(id, r.unitPrice) end
end

local function ReadItem(key)
    local A = C_AuctionHouse
    if not (A and A.GetItemSearchResultInfo and type(key) == "table") then return end
    local r = A.GetItemSearchResultInfo(key, 1)
    if type(r) == "table" and r.buyoutAmount then Note(key.itemID, r.buyoutAmount) end
end

local function ReadClassic()
    if not (GetNumAuctionItems and GetAuctionItemInfo) then return end
    local n = GetNumAuctionItems("list") or 0
    for i = 1, n do
        local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, id = GetAuctionItemInfo("list", i)
        if id and buyout and buyout > 0 then Note(id, buyout / math.max(1, count or 1)) end
    end
end

for _, e in ipairs({ "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" }) do
    On(e, function() if Enabled() then safe("hôtel des ventes", ReadBrowse) end end)
end
On("COMMODITY_SEARCH_RESULTS_UPDATED", function(id) if Enabled() then safe("hôtel des ventes", ReadCommodity, id) end end)
On("ITEM_SEARCH_RESULTS_UPDATED", function(key) if Enabled() then safe("hôtel des ventes", ReadItem, key) end end)
On("AUCTION_ITEM_LIST_UPDATE", function() if Enabled() then safe("hôtel des ventes", ReadClassic) end end)

On("OWNED_AUCTIONS_UPDATED", function() if Enabled() then safe("mes enchères", ReadOwned) end end)
On("AUCTION_OWNED_LIST_UPDATE", function() if Enabled() then safe("mes enchères", ReadOwnedClassic) end end)

------------------------------------------------------------------ ouvert / fermé
CQ.ahOpen = false
On("AUCTION_HOUSE_SHOW", function()
    CQ.ahOpen = true
    if not Enabled() then return end
    -- il manque des composants : la liste de courses s'ouvre à côté
    if CQ.ShopMissing and CQ.ShopMissing() > 0 and CQ.ShopOpen then CQ.ShopOpen() end
    if CQ.ShopRender then CQ.ShopRender() end
end)
On("AUCTION_HOUSE_CLOSED", function()
    CQ.ahOpen = false
    if CQ.ShopRender then CQ.ShopRender() end
end)

------------------------------------------------------------------ chercher un objet
-- Un clic du joueur sur un bouton : le jeu laisse lancer la recherche.
CQ.AHSearch = function(id, name)
    name = name or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id))
    if not name then return false end
    local ok = false
    local ah = AuctionHouseFrame
    if ah and ah.IsShown and ah:IsShown() and ah.SearchBar then
        ok = pcall(function()
            if ah.SetDisplayMode and AuctionHouseFrameDisplayMode then ah:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy) end
            ah.SearchBar.SearchBox:SetText(name)
            ah.SearchBar:StartSearch()
        end)
    elseif AuctionFrame and AuctionFrame.IsShown and AuctionFrame:IsShown() and BrowseName then
        ok = pcall(function()
            if AuctionFrameTab1 and AuctionFrameTab_OnClick then AuctionFrameTab_OnClick(AuctionFrameTab1) end
            BrowseName:SetText(name)
            AuctionFrameBrowse_Search()
        end)
    end
    if not ok then Print(T("Ouvre d'abord l'hôtel des ventes.", "Open the auction house first.")) end
    return ok
end

------------------------------------------------------------------ « un acheteur a été trouvé »
-- demandé le 22/12 (« trop d'information tue l'information, je n'ai pas eu le temps de lire la vente » ;
-- pas d'historique, juste ne plus rater le message) : le message du jeu reste affiché en haut de l'écran,
-- avec un petit son, jusqu'à un clic dessus. Plusieurs ventes : les unes sous les autres (6 au plus).
local soldPattern, soldFrom
local function SoldPattern()
    local f = type(ERR_AUCTION_SOLD_S) == "string" and ERR_AUCTION_SOLD_S or "A buyer has been found for your auction of %s."
    if soldPattern ~= nil and soldFrom == f then return soldPattern end
    soldFrom = f
    f = f:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%d%%%$s", "(.+)"):gsub("%%s", "(.+)")
    soldPattern = "^" .. f .. "$"
    return soldPattern
end

local notice = CreateFrame("Button", "ChillQuestSoldNotice", UIParent)
-- vu en jeu le 22/12 (« manque de lisibilité ») : un titre, puis seulement l'heure et l'objet, en gros ;
-- la croix de fermeture a sa place à droite, l'aide en bas à gauche
notice:SetSize(360, 70)
notice:SetPoint("TOP", 0, -150)
notice:SetFrameStrata("HIGH")
notice:RegisterForClicks("LeftButtonUp")
notice.bg = notice:CreateTexture(nil, "BACKGROUND")
notice.bg:SetAllPoints()
notice.bg:SetColorTexture(0.02, 0.02, 0.03, 0.94)
if CQ.Skin then CQ.Skin(notice, true, true) end
notice.icon = notice:CreateTexture(nil, "ARTWORK")
notice.icon:SetSize(34, 34)
notice.icon:SetPoint("TOPLEFT", 10, -10)
notice.icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
notice.title = notice:CreateFontString(nil, "OVERLAY")
notice.title:SetFont(STANDARD_TEXT_FONT, 16, "OUTLINE")
notice.title:SetTextColor(1, 0.82, 0)
notice.title:SetPoint("TOPLEFT", notice.icon, "TOPRIGHT", 10, -1)
notice.title:SetPoint("RIGHT", -34, 0)
notice.title:SetJustifyH("LEFT")
notice.text = notice:CreateFontString(nil, "OVERLAY")
notice.text:SetFont(STANDARD_TEXT_FONT, 15, "OUTLINE")
notice.text:SetPoint("TOPLEFT", notice.title, "BOTTOMLEFT", 0, -6)
notice.text:SetPoint("RIGHT", -34, 0)
notice.text:SetJustifyH("LEFT")
notice.text:SetSpacing(3)
notice.hint = notice:CreateFontString(nil, "OVERLAY")
notice.hint:SetFont(STANDARD_TEXT_FONT, 10, "")
notice.hint:SetTextColor(0.55, 0.55, 0.55)
notice.hint:SetPoint("BOTTOMLEFT", 10, 7)
notice:Hide()
local lines = {}
notice:SetScript("OnClick", function(self) lines = {} self:Hide() end)
notice:SetScript("OnHide", function() lines = {} end)
if CQ.Movable then CQ.Movable(notice, "soldNotice", true) end

local lastMsg, lastAt = nil, -10
local function ShowSold(msg)
    if type(msg) ~= "string" then return end
    local what = msg:match(SoldPattern())
    if not what then return end
    local name = what:match("%[(.-)%]") or what
    if name == lastMsg and GetTime() - lastAt < 2 then return end       -- le même, reçu par deux chemins
    lastMsg, lastAt = name, GetTime()
    table.insert(lines, (date and ("|cffaaaaaa" .. date("%H:%M") .. "|r   ") or "") .. "|cff66ff66" .. name .. "|r")
    while #lines > 6 do table.remove(lines, 1) end
    notice.title:SetText(#lines > 1 and string.format(T("%d ventes à l'hôtel des ventes !", "%d auction house sales!"), #lines)
        or T("Vendu à l'hôtel des ventes !", "Sold at the auction house!"))
    notice.text:SetText(table.concat(lines, "\n"))
    notice.hint:SetText(T("Clic : fermer   ·   Ancre au coin : déplacer", "Click: close   ·   Corner anchor: move"))
    notice:SetHeight(math.max(76, 10 + 22 + 6 + (notice.text:GetStringHeight() or 18) + 26))
    notice:Show()
    if PlaySound and SOUNDKIT and SOUNDKIT.AUCTION_WINDOW_CLOSE then pcall(PlaySound, SOUNDKIT.AUCTION_WINDOW_CLOSE) end
end
CQ.AHSold = ShowSold
-- ton idée du 22/12 : « quand une vente est affichée en fenêtre, supprimer l'annonce textuelle ». La ligne
-- « Un acheteur a été trouvé... » n'est plus écrite dans le tchat : elle part dans la fenêtre (Chat.lua
-- appelle ceci juste avant d'écrire une ligne ; vrai = ne pas l'écrire).
CQ.AHSoldSwallow = function(msg)
    if type(msg) ~= "string" or not CQ.Plain(msg) then return false end
    local core = SoldPattern():gsub("^%^", ""):gsub("%$$", "")
    local ok, found = pcall(string.find, msg, core)
    if not (ok and found) then return false end
    local clean = msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local okM, m = pcall(string.match, clean, core)
    if okM and m then pcall(ShowSold, string.format(type(ERR_AUCTION_SOLD_S) == "string" and ERR_AUCTION_SOLD_S or "A buyer has been found for your auction of %s.", m)) end
    return true
end
-- vu en jeu le 22/12 : le message était dans le tchat mais rien ne s'affichait. Le jeu ne l'envoie pas
-- toujours en message système : l'hôtel des ventes moderne l'annonce par ses propres événements, puis
-- l'écrit lui-même dans le tchat. On écoute donc partout (message système, ces événements, et l'écriture
-- d'un message système dans le tchat).
On("CHAT_MSG_SYSTEM", function(msg) safe("ventes", ShowSold, msg) end)
local function FromNotification(kind, text)
    local SOLD = Enum and Enum.AuctionHouseNotification and Enum.AuctionHouseNotification.AuctionSold
    if type(text) ~= "string" then return end
    if SOLD ~= nil and kind == SOLD then
        local f = type(ERR_AUCTION_SOLD_S) == "string" and ERR_AUCTION_SOLD_S or "A buyer has been found for your auction of %s."
        local ok, msg = pcall(string.format, f, text)
        if ok then ShowSold(msg) end
    end
end
On("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", function(kind, text) safe("ventes", FromNotification, kind, text) end)
On("AUCTION_HOUSE_SHOW_NOTIFICATION", function(kind, text) safe("ventes", FromNotification, kind, text) end)
if hooksecurefunc then
    if type(ChatFrame_DisplaySystemMessageInPrimary) == "function" then
        hooksecurefunc("ChatFrame_DisplaySystemMessageInPrimary", function(msg) safe("ventes", ShowSold, msg) end)
    end
    if type(ChatFrameUtil) == "table" and type(ChatFrameUtil.DisplaySystemMessageInPrimary) == "function" then
        hooksecurefunc(ChatFrameUtil, "DisplaySystemMessageInPrimary", function(msg) safe("ventes", ShowSold, msg) end)
    end
end

------------------------------------------------------------------ infobulle
local function Ago(t)
    local d = Now() - (t or 0)
    if d < 3600 then return T("à l'instant", "just now") end
    if d < 86400 then return string.format(T("il y a %d h", "%d h ago"), math.floor(d / 3600)) end
    return string.format(T("il y a %d j", "%d d ago"), math.floor(d / 86400))
end
CQ.AHAgo = Ago

local function AddPrice(tip, data)
    if not Enabled() or CQ.AddOnLoaded("Auctionator") then return end
    local id = type(data) == "table" and data.id
    if not id and tip.GetItem then
        local ok, _, link = pcall(tip.GetItem, tip)
        id = ok and link and tonumber(link:match("item:(%d+)"))
    end
    local p, t = Price(id)
    if not p then return end
    tip:AddDoubleLine(T("Hôtel des ventes", "Auction house"),
        CQ.Money(p) .. "  |cff999999(" .. Ago(t) .. ")|r", 1, 0.82, 0, 1, 1, 1)
    tip:Show()
end

if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
        if tip == GameTooltip or tip == ItemRefTooltip then safe("prix HV", AddPrice, tip, data) end
    end)
end

-- ChillQuest - ma liste de souhaits (idée du 23/12, inspirée d'AtlasLoot : rien n'y est recopié).
--   * la fenêtre (roue dentée, page des objets) : ouverte, Maj + clic sur un objet (sacs, tchat, butin,
--     hôtel des ventes...) l'ajoute ; clic droit sur une ligne : la retirer ;
--   * ChillQuest te prévient (message, son, texte au milieu de l'écran) quand un objet souhaité est dans le
--     butin, dans les récompenses d'une quête ou chez un marchand ;
--   * l'infobulle d'un objet souhaité le dit ; quand il arrive dans tes sacs, il quitte la liste tout seul.
local ADDON, CQ = ...
local T, safe, On, Print = CQ.T, CQ.safe, CQ.On, CQ.Print
local DB
CQ.UseDB(function(db) DB = db end)

local MAX_ROWS = 12
local function List() DB.wish = DB.wish or {} return DB.wish end
local function IdOf(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil end

------------------------------------------------------------------ prévenir
local told = {}                        -- [id .. où] = moment : une seule alerte par minute
local function Notify(link, where)
    local id = IdOf(link)
    if not (id and DB and List()[id]) then return end
    local key = id .. where
    if told[key] and GetTime() - told[key] < 60 then return end
    told[key] = GetTime()
    local msg = string.format(T("Objet souhaité %s : %s !", "Wished item %s: %s!"), where, link)
    Print(msg)
    if UIErrorsFrame and UIErrorsFrame.AddMessage then pcall(UIErrorsFrame.AddMessage, UIErrorsFrame, msg, 1, 0.82, 0) end
    if DB and DB.sound ~= false and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING) end
end
CQ.WishNotify = Notify

On("LOOT_OPENED", function()
    if not (DB and next(List())) then return end
    for i = 1, (GetNumLootItems and GetNumLootItems() or 0) do
        safe("souhaits", Notify, GetLootSlotLink and GetLootSlotLink(i), T("dans le butin", "in the loot"))
    end
end)
local function QuestRewards()
    if not (DB and next(List())) then return end
    for _, kind in ipairs({ "choice", "reward" }) do
        local n = kind == "choice" and (GetNumQuestChoices and GetNumQuestChoices() or 0) or (GetNumQuestRewards and GetNumQuestRewards() or 0)
        for i = 1, n do safe("souhaits", Notify, GetQuestItemLink and GetQuestItemLink(kind, i), T("en récompense de quête", "as a quest reward")) end
    end
end
On("QUEST_DETAIL", QuestRewards)
On("QUEST_COMPLETE", QuestRewards)
On("MERCHANT_SHOW", function()
    if not (DB and next(List())) then return end
    for i = 1, (GetMerchantNumItems and GetMerchantNumItems() or 0) do
        safe("souhaits", Notify, GetMerchantItemLink and GetMerchantItemLink(i), T("chez ce marchand", "at this merchant"))
    end
end)

------------------------------------------------------------------ obtenu : il quitte la liste
local function Count(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    local ok, n = pcall(f, id, true)
    return ok and tonumber(n) or 0
end
local Refresh
local function CheckBags()
    if not DB then return end
    for id, link in pairs(List()) do
        if Count(id) > 0 then
            List()[id] = nil
            Print(string.format(T("Tu as obtenu %s : retiré de ta liste de souhaits.", "You got %s: removed from your wishlist."), link))
        end
    end
    if Refresh then Refresh() end
end
On("BAG_UPDATE_DELAYED", function() safe("souhaits", CheckBags) end)

------------------------------------------------------------------ l'infobulle
if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
        if not (DB and data and data.id and DB.wish and DB.wish[data.id]) then return end
        pcall(tip.AddLine, tip, T("★ Dans ta liste de souhaits", "★ In your wishlist"), 1, 0.82, 0)
    end)
end

------------------------------------------------------------------ la fenêtre
local win = CreateFrame("Frame", "ChillQuestWish", UIParent)
win:SetSize(300, 70)
win:SetPoint("CENTER", 0, 60)
win:SetFrameStrata("DIALOG")
win:Hide()
win.bg = win:CreateTexture(nil, "BACKGROUND")
win.bg:SetAllPoints()
win.bg:SetColorTexture(0.02, 0.02, 0.03, 0.92)
if CQ.Skin then CQ.Skin(win, true) end
if CQ.Movable then CQ.Movable(win, "wish", true) end
table.insert(UISpecialFrames, "ChillQuestWish")
win.title = win:CreateFontString(nil, "OVERLAY")
win.title:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
win.title:SetPoint("TOPLEFT", 10, -8)
win.title:SetTextColor(1, 0.82, 0)
win.help = win:CreateFontString(nil, "OVERLAY")
win.help:SetFont(STANDARD_TEXT_FONT, 10, "")
win.help:SetTextColor(0.65, 0.65, 0.65)
win.help:SetPoint("TOPLEFT", 10, -26)
win.help:SetPoint("RIGHT", -10, 0)
win.help:SetJustifyH("LEFT")
win.rows = {}
for i = 1, MAX_ROWS do
    local b = CreateFrame("Button", nil, win)
    b:SetHeight(18)
    b:SetPoint("TOPLEFT", 10, -46 - (i - 1) * 19)
    b:SetPoint("RIGHT", -10, 0)
    b:RegisterForClicks("RightButtonUp")
    b.txt = b:CreateFontString(nil, "OVERLAY")
    b.txt:SetFont(STANDARD_TEXT_FONT, 12, "")
    b.txt:SetPoint("LEFT")
    b.txt:SetPoint("RIGHT")
    b.txt:SetJustifyH("LEFT")
    b:SetScript("OnClick", function(self)
        if self.id then List()[self.id] = nil Refresh() end
    end)
    b:SetScript("OnEnter", function(self)
        if not self.link then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
        GameTooltip:AddLine(T("Clic droit : retirer de la liste", "Right-click: remove from the list"), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    win.rows[i] = b
end

Refresh = function()
    if not (DB and win:IsShown()) then return end
    win.title:SetText(T("Ma liste de souhaits", "My wishlist"))
    win.help:SetText(T("Maj + clic sur un objet (sacs, tchat, butin...) pour l'ajouter. ChillQuest te prévient quand il le voit.",
        "Shift + click an item (bags, chat, loot...) to add it. ChillQuest tells you when it sees it."))
    local ids = {}
    for id in pairs(List()) do ids[#ids + 1] = id end
    table.sort(ids)
    for i, b in ipairs(win.rows) do
        local id = ids[i]
        b.id, b.link = id, id and List()[id]
        b.txt:SetText(b.link or "")
        b:SetShown(id ~= nil)
    end
    local n = math.min(#ids, MAX_ROWS)
    if #ids == 0 then
        win.rows[1].txt:SetText("|cff999999" .. T("(vide)", "(empty)") .. "|r") win.rows[1]:Show() n = 1
    end
    win:SetHeight(46 + n * 19 + 10)
end
CQ.WishRefresh = function() safe("souhaits", Refresh) end

local function Add(link)
    local id = IdOf(link)
    if not (id and DB) then return end
    if List()[id] then return end
    local n = 0 for _ in pairs(List()) do n = n + 1 end
    if n >= MAX_ROWS then Print(T("Ta liste de souhaits est pleine (12 objets).", "Your wishlist is full (12 items).")) return end
    List()[id] = link
    Print(string.format(T("Ajouté à ta liste de souhaits : %s", "Added to your wishlist: %s"), link))
    Refresh()
end
CQ.WishAdd = Add

-- Maj + clic sur un objet pendant que la fenêtre est ouverte : il est ajouté
local function OnInsert(link)
    if win:IsShown() and type(link) == "string" and link:find("|Hitem:", 1, true) then safe("souhaits", Add, link) end
end
if hooksecurefunc then
    if type(ChatEdit_InsertLink) == "function" then hooksecurefunc("ChatEdit_InsertLink", OnInsert) end
    if type(ChatFrameUtil) == "table" and type(ChatFrameUtil.InsertLink) == "function" then hooksecurefunc(ChatFrameUtil, "InsertLink", OnInsert) end
end

win:SetScript("OnShow", function() safe("souhaits", Refresh) end)
CQ.WishToggle = function() win:SetShown(not win:IsShown()) end

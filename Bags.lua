-- ChillQuest - tous les sacs dans une seule fenêtre : une recherche, un bouton « Trier », les places libres
-- et l'argent. Idée reprise de Baganator (plusmouse), écrite pour ChillQuest en plus simple : rangement
-- par groupes (ou sac par sac), infos sur les cases (couleur, niveau d'objet, flèche « mieux que porté »),
-- la banque dans le même style chez le banquier ; pas d'inventaire des autres personnages.
--
-- Comment ça marche :
--   * les cases sont les boutons d'objets du jeu (modèle ContainerFrameItemButtonTemplate) : clic droit pour
--     utiliser, glisser-déposer, Maj + clic pour un lien... tout marche comme dans les sacs du jeu ;
--     chaque sac a son petit cadre parent qui porte son numéro (le bouton y lit le sac, et son propre
--     numéro de case) ;
--   * les sacs du jeu restent ouverts ou fermés comme d'habitude (touche B, boutons des sacs, marchand,
--     boîte aux lettres...), mais ils sont rangés dans un cadre caché : notre fenêtre suit simplement leur
--     état (ouverte quand un de leurs sacs est ouvert) ;
--   * les cases ne sont créées ni déplacées en combat : un sac changé en combat est remis en ordre à la
--     sortie du combat.
-- Si Baganator est encore chargé, ce module reste en veille (pas deux fenêtres de sacs).
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, SetL, Print, safe, On, Tip, TipHide = CQ.T, CQ.SetL, CQ.Print, CQ.safe, CQ.On, CQ.Tip, CQ.TipHide
local DB
CQ.UseDB(function(db) DB = db end)

local SIZE, GAP, PAD, TOP, BOTTOM = 37, 4, 10, 86, 40
-- la banque : une ligne d'emplacements de sacs, puis la recherche (la même que celle des sacs, 21/12)
local function BankTabs() return Enum ~= nil and Enum.BagIndex ~= nil and Enum.BagIndex.CharacterBankTab_1 ~= nil end
local BANK_TOP = 86
-- sacs 0 (le sac à dos) à 4, puis le sac de composants d'artisanat (5) si le jeu en a un
local LAST = (NUM_BAG_SLOTS or 4) + (NUM_REAGENTBAG_SLOTS or 0)
local REAGENT_BAG = (NUM_REAGENTBAG_SLOTS or 0) > 0 and (NUM_BAG_SLOTS or 4) + 1 or nil
local Box = C_Container or {}

local function Busy() return InCombatLockdown and InCombatLockdown() end
local function Active() return DB ~= nil and DB.bags.on and not CQ.AddOnLoaded("Baganator") end

local function NumSlots(bag) return (Box.GetContainerNumSlots and Box.GetContainerNumSlots(bag)) or 0 end
local function SlotInfo(bag, slot) return Box.GetContainerItemInfo and Box.GetContainerItemInfo(bag, slot) end

-- méthode du bouton du jeu si elle existe, sinon la fonction globale du même nom (anciennes versions)
local function Call(b, name, ...)
    local m = b[name]
    if type(m) == "function" then return m(b, ...) end
    local g = _G[name]
    if type(g) == "function" then return g(b, ...) end
end

local Money = CQ.Money

------------------------------------------------------------------ la fenêtre
local win = CreateFrame("Frame", "ChillQuestBags", UIParent)
win:SetFrameStrata("HIGH")       -- au-dessus de l'horloge et des barres (vu le 27/12)
win:SetToplevel(true)
win:SetClampedToScreen(true)
win:SetMovable(true)
win:EnableMouse(true)
win:RegisterForDrag("LeftButton")
win.bg = win:CreateTexture(nil, "BACKGROUND")
win.bg:SetAllPoints()
win.bg:SetColorTexture(0.05, 0.05, 0.07, 0.92)
win:Hide()
table.insert(UISpecialFrames, "ChillQuestBags")          -- Échap ferme la fenêtre
CQ.Skin(win, true)                                       -- habillage du jeu, bouton de fermeture du jeu
win.under = win:CreateTexture(nil, "BACKGROUND", nil, -8)
win.under:SetPoint("TOPLEFT", 4, -4)
win.under:SetPoint("BOTTOMRIGHT", -4, 4)
win.under:SetColorTexture(0.04, 0.04, 0.05, 0.98)

win:SetScript("OnDragStart", function(self) if not Busy() then self:StartMoving() end end)
win:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if DB then CQ.SavePos(self, DB.bags) end
end)

win.title = win:CreateFontString(nil, "OVERLAY")
win.title:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
win.title:SetTextColor(1, 0.82, 0)
win.title:SetPoint("TOPLEFT", PAD, -9)
SetL(win.title, "Sacs", "Bags")
win.elsewhere = win:CreateFontString(nil, "OVERLAY")
win.elsewhere:SetFont(STANDARD_TEXT_FONT, 11, "")
win.elsewhere:SetPoint("LEFT", win.title, "RIGHT", 10, 0)
win.elsewhere:SetTextColor(0.4, 1, 0.4)

local sortBtn = CQ.MakeButton(win, "Trier", "Sort", 60, 0.23, 0.44, 0.83)
sortBtn:SetPoint("RIGHT", win.closeX, "LEFT", -2, 0)
sortBtn:SetScript("OnEnter", function(self)
    Tip(self, T("Trier les sacs", "Sort the bags"), 1, 0.82, 0)
    GameTooltip:AddLine(T("Le tri du jeu : range et regroupe tes objets.", "The game's sort: tidies and stacks your items."), 1, 1, 1)
    GameTooltip:Show()
end)
sortBtn:SetScript("OnLeave", TipHide)

-- zone de recherche (le texte tapé assombrit les objets qui ne correspondent pas)
local searchBox = CreateFrame("EditBox", "ChillQuestBagsSearch", win, "InputBoxTemplate")
searchBox:SetHeight(20)
searchBox:SetPoint("TOPLEFT", PAD + 6, -32)
searchBox:SetPoint("TOPRIGHT", -PAD, -32)
searchBox:SetAutoFocus(false)
searchBox.hint = searchBox:CreateFontString(nil, "OVERLAY")
searchBox.hint:SetFont(STANDARD_TEXT_FONT, 11, "")
searchBox.hint:SetTextColor(0.55, 0.55, 0.55)
searchBox.hint:SetPoint("LEFT", 2, 0)
SetL(searchBox.hint, "Rechercher...", "Search...")
searchBox:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

-- la recherche regarde aussi la banque (du personnage et de compte) retenue à la dernière visite :
-- « + banque 3 · compte 2 » à côté du titre (21/12). Chez le banquier, on la voit : pas besoin.
local bankOpenNow = false
CQ.UpdateElsewhere = function()
    local t = searchBox:GetText() or ""
    if t == "" or bankOpenNow or not CQ.RememberedFind then win.elsewhere:SetText("") return end
    local bank, acc = CQ.RememberedFind(t)
    local parts = {}
    if bank > 0 then parts[#parts + 1] = string.format(T("banque %d", "bank %d"), bank) end
    if acc > 0 then parts[#parts + 1] = string.format(T("compte %d", "warband %d"), acc) end
    win.elsewhere:SetText(#parts > 0 and ("+ " .. table.concat(parts, " · ")) or "")
end
local function SetBankOpenNow(v) bankOpenNow = v end

------------------------------------------------------------------ apparence des cases
local HEAD = 16                     -- hauteur d'un titre de groupe
-- couleur d'une qualité d'objet (gris, blanc, vert, bleu, violet, orange)
local function QualityColor(q)
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c and c.r then return c.r, c.g, c.b end
    local f = { [0] = { 0.62, 0.62, 0.62 }, { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 }, { 0.64, 0.21, 0.93 }, { 1, 0.5, 0 } }
    local t = f[q] or f[1]
    return t[1], t[2], t[3]
end

------------------------------------------------------------------ rangement par groupes
-- ordre des groupes dans la fenêtre : { clé, nom français, nom anglais } ; « Places libres » toujours à la fin
local GROUPS = {
    { "new", "Nouveaux", "New" },
    { "sell", "Marqués « à vendre »", "Marked to sell" },
    { "quest", "Quêtes", "Quests" },
    { "start", "Lancent une quête", "Start a quest" },
    { "old", "Quête déjà faite (à jeter)", "Quest already done (to drop)" },
    { "gear", "Équipement", "Equipment" },
    { "use", "Consommables", "Consumables" },
    { "trade", "Métiers", "Trade goods" },
    { "misc", "Divers", "Miscellaneous" },
    { "junk", "Gris (à vendre)", "Grey (to sell)" },
    { "special", "Sacs spéciaux (herbes, munitions...)", "Special bags (herbs, ammo...)" },
    { "empty", "Places libres", "Free slots" },
    { "reserved", "Places réservées (composants, munitions...)", "Reserved slots (reagents, ammo...)" },
}
-- sac qui ne prend que certains objets : sac de composants d'artisanat, carquois, sac d'âmes, d'herbes...
-- (le jeu donne sa « famille » : 0 = sac ordinaire)
local function SpecialBag(bag)
    if REAGENT_BAG and bag == REAGENT_BAG then return true end
    if bag == 0 or not Box.GetContainerNumFreeSlots then return false end
    local _, family = Box.GetContainerNumFreeSlots(bag)
    return type(family) == "number" and family ~= 0
end
-- titre des groupes « sacs spéciaux » et « places réservées » : le nom du sac (Bourse d'herbes...) et ce
-- qu'il accepte, plutôt qu'un intitulé général
local FAMILY_TEXT = {
    [1] = { "flèches seulement", "arrows only" }, [2] = { "balles seulement", "bullets only" },
    [4] = { "fragments d'âme seulement", "soul shards only" }, [8] = { "cuir seulement", "leather only" },
    [32] = { "herbes seulement", "herbs only" }, [64] = { "enchantement seulement", "enchanting only" },
    [128] = { "ingénierie seulement", "engineering only" }, [1024] = { "minerais seulement", "ore only" },
}
local function SpecialTitle(group, items)
    local names, seen, only = {}, {}, nil
    for _, it in ipairs(items) do
        local bag = it.b and it.b.GetParent and it.b:GetParent() and it.b:GetParent():GetID()
        if bag and not seen[bag] then
            seen[bag] = true
            local name = Box.GetBagName and Box.GetBagName(bag)
            names[#names + 1] = (type(name) == "string" and name ~= "") and name or string.format(T("Sac %d", "Bag %d"), bag)
            local _, family
            if Box.GetContainerNumFreeSlots then _, family = Box.GetContainerNumFreeSlots(bag) end   -- (corrigé le 24/12 : « a and f() » ne gardait que le 1er résultat)
            local f = FAMILY_TEXT[family]
            only = (only == nil) and (f and T(f[1], f[2]) or false) or (only == (f and T(f[1], f[2])) and only or false)
        end
    end
    local bags = table.concat(names, ", ")
    if group == "special" then return bags end
    if only then return string.format(T("%s : places libres (%s)", "%s: free slots (%s)"), bags, only) end
    return string.format(T("%s : places libres (objets acceptés par le sac)", "%s: free slots (items the bag accepts)"), bags)
end
-- tes groupes passent juste après « Nouveaux » et « à vendre »
local function Groups()
    local own = DB.bags.own
    if not own or #own == 0 then return GROUPS end
    local list = { GROUPS[1], GROUPS[2] }
    for _, o in ipairs(own) do list[#list + 1] = { o.id, o.name, o.name } end
    for i = 3, #GROUPS do list[#list + 1] = GROUPS[i] end
    return list
end
-- classes d'objets du jeu : 0 consommable, 2 arme, 4 armure, 5 composant, 6 projectile, 7 artisanat,
-- 9 recette, 11 carquois, 12 quête
local ItemGroup
-- objets réclamés ou utilisés par une quête du journal, même si le jeu les dit « consommables » (vu le 01/01) :
-- par le nom écrit dans un objectif, ou par Questie (objet remis, exigé ou demandé). Relu après un changement
-- du journal, et seulement quand les sacs en ont besoin.
local wanted
local function Wanted()
    if wanted then return wanted end
    wanted = { ids = {}, names = {} }
    local Q
    if QuestieLoader and QuestieLoader.ImportModule then
        local ok, m = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieDB")
        if ok and type(m) == "table" then Q = m.QueryQuestSingle end
    end
    local function Ask(quest, field)
        if not Q then return nil end
        local ok, v = pcall(Q, quest, field)
        if ok then return v end
    end
    for _, e in ipairs(CQ.questLog or {}) do
        local ok, goals = pcall(function() return C_QuestLog.GetQuestObjectives(e.id) end)
        for _, o in ipairs(ok and type(goals) == "table" and goals or {}) do
            if type(o.text) == "string" and CQ.Plain(o.text) then
                -- « Objet : 2/5 » ou « 2/5 Objet » : le nom seul
                local name = o.text:gsub("%s*:?%s*%d+%s*/%s*%d+%s*", ""):match("^%s*(.-)%s*$")
                if name ~= "" then wanted.names[name] = true end
            end
        end
        local source = Ask(e.id, "sourceItemId")
        if type(source) == "number" and source > 0 then wanted.ids[source] = true end
        local needed = Ask(e.id, "requiredSourceItems")
        for _, n in ipairs(type(needed) == "table" and needed or {}) do wanted.ids[n] = true end
        local objectives = Ask(e.id, "objectives")
        for _, n in ipairs(type(objectives) == "table" and type(objectives[3]) == "table" and objectives[3] or {}) do
            if type(n) == "table" and n[1] then wanted.ids[n[1]] = true end
        end
    end
    return wanted
end
CQ.BagsForgetQuests = function() wanted = nil end

local function ForQuest(id)
    if not id then return false end
    -- le jeu marque certains objets « Objet de quête » dans leur infobulle (lien de type 4)
    if C_Item and C_Item.GetItemInfo and select(14, C_Item.GetItemInfo(id)) == 4 then return true end
    if CQ.SpecialItem and CQ.SpecialItem(id) then return true end   -- unique et utilisable : un secret à garder
    local w = Wanted()
    if w.ids[id] then return true end
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    return name ~= nil and w.names[name] == true
end

local function GroupOf(bag, slot, info)
    if not info then return SpecialBag(bag) and "reserved" or "empty" end
    if CQ.IsMarked and CQ.IsMarked(info.itemID) then return "sell" end        -- marqué à la pièce d'or
    -- ramassé depuis la dernière fermeture des sacs (le jeu le sait ; oublié à la fermeture)
    if DB and DB.bags.newGroup ~= false and bag >= 0 and bag <= LAST and C_NewItems and C_NewItems.IsNewItem then
        local ok, new = pcall(C_NewItems.IsNewItem, bag, slot)
        if ok and new == true then return "new" end
    end
    local mine = DB and DB.bags.custom and info.itemID and DB.bags.custom[info.itemID]   -- rangé à la main
    if mine then return mine end
    if DB and DB.bags.special and SpecialBag(bag) then return "special" end   -- option « sacs spéciaux à part »
    return ItemGroup(bag, slot, info)
end
-- le groupe de l'objet lui-même, quel que soit le sac qui le porte
ItemGroup = function(bag, slot, info)
    if info.quality == 0 then
        -- un objet gris que le marchand ne reprend pas (prix 0) n'est pas « à vendre » : il va dans Divers
        local price = info.itemID and C_Item and C_Item.GetItemInfo and select(11, C_Item.GetItemInfo(info.itemID))
        if price ~= 0 then return "junk" end
        return "misc"
    end
    local q = Box.GetContainerItemQuestInfo and Box.GetContainerItemQuestInfo(bag, slot)
    local classID = info.itemID and C_Item and C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(info.itemID))
    -- objet qui lance une quête (27/12) : à part, pour ne pas l'oublier ; quête déjà faite : bon à jeter
    if type(q) == "table" and q.questID and not q.isActive then
        local log = C_QuestLog or {}
        if log.IsQuestFlaggedCompleted and log.IsQuestFlaggedCompleted(q.questID) then return "old" end
        if not (log.IsOnQuest and log.IsOnQuest(q.questID)) then return "start" end
    end
    if (type(q) == "table" and (q.isQuestItem or q.questID)) or classID == 12 or ForQuest(info.itemID) then return "quest" end
    if classID == 2 or classID == 4 then return "gear" end
    if classID == 0 or classID == 6 or classID == 11 then return "use" end
    if classID == 5 or classID == 7 or classID == 9 then return "trade" end
    return "misc"
end

------------------------------------------------------------------ ordre d'affichage
-- l'ordre des cases à l'écran (les objets ne bougent pas dans les sacs : seulement leur place dans la
-- fenêtre) ; « Trier » reste le tri du jeu, qui range vraiment les sacs
local ORDERS = {
    { "bag",     "Ordre des sacs", "Bag order" },
    { "name",    "Nom (A à Z)", "Name (A to Z)" },
    { "count",   "Quantité", "Quantity" },
    { "value",   "Valeur", "Value" },
    { "quality", "Qualité", "Quality" },
    { "ilvl",    "Niveau d'objet", "Item level" },
}
local function OrderName(key)
    for _, o in ipairs(ORDERS) do if o[1] == key then return T(o[2], o[3]) end end
    return T(ORDERS[1][2], ORDERS[1][3])
end

------------------------------------------------------------------ les cases
-- une « vue » = une fenêtre de cases (les sacs, la banque) : ses sacs, ses cases, ses titres de groupes
local pending = false               -- remise en ordre à faire à la sortie du combat
local search = ""

local function NewView(frame, bagList, hasHidden, top)
    local v = { win = frame, bagList = bagList, buttons = {}, parents = {}, headers = {}, hasHidden = hasHidden, top = top }
    v.area = CreateFrame("Frame", nil, frame)
    v.area:SetPoint("TOPLEFT", PAD, -top)
    frame.free = frame:CreateFontString(nil, "OVERLAY")
    frame.free:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    frame.free:SetPoint("BOTTOMLEFT", PAD, 10)
    -- barre des places prises : verte, jaune puis rouge quand les sacs se remplissent
    local bar = CreateFrame("StatusBar", nil, frame)
    bar:SetPoint("BOTTOMLEFT", PAD, 29)
    bar:SetPoint("BOTTOMRIGHT", -PAD, 29)
    bar:SetHeight(4)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetMinMaxValues(0, 1)
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints()
    bar.bg:SetColorTexture(0, 0, 0, 0.5)
    if CQ.StyleBar then CQ.StyleBar(bar) end      -- allure commune (24/12)
    frame.fillBar = bar
    return v
end

local function MainBags()
    local list = {}
    for bag = 0, LAST do list[#list + 1] = bag end
    return list
end
local main = NewView(win, MainBags, true, TOP)
local buttons = main.buttons        -- buttons[sac][case] (les sacs ; la banque a les siens)
win.money = win:CreateFontString(nil, "OVERLAY")
win.money:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
win.money:SetPoint("BOTTOMRIGHT", -PAD - 12, 10)
win.moneyHit = CreateFrame("Frame", "ChillQuestBagsGold", win)
win.moneyHit:SetAllPoints(win.money)
win.moneyHit:EnableMouse(true)
win.moneyHit:SetScript("OnEnter", function(self)
    if not CQ.AltsGoldTip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOPRIGHT")
    CQ.AltsGoldTip(GameTooltip)
    GameTooltip:Show()
end)
win.moneyHit:SetScript("OnLeave", function() GameTooltip:Hide() end)

local function BagParent(v, bag)
    local p = v.parents[bag]
    if not p then
        p = CreateFrame("Frame", nil, v.area)
        p:SetID(bag)
        p:SetAllPoints(v.area)
        v.parents[bag] = p
    end
    return p
end

-- clic droit par un bouton sécurisé du jeu (« utiliser l'objet sac case ») : une case créée par un addon
-- fait son clic au nom de l'addon, et pour certains objets (caisse à remplir...) le jeu refuse alors
-- l'utilisation (vu en jeu le 19/12 : UseContainerItem refusé). Un SEUL bouton sécurisé, à part (enfant
-- de l'écran, pas de la fenêtre : sinon elle ne pourrait plus s'ouvrir ni se fermer en combat), vient se
-- poser sur la case survolée, hors combat seulement. Il ne prend que le clic droit ; le clic gauche
-- (prendre, glisser, Maj + clic) et le survol passent à la case dessous. Il s'efface à l'entrée en
-- combat : le clic droit redevient celui de la case. Pas sur une case gardée (cadenas chez le marchand,
-- mode verrouiller) ni sur la grande case de la banque (n° de sac négatif, que le jeu ne comprend pas ici).
local use
do
    local ok, f = pcall(CreateFrame, "Button", "ChillQuestBagsUse", UIParent, "SecureActionButtonTemplate")
    if ok and f and f.SetPassThroughButtons then
        use = f
        use:SetFrameStrata("DIALOG")
        -- le jeu fait agir les boutons sécurisés à l'appui (réglage ActionButtonUseKeyDown) : on écoute
        -- l'appui et le relâchement, et on lui dit d'agir au relâchement, comme un clic droit normal
        -- (vu en jeu le 19/12 : avec le relâchement seul, le clic droit ne faisait rien)
        use:RegisterForClicks("RightButtonUp", "RightButtonDown")
        use:SetAttribute("useOnKeyDown", false)
        use:SetPassThroughButtons("LeftButton", "MiddleButton", "Button4", "Button5")
        use:SetAttribute("type2", "item")
        -- juste avant le clic (hors combat : le bouton n'existe pas en combat) : case vidée entre-temps =
        -- aucune action, sinon le jeu cherche un objet qui n'est plus là et affiche une erreur
        use:SetScript("PreClick", function(self)
            if Busy() then return end
            local bag, slot = tostring(self:GetAttribute("item") or ""):match("^(%-?%d+) (%d+)$")
            local has = bag and SlotInfo(tonumber(bag), tonumber(slot)) ~= nil
            self:SetAttribute("type2", has and "item" or nil)
        end)
        -- le survol arrive à ce bouton : on montre l'infobulle de la case dessous, comme si on la survolait
        use:SetScript("OnEnter", function(self)
            local b = self.owner
            local fn = b and b:GetScript("OnEnter")
            if fn then fn(b) end
        end)
        use:SetScript("OnLeave", function(self)
            local b = self.owner
            local fn = b and b:GetScript("OnLeave")
            if fn then fn(b) else GameTooltip:Hide() end
            if not Busy() then self:Hide() self.owner = nil end
        end)
        use:Hide()
    elseif ok and f then
        f:Hide()
    end
end

-- marchand, banque, courrier, échange, hôtel des ventes ouverts : le clic droit du jeu y vend, dépose,
-- joint... alors que le bouton « utiliser » équiperait (vu en jeu le 20/12 : clic droit sur des gants chez
-- le marchand = rien). Le bouton s'efface tant qu'une de ces fenêtres est ouverte.
local openWin = {}
for show, close in pairs({ MERCHANT_SHOW = "MERCHANT_CLOSED", BANKFRAME_OPENED = "BANKFRAME_CLOSED",
                           MAIL_SHOW = "MAIL_CLOSED", TRADE_SHOW = "TRADE_CLOSED",
                           AUCTION_HOUSE_SHOW = "AUCTION_HOUSE_CLOSED" }) do
    On(show, function()
        openWin[show] = true
        if use and use:IsShown() and not Busy() then use:Hide() use.owner = nil end
    end)
    On(close, function() openWin[show] = nil end)
end
-- vu en jeu le 22/12 : clic droit sur une caisse à remplir = « ChillQuest a été bloqué » (UseContainerItem
-- refusé) : le bouton « utiliser » ne s'était pas posé, ChillQuest croyant encore une de ces fenêtres
-- ouverte (fermeture jamais annoncée, juste après un échange). On regarde donc aussi la fenêtre elle-même :
-- si le jeu la connaît et qu'elle est fermée, elle ne compte plus.
local WIN_FRAMES = { MERCHANT_SHOW = { "MerchantFrame" }, BANKFRAME_OPENED = { "BankFrame", "ChillQuestBank" },
                     MAIL_SHOW = { "MailFrame" }, TRADE_SHOW = { "TradeFrame" },
                     AUCTION_HOUSE_SHOW = { "AuctionHouseFrame", "AuctionFrame" } }
local function GameUsesRightClick()
    for show in pairs(openWin) do
        local known, shown = false, false
        for _, name in ipairs(WIN_FRAMES[show] or {}) do
            local f = _G[name]
            if type(f) == "table" and f.IsShown then
                known = true
                if f:IsShown() then shown = true end
            end
        end
        if known and not shown then openWin[show] = nil else return true end
    end
    return false
end
CQ.GameUsesRightClick = GameUsesRightClick

CQ.PlaceUse = function(b)
    if not use or Busy() then return end
    if GameUsesRightClick() then use:Hide() use.owner = nil return end
    local bag, slot = b:GetParent():GetID(), b:GetID()
    if bag < 0 or not b.cqInfo or (b.cqGuard and b.cqGuard:IsShown()) then use:Hide() return end
    local l, bt, w, h = b:GetLeft(), b:GetBottom(), b:GetWidth(), b:GetHeight()
    if not (l and bt) then return end
    -- coordonnées à l'écran, sans s'accrocher à la case (elle resterait sinon liée au bouton sécurisé)
    local k = b:GetEffectiveScale() / UIParent:GetEffectiveScale()
    use:ClearAllPoints()
    use:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l * k, bt * k)
    use:SetSize(w * k, h * k)
    use:SetAttribute("item", bag .. " " .. slot)
    use.owner = b
    use:Show()
end
CQ.LeaveUse = function(b)
    -- la case « perd » la souris quand le bouton se pose dessus : on ne le cache pas pour autant
    if use and use.owner == b and not Busy() and not use:IsMouseOver() then use:Hide() use.owner = nil end
end
On("PLAYER_REGEN_DISABLED", function()       -- dernier moment où on peut encore le cacher
    if use then use:Hide() use.owner = nil end
end)
-- la fenêtre des sacs ou de la banque se ferme : le bouton s'en va avec (hors combat)
CQ.HideUse = function() if use and not Busy() then use:Hide() use.owner = nil end end

local function NewButton(v, bag, slot)
    local parent = BagParent(v, bag)
    local ok, b = pcall(CreateFrame, "ItemButton", nil, parent, "ContainerFrameItemButtonTemplate")
    if not ok or not b then b = CreateFrame("Button", nil, parent, "ContainerFrameItemButtonTemplate") end
    b:SetID(slot)
    b.cqBagSlot = true              -- case de sac ChillQuest (sac = n° du parent), pour Salvage.lua
    b:SetSize(SIZE, SIZE)
    if not b.icon then                       -- (hors du jeu : le modèle n'apporte pas d'icône)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
    end
    -- case vide : le fond de case des sacs du jeu
    b.cqEmpty = b:CreateTexture(nil, "BACKGROUND")
    b.cqEmpty:SetAllPoints()
    b.cqEmpty:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot")
    -- niveau d'objet (armes, armures) en haut à gauche, flèche verte si c'est mieux que ce que tu portes
    b.cqLevel = b:CreateFontString(nil, "OVERLAY")
    b.cqLevel:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    b.cqLevel:SetPoint("TOPLEFT", 2, -2)
    b.cqUp = b:CreateTexture(nil, "OVERLAY")
    b.cqUp:SetSize(14, 14)
    b.cqUp:SetPoint("TOPRIGHT", -1, -1)
    b.cqUp:SetTexture("Interface\\Buttons\\UI-MicroStream-Green")
    b.cqUp:SetTexCoord(0, 1, 1, 0)        -- (capture du 28/12) l'image pointe vers le bas : retournée
    b.cqUp:Hide()
    -- cadenas : objet verrouillé (jamais vendu par ChillQuest, ni d'un clic droit chez le marchand)
    -- petit badge net en bas à gauche (seul coin libre : niveau, flèche et quantité prennent les autres),
    -- sur un fond sombre pour qu'il se détache de n'importe quelle icône
    b.cqLockBg = b:CreateTexture(nil, "OVERLAY", nil, 6)
    b.cqLockBg:SetSize(16, 16)
    b.cqLockBg:SetPoint("BOTTOMLEFT", 1, 1)
    b.cqLockBg:SetColorTexture(0, 0, 0, 0.85)
    b.cqLockBg:Hide()
    b.cqLock = b:CreateTexture(nil, "OVERLAY", nil, 7)
    b.cqLock:SetSize(16, 16)
    b.cqLock:SetPoint("CENTER", b.cqLockBg, "CENTER", 0, 0)
    b.cqLock:SetTexture("Interface\\Buttons\\LockButton-Locked-Up")
    b.cqLock:SetTexCoord(0.22, 0.78, 0.22, 0.78)  -- l'image a beaucoup de vide autour : on ne garde que le cadenas
    b.cqLock:Hide()
    b.cqSell = b:CreateTexture(nil, "OVERLAY", nil, 7)        -- marqué « à vendre »
    b.cqSell:SetSize(15, 15)
    b.cqSell:SetPoint("TOPRIGHT", -1, -1)
    b.cqSell:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
    b.cqSell:Hide()
    -- garde : un cadre posé sur la case, qui prend le clic à sa place (mode « verrouiller », ou objet
    -- verrouillé chez le marchand) ; la case du jeu n'est jamais modifiée
    b.cqGuard = CreateFrame("Button", nil, b)
    b.cqGuard:SetAllPoints()
    b.cqGuard:SetFrameLevel(b:GetFrameLevel() + 5)
    b.cqGuard:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.cqGuard:SetScript("OnClick", function() CQ.GuardClick(b) end)
    b.cqGuard:SetScript("OnEnter", function(self) CQ.GuardTip(self, b) end)
    b.cqGuard:SetScript("OnLeave", TipHide)
    b.cqGuard:Hide()
    b:HookScript("OnEnter", function(self) CQ.PlaceUse(self) end)
    b:HookScript("OnLeave", function(self) CQ.LeaveUse(self) end)
    -- bordure de la couleur de l'objet (si le modèle du jeu n'en dessine pas)
    b.cqEdge = {}
    local sides = { { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }
    for i, pt in ipairs(sides) do
        local e = b:CreateTexture(nil, "OVERLAY")
        e:SetPoint(pt[1])
        e:SetPoint(pt[2])
        if i <= 2 then e:SetHeight(2) else e:SetWidth(2) end
        e:Hide()
        b.cqEdge[i] = e
    end
    return b
end

-- nom de l'objet d'une case, pour la recherche
local function ItemName(info)
    local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local name = info.itemID and fn and fn(info.itemID)
    if not name and info.hyperlink then name = info.hyperlink:match("%[(.-)%]") end
    return name or ""
end

local function Matches(info)
    if search == "" then return true end
    if not info then return false end
    local fold = CQ.Fold or function(s) return s end
    return fold(ItemName(info)):find(fold(search), 1, true) ~= nil
end

local function UpdateCooldown(b, bag, slot)
    if not (b.Cooldown and Box.GetContainerItemCooldown and CooldownFrame_Set) then return end
    local start, duration, enable = Box.GetContainerItemCooldown(bag, slot)
    CooldownFrame_Set(b.Cooldown, start, duration, enable)
end

-- objets verrouillés : par numéro d'objet (toutes les copies), gardés pour tous les personnages du compte
CQ.IsKept = function(itemID) return itemID ~= nil and DB ~= nil and DB.bags.locked ~= nil and DB.bags.locked[itemID] == true end
CQ.lockMode, CQ.sellMode, CQ.merchantOpen = false, false, false
-- objets marqués « à vendre » (27/12) : une pièce d'or sur la case, et le marchand les propose
CQ.IsMarked = function(itemID) return itemID ~= nil and DB ~= nil and DB.bags.sell ~= nil and DB.bags.sell[itemID] == true end
local RefreshAllLater                                   -- (plus bas)
CQ.GuardClick = function(b)
    local info = b.cqInfo
    if not (info and info.itemID) then return end
    if CQ.sellMode then
        DB.bags.sell = DB.bags.sell or {}
        DB.bags.sell[info.itemID] = (not DB.bags.sell[info.itemID]) or nil
        if DB.bags.sell[info.itemID] and DB.bags.locked then DB.bags.locked[info.itemID] = nil end
        if RefreshAllLater then RefreshAllLater() end
        if CQ.BagsRelayout then CQ.BagsRelayout() end            -- il change de section tout de suite
    elseif CQ.lockMode then
        DB.bags.locked = DB.bags.locked or {}
        DB.bags.locked[info.itemID] = (not DB.bags.locked[info.itemID]) or nil
        if DB.bags.locked[info.itemID] and DB.bags.sell then DB.bags.sell[info.itemID] = nil end
        Print(string.format(DB.bags.locked[info.itemID] and T("Verrouillé (jamais vendu) : %s", "Locked (never sold): %s")
            or T("Déverrouillé : %s", "Unlocked: %s"), info.hyperlink or "?"))
        if RefreshAllLater then RefreshAllLater() end
    else
        Print(string.format(T("%s est verrouillé : pas de vente. Cadenas en haut des sacs pour le déverrouiller.",
            "%s is locked: no selling. Padlock at the top of the bags to unlock it."), info.hyperlink or "?"))
    end
end
CQ.GuardTip = function(self, b)
    local info = b.cqInfo
    Tip(self, info and info.hyperlink or "?", 1, 0.82, 0)
    if CQ.sellMode then
        GameTooltip:AddLine(CQ.IsMarked(info and info.itemID) and T("Clic : ne plus vendre", "Click: don't sell")
            or T("Clic : marquer « à vendre »", "Click: mark to sell"), 1, 1, 1)
    elseif CQ.lockMode then
        GameTooltip:AddLine(CQ.IsKept(info and info.itemID) and T("Clic : déverrouiller", "Click: unlock")
            or T("Clic : verrouiller (jamais vendu)", "Click: lock (never sold)"), 1, 1, 1)
    else
        GameTooltip:AddLine(T("Verrouillé : ChillQuest ne le vend jamais.", "Locked: ChillQuest never sells it."), 1, 1, 1)
    end
    GameTooltip:Show()
end

local function UpdateButton(b)
    local bag, slot = b:GetParent():GetID(), b:GetID()
    local info = SlotInfo(bag, slot)
    b.cqInfo = info
    local tex = info and info.iconFileID
    if b.SetHasItem then b:SetHasItem(tex) end
    Call(b, "SetItemButtonTexture", tex)
    if not b.SetItemButtonTexture and not SetItemButtonTexture then b.icon:SetTexture(tex) end
    Call(b, "SetItemButtonQuality", info and info.quality, info and info.hyperlink)
    Call(b, "SetItemButtonCount", info and info.stackCount or 0)
    -- objet gris (à vendre) : en gris, comme un objet verrouillé
    Call(b, "SetItemButtonDesaturated", info and (info.isLocked or info.quality == 0))
    if b.UpdateJunkItem then b:UpdateJunkItem(info and info.quality, info and info.hasNoValue) end
    if b.UpdateQuestItem and Box.GetContainerItemQuestInfo then
        local q = Box.GetContainerItemQuestInfo(bag, slot) or {}
        b:UpdateQuestItem(q.isQuestItem, q.questID, q.isActive)
    end
    UpdateCooldown(b, bag, slot)
    -- lueur bleue « objet de la boutique » : le modèle la laisse allumée sur toutes les cases (vu en jeu
    -- sur Forever, même vides) ; on ne la garde que pour un vrai objet de la boutique
    if type(b.BattlepayItemTexture) == "table" and b.BattlepayItemTexture.SetShown then
        local shop = false
        if info and Box.IsBattlePayItem then
            local okShop, res = pcall(Box.IsBattlePayItem, bag, slot)
            shop = okShop and res == true
        end
        b.BattlepayItemTexture:SetShown(shop)
    end
    -- infos ajoutées par ChillQuest : fond de case vide, bordure de couleur, niveau d'objet, flèche verte
    b.cqEmpty:SetShown(not info)
    local q = info and info.quality
    local tplBorder = type(b.IconBorder) == "table" and b.IconBorder.IsShown and b.IconBorder:IsShown()
    local edge = q and q >= 2 and not tplBorder
    local r, g, bl = QualityColor(q or 1)
    for _, e in ipairs(b.cqEdge) do
        if edge then e:SetColorTexture(r, g, bl, 0.9) end
        e:SetShown(edge and true or false)
    end
    local lvl, up, usable
    if info and info.itemID and CQ.GearLevel then lvl, up, usable = CQ.GearLevel(info.itemID) end
    -- arme ou armure que tu ne peux pas utiliser (classe, ou niveau trop bas) : en rouge, comme le jeu
    -- l'écrit dans l'infobulle
    b.cqUnusable = usable == false
    if b.icon and b.icon.SetVertexColor then
        if b.cqUnusable then b.icon:SetVertexColor(1, 0.25, 0.25) else b.icon:SetVertexColor(1, 1, 1) end
    end
    b.cqLevel:SetText(lvl and tostring(lvl) or "")
    if lvl then b.cqLevel:SetTextColor(r, g, bl) end
    b.cqUp:SetShown(up and true or false)
    b.cqUpgrade = up and true or false
    local kept = info and CQ.IsKept(info.itemID) or false
    b.cqLock:SetShown(kept)
    b.cqLockBg:SetShown(kept)
    b.cqSell:SetShown(info ~= nil and CQ.IsMarked(info.itemID))
    b.cqGuard:SetShown(info ~= nil and (CQ.sellMode or CQ.lockMode or (kept and CQ.merchantOpen)) or false)
    local ok = Matches(info)
    b.cqMatch = ok
    b:SetAlpha(ok and 1 or 0.25)
    if b.SetMatchesSearch then b:SetMatchesSearch(ok) end
end

-- places libres dans les sacs (aussi pour la boîte aux lettres)
local function BagFreeSlots(bag)
    if Box.GetContainerNumFreeSlots then return Box.GetContainerNumFreeSlots(bag) or 0 end
    local free = 0
    for slot = 1, NumSlots(bag) do if not SlotInfo(bag, slot) then free = free + 1 end end
    return free
end
-- seulement les places qui prennent n'importe quel objet (pas celles d'un sac de composants, d'un carquois...)
local function FreeBagSlots()
    local free = 0
    for bag = 0, LAST do if not SpecialBag(bag) then free = free + BagFreeSlots(bag) end end
    return free
end
CQ.FreeBagSlots = FreeBagSlots

local function UpdateFooter(v)
    v = v or main
    local free, total, reserved = 0, 0, 0
    for _, bag in ipairs(v.bagList()) do
        total = total + NumSlots(bag)
        if SpecialBag(bag) then reserved = reserved + BagFreeSlots(bag) else free = free + BagFreeSlots(bag) end
    end
    v.win.cqFree, v.win.cqTotal, v.win.cqReserved = free, total, reserved
    local color = free == 0 and "|cffff5555" or (free <= 4 and "|cffffd100" or "|cffffffff")
    local text = string.format(T("Places libres : %s%d|r / %d", "Free slots: %s%d|r / %d"), color, free, total)
    if reserved > 0 then
        text = text .. string.format(T(" |cff999999(+%d réservées)|r", " |cff999999(+%d reserved)|r"), reserved)
    end
    v.win.free:SetText(text)
    local used = total > 0 and (total - free) / total or 0
    v.win.fillBar:SetValue(used)
    if used < 0.75 then v.win.fillBar:SetStatusBarColor(0.2, 0.8, 0.2)
    elseif used < 0.9 then v.win.fillBar:SetStatusBarColor(1, 0.82, 0)
    else v.win.fillBar:SetStatusBarColor(1, 0.25, 0.25) end
    if v.win.money then v.win.money:SetText(Money(GetMoney and GetMoney() or 0)) end
end

local UpdateBagBar                  -- (plus bas : les icônes des sacs)
local function Hidden(v, bag) return v.hasHidden and DB.bags.hidden[bag] end

local function Refresh(v)
    v = v or main
    if not v.win:IsShown() then return end
    for _, bag in ipairs(v.bagList()) do
        local list = v.buttons[bag]
        if list and not Hidden(v, bag) then                         -- un sac caché n'est pas remis à jour
            for slot = 1, NumSlots(bag) do
                if list[slot] then UpdateButton(list[slot]) end
            end
        end
    end
    UpdateFooter(v)
    if v == main and UpdateBagBar then UpdateBagBar() end
    -- le bouton « clic droit » suit sa case : objet parti (déposé à la banque, utilisé...) ou case déplacée
    -- dans la fenêtre -> reposé, ou retiré (vu en jeu le 20/12 : clic droit sur une case vidée = erreur
    -- du jeu IsEquippableItem)
    local o = use and use.owner
    if o and not Busy() then
        if o:IsVisible() and o:IsMouseOver() then CQ.PlaceUse(o) else use:Hide() use.owner = nil end
    end
end

local function HeaderText(v, i)
    local h = v.headers[i]
    if not h then
        h = v.area:CreateFontString(nil, "OVERLAY")
        h:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
        h:SetTextColor(1, 0.82, 0)
        h:SetJustifyH("LEFT")
        v.headers[i] = h
    end
    return h
end

-- le groupe de chaque case visible, à la suite : s'il n'a pas changé, inutile de tout replacer
local function GroupSig(v)
    local sorted = (DB.bags.sort or "bag") ~= "bag"
    if not DB.bags.groups and not sorted then return "" end
    local parts = {}
    for _, bag in ipairs(v.bagList()) do
        if not Hidden(v, bag) then
            for slot = 1, NumSlots(bag) do
                local info = SlotInfo(bag, slot)
                local p = DB.bags.groups and GroupOf(bag, slot, info) or ""
                if sorted then p = p .. ":" .. tostring(info and info.itemID or 0) .. ":" .. tostring(info and info.stackCount or 0) end
                parts[#parts + 1] = p
            end
        end
    end
    return table.concat(parts, ",")
end

-- valeur de tri d'une case selon l'ordre choisi ; les cases vides toujours à la fin
local function SortKeys(it)
    local info = it.info
    if not info then return end
    local name, _, quality, ilvl, _, _, _, _, _, _, price
    local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if fn then name, _, quality, ilvl, _, _, _, _, _, _, price = fn(info.hyperlink or info.itemID) end
    it.name = (CQ.Fold or string.lower)(name or ItemName(info))
    it.count = info.stackCount or 1
    it.value = (price or 0) * it.count
    it.quality = info.quality or quality or 0
    it.ilvl = ilvl or 0
end
local function SortItems(items)
    local mode = DB.bags.sort or "bag"
    if mode == "bag" then return end
    for _, it in ipairs(items) do SortKeys(it) end
    table.sort(items, function(a, b)
        if (a.info == nil) ~= (b.info == nil) then return a.info ~= nil end      -- vides à la fin
        if a.info and b.info then
            if mode ~= "name" then
                local ka, kb = a[mode] or 0, b[mode] or 0
                if ka ~= kb then return ka > kb end                              -- le plus grand d'abord
            end
            if a.name ~= b.name then return a.name < b.name end
        end
        return a.i < b.i
    end)
end

-- place les cases en grille (par groupes, ou sac après sac) ; crée celles qui manquent (jamais en combat)
local function Layout(v)
    v = v or main
    if Busy() then pending = true return end
    local cols = math.max(4, DB.bags.columns or 10)
    local w = cols * (SIZE + GAP) - GAP
    local order, all = {}, 0
    local listed = {}
    for _, bag in ipairs(v.bagList()) do listed[bag] = true end
    for bag, list in pairs(v.buttons) do
        if not listed[bag] then for _, b in pairs(list) do b:Hide() end end
    end
    for _, bag in ipairs(v.bagList()) do
        local n = NumSlots(bag)
        all = all + n
        local list = v.buttons[bag] or {}
        v.buttons[bag] = list
        local count = Hidden(v, bag) and 0 or n                       -- sac caché : ses cases aussi
        for slot = 1, math.max(count, #list) do
            local b = list[slot]
            if slot <= count then
                if not b then b = NewButton(v, bag, slot) list[slot] = b end
                local info = SlotInfo(bag, slot)
                if b.cqCount then b.cqCount:SetText("") end
                order[#order + 1] = { b = b, info = info, i = #order + 1, g = DB.bags.groups and GroupOf(bag, slot, info) or "" }
                b:Show()
            elseif b then
                b:Hide()
            end
        end
    end
    local y, placed, hi = 0, 0, 0
    local function Place(items, title, key)
        if #items == 0 then return end
        -- groupe replié (les sacs seulement) : la recherche le rouvre
        local closed = v == main and key and search == "" and DB.bags.collapsed and DB.bags.collapsed[key]
        SortItems(items)
        if title then
            hi = hi + 1
            local h = HeaderText(v, hi)
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", v.area, "TOPLEFT", 0, -y)
            -- un bouton − / + devant chaque titre repliable : sans lui, rien ne le disait (vu le 27/12)
            local sign = ""
            if v == main and key then
                sign = "|TInterface\\Buttons\\UI-" .. (closed and "Plus" or "Minus") .. "Button-Up:14:14|t "
            end
            h:SetText(sign .. title .. " |cffaaaaaa(" .. #items .. ")|r")
            h:Show()
            -- un trait doré qui prolonge le titre et s'efface (02/01) : les catégories se voient d'un coup d'œil
            if not h.rule then
                h.rule = v.area:CreateTexture(nil, "ARTWORK")
                h.rule:SetHeight(1)
                h.rule:SetColorTexture(1, 1, 1, 1)
                if not (CreateColor and h.rule.SetGradient and pcall(h.rule.SetGradient, h.rule, "HORIZONTAL",
                    CreateColor(1, 0.78, 0.25, 0.7), CreateColor(1, 0.78, 0.25, 0))) then
                    h.rule:SetColorTexture(1, 0.78, 0.25, 0.35)
                end
            end
            local used = h.GetStringWidth and tonumber(h:GetStringWidth()) or 0
            h.rule:ClearAllPoints()
            h.rule:SetPoint("TOPLEFT", v.area, "TOPLEFT", used + 6, -(y + 6))
            h.rule:SetWidth(math.max(1, w - used - 6))
            h.rule:SetShown(w - used - 6 > 10)
            if v == main and key then
                v.heads = v.heads or {}
                local c = v.heads[hi]
                if not c then
                    c = CreateFrame("Button", nil, v.area)
                    c:SetScript("OnReceiveDrag", function(self) CQ.BagsDrop(self.key) end)
                    c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                    c:SetScript("OnClick", function(self, button)
                        if CursorHasItem and CursorHasItem() then CQ.BagsDrop(self.key) return end
                        if button == "RightButton" then CQ.BagsDeleteGroup(self.key) return end
                        DB.bags.collapsed = DB.bags.collapsed or {}
                        DB.bags.collapsed[self.key] = (not DB.bags.collapsed[self.key]) or nil
                        Layout(v)
                    end)
                    c:SetScript("OnEnter", function(self)
                        Tip(self, T("Clic : replier ou déplier", "Click: collapse or expand"), 1, 0.82, 0)
                        if tostring(self.key):find("^own") then
                            GameTooltip:AddLine(T("Clic droit : supprimer ce groupe", "Right-click: delete this group"), 1, 1, 1)
                        end
                        GameTooltip:Show()
                    end)
                    c:SetScript("OnLeave", TipHide)
                    if c.SetHighlightTexture then
                        c:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
                    end
                    v.heads[hi] = c
                end
                c.key = key
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", v.area, "TOPLEFT", 0, -y)
                c:SetSize(w, HEAD)
                c:Show()
            end
            y = y + HEAD
        end
        if closed then
            for _, it in ipairs(items) do it.b:Hide() end
            y = y + 4
            placed = placed + #items
            return
        end
        -- places réservées aussi, si elles sont d'un seul sac (carquois et herbes : chacun ses cases)
        local one = key == "empty"
        if key == "reserved" then
            one = true
            for k = 2, #items do
                if items[k].b:GetParent():GetID() ~= items[1].b:GetParent():GetID() then one = false end
            end
        end
        if one and DB.bags.compact ~= false then
            local first = items[1].b
            if not first.cqCount then
                first.cqCount = first:CreateFontString(nil, "OVERLAY")
                first.cqCount:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
                first.cqCount:SetPoint("CENTER")
            end
            first.cqCount:SetText(tostring(#items))
            for k = 2, #items do items[k].b:Hide() end
            first:ClearAllPoints()
            first:SetPoint("TOPLEFT", v.area, "TOPLEFT", 0, -y)
            y = y + SIZE + GAP + 4
            placed = placed + #items
            return
        end
        for k, it in ipairs(items) do
            it.b:ClearAllPoints()
            it.b:SetPoint("TOPLEFT", v.area, "TOPLEFT", ((k - 1) % cols) * (SIZE + GAP),
                -(y + math.floor((k - 1) / cols) * (SIZE + GAP)))
        end
        y = y + math.ceil(#items / cols) * (SIZE + GAP) + (title and 4 or 0)
        placed = placed + #items
    end
    if DB.bags.groups then
        for _, g in ipairs(Groups()) do
            local items = {}
            for _, it in ipairs(order) do if it.g == g[1] then items[#items + 1] = it end end
            local title = T(g[2], g[3])
            if (g[1] == "special" or g[1] == "reserved") and #items > 0 then title = SpecialTitle(g[1], items) end
            Place(items, title, g[1])
        end
    else
        Place(order)
    end
    for i = hi + 1, #v.headers do
        v.headers[i]:Hide()
        if v.headers[i].rule then v.headers[i].rule:Hide() end
    end
    for i, c in pairs(v.heads or {}) do if i > hi then c:Hide() end end
    local h = math.max(y - GAP, SIZE)
    v.win.cqSlots, v.win.cqAllSlots = placed, all
    v.sig = GroupSig(v)
    v.area:SetSize(w, h)
    v.win:SetSize(w + 2 * PAD, v.top + h + BOTTOM + (v == main and 26 or 0))   -- « Faire de la place »
    v.win:SetScale(DB.bags.scale or 1)
    Refresh(v)
end

------------------------------------------------------------------ choisir les sacs affichés
-- une icône par sac posé : clic = afficher / cacher ce sac, Maj + clic = lui seul, clic droit = tous
local bagBar = {}

local function BagIcon(bag)
    if bag == 0 then return "Interface\\Buttons\\Button-Backpack-Up" end
    local inv = Box.ContainerIDToInventoryID and Box.ContainerIDToInventoryID(bag)
    local tex = inv and GetInventoryItemTexture and GetInventoryItemTexture("player", inv)
    return tex or "Interface\\Buttons\\Button-Backpack-Up"
end

local function BagName(bag)
    local name = Box.GetBagName and Box.GetBagName(bag)
    if type(name) == "string" and name ~= "" then return name end
    if bag == 0 then return T("Sac à dos", "Backpack") end
    if bag == REAGENT_BAG then return T("Sac de composants", "Reagent bag") end
    return string.format(T("Sac %d", "Bag %d"), bag)
end

local function BagFree(bag)
    if Box.GetContainerNumFreeSlots then return Box.GetContainerNumFreeSlots(bag) or 0 end
    local free = 0
    for slot = 1, NumSlots(bag) do if not SlotInfo(bag, slot) then free = free + 1 end end
    return free
end

local function SetBags(fn)
    if Busy() then Print(T("Pas en combat : les sacs se rangent après.", "Not in combat: bags are arranged afterwards.")) return end
    fn()
    local any = false                         -- jamais tout caché : au moins un sac reste visible
    for bag = 0, LAST do if NumSlots(bag) > 0 and not DB.bags.hidden[bag] then any = true end end
    if not any then DB.bags.hidden = {} end
    Layout()
end

local function BagBtn(bag)
    local b = CreateFrame("Button", nil, win)
    b:SetSize(22, 22)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.free = b:CreateFontString(nil, "OVERLAY")                 -- places libres de ce sac, en petit
    b.free:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    b.free:SetPoint("BOTTOMRIGHT", 1, -1)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    b.hl:SetBlendMode("ADD")
    b:SetScript("OnReceiveDrag", function() CQ.DropBagOn(bag) end)
    b:SetScript("OnClick", function(_, button)
        if CursorHasItem and CursorHasItem() then CQ.DropBagOn(bag) return end
        if NumSlots(bag) == 0 then return end                      -- emplacement vide : rien à afficher
        if button == "RightButton" then
            SetBags(function() DB.bags.hidden = {} end)
        elseif IsShiftKeyDown and IsShiftKeyDown() then
            SetBags(function()
                DB.bags.hidden = {}
                for other = 0, LAST do if other ~= bag then DB.bags.hidden[other] = true end end
            end)
        else
            SetBags(function() DB.bags.hidden[bag] = (not DB.bags.hidden[bag]) or nil end)
        end
    end)
    b:SetScript("OnEnter", function(self)
        if NumSlots(bag) == 0 then
            Tip(self, T("Emplacement de sac vide", "Empty bag slot"), 1, 0.82, 0)
            GameTooltip:AddLine(T("Glisse un sac ici pour l'équiper.", "Drag a bag here to equip it."), 1, 1, 1)
            GameTooltip:Show()
            return
        end
        Tip(self, BagName(bag), 1, 0.82, 0)
        GameTooltip:AddLine(string.format(T("%d cases, %d libre(s)", "%d slots, %d free"), NumSlots(bag), BagFree(bag)), 1, 1, 1)
        GameTooltip:AddLine(DB.bags.hidden[bag] and T("Caché", "Hidden") or T("Affiché", "Shown"),
            DB.bags.hidden[bag] and 1 or 0.33, DB.bags.hidden[bag] and 0.33 or 1, 0.33)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(T("Clic : afficher / cacher ce sac", "Click: show / hide this bag"), 0.6, 0.6, 0.6)
        GameTooltip:AddLine(T("Maj + clic : ce sac seulement", "Shift + click: this bag only"), 0.6, 0.6, 0.6)
        GameTooltip:AddLine(T("Clic droit : tous les sacs", "Right-click: all bags"), 0.6, 0.6, 0.6)
        if bag ~= 0 then
            GameTooltip:AddLine(T("Glisser un sac dessus : le remplacer", "Drag a bag onto it: replace it"), 0.6, 0.6, 0.6)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", TipHide)
    return b
end

UpdateBagBar = function()
    local x = 0
    for bag = 0, LAST do
        local b = bagBar[bag]
        local empty = NumSlots(bag) == 0 and bag >= 1 and bag <= (NUM_BAG_SLOTS or 4)   -- on peut y poser un sac
        if empty then
            if not b then b = BagBtn(bag) bagBar[bag] = b end
            b.icon:SetTexture("Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag")
            b.icon:SetDesaturated(false)
            b.icon:SetAlpha(0.6)
            b.free:SetText("")
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", win, "TOPLEFT", PAD + 4 + x, -58)
            b:Show()
            x = x + 26
        elseif NumSlots(bag) > 0 then
            if not b then b = BagBtn(bag) bagBar[bag] = b end
            b.icon:SetTexture(BagIcon(bag))
            local shown = not DB.bags.hidden[bag]
            b.icon:SetDesaturated(not shown)
            b.icon:SetAlpha(shown and 1 or 0.4)
            local free = BagFree(bag)
            b.free:SetText(free)
            b.free:SetTextColor(free == 0 and 1 or 1, free == 0 and 0.33 or 1, free == 0 and 0.33 or 1)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", win, "TOPLEFT", PAD + 4 + x, -58)
            b:Show()
            x = x + 26
        elseif b then
            b:Hide()
        end
    end
    if CQ.UpdateSwapBtn then CQ.UpdateSwapBtn() end
end

------------------------------------------------------------------ changer de sac (1.4.1)
-- Un sac plus grand dans les sacs : un bouton doré le met à la place du plus petit (ou dans un
-- emplacement vide) ; le jeu fait passer les objets de l'ancien sac dans le nouveau, et range l'ancien
-- à la place du nouveau. Glisser un sac sur une icône de sac marche aussi.
local GII = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local function NormalBags() return NUM_BAG_SLOTS or 4 end
local function InvSlot(bag) return Box.ContainerIDToInventoryID and Box.ContainerIDToInventoryID(bag) end

-- cases d'un sac PAS encore équipé : lues dans son infobulle (« Sac de 14 emplacements », « 14 Slot Bag ») =
-- la ligne qui porte le nom du type de sac et un nombre ; nil si on ne sait pas (alors pas de proposition)
local function BagItemSlots(bag, slot, subName)
    if type(subName) ~= "string" or subName == "" or not (C_TooltipInfo and C_TooltipInfo.GetBagItem) then return nil end
    local ok, n = pcall(function()
        local data = C_TooltipInfo.GetBagItem(bag, slot)
        for i = 2, #((data and data.lines) or {}) do
            local txt = data.lines[i].leftText
            if type(txt) == "string" and txt:lower():find(subName:lower(), 1, true) then
                local v = tonumber(txt:match("(%d+)"))
                if v then return v end
            end
        end
    end)
    return ok and n or nil
end

-- l'emplacement à remplacer : un vide, sinon le plus petit sac (jamais celui qui contient le nouveau)
local function SwapTarget(notBag)
    local best, bestN
    for bag = 1, NormalBags() do
        if bag ~= notBag then
            local n = NumSlots(bag)
            if not bestN or n < bestN then best, bestN = bag, n end
        end
    end
    return best, bestN
end

-- le meilleur sac à équiper : { bag, slot, n, link, target, targetN } ou nil
local function BetterBag()
    if not GII then return nil end
    local found
    for bag = 0, LAST do
        for slot = 1, NumSlots(bag) do
            local info = SlotInfo(bag, slot)
            if info and info.itemID then
                local _, _, _, _, _, _, sub, _, _, _, _, classID, subID = GII(info.hyperlink or info.itemID)
                if classID == 1 and subID == 0 then                    -- un sac ordinaire (pas de métier)
                    local n = BagItemSlots(bag, slot, sub)
                    local target, tn = SwapTarget(bag)
                    if n and target and n > tn and (not found or n > found.n) then
                        found = { bag = bag, slot = slot, n = n, link = info.hyperlink, target = target, targetN = tn }
                    end
                end
            end
        end
    end
    return found
end
CQ.BetterBag = BetterBag

local function NoSwapInCombat()
    if not Busy() then return false end
    Print(T("Pas en combat : change de sac après.", "Not in combat: swap bags afterwards."))
    return true
end

-- un sac tenu au curseur, lâché sur l'icône d'un sac (ou d'un emplacement vide)
CQ.DropBagOn = function(bag)
    if bag == 0 or NoSwapInCombat() then return end
    local inv = InvSlot(bag)
    if inv and PutItemInBag then PutItemInBag(inv) end
end

local swapBtn = CQ.MakeButton(win, "Sac plus grand !", "Bigger bag!", 120, 0.55, 0.42, 0.08)
swapBtn:SetHeight(20)
swapBtn:SetPoint("TOPRIGHT", win, "TOPRIGHT", -PAD, -59)
swapBtn:Hide()
swapBtn:SetScript("OnClick", function(self)
    local f = BetterBag()
    if not f then self:Hide() return end
    if NoSwapInCombat() then return end
    local inv = InvSlot(f.target)
    if not (inv and Box.PickupContainerItem and PutItemInBag) then return end
    Box.PickupContainerItem(f.bag, f.slot)
    PutItemInBag(inv)
    if CursorHasItem and CursorHasItem() then                  -- le jeu a refusé : on ne garde rien en main
        if ClearCursor then ClearCursor() end
        return
    end
    Print(string.format(T("Sac équipé : %s (%d cases au lieu de %d).", "Bag equipped: %s (%d slots instead of %d)."),
        f.link or "?", f.n, f.targetN))
end)
swapBtn:SetScript("OnEnter", function(self)
    local f = BetterBag()
    Tip(self, T("Un sac plus grand est dans tes sacs", "A bigger bag is in your bags"), 1, 0.82, 0)
    if f then
        GameTooltip:AddLine(string.format(T("%s : %d cases", "%s: %d slots"), f.link or "?", f.n), 1, 1, 1)
        if f.targetN == 0 then
            GameTooltip:AddLine(T("Clic : le mettre dans l'emplacement vide.", "Click: put it in the empty slot."), 0.6, 0.6, 0.6, true)
        else
            GameTooltip:AddLine(string.format(T("Clic : le mettre à la place de %s (%d cases). Ce qu'il contient passe dans le nouveau.",
                "Click: put it in place of %s (%d slots). What it holds moves into the new one."), BagName(f.target), f.targetN),
                0.6, 0.6, 0.6, true)
        end
    end
    GameTooltip:Show()
end)
swapBtn:SetScript("OnLeave", TipHide)
CQ.UpdateSwapBtn = function()
    swapBtn:SetShown((not Busy() and BetterBag()) and true or false)
end

local bankView                       -- (plus bas : la banque)
local function RefreshAll()
    Refresh(main)
    if bankView then Refresh(bankView) end
end
local function LayoutAll()
    Layout(main)
    if bankView and bankView.win:IsShown() then Layout(bankView) end
end
CQ.BagsRelayout = function() safe("sacs", LayoutAll) end
CQ.BagHeads = function()
    local t = {}
    for _, h in ipairs(main.headers) do if h:IsShown() then t[#t + 1] = h:GetText() end end
    return table.concat(t, " / ")
end
CQ.BagFreeText = function()
    for _, list in pairs(main.buttons) do
        for _, b in pairs(list) do
            local n = b:IsShown() and b.cqCount and b.cqCount:GetText()
            if n and n ~= "" then return n end
        end
    end
end

------------------------------------------------------------------ tes propres groupes (demandé le 30/12)
-- Un objet pris à la souris fait apparaître une barre au-dessus des sacs : le lâcher sur un de tes groupes,
-- sur « Nouveau groupe » ou sur « Rangement normal ». On peut aussi le lâcher sur un titre de la fenêtre.
-- Le choix vaut pour tous les objets du même nom, gardé dans DB.bags.custom.
do
local MAX_OWN = 4
local dropBar = CreateFrame("Frame", "ChillQuestBagsDrop", win)
dropBar:SetPoint("BOTTOMLEFT", win, "TOPLEFT", 0, 4)
dropBar:SetPoint("BOTTOMRIGHT", win, "TOPRIGHT", 0, 4)
dropBar:SetHeight(30)
dropBar.bg = dropBar:CreateTexture(nil, "BACKGROUND")
dropBar.bg:SetAllPoints()
dropBar.bg:SetColorTexture(0.05, 0.05, 0.08, 0.95)
dropBar.buttons = {}
dropBar:Hide()

local function HeldItem()
    if not GetCursorInfo then return end
    local kind, id = GetCursorInfo()
    if kind == "item" then return id end
end
local function Assign(id, key)
    DB.bags.custom = DB.bags.custom or {}
    if key == "sell" then
        DB.bags.sell = DB.bags.sell or {}
        DB.bags.sell[id] = true
        if DB.bags.locked then DB.bags.locked[id] = nil end
    else
        DB.bags.custom[id] = key
        if DB.bags.sell then DB.bags.sell[id] = nil end
    end
    CQ.BagsRelayout()
end
local function NewGroup(id, name)
    name = tostring(name or ""):gsub("|", ""):match("^%s*(.-)%s*$")
    if name == "" then return end
    DB.bags.own = DB.bags.own or {}
    if #DB.bags.own >= MAX_OWN then return end
    DB.bags.ownSeq = (DB.bags.ownSeq or 0) + 1
    local key = "own" .. DB.bags.ownSeq
    DB.bags.own[#DB.bags.own + 1] = { id = key, name = name }
    Assign(id, key)
end
local function Box2(self) return self.editBox or self.EditBox or (self.GetEditBox and self:GetEditBox()) end
local function AskName(id)
    if not (StaticPopupDialogs and StaticPopup_Show) then return end
    StaticPopupDialogs.CHILLQUEST_GROUP = StaticPopupDialogs.CHILLQUEST_GROUP or {
        button1 = OKAY or "OK", button2 = CANCEL or "X", hasEditBox = true, maxLetters = 20,
        timeout = 0, whileDead = true, hideOnEscape = true,
        OnAccept = function(self, data)
            local e = Box2(self)
            safe("sacs", NewGroup, data or self.data, e and e:GetText())
        end,
        EditBoxOnEnterPressed = function(self)
            local p = self:GetParent()
            safe("sacs", NewGroup, p.data, self:GetText())
            p:Hide()
        end,
    }
    StaticPopupDialogs.CHILLQUEST_GROUP.text = T("Nom du nouveau groupe :", "Name of the new group:")
    StaticPopup_Show("CHILLQUEST_GROUP", nil, nil, id)
end
-- key : un groupe, "normal" (rangement automatique) ou "new+" (créer un groupe)
CQ.BagsDrop = function(key)
    local id = HeldItem()
    if not (id and key) then return end
    if key == "new" or key == "empty" or key == "special" or key == "reserved" then return end
    if ClearCursor then ClearCursor() end                -- l'objet retourne dans sa case
    dropBar:Hide()
    if key == "new+" then AskName(id)
    elseif key == "normal" then
        if DB.bags.custom then DB.bags.custom[id] = nil end
        if DB.bags.sell then DB.bags.sell[id] = nil end
        CQ.BagsRelayout()
    else Assign(id, key) end
end
CQ.BagsDeleteGroup = function(key)
    for i, o in ipairs(DB.bags.own or {}) do
        if o.id == key then
            table.remove(DB.bags.own, i)
            for id, k in pairs(DB.bags.custom or {}) do if k == key then DB.bags.custom[id] = nil end end
            CQ.BagsRelayout()
            return
        end
    end
end
local function ShowDrop()
    if not (DB and DB.bags.groups and win:IsShown() and HeldItem()) then dropBar:Hide() return end
    local list = {}
    for _, o in ipairs(DB.bags.own or {}) do list[#list + 1] = { o.id, o.name } end
    if #list < MAX_OWN then list[#list + 1] = { "new+", T("+ Nouveau groupe", "+ New group") } end
    list[#list + 1] = { "normal", T("Rangement normal", "Normal sorting") }
    local w = math.max(60, ((win:GetWidth() or 400) - 8) / #list - 4)
    for i, e in ipairs(list) do
        local b = dropBar.buttons[i]
        if not b then
            b = CQ.MakeButton(dropBar, "Groupe", "Group", w, 0.2, 0.22, 0.34)
            b:SetScript("OnReceiveDrag", function(self) safe("sacs", CQ.BagsDrop, self.key) end)
            b:SetScript("OnClick", function(self) safe("sacs", CQ.BagsDrop, self.key) end)
            dropBar.buttons[i] = b
        end
        b.key = e[1]
        b:SetWidth(w)
        b:ClearAllPoints()
        b:SetPoint("LEFT", dropBar, "LEFT", 4 + (i - 1) * (w + 4), 0)
        b.txt:SetText(e[2])
        b:Show()
    end
    for i = #list + 1, #dropBar.buttons do dropBar.buttons[i]:Hide() end
    dropBar:Show()
end
local cursorWatch = CreateFrame("Frame")
for _, e in ipairs({ "CURSOR_CHANGED", "CURSOR_UPDATE" }) do pcall(cursorWatch.RegisterEvent, cursorWatch, e) end
cursorWatch:SetScript("OnEvent", function() safe("sacs", ShowDrop) end)
end

searchBox:SetScript("OnTextChanged", function(self)
    search = self:GetText() or ""
    searchBox.hint:SetShown(search == "")
    if DB and DB.bags.collapsed and next(DB.bags.collapsed) and win:IsShown() then Layout() end
    RefreshAll()
    if CQ.SyncBankSearch then CQ.SyncBankSearch(search) end
    if CQ.UpdateElsewhere then CQ.UpdateElsewhere() end
end)

-- « Par groupe » / « Par sac » : comment les cases sont rangées
local groupBtn = CQ.MakeButton(win, nil, nil, 84, 0.27, 0.27, 0.3)
groupBtn:SetPoint("RIGHT", sortBtn, "LEFT", -4, 0)
local function GroupBtnText()
    groupBtn.txt:SetText(DB and DB.bags.groups and T("Par sac", "By bag") or T("Par groupe", "By group"))
end
groupBtn:SetScript("OnClick", function()
    if Busy() then Print(T("Pas en combat : les sacs se rangent après.", "Not in combat: bags are arranged afterwards.")) return end
    DB.bags.groups = not DB.bags.groups
    GroupBtnText()
    LayoutAll()
end)
groupBtn:SetScript("OnEnter", function(self)
    Tip(self, T("Rangement des cases", "How slots are arranged"), 1, 0.82, 0)
    GameTooltip:AddLine(DB.bags.groups and T("Maintenant : par groupes (Équipement, Consommables, Quêtes...). Clic : sac par sac.",
            "Now: by groups (Equipment, Consumables, Quests...). Click: bag by bag.")
        or T("Maintenant : sac par sac. Clic : par groupes (Équipement, Consommables, Quêtes...).",
            "Now: bag by bag. Click: by groups (Equipment, Consumables, Quests...)."), 1, 1, 1, true)
    GameTooltip:Show()
end)
groupBtn:SetScript("OnLeave", TipHide)
CQ.OnLanguage(GroupBtnText)

RefreshAllLater = RefreshAll

-- cadenas : mode « verrouiller » (un clic sur un objet le verrouille ou le déverrouille)
local lockBtn = CreateFrame("Button", nil, win)
lockBtn:SetSize(22, 22)
lockBtn:SetPoint("RIGHT", groupBtn, "LEFT", -136, 0)
lockBtn.icon = lockBtn:CreateTexture(nil, "ARTWORK")
lockBtn.icon:SetAllPoints()
lockBtn.icon:SetTexture("Interface\\Buttons\\LockButton-Locked-Up")
lockBtn.hl = lockBtn:CreateTexture(nil, "HIGHLIGHT")
lockBtn.hl:SetAllPoints()
lockBtn.hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
lockBtn.hl:SetBlendMode("ADD")
local function LockBtnLook()
    lockBtn.icon:SetVertexColor(1, CQ.lockMode and 0.82 or 1, CQ.lockMode and 0 or 1)
    lockBtn.icon:SetDesaturated(not CQ.lockMode)
end
lockBtn:SetScript("OnClick", function()
    CQ.lockMode = not CQ.lockMode
    if CQ.lockMode then CQ.sellMode = false if CQ.SellBtnLook then CQ.SellBtnLook() end end
    LockBtnLook()
    Print(CQ.lockMode and T("Verrouillage : clique sur les objets à garder (jamais vendus). Recliquer le cadenas pour finir.",
            "Locking: click the items to keep (never sold). Click the padlock again to finish.")
        or T("Verrouillage terminé.", "Locking done."))
    RefreshAll()
end)
lockBtn:SetScript("OnEnter", function(self)
    Tip(self, T("Verrouiller des objets", "Lock items"), 1, 0.82, 0)
    GameTooltip:AddLine(T("Un objet verrouillé n'est jamais vendu par ChillQuest (gris, équipement inutile) et un clic droit chez le marchand ne le vend pas.",
        "A locked item is never sold by ChillQuest (grey, useless gear), and right-clicking it at a merchant doesn't sell it."), 1, 1, 1, true)
    GameTooltip:AddLine(T("Clic : choisir les objets (cadenas doré), puis recliquer pour finir.",
        "Click: pick the items (gold padlock), then click again to finish."), 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end)
lockBtn:SetScript("OnLeave", TipHide)
win:HookScript("OnHide", function()
    if CQ.lockMode then CQ.lockMode = false LockBtnLook() end
end)
LockBtnLook()

-- la pièce d'or : mode « à vendre » (un clic sur un objet le marque ou le démarque)
do
    local coin = CreateFrame("Button", "ChillQuestBagsSellButton", win)
    coin:SetSize(20, 20)
    coin:SetPoint("RIGHT", lockBtn, "LEFT", -8, 0)
    coin.icon = coin:CreateTexture(nil, "ARTWORK")
    coin.icon:SetAllPoints()
    coin.icon:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
    coin.hl = coin:CreateTexture(nil, "HIGHLIGHT")
    coin.hl:SetAllPoints()
    coin.hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    coin.hl:SetBlendMode("ADD")
    CQ.SellBtnLook = function()
        coin.icon:SetDesaturated(not CQ.sellMode)
        coin:SetSize(CQ.sellMode and 24 or 20, CQ.sellMode and 24 or 20)
    end
    coin:SetScript("OnClick", function()
        CQ.sellMode = not CQ.sellMode
        if CQ.sellMode then CQ.lockMode = false LockBtnLook() end
        CQ.SellBtnLook()
        RefreshAll()
    end)
    coin:SetScript("OnEnter", function(self)
        Tip(self, T("Marquer « à vendre »", "Mark to sell"), 1, 0.82, 0)
        GameTooltip:AddLine(T("Clic, puis clique sur les objets : une pièce d'or les marque. Chez le marchand, ils sont proposés à la vente. Reclique la pièce pour finir.",
            "Click, then click items: a gold coin marks them. At a merchant they are offered for sale. Click the coin again to finish."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    coin:SetScript("OnLeave", TipHide)
    win:HookScript("OnHide", function()
        if CQ.sellMode then CQ.sellMode = false CQ.SellBtnLook() end
    end)
    CQ.SellBtnLook()
end
On("MERCHANT_SHOW", function() CQ.merchantOpen = true RefreshAll() end)
On("MERCHANT_CLOSED", function() CQ.merchantOpen = false RefreshAll() end)

-- « Ordre : ... » : liste déroulante de l'ordre d'affichage
local orderBtn = CQ.MakeButton(win, nil, nil, 128, 0.27, 0.27, 0.3)
orderBtn:SetPoint("RIGHT", groupBtn, "LEFT", -4, 0)
local orderList = CreateFrame("Frame", nil, orderBtn)
orderList:SetPoint("TOPLEFT", orderBtn, "BOTTOMLEFT", 0, -2)
orderList:SetSize(132, #ORDERS * 21 + 4)
orderList.bg = orderList:CreateTexture(nil, "BACKGROUND")
orderList.bg:SetAllPoints()
orderList.bg:SetColorTexture(0.05, 0.05, 0.07, 0.97)
orderList:EnableMouse(true)
orderList:Hide()
local function OrderBtnText()
    orderBtn.txt:SetText(OrderName(DB and DB.bags.sort) .. "  v")
end
orderList.items = {}
for i, o in ipairs(ORDERS) do
    local it = CQ.MakeButton(orderList, o[2], o[3], 128, 0.15, 0.15, 0.18)
    it:SetHeight(20)
    it:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 21)
    it.key = o[1]
    it:SetScript("OnClick", function()
        orderList:Hide()
        if Busy() then Print(T("Pas en combat : les sacs se rangent après.", "Not in combat: bags are arranged afterwards.")) return end
        DB.bags.sort = o[1]
        OrderBtnText()
        LayoutAll()
    end)
    orderList.items[i] = it
end
orderBtn:SetScript("OnClick", function()
    if orderList:IsShown() then orderList:Hide() return end
    for _, it in ipairs(orderList.items) do
        local on = it.key == (DB.bags.sort or "bag")
        it.bg:SetColorTexture(on and 0.55 or 0.15, on and 0.42 or 0.15, on and 0.08 or 0.18, 0.95)
    end
    orderList:SetFrameLevel(win:GetFrameLevel() + 50)
    orderList:Show()
end)
orderBtn:SetScript("OnEnter", function(self)
    Tip(self, T("Ordre des objets", "Item order"), 1, 0.82, 0)
    GameTooltip:AddLine(T("Comment ranger les cases dans la fenêtre : nom, quantité, valeur, qualité, niveau d'objet. Les objets ne bougent pas dans tes sacs.",
        "How to order the slots in the window: name, quantity, value, quality, item level. Items don't move in your bags."), 1, 1, 1, true)
    GameTooltip:Show()
end)
orderBtn:SetScript("OnLeave", TipHide)
win:HookScript("OnHide", function() orderList:Hide() end)
CQ.OnLanguage(OrderBtnText)

-- poignée en bas à droite : tirer pour mettre plus ou moins de cases par ligne
local grip = CreateFrame("Button", nil, win)
grip:SetSize(16, 16)
grip:SetPoint("BOTTOMRIGHT", -3, 3)
grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
grip:SetScript("OnMouseDown", function(self)
    if Busy() then return end
    self.x0, self.c0 = GetCursorPosition(), DB.bags.columns
    -- fenêtre accrochée par la droite : elle s'élargit vers la gauche, donc on tire dans l'autre sens
    local point = win:GetPoint()
    self.dir = (type(point) == "string" and point:find("RIGHT")) and -1 or 1
end)
grip:SetScript("OnMouseUp", function(self)
    self.x0 = nil
    if DB then CQ.SavePos(win, DB.bags) end
end)
grip:SetScript("OnUpdate", function(self)
    if not self.x0 or Busy() then return end
    local x = GetCursorPosition()
    local step = (SIZE + GAP) * win:GetEffectiveScale()
    local c = math.max(8, math.min(24, self.c0 + math.floor((x - self.x0) * self.dir / step + 0.5)))
    if c ~= DB.bags.columns then
        DB.bags.columns = c
        LayoutAll()
    end
end)
grip:SetScript("OnEnter", function(self)
    Tip(self, T("Largeur des sacs", "Bag width"), 1, 0.82, 0)
    GameTooltip:AddLine(T("Tirer : plus ou moins de cases par ligne.", "Drag: more or fewer slots per row."), 1, 1, 1)
    GameTooltip:Show()
end)
grip:SetScript("OnLeave", TipHide)

sortBtn:SetScript("OnClick", function()
    if Busy() then
        Print(T("Pas de tri en combat.", "No sorting in combat."))
        return
    end
    if Box.SortBags then Box.SortBags() end
end)

------------------------------------------------------------------ suivre les sacs du jeu
-- Les sacs du jeu sont rangés dans un cadre caché : ils s'ouvrent et se ferment toujours (le jeu garde
-- son état), mais ne se voient plus. Notre fenêtre se montre quand un de ces sacs est ouvert.
local hidden = CreateFrame("Frame")
hidden:Hide()
local moved = {}             -- cadre du jeu -> son parent d'origine

local function GameBagFrames()
    local list = {}
    for i = 1, 6 do
        local f = _G["ContainerFrame" .. i]
        if f then list[#list + 1] = f end
    end
    if ContainerFrameCombinedBags then list[#list + 1] = ContainerFrameCombinedBags end
    return list
end

local function GameBagsOpen()
    if IsBagOpen then
        for bag = 0, LAST do
            if IsBagOpen(bag) then return true end
        end
        return false
    end
    for _, f in ipairs(GameBagFrames()) do
        if f:IsShown() then return true end
    end
    return false
end

local syncing = false
local function Sync()
    local want = Active() and GameBagsOpen()
    if want and not win:IsShown() then
        if pending then Layout() end
        win:Show()
    elseif not want and win:IsShown() then
        syncing = true
        win:Hide()
        syncing = false
    end
end

-- on (re)range les sacs du jeu : cachés si notre fenêtre est active, remis à leur place sinon
local function ApplyBags()
    if not DB then return end
    if Busy() then pending = true return end
    local active = Active()
    for _, f in ipairs(GameBagFrames()) do
        if active and not moved[f] then
            moved[f] = f:GetParent() or UIParent
            f:SetParent(hidden)
        elseif not active and moved[f] then
            f:SetParent(moved[f])
            moved[f] = nil
        end
    end
    CQ.ApplyPos(win, DB.bags)
    GroupBtnText()
    OrderBtnText()
    LayoutAll()
    Sync()
end

win:SetScript("OnShow", function()
    -- les « nouveaux » sont oubliés à la fermeture : on replace les cases si besoin
    if main.sig and DB and main.sig ~= GroupSig(main) then safe("sacs", Layout, main) else Refresh() end
end)
-- fermer notre fenêtre (X, Échap) ferme aussi les sacs du jeu, pour que les deux restent d'accord
-- lueur « nouvel objet » du jeu : vue à l'ouverture, oubliée à la fermeture (plus besoin de survoler
-- chaque case pour l'éteindre)
local function ClearNewItems()
    if C_NewItems and C_NewItems.ClearAll then pcall(C_NewItems.ClearAll) end
    for _, list in pairs(buttons) do
        for _, b in pairs(list) do
            for _, k in ipairs({ "NewItemTexture", "BattlepayItemTexture" }) do
                local tex = b[k]
                if type(tex) == "table" and tex.Hide then tex:Hide() end
            end
            for _, k in ipairs({ "flashAnim", "newitemglowAnim" }) do
                local anim = b[k]
                if type(anim) == "table" and anim.Stop then anim:Stop() end
            end
        end
    end
end

win:SetScript("OnHide", function()
    ClearNewItems()
    CQ.HideUse()
    if syncing then return end
    searchBox:ClearFocus()
    if Active() and GameBagsOpen() and CloseAllBags then CloseAllBags() end
end)

local function Hooked()
    if not Active() then return end
    Sync()
    C_Timer.After(0, function() safe("sacs", Sync) end)     -- ce que le jeu ouvre un peu plus tard
end
for _, name in ipairs({ "OpenAllBags", "CloseAllBags", "ToggleAllBags", "OpenBackpack", "CloseBackpack",
                        "ToggleBackpack", "OpenBag", "CloseBag", "ToggleBag" }) do
    if type(_G[name]) == "function" then hooksecurefunc(name, Hooked) end
end

------------------------------------------------------------------ la banque
-- Chez le banquier : la banque s'ouvre dans une fenêtre du même style, à gauche des sacs. La fenêtre du
-- jeu reste ouverte (sinon le jeu ferme la banque) mais devient invisible et minuscule, pour ne gêner
-- aucun clic ; elle revient telle quelle quand ChillQuest ne s'occupe plus des sacs.
local function BankBags()
    local E = Enum and Enum.BagIndex
    local list = {}
    if E and E.CharacterBankTab_1 then                         -- banque par onglets (client récent)
        -- Forever (relevé du 20/12) : la grande case de la banque (-1, 32 places) existe AUSSI, et les
        -- « onglets » sont en fait les sacs de la banque (6, 7...) : on prend les deux
        local main = E.Bank or BANK_CONTAINER or -1
        if NumSlots(main) > 0 then list[1] = main end
        for i = 1, 8 do
            local id = E["CharacterBankTab_" .. i]
            if id and NumSlots(id) > 0 then list[#list + 1] = id end
        end
    else                                                       -- banque classique : la banque + ses sacs
        list[1] = (E and E.Bank) or BANK_CONTAINER or -1
        local first = (NUM_BAG_SLOTS or 4) + (NUM_REAGENTBAG_SLOTS or 0) + 1
        for i = 0, (NUM_BANKBAGSLOTS or 7) - 1 do
            if NumSlots(first + i) > 0 then list[#list + 1] = first + i end
        end
    end
    return list
end
CQ.BankBags = BankBags                 -- aussi pour l'inventaire des personnages (Alts.lua)

-- la banque de compte (commune à tous les personnages, clients récents) : ses onglets achetés.
-- Pas sûr que Forever l'ait : sans elle, la liste est vide et le bouton « Compte » ne se montre pas.
local function AccountBags()
    local E = Enum and Enum.BagIndex
    local list = {}
    if not E then return list end
    for i = 1, 8 do
        local id = E["AccountBankTab_" .. i]
        if id and NumSlots(id) > 0 then list[#list + 1] = id end
    end
    return list
end
CQ.AccountBags = AccountBags

-- relevé de la banque de ce client (vu le 20/12 : Forever annonce les onglets ; on regarde ce qu'il sait
-- vraiment faire pour les emplacements de sacs et les achats), écrit dans la sauvegarde
local function BankDiag()
    local E = Enum and Enum.BagIndex or {}
    local d = { tabs = {}, classic = {}, cbank = {}, globals = {} }
    for i = 1, 8 do
        local id = E["CharacterBankTab_" .. i]
        if id then d.tabs[i] = id .. "=" .. NumSlots(id) end
    end
    local first = (NUM_BAG_SLOTS or 4) + (NUM_REAGENTBAG_SLOTS or 0) + 1
    for _, id in ipairs({ E.Bank or BANK_CONTAINER or -1, first, first + 1, first + 2, first + 3, first + 4, first + 5, first + 6 }) do
        d.classic[#d.classic + 1] = id .. "=" .. NumSlots(id)
    end
    if C_Bank then for k, v in pairs(C_Bank) do if type(v) == "function" then d.cbank[#d.cbank + 1] = k end end end
    table.sort(d.cbank)
    for _, n in ipairs({ "GetNumBankSlots", "GetBankSlotCost", "PurchaseSlot", "PickupBagFromSlot", "NUM_BANKBAGSLOTS",
                         "BankFrame", "BankSlotsFrame", "BankFramePurchaseButton", "BankPanel" }) do
        d.globals[n] = type(_G[n])
    end
    if GetNumBankSlots then local ok, n, full = pcall(GetNumBankSlots) d.numBankSlots = tostring(n) .. "/" .. tostring(full) end
    if C_Bank and C_Bank.CanPurchaseBankTab and Enum and Enum.BankType then
        local ok, v = pcall(C_Bank.CanPurchaseBankTab, Enum.BankType.Character)
        d.canBuyTab = tostring(v)
    end
    if C_Bank and C_Bank.FetchNextPurchasableBankTabData and Enum and Enum.BankType then
        local ok, t = pcall(C_Bank.FetchNextPurchasableBankTabData, Enum.BankType.Character)
        d.nextTabCost = ok and type(t) == "table" and tostring(t.tabCost) or tostring(t)
    end
    -- la banque de compte (21/12) : ses onglets et ce que le jeu en dit
    d.account = {}
    for i = 1, 8 do
        local id = E["AccountBankTab_" .. i]
        if id then d.account[i] = id .. "=" .. NumSlots(id) end
    end
    if Enum and Enum.BankType then
        d.bankTypes = {}
        for k, v in pairs(Enum.BankType) do d.bankTypes[#d.bankTypes + 1] = k .. "=" .. tostring(v) end
        table.sort(d.bankTypes)
        local acc = Enum.BankType.Account
        if acc ~= nil and C_Bank then
            if C_Bank.CanViewBank then local ok, v = pcall(C_Bank.CanViewBank, acc) d.canViewAccount = tostring(v) end
            if C_Bank.FetchPurchasedBankTabIDs then
                local ok, ids = pcall(C_Bank.FetchPurchasedBankTabIDs, acc)
                if ok and type(ids) == "table" then
                    d.accountTabs = {}
                    for _, id in ipairs(ids) do d.accountTabs[#d.accountTabs + 1] = id .. "=" .. NumSlots(id) end
                end
            end
        end
    end
    DB.bags.bankDiag = d
end

local bankWin = CreateFrame("Frame", "ChillQuestBank", UIParent)
bankWin:SetFrameStrata("HIGH")
bankWin:SetToplevel(true)
bankWin:SetClampedToScreen(true)
bankWin:EnableMouse(true)
bankWin.bg = bankWin:CreateTexture(nil, "BACKGROUND")
bankWin.bg:SetAllPoints()
bankWin.bg:SetColorTexture(0.05, 0.05, 0.07, 0.92)
bankWin:SetPoint("BOTTOMRIGHT", win, "BOTTOMLEFT", -8, 0)
-- la banque se déplace seule (demandé le 21/12) : glisser la pose où tu veux, et elle y reste ;
-- Maj + clic droit : elle revient collée à gauche des sacs
local function BankNextToBags()
    bankWin:ClearAllPoints()
    bankWin:SetPoint("BOTTOMRIGHT", win, "BOTTOMLEFT", -8, 0)
end
bankWin:SetMovable(true)
bankWin:RegisterForDrag("LeftButton")
bankWin:SetScript("OnDragStart", function(self) if not Busy() then self:StartMoving() end end)
bankWin:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if DB then
        DB.bags.bankPos = DB.bags.bankPos or {}
        CQ.SavePos(self, DB.bags.bankPos)
    end
end)
bankWin:SetScript("OnMouseUp", function(self, button)
    if button == "RightButton" and IsShiftKeyDown and IsShiftKeyDown() and DB then
        DB.bags.bankPos = nil
        BankNextToBags()
    end
end)
local function PlaceBank()
    if DB and DB.bags.bankPos and DB.bags.bankPos.point then CQ.ApplyPos(bankWin, DB.bags.bankPos) else BankNextToBags() end
end
bankWin:Hide()
table.insert(UISpecialFrames, "ChillQuestBank")
CQ.Skin(bankWin, true)
bankWin.title = bankWin:CreateFontString(nil, "OVERLAY")
bankWin.title:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
bankWin.title:SetTextColor(1, 0.82, 0)
bankWin.title:SetPoint("TOPLEFT", PAD, -9)
SetL(bankWin.title, "Banque", "Bank")
local bankSort = CQ.MakeButton(bankWin, "Trier", "Sort", 60, 0.23, 0.44, 0.83)
bankSort:SetPoint("RIGHT", bankWin.closeX, "LEFT", -2, 0)
-- banque du personnage ou banque de compte (bouton « Compte » / « Personnage », 21/12)
local bankMode = "char"
local function CurBank() if bankMode == "account" then return AccountBags() end return BankBags() end
CQ.CurBankBags = CurBank
bankSort:SetScript("OnClick", function()
    if Busy() then Print(T("Pas de tri en combat.", "No sorting in combat.")) return end
    if bankMode == "account" then
        if Box.SortAccountBankBags then Box.SortAccountBankBags() end
    elseif Box.SortBankBags then Box.SortBankBags() end
end)
bankView = NewView(bankWin, CurBank, false, BANK_TOP)

-- la recherche de la banque : la même que celle des sacs (taper dans l'une remplit l'autre)
local bankSearch = CreateFrame("EditBox", "ChillQuestBankSearch", bankWin, "InputBoxTemplate")
bankSearch:SetHeight(20)
bankSearch:SetPoint("TOPLEFT", PAD + 6, -58)
bankSearch:SetPoint("TOPRIGHT", -PAD - 98, -58)
bankSearch:SetAutoFocus(false)
bankSearch.hint = bankSearch:CreateFontString(nil, "OVERLAY")
bankSearch.hint:SetFont(STANDARD_TEXT_FONT, 11, "")
bankSearch.hint:SetTextColor(0.55, 0.55, 0.55)
bankSearch.hint:SetPoint("LEFT", 2, 0)
SetL(bankSearch.hint, "Rechercher dans la banque...", "Search the bank...")
bankSearch:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
bankSearch:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
bankSearch:SetScript("OnTextChanged", function(self)
    local t = self:GetText() or ""
    self.hint:SetShown(t == "")
    if t == search then return end
    search = t
    if searchBox:GetText() ~= t then searchBox:SetText(t) end
    searchBox.hint:SetShown(t == "")
    RefreshAll()
    if CQ.UpdateElsewhere then CQ.UpdateElsewhere() end
end)
CQ.SyncBankSearch = function(t)
    if (bankSearch:GetText() or "") ~= t then bankSearch:SetText(t) end
    bankSearch.hint:SetShown(t == "")
end

local bankModeBtn = CQ.MakeButton(bankWin, "Compte", "Warband", 90, 0.35, 0.25, 0.5)
bankModeBtn:SetPoint("TOPRIGHT", -PAD, -57)
bankModeBtn:Hide()
local UpdateBankBagBarLater                                    -- (plus bas)
local function SetBankMode(mode)
    bankMode = (mode == "account" and #AccountBags() > 0) and "account" or "char"
    local acc = bankMode == "account"
    SetL(bankWin.title, acc and "Banque de compte" or "Banque", acc and "Warband bank" or "Bank")
    SetL(bankModeBtn.txt, acc and "Personnage" or "Compte", acc and "Character" or "Warband")
    if bankWin:IsShown() then
        Layout(bankView)
        if UpdateBankBagBarLater then UpdateBankBagBarLater() end
    end
end
CQ.SetBankMode = SetBankMode
CQ.BankMode = function() return bankMode end
bankModeBtn:SetScript("OnClick", function()
    if Busy() then Print(T("Pas en combat.", "Not in combat.")) return end
    SetBankMode(bankMode == "account" and "char" or "account")
end)
bankModeBtn:SetScript("OnEnter", function(self)
    if bankMode == "account" then
        Tip(self, T("Voir la banque du personnage", "Show the character bank"), 1, 0.82, 0)
    else
        Tip(self, T("Voir la banque de compte", "Show the warband bank"), 1, 0.82, 0)
        GameTooltip:AddLine(T("La banque commune à tous tes personnages. Déposer et Retirer y travaillent aussi quand elle est affichée.",
            "The bank shared by all your characters. Deposit and Withdraw work on it too while it is shown."), 1, 1, 1, true)
    end
    GameTooltip:Show()
end)
bankModeBtn:SetScript("OnLeave", TipHide)

------------------------------------------------------------------ déposer / retirer par groupe
-- « Déposer » : les objets d'un groupe passent des sacs à la banque ; « Retirer » : l'inverse. Chaque
-- objet est pris puis posé sur une case (comme à la souris) : jamais « utilisé », même si la banque se
-- ferme en route. D'abord sur une pile pas pleine du même objet, sinon sur une case libre d'un sac qui
-- l'accepte (sac d'herbes pour les herbes...). Quelques objets à la fois, puis une petite pause le temps
-- que le jeu confirme. Jamais : la pierre de foyer, les objets verrouillés (cadenas), les objets bloqués.
-- Une pile que le jeu refuse de combiner (objets venus d'un autre royaume) n'est plus visée.
local BANK_KINDS = {
    { "all", "Tout (sauf quêtes et consommables)", "All (except quests and consumables)" },
    { "trade", "Métiers", "Trade goods" },
    { "gear", "Équipement", "Equipment" },
    { "use", "Consommables", "Consumables" },
    { "misc", "Divers", "Miscellaneous" },
    { "quest", "Quêtes", "Quests" },
}
local HEARTHSTONE = 6948
local MOVE_BATCH, MOVE_PAUSE, MOVE_STEPS = 8, 0.4, 80
local bankOpen = false

local function KindMatch(kind, group)
    if kind == "all" then return group == "gear" or group == "trade" or group == "misc" end
    if kind == "quest" and (group == "start" or group == "old") then return true end
    return group == kind
end
local function BagBags() local l = {} for bag = 0, LAST do l[#l + 1] = bag end return l end
local function MaxStack(id)
    local n = id and C_Item and C_Item.GetItemInfo and select(8, C_Item.GetItemInfo(id))
    return type(n) == "number" and n or 1
end
local function Family(id)
    local f = C_Item and C_Item.GetItemFamily and C_Item.GetItemFamily(id)
    return type(f) == "number" and f or 0
end
-- ce sac peut-il prendre cet objet ? (sac ordinaire, ou sac spécial de la bonne famille)
local function Accepts(bag, id, group)
    if REAGENT_BAG and bag == REAGENT_BAG then return group == "trade" end
    local _, family
    if Box.GetContainerNumFreeSlots then _, family = Box.GetContainerNumFreeSlots(bag) end   -- (corrigé le 24/12 : « a and f() » ne gardait que le 1er résultat)
    if type(family) ~= "number" or family == 0 then return true end
    local f = C_Item and C_Item.GetItemFamily and C_Item.GetItemFamily(id)
    return type(f) == "number" and bit and bit.band and bit.band(f, family) ~= 0 or false
end

local moving
local function MoveDone(msg)
    moving = nil
    if msg then Print(msg) end
end
local function MoveStep()
    local m = moving
    if not m then return end
    if not bankOpen or Busy() then return MoveDone(T("Rangement arrêté.", "Moving stopped.")) end
    m.steps = m.steps + 1
    -- ce qui n'a pas bougé au tour d'avant : le jeu a refusé, on ne vise plus cette case
    for _, p in ipairs(m.last) do
        local now = SlotInfo(p.sb, p.ss)
        if now and now.itemID == p.id and (now.stackCount or 1) == p.count then
            if p.merge then
                m.noMerge[p.tb .. ":" .. p.ts] = true
            else
                -- vu en jeu le 22/12 : « Cet objet ne peut pas aller dans ce sac » à chaque objet, rien déposé :
                -- un sac de la banque qui n'accepte pas cet objet (sac spécial que le jeu n'annonce pas comme
                -- tel). On n'y vise plus ce genre d'objet, et l'objet est réessayé ailleurs (3 fois au plus).
                local r = m.reject[p.tb] or {}
                m.reject[p.tb] = r
                r[p.id] = true
                if Family(p.id) == 0 then r.plain = true end
                local k = p.sb .. ":" .. p.ss
                m.tries[k] = (m.tries[k] or 0) + 1
                if m.tries[k] >= 3 then m.failed[k] = true end
            end
        else
            m.moved = m.moved + 1
        end
    end
    m.last = {}
    -- cases d'arrivée : piles pas pleines (par objet) et cases libres
    local partial, empty, used = {}, {}, {}
    for _, bag in ipairs(m.to()) do
        for slot = 1, NumSlots(bag) do
            local info = SlotInfo(bag, slot)
            if not info then
                empty[#empty + 1] = { bag = bag, slot = slot }
            elseif not info.isLocked and not m.noMerge[bag .. ":" .. slot]
                and (info.stackCount or 1) < MaxStack(info.itemID) then
                partial[info.itemID] = partial[info.itemID] or {}
                table.insert(partial[info.itemID], { bag = bag, slot = slot })
            end
        end
    end
    -- les sacs ordinaires d'abord, les sacs spéciaux (herbes, carquois...) ensuite
    local plainBag = {}
    for _, t in ipairs(empty) do
        if plainBag[t.bag] == nil then
            local _, family
            if Box.GetContainerNumFreeSlots then _, family = Box.GetContainerNumFreeSlots(t.bag) end   -- (corrigé le 24/12 : « a and f() » ne gardait que le 1er résultat)
            plainBag[t.bag] = not (type(family) == "number" and family ~= 0)
        end
    end
    for i, t in ipairs(empty) do t.i = i end
    table.sort(empty, function(a, b)
        if plainBag[a.bag] ~= plainBag[b.bag] then return plainBag[a.bag] end
        return a.i < b.i
    end)
    local function Rejects(bag, id)
        local r = m.reject[bag]
        return r and (r[id] or (r.plain and Family(id) == 0)) or false
    end
    local left = 0
    for _, bag in ipairs(m.from()) do
        for slot = 1, NumSlots(bag) do
            local info = SlotInfo(bag, slot)
            local id = info and info.itemID
            -- vider un sac : tout part, même la pierre de foyer et les objets gardés
            if id and (m.emptying or (id ~= HEARTHSTONE and not (CQ.IsKept and CQ.IsKept(id))
                and KindMatch(m.kind, ItemGroup(bag, slot, info)))) and not m.failed[bag .. ":" .. slot] then
                if info.isLocked or #m.last >= MOVE_BATCH then
                    left = left + 1
                else
                    local group, target, merge = ItemGroup(bag, slot, info), nil, false
                    for _, t in ipairs(partial[id] or {}) do
                        if not used[t.bag .. ":" .. t.slot] then target, merge = t, true break end
                    end
                    if not target then
                        for _, t in ipairs(empty) do
                            if not used[t.bag .. ":" .. t.slot] and not Rejects(t.bag, id) and Accepts(t.bag, id, group) then
                                target = t break
                            end
                        end
                    end
                    if target then
                        Box.PickupContainerItem(bag, slot)
                        if CursorHasItem and CursorHasItem() then
                            Box.PickupContainerItem(target.bag, target.slot)
                            if CursorHasItem() and ClearCursor then ClearCursor() end      -- refusé : il revient
                            used[target.bag .. ":" .. target.slot] = true
                            table.insert(m.last, { sb = bag, ss = slot, id = id, count = info.stackCount or 1,
                                                   tb = target.bag, ts = target.slot, merge = merge })
                        end
                    else
                        m.full = m.full + 1
                    end
                end
            end
        end
    end
    if (#m.last > 0 or left > 0) and m.steps < MOVE_STEPS then
        C_Timer.After(MOVE_PAUSE, function() safe("banque", MoveStep) end)
        return
    end
    if m.emptying then
        local rest = 0
        for slot = 1, NumSlots(m.emptying) do if SlotInfo(m.emptying, slot) then rest = rest + 1 end end
        if rest == 0 then
            return MoveDone(T("Sac vidé : tu peux le changer.", "Bag emptied: you can swap it now."))
        end
        return MoveDone(string.format(T("%d objet(s) restent dans le sac : pas de place ailleurs à la banque.",
            "%d item(s) left in the bag: no room elsewhere in the bank."), rest))
    end
    local msg = string.format(m.deposit and T("%d objet(s) déposé(s) à la banque.", "%d item(s) deposited in the bank.")
        or T("%d objet(s) retiré(s) de la banque.", "%d item(s) taken from the bank."), m.moved)
    if m.full > 0 then
        msg = msg .. " " .. (m.deposit and T("Plus de place à la banque pour le reste.", "No more room in the bank for the rest.")
            or T("Plus de place dans les sacs pour le reste.", "No more room in the bags for the rest."))
    end
    MoveDone(msg)
end
local function StartMove(deposit, kind)
    if Busy() then Print(T("Pas en combat.", "Not in combat.")) return end
    if not bankOpen or moving then return end
    moving = { deposit = deposit, kind = kind, steps = 0, moved = 0, full = 0, last = {}, noMerge = {}, failed = {},
               reject = {}, tries = {},
               from = deposit and BagBags or CurBank, to = deposit and CurBank or BagBags }
    MoveStep()
end
CQ.BankMove = StartMove
-- vider un sac de la banque dans les places libres des autres (pour pouvoir le changer, demandé le 01/01)
CQ.BankEmptyBag = function(bag)
    if Busy() then Print(T("Pas en combat.", "Not in combat.")) return end
    if not bankOpen or moving then return end
    moving = { emptying = bag, steps = 0, moved = 0, full = 0, last = {}, noMerge = {}, failed = {},
               reject = {}, tries = {},
               from = function() return { bag } end,
               to = function()
                   local l = {}
                   for _, other in ipairs(CurBank()) do if other ~= bag then l[#l + 1] = other end end
                   return l
               end }
    MoveStep()
end

-- les deux boutons et leur petite liste
local function KindMenu(btn, deposit)
    local list = CreateFrame("Frame", nil, btn)
    list:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, -2)
    list:SetSize(284, #BANK_KINDS * 21 + 4)
    list.bg = list:CreateTexture(nil, "BACKGROUND")
    list.bg:SetAllPoints()
    list.bg:SetColorTexture(0.05, 0.05, 0.07, 0.97)
    list:EnableMouse(true)
    list:Hide()
    for i, k in ipairs(BANK_KINDS) do
        local it = CQ.MakeButton(list, k[2], k[3], 280, 0.15, 0.15, 0.18)
        it:SetHeight(20)
        it:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 21)
        it:SetScript("OnClick", function() list:Hide() StartMove(deposit, k[1]) end)
    end
    btn:SetScript("OnClick", function()
        if list:IsShown() then list:Hide() return end
        list:SetFrameLevel(bankWin:GetFrameLevel() + 50)
        list:Show()
    end)
    btn:SetScript("OnHide", function() list:Hide() end)
    btn.list = list
end
local bankPut = CQ.MakeButton(bankWin, "Déposer  v", "Deposit  v", 84, 0.2, 0.5, 0.25)
bankPut:SetPoint("RIGHT", bankSort, "LEFT", -4, 0)
KindMenu(bankPut, true)
bankPut:SetScript("OnEnter", function(self)
    Tip(self, T("Déposer à la banque", "Deposit in the bank"), 1, 0.82, 0)
    GameTooltip:AddLine(T("Choisis un groupe : ses objets passent de tes sacs à la banque. Jamais la pierre de foyer ni les objets verrouillés (cadenas).",
        "Pick a group: its items go from your bags to the bank. Never the hearthstone or locked items (padlock)."), 1, 1, 1, true)
    GameTooltip:Show()
end)
bankPut:SetScript("OnLeave", TipHide)
local bankTake = CQ.MakeButton(bankWin, "Retirer  v", "Withdraw  v", 84, 0.5, 0.35, 0.15)
bankTake:SetPoint("RIGHT", bankPut, "LEFT", -4, 0)
KindMenu(bankTake, false)
bankTake:SetScript("OnEnter", function(self)
    Tip(self, T("Retirer de la banque", "Take from the bank"), 1, 0.82, 0)
    GameTooltip:AddLine(T("Choisis un groupe : ses objets passent de la banque à tes sacs.",
        "Pick a group: its items go from the bank to your bags."), 1, 1, 1, true)
    GameTooltip:Show()
end)
bankTake:SetScript("OnLeave", TipHide)

------------------------------------------------------------------ emplacements de sacs de la banque
-- Comme dans la fenêtre du jeu : une icône par emplacement de sac de la banque. Sac posé : ses places
-- libres ; clic = le prendre en main (pour le changer ou le retirer) ; lâcher un sac dessus = l'équiper.
-- Emplacement pas encore acheté : grisé ; le prochain s'achète d'un clic (le jeu demande confirmation).
local bankBagBar = {}
-- Deux façons selon le client : banque classique (GetNumBankSlots, PurchaseSlot) ou « onglets »
-- (C_Bank : sur Forever, les onglets sont les emplacements de sacs de la banque, relevé du 20/12)
local function BankChar() return Enum and Enum.BankType and Enum.BankType.Character end
local function TabApi() return BankTabs() and C_Bank and C_Bank.FetchNumPurchasedBankTabs and BankChar() ~= nil end
local function BankBagIds()
    local l = {}
    if BankTabs() then
        local E = Enum.BagIndex
        local max = TabApi() and C_Bank.FetchMaxNumBankTabs and C_Bank.FetchMaxNumBankTabs(BankChar())
        for i = 1, 8 do
            local id = E["CharacterBankTab_" .. i]
            if id and (type(max) ~= "number" or i <= max) then l[#l + 1] = id end
        end
        return l
    end
    local first = (NUM_BAG_SLOTS or 4) + (NUM_REAGENTBAG_SLOTS or 0) + 1
    for i = 0, (NUM_BANKBAGSLOTS or 7) - 1 do l[#l + 1] = first + i end
    return l
end
local function Bought()
    local n
    if TabApi() then n = C_Bank.FetchNumPurchasedBankTabs(BankChar())
    else n = GetNumBankSlots and GetNumBankSlots() end
    return type(n) == "number" and n or 0
end
local function SlotCost()
    if TabApi() then
        local d = C_Bank.FetchNextPurchasableBankTabData and C_Bank.FetchNextPurchasableBankTabData(BankChar())
        return type(d) == "table" and type(d.tabCost) == "number" and d.tabCost or nil
    end
    local c = GetBankSlotCost and GetBankSlotCost(Bought())
    return type(c) == "number" and c or nil
end
-- notre propre demande de confirmation, avec le prix
if StaticPopupDialogs then
    StaticPopupDialogs.CHILLQUEST_BUY_BANK_SLOT = {
        text = "%s", button1 = YES or "Oui", button2 = NO or "Non",
        OnAccept = function() if PurchaseSlot then PurchaseSlot() end end,
        timeout = 0, whileDead = false, hideOnEscape = true, preferredIndex = 3,
    }
end
local function BuyBankSlot()
    if Busy() then Print(T("Pas en combat.", "Not in combat.")) return end
    if TabApi() then          -- l'achat d'un onglet est réservé aux boutons du jeu (voir TabBuyButton)
        Print(T("Achète-le dans la banque du jeu (désactive les sacs de ChillQuest le temps de l'achat).",
            "Buy it in the game's bank (turn off ChillQuest bags while buying)."))
        return
    end
    local cost = SlotCost()
    if cost and GetMoney and GetMoney() < cost then
        Print(string.format(T("Pas assez d'argent : il faut %s.", "Not enough money: %s needed."), Money(cost)))
        return
    end
    local txt = string.format(T("Acheter un emplacement de sac de banque pour %s ?", "Buy a bank bag slot for %s?"),
        cost and Money(cost) or "?")
    if StaticPopupDialogs and StaticPopupDialogs.CHILLQUEST_BUY_BANK_SLOT and StaticPopup_Show then
        StaticPopup_Show("CHILLQUEST_BUY_BANK_SLOT", txt)
    end
end
CQ.BuyBankSlot = BuyBankSlot

-- case d'équipement d'un sac de banque (protégé : sur certains clients la conversion refuse ces sacs)
local function BankInv(bag)
    local ok, inv = pcall(InvSlot, bag)
    if ok and inv then return inv end
    if C_Bank and C_Bank.BankBagTypeAndIDToInvSlot and BankChar() then
        local ok2, inv2 = pcall(C_Bank.BankBagTypeAndIDToInvSlot, BankChar(), bag)
        if ok2 and type(inv2) == "number" then return inv2 end
    end
end

local function BankBagBtn(i, bag)
    local b = CreateFrame("Button", nil, bankWin)
    b:SetSize(22, 22)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.free = b:CreateFontString(nil, "OVERLAY")
    b.free:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    b.free:SetPoint("BOTTOMRIGHT", 1, -1)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    b.hl:SetBlendMode("ADD")
    b:SetPoint("TOPLEFT", bankWin, "TOPLEFT", PAD + 4 + (i - 1) * 26, -32)
    local function Drop()
        if NoSwapInCombat() then return end
        local inv = BankInv(bag)
        if inv and PutItemInBag then PutItemInBag(inv) end
    end
    b:SetScript("OnReceiveDrag", function() if i <= Bought() then Drop() end end)
    b:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            if i <= Bought() and NumSlots(bag) > 0 then safe("banque", CQ.BankEmptyBag, bag) end
            return
        end
        if i > Bought() then
            if i == Bought() + 1 then BuyBankSlot() end
            return
        end
        if CursorHasItem and CursorHasItem() then Drop() return end
        if NumSlots(bag) > 0 and PickupBagFromSlot and not NoSwapInCombat() then
            local inv = BankInv(bag)
            if inv then PickupBagFromSlot(inv) end
        end
    end)
    b:SetScript("OnEnter", function(self)
        if i > Bought() then
            Tip(self, T("Emplacement de sac à acheter", "Bag slot to buy"), 1, 0.82, 0)
            if i == Bought() + 1 then
                local c = SlotCost()
                if c then GameTooltip:AddLine(string.format(T("Prix : %s", "Price: %s"), Money(c)), 1, 1, 1) end
                GameTooltip:AddLine(T("Clic : l'acheter", "Click: buy it"), 0.6, 0.6, 0.6)
            else
                GameTooltip:AddLine(T("Achète d'abord les emplacements d'avant.", "Buy the previous slots first."), 0.6, 0.6, 0.6)
            end
        elseif NumSlots(bag) == 0 then
            Tip(self, T("Emplacement de sac vide", "Empty bag slot"), 1, 0.82, 0)
            GameTooltip:AddLine(T("Glisse un sac ici pour l'équiper.", "Drag a bag here to equip it."), 1, 1, 1)
        else
            Tip(self, BagName(bag), 1, 0.82, 0)
            GameTooltip:AddLine(string.format(T("%d cases, %d libre(s)", "%d slots, %d free"), NumSlots(bag), BagFree(bag)), 1, 1, 1)
            GameTooltip:AddLine(T("Clic : le prendre en main (pour le changer ou le retirer)", "Click: pick it up (to swap or remove it)"), 0.6, 0.6, 0.6)
            GameTooltip:AddLine(T("Glisser un sac dessus : le remplacer", "Drag a bag onto it: replace it"), 0.6, 0.6, 0.6)
            if NumSlots(bag) > BagFree(bag) then
                GameTooltip:AddLine(T("Clic droit : vider ce sac (pour le changer)", "Right-click: empty this bag (to swap it)"), 0.5, 1, 0.5)
            end
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", TipHide)
    return b
end

-- vu le 01/01 : appeler C_Bank.PurchaseBankTab nous-mêmes est refusé (« ChillQuest a été bloqué »). Le jeu
-- fournit aux addons un modèle de bouton qui ouvre SA confirmation d'achat : il est posé sur
-- l'emplacement à acheter. Ne jamais remplacer son OnClick.
local tabBuy
local function TabBuyButton()
    if tabBuy ~= nil then return tabBuy end
    local ok, b = pcall(CreateFrame, "Button", "ChillQuestBankBuyTab", bankWin, "BankPanelPurchaseButtonScriptTemplate")
    if not (ok and b) then tabBuy = false return false end
    b:SetAttribute("overrideBankType", BankChar())
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnEnter", function(self)
        if CQ.UpdateBankBagBar then CQ.UpdateBankBagBar() end
        local slot = self:IsShown() and self.slot
        local enter = slot and slot:GetScript("OnEnter")
        if enter then enter(slot) end
    end)
    b:SetScript("OnLeave", TipHide)
    tabBuy = b
    return b
end

local function UpdateBankBagBar()
    local bought = Bought()
    for i, bag in ipairs(BankBagIds()) do
        local b = bankBagBar[i]
        if not b then b = BankBagBtn(i, bag) bankBagBar[i] = b end
        b.icon:SetDesaturated(false)
        b.icon:SetVertexColor(1, 1, 1)
        if i > bought then                                          -- pas acheté
            b.icon:SetTexture("Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag")
            b.icon:SetVertexColor(1, 0.3, 0.3)
            b.icon:SetAlpha(i == bought + 1 and 0.9 or 0.35)
            b.free:SetText("")
        elseif NumSlots(bag) == 0 then                              -- acheté, vide
            b.icon:SetTexture("Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag")
            b.icon:SetAlpha(0.6)
            b.free:SetText("")
        else
            b.icon:SetTexture(BagIcon(bag))
            b.icon:SetAlpha(1)
            local free = BagFree(bag)
            b.free:SetText(free)
            b.free:SetTextColor(1, free == 0 and 0.33 or 1, free == 0 and 0.33 or 1)
        end
        b:SetShown(bankMode ~= "account")          -- les emplacements de sacs : ceux du personnage seulement
    end
    local slot = TabApi() and bankMode ~= "account" and bankBagBar[bought + 1]
    local buy = slot and not (CursorHasItem and CursorHasItem()) and TabBuyButton()
    if buy then
        buy.slot = slot
        buy:ClearAllPoints()
        buy:SetAllPoints(slot)
        buy:SetFrameLevel(slot:GetFrameLevel() + 3)
        buy:Show()
    elseif tabBuy then
        tabBuy:Hide()
    end
end
CQ.UpdateBankBagBar = UpdateBankBagBar
UpdateBankBagBarLater = UpdateBankBagBar
CQ.BankBagButton = function(i) return bankBagBar[i] end

local gameBank = { muted = false }
-- la fenêtre de banque du jeu : invisible et minuscule (on = true), ou remise comme avant
local function MuteGameBank(on)
    local f = BankFrame
    if not f then return end
    if on then
        if not gameBank.muted then gameBank.scale = f:GetScale() end
        f:SetAlpha(0)
        f:SetScale(0.001)
        gameBank.muted = true
    elseif gameBank.muted then
        f:SetAlpha(1)
        f:SetScale(gameBank.scale or 1)
        gameBank.muted = false
    end
end
if BankFrame and BankFrame.HookScript then
    BankFrame:HookScript("OnShow", function() if Active() then MuteGameBank(true) end end)
end

local bankClosing = false
local function CloseBank()
    local close = (C_Bank and C_Bank.CloseBankFrame) or CloseBankFrame
    if close then pcall(close) end
end
bankWin:SetScript("OnHide", function()
    ClearNewItems()
    CQ.HideUse()
    if not bankClosing then CloseBank() end
end)
bankWin:SetScript("OnShow", function() PlaceBank() Refresh(bankView) end)

On("BANKFRAME_OPENED", function()
    bankOpen = true
    SetBankOpenNow(true)
    CQ.UpdateElsewhere()
    if DB then safe("banque", BankDiag) end
    if not Active() then return end
    MuteGameBank(true)
    bankWin:SetScale(DB.bags.scale or 1)
    bankMode = "char"
    SetBankMode("char")
    bankModeBtn:SetShown(#AccountBags() > 0)
    CQ.SyncBankSearch(search)
    bankWin:Show()
    Layout(bankView)
    UpdateBankBagBar()
end)
On("BANKFRAME_CLOSED", function()
    bankOpen = false
    SetBankOpenNow(false)
    CQ.UpdateElsewhere()
    bankClosing = true
    bankWin:Hide()
    bankClosing = false
    MuteGameBank(false)
end)
On("PLAYERBANKSLOTS_CHANGED", function() if bankWin:IsShown() then Layout(bankView) UpdateBankBagBar() end end)
On("PLAYERBANKBAGSLOTS_CHANGED", function() if bankWin:IsShown() then Layout(bankView) UpdateBankBagBar() end end)
-- banque à onglets (vu le 01/01 : après un achat, le bouton restait sur la case achetée)
for _, event in ipairs({ "BANK_TABS_CHANGED", "PLAYER_MONEY", "BAG_UPDATE_DELAYED", "CURSOR_CHANGED" }) do
    On(event, function() if bankWin:IsShown() then UpdateBankBagBar() end end)
end

------------------------------------------------------------------ événements
On("PLAYER_LOGIN", function() ApplyBags() end)
On("PLAYER_REGEN_ENABLED", function()
    if pending then ApplyBags() end
end)
On("BAG_UPDATE_DELAYED", function()
    if not Active() then return end
    -- un sac posé ou retiré change le nombre de cases
    -- (on compare au total de TOUS les sacs : un sac caché ne doit pas tout recalculer à chaque fois)
    -- en groupes, un objet qui bouge peut changer de groupe : on replace tout (hors combat)
    local n = 0
    for bag = 0, LAST do n = n + NumSlots(bag) end
    if n ~= win.cqAllSlots or GroupSig(main) ~= main.sig then Layout(main) else Refresh(main) end
    if bankWin:IsShown() then
        if GroupSig(bankView) ~= bankView.sig then Layout(bankView) else Refresh(bankView) end
        UpdateBankBagBar()
    end
    if bankOpen and CQ.AltsSave then CQ.AltsSave() end       -- la banque de compte a pu changer
end)
On("BAG_CONTAINER_UPDATE", function() if Active() then LayoutAll() end end)
On("ITEM_LOCK_CHANGED", function(bag, slot)
    if not (bag and slot) then return end
    for _, v in ipairs({ main, bankView }) do
        local b = v.win:IsShown() and v.buttons[bag] and v.buttons[bag][slot]
        if b then UpdateButton(b) end
    end
end)
On("BAG_UPDATE_COOLDOWN", function()
    if not win:IsShown() then return end
    for bag, list in pairs(buttons) do
        for slot, b in pairs(list) do if b:IsShown() then UpdateCooldown(b, bag, slot) end end
    end
end)
On("QUEST_ACCEPTED", function() CQ.BagsForgetQuests() RefreshAll() end)
On("QUEST_REMOVED", function() CQ.BagsForgetQuests() RefreshAll() end)
On("QUEST_LOG_UPDATE", function() CQ.BagsForgetQuests() end)
On("UNIT_QUEST_LOG_CHANGED", function(unit) if unit == "player" then RefreshAll() end end)   -- pas les autres du groupe
On("PLAYER_EQUIPMENT_CHANGED", function() RefreshAll() end)       -- la flèche « mieux que porté » change
On("PLAYER_MONEY", function() if win:IsShown() then UpdateFooter() end end)
CQ.OnLanguage(function() if win:IsShown() then UpdateFooter() end end)   -- aussi : réglage « pièces »

------------------------------------------------------------------ commande
-- /chill sacs debug : ce qui est dessiné sur une case vide et une case pleine (pour chercher un défaut
-- d'affichage) ; écrit dans la discussion et gardé dans ChillQuestDB.bagsDebug (lu après /reload)
local function DescribeButton(b, title, out)
    out[#out + 1] = title
    local names = {}
    for k, v in pairs(b) do
        if type(k) == "string" and type(v) == "table" and v.GetObjectType then names[v] = k end
    end
    local function Describe(r, depth)
        local ok, shown = pcall(r.IsShown, r)
        if not (ok and shown) then return end
        local kind = r:GetObjectType()
        local line = string.rep("  ", depth) .. kind .. " " .. (names[r] or r:GetName() or "?")
        if kind == "Texture" then
            local atlas = r.GetAtlas and r:GetAtlas()
            local tex = r.GetTexture and r:GetTexture()
            local layer, sub = r:GetDrawLayer()
            local cr, cg, cb, ca = r:GetVertexColor()
            line = line .. string.format(" [%s] %s %s/%s a=%.2f c=%.2f,%.2f,%.2f", tostring(atlas or tex),
                r.GetBlendMode and r:GetBlendMode() or "", tostring(layer), tostring(sub), r:GetAlpha(), cr or 0, cg or 0, cb or 0)
        end
        out[#out + 1] = line
        if r.GetRegions and kind ~= "Texture" and depth > 0 then
            for _, sub in ipairs({ r:GetRegions() }) do Describe(sub, depth + 1) end
        end
        if r.GetChildren then
            for _, ch in ipairs({ r:GetChildren() }) do Describe(ch, depth + 1) end
        end
    end
    for _, sub in ipairs({ b:GetRegions() }) do Describe(sub, 1) end
    for _, ch in ipairs({ b:GetChildren() }) do Describe(ch, 1) end
    local n, p, h = b.GetNormalTexture and b:GetNormalTexture(), b.GetPushedTexture and b:GetPushedTexture(),
        b.GetHighlightTexture and b:GetHighlightTexture()
    out[#out + 1] = "  normal=" .. tostring(n and (n:GetAtlas() or n:GetTexture())) .. " pushed=" .. tostring(p and (p:GetAtlas() or p:GetTexture()))
        .. " highlight=" .. tostring(h and (h:GetAtlas() or h:GetTexture()))
    if b.GetChecked then out[#out + 1] = "  checked=" .. tostring(b:GetChecked()) end
end

local function DebugBags()
    if not win:IsShown() then
        Print(T("Ouvre d'abord les sacs, puis retape /chill sacs debug.", "Open the bags first, then type /chill bags debug again."))
        return
    end
    local empty, full
    for bag = 0, LAST do
        for _, b in ipairs(buttons[bag] or {}) do
            if b:IsShown() then
                if b.cqInfo then full = full or b else empty = empty or b end
            end
        end
    end
    local out = { "ChillQuest " .. tostring(GetAddOnMetadata and GetAddOnMetadata("ChillQuest", "Version") or "")
        .. " / " .. tostring(GetBuildInfo and select(1, GetBuildInfo())) }
    if empty then DescribeButton(empty, "CASE VIDE", out) end
    if full then DescribeButton(full, "CASE PLEINE", out) end
    -- chaque sac (famille : 0 ordinaire, 32 herbes...) et les objets de métier : famille, composant d'artisanat ?
    out[#out + 1] = "SACS (n° nom libres/places famille)"
    for bag = 0, LAST do
        local free, family
        if Box.GetContainerNumFreeSlots then free, family = Box.GetContainerNumFreeSlots(bag) end
        out[#out + 1] = string.format("  %d %s %s/%d fam=%s%s", bag, tostring(Box.GetBagName and Box.GetBagName(bag)),
            tostring(free), NumSlots(bag), tostring(family), bag == REAGENT_BAG and " (emplacement composants)" or "")
    end
    out[#out + 1] = "OBJETS DE MÉTIER (sac:case nom famille composant?)"
    for bag = 0, LAST do
        for slot = 1, NumSlots(bag) do
            local info = SlotInfo(bag, slot)
            if info and info.itemID and (bag == REAGENT_BAG or GroupOf(bag, slot, info) == "trade") then
                local fam = C_Item and C_Item.GetItemFamily and C_Item.GetItemFamily(info.itemID)
                local reagent = C_Item and C_Item.GetItemInfo and select(17, C_Item.GetItemInfo(info.itemID))
                local name = C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(info.itemID)
                out[#out + 1] = string.format("  %d:%d %s (%d) fam=%s composant=%s", bag, slot, tostring(name),
                    info.itemID, tostring(fam), tostring(reagent))
            end
        end
    end
    DB.bagsDebug = out
    for _, l in ipairs(out) do Print(l) end
    Print(T("|cffffd100C'est noté. Tape /reload pour l'enregistrer.|r",
            "|cffffd100Saved. Type /reload to write it to disk.|r"))
end

-- /chill sacs : ouvrir / fermer ; on / off ; colonnes N ; taille N ; reset ; debug
local function BagsCommand(arg)
    arg = arg or ""
    local word, num = arg:match("^(%S*)%s*(.-)$")
    num = tonumber(num)
    if CQ.AddOnLoaded("Baganator") then
        Print(T("Baganator est encore chargé : ChillQuest lui laisse les sacs.",
                "Baganator is still loaded: ChillQuest leaves the bags to it."))
        return
    end
    if word == "debug" then
        safe("sacs debug", DebugBags)
    elseif word == "on" or word == "off" then
        DB.bags.on = (word == "on")
        ApplyBags()
        Print(T("Sacs dans une seule fenêtre : ", "Bags in a single window: ")
            .. (DB.bags.on and T("|cff55ff55oui|r", "|cff55ff55yes|r") or T("|cffff5555non|r (les sacs du jeu)", "|cffff5555no|r (the game's bags)")))
    elseif (word == "colonnes" or word == "columns" or word == "cols") and num then
        DB.bags.columns = math.max(4, math.min(24, math.floor(num)))
        ApplyBags()
        Print(string.format(T("Sacs : %d colonnes.", "Bags: %d columns."), DB.bags.columns))
    elseif (word == "taille" or word == "size" or word == "scale") and num then
        DB.bags.scale = math.max(0.5, math.min(2, num))
        ApplyBags()
        Print(string.format(T("Sacs : taille %.2f.", "Bags: size %.2f."), DB.bags.scale))
    elseif word == "reset" then
        local d = CQ.defaults.bags
        DB.bags.point, DB.bags.x, DB.bags.y, DB.bags.scale, DB.bags.columns = d.point, d.x, d.y, d.scale, d.columns
        ApplyBags()
        Print(T("Sacs : place et taille par défaut.", "Bags: default place and size."))
    elseif not DB.bags.on then
        Print(T("Les sacs dans une seule fenêtre sont désactivés  ", "Bags in a single window are off  ")
            .. CQ.Link("Rallumer", "Turn back on", "bagson", function() CQ.BagsCommand("on") end))
    elseif ToggleAllBags then
        ToggleAllBags()
    end
end

-- colonnes proposées dans les options (une ligne qui fait le tour)
local COLUMNS = { 8, 10, 12, 14, 16 }
local function NextColumns()
    local cur, nxt = DB.bags.columns, COLUMNS[1]
    for i, c in ipairs(COLUMNS) do
        if c > cur then nxt = c break end
        if i == #COLUMNS then nxt = COLUMNS[1] end
    end
    DB.bags.columns = nxt
    ApplyBags()
end

CQ.BagsCommand, CQ.ApplyBags, CQ.NextBagColumns = BagsCommand, ApplyBags, NextColumns
CQ.BagsWindow, CQ.BagButtons, CQ.BagBar = win, buttons, bagBar
CQ.BankWindow, CQ.BankButtons = bankWin, bankView.buttons

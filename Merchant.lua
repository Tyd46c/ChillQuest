-- ChillQuest - chez le marchand : réparer tout seul et vendre les objets gris (camelote).
--   * réparation : avec ton argent seulement (comme le mode « ownonly » d'AutoRepair) ; si tu n'as pas assez,
--     un message le dit et rien n'est fait.
--   * vente : tous les objets de qualité grise qui ont un prix, par paquets de 10 (le jeu n'aime pas en
--     recevoir trop d'un coup) ; un résumé dans le tchat. Les gris restent rachetables chez le marchand.
-- Si AutoRepair (réparation) ou Scrap (vente) sont encore chargés, ChillQuest leur laisse cette partie.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, Print, safe, On = CQ.T, CQ.Print, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local POOR = (Enum and Enum.ItemQuality and Enum.ItemQuality.Poor) or 0
local BATCH, PAUSE = 10, 0.3
local open = false                -- fenêtre du marchand ouverte

local Money = CQ.Money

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
            if info and info.quality == POOR and not info.hasNoValue and not info.isLocked
                and not (CQ.IsKept and CQ.IsKept(info.itemID)) then                -- verrouillé dans les sacs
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

------------------------------------------------------------------ équipement inutile (1.4.0)
-- Au marchand, une petite fenêtre propose les armes et armures liées à toi qui ne servent plus :
--   * inutilisables : ta classe ne peut pas les porter (maille pour un mage, hache pour un prêtre...) ;
--   * démodées : niveau d'objet plus bas que ce que tu portes au même endroit.
-- Rien n'est vendu sans un clic sur « Vendre ». Jamais : un objet bleu, violet ou mieux, un objet non lié
-- (il peut se revendre à l'hôtel des ventes), un objet sans prix, un bijou (son effet compte plus que son
-- niveau). Un clic sur une ligne la garde pour toujours (DB.merchant.keep).
local UNCOMMON = (Enum and Enum.ItemQuality and Enum.ItemQuality.Uncommon) or 2
local ARMOR, WEAPON = 4, 2
-- ce que chaque classe peut porter, en comptant ce que le maître apprend plus tard (maille à 40 pour le
-- chasseur et le chaman) : armures 1 tissu, 2 cuir, 3 maille, 4 plaques, 6 bouclier ; armes 0 hache 1M,
-- 1 hache 2M, 2 arc, 3 fusil, 4 masse 1M, 5 masse 2M, 6 arme d'hast, 7 épée 1M, 8 épée 2M, 10 bâton,
-- 13 arme de pugilat, 15 dague, 16 arme de jet, 18 arbalète, 19 baguette
local function Set(...) local s = {} for _, v in ipairs({ ... }) do s[v] = true end return s end
local CAN = {
    WARRIOR = { a = Set(1, 2, 3, 4, 6), w = Set(0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18) },
    PALADIN = { a = Set(1, 2, 3, 4, 6), w = Set(0, 1, 4, 5, 6, 7, 8) },
    HUNTER  = { a = Set(1, 2, 3),       w = Set(0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18) },
    ROGUE   = { a = Set(1, 2),          w = Set(2, 3, 4, 7, 13, 15, 16, 18) },
    PRIEST  = { a = Set(1),             w = Set(4, 10, 15, 19) },
    SHAMAN  = { a = Set(1, 2, 3, 6),    w = Set(0, 1, 4, 5, 10, 13, 15) },
    MAGE    = { a = Set(1),             w = Set(7, 10, 15, 19) },
    WARLOCK = { a = Set(1),             w = Set(7, 10, 15, 19) },
    DRUID   = { a = Set(1, 2),          w = Set(4, 5, 10, 13, 15) },
}
-- les sous-classes que l'on sait juger (le reste : divers, reliques, cosmétique... jamais proposé)
local KNOWN_A = Set(1, 2, 3, 4, 6)
local KNOWN_W = Set(0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18, 19)
-- où se porte un objet : emplacement(s) du personnage à comparer
local SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 },
    INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 },
    INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPON = { 16, 17 },
    INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_WEAPONOFFHAND = { 17 },
    INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 },
}

local function ItemInfo(id)
    local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not (fn and id) then return end
    local ok, name, _, quality, ilvl, req, _, _, _, loc, _, price, classID, subID = pcall(fn, id)
    if ok and name then
        return { quality = quality or 0, ilvl = ilvl or 0, loc = loc or "", price = price or 0,
                 class = classID, sub = subID, req = req or 0 }
    end
end

-- niveau d'objet le plus bas parmi les emplacements où l'objet irait (nil : rien de porté là)
local function WornLevel(slots)
    local low
    for _, s in ipairs(slots) do
        local id = GetInventoryItemID and GetInventoryItemID("player", s)
        local it = id and ItemInfo(id)
        local taken = false                                -- main gauche « vide » parce qu'on porte un bâton
        if not id and s == 17 then
            local main = GetInventoryItemID and GetInventoryItemID("player", 16)
            local m = main and ItemInfo(main)
            if m and m.loc == "INVTYPE_2HWEAPON" then
                taken = true
                if not low or m.ilvl < low then low = m.ilvl end
            end
        end
        if not taken then
            if not it then return nil end                  -- une place vide : l'objet pourrait y servir
            if not low or it.ilvl < low then low = it.ilvl end
        end
    end
    return low
end

-- pourquoi vendre cet objet ? (nil : on le garde)
local function GearReason(info, it, class)
    -- marqué « à vendre » dans les sacs (27/12) : proposé quelle que soit sa nature
    if CQ.IsMarked and CQ.IsMarked(info.itemID) then
        if it.price > 0 and not info.hasNoValue then return T("tu l'as marqué à vendre", "you marked it to sell") end
        return
    end
    if not DB.merchant.sellGear then return end
    if not (info.isBound and it.price > 0 and it.quality <= UNCOMMON and not info.hasNoValue) then return end
    if it.class ~= ARMOR and it.class ~= WEAPON then return end
    if DB.merchant.keep and DB.merchant.keep[info.itemID] then return end
    if CQ.IsKept and CQ.IsKept(info.itemID) then return end              -- verrouillé dans les sacs
    local can = CAN[class]
    if can then
        if it.class == ARMOR and KNOWN_A[it.sub] and not can.a[it.sub] then
            return T("ta classe ne peut pas le porter", "your class can't use it")
        end
        if it.class == WEAPON and KNOWN_W[it.sub] and not can.w[it.sub] then
            return T("ta classe ne peut pas s'en servir", "your class can't use it")
        end
    end
    local slots = SLOTS[it.loc]
    if not slots or it.ilvl <= 0 then return end
    local worn = WornLevel(slots)
    if worn and it.ilvl < worn then
        return string.format(T("niveau %d, tu portes du %d", "item level %d, you wear %d"), it.ilvl, worn)
    end
end

-- pour les sacs : niveau d'objet d'une arme ou armure, et true si elle est meilleure que ce que tu portes
-- au même endroit (ta classe peut la porter, ton niveau suffit, niveau d'objet plus haut que le plus
-- faible porté là ; rien de porté : pas de flèche, pour ne pas en mettre partout)
CQ.GearLevel = function(itemID)
    local it = ItemInfo(itemID)
    if not it or (it.class ~= ARMOR and it.class ~= WEAPON) or it.ilvl <= 1 then return nil end
    local _, class = UnitClass("player")
    local can = CAN[class]
    local usable = true
    if can and it.class == ARMOR and KNOWN_A[it.sub] then usable = can.a[it.sub] and true or false end
    if can and it.class == WEAPON and KNOWN_W[it.sub] then usable = can.w[it.sub] and true or false end
    if (it.req or 0) > (UnitLevel and UnitLevel("player") or 0) then usable = false end
    local slots, better = SLOTS[it.loc], false
    if usable and slots then
        local worn = WornLevel(slots)
        better = worn ~= nil and it.ilvl > worn
    end
    return it.ilvl, better, usable
end

local function UselessGear()
    local list = {}
    local _, class = UnitClass("player")
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, NumSlots(bag) do
            local info = SlotInfo(bag, slot)
            local it = info and not info.isLocked and ItemInfo(info.itemID)
            local why = it and GearReason(info, it, class)
            if why then
                list[#list + 1] = { bag = bag, slot = slot, id = info.itemID, link = info.hyperlink,
                                    value = it.price * (info.stackCount or 1), why = why }
            end
        end
    end
    return list
end

local gearWin
local function HideGear() if gearWin then gearWin:Hide() end end

local ShowGear
local function SellGear(list)
    local sold, total = 0, 0
    for _, it in ipairs(list) do
        local info = SlotInfo(it.bag, it.slot)
        if open and info and info.itemID == it.id and not info.isLocked then      -- toujours le même objet ?
            UseItem(it.bag, it.slot)
            sold, total = sold + 1, total + it.value
        end
    end
    HideGear()
    if sold > 0 then
        Print(string.format(T("%d objet(s) vendu(s) pour %s.", "%d item(s) sold for %s."), sold, Money(total)))
        C_Timer.After(0.8, function() safe("vente", ShowGear) end)        -- la suite, s'il y en a plus de huit
    end
end

local ROWS = 8
local function BuildGear()
    local f = CreateFrame("Frame", "ChillQuestGearSell", UIParent)
    f:SetSize(380, 74 + ROWS * 22)
    f:SetFrameStrata("HIGH")
    f:EnableMouse(true)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.title = f:CreateFontString(nil, "OVERLAY")
    f.title:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
    f.title:SetPoint("TOP", 0, -12)
    CQ.SetL(f.title, "À vendre", "To sell")
    CQ.Skin(f, nil, true)
    f.hint = f:CreateFontString(nil, "OVERLAY")
    f.hint:SetFont(STANDARD_TEXT_FONT, 10, "")
    f.hint:SetPoint("TOP", 0, -30)
    f.hint:SetTextColor(0.7, 0.7, 0.7)
    CQ.SetL(f.hint, "Clic sur une ligne : la garder (plus jamais proposée)", "Click a line: keep it (never offered again)")
    f.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, f)
        r:SetSize(350, 20)
        r:SetPoint("TOPLEFT", 15, -46 - (i - 1) * 22)
        r.txt = r:CreateFontString(nil, "OVERLAY")
        r.txt:SetFont(STANDARD_TEXT_FONT, 11, "")
        r.txt:SetPoint("LEFT")
        r.txt:SetWidth(250)
        r.txt:SetJustifyH("LEFT")
        r.txt:SetWordWrap(false)
        r.price = r:CreateFontString(nil, "OVERLAY")
        r.price:SetFont(STANDARD_TEXT_FONT, 11, "")
        r.price:SetPoint("RIGHT")
        r.hl = r:CreateTexture(nil, "HIGHLIGHT")
        r.hl:SetAllPoints()
        r.hl:SetColorTexture(1, 1, 1, 0.08)
        r:SetScript("OnEnter", function(self)
            if not self.item then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if GameTooltip.SetBagItem then GameTooltip:SetBagItem(self.item.bag, self.item.slot) end
            GameTooltip:AddLine(self.item.why, 1, 0.82, 0)
            GameTooltip:AddLine(T("Clic : le garder", "Click: keep it"), 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", CQ.TipHide)
        r:SetScript("OnClick", function(self)
            if not self.item then return end
            DB.merchant.keep = DB.merchant.keep or {}
            DB.merchant.keep[self.item.id] = true
            if DB.bags.sell then DB.bags.sell[self.item.id] = nil end
            if CQ.BagsRelayout then CQ.BagsRelayout() end
            Print(string.format(T("Gardé, plus jamais proposé : %s", "Kept, never offered again: %s"),
                self.item.link or self.item.id))
            ShowGear()
        end)
        f.rows[i] = r
    end
    f.sell = CQ.MakeButton(f, "Vendre", "Sell", 170, 0.2, 0.45, 0.2)
    f.sell:SetPoint("BOTTOMLEFT", 15, 12)
    f.close = CQ.MakeButton(f, "Pas maintenant", "Not now", 150, 0.35, 0.3, 0.25)
    f.close:SetPoint("BOTTOMRIGHT", -15, 12)
    f.close:SetScript("OnClick", HideGear)
    f:Hide()
    return f
end

ShowGear = function()
    if not open then return HideGear() end
    local list = UselessGear()
    if #list == 0 then return HideGear() end
    gearWin = gearWin or BuildGear()
    local total = 0
    for _, it in ipairs(list) do total = total + it.value end
    for i, r in ipairs(gearWin.rows) do
        local it = list[i]
        r.item = it
        if it then
            r.txt:SetText(it.link or ("item " .. it.id))
            r.price:SetText(Money(it.value))
            r:Show()
        else
            r:Hide()
        end
    end
    local shown = {}
    for i = 1, math.min(#list, ROWS) do shown[i] = list[i] end      -- on ne vend que ce qui est affiché
    local value = 0
    for _, it in ipairs(shown) do value = value + it.value end
    gearWin.sell.txt:SetText(string.format(T("Vendre (%s)", "Sell (%s)"), Money(value)))
    gearWin.sell:SetScript("OnClick", function() safe("vente", SellGear, shown) end)
    gearWin:ClearAllPoints()
    if MerchantFrame and MerchantFrame.IsShown and MerchantFrame:IsShown() then
        gearWin:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 8, 0)
    else
        gearWin:SetPoint("CENTER", -250, 100)
    end
    gearWin:Show()
end

On("MERCHANT_SHOW", function()
    open = true
    safe("réparation", Repair)
    safe("vente", SellJunk)
    C_Timer.After(0.5, function() safe("vente", ShowGear) end)      -- après les gris
end)
On("MERCHANT_CLOSED", function() open = false HideGear() end)

------------------------------------------------------------------ racheter les runes (27/12)
-- DB.merchant.runesTP / runesPortal : combien en garder (0 = ne rien acheter)
-- chaque classe ses composants : { objet, réglage } (27/12)
local RUNES = {
    MAGE    = { { 17031, "runesTP" }, { 17032, "runesPortal" }, { 17020, "powder" }, { 17056, "feathers" } },
    PRIEST  = { { 17028, "holy" }, { 17029, "sacred" }, { 17056, "feathers" } },
    PALADIN = { { 21177, "kings" }, { 17033, "divinity" } },
    DRUID   = { { 17021, "berries" }, { 17026, "thornroot" }, { 17034, "maple" }, { 17035, "stranglethorn" },
                { 17036, "ashwood" }, { 17037, "hornbeam" }, { 17038, "ironwood" } },
    SHAMAN  = { { 17030, "ankh" } },
    ROGUE   = { { 5140, "flash" }, { 5530, "blind" } },
}
local function Restock()
    if not (GetMerchantNumItems and GetMerchantItemID and BuyMerchantItem) then return end
    local count = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not count then return end
    local _, class = UnitClass("player")
    for _, rune in ipairs(RUNES[class or ""] or {}) do
        local id, want = rune[1], DB.merchant[rune[2]] or 0
        local need = want - (count(id) or 0)
        if need > 0 then
            for i = 1, GetMerchantNumItems() do
                if GetMerchantItemID(i) == id then
                    local max = (GetMerchantItemMaxStack and GetMerchantItemMaxStack(i)) or 1
                    local left = need
                    while left > 0 do
                        local n = math.min(left, math.max(1, max))
                        BuyMerchantItem(i, n)
                        left = left - n
                    end
                    local name = (C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(id)) or ("item " .. id)
                    Print(string.format(T("Composants rachetés : %d x %s.", "Reagents restocked: %d x %s."), need, name))
                    break
                end
            end
        end
    end
end
On("MERCHANT_SHOW", function() safe("runes", Restock) end)

------------------------------------------------------------------ « Tout apprendre » chez le maître (27/12)
local trainBtn
local function Available()
    local list, cost = {}, 0
    for i = 1, (GetNumTrainerServices and GetNumTrainerServices() or 0) do
        local info = { GetTrainerServiceInfo(i) }
        for k = 2, 4 do
            if info[k] == "available" then
                list[#list + 1] = i
                cost = cost + ((GetTrainerServiceCost and GetTrainerServiceCost(i)) or 0)
                break
            end
        end
    end
    return list, cost
end
local function TrainButton()
    local frame = ClassTrainerFrame
    if not frame then return end
    local list, cost = Available()
    if DB.merchant.trainAll == false or #list == 0 then
        if trainBtn then trainBtn:Hide() end
        return
    end
    if not trainBtn then
        trainBtn = CQ.MakeButton(frame, "Tout apprendre", "Train all", 220, 0.2, 0.45, 0.2)
        trainBtn:SetPoint("TOP", frame, "BOTTOM", 0, -4)
        trainBtn:SetScript("OnClick", function()
            safe("maître", function()
                local todo = Available()
                for k = #todo, 1, -1 do BuyTrainerService(todo[k]) end     -- de la fin : les numéros restent bons
            end)
        end)
        if ChillQuestTrainAll == nil then ChillQuestTrainAll = trainBtn end
    end
    trainBtn.txt:SetText(string.format(T("Tout apprendre (%s)", "Train all (%s)"), Money(cost)))
    trainBtn:Show()
end
local function TrainLater() C_Timer.After(0.1, function() safe("maître", TrainButton) end) end
On("TRAINER_SHOW", TrainLater)
On("TRAINER_UPDATE", TrainLater)

-- /chill marchand [reparer | gris]
local function MerchantCommand(arg)
    arg = arg or ""
    if arg == "reparer" or arg == "repair" then
        DB.merchant.repair = not DB.merchant.repair
    elseif arg == "gris" or arg == "grey" or arg == "gray" or arg == "junk" then
        DB.merchant.sellJunk = not DB.merchant.sellJunk
    elseif arg == "equipement" or arg == "gear" then
        DB.merchant.sellGear = not DB.merchant.sellGear
    elseif arg == "garder" or arg == "keep" then
        DB.merchant.keep = {}
        Print(T("Équipement gardé : liste vidée, tout peut être reproposé.", "Kept gear: list cleared, everything can be offered again."))
    end
    local function yes(v) return v and T("|cff55ff55oui|r", "|cff55ff55yes|r") or T("|cffff5555non|r", "|cffff5555no|r") end
    Print(string.format(T("Chez le marchand : réparer tout seul %s, vendre les objets gris %s, proposer l'équipement inutile %s.",
        "At the merchant: auto repair %s, sell grey items %s, offer useless gear %s."),
        yes(DB.merchant.repair), yes(DB.merchant.sellJunk), yes(DB.merchant.sellGear)))
end

CQ.MerchantCommand = MerchantCommand

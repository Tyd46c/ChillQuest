-- ChillQuest - tous les sacs dans une seule fenêtre : une recherche, un bouton « Trier », les places libres
-- et l'argent. Idée reprise de Baganator (plusmouse), écrite pour ChillQuest en beaucoup plus simple :
-- pas de catégories, pas de banque, pas d'inventaire des autres personnages.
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
local T, SetL, Print, safe, On, Tip, TipHide = CQ.T, CQ.SetL, CQ.Print, CQ.safe, CQ.On, CQ.Tip, CQ.TipHide
local DB
CQ.UseDB(function(db) DB = db end)

local SIZE, GAP, PAD, TOP, BOTTOM = 37, 4, 10, 86, 30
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
win:SetFrameStrata("MEDIUM")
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

local area = CreateFrame("Frame", nil, win)
area:SetPoint("TOPLEFT", PAD, -TOP)

win.free = win:CreateFontString(nil, "OVERLAY")
win.free:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
win.free:SetPoint("BOTTOMLEFT", PAD, 10)
win.money = win:CreateFontString(nil, "OVERLAY")
win.money:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
win.money:SetPoint("BOTTOMRIGHT", -PAD, 10)

------------------------------------------------------------------ les cases
local parents, buttons = {}, {}     -- parents[sac] : cadre qui porte le numéro du sac ; buttons[sac][case]
local pending = false               -- remise en ordre à faire à la sortie du combat
local search = ""

local function BagParent(bag)
    local p = parents[bag]
    if not p then
        p = CreateFrame("Frame", nil, area)
        p:SetID(bag)
        p:SetAllPoints(area)
        parents[bag] = p
    end
    return p
end

local function NewButton(bag, slot)
    local parent = BagParent(bag)
    local ok, b = pcall(CreateFrame, "ItemButton", nil, parent, "ContainerFrameItemButtonTemplate")
    if not ok or not b then b = CreateFrame("Button", nil, parent, "ContainerFrameItemButtonTemplate") end
    b:SetID(slot)
    b:SetSize(SIZE, SIZE)
    if not b.icon then                       -- (hors du jeu : le modèle n'apporte pas d'icône)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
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
    Call(b, "SetItemButtonDesaturated", info and info.isLocked)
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
    local ok = Matches(info)
    b.cqMatch = ok
    b:SetAlpha(ok and 1 or 0.25)
    if b.SetMatchesSearch then b:SetMatchesSearch(ok) end
end

-- places libres dans les sacs (aussi pour la boîte aux lettres)
local function FreeBagSlots()
    local free = 0
    for bag = 0, LAST do
        if Box.GetContainerNumFreeSlots then
            free = free + (Box.GetContainerNumFreeSlots(bag) or 0)
        else
            for slot = 1, NumSlots(bag) do if not SlotInfo(bag, slot) then free = free + 1 end end
        end
    end
    return free
end
CQ.FreeBagSlots = FreeBagSlots

local function UpdateFooter()
    local free, total = 0, 0
    for bag = 0, LAST do
        local n = NumSlots(bag)
        total = total + n
        if Box.GetContainerNumFreeSlots then
            free = free + (Box.GetContainerNumFreeSlots(bag) or 0)
        else
            for slot = 1, n do if not SlotInfo(bag, slot) then free = free + 1 end end
        end
    end
    win.cqFree, win.cqTotal = free, total
    local color = free == 0 and "|cffff5555" or (free <= 4 and "|cffffd100" or "|cffffffff")
    win.free:SetText(string.format(T("Places libres : %s%d|r / %d", "Free slots: %s%d|r / %d"), color, free, total))
    win.money:SetText(Money(GetMoney and GetMoney() or 0))
end

local UpdateBagBar                  -- (plus bas : les icônes des sacs)
local function Refresh()
    if not win:IsShown() then return end
    for bag = 0, LAST do
        local list = buttons[bag]
        if list and not DB.bags.hidden[bag] then                  -- un sac caché n'est pas remis à jour
            for slot = 1, NumSlots(bag) do
                if list[slot] then UpdateButton(list[slot]) end
            end
        end
    end
    UpdateFooter()
    if UpdateBagBar then UpdateBagBar() end
end

-- place les cases en grille, sac après sac ; crée celles qui manquent (jamais en combat)
local function Layout()
    if Busy() then pending = true return end
    pending = false
    local cols = math.max(4, DB.bags.columns or 10)
    local n, all = 0, 0
    for bag = 0, LAST do
        all = all + NumSlots(bag)
        local list = buttons[bag] or {}
        buttons[bag] = list
        local count = DB.bags.hidden[bag] and 0 or NumSlots(bag)      -- sac caché : ses cases aussi
        for slot = 1, math.max(count, #list) do
            local b = list[slot]
            if slot <= count then
                if not b then b = NewButton(bag, slot) list[slot] = b end
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", area, "TOPLEFT", (n % cols) * (SIZE + GAP), -math.floor(n / cols) * (SIZE + GAP))
                b:Show()
                n = n + 1
            elseif b then
                b:Hide()
            end
        end
    end
    win.cqSlots, win.cqAllSlots = n, all
    local rows = math.max(1, math.ceil(n / cols))
    local w = cols * (SIZE + GAP) - GAP
    area:SetSize(w, rows * (SIZE + GAP) - GAP)
    win:SetSize(w + 2 * PAD, TOP + rows * (SIZE + GAP) - GAP + BOTTOM)
    win:SetScale(DB.bags.scale or 1)
    Refresh()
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
    b:SetScript("OnClick", function(_, button)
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
        Tip(self, BagName(bag), 1, 0.82, 0)
        GameTooltip:AddLine(string.format(T("%d cases, %d libre(s)", "%d slots, %d free"), NumSlots(bag), BagFree(bag)), 1, 1, 1)
        GameTooltip:AddLine(DB.bags.hidden[bag] and T("Caché", "Hidden") or T("Affiché", "Shown"),
            DB.bags.hidden[bag] and 1 or 0.33, DB.bags.hidden[bag] and 0.33 or 1, 0.33)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(T("Clic : afficher / cacher ce sac", "Click: show / hide this bag"), 0.6, 0.6, 0.6)
        GameTooltip:AddLine(T("Maj + clic : ce sac seulement", "Shift + click: this bag only"), 0.6, 0.6, 0.6)
        GameTooltip:AddLine(T("Clic droit : tous les sacs", "Right-click: all bags"), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", TipHide)
    return b
end

UpdateBagBar = function()
    local x = 0
    for bag = 0, LAST do
        local b = bagBar[bag]
        if NumSlots(bag) > 0 then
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
end

searchBox:SetScript("OnTextChanged", function(self)
    search = self:GetText() or ""
    searchBox.hint:SetShown(search == "")
    Refresh()
end)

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
    Layout()
    Sync()
end

win:SetScript("OnShow", function()
    Refresh()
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

------------------------------------------------------------------ événements
On("PLAYER_LOGIN", function() ApplyBags() end)
On("PLAYER_REGEN_ENABLED", function()
    if pending then ApplyBags() end
end)
On("BAG_UPDATE_DELAYED", function()
    if not Active() then return end
    -- un sac posé ou retiré change le nombre de cases
    -- (on compare au total de TOUS les sacs : un sac caché ne doit pas tout recalculer à chaque fois)
    local n = 0
    for bag = 0, LAST do n = n + NumSlots(bag) end
    if n ~= win.cqAllSlots then Layout() else Refresh() end
end)
On("BAG_CONTAINER_UPDATE", function() if Active() then Layout() end end)
On("ITEM_LOCK_CHANGED", function(bag, slot)
    if not (win:IsShown() and bag and slot and buttons[bag] and buttons[bag][slot]) then return end
    UpdateButton(buttons[bag][slot])
end)
On("BAG_UPDATE_COOLDOWN", function()
    if not win:IsShown() then return end
    for bag, list in pairs(buttons) do
        for slot, b in pairs(list) do if b:IsShown() then UpdateCooldown(b, bag, slot) end end
    end
end)
On("QUEST_ACCEPTED", Refresh)
On("UNIT_QUEST_LOG_CHANGED", function(unit) if unit == "player" then Refresh() end end)   -- pas les autres du groupe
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
        Print(T("Les sacs dans une seule fenêtre sont désactivés (/chill sacs on).",
                "Bags in a single window are off (/chill bags on)."))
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

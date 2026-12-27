-- ChillQuest - faire de la place dans les sacs (27/12) : un bouton en bas de la fenêtre des sacs liste les
-- objets qui valent le moins (pile comprise). Un objet n'est détruit qu'au second clic sur sa ligne.
-- Jamais proposés : objets verrouillés, de quête, bleus et mieux, sans prix (pierre de foyer, clés...), sacs,
-- armes et armures non grises (le marchand a sa propre liste pour elles).
local ADDON, CQ = ...
local C_Timer = CQ.Timer
local T, safe = CQ.T, CQ.safe

local ROWS = 12
local win, armed, offset = nil, nil, 0

local function Info(bag, slot) return C_Container and C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot) end

local function Candidates()
    local out = {}
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
            local info = Info(bag, slot)
            if info and info.itemID and not info.isLocked and not info.hasNoValue and (info.quality or 9) <= 2
                and not (CQ.IsKept and CQ.IsKept(info.itemID)) then
                local name, _, _, _, _, _, _, _, _, _, price, classID = get(info.itemID)
                local q = C_Container.GetContainerItemQuestInfo and C_Container.GetContainerItemQuestInfo(bag, slot)
                local quest = classID == 12 or (type(q) == "table" and (q.isQuestItem or q.questID))
                local gear = (classID == 2 or classID == 4) and info.quality > 0
                if name and (price or 0) > 0 and classID ~= 1 and not quest and not gear then
                    local count = info.stackCount or 1
                    out[#out + 1] = { bag = bag, slot = slot, id = info.itemID, name = info.hyperlink or name,
                        icon = info.iconFileID, count = count, value = price * count }
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.value ~= b.value then return a.value < b.value end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    return out
end

local function Key(e) return e.bag .. ":" .. e.slot .. ":" .. e.id end

local function Refresh()
    if not (win and win:IsShown()) then return end
    local list = Candidates()
    offset = math.max(0, math.min(offset, #list - ROWS))
    win.page:SetText(#list > ROWS and string.format("%d-%d / %d", offset + 1, offset + ROWS, #list) or "")
    win.empty:SetShown(#list == 0)
    for i = 1, ROWS do
        local r, e = win.rows[i], list[offset + i]
        r.item = e
        r:SetShown(e ~= nil)
        if e then
            r.icon:SetTexture(e.icon)
            r.txt:SetText(e.name .. (e.count > 1 and (" |cffffffffx" .. e.count .. "|r") or ""))
            r.value:SetText(CQ.Money(e.value))
            r.drop.txt:SetText(armed == Key(e) and ("|cffff5555" .. T("Sûr ?", "Sure?") .. "|r") or T("Jeter", "Drop"))
        end
    end
end

local function Drop(e)
    local info = Info(e.bag, e.slot)
    if not (info and info.itemID == e.id and not info.isLocked) then return end      -- toujours le même ?
    ClearCursor()
    C_Container.PickupContainerItem(e.bag, e.slot)
    local kind, id = GetCursorInfo()
    if kind == "item" and id == e.id then DeleteCursorItem() else ClearCursor() end
end

local function Build()
    local f = CreateFrame("Frame", "ChillQuestBagsRoom", UIParent)
    f:SetSize(520, 80 + ROWS * 22)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.title = f:CreateFontString(nil, "OVERLAY")
    f.title:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
    f.title:SetPoint("TOP", 0, -12)
    CQ.SetL(f.title, "Sacs : ce qui vaut le moins", "Bags: what is worth least")
    CQ.Skin(f, nil, true)
    f.page = f:CreateFontString(nil, "OVERLAY")
    f.page:SetFont(STANDARD_TEXT_FONT, 10, "")
    f.page:SetPoint("BOTTOMLEFT", 16, 18)
    f.empty = f:CreateFontString(nil, "OVERLAY")
    f.empty:SetFont(STANDARD_TEXT_FONT, 12, "")
    f.empty:SetPoint("CENTER")
    CQ.SetL(f.empty, "Rien à jeter.", "Nothing to drop.")
    f.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, f)
        r:SetSize(490, 20)
        r:SetPoint("TOPLEFT", 14, -34 - (i - 1) * 22)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(18, 18)
        r.icon:SetPoint("LEFT")
        r.txt = r:CreateFontString(nil, "OVERLAY")
        r.txt:SetFont(STANDARD_TEXT_FONT, 11, "")
        r.txt:SetPoint("LEFT", 24, 0)
        r.txt:SetWidth(270)
        r.txt:SetJustifyH("LEFT")
        r.txt:SetWordWrap(false)
        r.value = r:CreateFontString(nil, "OVERLAY")
        r.value:SetFont(STANDARD_TEXT_FONT, 11, "")
        r.value:SetPoint("RIGHT", -72, 0)
        r.drop = CQ.MakeButton(r, nil, nil, 60, 0.45, 0.2, 0.2)
        r.drop:SetPoint("RIGHT")
        r.drop:SetScript("OnClick", function()
            local e = r.item
            if not e then return end
            if armed ~= Key(e) then armed = Key(e) Refresh() return end
            armed = nil
            safe("jeter", Drop, e)
            C_Timer.After(0.4, function() safe("sacs : place", Refresh) end)
        end)
        r:SetScript("OnEnter", function(self)
            if not (self.item and GameTooltip.SetBagItem) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetBagItem(self.item.bag, self.item.slot)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", CQ.TipHide)
        f.rows[i] = r
    end
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, d) offset, armed = offset - d * 3, nil Refresh() end)
    f.done = CQ.MakeButton(f, "Fermer", "Close", 120, 0.35, 0.3, 0.25)
    f.done:SetPoint("BOTTOMRIGHT", -14, 10)
    f.done:SetScript("OnClick", function() f:Hide() end)
    f:Hide()
    CQ.Movable(f, "bagsroom")
    table.insert(UISpecialFrames, "ChillQuestBagsRoom")
    return f
end

CQ.BagsRoom = function()
    win = win or Build()
    if win:IsShown() then win:Hide() return end
    offset, armed = 0, nil
    win:Show()
    safe("sacs : place", Refresh)
end
CQ.On("BAG_UPDATE_DELAYED", function() safe("sacs : place", Refresh) end)

local bags = ChillQuestBags
if bags then
    local b = CQ.MakeButton(bags, "Faire de la place", "Make room", 150, 0.45, 0.3, 0.15)
    b:SetPoint("BOTTOMLEFT", 10, 38)
    b:SetScript("OnClick", function() safe("sacs : place", CQ.BagsRoom) end)
    CQ.BagsRoomButton = b
end

-- ChillQuest - rechercher partout (demandé le 22/12, « une loupe dans la zone de l'heure, à la façon
-- d'Everything ») : une loupe sous l'horloge (ou une touche du clavier) ouvre une petite fenêtre ; on tape,
-- et la liste se remplit aussitôt avec tout ce qui correspond :
--   * les actions de ChillQuest (ouvrir les sacs, la liste de courses, le bilan...) : un clic les lance ;
--   * les quêtes du journal : un clic la suit (flèche) et l'ouvre dans le journal ;
--   * les objets de tous tes personnages (sacs, banque) et de la banque de compte, avec qui en a combien :
--     un clic ouvre les sacs avec ce nom dans leur recherche, Maj + clic le met dans le tchat ;
--   * les réglages : un clic ouvre les options dessus.
-- Flèches haut / bas pour choisir, Entrée pour lancer, Échap pour fermer. Sans accents ni majuscules.
-- Les objets viennent de ce que ChillQuest a noté (Alts.lua) : un personnage n'est connu qu'après une
-- connexion, sa banque qu'après une visite au banquier.
local ADDON, CQ = ...
local T, SetL, safe, Tip, TipHide = CQ.T, CQ.SetL, CQ.safe, CQ.Tip, CQ.TipHide
local DB
CQ.UseDB(function(db) DB = db end)

local W, ROW, MAX = 470, 24, 14
local CAPS = { action = 4, sale = 5, quest = 4, item = 7, setting = 6 }
local KINDS = {
    action = { "Action", "Action", "|cff66ccff" },
    quest = { "Quête", "Quest", "|cffffd100" },
    item = { "Objet", "Item", "|cff55ff55" },
    sale = { "Vente", "Sale", "|cffffaa33" },
    setting = { "Réglage", "Setting", "|cffcccccc" },
}

local function Fold(s) return (CQ.Fold or string.lower)(s or "") end

------------------------------------------------------------------ les sources
local function ItemName(id)
    local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok, name = pcall(fn, id)
    return ok and type(name) == "string" and name or nil
end
local function ItemIcon(id)
    local fn = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    local ok, icon = pcall(fn, id)
    return ok and icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function OpenBagsOn(name)
    local bags = _G.ChillQuestBags
    if bags and not bags:IsShown() then pcall(OpenAllBags or ToggleAllBags) end
    local box = _G.ChillQuestBagsSearch
    if box then box:SetText(name or "") end
end

local function Items(q, out)
    if not (DB and DB.alts) then return end
    local ids = {}
    for _, rec in pairs(DB.alts.chars or {}) do
        if type(rec) == "table" then
            for id in pairs(rec.bags or {}) do ids[id] = true end
            for id in pairs(rec.bank or {}) do ids[id] = true end
        end
    end
    for id in pairs(type(DB.alts.warband) == "table" and DB.alts.warband or {}) do ids[id] = true end
    local found = {}
    for id in pairs(ids) do
        local name = ItemName(id)
        if name and Fold(name):find(q, 1, true) then
            local parts, total = {}, 0
            for _, o in ipairs(CQ.AltsOwners and CQ.AltsOwners(id, true) or {}) do
                total = total + o.total
                local who = o.me and T("Toi", "You") or o.name
                parts[#parts + 1] = who .. " " .. o.total
            end
            local wb = type(DB.alts.warband) == "table" and tonumber(DB.alts.warband[id]) or 0
            if wb > 0 then total = total + wb parts[#parts + 1] = T("Compte", "Warband") .. " " .. wb end
            found[#found + 1] = { kind = "item", id = id, icon = ItemIcon(id), text = name, total = total,
                detail = table.concat(parts, " · "),
                run = function()
                    if IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink then
                        local _, link = ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(id)
                        if link then ChatEdit_InsertLink(link) return end
                    end
                    OpenBagsOn(name)
                end }
        end
    end
    table.sort(found, function(a, b) if a.total ~= b.total then return a.total > b.total end return a.text < b.text end)
    for _, e in ipairs(found) do out[#out + 1] = e end
end

local function Quests(q, out)
    local L = C_QuestLog
    if not (L and L.GetNumQuestLogEntries and L.GetInfo) then return end
    local ok, n = pcall(L.GetNumQuestLogEntries)
    for i = 1, (ok and tonumber(n)) or 0 do
        local okI, info = pcall(L.GetInfo, i)
        if okI and type(info) == "table" and not info.isHeader and type(info.title) == "string"
            and Fold(info.title):find(q, 1, true) then
            local id = info.questID
            local done = id and L.IsComplete and select(2, pcall(L.IsComplete, id)) == true
            out[#out + 1] = { kind = "quest", id = id, text = info.title,
                icon = done and "Interface\\GossipFrame\\ActiveQuestIcon" or "Interface\\GossipFrame\\AvailableQuestIcon",
                detail = (info.level and (T("niveau ", "level ") .. info.level .. " · ") or "")
                    .. (done and T("|cff55ff55à rendre|r", "|cff55ff55ready to turn in|r") or T("en cours", "in progress")),
                run = function()
                    if not id then return end
                    if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then pcall(C_SuperTrack.SetSuperTrackedQuestID, id) end
                    if QuestMapFrame_OpenToQuestDetails then pcall(QuestMapFrame_OpenToQuestDetails, id) end
                end }
        end
    end
end

-- quelques fenêtres de ChillQuest qui ne sont pas des boutons des options
local WINDOWS = {
    { "Sacs", "Bags", "Interface\\Icons\\INV_Misc_Bag_08", function() pcall(OpenAllBags or ToggleAllBags) end },
    { "Options de ChillQuest", "ChillQuest options", "Interface\\Icons\\INV_Misc_Gear_01", function() CQ.OpenOptions() end },
    { "Touches du clavier de ChillQuest", "ChillQuest key bindings", "Interface\\Icons\\INV_Misc_Key_03",
        function() if CQ.OpenKeybindings then CQ.OpenKeybindings() end end },
}

local function Settings(q, out)
    for _, w in ipairs(WINDOWS) do
        if Fold(w[1] .. " " .. w[2]):find(q, 1, true) then
            out[#out + 1] = { kind = "action", text = T(w[1], w[2]), icon = w[3], detail = "ChillQuest", run = w[4] }
        end
    end
    if not CQ.OptionsIndexFind then return end
    for _, e in ipairs(CQ.OptionsIndexFind(q)) do
        local page = e.page and T(e.page.fr or "", e.page.en or "") or ""
        if e.kind == "action" then
            out[#out + 1] = { kind = "action", text = T(e.fr, e.en), detail = page, icon = "Interface\\Icons\\INV_Misc_EngGizmos_01",
                run = function() local f = e.w and e.w:GetScript("OnClick") if f then f(e.w, "LeftButton") end end }
        else
            out[#out + 1] = { kind = "setting", text = T(e.fr, e.en), detail = page, icon = "Interface\\Icons\\INV_Misc_Gear_01",
                run = function() CQ.OptionsOpenAt(e) end }
        end
    end
end

-- les ventes gardées par Auction.lua : celles de l'objet cherché, ou toutes si on tape « vente(s) »
local function Sales(q, out)
    local all = Fold("ventes sales hotel des ventes auction"):find(q, 1, true) ~= nil
    for _, s in ipairs(CQ.AHSales and CQ.AHSales() or {}) do
        if all or Fold(s.name):find(q, 1, true) then
            local when = date and date(T("%d/%m %H:%M", "%m/%d %H:%M"), s.t) or ""
            out[#out + 1] = { kind = "sale", id = s.id, text = s.name or "?",
                icon = s.id and ItemIcon(s.id) or "Interface\\Icons\\INV_Misc_Coin_01",
                detail = when .. (s.who and (" · " .. s.who) or ""),
                run = function() if s.id then OpenBagsOn(s.name) end end }
        end
    end
end

-- tout ce qui correspond, rangé : actions, quêtes, objets, réglages (chacun limité), MAX lignes en tout
local function Collect(text)
    local q = Fold((text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
    if #q < 2 then return {} end
    local all = {}
    safe("recherche", Settings, q, all)
    safe("recherche", Quests, q, all)
    safe("recherche", Items, q, all)
    safe("recherche", Sales, q, all)
    local out, used = {}, {}
    for _, kind in ipairs({ "action", "sale", "quest", "item", "setting" }) do
        for _, e in ipairs(all) do
            if e.kind == kind and (used[kind] or 0) < CAPS[kind] and #out < MAX then
                used[kind] = (used[kind] or 0) + 1
                out[#out + 1] = e
            end
        end
    end
    return out
end
CQ.FindCollect = Collect

------------------------------------------------------------------ la fenêtre
local win = CreateFrame("Frame", "ChillQuestFind", UIParent)
win:SetSize(W, 74)
win:SetPoint("TOP", 0, -110)
win:SetFrameStrata("DIALOG")
win:SetToplevel(true)
win:EnableMouse(true)
win:SetMovable(true)
win:SetClampedToScreen(true)
win:RegisterForDrag("LeftButton")
win:SetScript("OnDragStart", function(self) self:StartMoving() end)
win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
win.bg = win:CreateTexture(nil, "BACKGROUND")
win.bg:SetAllPoints()
win.bg:SetColorTexture(0.04, 0.04, 0.05, 0.95)
win.title = win:CreateFontString(nil, "OVERLAY")
win.title:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
win.title:SetTextColor(1, 0.82, 0)
win.title:SetPoint("TOPLEFT", 12, -10)
SetL(win.title, "Rechercher partout", "Search everywhere")
win:Hide()
table.insert(UISpecialFrames, "ChillQuestFind")
CQ.Skin(win, true, true)

local box = CreateFrame("EditBox", "ChillQuestFindBox", win, "InputBoxTemplate")
box:SetHeight(22)
box:SetPoint("TOPLEFT", 18, -32)
box:SetPoint("TOPRIGHT", -14, -32)
box:SetAutoFocus(false)
box:SetMaxLetters(40)
box.hint = box:CreateFontString(nil, "OVERLAY")
box.hint:SetFont(STANDARD_TEXT_FONT, 11, "")
box.hint:SetTextColor(0.55, 0.55, 0.55)
box.hint:SetPoint("LEFT", 2, 0)
SetL(box.hint, "Un objet, une quête, un réglage, une action...", "An item, a quest, a setting, an action...")

win.empty = win:CreateFontString(nil, "OVERLAY")
win.empty:SetFont(STANDARD_TEXT_FONT, 11, "")
win.empty:SetTextColor(0.6, 0.6, 0.6)
win.empty:SetPoint("TOPLEFT", 16, -62)

local rows, list, sel = {}, {}, 1
local function Row(i)
    if rows[i] then return rows[i] end
    local b = CreateFrame("Button", nil, win)
    b:SetSize(W - 24, ROW - 2)
    b:SetPoint("TOPLEFT", 12, -60 - (i - 1) * ROW)
    b:RegisterForClicks("LeftButtonUp")
    b.hl = b:CreateTexture(nil, "BACKGROUND")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(1, 0.82, 0, 0.18)
    b.hover = b:CreateTexture(nil, "HIGHLIGHT")
    b.hover:SetAllPoints()
    b.hover:SetColorTexture(1, 1, 1, 0.06)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.icon:SetPoint("LEFT", 4, 0)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.tag = b:CreateFontString(nil, "OVERLAY")
    b.tag:SetFont(STANDARD_TEXT_FONT, 10, "")
    b.tag:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
    b.tag:SetWidth(52)
    b.tag:SetJustifyH("LEFT")
    b.txt = b:CreateFontString(nil, "OVERLAY")
    b.txt:SetFont(STANDARD_TEXT_FONT, 12, "")
    b.txt:SetPoint("LEFT", b.tag, "RIGHT", 4, 0)
    b.txt:SetWidth(190)
    b.txt:SetJustifyH("LEFT")
    if b.txt.SetWordWrap then b.txt:SetWordWrap(false) end
    b.detail = b:CreateFontString(nil, "OVERLAY")
    b.detail:SetFont(STANDARD_TEXT_FONT, 10, "")
    b.detail:SetTextColor(0.7, 0.7, 0.7)
    b.detail:SetPoint("RIGHT", -6, 0)
    b.detail:SetPoint("LEFT", b.txt, "RIGHT", 6, 0)
    b.detail:SetJustifyH("RIGHT")
    if b.detail.SetWordWrap then b.detail:SetWordWrap(false) end
    b:SetScript("OnClick", function(self) CQ.FindRun(self.i) end)
    b:SetScript("OnEnter", function(self)
        local e = list[self.i]
        if not e then return end
        if e.kind == "item" and e.id and GameTooltip.SetItemByID then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            pcall(GameTooltip.SetItemByID, GameTooltip, e.id)
            GameTooltip:AddLine(T("Clic : les sacs ouverts sur cet objet ; Maj + clic : dans le tchat",
                "Click: bags opened on this item; Shift + click: into the chat"), 0.6, 0.6, 0.6, true)
            GameTooltip:Show()
        elseif e.detail and e.detail ~= "" then
            Tip(self, e.text, 1, 0.82, 0)
            GameTooltip:AddLine(e.detail, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", TipHide)
    rows[i] = b
    return b
end

local function Paint()
    for i, b in ipairs(rows) do b.hl:SetShown(i == sel and list[i] ~= nil) end
end

local function Show(text)
    text = text or ""
    box.hint:SetShown(text == "")
    list = Collect(text)
    sel = 1
    for i = 1, math.max(#list, #rows) do
        local e = list[i]
        if e then
            local b = Row(i)
            b.i = i
            local k = KINDS[e.kind]
            b.icon:SetTexture(e.icon)
            b.tag:SetText(k[3] .. T(k[1], k[2]) .. "|r")
            b.txt:SetText(e.text)
            b.detail:SetText(e.detail or "")
            b:Show()
        elseif rows[i] then
            rows[i]:Hide()
        end
    end
    local q = text:gsub("%s", "")
    if #list == 0 then
        win.empty:SetText(#q < 2 and T("Tape au moins deux lettres.", "Type at least two letters.")
            or T("Rien trouvé.", "Nothing found."))
        win.empty:Show()
    else
        win.empty:Hide()
    end
    win:SetHeight(#list > 0 and (68 + #list * ROW) or 84)
    Paint()
end
CQ.FindShow = Show
CQ.FindList = function() return list end

CQ.FindRun = function(i)
    local e = list[i or sel]
    if not e then return end
    win:Hide()
    safe("recherche", e.run)
end

box:SetScript("OnTextChanged", function(self) Show(self:GetText()) end)
box:SetScript("OnEnterPressed", function() CQ.FindRun(sel) end)
box:SetScript("OnEscapePressed", function(self)
    if (self:GetText() or "") ~= "" then self:SetText("") else win:Hide() end
end)
box:SetScript("OnArrowPressed", function(_, key)
    if #list == 0 then return end
    if key == "DOWN" then sel = sel % #list + 1 elseif key == "UP" then sel = (sel - 2) % #list + 1 end
    Paint()
end)
win:SetScript("OnShow", function() box:SetText("") Show("") box:SetFocus() end)
win:SetScript("OnHide", function() box:ClearFocus() end)

CQ.ToggleFind = function()
    if win:IsShown() then win:Hide() else win:Show() end
end

------------------------------------------------------------------ la loupe sous l'horloge
if CQ.AddClockButton and CQ.MakeButton then
    local btn = CQ.MakeButton(CQ.clock or UIParent, nil, nil, 18, 0, 0, 0)
    CQ.Discreet(btn, "Interface\\Icons\\INV_Misc_Spyglass_03")
    -- la vraie loupe du jeu si ce client l'a (sinon la longue-vue, toujours là)
    if btn.icon and btn.icon.SetAtlas then
        local ok, done = pcall(btn.icon.SetAtlas, btn.icon, "common-search-magnifyingglass")
        if not (ok and done ~= false) then btn.icon:SetTexture("Interface\\Icons\\INV_Misc_Spyglass_03") end
    end
    btn:SetScript("OnClick", function() CQ.ToggleFind() end)
    btn:SetScript("OnEnter", function(self)
        Tip(self, T("Rechercher partout", "Search everywhere"), 1, 0.82, 0)
        GameTooltip:AddLine(T("Objets de tous tes personnages, quêtes, réglages, actions : tape, c'est trouvé.",
            "Items of all your characters, quests, settings, actions: type, it's found."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", TipHide)
    CQ.FindButton = btn
    CQ.AddClockButton(btn, "btnFind")
end

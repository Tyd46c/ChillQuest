-- ChillQuest - les quêtes de chaque donjon (idée du 21/12, comme DungeonJournal) : une fenêtre qui, pour un
-- donjon, liste les quêtes qui s'y font : à prendre (et où), dans ton journal, déjà faites. Les flèches < >
-- changent de donjon ; elle s'ouvre sur le donjon le plus proche de ton niveau. Un clic sur une quête met la
-- flèche sur son donneur.
-- Tout vient de la base QuestieDB (déjà installée avec Questie) : les quêtes dont la zone est le donjon.
-- Aussi : clic droit sur l'entrée d'un donjon (carte du monde), et un bouton dans les options (page Quêtes).
local ADDON, CQ = ...
local T, safe, Print, Tip, TipHide = CQ.T, CQ.safe, CQ.Print, CQ.Tip, CQ.TipHide
local DB
CQ.UseDB(function(db) DB = db end)

local function Lib() return _G.LibQuestieDB end
local function Q(id, field) return CQ.QDB and CQ.QDB("Quest", id, field) end

local function ZoneDB()
    if not (QuestieLoader and QuestieLoader.ImportModule) then return nil end
    local ok, Z = pcall(QuestieLoader.ImportModule, QuestieLoader, "ZoneDB")
    if ok and type(Z) == "table" then return Z end
end

-- pour toi ? (faction et classe)
local CLASS_BIT = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024 }
local function HasBit(mask, bit)
    return math.floor(mask / bit) % 2 == 1
end
local function AnyBit(a, b)
    local x = 1
    while x <= 4096 do
        if HasBit(a, x) and HasBit(b, x) then return true end
        x = x * 2
    end
    return false
end
local function ForMe(id)
    local races = tonumber(Q(id, "requiredRaces")) or 0
    if races ~= 0 then
        local lib = Lib()
        local masks = type(lib) == "table" and type(lib.Enum) == "table" and lib.Enum.factionRaceMasks
        local grp = UnitFactionGroup and UnitFactionGroup("player")
        local mask = type(masks) == "table" and tonumber(masks[grp or ""]) or ({ Alliance = 77, Horde = 178 })[grp or ""]
        if mask and not AnyBit(races, mask) then return false end
    end
    local classes = tonumber(Q(id, "requiredClasses")) or 0
    if classes ~= 0 then
        local _, class = UnitClass("player")
        local b = CLASS_BIT[class or ""]
        if b and not HasBit(classes, b) then return false end
    end
    return true
end

local function Done(id)
    local f = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted
    local ok, v = false, nil
    if f then ok, v = pcall(f, id) end
    return ok and v == true
end
local function InLog(id)
    local f = C_QuestLog and C_QuestLog.GetLogIndexForQuestID
    local ok, v = false, nil
    if f then ok, v = pcall(f, id) end
    return ok and type(v) == "number" and v > 0
end

local function Starter(id)
    local by = Q(id, "startedBy")
    if type(by) ~= "table" then return nil end
    for k, kind in ipairs({ "Npc", "Object", "Item" }) do
        local list = by[k]
        if type(list) == "table" then
            for _, sid in ipairs(list) do
                local name = CQ.QDB(kind, sid, "name")
                if type(name) == "string" and name ~= "" then
                    local zone = kind ~= "Item" and CQ.AreaName and CQ.AreaName(CQ.QDB(kind, sid, "zoneID")) or nil
                    return { kind = kind, id = sid, name = name, zone = zone, item = kind == "Item" }
                end
            end
        end
    end
end

------------------------------------------------------------------ les donjons et leurs quêtes (construit une fois)
local dungeons            -- { {area, name, quests = {ids}, level}, ... } triés par niveau
local function Build()
    if dungeons then return dungeons end
    local lib, Z = Lib(), ZoneDB()
    if not (lib and lib.Quest and lib.Quest.GetAllIds and Z and Z.GetDungeons) then return nil end
    local okD, list = pcall(Z.GetDungeons, Z)
    if not okD or type(list) ~= "table" then return nil end
    local byArea = {}
    for area, d in pairs(list) do
        local name = (Z.GetLocalizedDungeonName and select(2, pcall(Z.GetLocalizedDungeonName, Z, area)))
        if type(name) ~= "string" then name = type(d) == "table" and type(d[1]) == "string" and d[1] or tostring(area) end
        byArea[area] = { area = area, name = name, quests = {} }
    end
    local okI, ids = pcall(lib.Quest.GetAllIds)
    if not okI or type(ids) ~= "table" then return nil end
    for _, id in ipairs(ids) do
        local zone = Q(id, "zoneOrSort")
        local d = type(zone) == "number" and byArea[zone]
        if d then d.quests[#d.quests + 1] = id end
    end
    dungeons = {}
    for _, d in pairs(byArea) do
        if #d.quests > 0 then
            local sum, n = 0, 0
            for _, id in ipairs(d.quests) do
                local lvl = tonumber(Q(id, "questLevel"))
                if lvl and lvl > 0 then sum, n = sum + lvl, n + 1 end
            end
            d.level = n > 0 and math.floor(sum / n + 0.5) or 0
            dungeons[#dungeons + 1] = d
        end
    end
    table.sort(dungeons, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        return a.name < b.name
    end)
    return dungeons
end
CQ.DungeonList = Build

-- les quêtes d'un donjon pour toi : { {id, name, level, state, starter} }, à faire d'abord
local ORDER = { log = 1, todo = 2, low = 3, done = 4 }
local function QuestsOf(d)
    local out, mine = {}, UnitLevel("player") or 1
    for _, id in ipairs(d.quests) do
        local name = Q(id, "name")
        if type(name) == "string" and name ~= "" and ForMe(id) then
            local req = tonumber(Q(id, "requiredLevel")) or 0
            local state = Done(id) and "done" or (InLog(id) and "log") or ((req > mine) and "low") or "todo"
            out[#out + 1] = { id = id, name = name, level = tonumber(Q(id, "questLevel")) or 0, req = req,
                state = state, starter = Starter(id) }
        end
    end
    table.sort(out, function(a, b)
        if ORDER[a.state] ~= ORDER[b.state] then return ORDER[a.state] < ORDER[b.state] end
        if a.level ~= b.level then return a.level < b.level end
        return a.name < b.name
    end)
    return out
end
CQ.DungeonQuestsOf = QuestsOf

------------------------------------------------------------------ la fenêtre
local win, rows, current = nil, {}, nil
local COLORS = { done = "|cff55ff55", log = "|cffffd100", todo = "|cffffffff", low = "|cff808080" }
local MARK = { done = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t", log = "|TInterface\\GossipFrame\\ActiveQuestIcon:14|t",
    todo = "|TInterface\\GossipFrame\\AvailableQuestIcon:14|t", low = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:14|t" }
local MAX_ROWS = 22
local Render

local function Row(i)
    if rows[i] then return rows[i] end
    local b = CreateFrame("Button", nil, win)
    b:SetSize(470, 17)
    b.txt = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.txt:SetAllPoints()
    b.txt:SetJustifyH("LEFT")
    b:SetScript("OnClick", function(self)
        local s = self.e and self.e.starter
        if s and not s.item and CQ.PointToSource then safe("donjons", CQ.PointToSource, s) end
    end)
    b:SetScript("OnEnter", function(self)
        local e = self.e
        if not e then return end
        Tip(self, e.name, 1, 0.82, 0, "ANCHOR_RIGHT")
        GameTooltip:AddLine(string.format(T("Niveau %d, à partir du niveau %d", "Level %d, from level %d"), e.level, e.req), 1, 1, 1)
        if e.starter then
            if e.starter.item then
                GameTooltip:AddLine(string.format(T("Commence avec l'objet %s (souvent trouvé dans le donjon).",
                    "Starts with the item %s (often found in the dungeon)."), e.starter.name), 1, 1, 1, true)
            else
                GameTooltip:AddLine(string.format(T("Donnée par %s", "Given by %s"), e.starter.name
                    .. (e.starter.zone and (" (" .. e.starter.zone .. ")") or "")), 1, 1, 1, true)
                GameTooltip:AddLine(T("Clic : la flèche vers ce personnage", "Click: the arrow to this character"), 0.6, 0.8, 1)
            end
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", TipHide)
    rows[i] = b
    return b
end

local function SmallButton(label, x)
    local b = CreateFrame("Button", nil, win)
    b:SetSize(22, 20)
    b:SetPoint("TOPLEFT", x, -10)
    b.txt = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    b.txt:SetAllPoints()
    b.txt:SetText(label)
    return b
end

local function BuildWindow()
    win = CreateFrame("Frame", "ChillQuestDungeons", UIParent)
    win:SetSize(500, 120)
    win:SetPoint("CENTER", 0, 40)
    win:SetFrameStrata("DIALOG")
    win.bg = win:CreateTexture(nil, "BACKGROUND")
    win.bg:SetAllPoints()
    win.bg:SetColorTexture(0.05, 0.05, 0.07, 0.94)
    if CQ.Skin then CQ.Skin(win, true) end
    CQ.Movable(win, "dungeons")
    win.prev = SmallButton("<", 10)
    win.prev:SetScript("OnClick", function() if current and current > 1 then current = current - 1 Render() end end)
    win.next = SmallButton(">", 34)
    win.next:SetScript("OnClick", function() if current and dungeons and current < #dungeons then current = current + 1 Render() end end)
    win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    win.title:SetPoint("TOPLEFT", 62, -12)
    win.title:SetWidth(400)
    win.title:SetJustifyH("LEFT")
    win.sub = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.sub:SetPoint("TOPLEFT", 14, -36)
    win.sub:SetWidth(470)
    win.sub:SetJustifyH("LEFT")
    local x = CreateFrame("Button", nil, win)
    x:SetSize(18, 18)
    x:SetPoint("TOPRIGHT", -8, -8)
    x.txt = x:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    x.txt:SetAllPoints()
    x.txt:SetText("|cffff5555X|r")
    x:SetScript("OnClick", function() win:Hide() end)
    win:RegisterEvent("QUEST_LOG_UPDATE")
    win:SetScript("OnEvent", CQ.Auto(function(self) if self:IsShown() then safe("donjons", Render) end end))
    CQ.OnLanguage(function() if win:IsShown() then Render() end end)
    win:Hide()
end

Render = function()
    local list = dungeons
    if not list or #list == 0 then
        win.title:SetText(T("Quêtes des donjons", "Dungeon quests"))
        win.sub:SetText(T("Il faut la base QuestieDB (installée avec Questie) pour connaître les quêtes des donjons.",
            "The QuestieDB database (installed with Questie) is needed to know the dungeon quests."))
        for _, r in ipairs(rows) do r:Hide() end
        win:SetHeight(70)
        return
    end
    current = math.max(1, math.min(#list, current or 1))
    local d = list[current]
    local qs = QuestsOf(d)
    win.title:SetText("|cffffd100" .. d.name .. "|r  |cff999999" .. string.format(T("(quêtes vers le niveau %d)", "(quests around level %d)"), d.level) .. "|r")
    local n = { done = 0, log = 0, todo = 0, low = 0 }
    for _, e in ipairs(qs) do n[e.state] = n[e.state] + 1 end
    win.sub:SetText(string.format(T("%d à prendre, %d dans ton journal, %d faite(s). Clic sur une quête : la flèche vers son donneur.",
        "%d to pick up, %d in your log, %d done. Click a quest: the arrow to its giver."), n.todo + n.low, n.log, n.done))
    local shown = math.min(#qs, MAX_ROWS)
    for i = 1, shown do
        local e, r = qs[i], Row(i)
        r.e = e
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 16, -56 - (i - 1) * 17)
        local where = e.starter and ("  |cff999999" .. (e.starter.item and T("objet : ", "item: ") or "") .. e.starter.name
            .. (e.starter.zone and (", " .. e.starter.zone) or "") .. "|r") or ""
        r.txt:SetText(MARK[e.state] .. " " .. COLORS[e.state] .. "[" .. e.level .. "] " .. e.name .. "|r" .. where)
        r:Show()
    end
    for i = shown + 1, #rows do rows[i]:Hide() end
    win:SetHeight(68 + math.max(1, shown) * 17)
    win.prev:SetShown(current > 1)
    win.next:SetShown(current < #list)
end

-- le donjon dont les quêtes sont les plus proches de ton niveau
local function Closest()
    local list, mine = dungeons, UnitLevel("player") or 1
    local best, bd = 1, nil
    for i, d in ipairs(list or {}) do
        local dist = math.abs(d.level - (mine + 2))
        if not bd or dist < bd then best, bd = i, dist end
    end
    return best
end

-- ouvre la fenêtre ; area : un donjon précis (clic droit sur son entrée), sinon le plus proche de ton niveau
local function Open(area)
    if not win then BuildWindow() end
    Build()
    if area and dungeons then
        for i, d in ipairs(dungeons) do if d.area == area then current = i end end
    elseif not current then
        current = Closest()
    end
    if win:IsShown() and not area then win:Hide() return end
    win:Show()
    Render()
end
CQ.DungeonQuestsOpen = function(area) safe("donjons", Open, area) end
CQ.DungeonRows = rows

-- infobulle de l'entrée d'un donjon (MapPins.lua) : combien de quêtes
CQ.DungeonQuestCount = function(area)
    if not (DB and DB.dungeonq and DB.dungeonq.on) then return nil end
    local list = Build()
    for _, d in ipairs(list or {}) do
        if d.area == area then
            local qs, todo, log = QuestsOf(d), 0, 0
            for _, e in ipairs(qs) do
                if e.state == "todo" or e.state == "low" then todo = todo + 1 elseif e.state == "log" then log = log + 1 end
            end
            return todo, log
        end
    end
end

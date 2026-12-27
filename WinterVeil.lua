-- ChillQuest - la fête du Voile d'hiver (idée du 21/12, comme Feast of Winter Veil, en simple) :
-- pendant la fête (du 15 décembre au 2 janvier), une fenêtre liste les quêtes de la fête pour ta faction :
-- faites (vert), en cours (jaune), à prendre (blanc), et les cadeaux qui n'arrivent que le 25 décembre.
-- Un clic sur une quête met la flèche sur le personnage qui la donne.
-- Les numéros des quêtes sont ceux que Questie utilise pour la fête ; leurs noms, donneurs et positions
-- viennent de la base QuestieDB (déjà installée avec Questie). Un message à la connexion, une fois par jour,
-- avec un lien pour ouvrir la fenêtre ; aussi un bouton dans les options (page Quêtes).
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, safe, On, Print, Tip, TipHide = CQ.T, CQ.safe, CQ.On, CQ.Print, CQ.Tip, CQ.TipHide
local DB
CQ.UseDB(function(db) DB = db end)

-- { numéro, cadeau (25/12 au 2/1) ? , Nouvel An (31/12) ? }
local QUESTS = {
    { 6961 }, { 7021 }, { 7022 }, { 7023 }, { 7024 },      -- Le Grand-père Hiver est là !
    { 6962 }, { 7025 },                                    -- Friandises pour le Grand-père Hiver
    { 7063 }, { 7061 },                                    -- La fête du Voile d'hiver
    { 7062 }, { 6964 },                                    -- La raison de la fête
    { 7043 }, { 6983 },                                    -- Quel sale type...
    { 6984 }, { 7045 },                                    -- Un merci des Pâturages de Fumebois
    { 8763 }, { 8799 },                                    -- Le héros du jour
    { 8762 }, { 8746 },                                    -- Metzen le renne
    { 8744, true }, { 8767, true }, { 8768, true }, { 8769, true }, { 8788, true }, { 8803, true },
    { 8827, true }, { 8828, true },                        -- cadeaux sous l'arbre
    { 8860, false, true }, { 8861, false, true },          -- Nouvel An
}
CQ.WINTER_QUESTS = QUESTS

local ALLIANCE, HORDE = 1 + 4 + 8 + 64, 2 + 16 + 32 + 128     -- humain, nain, elfe de la nuit, gnome / orc...

local function Today()
    local d = date("*t")
    return d.month, d.day, d.year
end

-- la fête est-elle en cours ? (du 15/12 au 2/1)
local function Active()
    local m, d = Today()
    return (m == 12 and d >= 15) or (m == 1 and d <= 2)
end
CQ.WinterVeilActive = Active

local function GiftsOpen()
    local m, d = Today()
    return (m == 12 and d >= 25) or (m == 1 and d <= 2)
end
local function NewYear()
    local m, d = Today()
    return (m == 12 and d == 31) or (m == 1 and d == 1)
end

local function Q(id, field) return CQ.QDB and CQ.QDB("Quest", id, field) end

local function ForMe(id)
    local req = tonumber(Q(id, "requiredRaces")) or 0
    if req == 0 then return true end
    local grp = UnitFactionGroup and UnitFactionGroup("player")
    local lib = _G.LibQuestieDB
    local masks = type(lib) == "table" and type(lib.Enum) == "table" and lib.Enum.factionRaceMasks
    local mask = (type(masks) == "table" and tonumber(masks[grp or ""]))
        or (grp == "Horde" and HORDE) or (grp == "Alliance" and ALLIANCE) or nil
    if not mask then return true end
    local b = 1                                  -- un bit en commun ? (sans la bibliothèque bit)
    while b <= 2048 do
        if math.floor(req / b) % 2 == 1 and math.floor(mask / b) % 2 == 1 then return true end
        b = b * 2
    end
    return false
end

local function Done(id)
    local f = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted
    if not f then return false end
    local ok, v = pcall(f, id)
    return ok and v == true
end
local function InLog(id)
    local f = C_QuestLog and C_QuestLog.GetLogIndexForQuestID
    if not f then return false end
    local ok, v = pcall(f, id)
    return ok and type(v) == "number" and v > 0
end

-- le personnage (ou l'objet) qui donne la quête : { kind, id, name, zone } pour la flèche
local function Starter(id)
    local by = Q(id, "startedBy")
    if type(by) ~= "table" then return nil end
    for k, kind in ipairs({ "Npc", "Object" }) do
        local list = by[k]
        if type(list) == "table" then
            for _, sid in ipairs(list) do
                local name = CQ.QDB(kind, sid, "name")
                if type(name) == "string" and name ~= "" then
                    return { kind = kind, id = sid, name = name, zone = CQ.AreaName and CQ.AreaName(CQ.QDB(kind, sid, "zoneID")) }
                end
            end
        end
    end
end

-- les quêtes de la fête pour toi : { {id, name, state, starter} } ; state : done / log / todo / later
local function List()
    local out = {}
    if not (CQ.QDB and _G.LibQuestieDB) then return out end
    for _, q in ipairs(QUESTS) do
        local id = q[1]
        local name = Q(id, "name")
        if type(name) == "string" and name ~= "" and ForMe(id) then
            local state = Done(id) and "done" or (InLog(id) and "log") or "todo"
            if state == "todo" and ((q[2] and not GiftsOpen()) or (q[3] and not NewYear())) then state = "later" end
            out[#out + 1] = { id = id, name = name, state = state, starter = Starter(id), gift = q[2], newYear = q[3] }
        end
    end
    return out
end
CQ.WinterVeilList = List

------------------------------------------------------------------ la fenêtre
local win, rows = nil, {}
local COLORS = { done = "|cff55ff55", log = "|cffffd100", todo = "|cffffffff", later = "|cff808080" }
local MARK = { done = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t", log = "|TInterface\\GossipFrame\\ActiveQuestIcon:14|t",
    todo = "|TInterface\\GossipFrame\\AvailableQuestIcon:14|t", later = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:14|t" }

local Render

local function Row(i)
    if rows[i] then return rows[i] end
    local b = CreateFrame("Button", nil, win)
    b:SetSize(400, 18)
    b.txt = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.txt:SetAllPoints()
    b.txt:SetJustifyH("LEFT")
    b:SetScript("OnClick", function(self)
        if self.e and self.e.starter and CQ.PointToSource then safe("voile d'hiver", CQ.PointToSource, self.e.starter) end
    end)
    b:SetScript("OnEnter", function(self)
        local e = self.e
        if not e then return end
        Tip(self, e.name, 1, 0.82, 0, "ANCHOR_RIGHT")
        if e.starter then
            GameTooltip:AddLine(string.format(T("Donnée par %s", "Given by %s"), e.starter.name
                .. (e.starter.zone and (" (" .. e.starter.zone .. ")") or "")), 1, 1, 1, true)
            GameTooltip:AddLine(T("Clic : la flèche vers ce personnage", "Click: the arrow to this character"), 0.6, 0.8, 1)
        end
        if e.state == "later" then
            GameTooltip:AddLine(e.gift and T("Les cadeaux s'ouvrent à partir du 25 décembre.", "Presents can be opened from December 25.")
                or T("Seulement le 31 décembre et le 1er janvier.", "Only on December 31 and January 1."), 0.8, 0.8, 0.8, true)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", TipHide)
    rows[i] = b
    return b
end

local function Build()
    win = CreateFrame("Frame", "ChillQuestWinterVeil", UIParent)
    win:SetSize(430, 120)
    win:SetPoint("CENTER", 0, 60)
    win:SetFrameStrata("DIALOG")
    win.bg = win:CreateTexture(nil, "BACKGROUND")
    win.bg:SetAllPoints()
    win.bg:SetColorTexture(0.04, 0.07, 0.1, 0.94)
    if CQ.Skin then CQ.Skin(win, true) end
    CQ.Movable(win, "winterveil")
    win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    win.title:SetPoint("TOPLEFT", 14, -12)
    CQ.SetL(win.title, "|cff9fd5ffFête du Voile d'hiver|r", "|cff9fd5ffFeast of Winter Veil|r")
    win.sub = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.sub:SetPoint("TOPLEFT", 14, -34)
    win.sub:SetWidth(400)
    win.sub:SetJustifyH("LEFT")
    local x = CreateFrame("Button", nil, win)
    x:SetSize(18, 18)
    x:SetPoint("TOPRIGHT", -8, -8)
    x.txt = x:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    x.txt:SetAllPoints()
    x.txt:SetText("|cffff5555X|r")
    x:SetScript("OnClick", function() win:Hide() end)
    win.close = x
    win:RegisterEvent("QUEST_LOG_UPDATE")
    win:SetScript("OnEvent", CQ.Auto(function(self) if self:IsShown() then safe("voile d'hiver", Render) end end))
    CQ.OnLanguage(function() if win:IsShown() then Render() end end)
    win:Hide()
end

Render = function()
    local list = List()
    local done, left = 0, 0
    for _, e in ipairs(list) do
        if e.state == "done" then done = done + 1 elseif e.state ~= "later" then left = left + 1 end
    end
    if not (CQ.QDB and _G.LibQuestieDB) then
        win.sub:SetText(T("Il faut la base QuestieDB (installée avec Questie) pour connaître les quêtes de la fête.",
            "The QuestieDB database (installed with Questie) is needed to know the festival quests."))
    elseif not Active() then
        win.sub:SetText(T("La fête a lieu du 15 décembre au 2 janvier.", "The festival runs from December 15 to January 2."))
    else
        win.sub:SetText(string.format(T("%d faite(s), %d à faire. Clic sur une quête : la flèche vers son donneur.",
            "%d done, %d to do. Click a quest: the arrow to its giver."), done, left))
    end
    for i, e in ipairs(list) do
        local r = Row(i)
        r.e = e
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 16, -54 - (i - 1) * 18)
        local where = e.starter and ("  |cff999999" .. e.starter.name .. (e.starter.zone and (", " .. e.starter.zone) or "") .. "|r") or ""
        r.txt:SetText(MARK[e.state] .. " " .. COLORS[e.state] .. e.name .. "|r" .. where)
        r:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    win:SetHeight(66 + math.max(1, #list) * 18)
    return done, left
end

local function Open()
    if not win then Build() end
    if win:IsShown() then win:Hide() return end
    win:Show()
    Render()
end
CQ.WinterVeilOpen = function() safe("voile d'hiver", Open) end
CQ.WinterVeilRender = function() if win and win:IsShown() then return Render() end end
CQ.WinterVeilRows = rows

------------------------------------------------------------------ message à la connexion, une fois par jour
On("PLAYER_LOGIN", function()
    if not (DB and DB.winterveil and DB.winterveil.on) or not Active() then return end
    C_Timer.After(8, function()
        safe("voile d'hiver", function()
            local m, d, y = Today()
            local key = y .. "-" .. m .. "-" .. d .. "-" .. (UnitName("player") or "")
            if DB.winterveil.told == key then return end
            local left = 0
            for _, e in ipairs(List()) do if e.state == "todo" or e.state == "log" then left = left + 1 end end
            if left == 0 then return end
            DB.winterveil.told = key
            Print(string.format(T("C'est la fête du Voile d'hiver : %d quête(s) à faire. ", "It's the Feast of Winter Veil: %d quest(s) to do. "), left)
                .. CQ.Link("Voir la liste", "See the list", "winterveil", CQ.WinterVeilOpen))
        end)
    end)
end)

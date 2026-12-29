-- ChillQuest - abandonner d'un coup les quêtes grises : celles devenues trop faciles pour ton niveau
-- (elles ne rapportent presque plus d'XP et encombrent le journal). Idée de RecklessAbandon, en simple.
-- On garde toujours : les quêtes finies (à rendre), et celles que tu as mises de côté (/chill abandon garder N).
-- Une fenêtre demande toujours la confirmation, avec la liste. Les quêtes partent une par une, un peu
-- espacées : le serveur peut ignorer des abandons envoyés tous en même temps ; on vérifie ensuite.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, Print, safe = CQ.T, CQ.Print, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local GAP = 0.3          -- secondes entre deux abandons
local busy = false

-- écart de niveau au-delà duquel une quête est grise (celui du jeu s'il le donne)
local function GreyGap(level)
    for _, fn in ipairs({ GetQuestGreenRange, UnitQuestTrivialLevelRange }) do
        if type(fn) == "function" then
            local ok, v = pcall(fn, "player")
            if ok and type(v) == "number" and v > 0 then return v end
        end
    end
    -- règle de WoW classique
    if level <= 5 then return 5 end
    if level <= 39 then return math.floor(level / 10) + 5 end
    if level <= 59 then return math.floor(level / 5) + 1 end
    return 9
end

local function Finished(id)
    local q = C_QuestLog
    local ok, v = pcall(function()
        return (q.ReadyForTurnIn and q.ReadyForTurnIn(id)) or (q.IsComplete and q.IsComplete(id))
    end)
    return ok and v and true or false
end

-- quête qu'on regretterait de jeter : de classe, de métier, ou suivie d'une autre (27/12)
local CRAFTS = { ["Artisanat"] = true, ["Crafting"] = true, ["Alchimie"] = true, ["Couture"] = true, ["Forge"] = true,
    ["Ingénierie"] = true, ["Enchantement"] = true, ["Travail du cuir"] = true, ["Cuisine"] = true, ["Secourisme"] = true,
    ["Pêche"] = true, ["Herboristerie"] = true, ["Minage"] = true, ["Dépeçage"] = true, ["Alchemy"] = true,
    ["Tailoring"] = true, ["Blacksmithing"] = true, ["Engineering"] = true, ["Enchanting"] = true,
    ["Leatherworking"] = true, ["Cooking"] = true, ["First Aid"] = true, ["Fishing"] = true }
local function Precious(id, zone)
    if zone and zone == UnitClass("player") then return T("classe", "class") end
    if zone and (CRAFTS[zone] or zone == TRADE_SKILLS) then return T("métier", "profession") end
    if CQ.ChainInfo then
        local _, i, n = CQ.ChainInfo(id)
        if i and i < n then return T("suite", "chain") end
    end
end

-- les quêtes grises du journal : { {id=, title=, level=, kept=}, ... }, mises de côté comprises
local function GreyQuests()
    local out = {}
    local q = C_QuestLog
    if not (q and q.GetNumQuestLogEntries and q.GetInfo) then return out end
    local me = UnitLevel("player") or 1
    local limit = me - GreyGap(me)
    local zone
    for i = 1, q.GetNumQuestLogEntries() do
        local info = q.GetInfo(i)
        if info and info.isHeader then zone = info.title
        elseif info and not info.isHidden and info.questID then
            local lvl = tonumber(info.level) or tonumber(info.difficultyLevel)
            if lvl and lvl > 0 and lvl < limit and not Finished(info.questID) then
                out[#out + 1] = { id = info.questID, title = info.title or "?", level = lvl,
                                  kept = DB.abandon.keep[info.questID] and true or false,
                                  precious = Precious(info.questID, zone) }
            end
        end
    end
    return out
end

local function ToAbandon()
    local out = {}
    for _, g in ipairs(GreyQuests()) do if not (g.kept or g.precious) then out[#out + 1] = g end end
    return out
end

local function OnQuest(id)
    if C_QuestLog.IsOnQuest then return C_QuestLog.IsOnQuest(id) and true or false end
    return C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(id) ~= nil
end

local function AbandonOne(id)
    if not OnQuest(id) then return end
    local q = C_QuestLog
    if q.CanAbandonQuest and not q.CanAbandonQuest(id) then return end
    if q.SetSelectedQuest then q.SetSelectedQuest(id) end
    if q.SetAbandonQuest then q.SetAbandonQuest() elseif SetAbandonQuest then SetAbandonQuest() end
    if q.AbandonQuest then q.AbandonQuest() elseif AbandonQuest then AbandonQuest() end
end

local function Run(list)
    if busy then return end
    busy = true
    for i, g in ipairs(list) do
        C_Timer.After((i - 1) * GAP, function() safe("abandon", AbandonOne, g.id) end)
    end
    C_Timer.After((#list - 1) * GAP + 1.5, function()
        busy = false
        local done, left = 0, {}
        for _, g in ipairs(list) do
            if OnQuest(g.id) then left[#left + 1] = g.title else done = done + 1 end
        end
        Print(string.format(T("Quêtes grises abandonnées : %d.", "Grey quests abandoned: %d."), done))
        if #left > 0 then
            Print("|cffff5555" .. T("Le jeu a gardé : ", "The game kept: ") .. table.concat(left, ", ") .. "|r")
        end
    end)
end

-- fenêtre de confirmation (celle du jeu)
local pending
local function Ask()
    if busy then return end
    if InCombatLockdown() then
        Print("|cffff5555" .. T("Pas en combat : réessaie après.", "Not in combat: try again afterwards.") .. "|r")
        return
    end
    local list = ToAbandon()
    if #list == 0 then
        Print(T("Aucune quête grise à abandonner.", "No grey quests to abandon."))
        return
    end
    pending = list
    local names = {}
    for i, g in ipairs(list) do
        if i > 8 then names[#names + 1] = "..." break end
        names[#names + 1] = string.format("[%d] %s", g.level, g.title)
    end
    if not StaticPopupDialogs then Run(list) return end      -- pas de fenêtre possible : on fait sans
    StaticPopupDialogs.CHILLQUEST_ABANDON = StaticPopupDialogs.CHILLQUEST_ABANDON or {
        button1 = YES or "Oui", button2 = NO or "Non",
        OnAccept = function() if pending then Run(pending) pending = nil end end,
        OnCancel = function() pending = nil end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopupDialogs.CHILLQUEST_ABANDON.text = string.format(
        T("Abandonner %d quête(s) grise(s) ?\n\n%s\n\nLes quêtes finies et celles mises de côté sont gardées.",
          "Abandon %d grey quest(s)?\n\n%s\n\nFinished quests and the ones set aside are kept."),
        #list, table.concat(names, "\n")):gsub("%%", "%%%%")     -- le jeu repasse le texte dans string.format
    StaticPopup_Show("CHILLQUEST_ABANDON")
end

local function PrintList()
    local list = GreyQuests()
    if #list == 0 then
        Print(T("Aucune quête grise dans ton journal.", "No grey quests in your log."))
        return
    end
    Print(T("Quêtes grises (un clic sur [Garder] : mise de côté, jamais abandonnée ; un 2e clic la rend abandonnable) :",
        "Grey quests (click [Keep]: set aside, never abandoned; click again to make it abandonable):"))
    for i, g in ipairs(list) do
        local id = g.id
        local link = CQ.Link(g.kept and "Ne plus garder" or "Garder", g.kept and "Stop keeping" or "Keep", "keep" .. id, function()
            DB.abandon.keep[id] = (not DB.abandon.keep[id]) or nil
            Print(string.format(DB.abandon.keep[id] and T("%s : mise de côté, jamais abandonnée.", "%s: set aside, never abandoned.")
                or T("%s : de nouveau abandonnable.", "%s: can be abandoned again."), g.title))
        end)
        Print(string.format("  %d. [%d] %s%s  %s", i, g.level, g.title,
            g.kept and (" |cff55ff55" .. T("(gardée)", "(kept)") .. "|r") or "", link))
    end
end

-- /chill abandon [liste | garder N]
local function AbandonCommand(arg)
    arg = arg or ""
    local n = arg:match("^garder%s+(%d+)$") or arg:match("^keep%s+(%d+)$")
    if n then
        local g = GreyQuests()[tonumber(n)]
        if not g then Print(T("Pas de quête grise à ce numéro (voir /chill abandon liste).", "No grey quest with that number (see /chill abandon list).")) return end
        DB.abandon.keep[g.id] = (not g.kept) or nil
        Print(string.format(g.kept and T("%s : de nouveau abandonnable.", "%s: can be abandoned again.")
            or T("%s : mise de côté, jamais abandonnée.", "%s: set aside, never abandoned."), g.title))
    elseif arg == "liste" or arg == "list" then
        PrintList()
    else
        Ask()
    end
end

------------------------------------------------------------------ faire de la place (27/12, « bloqué à 40 »)
-- La limite du journal vient du serveur. Une fenêtre, ouverte par un bouton posé sur le journal de la carte,
-- range les quêtes en commençant par celles qu'on peut jeter : grises, trop dures, de groupe, pas commencées.
-- Un abandon demande deux clics sur la même ligne.
local ROWS = 14
local win, offset, sortBy, armed = nil, 0, 1, nil
local SORTS = { { "À jeter d'abord", "Drop first" }, { "Par zone", "By zone" }, { "Par niveau", "By level" } }

-- les onglets : quelles quêtes montrer
local KINDS = { { "all", "Toutes", "All" }, { "here", "Ici", "Here" }, { "dungeon", "Donjon", "Dungeon" },
    { "group", "Groupe", "Group" }, { "class", "Classe", "Class" }, { "craft", "Métier", "Profession" },
    { "grey", "Grises", "Grey" } }
local kind = "all"

local function MaxQuests()
    local fn = C_QuestLog.GetMaxNumQuestsCanAccept
    local ok, v = pcall(function() return fn and fn() end)
    return (ok and type(v) == "number" and v > 0) and v or 40
end

local function Progress(id)
    local ok, objs = pcall(function() return C_QuestLog.GetQuestObjectives(id) end)
    local done, need = 0, 0
    for _, o in ipairs(ok and objs or {}) do
        local n = tonumber(o.numRequired) or 0
        done = done + math.min(tonumber(o.numFulfilled) or 0, n)
        need = need + n
    end
    return done, need
end

-- toutes les quêtes, chacune avec son rang : 1 grise, 2 trop dure, 3 de groupe, 4 pas commencée, 5 en cours,
-- 6 à rendre, 7 gardée
local function AllQuests()
    local out, zone = {}, "?"
    local q = C_QuestLog
    if not (q and q.GetNumQuestLogEntries and q.GetInfo) then return out end
    local grey = {}
    for _, g in ipairs(GreyQuests()) do grey[g.id] = true end
    local me = UnitLevel("player") or 1
    for i = 1, q.GetNumQuestLogEntries() do
        local info = q.GetInfo(i)
        if info and info.isHeader then
            zone = info.title or "?"
        elseif info and not info.isHidden and info.questID then
            local id = info.questID
            local e = { id = id, title = info.title or "?", zone = zone, level = tonumber(info.level) or 0 }
            local done, need = Progress(id)
            e.is = { all = true,
                here = zone == ((GetRealZoneText and GetRealZoneText()) or ""),
                dungeon = CQ.IsInstanceQuest and CQ.IsInstanceQuest(e) and true or false,
                group = CQ.QuestTag and CQ.QuestTag({ id = id, group = info.suggestedGroup }) == "+" or false,
                class = zone == UnitClass("player"),
                craft = CRAFTS[zone] or zone == TRADE_SKILLS or false,
                grey = grey[id] or false }
            if Finished(id) then
                e.rank, e.state = 6, "|cff55ff55" .. T("à rendre", "turn in") .. "|r"
            else
                e.state = need > 0 and (done .. "/" .. need) or ""
                if grey[id] then e.rank, e.why = 1, "|cff9d9d9d" .. T("grise", "grey") .. "|r"
                elseif e.level >= me + 5 then e.rank, e.why = 2, "|cffff5555" .. T("trop dure", "too hard") .. "|r"
                elseif e.is.group then e.rank, e.why = 3, "|cffffa040" .. T("groupe", "group") .. "|r"
                elseif done == 0 then e.rank, e.why = 4, T("pas commencée", "not started")
                else e.rank = 5 end
            end
            local precious = e.rank ~= 6 and Precious(id, zone)
            if precious then e.rank, e.why = 5.5, "|cff71d5ff" .. precious .. "|r" end
            e.kept = DB.abandon.keep[id] and true or false
            if e.kept then e.rank = 7 end
            out[#out + 1] = e
        end
    end
    table.sort(out, function(a, b)
        if sortBy == 1 and a.rank ~= b.rank then return a.rank < b.rank end
        if sortBy == 2 and a.zone ~= b.zone then return a.zone < b.zone end
        if a.level ~= b.level then return a.level < b.level end
        return a.title < b.title
    end)
    return out
end

local function Refresh()
    if not (win and win:IsShown()) then return end
    local all = AllQuests()
    local list, counts = {}, {}
    for _, e in ipairs(all) do
        for k, v in pairs(e.is) do if v then counts[k] = (counts[k] or 0) + 1 end end
        if e.is[kind] then list[#list + 1] = e end
    end
    for _, b in ipairs(win.tabs) do
        local k = b.kind
        b.txt:SetText((kind == k[1] and "|cffffd100" or "|cff9a9a9a") .. T(k[2], k[3]) .. " " .. (counts[k[1]] or 0) .. "|r")
    end
    offset = math.max(0, math.min(offset, #list - ROWS))
    win.title:SetText(string.format(T("Faire de la place : %d/%d quêtes", "Make room: %d/%d quests"), #all, MaxQuests()))
    CQ.SetL(win.sort.txt, SORTS[sortBy][1], SORTS[sortBy][2])
    local n = #ToAbandon()
    win.grey.txt:SetText(string.format(T("Abandonner les grises (%d)", "Abandon the grey ones (%d)"), n))
    win.grey:SetShown(n > 0)
    win.page:SetText(#list > ROWS and string.format("%d-%d / %d", offset + 1, offset + ROWS, #list) or "")
    for i = 1, ROWS do
        local r, e = win.rows[i], list[offset + i]
        r.item = e
        r:SetShown(e ~= nil)
        if e then
            local c = GetQuestDifficultyColor and GetQuestDifficultyColor(e.level)
            r.txt:SetText(string.format("[%d] %s", e.level, e.title))
            if type(c) == "table" and c.r then r.txt:SetTextColor(c.r, c.g, c.b) else r.txt:SetTextColor(1, 0.82, 0) end
            r.zone:SetText(e.zone)
            r.state:SetText(e.why and (e.why .. (e.state ~= "" and ("  " .. e.state) or "")) or e.state)
            r.keep.txt:SetText(e.kept and ("|cff55ff55" .. T("gardée", "kept") .. "|r") or T("Garder", "Keep"))
            r.drop.txt:SetText(armed == e.id and ("|cffff5555" .. T("Sûr ?", "Sure?") .. "|r") or T("Jeter", "Drop"))
            r.drop:SetShown(not e.kept)
        end
    end
end

local function Text(parent, size, w, x)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, size, "")
    fs:SetPoint("LEFT", x, 0)
    fs:SetWidth(w)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function Build()
    local f = CreateFrame("Frame", "ChillQuestRoom", UIParent)
    f:SetSize(660, 116 + ROWS * 22)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.title = f:CreateFontString(nil, "OVERLAY")
    f.title:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
    f.title:SetPoint("TOP", 0, -12)
    CQ.Skin(f, nil, true)
    f.sort = CQ.MakeButton(f, "À jeter d'abord", "Drop first", 130, 0.25, 0.3, 0.45)
    f.sort:SetPoint("TOPLEFT", 14, -30)
    f.sort:SetScript("OnClick", function() sortBy, offset, armed = sortBy % #SORTS + 1, 0, nil Refresh() end)
    f.tabs = {}
    for i, k in ipairs(KINDS) do
        local b = CQ.MakeButton(f, nil, nil, 86, 0.2, 0.2, 0.25)
        b:SetPoint("TOPLEFT", 14 + (i - 1) * 91, -56)
        b.kind = k
        b:SetScript("OnClick", function() kind, offset, armed = k[1], 0, nil Refresh() end)
        f.tabs[i] = b
    end
    f.page = f:CreateFontString(nil, "OVERLAY")
    f.page:SetFont(STANDARD_TEXT_FONT, 10, "")
    f.page:SetPoint("TOPRIGHT", -16, -36)
    f.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, f)
        r:SetSize(632, 20)
        r:SetPoint("TOPLEFT", 14, -84 - (i - 1) * 22)
        r.txt = Text(r, 11, 210, 0)
        r.zone = Text(r, 10, 130, 216)
        r.zone:SetTextColor(0.7, 0.7, 0.7)
        r.state = Text(r, 10, 142, 352)
        r.keep = CQ.MakeButton(r, nil, nil, 62, 0.25, 0.35, 0.25)
        r.keep:SetPoint("LEFT", 500, 0)
        r.keep:SetScript("OnClick", function()
            local e = r.item
            if not e then return end
            DB.abandon.keep[e.id] = (not e.kept) or nil
            armed = nil
            Refresh()
        end)
        r.drop = CQ.MakeButton(r, nil, nil, 60, 0.45, 0.2, 0.2)
        r.drop:SetPoint("LEFT", 568, 0)
        r.drop:SetScript("OnClick", function()
            local e = r.item
            if not e or e.kept then return end
            if armed ~= e.id then armed = e.id Refresh() return end
            armed = nil
            safe("abandon", AbandonOne, e.id)
            C_Timer.After(0.5, function() safe("place", Refresh) end)
        end)
        r.hl = r:CreateTexture(nil, "HIGHLIGHT")
        r.hl:SetAllPoints()
        r.hl:SetColorTexture(1, 1, 1, 0.08)
        r:SetScript("OnEnter", function(self)
            local e = self.item
            if not e then return end
            CQ.Tip(self, e.title, 1, 0.82, 0, "ANCHOR_RIGHT")
            local ok, objs = pcall(function() return C_QuestLog.GetQuestObjectives(e.id) end)
            for _, o in ipairs(ok and objs or {}) do
                if o.text then GameTooltip:AddLine(o.text, o.finished and 0.4 or 1, 1, o.finished and 0.4 or 1) end
            end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", CQ.TipHide)
        f.rows[i] = r
    end
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, d) offset, armed = offset - d * 3, nil Refresh() end)
    f.grey = CQ.MakeButton(f, nil, nil, 220, 0.45, 0.3, 0.2)
    f.grey:SetPoint("BOTTOMLEFT", 14, 10)
    f.grey:SetScript("OnClick", function() safe("abandon", Ask) end)
    f.done = CQ.MakeButton(f, "Fermer", "Close", 120, 0.35, 0.3, 0.25)
    f.done:SetPoint("BOTTOMRIGHT", -14, 10)
    f.done:SetScript("OnClick", function() f:Hide() end)
    f:Hide()
    CQ.Movable(f, "room")
    if UISpecialFrames then table.insert(UISpecialFrames, "ChillQuestRoom") end
    return f
end

CQ.MakeRoom = function()
    win = win or Build()
    if win:IsShown() then win:Hide() return end
    offset, armed = 0, nil
    win:Show()
    safe("place", Refresh)
end
CQ.On("QUEST_LOG_UPDATE", function() safe("place", Refresh) end)

-- les messages automatiques s'affichent à l'écran, pas dans le tchat (demandé le 27/12)
local function Say(msg) if CQ.Toast then CQ.Toast(msg) end end

------------------------------------------------------------------ journal presque plein
local warnedAt = 0
local function CheckFull()
    local n = #AllQuests()
    local max = MaxQuests()
    if n < max - 2 then warnedAt = 0 return end
    if n <= warnedAt then warnedAt = n return end
    warnedAt = n
    local text = n >= max and T("Journal plein : %d/%d quêtes", "Quest log full: %d/%d quests")
        or T("Journal presque plein : %d/%d quêtes", "Quest log almost full: %d/%d quests")
    Say(string.format(text, n, max))
end
CQ.On("QUEST_ACCEPTED", function() C_Timer.After(1, function() safe("journal plein", CheckFull) end) end)

------------------------------------------------------------------ tournée de rendu (les quêtes finies, la plus proche d'abord)
local touring, done = false, {}

local function Distance(id)
    local ok, d = pcall(function() return C_QuestLog.GetDistanceSqToQuest(id) end)
    return (ok and type(d) == "number") and d or math.huge
end

local function NextStop()
    if not touring then return end
    local list = {}
    for _, e in ipairs(CQ.ScanLog()) do
        if e.ready and not done[e.id] then list[#list + 1] = { id = e.id, title = e.title, d = Distance(e.id) } end
    end
    table.sort(list, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.title < b.title end)
    for _, e in ipairs(list) do
        if CQ.PointToQuest(e.id, true) then
            CQ.SelectQuest(e.id, true)
            local far = e.d < math.huge and string.format(" (%d m)", math.floor(math.sqrt(e.d) * 0.9144 + 0.5)) or ""
            Say(string.format(T("Tournée : |cffffd100%s|r%s, encore %d à rendre.", "Round: |cffffd100%s|r%s, %d left to turn in."),
                e.title, far, #list))
            return
        end
        done[e.id] = true                                    -- lieu inconnu : on passe à la suivante
    end
    touring = false
    Say(T("Tournée terminée : plus de quête à rendre dont on connaît le lieu.",
        "Round over: no more quests to turn in with a known location."))
end

CQ.TurnInTour = function()
    if touring then
        touring = false
        Say(T("Tournée de rendu arrêtée.", "Turn-in round stopped."))
        return
    end
    touring, done = true, {}
    safe("tournée", NextStop)
end
CQ.On("QUEST_TURNED_IN", function(id)
    if not touring then return end
    if id then done[id] = true end
    C_Timer.After(1, function() safe("tournée", NextStop) end)
end)

------------------------------------------------------------------ le trajet de la tournée sur la carte
-- un numéro sur chaque quête à rendre de la carte affichée : la plus proche de toi, puis la plus proche de
-- celle-là, et ainsi de suite (le même ordre que la flèche)
local numbers = {}

local function Route(map)
    local ok, spots = pcall(function() return C_QuestLog.GetQuestsOnMap(map) end)
    if not ok or type(spots) ~= "table" then return {} end
    local ready = {}
    for _, e in ipairs(CQ.ScanLog()) do if e.ready then ready[e.id] = true end end
    local left = {}
    for _, p in ipairs(spots) do
        if ready[p.questID] and p.x and p.y then left[#left + 1] = p end
    end
    local m, x, y = CQ.PlayerPos()
    if m ~= map or not x then x, y = 0.5, 0.5 end
    local route = {}
    while #left > 0 do
        local best, d
        for i, p in ipairs(left) do
            local v = (p.x - x) ^ 2 + (p.y - y) ^ 2
            if not d or v < d then best, d = i, v end
        end
        local p = table.remove(left, best)
        route[#route + 1], x, y = p, p.x, p.y
    end
    return route
end

local function DrawRoute()
    for _, f in ipairs(numbers) do f:Hide() end
    local wm = WorldMapFrame
    if not (touring and wm and wm:IsShown() and wm.GetMapID and wm.GetCanvas) then return end
    local canvas = wm:GetCanvas()
    local w, h = canvas:GetWidth(), canvas:GetHeight()
    local scale = (wm.GetCanvasScale and wm:GetCanvasScale()) or 1
    for i, p in ipairs(Route(wm:GetMapID())) do
        local f = numbers[i]
        if not f then
            f = CreateFrame("Frame", nil, canvas)
            f:SetSize(22, 22)
            f.txt = f:CreateFontString(nil, "OVERLAY")
            f.txt:SetFont(STANDARD_TEXT_FONT, 18, "THICKOUTLINE")
            f.txt:SetPoint("CENTER")
            f.txt:SetTextColor(0.3, 1, 0.3)
            numbers[i] = f
        end
        f.txt:SetText(i)
        f:SetFrameLevel(canvas:GetFrameLevel() + 2500)
        f:SetScale(1 / scale)
        f:ClearAllPoints()
        f:SetPoint("CENTER", canvas, "TOPLEFT", p.x * w * scale + 12, -p.y * h * scale + 12)
        f:Show()
    end
end
CQ.DrawTour = function() safe("tournée", DrawRoute) end

------------------------------------------------------------------ les boutons de la carte
-- sous le journal des quêtes ; carte en grand (sans journal) : en bas à droite, dans la carte
local mapButton, tourButton, herbButton

local function HerbText()
    herbButton.txt:SetText(DB.gather.map == false and T("Plantes : cachées", "Herbs: hidden")
        or T("Plantes : montrées", "Herbs: shown"))
    herbButton:SetShown(DB.gather.on and true or false)
end

local function PlaceButtons()
    if not mapButton then return end
    mapButton:ClearAllPoints()
    if QuestMapFrame and QuestMapFrame:IsShown() then
        mapButton:SetPoint("TOPRIGHT", QuestMapFrame, "BOTTOMRIGHT", -4, -10)
    else
        mapButton:SetPoint("BOTTOMRIGHT", WorldMapFrame, "BOTTOMRIGHT", -14, 30)
    end
    HerbText()
    DrawRoute()
end

local function AddMapButton()
    local wm = WorldMapFrame
    if mapButton or not wm then return end
    local function Btn(fr, en, w, r, g, b, fn)
        local btn = CQ.MakeButton(wm, fr, en, w, r, g, b)
        btn:SetFrameStrata("HIGH")
        btn:SetFrameLevel((wm:GetFrameLevel() or 1) + 60)
        btn:SetClampedToScreen(true)
        btn:SetScript("OnClick", function() safe("carte", fn) end)
        return btn
    end
    mapButton = Btn("Faire de la place", "Make room", 180, 0.45, 0.3, 0.15, function() CQ.MakeRoom() end)
    tourButton = Btn("Tournée de rendu", "Turn-in round", 180, 0.2, 0.4, 0.25, function() CQ.TurnInTour() DrawRoute() end)
    tourButton:SetPoint("RIGHT", mapButton, "LEFT", -10, 0)
    herbButton = Btn(nil, nil, 160, 0.25, 0.35, 0.45, function()
        DB.gather.map = DB.gather.map == false
        HerbText()
        if CQ.GatherRefresh then CQ.GatherRefresh() end
    end)
    herbButton:SetPoint("RIGHT", tourButton, "LEFT", -10, 0)
    local function Again() safe("carte", PlaceButtons) end
    if wm.HookScript then wm:HookScript("OnShow", Again) end
    if QuestMapFrame and QuestMapFrame.HookScript then
        QuestMapFrame:HookScript("OnShow", Again)
        QuestMapFrame:HookScript("OnHide", Again)
    end
    if hooksecurefunc and wm.OnMapChanged then hooksecurefunc(wm, "OnMapChanged", CQ.DrawTour) end
    if hooksecurefunc and wm.OnCanvasScaleChanged then hooksecurefunc(wm, "OnCanvasScaleChanged", CQ.DrawTour) end
    CQ.TourButton, CQ.HerbButton = tourButton, herbButton
    PlaceButtons()
end
CQ.On("PLAYER_LOGIN", AddMapButton)
CQ.On("QUEST_LOG_UPDATE", AddMapButton)
CQ.On("QUEST_TURNED_IN", function() C_Timer.After(1.2, CQ.DrawTour) end)

CQ.AbandonCommand, CQ.GreyQuests = AbandonCommand, GreyQuests

-- ChillQuest - abandonner d'un coup les quêtes grises : celles devenues trop faciles pour ton niveau
-- (elles ne rapportent presque plus d'XP et encombrent le journal). Idée de RecklessAbandon, en simple.
-- On garde toujours : les quêtes finies (à rendre), et celles que tu as mises de côté (/chill abandon garder N).
-- Une fenêtre demande toujours la confirmation, avec la liste. Les quêtes partent une par une, un peu
-- espacées : le serveur peut ignorer des abandons envoyés tous en même temps ; on vérifie ensuite.
local ADDON, CQ = ...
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

-- les quêtes grises du journal : { {id=, title=, level=, kept=}, ... }, mises de côté comprises
local function GreyQuests()
    local out = {}
    local q = C_QuestLog
    if not (q and q.GetNumQuestLogEntries and q.GetInfo) then return out end
    local me = UnitLevel("player") or 1
    local limit = me - GreyGap(me)
    for i = 1, q.GetNumQuestLogEntries() do
        local info = q.GetInfo(i)
        if info and not info.isHeader and not info.isHidden and info.questID then
            local lvl = tonumber(info.level) or tonumber(info.difficultyLevel)
            if lvl and lvl > 0 and lvl < limit and not Finished(info.questID) then
                out[#out + 1] = { id = info.questID, title = info.title or "?", level = lvl,
                                  kept = DB.abandon.keep[info.questID] and true or false }
            end
        end
    end
    return out
end

local function ToAbandon()
    local out = {}
    for _, g in ipairs(GreyQuests()) do if not g.kept then out[#out + 1] = g end end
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

CQ.AbandonCommand, CQ.GreyQuests = AbandonCommand, GreyQuests

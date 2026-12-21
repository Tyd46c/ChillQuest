-- ChillQuest - prendre et rendre les quêtes tout seul (comme Auto Quests ou Turn In, idée du 21/12).
-- Tu parles au personnage :
--   * « Prendre » : ses quêtes sont acceptées, une par une (pas les grises ni les répétables) ;
--   * « Rendre » : les quêtes finies sont rendues ; s'il faut choisir une récompense, ChillQuest prend
--     celle qu'il conseille (meilleure pour ta spé, sinon la plus chère) ; s'il n'en conseille aucune,
--     il te laisse choisir.
-- Shift enfoncé en parlant au personnage : rien d'automatique. Les deux sont éteints au départ.
local ADDON, CQ = ...
local T, safe = CQ.T, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local function On(what)
    local db = DB and DB.autoq
    return db and db[what] == true and not (IsShiftKeyDown and IsShiftKeyDown())
end

-- garde-fou : ne jamais reprendre la même quête en boucle si le jeu la repropose aussitôt
local last, lastAt = nil, 0
local function Fresh(key)
    local now = GetTime and GetTime() or 0
    if key == last and now - lastAt < 2 then return false end
    last, lastAt = key, now
    return true
end

local function GossipQuests()
    local G = C_GossipInfo
    if not G then return false end
    if On("turnin") and G.GetActiveQuests then
        for _, q in ipairs(G.GetActiveQuests() or {}) do
            if q.isComplete and q.questID and Fresh("a" .. q.questID) then
                G.SelectActiveQuest(q.questID)
                return true
            end
        end
    end
    if On("accept") and G.GetAvailableQuests then
        for _, q in ipairs(G.GetAvailableQuests() or {}) do
            if q.questID and not q.isTrivial and not q.repeatable and Fresh("n" .. q.questID) then
                G.SelectAvailableQuest(q.questID)
                return true
            end
        end
    end
    return false
end

-- vieux cadre « salutations » (plusieurs quêtes, pas de discussion)
local function GreetingQuests()
    if On("turnin") and GetNumActiveQuests then
        for i = 1, GetNumActiveQuests() do
            local title, done = GetActiveTitle(i)
            if done and Fresh("a" .. tostring(title)) then SelectActiveQuest(i) return end
        end
    end
    if On("accept") and GetNumAvailableQuests then
        for i = 1, GetNumAvailableQuests() do
            local trivial, _, repeatable = GetAvailableQuestInfo(i)
            if not trivial and not repeatable and Fresh("n" .. tostring(GetAvailableTitle and GetAvailableTitle(i) or i)) then
                SelectAvailableQuest(i)
                return
            end
        end
    end
end

CQ.On("GOSSIP_SHOW", function() safe("quêtes auto", GossipQuests) end)
CQ.On("QUEST_GREETING", function() safe("quêtes auto", GreetingQuests) end)

CQ.On("QUEST_DETAIL", function()
    if not On("accept") then return end
    if QuestGetAutoAccept and QuestGetAutoAccept() then
        if AcknowledgeAutoAcceptQuest then AcknowledgeAutoAcceptQuest() end
    elseif AcceptQuest then
        AcceptQuest()
    end
end)

CQ.On("QUEST_PROGRESS", function()
    if On("turnin") and IsQuestCompletable and IsQuestCompletable() then CompleteQuest() end
end)

-- la récompense : sans choix, tout de suite ; avec un choix, celle que ItemScore conseille.
-- Le conseil peut arriver avant (même événement, ItemScore est chargé avant) ou après (objets pas encore
-- chargés, ItemScore relit un peu plus tard) : on garde l'un ou l'autre et on prend dès qu'on a les deux.
local waiting, advice = false, nil
local function Take()
    if not (waiting and advice) then return end
    local i, link = advice[1], advice[2]
    waiting, advice = false, nil
    if not On("turnin") then return end
    CQ.Print(string.format(T("Quête rendue, récompense prise : %s", "Quest turned in, reward taken: %s"), link or "?"))
    GetQuestReward(i)
end
CQ.On("QUEST_COMPLETE", function()
    waiting = false
    if not On("turnin") then advice = nil return end
    local n = GetNumQuestChoices and GetNumQuestChoices() or 0
    if n <= 1 then
        advice = nil
        GetQuestReward(n)
    elseif DB.score and DB.score.reward ~= false then
        waiting = true
        Take()
    else
        CQ.Print(T("Choisis ta récompense : ChillQuest ne la prend pas à ta place quand le conseil est éteint.",
            "Pick your reward: ChillQuest won't take it for you while the advice is off."))
    end
end)
CQ.On("QUEST_FINISHED", function() waiting, advice = false, nil end)

CQ.OnRewardAdvised = function(i, link)
    advice = { i, link }
    Take()
end
-- ChillQuest - quêtes de groupe dans le tchat (comme GroupQuestFinder) : quand quelqu'un parle dans le tchat
-- d'une quête de groupe que tu as dans ton journal (lien de quête ou titre écrit), ChillQuest te le signale
-- avec son nom cliquable (un clic ouvre la conversation avec lui : c'est toi qui écris).
--   * seulement les quêtes marquées « groupe » (taille de groupe conseillée de 2 ou plus) ;
--   * la même personne pour la même quête : un seul message par 2 minutes ;
--   * ChillQuest n'envoie jamais rien dans le tchat.
-- Idée de GroupQuestFinder (axberg), écrite pour ChillQuest : rien n'y est recopié.
-- Si GroupQuestFinder est chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local T, Print, safe = CQ.T, CQ.Print, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local QUIET = 120
local said = {}

local function Deferred() return CQ.AddOnLoaded("GroupQuestFinder") end
local function Active() return DB ~= nil and DB.groupwatch.on and not Deferred() end

local Plain = CQ.Plain                 -- valeur lisible (ni « secrète » ni interdite) : ChillQuest.lua

local function GroupQuests()
    local out = {}
    for _, q in ipairs(CQ.questLog or {}) do
        if (q.group or 0) >= 2 and not q.ready then out[#out + 1] = q end
    end
    return out
end

local function Match(msg)
    local lower = msg:lower()
    for _, q in ipairs(GroupQuests()) do
        if msg:find("|Hquest:" .. q.id .. ":", 1, true) then return q end
        local t = q.title and q.title:lower()
        if t and #t >= 6 and lower:find(t, 1, true) then return q end
    end
end
CQ.GroupWatchMatch = Match

local function OnChat(msg, author)
    if not Active() or not (Plain(msg) and Plain(author)) or type(msg) ~= "string" or type(author) ~= "string" then return end
    local me = UnitName("player")
    local short = author:match("^[^-]+") or author
    if short == me then return end
    local q = Match(msg)
    if not q then return end
    local key = author .. "#" .. q.id
    local now = GetTime()
    if said[key] and now - said[key] < QUIET then return end
    said[key] = now
    Print(string.format(T("|Hplayer:%s|h|cffffd100[%s]|r|h parle de ta quête de groupe |cffffd100%s|r : « %s »",
        "|Hplayer:%s|h|cffffd100[%s]|r|h mentions your group quest |cffffd100%s|r: \"%s\""), author, short, q.title or "?", msg))
    if DB.groupwatch.sound and PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081) end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_GUILD" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", CQ.Auto(function(_, _, msg, author) safe("quêtes de groupe", OnChat, msg, author) end))

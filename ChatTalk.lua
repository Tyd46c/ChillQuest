-- ChillQuest - le tchat, mieux qu'au micro (demandé le 22/12 : « il faut que ce soit un vrai plus par
-- rapport à la discussion au micro casque », puis « tout ») :
--   1. messages manqués : pendant un combat, un chargement ou une absence, ce qui te concerne est gardé ;
--      au retour, une notice « 3 messages pendant ton combat » ;
--   2. conversations : une fenêtre façon messagerie, une conversation par joueur, gardée d'une session à
--      l'autre, avec le nombre de messages non lus sur l'icône de l'horloge ;
--   3. mots qui te préviennent comme ton nom (Chat.lua, DB.chat.keywordList) ;
--   4. « je suis ici » : ta position, avec un repère sur la carte si le jeu sait le faire ;
--   5. partager une quête avec ton avancement (« 6/10 loups ») ;
--   6. lecture à voix haute des chuchotements (et du groupe, si on le veut) ;
--   7. une bulle de réponse quand on te chuchote : Oui, Non, J'arrive !, Après le combat !, en un clic ;
--   8. l'astuce de la dictée Windows (Win + H) ;
--   9. une bulle d'infos en survolant un nom dans le tchat (classe, niveau, zone, guilde, ami, dernier échange).
-- Un message ne part que sur un clic ou sur Entrée du joueur.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, Print, On, safe, Tip, TipHide = CQ.T, CQ.Print, CQ.On, CQ.safe, CQ.Tip, CQ.TipHide
local Plain = CQ.Plain
local DB
CQ.UseDB(function(db) DB = db end)

local function Opt(k) return DB ~= nil and DB.chat ~= nil and DB.chat[k] ~= false end
local function Short(name)
    if type(name) ~= "string" or name == "" then return nil end
    return (Ambiguate and Ambiguate(name, "short")) or name:match("^([^%-]+)") or name
end
local function Me() return (UnitName and UnitName("player")) or "?" end
local function IsMe(author) local s = Short(author) return s ~= nil and s == Me() end
local function Now() return (time and time()) or 0 end
local function Ago(t)
    local d = Now() - (t or 0)
    if d < 60 then return T("à l'instant", "just now") end
    if d < 3600 then return string.format(T("il y a %d min", "%d min ago"), math.floor(d / 60)) end
    if d < 86400 then return string.format(T("il y a %d h", "%d h ago"), math.floor(d / 3600)) end
    return string.format(T("il y a %d j", "%d d ago"), math.floor(d / 86400))
end
-- le texte d'un message sans liens, couleurs ni icônes (pour la voix et les aperçus)
local function Clean(s)
    if type(s) ~= "string" then return "" end
    s = s:gsub("|H.-|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", "")
    return s
end
local function Cut(s, n) if #s > n then return s:sub(1, n - 3) .. "..." end return s end
-- (28/12, vu en jeu : « Échec d'une action d'interface ») : le jeu refuse qu'un addon envoie lui-même un
-- message, même après un clic. La ligne est préparée dans la zone de saisie ; Entrée l'envoie.
local SLASH = { SAY = "/s", PARTY = "/p", RAID = "/raid", GUILD = "/g", INSTANCE_CHAT = "/i" }
local function Send(text, chatType, target)
    if type(text) ~= "string" or text == "" then return end
    if chatType == "WHISPER" and type(target) == "string" and target:find(" ", 1, true) then
        local tell = ChatFrame_SendTell or (ChatFrameUtil and ChatFrameUtil.SendTell)
        if tell then
            tell(target)
            local active = ChatEdit_GetActiveWindow or (ChatFrameUtil and ChatFrameUtil.GetActiveWindow)
            local box = active and active()
            if box then box:Insert(text) end
            return
        end
    end
    local cmd = SLASH[chatType]
    if chatType == "WHISPER" and target then cmd = "/w " .. target
    elseif chatType == "CHANNEL" and target then cmd = "/" .. target end
    if not cmd then return end
    local line = cmd .. " " .. text
    local edit = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
    if edit and edit:IsShown() then edit:SetText(line) return end
    local open = ChatFrame_OpenChat or (ChatFrameUtil and ChatFrameUtil.OpenChat)
    if open then open(line, DEFAULT_CHAT_FRAME) end
end
CQ.ChatSend = Send
local function TypeColor(chatType)
    local info = ChatTypeInfo and ChatTypeInfo[chatType]
    if info and info.r then return info.r, info.g, info.b end
    return 1, 1, 1
end
local function Hex(r, g, b) return string.format("|cff%02x%02x%02x", r * 255, g * 255, b * 255) end
local function Spam(msg)
    return DB and DB.chat.spam and CQ.ChatLooksLikeSpam and CQ.ChatLooksLikeSpam(msg)
end

------------------------------------------------------------------ 9. qui est-ce ? (ce que le jeu donne sans rien demander)
local who = {}                       -- [nom court] = { class, classLoc, level, zone, rank, friend, group }
local function W(name)
    local s = Short(name)
    if not s then return nil end
    who[s] = who[s] or {}
    return who[s]
end
CQ.ChatWho = function(name) local s = Short(name) return s and who[s] end
local function NoteGuid(author, guid)
    if not (Plain(guid) and type(guid) == "string" and guid ~= "" and GetPlayerInfoByGUID) then return end
    local ok, classLoc, class = pcall(GetPlayerInfoByGUID, guid)
    if not (ok and Plain(class) and type(class) == "string") then return end
    local w = W(author)
    if w then w.class, w.classLoc = class, classLoc end
end
local function NoteUnit(unit)
    if not (UnitExists and UnitExists(unit) and UnitIsPlayer and UnitIsPlayer(unit)) then return end
    local ok, name = pcall(UnitName, unit)
    if not (ok and Plain(name)) then return end
    local w = W(name)
    if not w then return end
    local okC, classLoc, class = pcall(UnitClass, unit)
    if okC and Plain(class) and class then w.class, w.classLoc = class, classLoc end
    local okL, lvl = pcall(UnitLevel, unit)
    if okL and Plain(lvl) and type(lvl) == "number" and lvl > 0 then w.level = lvl end
    if unit == "mouseover" or unit == "target" then w.zone = GetRealZoneText and GetRealZoneText() or w.zone end
end
local function ScanGuild()
    if not (IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo) then return end
    for i = 1, (GetNumGuildMembers() or 0) do
        local name, rank, _, lvl, classLoc, zone, _, _, online, _, class = GetGuildRosterInfo(i)
        local w = Plain(name) and W(name)
        if w then
            w.rank, w.level, w.classLoc, w.class = rank, lvl, classLoc, class or w.class
            w.zone = online and zone or w.zone
            w.online = online and true or false
        end
    end
end
local function ScanFriends()
    if not (C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex) then return end
    for i = 1, (C_FriendList.GetNumFriends() or 0) do
        local info = C_FriendList.GetFriendInfoByIndex(i)
        local w = info and W(info.name)
        if w then
            w.friend, w.level, w.classLoc = true, info.level or w.level, info.className or w.classLoc
            if info.connected and info.area then w.zone = info.area end
        end
    end
end
local function ScanGroup()
    for _, w in pairs(who) do w.group = nil end
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    local raid = IsInRaid and IsInRaid()
    for i = 1, n do
        local unit = (raid and "raid" or "party") .. i
        NoteUnit(unit)
        local ok, name = pcall(UnitName, unit)
        local w = ok and Plain(name) and W(name)
        if w then w.group = true end
        if raid and GetRaidRosterInfo then
            local okR, rname, _, _, _, _, _, zone = pcall(GetRaidRosterInfo, i)
            local wr = okR and Plain(rname) and W(rname)
            if wr and zone then wr.zone = zone end
        end
    end
end

local function ClassHex(w)
    local c = w and w.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[w.class]
    if c and c.r then return Hex(c.r, c.g, c.b) end
    return "|cffffffff"
end
-- « Niveau 40 Mage · Forêt d'Elwynn »
local function WhoLine(w)
    if not w then return nil end
    local parts = {}
    if w.level and w.classLoc then parts[#parts + 1] = string.format(T("Niveau %d %s", "Level %d %s"), w.level, w.classLoc)
    elseif w.level then parts[#parts + 1] = string.format(T("Niveau %d", "Level %d"), w.level)
    elseif w.classLoc then parts[#parts + 1] = w.classLoc end
    if w.zone and w.zone ~= "" then parts[#parts + 1] = w.zone end
    if #parts == 0 then return nil end
    return table.concat(parts, " · ")
end

------------------------------------------------------------------ 2. conversations (gardées)
local MAX_MSGS, MAX_CONV = 100, 30
local function Store()
    if not DB then return nil end
    DB.talk = DB.talk or {}
    local me = Me()
    DB.talk[me] = DB.talk[me] or { conv = {} }
    return DB.talk[me]
end
CQ.TalkStore = Store

local win, selected                   -- la fenêtre (plus bas) et la conversation affichée
local Refresh                         -- redessine la fenêtre et le compteur de l'horloge

local function Unread()
    local s, n = Store(), 0
    if s then for _, c in pairs(s.conv) do n = n + (c.unread or 0) end end
    return n
end
CQ.TalkUnread = Unread

local function AddMsg(name, full, mine, text)
    local s = Store()
    if not (s and name and type(text) == "string") then return end
    local c = s.conv[name]
    if not c then c = { msgs = {}, unread = 0 } s.conv[name] = c end
    if full then c.full = full end
    c.msgs[#c.msgs + 1] = { t = Now(), me = mine or nil, text = text }
    while #c.msgs > MAX_MSGS do table.remove(c.msgs, 1) end
    c.last = Now()
    if mine then c.unread = 0
    elseif not (win and win:IsShown() and selected == name) then c.unread = (c.unread or 0) + 1 end
    local n, oldKey, oldest = 0, nil, nil
    for k, v in pairs(s.conv) do
        n = n + 1
        if k ~= name and (not oldest or (v.last or 0) < oldest) then oldKey, oldest = k, v.last or 0 end
    end
    if n > MAX_CONV and oldKey then s.conv[oldKey] = nil end
    if Refresh then Refresh() end
end

------------------------------------------------------------------ 6. lecture à voix haute
local function Try(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, v = pcall(f, ...)
    if ok then return v end
end
local function Speak(text, max)
    if not (C_VoiceChat and C_VoiceChat.SpeakText) or type(text) ~= "string" or text == "" then return false end
    local voice
    if C_TTSSettings and Enum and Enum.TtsVoiceType then
        voice = Try(C_TTSSettings.GetVoiceOptionID, Enum.TtsVoiceType.Standard)
    end
    if voice == nil then
        local list = Try(C_VoiceChat.GetTtsVoices)
        if type(list) == "table" and list[1] then voice = list[1].voiceID end
    end
    if voice == nil then return false end
    local rate = (C_TTSSettings and Try(C_TTSSettings.GetSpeechRate)) or 0
    local volume = (C_TTSSettings and Try(C_TTSSettings.GetSpeechVolume)) or 100
    text = Cut(Clean(text), max or 220)
    local ok
    if Enum and Enum.VoiceTtsDestination then     -- ancienne forme : (voix, texte, destination, vitesse, volume)
        ok = pcall(C_VoiceChat.SpeakText, voice, text, Enum.VoiceTtsDestination.LocalPlayback, rate, volume)
    else                                          -- forme récente : (voix, texte, vitesse, volume, chevauchement)
        ok = pcall(C_VoiceChat.SpeakText, voice, text, rate, volume, true)
    end
    return ok
end
CQ.ChatSpeak = Speak
CQ.ChatSpeakTest = function()
    if not Speak(T("Bonjour ! Je lirai tes chuchotements à voix haute.", "Hello! I will read your whispers aloud.")) then
        Print(T("Ce client du jeu ne sait pas lire à voix haute (ou aucune voix n'est installée sur Windows).",
            "This game client can't read aloud (or no voice is installed on Windows)."))
    end
end

------------------------------------------------------------------ 1. messages manqués
local away, missed = nil, {}
local LABELS = {
    WHISPER = { "Chuchoté", "Whisper" }, PARTY = { "Groupe", "Party" }, RAID = { "Raid", "Raid" },
    INSTANCE_CHAT = { "Instance", "Instance" }, GUILD = { "Guilde", "Guild" }, MENTION = { "Cité", "Mentioned" },
}
local notice = CreateFrame("Button", "ChillQuestMissed", UIParent)
notice:SetFrameStrata("HIGH")
notice:SetSize(400, 60)
notice:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 20, 300)
notice.bg = notice:CreateTexture(nil, "BACKGROUND")
notice.bg:SetAllPoints()
notice.bg:SetColorTexture(0.04, 0.04, 0.05, 0.95)
if CQ.Skin then CQ.Skin(notice, false, true) end
notice.title = notice:CreateFontString(nil, "OVERLAY")
notice.title:SetFont(STANDARD_TEXT_FONT, 15, "OUTLINE")
notice.title:SetTextColor(1, 0.82, 0)
notice.title:SetPoint("TOPLEFT", 14, -12)
notice.hint = notice:CreateFontString(nil, "OVERLAY")
notice.hint:SetFont(STANDARD_TEXT_FONT, 10, "")
notice.hint:SetTextColor(0.6, 0.6, 0.6)
notice.hint:SetPoint("BOTTOMLEFT", 14, 10)
notice.rows = {}
notice.items = {}
notice:Hide()
notice:SetScript("OnClick", function(self) self:Hide() end)
if CQ.Movable then CQ.Movable(notice, "missedNotice", true) end

local function NoticeRow(i)
    local b = notice.rows[i]
    if b then return b end
    b = CreateFrame("Button", nil, notice)
    b:SetHeight(18)
    b:SetPoint("TOPLEFT", 12, -34 - (i - 1) * 19)
    b:SetPoint("RIGHT", notice, "RIGHT", -12, 0)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(1, 0.82, 0, 0.12)
    b.txt = b:CreateFontString(nil, "OVERLAY")
    b.txt:SetFont(STANDARD_TEXT_FONT, 13, "")
    b.txt:SetAllPoints()
    b.txt:SetJustifyH("LEFT")
    if b.txt.SetWordWrap then b.txt:SetWordWrap(false) end
    b:SetScript("OnClick", function(self)
        notice:Hide()
        local it = self.item
        if it and it.kind == "WHISPER" then
            if Opt("talk") and CQ.TalkOpen then CQ.TalkOpen(it.name, true)
            elseif ChatFrame_SendTell then ChatFrame_SendTell(it.full or it.name) end
        end
    end)
    notice.rows[i] = b
    return b
end

local MAX_ROWS = 8
local function ShowMissed(kind)
    for _, it in ipairs(missed) do notice.items[#notice.items + 1] = it end
    while #notice.items > MAX_ROWS do table.remove(notice.items, 1) end
    missed = {}
    local n = #notice.items
    local where = ({ combat = { "pendant ton combat", "during your fight" }, afk = { "pendant ton absence", "while you were away" },
        loading = { "pendant le chargement", "during the loading screen" } })[kind] or { "", "" }
    notice.title:SetText(string.format(T("%d message(s) %s", "%d message(s) %s"), n, T(where[1], where[2])))
    for i, it in ipairs(notice.items) do
        local b = NoticeRow(i)
        b.item = it
        local r, g, bl = TypeColor(it.kind == "MENTION" and (it.chat or "SAY") or it.kind)
        local label = LABELS[it.kind] or { it.kind, it.kind }
        b.txt:SetText("|cff999999" .. date("%H:%M", it.t) .. "|r  " .. Hex(r, g, bl) .. "[" .. T(label[1], label[2]) .. "] "
            .. it.name .. "|r : " .. Cut(Clean(it.text), 90))
        b:Show()
    end
    for i = n + 1, #notice.rows do notice.rows[i]:Hide() end
    CQ.SetL(notice.hint, "Clic sur un chuchotement : répondre · ailleurs : fermer · Ancre au coin : déplacer",
        "Click a whisper: reply · elsewhere: close · Corner anchor: move")
    notice:SetHeight(56 + n * 19)
    notice:Show()
    if DB and DB.sound and PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081, "Master") end
end
CQ.ChatShowMissed = ShowMissed
notice:HookScript("OnHide", function() notice.items = {} end)

local function AddMissed(kind, author, msg, chat)
    if not away or not Opt("missed") then return end
    missed[#missed + 1] = { t = Now(), kind = kind, name = Short(author) or "?", full = author, text = msg, chat = chat }
    while #missed > 30 do table.remove(missed, 1) end
end
local function StartAway(kind)
    if away then return end            -- déjà absent : on garde la première raison
    away, missed = kind, {}
end
local function EndAway(kind)
    if away ~= kind then return end
    away = nil
    if #missed > 0 and Opt("missed") then ShowMissed(kind) end
end
CQ.ChatAway = function() return away end
On("PLAYER_REGEN_DISABLED", function() StartAway("combat") end)
On("PLAYER_REGEN_ENABLED", function() safe("tchat", EndAway, "combat") end)
On("LOADING_SCREEN_ENABLED", function() StartAway("loading") end)
On("LOADING_SCREEN_DISABLED", function() safe("tchat", EndAway, "loading") end)
On("PLAYER_FLAGS_CHANGED", function(unit)
    if unit ~= "player" or not UnitIsAFK then return end
    local ok, afk = pcall(UnitIsAFK, "player")
    if not (ok and Plain(afk)) then return end
    if afk then StartAway("afk") else safe("tchat", EndAway, "afk") end
end)

------------------------------------------------------------------ 7. la bulle de réponse
local toast = CreateFrame("Frame", "ChillQuestWhisperToast", UIParent)
toast:SetFrameStrata("HIGH")
toast:SetSize(420, 86)
toast:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 230)
toast:EnableMouse(true)
toast.bg = toast:CreateTexture(nil, "BACKGROUND")
toast.bg:SetAllPoints()
toast.bg:SetColorTexture(0.04, 0.04, 0.05, 0.95)
if CQ.Skin then CQ.Skin(toast, false, true) end
toast.msg = toast:CreateFontString(nil, "OVERLAY")
toast.msg:SetFont(STANDARD_TEXT_FONT, 14, "")
toast.msg:SetPoint("TOPLEFT", 14, -12)
toast.msg:SetPoint("RIGHT", toast, "RIGHT", -30, 0)
toast.msg:SetJustifyH("LEFT")
toast.msg:SetJustifyV("TOP")
if toast.msg.SetMaxLines then toast.msg:SetMaxLines(2) end
toast.close = CreateFrame("Button", nil, toast)
toast.close:SetSize(16, 16)
toast.close:SetPoint("TOPRIGHT", -8, -8)
toast.close.txt = toast.close:CreateFontString(nil, "OVERLAY")
toast.close.txt:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
toast.close.txt:SetPoint("CENTER")
toast.close.txt:SetText("×")
toast.close:SetScript("OnClick", function() toast:Hide() end)
toast:Hide()
if CQ.Movable then CQ.Movable(toast, "whisperToast", true) end

local REPLIES = {
    { "Oui", "Yes" }, { "Non", "No" }, { "J'arrive !", "On my way!" },
    { "Après le combat !", "After this fight!", later = { "Plus tard !", "Later!" } },
}
toast.buttons = {}
local function ReplyButton(i, w)
    local b = toast.buttons[i]
    if b then return b end
    b = CQ.MakeButton(toast, nil, nil, w, 0.18, 0.18, 0.22)
    b:SetHeight(24)
    toast.buttons[i] = b
    return b
end
local WIDTHS, x = { 62, 62, 96, 130 }, 12
for i, r in ipairs(REPLIES) do
    local b = ReplyButton(i, WIDTHS[i])
    b:SetPoint("BOTTOMLEFT", x, 12)
    x = x + WIDTHS[i] + 4
    b.reply = r
    b.txt:SetText(T(r[1], r[2]))
    b:SetScript("OnClick", function(self)
        local text = self.txt:GetText()
        if toast.full and text and text ~= "" then Send(text, "WHISPER", toast.full) end
        toast:Hide()
    end)
end
do
    local b = ReplyButton(#REPLIES + 1, 40)
    b:SetPoint("BOTTOMLEFT", x, 12)
    b.txt:SetText("...")
    b:SetScript("OnClick", function()
        toast:Hide()
        if Opt("talk") and CQ.TalkOpen then CQ.TalkOpen(toast.name, true)
        elseif ChatFrame_SendTell then ChatFrame_SendTell(toast.full or toast.name) end
    end)
    b:SetScript("OnEnter", function(self)
        Tip(self, T("Écrire ma réponse", "Write my reply"), 1, 0.82, 0)
        GameTooltip:AddLine(T("Astuce Windows : Win + H pour dicter au lieu de taper.", "Windows tip: Win + H to dictate instead of typing."), 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", TipHide)
end

local TOAST_TIME = 30
local function ShowToast(author, msg)
    toast.name, toast.full = Short(author), author
    local r, g, b = TypeColor("WHISPER")
    toast.msg:SetText(Hex(r, g, b) .. (toast.name or "?") .. "|r : " .. Cut(Clean(msg), 140))
    local fight = InCombatLockdown and InCombatLockdown()
    for i, rep in ipairs(REPLIES) do
        local l = (rep.later and not fight) and rep.later or rep
        toast.buttons[i].txt:SetText(T(l[1], l[2]))
    end
    toast.left = TOAST_TIME
    toast:Show()
end
CQ.ChatShowToast = ShowToast
toast:SetScript("OnUpdate", function(self, dt)
    if self:IsMouseOver() then self.left = TOAST_TIME return end
    self.left = (self.left or TOAST_TIME) - (dt or 0)
    if self.left <= 0 then self:Hide() end
end)

------------------------------------------------------------------ les messages qui arrivent
local GROUP = { CHAT_MSG_PARTY = "PARTY", CHAT_MSG_PARTY_LEADER = "PARTY", CHAT_MSG_RAID = "RAID", CHAT_MSG_RAID_LEADER = "RAID",
    CHAT_MSG_INSTANCE_CHAT = "INSTANCE_CHAT", CHAT_MSG_INSTANCE_CHAT_LEADER = "INSTANCE_CHAT" }
local OTHERS = { CHAT_MSG_GUILD = "GUILD", CHAT_MSG_OFFICER = "GUILD", CHAT_MSG_SAY = "SAY", CHAT_MSG_YELL = "YELL",
    CHAT_MSG_CHANNEL = "CHANNEL" }

On("CHAT_MSG_WHISPER", function(msg, author, ...)
    if not (DB and Plain(msg) and Plain(author)) or type(msg) ~= "string" or type(author) ~= "string" then return end
    if Spam(msg) then return end
    local guid = select(10, ...)
    safe("tchat", NoteGuid, author, guid)
    local name = Short(author)
    if Opt("talk") then safe("tchat", AddMsg, name, author, false, msg) end
    AddMissed("WHISPER", author, msg)
    if Opt("toast") then safe("tchat", ShowToast, author, msg) end
    if Opt("speakWhisper") then Speak(string.format(T("%s chuchote : %s", "%s whispers: %s"), name, msg)) end
end)
On("CHAT_MSG_WHISPER_INFORM", function(msg, target)
    if not (DB and Plain(msg) and Plain(target)) or type(msg) ~= "string" or type(target) ~= "string" then return end
    local name = Short(target)
    if Opt("talk") then safe("tchat", AddMsg, name, target, true, msg) end
    if toast:IsShown() and toast.name == name then toast:Hide() end
end)
for event, kind in pairs(GROUP) do
    On(event, function(msg, author, ...)
        if not (DB and Plain(msg) and Plain(author)) or type(msg) ~= "string" or IsMe(author) then return end
        safe("tchat", NoteGuid, author, (select(10, ...)))
        AddMissed(kind, author, msg)
        if DB.chat.speakGroup == true then Speak(string.format("%s : %s", Short(author) or "", msg)) end
    end)
end
for event, chat in pairs(OTHERS) do
    On(event, function(msg, author, ...)
        if not (DB and Plain(msg) and Plain(author)) or type(msg) ~= "string" or IsMe(author) then return end
        safe("tchat", NoteGuid, author, (select(10, ...)))
        if CQ.ChatIsMention and CQ.ChatIsMention(msg, author) then AddMissed("MENTION", author, msg, chat)
        elseif chat == "GUILD" and away == "afk" then AddMissed("GUILD", author, msg) end
    end)
end
On("GUILD_ROSTER_UPDATE", function() if DB then safe("tchat", ScanGuild) end end)
On("FRIENDLIST_UPDATE", function() if DB then safe("tchat", ScanFriends) end end)
On("GROUP_ROSTER_UPDATE", function() if DB then safe("tchat", ScanGroup) end end)
On("PLAYER_TARGET_CHANGED", function() if DB then safe("tchat", NoteUnit, "target") end end)
On("UPDATE_MOUSEOVER_UNIT", function() if DB then safe("tchat", NoteUnit, "mouseover") end end)

------------------------------------------------------------------ 4. je suis ici / 5. partager une quête
local function HereText()
    local zone = (GetRealZoneText and GetRealZoneText()) or ""
    local sub = (GetSubZoneText and GetSubZoneText()) or ""
    local place = (sub ~= "" and sub ~= zone) and (sub .. ", " .. zone) or zone
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local pos = map and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(map, "player")
    local x, y
    if pos and pos.GetXY then x, y = pos:GetXY() end
    if x and y and x > 0 and y > 0 then
        local link
        if C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates and C_Map.GetUserWaypointHyperlink then
            pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(map, x, y))
            local l = Try(C_Map.GetUserWaypointHyperlink)
            if type(l) == "string" and l ~= "" then link = l end
        end
        return string.format(T("Je suis ici : %s (%d, %d)", "I'm here: %s (%d, %d)"), place, math.floor(x * 100 + 0.5), math.floor(y * 100 + 0.5))
            .. (link and (" " .. link) or "")
    end
    return string.format(T("Je suis ici : %s", "I'm here: %s"), place)
end
CQ.ChatHereText = HereText
CQ.ChatHere = function() if CQ.ChatInsert then CQ.ChatInsert(HereText()) end end

local function QuestText(id, title)
    local link = Try(GetQuestLink, id)
    local text = (type(link) == "string" and link ~= "") and link or ("[" .. (title or "?") .. "]")
    if C_QuestLog.IsComplete and Try(C_QuestLog.IsComplete, id) then
        return text .. " " .. T("(terminée !)", "(done!)")
    end
    local parts = {}
    for _, o in ipairs(Try(C_QuestLog.GetQuestObjectives, id) or {}) do
        if type(o) == "table" and type(o.text) == "string" and o.text ~= "" and not o.finished then parts[#parts + 1] = o.text end
    end
    if #parts > 0 then text = text .. " (" .. Cut(table.concat(parts, ", "), 120) .. ")" end
    return text
end
CQ.ChatQuestText = QuestText

local function QuestItems()
    local items = { { text = "|cff999999< " .. T("Retour", "Back") .. "|r", keep = true, run = function() CQ.ChatMenuBack() end } }
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries then
        for i = 1, (C_QuestLog.GetNumQuestLogEntries() or 0) do
            local info = C_QuestLog.GetInfo(i)
            if info and not info.isHeader and not info.isHidden and info.questID then
                local id, title = info.questID, info.title
                items[#items + 1] = { text = title or "?", run = function() CQ.ChatInsert(QuestText(id, title)) end }
                if #items > 15 then break end
            end
        end
    end
    if #items == 1 then items[2] = { text = "|cff999999" .. T("Aucune quête dans ton journal", "No quest in your log") .. "|r", keep = true } end
    return items
end
CQ.ChatQuestItems = QuestItems

CQ.ChatMenuExtras = function()
    local t = {}
    if Opt("here") then
        t[#t + 1] = { text = "|cff66ccff" .. T("Je suis ici (ma position)", "I'm here (my position)") .. "|r", run = CQ.ChatHere }
    end
    t[#t + 1] = { text = "|cff66ccff" .. T("Partager une quête...", "Share a quest...") .. "|r", keep = true,
        run = function() CQ.ChatFillMenu(QuestItems()) end }
    if Opt("talk") then
        t[#t + 1] = { text = "|cff66ccff" .. T("Mes conversations", "My conversations") .. "|r", run = function() CQ.TalkToggle() end }
    end
    return t
end

-- le petit bouton « je suis ici » dans la zone de saisie, à gauche de celui des réponses rapides
CQ.ChatTalkSetup = function(edit)
    if edit.cqHere or not edit.cqQuick then return end
    local b = CreateFrame("Button", nil, edit)
    b:SetSize(16, 16)
    b:SetPoint("RIGHT", edit.cqQuick, "LEFT", -4, 0)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
    b:SetScript("OnClick", function() CQ.ChatHere() end)
    b:SetScript("OnEnter", function(self)
        Tip(self, T("Je suis ici", "I'm here"), 1, 0.82, 0)
        GameTooltip:AddLine(T("Colle ta position dans le message, avec un repère sur la carte quand le jeu le permet.",
            "Pastes your position in the message, with a map pin when the game allows it."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", TipHide)
    edit.cqHere = b
    if edit.cqCount then edit.cqCount:ClearAllPoints() edit.cqCount:SetPoint("RIGHT", b, "LEFT", -6, 0) end
    edit:HookScript("OnShow", function(self) self.cqHere:SetShown(Opt("here") and Opt("quick")) end)
end

------------------------------------------------------------------ 2. la fenêtre des conversations
win = CreateFrame("Frame", "ChillQuestTalk", UIParent)
win:SetSize(600, 380)
win:SetPoint("CENTER", 0, 60)
win:SetFrameStrata("HIGH")
win:EnableMouse(true)
win.bg = win:CreateTexture(nil, "BACKGROUND")
win.bg:SetAllPoints()
win.bg:SetColorTexture(0.04, 0.04, 0.05, 0.96)
win.title = win:CreateFontString(nil, "OVERLAY")
win.title:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
win.title:SetTextColor(1, 0.82, 0)
win.title:SetPoint("TOPLEFT", 16, -14)
if CQ.Skin then CQ.Skin(win, true, true) end
if CQ.Movable then CQ.Movable(win, "talk") end
win:Hide()
table.insert(UISpecialFrames, "ChillQuestTalk")

local LIST_W, ROWS = 160, 13
win.rows = {}
for i = 1, ROWS do
    local b = CreateFrame("Button", nil, win)
    b:SetSize(LIST_W, 22)
    b:SetPoint("TOPLEFT", 12, -38 - (i - 1) * 23)
    b.sel = b:CreateTexture(nil, "BACKGROUND")
    b.sel:SetAllPoints()
    b.sel:SetColorTexture(1, 0.82, 0, 0.18)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(1, 1, 1, 0.08)
    b.name = b:CreateFontString(nil, "OVERLAY")
    b.name:SetFont(STANDARD_TEXT_FONT, 13, "")
    b.name:SetPoint("LEFT", 6, 0)
    b.name:SetJustifyH("LEFT")
    b.badge = b:CreateFontString(nil, "OVERLAY")
    b.badge:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    b.badge:SetPoint("RIGHT", -6, 0)
    b:SetScript("OnClick", function(self) selected = self.key Refresh() win.box:SetFocus() end)
    b:Hide()
    win.rows[i] = b
end
win.sep = win:CreateTexture(nil, "ARTWORK")
win.sep:SetColorTexture(1, 1, 1, 0.12)
win.sep:SetPoint("TOPLEFT", LIST_W + 18, -36)
win.sep:SetPoint("BOTTOMLEFT", LIST_W + 18, 14)
win.sep:SetWidth(1)

win.who = win:CreateFontString(nil, "OVERLAY")
win.who:SetFont(STANDARD_TEXT_FONT, 13, "")
win.who:SetPoint("TOPLEFT", LIST_W + 28, -38)
win.who:SetPoint("RIGHT", win, "RIGHT", -16, 0)
win.who:SetJustifyH("LEFT")

local msgs = CreateFrame("ScrollingMessageFrame", "ChillQuestTalkMessages", win)
msgs:SetPoint("TOPLEFT", LIST_W + 28, -60)
msgs:SetPoint("BOTTOMRIGHT", -16, 62)
msgs:SetFontObject(ChatFontNormal or GameFontHighlight)
msgs:SetJustifyH("LEFT")
msgs:SetFading(false)
msgs:SetMaxLines(250)
if msgs.SetIndentedWordWrap then msgs:SetIndentedWordWrap(true) end
msgs:EnableMouseWheel(true)
msgs:SetScript("OnMouseWheel", function(self, d)
    if d > 0 then self:ScrollUp() self:ScrollUp() else self:ScrollDown() self:ScrollDown() end
end)
if msgs.SetHyperlinksEnabled then msgs:SetHyperlinksEnabled(true) end
msgs:SetScript("OnHyperlinkClick", function(_, link, text, button) if SetItemRef then SetItemRef(link, text, button) end end)
win.msgs = msgs

local box = CreateFrame("EditBox", "ChillQuestTalkBox", win)
box:SetHeight(26)
box:SetPoint("BOTTOMLEFT", LIST_W + 28, 30)
box:SetPoint("RIGHT", win, "RIGHT", -16, 0)
box:SetAutoFocus(false)
box:SetFontObject(ChatFontNormal or GameFontHighlight)
box:SetMaxLetters(255)
box:SetTextInsets(6, 6, 0, 0)
box.bg = box:CreateTexture(nil, "BACKGROUND")
box.bg:SetAllPoints()
box.bg:SetColorTexture(1, 1, 1, 0.08)
box:SetScript("OnEnterPressed", function(self)
    local text = (self:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local s = Store()
    local c = s and selected and s.conv[selected]
    if text ~= "" and c then Send(text, "WHISPER", c.full or selected) end
    self:SetText("")
end)
box:SetScript("OnEscapePressed", function(self)
    if (self:GetText() or "") ~= "" then self:SetText("") else self:ClearFocus() win:Hide() end
end)
win.box = box
win.help = win:CreateFontString(nil, "OVERLAY")
win.help:SetFont(STANDARD_TEXT_FONT, 10, "")
win.help:SetTextColor(0.6, 0.6, 0.6)
win.help:SetPoint("BOTTOMLEFT", LIST_W + 28, 12)
win.help:SetPoint("RIGHT", win, "RIGHT", -16, 0)
win.help:SetJustifyH("LEFT")

local function Sorted()
    local s, list = Store(), {}
    if s then for k, c in pairs(s.conv) do list[#list + 1] = { key = k, c = c } end end
    table.sort(list, function(a, b) return (a.c.last or 0) > (b.c.last or 0) end)
    return list
end

local function LineOf(m, name)
    local stamp = date("%d/%m", m.t) == date("%d/%m", Now()) and date("%H:%M", m.t) or date("%d/%m %H:%M", m.t)
    local r, g, b = TypeColor("WHISPER")
    local who = m.me and ("|cffa0b4ff" .. T("Toi", "You") .. "|r") or (Hex(r, g, b) .. name .. "|r")
    return "|cff808080" .. stamp .. "|r  " .. who .. " : " .. m.text
end

local clockBtn
Refresh = function()
    local unread = Unread()
    if clockBtn then
        clockBtn.badge:SetText(unread > 0 and tostring(unread) or "")
        clockBtn.badge:SetShown(unread > 0)
    end
    if not win:IsShown() then return end
    local list = Sorted()
    if not selected or not (Store().conv[selected]) then selected = list[1] and list[1].key end
    local s = Store()
    if selected and s.conv[selected] then s.conv[selected].unread = 0 end
    for i, row in ipairs(win.rows) do
        local e = list[i]
        if e then
            row.key = e.key
            row.name:SetText(ClassHex(who[e.key]) .. e.key .. "|r")
            local u = e.c.unread or 0
            row.badge:SetText(u > 0 and ("|cffff4040" .. u .. "|r") or ("|cff777777" .. Ago(e.c.last) .. "|r"))
            row.sel:SetShown(e.key == selected)
            row:Show()
        else
            row:Hide()
        end
    end
    msgs:Clear()
    local c = selected and s.conv[selected]
    if c then
        local line = WhoLine(who[selected])
        win.who:SetText(ClassHex(who[selected]) .. selected .. "|r" .. (line and ("   |cffaaaaaa" .. line .. "|r") or ""))
        for _, m in ipairs(c.msgs) do msgs:AddMessage(LineOf(m, selected)) end
        if msgs.ScrollToBottom then msgs:ScrollToBottom() end
    else
        win.who:SetText("")
        msgs:AddMessage("|cff999999" .. T("Aucune conversation pour l'instant : les chuchotements reçus et envoyés arrivent ici, et restent d'une session à l'autre.",
            "No conversation yet: whispers you receive and send land here, and stay from one session to the next.") .. "|r")
    end
    -- le compteur a pu baisser (conversation ouverte)
    unread = Unread()
    if clockBtn then clockBtn.badge:SetText(unread > 0 and tostring(unread) or "") clockBtn.badge:SetShown(unread > 0) end
end
CQ.TalkRefresh = function() safe("tchat", Refresh) end

win:SetScript("OnShow", function()
    CQ.SetL(win.title, "Conversations", "Conversations")
    CQ.SetL(win.help, "Entrée : envoyer · Échap : fermer · Astuce Windows : Win + H pour dicter au lieu de taper",
        "Enter: send · Escape: close · Windows tip: Win + H to dictate instead of typing")
    safe("tchat", Refresh)
end)
win:SetScript("OnHide", function() box:ClearFocus() end)

CQ.TalkOpen = function(name, focus)
    if name then selected = Short(name) end
    win:Show()
    safe("tchat", Refresh)
    if focus then box:SetFocus() end
end
CQ.TalkToggle = function() if win:IsShown() then win:Hide() else CQ.TalkOpen(nil, true) end end
CQ.BindingActions = CQ.BindingActions or {}
CQ.BindingActions.TALK = function() CQ.TalkToggle() end

-- l'icône sous l'horloge, avec le nombre de messages non lus
if CQ.AddClockButton and CQ.MakeButton then
    clockBtn = CQ.MakeButton(CQ.clock or UIParent, nil, nil, 18, 0, 0, 0)
    CQ.Discreet(clockBtn, "Interface\\Icons\\INV_Letter_15")
    clockBtn.badge = clockBtn:CreateFontString(nil, "OVERLAY")
    clockBtn.badge:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    clockBtn.badge:SetTextColor(1, 0.3, 0.3)
    clockBtn.badge:SetPoint("BOTTOMRIGHT", 4, -2)
    clockBtn.badge:Hide()
    clockBtn:SetScript("OnClick", function() CQ.TalkToggle() end)
    clockBtn:SetScript("OnEnter", function(self)
        Tip(self, T("Conversations", "Conversations"), 1, 0.82, 0)
        GameTooltip:AddLine(T("Tes chuchotements, une conversation par joueur, gardés d'une session à l'autre.",
            "Your whispers, one conversation per player, kept from one session to the next."), 1, 1, 1, true)
        local u = Unread()
        if u > 0 then GameTooltip:AddLine(string.format(T("%d message(s) non lu(s)", "%d unread message(s)"), u), 1, 0.4, 0.4) end
        GameTooltip:Show()
    end)
    clockBtn:SetScript("OnLeave", TipHide)
    CQ.TalkButton = clockBtn
    CQ.AddClockButton(clockBtn, "btnTalk")
end
CQ.UseDB(function() C_Timer.After(0, function() safe("tchat", Refresh) end) end)

------------------------------------------------------------------ 9. la bulle d'infos sur un nom du tchat
local function ShowWho(frame, name)
    local s = Short(name)
    if not s then return end
    local w = who[s]
    GameTooltip:SetOwner(frame, "ANCHOR_CURSOR")
    GameTooltip:AddLine(ClassHex(w) .. s .. "|r")
    local line = WhoLine(w)
    if line then GameTooltip:AddLine(line, 1, 1, 1) end
    if w and w.rank then GameTooltip:AddLine(string.format(T("Ta guilde · %s", "Your guild · %s"), w.rank), 0.25, 1, 0.25) end
    if w and w.friend then GameTooltip:AddLine(T("Ton ami", "Your friend"), 0.4, 0.8, 1) end
    if w and w.group then GameTooltip:AddLine(T("Dans ton groupe", "In your group"), 0.6, 0.6, 1) end
    local st = Store()
    local c = st and st.conv[s]
    if c and c.last then
        local m = c.msgs[#c.msgs]
        GameTooltip:AddLine(string.format(T("Dernier échange : %s", "Last exchange: %s"), Ago(c.last)), 0.8, 0.8, 0.8)
        if m then GameTooltip:AddLine("« " .. Cut(Clean(m.text), 60) .. " »", 0.6, 0.6, 0.6, true) end
    end
    if not (line or (w and (w.rank or w.friend or w.group)) or c) then
        GameTooltip:AddLine(T("Pas encore d'infos : cible-le ou survole-le pour en savoir plus.",
            "No info yet: target or hover them to learn more."), 0.6, 0.6, 0.6, true)
    end
    GameTooltip:AddLine(T("Clic : chuchoter", "Click: whisper"), 0.5, 0.5, 0.5)
    GameTooltip:Show()
    frame.cqWhoTip = true
end
CQ.ChatShowWho = ShowWho

-- (demandé le 31/12) survoler un objet, un sort ou une quête du tchat : sa bulle, avec le prix de vente
-- (SellPrice.lua). Un clic la garde ouverte, avec un bouton qui donne son adresse Wowhead à copier : un
-- addon ne peut pas ouvrir une page web.
local KINDS = { item = "item", spell = "spell", enchant = "spell", quest = "quest" }
local function LinkId(link)
    local kind, id = tostring(link):match("^(%a+):(%d+)")
    if KINDS[kind] then return KINDS[kind], tonumber(id) end
end
local function ShowLink(frame, link)
    GameTooltip:SetOwner(frame, "ANCHOR_CURSOR")
    if not pcall(GameTooltip.SetHyperlink, GameTooltip, link) then return end
    GameTooltip:AddLine(T("Clic : la garder ouverte (bouton Wowhead)", "Click: keep it open (Wowhead button)"),
        0.5, 0.5, 0.5)
    GameTooltip:Show()
    frame.cqWhoTip = true
end
local function WowheadUrl(kind, id)
    local lang = CQ.Lang and CQ.Lang() or "en"
    return "https://www.wowhead.com/classic/" .. (lang ~= "en" and (lang .. "/") or "") .. kind .. "=" .. id
end
CQ.WowheadUrl = WowheadUrl
do
    local head, urlBox, shownKind, shownId
    local function Box()
        if urlBox then return urlBox end
        local f = CreateFrame("Frame", "ChillQuestWowhead", UIParent)
        f:SetSize(420, 74)
        f:SetPoint("CENTER", 0, 180)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:EnableMouse(true)
        f.bg = f:CreateTexture(nil, "BACKGROUND")
        f.bg:SetAllPoints()
        f.bg:SetColorTexture(0, 0, 0, 0.9)
        if CQ.Skin then CQ.Skin(f, true, true) end
        f.hint = f:CreateFontString(nil, "OVERLAY")
        f.hint:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
        f.hint:SetPoint("TOP", 0, -14)
        f.edit = CreateFrame("EditBox", nil, f)
        f.edit:SetFont(STANDARD_TEXT_FONT, 12, "")
        f.edit:SetPoint("BOTTOMLEFT", 16, 14)
        f.edit:SetPoint("BOTTOMRIGHT", -16, 14)
        f.edit:SetHeight(20)
        f.edit:SetAutoFocus(true)
        f.edit:SetScript("OnEscapePressed", function() f:Hide() end)
        f.edit:SetScript("OnEnterPressed", function() f:Hide() end)
        table.insert(UISpecialFrames, "ChillQuestWowhead")
        f:Hide()
        urlBox = f
        return f
    end
    local function OpenUrl()
        if not shownId then return end
        local f = Box()
        f.hint:SetText(T("Ctrl + C pour copier, puis colle dans ton navigateur",
            "Ctrl + C to copy, then paste in your browser"))
        f.edit:SetText(WowheadUrl(shownKind, shownId))
        f:Show()
        f.edit:SetFocus()
        f.edit:HighlightText()
    end
    local function OnRef(link)
        if not ItemRefTooltip then return end
        shownKind, shownId = LinkId(link)
        if not head then
            head = CQ.MakeButton(ItemRefTooltip, "Wowhead", "Wowhead", 80, 0.2, 0.22, 0.34)
            head:SetPoint("TOPRIGHT", ItemRefTooltip, "BOTTOMRIGHT", 0, -2)
            head:SetScript("OnClick", function() safe("wowhead", OpenUrl) end)
        end
        head:SetShown(shownId ~= nil and Opt("linkTip"))
        CQ.WowheadButton = head
    end
    if hooksecurefunc and SetItemRef then
        hooksecurefunc("SetItemRef", function(link) if Plain(link) then safe("wowhead", OnRef, link) end end)
    end
end

local function HookFrame(frame)
    if not frame or frame.cqWhoHooked or not frame.HookScript then return end
    frame.cqWhoHooked = true
    frame:HookScript("OnHyperlinkEnter", function(self, link)
        if type(link) ~= "string" or not Plain(link) then return end
        if LinkId(link) then
            if Opt("linkTip") then safe("tchat", ShowLink, self, link) end
            return
        end
        if not Opt("whoTip") then return end
        local name = link:match("^player:([^:]+)")
        if name then safe("tchat", ShowWho, self, name) end
    end)
    frame:HookScript("OnHyperlinkLeave", function(self)
        if self.cqWhoTip then self.cqWhoTip = nil GameTooltip:Hide() end
    end)
end
local function HookAll()
    for i = 1, (NUM_CHAT_WINDOWS or 10) do safe("tchat", HookFrame, _G["ChatFrame" .. i]) end
end
CQ.ChatTalkHook = HookAll
On("PLAYER_LOGIN", function()
    C_Timer.After(2, function()
        HookAll()
        safe("tchat", ScanGuild) safe("tchat", ScanFriends) safe("tchat", ScanGroup)
    end)
end)
On("UPDATE_CHAT_WINDOWS", function() if DB then HookAll() end end)

------------------------------------------------------------------ 3. les mots qui te préviennent
CQ.ChatKeywordsEditor = function()
    if not CQ.ListEditor then return end
    CQ.ListEditor({ title = { "Mots qui me préviennent", "Words that alert me" },
        help = { "Un mot par ligne (« Gnomeregan », « tank »...) : comme ton nom, il passe en orange avec un petit son.",
            "One word per line (\"Gnomeregan\", \"tank\"...): like your name, it turns orange with a small sound." },
        list = (DB and type(DB.chat.keywordList) == "table") and DB.chat.keywordList or {}, max = 20,
        save = function(list)
            DB.chat.keywordList = list
            Print(string.format(T("Mots qui te préviennent : %d.", "Words that alert you: %d."), #list))
        end })
end

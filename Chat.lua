-- ChillQuest - confort du tchat : copier le texte d'une fenêtre de tchat, liens web cliquables, noms en
-- couleur de classe, canaux courts, heure devant les messages, taille de police, flèches du clavier sans
-- Alt, plus de lignes gardées, Maj + molette pour aller tout en haut / en bas.
-- Idées de Prat (modules CopyChat, UrlCopy, ChannelNames, Timestamps, Font, Editbox, Scrollback, Scroll),
-- écrites pour ChillQuest en simple : rien n'y est recopié.
--   * en combat ou en instance, le jeu cache parfois le texte des messages (valeurs « secrètes ») : un
--     message caché n'est JAMAIS touché ni lu (il s'affiche normalement ; « message caché » dans la copie) ;
--   * l'heure et les couleurs de classe passent par les réglages du jeu (rien n'est réécrit) ;
--   * les canaux courts : seul le nom du canal (« 1. Général - Hurlevent ») est remplacé par son
--     initiale [G] ; le message lui-même n'est pas modifié ;
--   * liens web : l'adresse devient un lien bleu ; un clic ouvre une petite fenêtre pour la copier.
-- Si Prat est chargé, ChillQuest lui laisse le tchat.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, Print, On, Tip, TipHide, safe = CQ.T, CQ.Print, CQ.On, CQ.Tip, CQ.TipHide, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local Plain = CQ.Plain                 -- valeur lisible (ni « secrète » ni interdite) : ChillQuest.lua

local function Deferred() return CQ.AddOnLoaded("Prat-3.0") or CQ.AddOnLoaded("Prat") end
local function On_(key) return DB ~= nil and DB.chat[key] and not Deferred() end

local function Frames()
    local out = {}
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local f = _G["ChatFrame" .. i]
        if f then out[#out + 1] = f end
    end
    return out
end

local function GetCVarValue(name)
    if C_CVar and C_CVar.GetCVar then return C_CVar.GetCVar(name) end
    if GetCVar then return GetCVar(name) end
end
local function SetCVarValue(name, value)
    if C_CVar and C_CVar.SetCVar then return pcall(C_CVar.SetCVar, name, value) end
    if SetCVar then return pcall(SetCVar, name, value) end
end

------------------------------------------------------------------ fenêtre de copie (tchat, lien web)
local copy = CreateFrame("Frame", "ChillQuestChatCopy", UIParent)
copy:SetSize(640, 420)
copy:SetPoint("CENTER")
copy:SetFrameStrata("FULLSCREEN_DIALOG")
copy:EnableMouse(true)
copy:Hide()
if CQ.Movable then CQ.Movable(copy, "chatCopy") end
copy.bg = copy:CreateTexture(nil, "BACKGROUND")
copy.bg:SetAllPoints()
copy.bg:SetColorTexture(0, 0, 0, 0.92)
copy.title = copy:CreateFontString(nil, "OVERLAY")
copy.title:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
copy.title:SetPoint("TOPLEFT", 12, -10)
copy.title:SetTextColor(1, 0.82, 0)
if CQ.Skin then CQ.Skin(copy, true) end
table.insert(UISpecialFrames, "ChillQuestChatCopy")
local scroll = CreateFrame("ScrollFrame", "ChillQuestChatCopyScroll", copy, "UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 12, -34)
scroll:SetPoint("BOTTOMRIGHT", -32, 12)
local box = CreateFrame("EditBox", "ChillQuestChatCopyText", scroll)
box:SetMultiLine(true)
box:SetAutoFocus(false)
box:SetFontObject(ChatFontNormal)
box:SetWidth(590)
scroll:SetScrollChild(box)
local shown = ""
box:SetScript("OnEscapePressed", function() copy:Hide() end)
box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
box:SetScript("OnMouseUp", function(self) self:HighlightText() end)
box:SetScript("OnTextChanged", function(self, user)           -- lecture seule
    if user and self:GetText() ~= shown then self:SetText(shown) self:HighlightText() end
end)
box:SetScript("OnKeyUp", function(_, key)
    if key == "C" and IsControlKeyDown and IsControlKeyDown() then
        copy.title:SetText(T("Copié ! Colle-le où tu veux (Ctrl+V).", "Copied! Paste it anywhere (Ctrl+V)."))
    end
end)

local function ShowCopy(title, text, toBottom)
    copy.title:SetText(title)
    shown = text
    box:SetText(text)
    copy:Show()
    box:SetFocus()
    box:HighlightText()
    if toBottom then C_Timer.After(0, function() scroll:SetVerticalScroll(scroll:GetVerticalScrollRange()) end) end
end

-- texte d'une ligne de tchat sans couleurs ni icônes ; les liens gardent leur texte [Épée...]
local function Clean(s)
    s = s:gsub("|T.-|t", ""):gsub("|A.-|a", "")
    s = s:gsub("|H.-|h(.-)|h", "%1")
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn.-:", ""):gsub("|r", "")
    s = s:gsub("|K.-|k", "?")                    -- noms Battle.net : protégés par le jeu
    return s
end

local function CopyChat(frame)
    local lines = {}
    local n = frame.GetNumMessages and frame:GetNumMessages() or 0
    for i = 1, n do
        local ok, msg = pcall(frame.GetMessageInfo, frame, i)
        if ok and Plain(msg) and type(msg) == "string" then
            local okc, text = pcall(Clean, msg)
            lines[#lines + 1] = okc and text or "?"
        else
            lines[#lines + 1] = T("(message caché par le jeu)", "(message hidden by the game)")
        end
    end
    local name = (frame.name or (frame.GetName and frame:GetName())) or ""
    local tab = _G[(frame:GetName() or "") .. "Tab"]
    if tab and tab.GetText and Plain(tab:GetText()) and tab:GetText() then name = tab:GetText() end
    ShowCopy(string.format(T("Tchat « %s » : Ctrl+C pour copier (Échap = fermer)", "Chat « %s »: Ctrl+C to copy (Esc = close)"), name),
        table.concat(lines, "\n"), true)
end

-- petit bouton « copier » en haut à droite de chaque fenêtre de tchat (visible au survol)
local copyButtons = {}
local function CopyButton(frame)
    if copyButtons[frame] then return copyButtons[frame] end
    local b = CreateFrame("Button", nil, frame)
    b:SetSize(20, 20)
    b:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 2, 2)
    b:SetFrameLevel(frame:GetFrameLevel() + 10)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexture("Interface\\Buttons\\UI-GuildButton-PublicNote-Up")
    b:SetAlpha(0.25)
    b:SetScript("OnClick", function() safe("copier le tchat", CopyChat, frame) end)
    b:SetScript("OnEnter", function(self)
        self:SetAlpha(1)
        Tip(self, T("Copier ce tchat", "Copy this chat"), 1, 0.82, 0)
        GameTooltip:AddLine(T("Ouvre le texte de la fenêtre, prêt à copier (Ctrl+C).", "Opens the window's text, ready to copy (Ctrl+C)."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) self:SetAlpha(0.25) TipHide() end)
    copyButtons[frame] = b
    return b
end

------------------------------------------------------------------ liens web
local URL_PATTERNS = {
    "(https?://[%w%-%._~:/%?#%[%]@!%$&'%(%)%*%+,;=%%]+)",
    "(www%.[%w%-]+%.[%w%-%._~:/%?#%[%]@!%$&'%(%)%*%+,;=%%]+)",
}
local function Linkify(msg)
    if not msg:find("http", 1, true) and not msg:find("www.", 1, true) then return nil end
    local changed = false
    for _, pat in ipairs(URL_PATTERNS) do
        msg = msg:gsub(pat, function(url)
            if url:find("|", 1, true) then return url end
            changed = true
            return "|cff66bbff|Hurl:" .. url .. "|h[" .. url .. "]|h|r"
        end)
        if changed then break end                  -- (www. déjà pris dans http://www.)
    end
    return changed and msg or nil
end

local URL_EVENTS = { "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_PARTY",
    "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_INSTANCE_CHAT",
    "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_CHANNEL",
    "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM" }

local function UrlFilter(_, event, msg, ...)
    if not On_("urls") or not Plain(msg) or type(msg) ~= "string" then return false end
    local ok, linked = pcall(Linkify, msg)
    if ok and linked then return false, linked, ... end
    return false
end

-- canaux courts : « 1. Général - Hurlevent » -> « G » (le nom seul, jamais le message)
local function ShortChannel(name)
    local base = name:gsub("^%d+%.%s*", ""):gsub("%s*%-.*$", "")
    local first = base:match("^[%z\1-\127\194-\244][\128-\191]*")
    return first and first:upper() or nil
end

-- Le nom du canal n'est JAMAIS changé ici : le jeu compare sa longueur à celle des canaux de chaque fenêtre
-- pour décider de l'afficher. Le raccourcir à cet endroit faisait disparaître tous les messages des canaux
-- (Général, Commerce...) : vu le 22/12. Il est raccourci à l'affichage (ShortenShown, dans HookAdd).
local function ChannelFilter(_, event, msg, author, ...)
    if not (On_("urls") and Plain(msg) and type(msg) == "string") then return false end
    local ok, linked = pcall(Linkify, msg)
    if ok and linked then return false, linked, author, ... end
    return false
end

-- « |Hchannel:channel:1|h[1. Général - Vallée]|h » -> « |Hchannel:channel:1|h[G]|h » dans la ligne affichée
local function ShortenShown(msg)
    return (msg:gsub("(|Hchannel:[^|]*|h%[)([^%]|]+)(%]|h)", function(head, name, tail)
        local s = ShortChannel(name)
        if s then return head .. s .. tail end
    end))
end
CQ.ChatShortenShown = ShortenShown

-- clic sur un lien web : la fenêtre de copie (les autres liens vont au jeu, comme avant)
local function HookLinks()
    if not ItemRefTooltip or ItemRefTooltip.cqUrlHooked then return end
    local original = ItemRefTooltip.SetHyperlink
    if type(original) ~= "function" then return end
    ItemRefTooltip.cqUrlHooked = true
    ItemRefTooltip.SetHyperlink = function(self, link, ...)
        if type(link) == "string" and link:sub(1, 4) == "url:" then
            ShowCopy(T("Lien web : Ctrl+C pour le copier, puis colle-le dans ton navigateur",
                "Web link: Ctrl+C to copy it, then paste it in your browser"), link:sub(5))
            return
        end
        return original(self, link, ...)
    end
end

------------------------------------------------------------------ niveaux des joueurs (demandé le 20/12)
-- « [40:Agla] » dans le tchat : le niveau devant le nom, en couleur de difficulté. Les niveaux viennent de
-- ce que le jeu donne sans rien demander à personne : la liste de ta guilde, ton groupe, tes amis, et les
-- joueurs que tu cibles ou survoles. Un joueur jamais vu reste sans niveau.
local levels = {}                                  -- nom (avec et sans royaume) -> niveau
local function NoteLevel(name, lvl)
    if type(name) ~= "string" or name == "" or type(lvl) ~= "number" or lvl <= 0 then return end
    levels[name] = lvl
    local short = name:match("^([^%-]+)%-")
    if short then levels[short] = lvl end
end
local function NoteUnit(unit)
    if not (UnitExists and UnitExists(unit) and UnitIsPlayer and UnitIsPlayer(unit)) then return end
    local ok, name, realm = pcall(UnitName, unit)
    local okL, lvl = pcall(UnitLevel, unit)
    if not (ok and okL and Plain(name) and Plain(lvl)) then return end
    NoteLevel(realm and realm ~= "" and (name .. "-" .. realm) or name, lvl)
end
local function ScanGuild()
    if not (IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo) then return end
    for i = 1, (GetNumGuildMembers() or 0) do
        local name, _, _, lvl = GetGuildRosterInfo(i)
        NoteLevel(name, lvl)
    end
end
local function ScanGroup()
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    local prefix = (IsInRaid and IsInRaid()) and "raid" or "party"
    for i = 1, n do NoteUnit(prefix .. i) end
end
local function ScanFriends()
    if not (C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex) then return end
    for i = 1, (C_FriendList.GetNumFriends() or 0) do
        local info = C_FriendList.GetFriendInfoByIndex(i)
        if info then NoteLevel(info.name, info.level) end
    end
end
CQ.ChatLevelOf = function(name) return levels[name] end

------------------------------------------------------------------ Tab complète les pseudos (demandé le 22/12)
-- On tape le début d'un pseudo dans la zone de saisie puis Tab : il est complété. Tab encore : le pseudo
-- suivant qui commence pareil. D'abord ceux qui viennent de parler, puis ton groupe, ta guilde, tes amis,
-- les joueurs ciblés ou survolés. Pas dans une commande (« /w Agl » + Tab : le jeu le fait déjà) ni dans
-- un chuchotement (là, Tab change de destinataire, comme d'habitude).
local recent = {}                                   -- nom court -> heure du dernier message
local function NoteSpeaker(author)
    if type(author) ~= "string" or author == "" then return end
    local short = (Ambiguate and Ambiguate(author, "short")) or author:match("^([^%-]+)") or author
    recent[short] = GetTime()
end
CQ.ChatNoteSpeaker = NoteSpeaker

local function Lower(s) return ((CQ.Fold and CQ.Fold(s)) or s:lower()) end
local function Candidates(prefix)
    local p, me = Lower(prefix), UnitName and UnitName("player")
    local seen, list = {}, {}
    local function Add(name, rank)
        if type(name) ~= "string" then return end
        name = name:match("^([^%-]+)") or name
        if name == me or seen[name] or Lower(name):sub(1, #p) ~= p or #name <= #prefix then return end
        seen[name] = true
        list[#list + 1] = { name = name, rank = rank }
    end
    for name, t in pairs(recent) do Add(name, 1000000 + t) end
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    local prefixU = (IsInRaid and IsInRaid()) and "raid" or "party"
    for i = 1, n do
        local ok, name = pcall(UnitName, prefixU .. i)
        if ok and Plain(name) then Add(name, 500000) end
    end
    for name in pairs(levels) do Add(name, 0) end
    table.sort(list, function(x, y) if x.rank ~= y.rank then return x.rank > y.rank end return x.name < y.name end)
    local out = {}
    for i, e in ipairs(list) do out[i] = e.name end
    return out
end
CQ.ChatCandidates = Candidates

local function TabPressed(edit)
    if not On_("tab") then return end
    local chatType = edit.GetAttribute and edit:GetAttribute("chatType")
    if chatType == "WHISPER" or chatType == "BN_WHISPER" then return end
    local text = edit:GetText() or ""
    if text:sub(1, 1) == "/" then return end
    local cursor = edit.GetCursorPosition and edit:GetCursorPosition() or #text
    local st = edit.cqTab
    if st and st.result == text and st.cursor == cursor and #st.list > 1 then   -- Tab encore : le suivant
        st.i = st.i % #st.list + 1
    else
        local before = text:sub(1, cursor)
        local word = before:match("([^%s%p]+)$")
        if not word or #word < 2 then return end
        local list = Candidates(word)
        if #list == 0 then return end
        st = { list = list, i = 1, head = before:sub(1, #before - #word), tail = text:sub(cursor + 1) }
        edit.cqTab = st
    end
    local name = st.list[st.i]
    local newText = st.head .. name .. st.tail
    edit:SetText(newText)
    local pos = #st.head + #name
    if edit.SetCursorPosition then edit:SetCursorPosition(pos) end
    st.result, st.cursor = newText, pos
end
CQ.ChatTab = TabPressed

local function LevelColor(lvl)
    if GetQuestDifficultyColor then
        local ok, c = pcall(GetQuestDifficultyColor, lvl)
        if ok and type(c) == "table" and c.r then return string.format("%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) end
    end
    return "ffd100"
end

-- « |Hplayer:Agla-Royaume:12|h[Agla]|h » -> « |Hplayer:...|h[|cff..40|r:Agla]|h »
local function AddLevels(msg)
    return (msg:gsub("(|Hplayer:([^:|]+)[^|]*|h)(.-)(|h)", function(head, name, shown, tail)
        local lvl = levels[name] or levels[(name:match("^([^%-]+)")) or name]
        if not lvl then return nil end
        local tag = "|cff" .. LevelColor(lvl) .. lvl .. "|r:"
        if shown:find("^%[") then shown = "[" .. tag .. shown:sub(2) else shown = tag .. shown end
        return head .. shown .. tail
    end))
end
CQ.ChatAddLevels = AddLevels

------------------------------------------------------------------ ton nom cité (son + surbrillance)
-- ton nom, ou un des mots que tu as choisis (« Gnomeregan », « tank »... : DB.chat.keywordList, demandé le
-- 22/12) ; rend le début et la longueur du mot trouvé dans le message
local function FindMention(msg, author)
    if not On_("mention") or not Plain(msg) or type(msg) ~= "string" or not Plain(author) then return nil end
    local me = UnitName("player")
    if not me or (type(author) == "string" and (author == me or author:match("^([^%-]+)") == me)) then return nil end
    local lower = msg:lower()
    local words = { me }
    if type(DB.chat.keywordList) == "table" then for _, w in ipairs(DB.chat.keywordList) do words[#words + 1] = w end end
    for _, w in ipairs(words) do
        if type(w) == "string" and #w >= 2 then
            local s = lower:find(w:lower(), 1, true)
            if s then return s, #w end
        end
    end
end
CQ.ChatIsMention = function(msg, author) return (FindMention(msg, author)) ~= nil end

local lastPing = 0
local function MentionFilter(_, event, msg, author, ...)
    local s, len = FindMention(msg, author)
    if not s then return false end
    local now = GetTime()
    if DB.sound and now - lastPing > 5 and PlaySound then
        lastPing = now
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081, "Master")
    end
    if msg:find("|", 1, true) then return false end       -- liens ou couleurs dans le message : on n'y touche pas
    local out = msg:sub(1, s - 1) .. "|cffff8000" .. msg:sub(s, s + len - 1) .. "|r" .. msg:sub(s + len)
    return false, out, author, ...
end

------------------------------------------------------------------ filtre anti-spam (idée du 21/12, comme Global Ignore List)
-- Cache, dans les canaux publics, le dire, le crier et les chuchotements d'inconnus :
--   * les vendeurs d'or et de « boost » : une adresse de site ou un prix en vraie monnaie, ET un mot de
--     vente (gold, boost, powerlevel...) ; les deux à la fois, pour ne jamais cacher une vraie discussion ;
--   * le même message du même joueur répété dans la minute.
-- Jamais : toi, ta guilde, tes amis, ton groupe. Les messages cachés restent lisibles (bouton « Voir »).
local SPAM_EVENTS = { "CHAT_MSG_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_WHISPER", "CHAT_MSG_EMOTE" }
local SELL_WORDS = { "gold", "g0ld", "go1d", "boost", "power%s*l[e]?v[e]?l", "powerlvl", "carry", "cheap", "discount",
    "delivery", "livraison", "pas cher", "promo", "wts", "sell" }
local SITE = { "w%s*w%s*w%s*[%.,]", "[%w]%s*[%.,]%s*c%s*[o0]%s*m%f[%A]", "[%w]%s*[%.,]%s*n%s*e%s*t%f[%A]",
    "%$", "€", "%f[%a]usd%f[%A]", "%f[%a]eur%f[%A]", "paypal", "discord%.gg" }
local function LooksLikeSpam(msg)
    local low = msg:lower()
    local site
    for _, p in ipairs(SITE) do if low:find(p) then site = true break end end
    if not site then return false end
    for _, p in ipairs(SELL_WORDS) do if low:find(p) then return true end end
    return false
end
CQ.ChatLooksLikeSpam = LooksLikeSpam

local function Trusted(author, guid)
    if type(author) ~= "string" or author == "" then return true end
    local short = author:match("^([^%-]+)") or author
    if short == UnitName("player") then return true end
    if guid and type(guid) == "string" then
        if C_FriendList and C_FriendList.IsFriend then
            local ok, f = pcall(C_FriendList.IsFriend, guid)
            if ok and f == true then return true end
        end
        if IsGuildMember then
            local ok, g = pcall(IsGuildMember, guid)
            if ok and g == true then return true end
        end
    end
    if UnitInParty and (UnitInParty(short) or (UnitInRaid and UnitInRaid(short))) then return true end
    return false
end

local verdict, verdictOrder = {}, {}                -- lineID -> true/false : une fenêtre de tchat = un appel
local recent, recentN = {}, 0                        -- auteur .. message -> heure
local hidden, hiddenCount = {}, 0                    -- les derniers messages cachés, pour les relire
local function Remember(id, v)
    verdict[id] = v
    verdictOrder[#verdictOrder + 1] = id
    if #verdictOrder > 200 then verdict[table.remove(verdictOrder, 1)] = nil end
    return v
end
local function Decide(event, msg, author, lineID, guid)
    if Trusted(author, guid) then return false end
    local why
    if DB.chat.spam and LooksLikeSpam(msg) then why = T("vente", "selling") end
    if not why and DB.chat.repeats and event ~= "CHAT_MSG_WHISPER" then
        local key = author .. "\1" .. msg:lower():gsub("%s+", " ")
        local now = GetTime()
        if recent[key] and now - recent[key] < 60 then why = T("répété", "repeated") end
        recent[key] = now
        recentN = recentN + 1
        if recentN > 300 then                                   -- un peu de ménage de temps en temps
            recentN = 0
            for k, t in pairs(recent) do if now - t > 120 then recent[k] = nil end end
        end
    end
    if not why then return false end
    hiddenCount = hiddenCount + 1
    hidden[#hidden + 1] = date("%H:%M ") .. "[" .. why .. "] " .. (author:match("^([^%-]+)") or author) .. " : " .. msg
    if #hidden > 50 then table.remove(hidden, 1) end
    return true
end
local function SpamFilter(_, event, msg, author, ...)
    if not (DB and (DB.chat.spam or DB.chat.repeats)) or Deferred() then return false end
    if not (Plain(msg) and Plain(author)) or type(msg) ~= "string" or type(author) ~= "string" then return false end
    local lineID, guid = select(9, ...), select(10, ...)
    if lineID ~= nil and not Plain(lineID) then lineID = nil end
    if guid ~= nil and not Plain(guid) then guid = nil end
    if lineID and verdict[lineID] ~= nil then return verdict[lineID] end
    local ok, v = pcall(Decide, event, msg, author, lineID, guid)
    v = ok and v or false
    if lineID then Remember(lineID, v) end
    return v
end
CQ.ChatSpamFilter = SpamFilter

CQ.ChatHiddenCount = function() return hiddenCount end
CQ.ShowChatHidden = function()
    if #hidden == 0 then
        Print(T("Aucun message caché par le filtre anti-spam depuis la connexion.", "No message hidden by the spam filter since login."))
        return
    end
    ShowCopy(string.format(T("Messages cachés (%d)", "Hidden messages (%d)"), hiddenCount), table.concat(hidden, "\n"), true)
end

-- chuchotement reçu : un petit son (le jeu n'en met pas toujours)
local function WhisperSound()
    if On_("whisperSound") and DB.sound and PlaySound then
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081, "Master")
    end
end

------------------------------------------------------------------ apparence du tchat (demandé le 20/12)
-- police (celles livrées avec le jeu), contour, ombre, espace entre les lignes ; boutons du tchat cachés ;
-- messages qui ne s'effacent plus. Le jeu ne permet pas de régler l'espace entre les lettres.
local FONTS = {
    { "game", "Celle du jeu", "Game's", nil },
    { "friz", "Friz Quadrata", "Friz Quadrata", "Fonts\\FRIZQT__.TTF" },
    { "arial", "Arial étroite", "Arial Narrow", "Fonts\\ARIALN.TTF" },
    { "morpheus", "Morpheus", "Morpheus", "Fonts\\MORPHEUS.TTF" },
    { "skurri", "Skurri", "Skurri", "Fonts\\SKURRI.TTF" },
}
local OUTLINES = { { "", "Aucun", "None" }, { "OUTLINE", "Fin", "Thin" }, { "THICKOUTLINE", "Épais", "Thick" } }
CQ.CHAT_FONTS, CQ.CHAT_OUTLINES = FONTS, OUTLINES
local function FontPath(key)
    for _, f in ipairs(FONTS) do if f[1] == key then return f[4] end end
end
local origFont = {}
local function ApplyLook(frame)
    if not frame.GetFont then return end
    local font, size, flags = frame:GetFont()
    if not origFont[frame] and font then origFont[frame] = { font, flags } end
    local o = origFont[frame] or { font, flags }
    local path = FontPath(DB.chat.font) or o[1]
    local outline = DB.chat.outline
    if outline == nil then outline = o[2] or "" end
    if path and size then pcall(frame.SetFont, frame, path, size, outline) end
    if frame.SetShadowOffset then
        if DB.chat.shadow == false then frame:SetShadowOffset(0, 0) else frame:SetShadowOffset(1, -1) end
    end
    if frame.SetSpacing then pcall(frame.SetSpacing, frame, DB.chat.spacing or 0) end
    if frame.SetFading then pcall(frame.SetFading, frame, not DB.chat.noFade) end
end
local BUTTONS = { "ChatFrameMenuButton", "ChatFrameChannelButton", "QuickJoinToastButton", "ChatFrameToggleVoiceDeafenButton",
    "ChatFrameToggleVoiceMuteButton" }
local function ApplyButtons()
    for _, n in ipairs(BUTTONS) do
        local b = _G[n]
        if b and b.SetAlpha then b:SetAlpha(DB.chat.hideButtons and 0 or 1) end
        if b and b.EnableMouse and not (InCombatLockdown and InCombatLockdown()) then pcall(b.EnableMouse, b, not DB.chat.hideButtons) end
    end
    for _, f in ipairs(Frames()) do
        local bf = f.buttonFrame or _G[(f:GetName() or "") .. "ButtonFrame"]
        if bf and bf.SetAlpha then bf:SetAlpha(DB.chat.hideButtons and 0 or 1) end
    end
end

-- les niveaux s'ajoutent au moment où la ligne arrive dans la fenêtre (le message n'est pas réécrit
-- avant : les autres addons le reçoivent tel quel)
local hookedAdd = {}
local function HookAdd(frame)
    if hookedAdd[frame] or not frame.AddMessage then return end
    hookedAdd[frame] = true
    local orig = frame.AddMessage
    frame.AddMessage = function(self, msg, ...)
        if CQ.AHSoldSwallow and type(msg) == "string" and Plain(msg) then
            local okS, swallow = pcall(CQ.AHSoldSwallow, msg)
            if okS and swallow then return end                -- la vente est dans sa fenêtre (Auction.lua)
        end
        if DB and DB.chat.levels and not Deferred() and type(msg) == "string" and Plain(msg) and msg:find("|Hplayer:", 1, true) then
            local ok, m = pcall(AddLevels, msg)
            if ok and m then msg = m end
        end
        if DB and DB.chat.short and not Deferred() and type(msg) == "string" and Plain(msg) and msg:find("|Hchannel:", 1, true) then
            local ok, m = pcall(ShortenShown, msg)
            if ok and m then msg = m end
        end
        return orig(self, msg, ...)
    end
end
------------------------------------------------------------------ réglages du jeu et confort de frappe
local TIME_FORMAT = "%H:%M "

local function ApplyTimestamps()
    if Deferred() then return end
    local cur = GetCVarValue("showTimestamps")
    if DB.chat.time then
        if cur ~= TIME_FORMAT then
            if cur and cur ~= "none" and DB.chat.timeBefore == nil then DB.chat.timeBefore = cur end
            SetCVarValue("showTimestamps", TIME_FORMAT)
        end
    elseif cur == TIME_FORMAT then
        SetCVarValue("showTimestamps", DB.chat.timeBefore or "none")
    end
end

local function ApplyClassColors()
    if Deferred() or GetCVarValue("chatClassColorOverride") == nil then return end
    -- 0 : le jeu colore les noms selon la classe ; 1 : couleur du canal
    SetCVarValue("chatClassColorOverride", DB.chat.classColors and "0" or "1")
end

local function ApplyFont(frame)
    local size = DB.chat.fontSize or 0
    if size <= 0 then return end
    if FCF_SetChatWindowFontSize then
        if pcall(FCF_SetChatWindowFontSize, nil, frame, size) then return end
    end
    local font, _, flags = frame:GetFont()
    if font then frame:SetFont(font, size, flags) end
end

local scrollHooked = {}
local function ApplyFrame(frame)
    if Deferred() then return end
    local b = CopyButton(frame)
    b:SetShown(DB.chat.copy and true or false)
    ApplyFont(frame)
    local edit = _G[(frame:GetName() or "") .. "EditBox"]
    if edit and edit.SetAltArrowKeyMode then pcall(edit.SetAltArrowKeyMode, edit, not DB.chat.arrows) end
    if edit and edit.HookScript and not edit.cqTabHooked then
        edit.cqTabHooked = true
        edit:HookScript("OnTabPressed", function(self) safe("tchat", TabPressed, self) end)
    end
    local maxLines = frame.GetMaxLines and frame:GetMaxLines()
    if DB.chat.lines and frame.SetMaxLines and type(maxLines) == "number" and maxLines < 1000 then
        pcall(frame.SetMaxLines, frame, 1000)                -- (vide la fenêtre : fait à la connexion)
    end
    ApplyLook(frame)
    HookAdd(frame)
    if not scrollHooked[frame] and frame.HookScript then
        scrollHooked[frame] = true
        frame:HookScript("OnMouseWheel", function(self, delta)
            if not On_("scroll") or not (IsShiftKeyDown and IsShiftKeyDown()) then return end
            if delta > 0 then if self.ScrollToTop then self:ScrollToTop() end
            elseif self.ScrollToBottom then self:ScrollToBottom() end
        end)
    end
end

local filtersOn = false
local function ApplyAll()
    if not DB or Deferred() then return end
    for _, f in ipairs(Frames()) do safe("tchat", ApplyFrame, f) end
    safe("tchat", ApplyTimestamps)
    safe("tchat", ApplyClassColors)
    safe("tchat", ApplyButtons)
    if not filtersOn and ChatFrame_AddMessageEventFilter then
        filtersOn = true
        for _, e in ipairs(URL_EVENTS) do
            if e ~= "CHAT_MSG_CHANNEL" then ChatFrame_AddMessageEventFilter(e, UrlFilter) end
        end
        ChatFrame_AddMessageEventFilter("CHAT_MSG_CHANNEL", ChannelFilter)
        for _, e in ipairs({ "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_PARTY",
            "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_CHANNEL", "CHAT_MSG_INSTANCE_CHAT" }) do
            ChatFrame_AddMessageEventFilter(e, MentionFilter)
        end
        for _, e in ipairs(SPAM_EVENTS) do ChatFrame_AddMessageEventFilter(e, SpamFilter) end
        HookLinks()
    end
end

On("PLAYER_LOGIN", function() C_Timer.After(1, ApplyAll) end)
On("UPDATE_CHAT_WINDOWS", function() if DB then ApplyAll() end end)
On("PLAYER_LOGIN", function()
    C_Timer.After(3, function()
        if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) elseif GuildRoster then pcall(GuildRoster) end
        safe("tchat", ScanFriends)
        safe("tchat", ScanGroup)
    end)
end)
On("GUILD_ROSTER_UPDATE", function() if DB then safe("tchat", ScanGuild) end end)
On("GROUP_ROSTER_UPDATE", function() if DB then safe("tchat", ScanGroup) end end)
On("FRIENDLIST_UPDATE", function() if DB then safe("tchat", ScanFriends) end end)
On("PLAYER_TARGET_CHANGED", function() if DB then safe("tchat", NoteUnit, "target") end end)
On("UPDATE_MOUSEOVER_UNIT", function() if DB then safe("tchat", NoteUnit, "mouseover") end end)
On("CHAT_MSG_WHISPER", WhisperSound)
for _, e in ipairs({ "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_PARTY",
    "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_CHANNEL", "CHAT_MSG_INSTANCE_CHAT",
    "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM" }) do
    On(e, function(_, author) NoteSpeaker(author) end)
end

-- /chill tchat [copier | liens | couleurs | canaux | heure | fleches | molette | lignes | taille N]
local KEYS = {
    copier = "copy", copy = "copy", liens = "urls", links = "urls", urls = "urls",
    couleurs = "classColors", colors = "classColors", canaux = "short", channels = "short",
    heure = "time", time = "time", fleches = "arrows", arrows = "arrows", molette = "scroll", scroll = "scroll",
    lignes = "lines", lines = "lines",
}
local NAMES = {
    { "copy", "bouton copier", "copy button" }, { "urls", "liens web", "web links" },
    { "classColors", "noms en couleur de classe", "names in class colours" }, { "short", "canaux courts", "short channels" },
    { "time", "heure devant les messages", "time before messages" }, { "arrows", "flèches sans Alt", "arrows without Alt" },
    { "scroll", "Maj + molette", "Shift + wheel" }, { "lines", "1000 lignes gardées", "1000 lines kept" },
}
local function ChatCommand(arg)
    arg = arg or ""
    local word, num = arg:match("^(%S*)%s*(.-)$")
    num = tonumber(num)
    if Deferred() then
        Print(T("Prat est chargé : ChillQuest lui laisse le tchat.", "Prat is loaded: ChillQuest leaves the chat to it."))
        return
    end
    if (word == "taille" or word == "size") and num then
        DB.chat.fontSize = math.max(0, math.min(32, math.floor(num)))
    elseif KEYS[word] then
        DB.chat[KEYS[word]] = not DB.chat[KEYS[word]]
    elseif word ~= "" then
        Print(T("Tchat : /chill tchat [copier | liens | couleurs | canaux | heure | fleches | molette | lignes | taille N]",
            "Chat: /chill chat [copy | links | colors | channels | time | arrows | scroll | lines | size N]"))
    end
    ApplyAll()
    for _, n in ipairs(NAMES) do
        Print(string.format("  %s : %s", T(n[2], n[3]),
            DB.chat[n[1]] and ("|cff55ff55" .. T("oui", "on") .. "|r") or ("|cffff5555" .. T("non", "off") .. "|r")))
    end
    Print(string.format("  %s : %s", T("taille de police", "font size"),
        (DB.chat.fontSize or 0) > 0 and tostring(DB.chat.fontSize) or T("celle du jeu", "the game's")))
end

CQ.ChatCommand, CQ.ApplyChat, CQ.CopyChat = ChatCommand, ApplyAll, CopyChat

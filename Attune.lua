-- ChillQuest - accès et clés des donjons et des raids (demandé le 27/12, sur l'idée de l'addon Attune ; écrit
-- de zéro, rien n'en est recopié).
--   * une icône sous l'horloge (ou les options) ouvre la fenêtre ;
--   * chaque accès se déplie d'un clic ; les étapes sont cochées toutes seules (quête rendue, objet possédé) ;
--   * la bulle à droite d'une ligne prépare un message dans la zone de saisie du tchat, avec le lien de la clé :
--     le joueur choisit le canal et appuie sur Entrée, l'addon n'envoie rien.
-- Numéros des objets et des quêtes finales vérifiés le 27/12 (base de données de Classic) ; Forever peut différer.
local ADDON, CQ = ...
local T, safe, On, Tip, TipHide = CQ.T, CQ.safe, CQ.On, CQ.Tip, CQ.TipHide
local DB
CQ.UseDB(function(db) DB = db end)

local function Count(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    local ok, n = pcall(f, id, true)
    return ok and tonumber(n) or 0
end
local function Done(id)
    local f = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted
    local ok, v = false, nil
    if f then ok, v = pcall(f, id) end
    return ok and v == true
end
local function QuestName(id, fallback)
    local f = C_QuestLog and C_QuestLog.GetTitleForQuestID
    local ok, v = false, nil
    if f then ok, v = pcall(f, id) end
    if ok and type(v) == "string" and v ~= "" then return v end
    if C_QuestLog and C_QuestLog.RequestLoadQuestByID then pcall(C_QuestLog.RequestLoadQuestByID, id) end
    return fallback
end
local function ItemLink(id)
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok, _, link = pcall(f, id)
    return ok and type(link) == "string" and link or nil
end

-- la chaîne d'Onyxia : { quête, nom anglais (si le jeu ne donne pas encore le titre) }
local ONY_ALLIANCE = { { 4182, "Dragonkin Menace" }, { 4183, "The True Masters" }, { 4184, "The True Masters" },
    { 4185, "The True Masters" }, { 4186, "The True Masters" }, { 4223, "The True Masters" },
    { 4224, "The True Masters" }, { 4241, "Marshal Windsor" }, { 4242, "Abandoned Hope" }, { 4264, "A Crumpled Up Note" },
    { 4282, "A Shred of Hope" }, { 4322, "Jail Break!" }, { 6402, "Stormwind Rendezvous" },
    { 6403, "The Great Masquerade" }, { 6501, "The Dragon's Eye" }, { 6502, "Drakefire Amulet" } }
local ONY_HORDE = { { 4903, "Warlord's Command" }, { 4941, "Eitrigg's Wisdom" }, { 4974, "For The Horde!" },
    { 6566, "What the Wind Carries" }, { 6567, "The Champion of the Horde" }, { 6568, "The Testament of Rexxar" },
    { 6569, "Oculus Illusions" }, { 6570, "Emberstrife" }, { 6585, "The Test of Skulls, Axtroz" },
    { 6601, "Ascension..." }, { 6602, "Blood of the Black Dragon Champion" } }

-- les accès : { key, level, name, item (la clé), quest (ou chaîne), how (où l'obtenir) }
local function Entries()
    local horde = UnitFactionGroup and UnitFactionGroup("player") == "Horde"
    return {
        { key = "gnomer", level = 30, name = T("Gnomeregan : clé de l'atelier", "Gnomeregan: Workshop Key"), item = 6893,
            how = T("Facultative : elle ouvre l'entrée de service.", "Optional: it opens the service entrance.") },
        { key = "scarlet", level = 34, name = T("Monastère écarlate : clé écarlate", "Scarlet Monastery: Scarlet Key"), item = 7146,
            how = T("Dans la bibliothèque ; elle ouvre l'armurerie et la cathédrale.", "In the Library; it opens the Armory and the Cathedral.") },
        { key = "zf", level = 44, name = T("Zul'Farrak : maillet", "Zul'Farrak: mallet"), item = 9240,
            how = T("Maillet sacré aux Hinterlands, puis à l'autel de Jintha'Alor. Il appelle Gahz'rilla.",
                "Sacred Mallet in the Hinterlands, then the altar at Jintha'Alor. It summons Gahz'rilla.") },
        { key = "mara", level = 46, name = T("Maraudon : sceptre de Celebras", "Maraudon: Scepter of Celebras"), item = 17191,
            how = T("Par les quêtes de Maraudon (Celebras) ; il téléporte au milieu du donjon.",
                "From the Maraudon quests (Celebras); it teleports you into the middle of the dungeon.") },
        { key = "brd", level = 52, name = T("Profondeurs de Rochenoire : clé d'Ombreforge", "Blackrock Depths: Shadowforge Key"),
            item = 11000, quest = 3802,
            how = T("Récompense de la quête « L'héritage des Sombrefers », dans les Profondeurs.",
                "Reward of the quest \"Dark Iron Legacy\", inside the Depths.") },
        { key = "dm", level = 56, name = T("Hache-Tripes : clé en croissant", "Dire Maul: Crescent Key"), item = 18249,
            how = T("Sur Pusillin, dans l'aile est.", "From Pusillin, in the east wing.") },
        { key = "ubrs", level = 57, name = T("Pic de Rochenoire (haut) : sceau d'ascension", "Upper Blackrock Spire: Seal of Ascension"),
            item = 12344,
            how = T("Suite de quêtes commencée dans le bas du Pic ; un seul sceau suffit pour le groupe.",
                "Quest line started in the lower Spire; one seal is enough for the group.") },
        { key = "scholo", level = 58, name = T("Scholomance : clé squelette", "Scholomance: Skeleton Key"), item = 13704,
            quest = horde and 5511 or 5505,
            how = T("Récompense de la quête « La clé de la Scholomance » (Maleterres de l'ouest).",
                "Reward of the quest \"The Key to Scholomance\" (Western Plaguelands).") },
        { key = "strat", level = 58, name = T("Stratholme : clé de la ville", "Stratholme: Key to the City"), item = 12382,
            how = T("Trouvée dans Stratholme ; elle ouvre l'entrée de service.", "Found inside Stratholme; it opens the service gate.") },
        { key = "mc", level = 60, name = T("Raid : Cœur du Magma", "Raid: Molten Core"), quest = 7848,
            how = T("Lothos Ouvrefaille, au mont Rochenoire ; rapporter un fragment du Magma des Profondeurs.",
                "Lothos Riftwaker, in Blackrock Mountain; bring a Core Fragment from the Depths.") },
        { key = "ony", level = 60, name = T("Raid : Onyxia", "Raid: Onyxia"), item = 16309, chain = horde and ONY_HORDE or ONY_ALLIANCE,
            how = T("Longue suite de quêtes jusqu'à l'amulette Drakefeu.", "A long quest line ending with the Drakefire Amulet.") },
        { key = "bwl", level = 60, name = T("Raid : Repaire de l'Aile noire", "Raid: Blackwing Lair"), quest = 7761,
            how = T("Quête « L'ordre de Main-noire », dans le haut du Pic de Rochenoire.",
                "Quest \"Blackhand's Command\", in Upper Blackrock Spire.") },
    }
end

-- les étapes d'un accès : { {text, done} }, puis « tout est fait »
local function Steps(e)
    local got = e.item and Count(e.item) > 0
    local out = {}
    if e.chain then
        -- une étape plus loin déjà rendue : celles d'avant le sont forcément
        local upTo = got and #e.chain or 0
        for i, q in ipairs(e.chain) do if Done(q[1]) and i > upTo then upTo = i end end
        for i, q in ipairs(e.chain) do out[i] = { text = QuestName(q[1], q[2]), done = i <= upTo } end
        return out, got or upTo == #e.chain
    end
    local quested = e.quest and Done(e.quest) or false
    if e.quest then out[#out + 1] = { text = QuestName(e.quest, T("La quête d'accès", "The attunement quest")), done = quested or got or false } end
    if e.item then
        local link = ItemLink(e.item)
        out[#out + 1] = { text = link or T("La clé", "The key"), done = got or false }
    end
    if e.item then return out, got end
    return out, quested
end
CQ.AttuneSteps = function(key)
    for _, e in ipairs(Entries()) do if e.key == key then return Steps(e) end end
end

-- le message pour le tchat (le joueur l'envoie lui-même)
local function Message(e)
    local steps, all = Steps(e)
    local link = e.item and ItemLink(e.item)
    local head = e.name .. (link and (" " .. link) or "")
    if all then return head .. " : " .. T("fait", "done") end
    local n, nextStep = 0, nil
    for _, s in ipairs(steps) do
        if s.done then n = n + 1 elseif not nextStep then nextStep = s.text end
    end
    -- le lien de la clé est déjà en tête : ne pas le répéter
    if nextStep == link then nextStep = nil end
    return head .. " : " .. n .. "/" .. #steps .. (nextStep and (", " .. T("à faire", "next") .. " : " .. nextStep) or "")
end
local function Share(e)
    local msg = Message(e)
    if CQ.ChatInsert then CQ.ChatInsert(msg) elseif ChatFrame_OpenChat then ChatFrame_OpenChat(msg) end
end

------------------------------------------------------------------ la guilde (éteint au départ)
-- Allumé : ChillQuest envoie à la guilde, par le canal caché des addons, la liste de tes accès faits, et reçoit
-- la leur. Rien d'autre n'est envoyé ; rien n'est gardé après la partie.
local PREFIX = "ChillQuestA"
local mates, asked, answered = {}, -60, -30            -- [nom] = { [accès] = true }
local function Sharing()
    return DB and DB.assist and DB.assist.keys == true and IsInGuild and IsInGuild()
        and C_ChatInfo and C_ChatInfo.SendAddonMessage and true or false
end
local function Mine()
    local out = {}
    for _, e in ipairs(Entries()) do
        local _, all = Steps(e)
        if all then out[#out + 1] = e.key end
    end
    return "A=" .. table.concat(out, ",")
end
local function Send(msg) if Sharing() then pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, "GUILD") end end
local function Ask()
    if not Sharing() or GetTime() - asked < 60 then return end
    asked = GetTime()
    Send("A?")
    Send(Mine())
end
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
On("CHAT_MSG_ADDON", function(prefix, msg, channel, sender)
    if prefix ~= PREFIX or channel ~= "GUILD" or type(msg) ~= "string" or #msg > 250 or not Sharing() then return end
    local who = type(sender) == "string" and sender:match("^[^-]+")
    if not who or who == UnitName("player") then return end
    if msg == "A?" then
        if GetTime() - answered >= 30 then answered = GetTime() Send(Mine()) end
        return
    end
    local list = msg:match("^A=([%a,]*)$")
    if not list then return end
    local set = {}
    for k in list:gmatch("%a+") do set[k] = true end
    mates[who] = set
end)
local function Who(key)
    local out = {}
    for who, set in pairs(mates) do if set[key] then out[#out + 1] = who end end
    table.sort(out)
    return out
end
CQ.AttuneWho = Who

------------------------------------------------------------------ la fenêtre
local WIDTH, LINE = 420, 18
local win = CreateFrame("Frame", "ChillQuestAttune", UIParent)
win:SetSize(WIDTH, 80)
win:SetPoint("CENTER", 0, 40)
win:SetFrameStrata("DIALOG")
win:Hide()
win.bg = win:CreateTexture(nil, "BACKGROUND")
win.bg:SetAllPoints()
win.bg:SetColorTexture(0.02, 0.02, 0.03, 0.94)
if CQ.Skin then CQ.Skin(win, true) end
if CQ.Movable then CQ.Movable(win, "attune", true) end
table.insert(UISpecialFrames, "ChillQuestAttune")
win.title = win:CreateFontString(nil, "OVERLAY")
win.title:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
win.title:SetPoint("TOPLEFT", 10, -8)
win.title:SetTextColor(1, 0.82, 0)
local x = CreateFrame("Button", nil, win, "UIPanelCloseButton")          -- la croix du jeu
x:SetSize(24, 24)
x:SetPoint("TOPRIGHT", -2, -2)
x:SetScript("OnClick", function() win:Hide() end)

local rows, open, Refresh = {}, nil, nil
local share = CreateFrame("Button", "ChillQuestAttuneShare", win)
share:SetSize(WIDTH - 20, 16)
share:SetPoint("BOTTOMLEFT", 10, 6)
share.txt = share:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
share.txt:SetAllPoints()
share.txt:SetJustifyH("LEFT")
share:SetScript("OnClick", function()
    DB.assist = DB.assist or {}
    DB.assist.keys = not DB.assist.keys or nil
    asked = -60
    Ask()
    Refresh()
end)
share:SetScript("OnEnter", function(self)
    Tip(self, T("Accès de la guilde", "Guild attunements"), 1, 0.82, 0, "ANCHOR_RIGHT")
    GameTooltip:AddLine(T("Allumé : la liste de tes accès faits part à la guilde (canal caché des addons) et tu vois qui a quoi en survolant une ligne. Seuls ceux qui l'ont allumé apparaissent.",
        "On: the list of your finished attunements is sent to the guild (hidden addon channel) and hovering a line shows who has what. Only those who turned it on show up."), 1, 1, 1, true)
    GameTooltip:Show()
end)
share:SetScript("OnLeave", TipHide)
local OK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t "
local NO = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:14|t "

local function Row(i)
    if rows[i] then return rows[i] end
    local b = CreateFrame("Button", nil, win)
    b:SetHeight(LINE)
    b.txt = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.txt:SetPoint("LEFT")
    b.txt:SetPoint("RIGHT", -22, 0)
    b.txt:SetJustifyH("LEFT")
    b.txt:SetWordWrap(false)
    b:SetScript("OnClick", function(self)
        if not self.e then return end
        if open == self.e.key then open = nil else open = self.e.key end
        Refresh()
    end)
    b:SetScript("OnEnter", function(self)
        if not self.e then return end
        Tip(self, self.e.name, 1, 0.82, 0, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.e.how, 1, 1, 1, true)
        if Sharing() then
            local who = Who(self.e.key)
            local names = #who > 15 and (table.concat(who, ", ", 1, 15) .. "...") or table.concat(who, ", ")
            GameTooltip:AddLine(T("Dans la guilde : ", "In the guild: ") .. (#who > 0 and names or T("personne de connu", "nobody known")),
                0.25, 1, 0.25, true)
        end
        GameTooltip:AddLine(T("Clic : voir les étapes", "Click: see the steps"), 0.6, 0.8, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", TipHide)
    b.say = CreateFrame("Button", nil, b)
    b.say:SetSize(16, 16)
    b.say:SetPoint("RIGHT")
    b.say.icon = b.say:CreateTexture(nil, "ARTWORK")
    b.say.icon:SetAllPoints()
    b.say.icon:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-Chat-Up")
    b.say:SetScript("OnClick", function() if b.e then safe("accès", Share, b.e) end end)
    b.say:SetScript("OnEnter", function(self)
        Tip(self, T("Mettre dans le tchat", "Put in the chat"), 1, 0.82, 0, "ANCHOR_RIGHT")
        GameTooltip:AddLine(T("Le message s'écrit dans la zone de saisie : choisis le canal (/g, /gr...) et appuie sur Entrée.",
            "The message is written in the input box: pick the channel (/g, /p...) and press Enter."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b.say:SetScript("OnLeave", TipHide)
    rows[i] = b
    return b
end

Refresh = function()
    if not win:IsShown() then return end
    win.title:SetText(T("Accès et clés", "Attunements and keys"))
    local mine = UnitLevel("player") or 1
    local n, y = 0, 30
    local function Put(text, indent, e)
        n = n + 1
        local r = Row(n)
        r.e = e
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 10 + indent, -y)
        r:SetPoint("RIGHT", -10, 0)
        r.txt:SetText(text)
        r.say:SetShown(e ~= nil)
        r:Show()
        y = y + LINE
    end
    for _, e in ipairs(Entries()) do
        local steps, all = Steps(e)
        local col = all and "|cff55ff55" or (mine + 5 >= e.level and "|cffffffff" or "|cff808080")
        Put((all and OK or NO) .. col .. "[" .. e.level .. "] " .. e.name .. "|r", 0, e)
        if open == e.key then
            for _, s in ipairs(steps) do
                Put((s.done and OK or NO) .. (s.done and "|cff9a9a9a" or "|cffffd100") .. s.text .. "|r", 18)
            end
        end
    end
    for i = n + 1, #rows do rows[i]:Hide() end
    local on = DB and DB.assist and DB.assist.keys == true
    share.txt:SetText(on and ("|cff55ff55" .. T("Partage avec la guilde : oui (clic pour arrêter)", "Sharing with the guild: on (click to stop)") .. "|r")
        or ("|cff9a9a9a" .. T("Partage avec la guilde : non (clic pour voir qui a quoi)", "Sharing with the guild: off (click to see who has what)") .. "|r"))
    win:SetHeight(y + 28)
end

win:SetScript("OnShow", function() safe("accès", Ask) safe("accès", Refresh) end)
On("BAG_UPDATE_DELAYED", function() safe("accès", Refresh) end)
On("QUEST_TURNED_IN", function() C_Timer.After(0.5, function() safe("accès", Refresh) end) end)
CQ.OnLanguage(function() safe("accès", Refresh) end)
CQ.AttuneToggle = function() win:SetShown(not win:IsShown()) end
CQ.AttuneRows = rows

------------------------------------------------------------------ l'icône sous l'horloge
if CQ.AddClockButton and CQ.MakeButton then
    local btn = CQ.MakeButton(CQ.clock or UIParent, nil, nil, 18, 0, 0, 0)
    CQ.Discreet(btn, "Interface\\Icons\\INV_Misc_Key_03")
    btn:SetScript("OnClick", function() CQ.AttuneToggle() end)
    btn:SetScript("OnEnter", function(self)
        Tip(self, T("Accès et clés", "Attunements and keys"), 1, 0.82, 0)
        GameTooltip:AddLine(T("Donjons et raids : ce qu'il te faut pour entrer, coché tout seul.",
            "Dungeons and raids: what you need to get in, ticked automatically."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", TipHide)
    CQ.AttuneButton = btn
    CQ.AddClockButton(btn, "btnKeys")
end

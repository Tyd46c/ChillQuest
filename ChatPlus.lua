-- ChillQuest - discuter au clavier, plus agréable (demandé le 22/12, « toutes » les idées) :
--   1. au-dessus de la zone de saisie : le canal en couleur ; en chuchotement, « Réponse à Glagla », avec
--      son dernier message et depuis quand ;
--   2. Tab dans une zone de saisie vide : canal suivant (Dire, Groupe, Raid, Guilde, les derniers à t'avoir
--      chuchoté) ;
--   3. texte de saisie plus gros, et un compteur quand on approche des 255 caractères ;
--   4. les messages envoyés sont gardés : flèche haut les rappelle même après un /reload ;
--   5. quelques accents remis en tapant (ca -> ça, deja -> déjà...), en français seulement ;
--   6. réponses rapides : un chiffre puis Tab (« 2 » + Tab = « J'arrive ! »), ou le petit bouton dans la
--      zone de saisie, ou une touche du clavier ; la liste se modifie depuis ce bouton.
-- Rien n'est envoyé à la place du joueur : tout se passe dans la zone de saisie, il appuie lui-même sur
-- Entrée. Si Prat est chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, Print, On, safe, Tip, TipHide = CQ.T, CQ.Print, CQ.On, CQ.safe, CQ.Tip, CQ.TipHide
local Plain = CQ.Plain
local DB
CQ.UseDB(function(db) DB = db end)

local function Deferred() return CQ.AddOnLoaded("Prat-3.0") or CQ.AddOnLoaded("Prat") end
local function Opt(k) return DB ~= nil and DB.chat ~= nil and DB.chat[k] ~= false and not Deferred() end
local function Short(name)
    if type(name) ~= "string" then return nil end
    return (Ambiguate and Ambiguate(name, "short")) or name:match("^([^%-]+)") or name
end
local function Now() return (time and time()) or 0 end
local function Ago(t)
    local d = Now() - (t or 0)
    if d < 60 then return T("à l'instant", "just now") end
    if d < 3600 then return string.format(T("il y a %d min", "%d min ago"), math.floor(d / 60)) end
    return string.format(T("il y a %d h", "%d h ago"), math.floor(d / 3600))
end

------------------------------------------------------------------ 1. qui t'a chuchoté
local whispers, tellers = {}, {}          -- [nom court] = { t, msg } ; tellers : du plus récent au plus ancien
On("CHAT_MSG_WHISPER", function(msg, author)
    local name = Short(author)
    if not name or not Plain(msg) then return end
    whispers[name] = { t = Now(), msg = msg, full = author }
    for i = #tellers, 1, -1 do if tellers[i] == name then table.remove(tellers, i) end end
    table.insert(tellers, 1, name)
    while #tellers > 3 do table.remove(tellers) end
end)
CQ.ChatTellers = function() return tellers end

local CHAT_NAMES = {
    SAY = { "Dire", "Say" }, YELL = { "Crier", "Yell" }, PARTY = { "Groupe", "Party" }, RAID = { "Raid", "Raid" },
    GUILD = { "Guilde", "Guild" }, OFFICER = { "Officiers", "Officer" }, INSTANCE_CHAT = { "Instance", "Instance" },
    WHISPER = { "Chuchoter", "Whisper" }, EMOTE = { "Émote", "Emote" }, RAID_WARNING = { "Alerte raid", "Raid warning" },
}
local function TypeColor(edit, chatType)
    local key = chatType
    if chatType == "CHANNEL" then key = "CHANNEL" .. tostring(edit:GetAttribute("channelTarget") or "") end
    local info = ChatTypeInfo and (ChatTypeInfo[key] or ChatTypeInfo[chatType])
    if info and info.r then return info.r, info.g, info.b end
    return 1, 1, 1
end

local function UpdateInfo(edit)
    if not edit.cqInfo then return end
    if not (Opt("replyInfo") or Opt("chanTab")) or not edit:IsShown() then
        edit.cqInfo:Hide() edit.cqBar:Hide()
        if edit.cqInfoBg then edit.cqInfoBg:Hide() end
        return
    end
    local chatType = edit:GetAttribute("chatType") or "SAY"
    local r, g, b = TypeColor(edit, chatType)
    edit.cqBar:SetColorTexture(r, g, b, 0.9)
    edit.cqBar:Show()
    local text
    if chatType == "WHISPER" and Opt("replyInfo") then
        local target = Short(edit:GetAttribute("tellTarget"))
        local w = target and whispers[target]
        if w then
            local said = w.msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            if #said > 70 then said = said:sub(1, 67) .. "..." end
            text = string.format(T("Réponse à %s (%s) : « %s »", "Reply to %s (%s): \"%s\""), target, Ago(w.t), said)
        elseif target then
            text = string.format(T("Chuchotement à %s", "Whisper to %s"), target)
        end
    end
    -- Hors chuchotement, rien au-dessus de la zone : le jeu écrit déjà « Guilde : »
    -- et une ligne de plus se mélangeait au texte du tchat (« c'est fouillis », 22/12).
    edit.cqInfo:SetText(text or "")
    edit.cqInfo:SetTextColor(r, g, b)
    edit.cqInfo:SetShown(text ~= nil)
    if edit.cqInfoBg then edit.cqInfoBg:SetShown(text ~= nil) end
end
CQ.ChatUpdateInfo = UpdateInfo

------------------------------------------------------------------ 2. Tab : canal suivant
local function Channels()
    local list = { { "SAY" } }
    if IsInRaid and IsInRaid() then list[#list + 1] = { "RAID" }
    elseif IsInGroup and IsInGroup() then list[#list + 1] = { "PARTY" } end
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then list[#list + 1] = { "INSTANCE_CHAT" } end
    if IsInGuild and IsInGuild() then list[#list + 1] = { "GUILD" } end
    for _, name in ipairs(tellers) do list[#list + 1] = { "WHISPER", (whispers[name] and whispers[name].full) or name } end
    return list
end
CQ.ChatChannels = Channels

local function NextChannel(edit)
    local list = Channels()
    local cur, target = edit:GetAttribute("chatType"), Short(edit:GetAttribute("tellTarget"))
    local idx = 0
    for i, c in ipairs(list) do
        if c[1] == cur and (cur ~= "WHISPER" or Short(c[2]) == target) then idx = i break end
    end
    local c = list[idx % #list + 1]
    edit:SetAttribute("chatType", c[1])
    if c[2] then edit:SetAttribute("tellTarget", c[2]) end
    if ChatEdit_UpdateHeader then pcall(ChatEdit_UpdateHeader, edit) end
    UpdateInfo(edit)
end
CQ.ChatNextChannel = NextChannel

------------------------------------------------------------------ 6. réponses rapides
local DEFAULT_QUICK = {
    fr = { "Merci !", "J'arrive !", "2 min, j'arrive", "Bien joué !", "Pas de souci", "Désolé, je dois y aller", "Bonne nuit à tous !" },
    en = { "Thanks!", "On my way!", "2 min, coming", "Well played!", "No problem", "Sorry, I have to go", "Good night all!" },
}
local function QuickList()
    if DB and type(DB.chat.quickList) == "table" and #DB.chat.quickList > 0 then return DB.chat.quickList end
    return (CQ.Lang and CQ.Lang() == "fr") and DEFAULT_QUICK.fr or DEFAULT_QUICK.en
end
CQ.ChatQuickList = QuickList

local function ActiveEdit()
    local e = (ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()) or nil
    if e and e:IsShown() then return e end
end
local function InsertText(text)
    local e = ActiveEdit()
    if e then e:Insert(text) return end
    local open = ChatFrame_OpenChat or (ChatFrameUtil and ChatFrameUtil.OpenChat)
    if open then open(text, DEFAULT_CHAT_FRAME) end
end
CQ.ChatInsert = InsertText

-- le menu (bouton de la zone de saisie ou touche du clavier)
local menu = CreateFrame("Frame", "ChillQuestQuickMenu", UIParent)
menu:SetFrameStrata("DIALOG")
menu:SetSize(240, 30)
menu:SetClampedToScreen(true)
menu:EnableMouse(true)
menu.bg = menu:CreateTexture(nil, "BACKGROUND")
menu.bg:SetAllPoints()
menu.bg:SetColorTexture(0.04, 0.04, 0.05, 0.95)
if CQ.Skin then CQ.Skin(menu, true, true) end
menu:Hide()
table.insert(UISpecialFrames, "ChillQuestQuickMenu")
menu.rows = {}

-- clé de tri : sans majuscules ni accents (« Écoute » va avec les E, pas après Z)
local PLAIN = { ["à"] = "a", ["â"] = "a", ["é"] = "e", ["è"] = "e", ["ê"] = "e", ["ë"] = "e", ["î"] = "i", ["ï"] = "i",
    ["ô"] = "o", ["ù"] = "u", ["û"] = "u", ["ç"] = "c", ["É"] = "e", ["È"] = "e", ["Ê"] = "e", ["À"] = "a", ["Ç"] = "c" }
local function SortKey(s)
    return (s:gsub("\195[\128-\191]", function(c) return PLAIN[c] end):lower())
end
local editWin                                -- fenêtre « modifier la liste », créée au premier besoin
-- o = { title = {fr, en}, help = {fr, en}, list = {...}, max = 9, save = function(list) } ; sert aussi aux
-- mots qui te préviennent (ChatTalk.lua)
local function ListEditor(o)
    if not editWin then
        editWin = CreateFrame("Frame", "ChillQuestQuickEdit", UIParent)
        editWin:SetSize(360, 390)
        editWin:SetPoint("CENTER")
        editWin:SetFrameStrata("DIALOG")
        editWin:EnableMouse(true)
        editWin:SetMovable(true)
        editWin:RegisterForDrag("LeftButton")
        editWin:SetScript("OnDragStart", editWin.StartMoving)
        editWin:SetScript("OnDragStop", editWin.StopMovingOrSizing)
        editWin.bg = editWin:CreateTexture(nil, "BACKGROUND")
        editWin.bg:SetAllPoints()
        editWin.bg:SetColorTexture(0.04, 0.04, 0.05, 0.96)
        if CQ.Skin then CQ.Skin(editWin, true, true) end
        table.insert(UISpecialFrames, "ChillQuestQuickEdit")
        editWin.title = editWin:CreateFontString(nil, "OVERLAY")
        editWin.title:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
        editWin.title:SetTextColor(1, 0.82, 0)
        editWin.title:SetPoint("TOPLEFT", 12, -10)
        editWin.help = editWin:CreateFontString(nil, "OVERLAY")
        editWin.help:SetFont(STANDARD_TEXT_FONT, 10, "")
        editWin.help:SetTextColor(0.7, 0.7, 0.7)
        editWin.help:SetPoint("TOPLEFT", 12, -28)
        editWin.help:SetPoint("RIGHT", -12, 0)
        editWin.help:SetJustifyH("LEFT")
        local box = CreateFrame("EditBox", "ChillQuestQuickEditBox", editWin)
        box:SetMultiLine(true)
        box:SetAutoFocus(false)
        box:SetFontObject(ChatFontNormal or GameFontHighlight)
        box:SetPoint("TOPLEFT", 14, -58)
        box:SetPoint("BOTTOMRIGHT", -14, 40)
        box:SetScript("OnEscapePressed", function() editWin:Hide() end)
        box.bg = box:CreateTexture(nil, "BACKGROUND")
        box.bg:SetPoint("TOPLEFT", -4, 4)
        box.bg:SetPoint("BOTTOMRIGHT", 4, -4)
        box.bg:SetColorTexture(1, 1, 1, 0.06)
        editWin.box = box
        local function Lines()
            local list = {}
            for line in ((box:GetText() or "") .. "\n"):gmatch("(.-)\n") do
                line = line:gsub("^%s+", ""):gsub("%s+$", "")
                -- 255 : la limite du jeu (corrigé le 01/01, c'était 200), sans couper un accent en deux
                if #line > 255 then line = (line:sub(1, 255):gsub("[\192-\255][\128-\191]*$", "")) end
                if line ~= "" then list[#list + 1] = line end
            end
            return list
        end
        local save = CQ.MakeButton(editWin, "Enregistrer", "Save", 110, 0.2, 0.5, 0.25)
        save:SetPoint("BOTTOMRIGHT", -12, 10)
        save:SetScript("OnClick", function()
            local list, max, left = Lines(), editWin.o.max or 9, 0
            while #list > max do table.remove(list) left = left + 1 end
            editWin:Hide()
            editWin.o.save(list)
            if left > 0 and CQ.Toast then
                CQ.Toast(string.format(T("%d ligne(s) non gardée(s) : %d au plus.", "%d line(s) not kept: %d at most."), left, max))
            end
        end)
        local sort = CQ.MakeButton(editWin, "Trier A-Z", "Sort A-Z", 110, 0.25, 0.35, 0.55)
        sort:SetPoint("BOTTOMLEFT", 12, 10)
        sort:SetScript("OnClick", function()
            local list = Lines()
            table.sort(list, function(a, b) return SortKey(a) < SortKey(b) end)
            box:SetText(table.concat(list, "\n"))
        end)
        editWin.sort = sort
    end
    editWin.o = o
    CQ.SetL(editWin.title, o.title[1], o.title[2])
    CQ.SetL(editWin.help, o.help[1], o.help[2])
    editWin.box:SetText(table.concat(o.list or {}, "\n"))
    editWin:Show()
    editWin.box:SetFocus()
end
CQ.ListEditor = ListEditor

local function OpenEditor()
    ListEditor({ title = { "Réponses rapides", "Quick replies" },
        help = { "Une phrase par ligne, 10 au plus. Pour les envoyer : clique sur la bulle du tchat.",
            "One line each, 10 at most. To send them: click the chat bubble." },
        list = QuickList(), max = 10,
        save = function(list)
            DB.chat.quickList = list
            Print(string.format(T("Réponses rapides : %d enregistrée(s).", "Quick replies: %d saved."), #list))
        end })
end
CQ.ChatQuickEditor = OpenEditor

local function MenuRow(i)
    local b = menu.rows[i]
    if b then return b end
    b = CreateFrame("Button", nil, menu)
    b:SetSize(228, 20)
    b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 21)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(1, 0.82, 0, 0.15)
    b.txt = b:CreateFontString(nil, "OVERLAY")
    b.txt:SetFont(STANDARD_TEXT_FONT, 12, "")
    b.txt:SetPoint("LEFT", 4, 0)
    b.txt:SetPoint("RIGHT", -4, 0)
    b.txt:SetJustifyH("LEFT")
    if b.txt.SetWordWrap then b.txt:SetWordWrap(false) end
    b:SetScript("OnClick", function(self)
        if not self.keep then menu:Hide() end
        if self.run then self.run() end
    end)
    menu.rows[i] = b
    return b
end

-- « Envoyer à » (28/12, « je ne comprends pas comment l'utiliser ») : on choisit une fois où parler, puis un
-- clic sur la phrase l'envoie. « Écrire » (au départ) la met seulement dans la zone de saisie.
local function Dests()
    local list = { { key = "write", label = T("Écrire", "Type") }, { key = "say", label = T("Dire", "Say"), type = "SAY" } }
    if IsInRaid and IsInRaid() then list[#list + 1] = { key = "raid", label = "Raid", type = "RAID" }
    elseif IsInGroup and IsInGroup() then list[#list + 1] = { key = "party", label = T("Groupe", "Party"), type = "PARTY" } end
    if IsInGuild and IsInGuild() then list[#list + 1] = { key = "guild", label = T("Guilde", "Guild"), type = "GUILD" } end
    if GetChannelList then                                -- général, commerce... : les trois premiers canaux
        local c, n = { GetChannelList() }, 0
        for i = 1, #c, 3 do
            if n < 3 and type(c[i + 1]) == "string" and not c[i + 2] then
                n = n + 1
                list[#list + 1] = { key = "c:" .. c[i + 1], label = c[i] .. ". " .. c[i + 1], type = "CHANNEL", target = c[i] }
            end
        end
    end
    local last = tellers[1]
    if last then
        list[#list + 1] = { key = "reply", label = "@ " .. last, type = "WHISPER",
            target = (whispers[last] and whispers[last].full) or last }
    end
    return list
end
local function Dest(list)
    for _, d in ipairs(list) do if DB and d.key == DB.chat.quickTo then return d end end
    return list[1]                                        -- plus dans le groupe... : on n'envoie nulle part
end

local toBar = CreateFrame("Frame", nil, menu)
toBar:SetPoint("TOPLEFT", 6, -6)
toBar:SetSize(228, 20)
toBar:Hide()
toBar.title = toBar:CreateFontString(nil, "OVERLAY")
toBar.title:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
toBar.title:SetPoint("TOPLEFT", 2, -2)
toBar.title:SetTextColor(1, 0.82, 0)
local toButtons = {}
local function PaintTo()
    local list = Dests()
    local cur = Dest(list)
    toBar.title:SetText(cur.type and T("Clique une phrase, puis Entrée :", "Click a line, then press Enter:")
        or T("Où envoyer ta phrase ?", "Where to send your line?"))
    -- les canaux ont un nom long : boutons plus larges ; on passe à la ligne quand la place manque
    local x, row = 0, 0
    for i, d in ipairs(list) do
        local b = toButtons[i]
        if not b then
            b = CreateFrame("Button", "ChillQuestQuickTo" .. i, toBar)
            b.bg = b:CreateTexture(nil, "BACKGROUND")
            b.bg:SetAllPoints()
            b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
            b.txt = b:CreateFontString(nil, "OVERLAY")
            b.txt:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
            b.txt:SetPoint("CENTER")
            b.txt:SetWordWrap(false)
            b:SetScript("OnClick", function(self)
                DB.chat.quickTo = self.key
                PaintTo()
            end)
            toButtons[i] = b
        end
        local w = d.type == "CHANNEL" and 113 or 74
        if x + w > 230 then x, row = 0, row + 1 end
        b:SetSize(w, 20)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", x, -21 - row * 22)          -- sous la croix de fermeture
        b.txt:SetWidth(w - 4)
        x = x + w + 3
        b.key = d.key
        b.txt:SetText(d.label)
        if d == cur then b.bg:SetColorTexture(0.15, 0.45, 0.2, 1) else b.bg:SetColorTexture(1, 1, 1, 0.1) end
        b:Show()
    end
    for i = #list + 1, #toButtons do toButtons[i]:Hide() end
    local height = 23 + (row + 1) * 22
    toBar:SetHeight(height)
    return height + 4
end
local function Say(text)
    local d = Dest(Dests())
    -- « /g ... » : déjà une commande, elle va dans la zone de saisie
    if d.type and CQ.ChatSend and text:sub(1, 1) ~= "/" then CQ.ChatSend(text, d.type, d.target)
    else InsertText(text) end
end

-- items = { { text = "...", run = function, keep = true (le menu reste ouvert) } } ; top : place prise en haut
local function FillMenu(items, top)
    top = top or 0
    toBar:SetShown(top > 0)
    for i, it in ipairs(items) do
        local b = MenuRow(i)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 6, -6 - top - (i - 1) * 21)
        b.run, b.keep = it.run, it.keep
        b.txt:SetText(it.text)
        b:Show()
    end
    for i = #items + 1, #menu.rows do menu.rows[i]:Hide() end
    menu:SetHeight(12 + top + #items * 21)
end
CQ.ChatFillMenu = FillMenu

local function ShowMenu(anchor)
    local items = {}
    for i, text in ipairs(QuickList()) do
        items[#items + 1] = { text = "|cffffd100" .. i .. "|r   " .. text, run = function() Say(text) end }
    end
    -- « je suis ici », partager une quête... (ChatTalk.lua)
    if CQ.ChatMenuExtras then for _, it in ipairs(CQ.ChatMenuExtras()) do items[#items + 1] = it end end
    items[#items + 1] = { text = "|cff999999" .. T("Modifier la liste...", "Edit the list...") .. "|r", run = OpenEditor }
    FillMenu(items, PaintTo())
    menu.anchor = anchor
    menu:ClearAllPoints()
    if anchor then menu:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 4)
    else menu:SetPoint("BOTTOMLEFT", DEFAULT_CHAT_FRAME or UIParent, "TOPLEFT", 0, 30) end
    menu:Show()
end
CQ.ChatQuickMenu = function(anchor)
    if menu:IsShown() then menu:Hide() else ShowMenu(anchor) end
end
CQ.ChatMenuBack = function() ShowMenu(menu.anchor) end
CQ.BindingActions = CQ.BindingActions or {}
CQ.BindingActions.QUICK = function() CQ.ChatQuickMenu() end

------------------------------------------------------------------ 5. les accents remis en tapant
local FIXES = {
    ca = "ça", deja = "déjà", voila = "voilà", tres = "très", apres = "après", meme = "même", etre = "être",
    bientot = "bientôt", pret = "prêt", prete = "prête", desole = "désolé", desolee = "désolée", plutot = "plutôt",
}
CQ.CHAT_FIXES = FIXES
local function Fix(edit)
    if not Opt("fix") or not (CQ.Lang and CQ.Lang() == "fr") then return end
    local text = edit:GetText() or ""
    if text:sub(1, 1) == "/" then return end
    if edit.GetCursorPosition and edit:GetCursorPosition() ~= #text then return end   -- seulement en bout de texte
    local head, word, sep = text:match("^(.-)(%a+)([%s%.,!%?;:])$")
    if not word then return end
    if #head > 0 and not head:sub(-1):match("[%s%p]") then return end                 -- un morceau de mot
    local fix = FIXES[word:lower()]
    if not fix then return end
    if word:sub(1, 1):match("%u") then                                                 -- Ca -> Ça
        local first = fix:match("^[%z\1-\127\194-\244][\128-\191]*")
        local up = ({ ["ç"] = "Ç", ["é"] = "É", ["ê"] = "Ê", ["à"] = "À" })[first] or first:upper()
        fix = up .. fix:sub(#first + 1)
    end
    local newText = head .. fix .. sep
    edit:SetText(newText)
    if edit.SetCursorPosition then edit:SetCursorPosition(#newText) end
end
CQ.ChatFix = Fix

------------------------------------------------------------------ 3. plus gros, et le compteur
local function ApplyFont(edit)
    if not edit.GetFont then return end
    if not edit.cqFont then edit.cqFont = { edit:GetFont() } end
    local path, size, flags = unpack(edit.cqFont)
    if not path then return end
    local big = Opt("bigInput")
    pcall(edit.SetFont, edit, path, big and math.max(15, (size or 12) + 2) or size, flags or "")
    local header = edit.header or _G[(edit:GetName() or "") .. "Header"]
    if header and header.GetFont then
        if not header.cqFont then header.cqFont = { header:GetFont() } end
        local hp, hs, hf = unpack(header.cqFont)
        if hp then pcall(header.SetFont, header, hp, big and math.max(15, (hs or 12) + 2) or hs, hf or "") end
    end
end

local LIMIT = 255
local function UpdateCount(edit)
    if not edit.cqCount then return end
    local n = #(edit:GetText() or "")
    if not Opt("bigInput") or n < 180 then edit.cqCount:Hide() return end
    edit.cqCount:SetText(n .. " / " .. LIMIT)
    if n >= 245 then edit.cqCount:SetTextColor(1, 0.2, 0.2)
    elseif n >= 220 then edit.cqCount:SetTextColor(1, 0.6, 0.1)
    else edit.cqCount:SetTextColor(0.7, 0.7, 0.7) end
    edit.cqCount:Show()
end
CQ.ChatUpdateCount = UpdateCount

------------------------------------------------------------------ 4. l'historique gardé
local MAX_HISTORY = 40
local function Remember(text)
    if not (Opt("history") and type(text) == "string") then return end
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return end
    DB.chat.historyList = DB.chat.historyList or {}
    local h = DB.chat.historyList
    if h[#h] == text then return end
    h[#h + 1] = text
    while #h > MAX_HISTORY do table.remove(h, 1) end
end
CQ.ChatRemember = Remember

-- flèche haut / bas dans la zone de saisie (30/12) : le jeu ne nous donnait rien (aucun message gardé),
-- ChillQuest note donc ce qui est validé par Entrée et parcourt lui-même sa liste
local function Put(edit, text)
    edit:SetText(text)
    if edit.SetCursorPosition then edit:SetCursorPosition(#text) end
end
local function Browse(edit, key)
    if (key ~= "UP" and key ~= "DOWN") or not (Opt("history") and Opt("arrows")) then return end
    local h = DB.chat.historyList
    if not (h and #h > 0) then return end
    local pos = edit.cqPos
    if key == "UP" then
        if not pos then edit.cqDraft = edit:GetText() or "" end
        pos = pos and math.max(1, pos - 1) or #h
    elseif pos then
        pos = pos + 1
        if pos > #h then
            edit.cqPos = nil
            Put(edit, edit.cqDraft or "")
            return
        end
    else
        return
    end
    edit.cqPos = pos
    Put(edit, h[pos])
end
local function HookHistory(edit)
    edit:HookScript("OnShow", function(self)
        self.cqPos, self.cqTyped = nil, nil
        if Opt("arrows") and self.SetAltArrowKeyMode then pcall(self.SetAltArrowKeyMode, self, false) end
    end)
    edit:HookScript("OnTextChanged", function(self)
        local text = self:GetText()
        if type(text) == "string" and text ~= "" then self.cqTyped = text end
    end)
    edit:HookScript("OnEnterPressed", function(self)
        safe("tchat", Remember, self.cqTyped)
        self.cqPos, self.cqTyped = nil, nil
    end)
    edit:HookScript("OnEscapePressed", function(self) self.cqPos, self.cqTyped = nil, nil end)
    edit:HookScript("OnArrowPressed", function(self, key) safe("tchat", Browse, self, key) end)
end
-- (pas d'écoute de l'envoi des messages : le contrôle du zip refuse toute fonction d'envoi nommée en texte)
if hooksecurefunc and type(ChatEdit_AddHistory) == "function" then
    hooksecurefunc("ChatEdit_AddHistory", function(edit) safe("tchat", Remember, edit and edit:GetText()) end)
end

------------------------------------------------------------------ mise en place sur chaque zone de saisie
local function Setup(edit)
    if not edit or edit.cqPlus or not edit.HookScript then return end
    edit.cqPlus = true
    edit.cqBar = edit:CreateTexture(nil, "OVERLAY")
    edit.cqBar:SetPoint("TOPLEFT", 3, -5)
    edit.cqBar:SetPoint("BOTTOMLEFT", 3, 5)
    edit.cqBar:SetWidth(3)
    edit.cqBar:Hide()
    edit.cqInfo = edit:CreateFontString(nil, "OVERLAY")
    edit.cqInfo:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    edit.cqInfo:SetPoint("BOTTOMLEFT", edit, "TOPLEFT", 6, 1)
    edit.cqInfo:SetPoint("RIGHT", edit, "RIGHT", -6, 0)
    edit.cqInfo:SetJustifyH("LEFT")
    if edit.cqInfo.SetWordWrap then edit.cqInfo:SetWordWrap(false) end
    edit.cqInfo:Hide()
    -- fond sombre derrière « Réponse à … » pour qu'il ne se mélange pas au tchat
    edit.cqInfoBg = edit:CreateTexture(nil, "BACKGROUND")
    edit.cqInfoBg:SetColorTexture(0, 0, 0, 0.75)
    edit.cqInfoBg:SetPoint("TOPLEFT", edit.cqInfo, "TOPLEFT", -4, 3)
    edit.cqInfoBg:SetPoint("BOTTOMRIGHT", edit.cqInfo, "BOTTOMRIGHT", 4, -2)
    edit.cqInfoBg:Hide()
    -- bouton des réponses rapides, à droite dans la zone
    local qb = CreateFrame("Button", nil, edit)
    qb:SetSize(18, 18)
    qb:SetPoint("RIGHT", -6, 0)
    qb.icon = qb:CreateTexture(nil, "ARTWORK")
    qb.icon:SetAllPoints()
    qb.icon:SetTexture("Interface\\GossipFrame\\GossipGossipIcon")
    qb:SetScript("OnClick", function(self) CQ.ChatQuickMenu(self) end)
    qb:SetScript("OnEnter", function(self)
        Tip(self, T("Réponses rapides", "Quick replies"), 1, 0.82, 0)
        GameTooltip:AddLine(T("Clic : choisir où parler, puis la phrase.", "Click: pick where to talk, then the line."), 1, 1, 1, true)
        if Opt("chanTab") then
            GameTooltip:AddLine(T("Tab (zone vide) : canal suivant", "Tab (empty box): next channel"), 0.7, 0.7, 0.7, true)
        end
        GameTooltip:AddLine(T("Astuce Windows : Win + H pour dicter au lieu de taper.", "Windows tip: Win + H to dictate instead of typing."), 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    qb:SetScript("OnLeave", TipHide)
    edit.cqQuick = qb
    edit.cqCount = edit:CreateFontString(nil, "OVERLAY")
    edit.cqCount:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    edit.cqCount:SetPoint("RIGHT", qb, "LEFT", -6, 0)
    edit.cqCount:Hide()

    edit:HookScript("OnShow", function(self)
        safe("tchat", UpdateInfo, self)
        self.cqQuick:SetShown(Opt("quick"))
    end)
    edit:HookScript("OnHide", function(self) self.cqInfo:Hide() self.cqInfoBg:Hide() self.cqBar:Hide() end)
    edit:HookScript("OnTextChanged", function(self, userInput)
        if userInput then safe("tchat", Fix, self) end
        safe("tchat", UpdateCount, self)
    end)
    edit:HookScript("OnTabPressed", function(self)
        local text = self:GetText() or ""
        local n = tonumber(text:match("^%s*(%d%d?)%s*$"))
        if n and Opt("quick") then
            local q = QuickList()[n]
            if q then
                self:SetText(q)
                if self.SetCursorPosition then self:SetCursorPosition(#q) end
            end
            return
        end
        if text == "" and Opt("chanTab") then safe("tchat", NextChannel, self) end
    end)
    HookHistory(edit)
    -- l'historique d'avant le /reload
    if Opt("history") and edit.AddHistoryLine and type(DB.chat.historyList) == "table" then
        for _, line in ipairs(DB.chat.historyList) do pcall(edit.AddHistoryLine, edit, line) end
    end
    ApplyFont(edit)
    if CQ.ChatTalkSetup then safe("tchat", CQ.ChatTalkSetup, edit) end     -- le bouton « je suis ici »
end
CQ.ChatPlusSetup = Setup

local function SetupAll()
    if not DB or Deferred() then return end
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local e = _G["ChatFrame" .. i .. "EditBox"]
        if e then safe("tchat", Setup, e) safe("tchat", ApplyFont, e) end
    end
end
CQ.ChatPlusApply = SetupAll
On("PLAYER_LOGIN", function() C_Timer.After(1, SetupAll) end)
On("UPDATE_CHAT_WINDOWS", function() if DB then SetupAll() end end)
if hooksecurefunc and type(ChatEdit_UpdateHeader) == "function" then
    hooksecurefunc("ChatEdit_UpdateHeader", function(edit) if edit and edit.cqPlus then safe("tchat", UpdateInfo, edit) end end)
end

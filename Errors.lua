-- ChillQuest - attrape-erreurs : garde les erreurs Lua de TOUS les addons (et les actions protégées
-- refusées par le jeu), un petit message dans le tchat, et une fenêtre pour les lire et les copier
-- (/chill erreurs). Idée de BugGrabber + BugSack, en simple.
-- Les erreurs sont gardées d'une session à l'autre (60 au plus) ; la même erreur n'est gardée qu'une
-- fois, avec un compteur.
-- Limite : le jeu charge les addons par ordre alphabétique. BugGrabber s'appelle « !BugGrabber » pour
-- passer en premier ; ChillQuest passe après les addons en A et B : une erreur de ceux-là PENDANT
-- leur chargement n'est pas vue (celles qui arrivent ensuite, en jeu, le sont).
-- Le jeu récent envoie les erreurs par l'événement SCRIPT_ERROR ; l'ancien par seterrorhandler : on
-- prend les deux. Le jeu cache parfois des valeurs (« secrètes ») : on les remplace par un texte.
-- Si BugGrabber est encore chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, Print, MakeButton = CQ.T, CQ.Print, CQ.MakeButton
local DB

local MAX_KEPT = 60
local MAX_PER_SEC = 10
local STACK_LEN, LOCALS_LEN = 3000, 1500

local early = {}             -- erreurs arrivées avant la sauvegarde (avant PLAYER_LOGIN)
local session = 0
local budget, budgetAt = MAX_PER_SEC, 0
local lastNotice, noticeAt = {}, 0
local blockedSeen = {}
local inside = false
local Refresh                -- la fenêtre, plus bas

local function Idle() return CQ.AddOnLoaded("!BugGrabber") end
local function Enabled() return not DB or DB.bugs.on end

local function Clean(v, what)
    if v == nil then return nil end
    if issecretvalue and issecretvalue(v) then return T("(" .. what .. " caché par le jeu)", "(" .. what .. " hidden by the game)") end
    v = tostring(v)
    if v == "" then return nil end
    return v
end

local function Cut(s, n) if s and #s > n then return s:sub(1, n) .. "\n..." end return s end

-- l'addon en cause, d'après le chemin du fichier dans le message ou la pile
local function Culprit(msg, stack)
    local s = (msg or "") .. "\n" .. (stack or "")
    return s:match("AddOns[\\/]([^\\/]+)[\\/]") or "?"
end

local function Notice(e)
    local now = GetTime()
    if lastNotice[e.message] and now - lastNotice[e.message] < 60 then return end
    if now - noticeAt < 5 then return end
    lastNotice[e.message], noticeAt = now, now
    Print(string.format(T("|cffff9933Erreur Lua attrapée|r dans |cffffd100%s|r  ", "|cffff9933Lua error caught|r in |cffffd100%s|r  "), e.addon)
        .. CQ.Link("Lire l'erreur", "Read it", "errors", function() CQ.ErrorsCommand("") end))
end

local function Store(e)
    local list = DB.bugs.list
    for i, old in ipairs(list) do
        if old.message == e.message then
            old.count = (old.count or 1) + 1
            old.time = e.time
            if old.session ~= session then             -- revenue dans cette session : remise à la fin
                old.session = session
                old.stack, old.locals = e.stack or old.stack, e.locals or old.locals
                table.remove(list, i)
                list[#list + 1] = old
                return old, true
            end
            return old, false
        end
    end
    e.count, e.session = 1, session
    list[#list + 1] = e
    while #list > MAX_KEPT do table.remove(list, 1) end
    return e, true
end

local function Record(msg, stack, locals)
    if inside then return end                          -- une erreur pendant qu'on en range une : on laisse
    inside = true
    pcall(function()
        if not Enabled() or Idle() then return end
        local now = GetTime()
        budget = math.min(MAX_PER_SEC, budget + (now - budgetAt) * MAX_PER_SEC)
        budgetAt = now
        if budget < 1 then return end                  -- avalanche d'erreurs : on souffle
        budget = budget - 1
        msg = Clean(msg, T("message", "message")) or "?"
        local e = { message = msg, stack = Cut(Clean(stack, T("pile", "stack")), STACK_LEN),
                    locals = Cut(Clean(locals, T("variables", "locals")), LOCALS_LEN), time = time() }
        e.addon = Culprit(msg, e.stack)
        if not DB then
            if #early < MAX_KEPT then early[#early + 1] = e end
            return
        end
        local kept, fresh = Store(e)
        if fresh then Notice(kept) end
        if Refresh then Refresh() end
    end)
    inside = false
end

------------------------------------------------------------------ brancher l'attrape-erreurs
if not Idle() then
    local f = CreateFrame("Frame")
    pcall(f.RegisterEvent, f, "SCRIPT_ERROR")          -- jeu récent ; un jeu plus ancien ne le connaît pas
    pcall(f.RegisterEvent, f, "ADDON_ACTION_BLOCKED")
    pcall(f.RegisterEvent, f, "ADDON_ACTION_FORBIDDEN")
    pcall(f.RegisterEvent, f, "LUA_WARNING")           -- avertissements : fichier introuvable, valeur cachée...
    f:SetScript("OnEvent", CQ.Auto(function(_, event, a, b, c, d)
        if event == "SCRIPT_ERROR" then
            Record(b, c, d)                            -- type, texte, pile, variables
        elseif event == "LUA_WARNING" then
            local w = b
            if w == nil then w = a end                 -- (type, texte) ou (texte) selon le jeu
            if Clean(w, "") then Record("LUA_WARNING: " .. Clean(w, "")) end
        else
            local who = Clean(a, "addon") or "?"
            local what = Clean(b, T("fonction", "function")) or "?"
            if blockedSeen[who .. what] then return end
            blockedSeen[who .. what] = true
            Record(string.format(T("%s : action protégée refusée par le jeu (%s) - %s",
                "%s: protected action refused by the game (%s) - %s"), event, who, what),
                debugstack and debugstack(3), debuglocals and debuglocals(4))
        end
    end))
    if not C_ScriptErrors and type(seterrorhandler) == "function" and type(geterrorhandler) == "function" then
        local previous = geterrorhandler()
        seterrorhandler(function(msg, ...)
            Record(msg, debugstack and debugstack(3), debuglocals and debuglocals(4))
            if previous then return previous(msg, ...) end           -- l'affichage du jeu, s'il est allumé
        end)
    end
end

-- les erreurs de ChillQuest lui-même, rattrapées par CQ.safe : gardées aussi
CQ.ReportError = function(err) Record(err, debugstack and debugstack(3), nil) end

CQ.UseDB(function(db)
    DB = db
    DB.bugs.session = (DB.bugs.session or 0) + 1
    session = DB.bugs.session
    for _, e in ipairs(early) do
        local kept, fresh = Store(e)
        if fresh then Notice(kept) end
    end
    early = {}
end)

------------------------------------------------------------------ la fenêtre (/chill erreurs)
local win = CreateFrame("Frame", "ChillQuestErrors", UIParent)
win:SetSize(620, 420)
win:SetPoint("CENTER")
win:SetFrameStrata("DIALOG")
win:EnableMouse(true)
win:SetMovable(true)
win:SetClampedToScreen(true)
win:RegisterForDrag("LeftButton")
win:SetScript("OnDragStart", function(self) self:StartMoving() end)
win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
win.bg = win:CreateTexture(nil, "BACKGROUND")
win.bg:SetAllPoints()
win.bg:SetColorTexture(0, 0, 0, 0.92)
win.title = win:CreateFontString(nil, "OVERLAY")
win.title:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
win.title:SetPoint("TOPLEFT", 12, -10)
win.title:SetTextColor(1, 0.82, 0)
win:Hide()
table.insert(UISpecialFrames, "ChillQuestErrors")
CQ.Skin(win, true)

local scroll = CreateFrame("ScrollFrame", "ChillQuestErrorsScroll", win, "UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 12, -34)
scroll:SetPoint("BOTTOMRIGHT", -32, 44)
local box = CreateFrame("EditBox", "ChillQuestErrorsText", scroll)
box:SetMultiLine(true)
box:SetAutoFocus(false)
box:SetFontObject(ChatFontNormal)
box:SetWidth(570)
box:SetScript("OnEscapePressed", function(self) self:ClearFocus() win:Hide() end)
-- lecture seule : une touche tapée remet le texte affiché (et pas la vue d'une seule erreur, sinon le relevé
-- complet disparaissait) ; en mode relevé, tout reste sélectionné même après un clic dans le texte
local shownText, reportMode = "", false
local function SetBox(text)
    shownText = text
    box:SetText(text)
end
box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
box:SetScript("OnMouseUp", function(self) if reportMode then self:HighlightText() end end)
box:SetScript("OnTextChanged", function(self, user)
    if user and self:GetText() ~= shownText then
        self:SetText(shownText)
        if reportMode then self:HighlightText() end
    end
end)
box:SetScript("OnKeyUp", function(self, key)
    if reportMode and key == "C" and IsControlKeyDown and IsControlKeyDown() then
        win.title:SetText(T("Copié ! Colle-le où tu veux (Ctrl+V).", "Copied! Paste it anywhere (Ctrl+V)."))
    end
end)
scroll:SetScrollChild(box)

local index, allSessions = 0, false

local function Shown()
    local out = {}
    if not DB then return out end
    for _, e in ipairs(DB.bugs.list) do
        if allSessions or e.session == session then out[#out + 1] = e end
    end
    return out
end

local function Text(e)
    local parts = { string.format("|cffffd100%s|r  x%d  %s", e.addon or "?", e.count or 1,
        (date and e.time) and date("%d/%m %H:%M", e.time) or ""), "", e.message }
    if e.stack then parts[#parts + 1] = "\n" .. T("Pile d'appels :", "Call stack:") .. "\n" .. e.stack end
    if e.locals then parts[#parts + 1] = "\n" .. T("Variables :", "Locals:") .. "\n" .. e.locals end
    return table.concat(parts, "\n")
end

Refresh = function()
    if not win:IsShown() then return end
    reportMode = false
    local list = Shown()
    if index > #list then index = #list end
    if index < 1 and #list > 0 then index = #list end
    local where = allSessions and T("toutes les sessions", "all sessions") or T("cette session", "this session")
    if #list == 0 then
        win.title:SetText(string.format(T("Erreurs Lua - %s : aucune", "Lua errors - %s: none"), where))
        SetBox(T("Aucune erreur. Tant mieux !", "No errors. Good!"))
    else
        win.title:SetText(string.format(T("Erreurs Lua - %s : %d / %d", "Lua errors - %s: %d / %d"), where, index, #list))
        SetBox(Text(list[index]))
    end
    box:SetCursorPosition(0)
    win.allBtn.txt:SetText(allSessions and T("Cette session", "This session") or T("Tout voir", "Show all"))
end

-- le relevé complet à copier-coller (pour signaler un bug) : versions en tête, puis chaque erreur, sans couleurs
local function Report()
    local list = Shown()
    local meta = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    local version = meta and meta(ADDON, "Version") or "?"
    local build = GetBuildInfo and table.concat({ GetBuildInfo() }, " ") or "?"
    local lines = { string.format(T("Relevé d'erreurs ChillQuest %s - jeu %s - langue %s - %d erreur(s)",
        "ChillQuest %s error report - game %s - locale %s - %d error(s)"), version, build,
        GetLocale and GetLocale() or "?", #list) }
    for i, e in ipairs(list) do
        lines[#lines + 1] = string.format("\n===== %d / %d =====", i, #list)
        lines[#lines + 1] = Text(e)
    end
    return (table.concat(lines, "\n"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

local function CopyAll()
    win.title:SetText(T("Relevé complet : Ctrl+C pour le copier, puis colle-le où tu veux (Ctrl+V)",
        "Full report: Ctrl+C to copy it, then paste it anywhere (Ctrl+V)"))
    reportMode = true
    SetBox(Report())
    box:SetCursorPosition(0)
    box:SetFocus()
    box:HighlightText()
    -- le jeu place parfois le texte une image plus tard : on resélectionne tout juste après
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function() if reportMode then box:SetFocus() box:HighlightText() end end)
    end
end

local function Btn(fr, en, x, fn, r, g, b)
    local bt = MakeButton(win, fr, en, 96, r or 0.2, g or 0.2, b or 0.24)
    bt:SetPoint("BOTTOMLEFT", x, 10)
    bt:SetScript("OnClick", fn)
    return bt
end
Btn("< Précédente", "< Previous", 12, function() index = math.max(1, index - 1) Refresh() end)
Btn("Suivante >", "Next >", 112, function() index = math.min(#Shown(), index + 1) Refresh() end)
win.allBtn = Btn("Tout voir", "Show all", 212, function() allSessions = not allSessions index = 0 Refresh() end)
Btn("Tout copier", "Copy all", 312, CopyAll, 0.23, 0.44, 0.83)
Btn("Tout effacer", "Clear all", 412, function()
    if DB then DB.bugs.list = {} end
    index = 0
    Refresh()
end, 0.5, 0.18, 0.18)
Btn("Fermer", "Close", 512, function() win:Hide() end, 0.18, 0.49, 0.29)
win:SetScript("OnShow", function() Refresh() end)

-- /chill erreurs [toutes | effacer | on | off]
local function ErrorsCommand(arg)
    if Idle() then
        Print(T("BugGrabber est chargé : c'est lui qui garde les erreurs (ouvre BugSack).",
            "BugGrabber is loaded: it keeps the errors (open BugSack)."))
        return
    end
    if arg == "effacer" or arg == "clear" then
        DB.bugs.list = {}
        Print(T("Erreurs effacées.", "Errors cleared."))
        Refresh()
    elseif arg == "on" or arg == "off" or arg == "oui" or arg == "non" then
        DB.bugs.on = (arg == "on" or arg == "oui")
        Print(T("Attrape-erreurs ", "Error catcher ") .. (DB.bugs.on and T("|cff55ff55allumé|r", "|cff55ff55on|r")
            or T("|cffff5555éteint|r", "|cffff5555off|r")))
    else
        allSessions = (arg == "toutes" or arg == "all")
        index = 0
        if win:IsShown() then Refresh() else win:Show() end
    end
end

CQ.ErrorsCommand = ErrorsCommand
CQ.OnLanguage(function() if Refresh then Refresh() end end)

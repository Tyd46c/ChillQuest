-- ChillQuest - fenêtre d'options, aide, commandes /chill (ou /cq), choix de la langue, accueil à la connexion.
-- Les commandes marchent en français et en anglais, avec ou sans accents, en majuscules ou minuscules :
-- /chill flèche, /chill fleche et /chill arrow font la même chose.
local ADDON, CQ = ...
local T, SetL, Print, safe, On, FmtDur, MakeButton = CQ.T, CQ.SetL, CQ.Print, CQ.safe, CQ.On, CQ.FmtDur, CQ.MakeButton
local DB
CQ.UseDB(function(db) DB = db end)

-- minuscules et sans accents : « Flèche » -> « fleche ». Sans string.lower : selon la langue du système,
-- il peut abîmer les lettres accentuées (UTF-8) ; on remplace d'abord les accents, puis A-Z seulement.
local FOLD = {
    ["à"] = "a", ["â"] = "a", ["ä"] = "a", ["ç"] = "c", ["é"] = "e", ["è"] = "e", ["ê"] = "e", ["ë"] = "e",
    ["î"] = "i", ["ï"] = "i", ["ô"] = "o", ["ö"] = "o", ["ù"] = "u", ["û"] = "u", ["ü"] = "u",
    ["À"] = "a", ["Â"] = "a", ["Ç"] = "c", ["É"] = "e", ["È"] = "e", ["Ê"] = "e", ["Ë"] = "e",
    ["Î"] = "i", ["Ï"] = "i", ["Ô"] = "o", ["Ù"] = "u", ["Û"] = "u", ["Ü"] = "u",
}
local function LowerAscii(c) return string.char(c:byte() + 32) end
local function Fold(s)
    s = s:gsub("\195[\128-\191]", FOLD)
    return (s:gsub("[A-Z]", LowerAscii))
end

------------------------------------------------------------------ aide
local function Help()
    local function line(fr, en) Print("  " .. T(fr, en)) end
    Print(T("commandes (/chill ou /cq) :", "commands (/chill or /cq):"))
    line("|cffffd100bilan|r [dernier]  - bilan de la session (en cours ou précédente)",
         "|cffffd100summary|r [last]  - session summary (current or previous)")
    line("|cffffd100rendre|r  - quêtes terminées à rendre", "|cffffd100turnin|r  - completed quests to turn in")
    line("|cffffd100sorts|r  - sorts à apprendre chez ton maître (d'après ta dernière visite)",
         "|cffffd100spells|r  - spells to learn from your trainer (from your last visit)")
    line("|cffffd100sorts tous|r  - tous les sorts de ta classe vus chez les maîtres, par niveau",
         "|cffffd100spells all|r  - all your class spells seen at trainers, by level")
    line("|cffffd100sorts prochains|r  - prochains sorts et ce qu'ils coûteront (aussi : bouton sablier)",
         "|cffffd100spells next|r  - next spells and what they will cost (also: hourglass button)")
    line("|cffffd100portee|r  - (ennemi ciblé) ce que le jeu répond pour sa distance  |  |cffffd100portee cadre|r - affiche/cache le cadre",
         "|cffffd100range|r  - (targeted enemy) what the game answers about its distance  |  |cffffd100range frame|r - show/hide the frame")
    line("|cffffd100fleche|r  - flèche au sol sous ton personnage (on/off) ; |cffffd100fleche regler|r : boutons pour la caler ;"
         .. " |cffffd100fleche fixe|r / |cffffd100fleche sol|r : boussole en bas de l'écran, ou retour au sol",
         "|cffffd100arrow|r  - ground arrow under your character (on/off) ; |cffffd100arrow tune|r: buttons to fit it ;"
         .. " |cffffd100arrow fixed|r / |cffffd100arrow ground|r: compass at the bottom of the screen, or back to the ground")
    line("|cffffd100/chill|r (sans rien) ou |cffffd100options|r - fenêtre d'options",
         "|cffffd100/chill|r (alone) or |cffffd100options|r - options window")
    line("|cffffd100chaines|r - étapes de chaînes de tes quêtes", "|cffffd100chains|r - chain steps of your quests")
    line("|cffffd100horloge|r - affiche/cache l'horloge   |  |cffffd100taille|r 1.5  - taille de l'horloge",
         "|cffffd100clock|r - show/hide the clock   |  |cffffd100size|r 1.5  - clock size")
    line("|cffffd10012h|r / |cffffd10024h|r - format de l'heure", "|cffffd10012h|r / |cffffd10024h|r - time format")
    line("|cffffd100prochaine|r - affiche/cache le bouton prochaine quête", "|cffffd100next|r - show/hide the next quest button")
    line("|cffffd100recettes|r - affiche/cache l'origine des composants dans la fenêtre des métiers",
         "|cffffd100recipes|r - show/hide reagent sources in the professions window")
    line("|cffffd100lecture|r - mode lecture on/off   |  |cffffd100lecture|r 1.4 - taille du texte de quête",
         "|cffffd100reading|r - reading mode on/off   |  |cffffd100reading|r 1.4 - quest text size")
    line("|cffffd100quete|r - détail de la quête affichée (quoi faire, objectifs, chaîne)",
         "|cffffd100quest|r - details of the shown quest (what to do, objectives, chain)")
    line("|cffffd100idee|r [texte] - note une suggestion (ou bouton Idée de l'horloge)  |  |cffffd100idees|r - la liste  |  |cffffd100idee suppr|r N",
         "|cffffd100idea|r [text] - note a suggestion (or the clock's Idea button)  |  |cffffd100ideas|r - the list  |  |cffffd100idea del|r N")
    line("|cffffd100copier|r [question] - copie la quête (ou celle du PNJ) pour le programme ChillQuest Claude",
         "|cffffd100copy|r [question] - copy the quest (or the NPC's) for the ChillQuest Claude program")
    line("|cffffd100auto|r - parcours TomTom pour toute quête suivie (tracker Blizzard, Questie...) on/off",
         "|cffffd100auto|r - TomTom route for any tracked quest (Blizzard tracker, Questie...) on/off")
    line("|cffffd100rappel|r - rappel des quêtes à rendre on/off   |  |cffffd100son|r - son on/off",
         "|cffffd100reminder|r - turn-in reminder on/off   |  |cffffd100sound|r - sound on/off")
    line("|cffffd100verrou|r - bloque/débloque le déplacement   |  |cffffd100reset|r - positions par défaut",
         "|cffffd100lock|r - lock/unlock moving   |  |cffffd100reset|r - default positions")
    line("|cffffd100langue|r fr / en / auto - langue de l'addon (auto : celle du jeu)  |  in English: |cffffd100/chill language en|r",
         "|cffffd100language|r fr / en / auto - addon language (auto: same as the game)  |  en français : |cffffd100/chill langue fr|r")
end

local function OnOff(v)
    return v and ("|cff55ff55" .. T("activé", "on") .. "|r") or ("|cffff5555" .. T("désactivé", "off") .. "|r")
end

------------------------------------------------------------------ fenêtre d'options (/chill)
local optFrame = CreateFrame("Frame", "ChillQuestOptions", UIParent)
optFrame:SetSize(320, 508)
optFrame:SetPoint("CENTER", 0, 40)
optFrame:SetFrameStrata("FULLSCREEN_DIALOG")
optFrame:EnableMouse(true)
optFrame:SetMovable(true)
optFrame:SetClampedToScreen(true)
optFrame:RegisterForDrag("LeftButton")
optFrame:SetScript("OnDragStart", function(self) self:StartMoving() end)
optFrame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
optFrame.bg = optFrame:CreateTexture(nil, "BACKGROUND")
optFrame.bg:SetAllPoints()
optFrame.bg:SetColorTexture(0, 0, 0, 0.9)
optFrame.title = optFrame:CreateFontString(nil, "OVERLAY")
optFrame.title:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
optFrame.title:SetPoint("TOP", 0, -10)
optFrame.title:SetTextColor(1, 0.82, 0)
optFrame.title:SetText("ChillQuest - Options")
optFrame:Hide()
table.insert(UISpecialFrames, "ChillQuestOptions") -- Échap ferme la fenêtre

local optRows = {}
local function RefreshOptions()
    for _, r in ipairs(optRows) do r.refresh() end
end

-- ligne cliquable : libellé à gauche, état à droite
local function AddRow(y, fr, en, state, click)
    local b = MakeButton(optFrame, fr, en, 296, 0.2, 0.2, 0.24)
    b:SetPoint("TOP", 0, y)
    b.txt:ClearAllPoints()
    b.txt:SetPoint("LEFT", 8, 0)
    b.state = b:CreateFontString(nil, "OVERLAY")
    b.state:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    b.state:SetPoint("RIGHT", -8, 0)
    b.refresh = function() b.state:SetText(state()) end
    b:SetScript("OnClick", function() click() RefreshOptions() end)
    optRows[#optRows + 1] = b
    return b
end

local function AddToggle(y, fr, en, get, set)
    return AddRow(y, fr, en,
        function() return get() and ("|cff55ff55" .. T("OUI", "YES") .. "|r") or ("|cffff5555" .. T("NON", "NO") .. "|r") end,
        function() set(not get()) end)
end

local function AddStepper(y, fr, en, get, set, step, lo, hi)
    local fs = optFrame:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    fs:SetPoint("TOPLEFT", 14, y - 5)
    SetL(fs, fr, en)
    local plus = MakeButton(optFrame, "+", "+", 30, 0.2, 0.2, 0.24)
    plus:SetPoint("TOPRIGHT", -12, y)
    local val = optFrame:CreateFontString(nil, "OVERLAY")
    val:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    val:SetPoint("RIGHT", plus, "LEFT", -6, 0)
    val:SetWidth(40)
    local minus = MakeButton(optFrame, "-", "-", 30, 0.2, 0.2, 0.24)
    minus:SetPoint("RIGHT", val, "LEFT", -6, 0)
    local function change(d)
        local n = math.floor(((get() or 1) + d * step) * 100 + 0.5) / 100
        set(math.max(lo, math.min(hi, n)))
        RefreshOptions()
    end
    plus:SetScript("OnClick", function() change(1) end)
    minus:SetScript("OnClick", function() change(-1) end)
    optRows[#optRows + 1] = { refresh = function() val:SetText(string.format("%.2f", get() or 1)) end }
end

-- choix de la langue : "fr", "en", ou nil = celle du jeu ; tout est réécrit tout de suite
local function SwitchLanguage(choice)
    DB.lang = choice
    CQ.SetLang(choice, true)
    if choice then
        Print(T("Langue : français.", "Language: English.") .. " |cff999999"
            .. T("(/chill langue auto : celle du jeu ; in English: /chill language en)",
                 "(/chill language auto: same as the game ; en français : /chill langue fr)") .. "|r")
    else
        Print(T("Langue : celle du jeu (français).", "Language: same as the game (English)."))
    end
end

local function BuildOptions()
    if optFrame.built then return end
    optFrame.built = true
    local y = -36
    AddToggle(y, "Horloge affichée", "Show the clock", function() return DB.clock.shown end,
        function(v) DB.clock.shown = v; CQ.ApplyClock() end)
    y = y - 26
    AddToggle(y, "Heure au format 24h", "24-hour time", function() return DB.clock.h24 end, function(v) DB.clock.h24 = v end)
    y = y - 26
    AddToggle(y, "Déplacement verrouillé", "Frames locked", function() return DB.clock.locked end, function(v) DB.clock.locked = v end)
    y = y - 26
    AddStepper(y, "Taille de l'horloge", "Clock size", function() return DB.clock.scale end,
        function(v) DB.clock.scale = v; CQ.ApplyClock() end, 0.25, 0.5, 3)
    y = y - 30
    AddToggle(y, "Bouton prochaine quête", "Next quest button", function() return DB.nextq.shown end,
        function(v) DB.nextq.shown = v; CQ.ApplyNext() end)
    y = y - 26
    AddToggle(y, "Cadre portée de l'ennemi", "Enemy range frame", function() return DB.range.shown end,
        function(v) DB.range.shown = v; CQ.UpdateRange() end)
    y = y - 26
    AddToggle(y, "Parcours TomTom auto", "Automatic TomTom route", function() return DB.auto end, function(v) DB.auto = v end)
    y = y - 26
    AddToggle(y, "Flèche au sol / boussole fixe", "Ground arrow / fixed compass", function() return DB.arrowFeet.on end,
        function(v) if v ~= DB.arrowFeet.on then CQ.GroundCommand("") end end)
    y = y - 26
    local tuneBtn = MakeButton(optFrame, "Régler la flèche (sol / boussole)", "Arrow settings (ground / compass)", 296, 0.23, 0.44, 0.83)
    tuneBtn:SetPoint("TOP", 0, y)
    tuneBtn:SetScript("OnClick", function() optFrame:Hide(); CQ.GroundCommand("regler") end)
    y = y - 28
    AddToggle(y, "Mode lecture des quêtes", "Quest reading mode", function() return DB.read.enabled end,
        function(v) DB.read.enabled = v end)
    y = y - 26
    AddStepper(y, "Taille du texte de quête", "Quest text size", function() return DB.read.scale end,
        function(v) DB.read.scale = v end, 0.1, 1, 2)
    y = y - 30
    AddToggle(y, "Rappel des quêtes à rendre", "Turn-in reminder", function() return DB.remind end, function(v) DB.remind = v end)
    y = y - 26
    AddToggle(y, "Étapes de chaînes de quêtes", "Quest chain steps", function() return DB.chains end, function(v) DB.chains = v end)
    y = y - 26
    AddToggle(y, "Sons", "Sounds", function() return DB.sound end, function(v) DB.sound = v end)
    y = y - 26
    AddRow(y, "Langue / Language", "Langue / Language",
        function() return "|cffffd100" .. T("Français", "English") .. "|r" end,
        function() SwitchLanguage(CQ.Lang() == "fr" and "en" or "fr") end)
    y = y - 34
    local reset = MakeButton(optFrame, "Positions par défaut", "Default positions", 150, 0.27, 0.27, 0.3)
    reset:SetPoint("TOPLEFT", 12, y)
    reset:SetScript("OnClick", function()
        local d = CQ.defaults
        DB.clock.point, DB.clock.x, DB.clock.y = d.clock.point, d.clock.x, d.clock.y
        DB.nextq.point, DB.nextq.x, DB.nextq.y = d.nextq.point, d.nextq.x, d.nextq.y
        CQ.ApplyClock(); CQ.ApplyNext()
    end)
    local idea = MakeButton(optFrame, "Écrire une idée", "Write an idea", 130, 0.23, 0.44, 0.83)
    idea:SetPoint("TOPRIGHT", -12, y)
    idea:SetScript("OnClick", function() optFrame:Hide(); CQ.ToggleIdeaBox() end)
    local close = MakeButton(optFrame, "Fermer", "Close", 100, 0.18, 0.49, 0.29)
    close:SetPoint("BOTTOM", 0, 12)
    close:SetScript("OnClick", function() optFrame:Hide() end)
end

local function ToggleOptions()
    if optFrame:IsShown() then optFrame:Hide() return end
    BuildOptions()
    RefreshOptions()
    optFrame:Show()
end

CQ.OnLanguage(RefreshOptions)

------------------------------------------------------------------ commandes
-- commands[mot] = function(arg, msg) ; arg : la suite, en minuscules sans accents ; msg : le texte tapé
local commands = {}
local function Cmd(words, fn)
    for w in words:gmatch("%S+") do commands[w] = fn end
end

-- le texte tapé après la commande, tel quel (majuscules et accents gardés)
local function Rest(msg) return (msg:match("^%s*%S+%s*(.-)%s*$")) or "" end

Cmd("options option config", ToggleOptions)
commands[""] = ToggleOptions
Cmd("aide help ?", Help)
Cmd("bilan summary session", function(arg)
    CQ.PrintSummary(arg == "dernier" or arg == "derniere" or arg == "last" or arg == "previous")
end)
Cmd("portee range", function(arg)
    if arg == "cadre" or arg == "frame" then
        DB.range.shown = not DB.range.shown
        CQ.UpdateRange()
        Print(T("Cadre de portée de l'ennemi ", "Enemy range frame ") .. OnOff(DB.range.shown))
    else
        CQ.PrintRangeDebug()
    end
end)
Cmd("fleche arrow", function(arg) CQ.GroundCommand(arg) end)
Cmd("rendre turnin ready", function() CQ.PrintReady() end)
Cmd("sorts sort maitre spells spell trainer", function(arg)
    if arg == "tous" or arg == "tout" or arg == "classe" or arg == "all" or arg == "class" then
        CQ.PrintClassCatalog()
    elseif arg == "prochains" or arg == "prochain" or arg == "cout" or arg == "next" or arg == "cost" then
        CQ.PrintNextSpells()
    elseif arg == "debug" then
        CQ.TrainerDebug()
    else
        CQ.PrintLearnable(false, false)
    end
end)
Cmd("chaines chaine chains chain", function() CQ.PrintChains() end)
Cmd("horloge clock", function()
    DB.clock.shown = not DB.clock.shown
    CQ.ApplyClock()
    Print(T("Horloge ", "Clock ") .. OnOff(DB.clock.shown))
end)
Cmd("taille size", function(arg)
    local n = tonumber(arg)
    if n and n >= 0.5 and n <= 3 then
        DB.clock.scale = n
        CQ.ApplyClock()
        Print(T("Taille de l'horloge : ", "Clock size: ") .. n)
    else
        Print(T("Utilisation : /chill taille 1.5   (entre 0.5 et 3)", "Usage: /chill size 1.5   (between 0.5 and 3)"))
    end
end)
Cmd("12h", function() DB.clock.h24 = false end)
Cmd("24h", function() DB.clock.h24 = true end)
Cmd("recettes recette composants recipes recipe reagents", function(arg)
    if arg == "reset" then
        DB.recipes.pos = nil
        Print(T("Position du panneau des composants remise par défaut.", "Reagent panel position reset."))
    else
        DB.recipes.shown = not DB.recipes.shown
        Print(T("Origine des composants (fenêtre des métiers) ", "Reagent sources (professions window) ") .. OnOff(DB.recipes.shown))
    end
    safe("recettes", CQ.RenderRecipePanel)
end)
Cmd("prochaine next", function()
    DB.nextq.shown = not DB.nextq.shown
    CQ.ApplyNext()
    Print(T("Bouton prochaine quête ", "Next quest button ") .. OnOff(DB.nextq.shown))
end)
Cmd("lecture reading read", function(arg)
    local n = tonumber(arg)
    if n then
        if n >= 1 and n <= 2 then
            DB.read.scale = n
            Print(T("Taille du texte de quête : ", "Quest text size: ") .. n)
        else
            Print(T("Utilisation : /chill lecture 1.4   (entre 1 et 2)", "Usage: /chill reading 1.4   (between 1 and 2)"))
        end
    else
        DB.read.enabled = not DB.read.enabled
        Print(T("Mode lecture ", "Reading mode ") .. OnOff(DB.read.enabled))
    end
end)
Cmd("quete quoi quest what", function() CQ.PrintQuestDetails() end)
Cmd("idee idea", function(_, msg)
    local txt = Rest(msg)
    local n = Fold(txt):match("^suppr%s+(%d+)$") or Fold(txt):match("^del%s+(%d+)$")
        or Fold(txt):match("^delete%s+(%d+)$") or Fold(txt):match("^remove%s+(%d+)$")
    if n then
        CQ.DeleteIdea(tonumber(n))
    elseif txt == "" then
        CQ.ToggleIdeaBox()
    else
        CQ.AddIdea(txt)
    end
end)
Cmd("idees ideas", function() CQ.PrintIdeas() end)
Cmd("copier claude copy", function(_, msg) CQ.ShowCopy(Rest(msg)) end)   -- on garde la casse de la question
Cmd("auto", function()
    DB.auto = not DB.auto
    Print(T("Parcours TomTom automatique (toute quête suivie) ", "Automatic TomTom route (any tracked quest) ") .. OnOff(DB.auto))
end)
Cmd("rappel reminder remind", function()
    DB.remind = not DB.remind
    Print(T("Rappel des quêtes à rendre ", "Turn-in reminder ") .. OnOff(DB.remind))
end)
Cmd("son sound", function()
    DB.sound = not DB.sound
    Print(T("Son ", "Sound ") .. OnOff(DB.sound))
end)
Cmd("verrou lock", function()
    DB.clock.locked = not DB.clock.locked
    Print(T("Déplacement ", "Moving ") .. (DB.clock.locked and ("|cffff5555" .. T("verrouillé", "locked") .. "|r")
        or ("|cff55ff55" .. T("possible", "allowed") .. "|r")))
end)
Cmd("reset", function()
    local d = CQ.defaults
    DB.clock.point, DB.clock.x, DB.clock.y = d.clock.point, d.clock.x, d.clock.y
    DB.nextq.point, DB.nextq.x, DB.nextq.y = d.nextq.point, d.nextq.x, d.nextq.y
    DB.range.point, DB.range.x, DB.range.y = d.range.point, d.range.x, d.range.y
    CQ.ApplyClock()
    CQ.ApplyNext()
    CQ.ApplyRange()
    Print(T("Positions remises par défaut.", "Positions reset to default."))
end)
Cmd("langue lang language langage", function(arg)
    if arg == "fr" or arg == "francais" or arg == "french" then
        SwitchLanguage("fr")
    elseif arg == "en" or arg == "anglais" or arg == "english" then
        SwitchLanguage("en")
    elseif arg == "auto" then
        SwitchLanguage(nil)
    elseif arg == "" then
        SwitchLanguage(CQ.Lang() == "fr" and "en" or "fr")      -- sans rien : on passe à l'autre langue
    else
        Print(T("Utilisation : /chill langue fr | en | auto", "Usage: /chill language fr | en | auto"))
    end
end)

SLASH_CHILLQUEST1 = "/chill"
SLASH_CHILLQUEST2 = "/cq"
SlashCmdList["CHILLQUEST"] = function(msg)
    if not DB then Print(T("pas encore chargé, réessaie dans un instant.", "not loaded yet, try again in a moment.")) return end
    msg = msg or ""
    local cmd, arg = Fold(msg):match("^%s*(%S*)%s*(.-)%s*$")
    local fn = commands[cmd or ""]
    if fn then fn(arg or "", msg) else Help() end
end

------------------------------------------------------------------ accueil à la connexion
On("PLAYER_LOGIN", function()
    C_Timer.After(6, function()
        if DB.last then
            Print(string.format(T("Dernière session : %s, %d niveau(x), %d quête(s) rendue(s). |cffffd100/chill bilan dernier|r pour le détail.",
                "Last session: %s, %d level(s), %d quest(s) turned in. |cffffd100/chill summary last|r for details."),
                FmtDur(DB.last.dur), DB.last.levels, DB.last.quests))
        end
        local n = CQ.ReadyCount()
        if n > 0 then
            Print(string.format(T("%d quête(s) à rendre dans ton journal (|cffffd100/chill rendre|r).",
                "%d quest(s) to turn in in your quest log (|cffffd100/chill turnin|r)."), n))
        end
        safe("sorts", CQ.PrintLearnable, true, false)
    end)
end)

-- ChillQuest - « Premiers pas » et « Nouveautés » (demandé le 30/12) : une fenêtre au lancement du jeu, avec
-- une case « Ne plus afficher ». Elle revient une fois à chaque nouvelle version (NEWS_VERSION).
local ADDON, CQ = ...
local C_Timer = CQ.Timer
local T, safe, On = CQ.T, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local NEWS_VERSION = "1.16.0"      -- à changer avec les textes ci-dessous à chaque version

local PAGES = {
    news = {
    function() return T("Sacs : groupe « Nouveaux », places vides en une case, tes propres groupes (prends un objet à la souris).",
        "Bags: « New » group, free slots as one, your own groups (pick up an item).") end,
    function() return T("Trajets : barre de vol réparée, bateaux et zeppelins chronométrés, Memory et Taquin pour patienter.",
        "Trips: flight bar fixed, boats and zeppelins timed, Memory and 15-puzzle to pass the time.") end,
    function() return T("Combat : alerte sans tes buffs, « occasion ! » (sort gratuit), ennemi en vue.",
        "Combat: missing-buffs alert, « now! » icon (free spell), enemy nearby.") end,
    function() return T("Quêtes : lecture à voix haute, « Nouveau » dans le suivi.",
        "Quests: read aloud, « New! » in the tracker.") end,
    function() return T("Monde : événements du calendrier, pêche et donjons sur la carte, compteur de récolte.",
        "World: calendar events, fishing and dungeons on the map, gathering counter.") end,
    },
    guide = {
    function() return T("Les réglages : la roue dentée de l'horloge, ou le bouton ChillQuest de la minicarte.",
        "Settings: the clock's gear, or the ChillQuest button on the minimap.") end,
    function() return T("Dans les réglages, une recherche en haut à gauche : tape « sacs », « flèche »...",
        "In the settings, a search box at the top left: type « bags », « arrow »...") end,
    function() return T("Déplacer un cadre : tiens la petite ancre au coin et glisse.",
        "Move a frame: hold the small corner anchor and drag.") end,
    function() return T("Les quêtes : la boussole montre où aller ; dans le suivi, un clic choisit la quête.",
        "Quests: the compass shows where to go; click a quest in the tracker to pick it.") end,
    function() return T("Sous l'horloge : rechercher partout, messages, idées, événements.",
        "Under the clock: search everywhere, messages, ideas, events.") end,
    function() return T("Chaque fonction se coupe d'un clic dans les réglages.",
        "Every feature is turned off with one click in the settings.") end,
    },
}

local win, tab
local function Draw()
    local lines = {}
    for _, f in ipairs(PAGES[tab]) do lines[#lines + 1] = "|cffffd100-|r " .. f() end
    win.body:SetText(table.concat(lines, "\n\n"))
    win.title:SetText(tab == "news" and ("ChillQuest " .. NEWS_VERSION) or "ChillQuest")
    win.check:SetShown(DB.newsHide == NEWS_VERSION)
    win.tabNews.txt:SetText(T("Nouveautés", "What's new"))
    win.tabGuide.txt:SetText(T("Premiers pas", "Getting started"))
    win.settings.txt:SetText(T("Ouvrir les réglages", "Open settings"))
    win.boxText:SetText(T("Ne plus afficher au lancement", "Don't show at login again"))
    win:SetHeight(math.max(260, (win.body:GetStringHeight() or 0) + 140))
end

local function Build()
    win = CreateFrame("Frame", "ChillQuestNews", UIParent)
    win:SetSize(460, 380)
    win:SetPoint("CENTER", 0, 60)
    win:SetFrameStrata("DIALOG")
    win:EnableMouse(true)
    win.bg = win:CreateTexture(nil, "BACKGROUND")
    win.bg:SetAllPoints()
    win.bg:SetColorTexture(0.05, 0.05, 0.07, 0.96)
    if CQ.Skin then CQ.Skin(win, true) end
    win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    win.title:SetPoint("TOP", 0, -12)
    win.tabNews = CQ.MakeButton(win, "Nouveautés", "What's new", 140, 0.2, 0.22, 0.34)
    win.tabNews:SetPoint("TOPLEFT", 16, -38)
    win.tabNews:SetScript("OnClick", function() safe("nouveautés", function() tab = "news" Draw() end) end)
    win.tabGuide = CQ.MakeButton(win, "Premiers pas", "Getting started", 140, 0.2, 0.22, 0.34)
    win.tabGuide:SetPoint("LEFT", win.tabNews, "RIGHT", 6, 0)
    win.tabGuide:SetScript("OnClick", function() safe("nouveautés", function() tab = "guide" Draw() end) end)
    win.body = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    win.body:SetPoint("TOPLEFT", 18, -72)
    win.body:SetWidth(424)
    win.body:SetJustifyH("LEFT")
    win.body:SetJustifyV("TOP")
    -- la coche
    win.box = CreateFrame("Button", nil, win)
    win.box:SetSize(22, 22)
    win.box:SetPoint("BOTTOMLEFT", 14, 12)
    win.box.tex = win.box:CreateTexture(nil, "ARTWORK")
    win.box.tex:SetAllPoints()
    win.box.tex:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
    win.check = win.box:CreateTexture(nil, "OVERLAY")
    win.check:SetAllPoints()
    win.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    win.box:SetScript("OnClick", function()
        safe("nouveautés", function()
            if DB.newsHide == NEWS_VERSION then DB.newsHide = nil else DB.newsHide = NEWS_VERSION end
            Draw()
        end)
    end)
    win.boxText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.boxText:SetPoint("LEFT", win.box, "RIGHT", 4, 0)
    win.settings = CQ.MakeButton(win, "Ouvrir les réglages", "Open settings", 150, 0.2, 0.4, 0.22)
    win.settings:SetPoint("BOTTOMRIGHT", -44, 12)
    win.settings:SetScript("OnClick", function()
        win:Hide()
        if CQ.OpenOptions then safe("nouveautés", CQ.OpenOptions) end
    end)
    if CQ.Movable then CQ.Movable(win, "news") end
    win:Hide()
end

local function Show(which)
    if not DB then return end
    if not win then Build() end
    tab = which or "news"
    Draw()
    win:Show()
end
CQ.ShowNews = Show
On("PLAYER_REGEN_DISABLED", function() if win then win:Hide() end end)

-- au lancement du jeu seulement (pas à chaque /reload ni à chaque écran de chargement)
On("PLAYER_ENTERING_WORLD", function(isLogin)
    if isLogin ~= true then return end
    C_Timer.After(6, function()
        safe("nouveautés", function()
            if not DB or DB.newsHide == NEWS_VERSION then return end
            if InCombatLockdown and InCombatLockdown() then return end
            if ChillQuestWelcome and ChillQuestWelcome:IsShown() then return end   -- l'accueil d'abord
            Show(DB.newsSeen and "news" or "guide")
            DB.newsSeen = true
        end)
    end)
end)

-- ChillQuest - « Premiers pas » et « Nouveautés » (demandé le 30/12) : une fenêtre au lancement du jeu, avec
-- une case « Ne plus afficher ». Elle revient une fois à chaque nouvelle version (NEWS_VERSION).
local ADDON, CQ = ...
local C_Timer = CQ.Timer
local T, safe, On = CQ.T, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local NEWS_VERSION = "1.16.0"      -- à changer avec les textes ci-dessous à chaque version

-- { page des réglages ouverte au clic (nil : aucune), icône, texte }
local PAGES = {
    news = {
        { "bags", "INV_Misc_Bag_08", function() return T("|cff66ccffSacs|r : groupe « Nouveaux », places vides en une case, tes groupes.",
            "|cff66ccffBags|r: « New » group, free slots as one, your own groups.") end },
        { "conso", "Ability_Mount_Gryphon_01", function() return T("|cff66ccffTrajets|r : barre de vol réparée, bateaux chronométrés, mini-jeux.",
            "|cff66ccffTrips|r: flight bar fixed, boats timed, mini-games.") end },
        { "group", "Ability_DualWield", function() return T("|cff66ccffCombat|r sans tes buffs : une alerte.",
            "|cff66ccffCombat|r without your buffs: an alert.") end },
        { "conso", "Spell_Frost_FrostBolt02", function() return T("|cff66ccffSort gratuit|r en grand, et |cff66ccffennemi en vue|r.",
            "|cff66ccffFree spell|r shown big, and |cff66ccffenemy nearby|r.") end },
        { "ui", "INV_Misc_Map_01", function() return T("|cff66ccffCarte|r : pêche et donjons au survol d'une zone.",
            "|cff66ccffMap|r: fishing and dungeons when you hover a zone.") end },
        { "chat", "INV_Letter_01", function() return T("|cff66ccffTchat|r : flèche haut pour renvoyer un message.",
            "|cff66ccffChat|r: up arrow to send a message again.") end },
        { "clock", "INV_Misc_PocketWatch_01", function() return T("|cff66ccffHorloge|r refaite, avec le compteur de récolte.",
            "New |cff66ccffclock|r, with the gathering counter.") end },
    },
    guide = {
        { "general", "INV_Misc_Gear_01", function() return T("|cff66ccffRéglages|r : la roue dentée de l'horloge ou la minicarte.",
            "|cff66ccffSettings|r: the clock's gear or the minimap.") end },
        { "all", "INV_Misc_Spyglass_03", function() return T("|cff66ccffTout|r s'allume ou s'éteint d'un clic.",
            "|cff66ccffEverything|r turns on or off with one click.") end },
        { nil, "Ability_Rogue_Sprint", function() return T("Déplacer un cadre : glisse la petite ancre au coin.",
            "Move a frame: drag the small corner anchor.") end },
        { "quests", "INV_Misc_Note_01", function() return T("|cff66ccffQuêtes|r : la boussole montre où aller.",
            "|cff66ccffQuests|r: the compass shows where to go.") end },
        { "clock", "INV_Misc_PocketWatch_01", function() return T("|cff66ccffHorloge|r : recherche, messages, idées, événements.",
            "|cff66ccffClock|r: search, messages, ideas, events.") end },
    },
}

-- les fonds au choix (textures du jeu) : { nom, texture (nil : couleur unie), assombrissement }
local BACKS = {
    { function() return T("Pierre", "Stone") end, "Interface\\FrameGeneral\\UI-Background-Rock", 0.55 },
    { function() return T("Marbre", "Marble") end, "Interface\\FrameGeneral\\UI-Background-Marble", 0.55 },
    { function() return T("Ardoise", "Slate") end, "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", 1 },
    { function() return T("Uni", "Plain") end, nil },
}

local win, tab
local function Paint()
    local b = BACKS[DB.newsBack or 1] or BACKS[1]
    local t = win.back
    if b[2] then
        t:SetTexture(b[2], "REPEAT", "REPEAT")
        if t.SetHorizTile then t:SetHorizTile(true) t:SetVertTile(true) end
        t:SetVertexColor(b[3], b[3], b[3], 1)
    else
        t:SetColorTexture(0.05, 0.05, 0.07, 1)
        t:SetVertexColor(1, 1, 1, 1)
    end
    win.backBtn.txt:SetText(string.format(T("Fond : %s", "Back: %s"), b[1]()))
end
-- un clic sur une ligne ouvre le réglage dont elle parle
local function Row(i)
    local r = win.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, win)
    r:SetWidth(428)
    r.hl = r:CreateTexture(nil, "HIGHLIGHT")
    r.hl:SetAllPoints()
    r.hl:SetColorTexture(1, 0.82, 0, 0.14)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20)
    r.icon:SetPoint("LEFT", 4, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.text:SetPoint("LEFT", 32, 0)
    r.text:SetWidth(392)
    r.text:SetJustifyH("LEFT")
    r:SetScript("OnClick", function(self)
        if not (self.page and CQ.OpenOptions) then return end
        win:Hide()
        safe("nouveautés", CQ.OpenOptions, self.page)
    end)
    win.rows[i] = r
    return r
end

local function Tab(b, on)
    b:SetAlpha(on and 1 or 0.55)
    b.txt:SetTextColor(1, on and 0.82 or 1, on and 0 or 1)
    b.mark:SetShown(on)
end

local function Draw()
    local y, list = -74, PAGES[tab]
    for i, e in ipairs(list) do
        local r = Row(i)
        r.page = e[1]
        r.icon:SetTexture("Interface\\Icons\\" .. e[2])
        r.text:SetText(e[3]())
        r.hl:SetAlpha(e[1] and 1 or 0)
        local h = math.max(26, (r.text:GetStringHeight() or 0) + 10)
        r:SetHeight(h)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 16, y)
        r:Show()
        y = y - h - 2
    end
    for i = #list + 1, #win.rows do win.rows[i]:Hide() end
    win.title:SetText(tab == "news" and ("ChillQuest " .. NEWS_VERSION) or "ChillQuest")
    win.check:SetShown(DB.newsHide == NEWS_VERSION)
    win.tabNews.txt:SetText(T("Nouveautés", "What's new"))
    win.tabGuide.txt:SetText(T("Premiers pas", "Getting started"))
    Tab(win.tabNews, tab == "news")
    Tab(win.tabGuide, tab == "guide")
    win.settings.txt:SetText(T("Ouvrir les réglages", "Open settings"))
    win.boxText:SetText(T("Ne plus afficher au lancement", "Don't show at login again"))
    win.hint:SetText(T("Clique sur une ligne à mot bleu pour ouvrir son réglage.", "Click a line with a blue word to open its setting."))
    win:SetHeight(math.max(260, -y + 74))
    Paint()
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
    -- fond plein (rien ne doit se voir à travers) et trait doré sous l'onglet ouvert
    win:SetFrameStrata("FULLSCREEN_DIALOG")
    win.bg:Hide()
    win.back = win:CreateTexture(nil, "BACKGROUND", nil, -8)
    win.back:SetPoint("TOPLEFT", 4, -4)
    win.back:SetPoint("BOTTOMRIGHT", -4, 4)
    win.backBtn = CQ.MakeButton(win, "Fond", "Back", 120, 0.2, 0.22, 0.34)
    win.backBtn:SetPoint("TOPRIGHT", -16, -38)
    win.backBtn:SetScript("OnClick", function()
        safe("nouveautés", function()
            DB.newsBack = (DB.newsBack or 1) % #BACKS + 1
            Paint()
        end)
    end)
    for _, b in ipairs({ win.tabNews, win.tabGuide }) do
        b.mark = b:CreateTexture(nil, "OVERLAY")
        b.mark:SetColorTexture(1, 0.82, 0, 1)
        b.mark:SetPoint("BOTTOMLEFT", 2, -4)
        b.mark:SetPoint("BOTTOMRIGHT", -2, -4)
        b.mark:SetHeight(2)
    end
    win.rows = {}
    win.hint = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win.hint:SetPoint("BOTTOM", 0, 42)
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

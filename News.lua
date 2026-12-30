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

local win, tab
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
end

-- bords animés (30/12), pour cette fenêtre seulement : braises, électricité ou rien. Rien ne tourne quand
-- la fenêtre est fermée (le jeu n'appelle pas OnUpdate d'un cadre caché).
local AddEdge
do
    local N = 72
    local STYLES = {
        { "aucun", "none" },
        { "braises", "embers", "Spell_Fire_Fire" },
        { "électrique", "electric", "Spell_Nature_Lightning" },
    }
    local function Style() return (DB and DB.newsEdge) or 2 end
    -- un point du tour du cadre : t de 0 à 1, depuis le coin haut gauche, et la direction vers l'extérieur
    local function Around(t, w, h)
        local d = (t % 1) * 2 * (w + h)
        if d < w then return d, 0, 0, 1 end
        d = d - w
        if d < h then return w, -d, 1, 0 end
        d = d - h
        if d < w then return w - d, -h, 0, -1 end
        return 0, -(h - (d - w)), -1, 0
    end
    local rnd = math.random
    local function Animate(fx, el)
        fx.time, fx.acc = (fx.time or 0) + el, (fx.acc or 0) + el
        if fx.acc < 0.04 then return end
        fx.acc = 0
        local w, h, style, now = fx:GetWidth() or 0, fx:GetHeight() or 0, Style(), fx.time
        for i, s in ipairs(fx.sparks) do
            local x, y, ox, oy
            if style == 2 then                      -- braises : des flammèches qui montent et vacillent
                local life = (now * (0.7 + (i % 5) * 0.12) + i * 0.37) % 1
                x, y = Around(i / N + math.sin(i) * 0.004, w, h)
                x = x + math.sin(now * 3 + i) * 3
                y = y + life * 16
                local size = 20 - 13 * life
                s:SetSize(size, size * 1.4)
                s:SetVertexColor(1, 0.75 - 0.65 * life, 0.05, (1 - life) * (0.7 + 0.3 * rnd()))
            else                                    -- électrique : des arcs qui courent et grésillent
                local head = (now * 0.35 + (i % 3) / 3) % 1
                local back = math.floor((i - 1) / 3) / (N / 3)
                x, y, ox, oy = Around(head - back * 0.22, w, h)
                local jitter = (rnd() - 0.5) * 9
                x, y = x + ox * jitter, y + oy * jitter
                local size = 6 + rnd() * 16 * (1 - back)
                s:SetSize(size, size)
                s:SetVertexColor(0.45 + 0.4 * rnd(), 0.75, 1, (1 - back) * (0.5 + 0.5 * rnd()))
            end
            s:ClearAllPoints()
            s:SetPoint("CENTER", fx, "TOPLEFT", x, y)
        end
    end
    AddEdge = function(frame)
        local fx = CreateFrame("Frame", nil, frame)
        fx:SetPoint("TOPLEFT", 5, -5)
        fx:SetPoint("BOTTOMRIGHT", -5, 5)
        fx:SetFrameLevel((frame:GetFrameLevel() or 1) + 8)
        fx.sparks = {}
        for i = 1, N do
            local s = fx:CreateTexture(nil, "OVERLAY")
            s:SetTexture("Interface\\Cooldown\\star4")
            s:SetBlendMode("ADD")
            fx.sparks[i] = s
        end
        local btn = CreateFrame("Button", nil, frame)
        btn:SetSize(20, 20)
        btn:SetPoint("TOPLEFT", frame, "TOPRIGHT", 1, -52)
        btn.icon = btn:CreateTexture(nil, "ARTWORK")
        btn.icon:SetAllPoints()
        local function Show()
            local st = STYLES[Style()]
            btn.icon:SetTexture("Interface\\Icons\\" .. (st[3] or "Spell_Frost_Stun"))
            fx:SetShown(Style() ~= 1)
        end
        local function Hint(self)
            local st = STYLES[Style()]
            CQ.Tip(self, string.format(T("Bords : %s", "Edges: %s"), T(st[1], st[2])), 1, 0.82, 0)
            GameTooltip:AddLine(T("Clic : changer l'animation.", "Click: change the animation."), 1, 1, 1)
            GameTooltip:Show()
        end
        btn:SetScript("OnClick", function(self)
            safe("nouveautés", function()
                DB.newsEdge = Style() % #STYLES + 1
                Show()
                Hint(self)
            end)
        end)
        btn:SetScript("OnEnter", function(self) safe("nouveautés", Hint, self) end)
        btn:SetScript("OnLeave", CQ.TipHide)
        fx:SetScript("OnUpdate", function(self, el) safe("nouveautés", Animate, self, el) end)
        frame:HookScript("OnShow", Show)
        frame.fx, frame.fxBtn = fx, btn
    end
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
    local solid = win:CreateTexture(nil, "BACKGROUND", nil, -8)
    solid:SetPoint("TOPLEFT", 4, -4)
    solid:SetPoint("BOTTOMRIGHT", -4, 4)
    solid:SetColorTexture(0.05, 0.05, 0.07, 1)
    win:SetFrameStrata("FULLSCREEN_DIALOG")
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
    AddEdge(win)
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

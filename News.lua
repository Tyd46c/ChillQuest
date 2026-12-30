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
    local N = 300                                   -- assez pour le tour d'une grande fenêtre
    local STYLES = {
        { "aucun", "none" },
        { "braises", "embers", "Spell_Fire_Fire" },
        { "électrique", "electric", "Spell_Nature_Lightning" },
    }
    local function Style(fx) return (DB and DB.newsEdge) or fx.def end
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
    local GLOW = "Interface\\GLUES\\MODELS\\UI_Draenei\\GenericGlow64"      -- halo rond et doux
    local STAR = "Interface\\Cooldown\\star4"
    local ARC = 96                                  -- points du tour pour l'éclair

    -- braises : une lueur qui bat le long des bords, des flammes qui lèchent le cadre, quelques escarbilles
    local function Fire(fx, w, h, now)
        for i, g in ipairs(fx.glow) do g:SetAlpha(0.75 + 0.25 * math.sin(now * 7 + i * 1.7) * math.sin(now * 3.1 + i)) end
        local count = math.min(N, math.max(60, math.floor((w + h) / (7 * fx.k))))
        for i, t in ipairs(fx.sparks) do
            t:SetShown(i <= count)
            local life = (now * (1.1 + (i % 7) * 0.13) + i * 0.618) % 1
            local x, y = Around(i / count + math.sin(i * 7.3) * 0.006, w, h)
            x = x + math.sin(now * 5 + i * 2.1) * 3 * life
            if i % 8 == 0 then                      -- escarbille : petite, monte haut
                y = y + life * 38 * fx.k
                t:SetSize(7 * fx.k, 7 * fx.k)
                t:SetVertexColor(1, 0.7, 0.2, 1 - life)
            else                                    -- flamme : haute et jaune à la base, fine et rouge au bout
                y = y + life * 15 * fx.k
                local wide = (15 - 10 * life) * fx.k
                t:SetSize(wide, wide * (1.9 + 0.7 * rnd()))
                t:SetVertexColor(1, 0.72 - 0.62 * life, 0.08 * (1 - life), (1 - life) * 0.85)
            end
            t:ClearAllPoints()
            t:SetPoint("CENTER", fx, "TOPLEFT", x, y)
        end
    end

    -- électrique : un éclair en zigzag tout autour (halo bleu + cœur blanc), des décharges qui courent
    local function Electric(fx, w, h, now)
        local pts = fx.pts
        for i = 1, ARC do
            local x, y, ox, oy = Around((i - 1) / ARC, w, h)
            local j = (rnd() - 0.5) * 8
            if rnd() < 0.05 then j = 6 + rnd() * 10 end          -- une dent plus longue, vers l'extérieur
            pts[i] = pts[i] or {}
            pts[i][1], pts[i][2] = x + ox * j, y + oy * j
        end
        for i = 1, #fx.arcs do
            local a1, a2 = pts[i], pts[i % ARC + 1]
            local t = (i - 1) / ARC
            local pulse = 0
            for k = 0, 2 do                                      -- trois décharges qui tournent
                local d = (t - (now * 0.45 + k / 3)) % 1
                if d > 0.5 then d = 1 - d end
                pulse = math.max(pulse, 1 - d * 9)
            end
            local arc = fx.arcs[i]
            for n, line in ipairs({ arc[1], arc[2] }) do
                line:SetStartPoint("TOPLEFT", fx, a1[1], a1[2])
                line:SetEndPoint("TOPLEFT", fx, a2[1], a2[2])
                if n == 1 then
                    line:SetColorTexture(0.25, 0.55, 1, 0.22 + 0.45 * pulse)
                    line:SetThickness(5 + 5 * pulse)
                else
                    line:SetColorTexture(0.75 + 0.25 * pulse, 0.9, 1, 0.45 + 0.55 * pulse)
                    line:SetThickness(1 + 1.2 * pulse)
                end
            end
        end
        for i, t in ipairs(fx.sparks) do                         -- étincelles au passage des décharges
            if i <= 9 then
                local k = (i - 1) % 3
                local x, y = Around(now * 0.45 + k / 3 + (rnd() - 0.5) * 0.04, w, h)
                local size = 10 + rnd() * 20
                t:SetSize(size, size)
                t:SetVertexColor(0.7, 0.85, 1, 0.5 + 0.5 * rnd())
                t:ClearAllPoints()
                t:SetPoint("CENTER", fx, "TOPLEFT", x + (rnd() - 0.5) * 8, y + (rnd() - 0.5) * 8)
                t:Show()
            end
        end
    end

    local function Animate(fx, el)
        fx.time, fx.acc = (fx.time or 0) + el, (fx.acc or 0) + el
        if fx.acc < 0.04 then return end
        fx.acc = 0
        local w, h = fx:GetWidth() or 0, fx:GetHeight() or 0
        if Style(fx) == 2 then Fire(fx, w, h, fx.time) else Electric(fx, w, h, fx.time) end
    end

    -- ce que chaque style montre
    local function Dress(fx)
        local style = Style(fx)
        for _, g in ipairs(fx.glow) do g:SetShown(style == 2) end
        for _, arc in ipairs(fx.arcs) do arc[1]:SetShown(style == 3) arc[2]:SetShown(style == 3) end
        for i, t in ipairs(fx.sparks) do
            t:SetTexture((style == 2 and i % 8 ~= 0) and GLOW or STAR)
            t:SetShown(style == 2 or (style == 3 and i <= 9))
        end
        fx:SetShown(style ~= 1)
    end

    -- anchor : ce que les bords entourent si ce n'est pas le cadre lui-même (le fond de l'horloge descend
    -- plus bas qu'elle) ; inset : retrait depuis son bord
    local all = {}
    AddEdge = function(frame, anchor, inset, def)
        inset = inset or 5
        local fx = CreateFrame("Frame", nil, frame)
        fx.def = def or 1
        fx.k = frame == CQ.clock and 0.6 or 1
        fx:Hide()                                    -- rien ne tourne tant qu'un style n'est pas posé
        fx:SetPoint("TOPLEFT", anchor or frame, "TOPLEFT", inset, -inset)
        fx:SetPoint("BOTTOMRIGHT", anchor or frame, "BOTTOMRIGHT", -inset, inset)
        fx:SetFrameLevel((frame:GetFrameLevel() or 1) + 8)
        fx.sparks, fx.glow, fx.arcs, fx.pts = {}, {}, {}, {}
        for i = 1, N do
            local t = fx:CreateTexture(nil, "OVERLAY")
            t:SetBlendMode("ADD")
            fx.sparks[i] = t
        end
        -- la lueur : une bande par côté, vive sur le bord et qui s'éteint vers l'extérieur
        local hot, cold = CreateColor and CreateColor(1, 0.45, 0.05, 0.75), CreateColor and CreateColor(1, 0.1, 0, 0)
        for _, side in ipairs({ { "BOTTOMLEFT", "TOPLEFT", "BOTTOMRIGHT", "TOPRIGHT", "VERTICAL", false },
                                { "TOPLEFT", "BOTTOMLEFT", "TOPRIGHT", "BOTTOMRIGHT", "VERTICAL", true },
                                { "TOPRIGHT", "TOPLEFT", "BOTTOMRIGHT", "BOTTOMLEFT", "HORIZONTAL", true },
                                { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT", "HORIZONTAL", false } }) do
            local g = fx:CreateTexture(nil, "ARTWORK")
            g:SetPoint(side[1], fx, side[2])
            g:SetPoint(side[3], fx, side[4])
            if side[5] == "VERTICAL" then g:SetHeight(4) else g:SetWidth(4) end
            g:SetColorTexture(1, 1, 1, 1)
            g:SetBlendMode("ADD")
            if g.SetGradient and hot then
                pcall(g.SetGradient, g, side[5], side[6] and cold or hot, side[6] and hot or cold)
            else
                g:SetColorTexture(1, 0.45, 0.05, 0.3)
            end
            fx.glow[#fx.glow + 1] = g
        end
        if fx.CreateLine then
            for i = 1, ARC do
                local halo, core = fx:CreateLine(nil, "OVERLAY", nil, 1), fx:CreateLine(nil, "OVERLAY", nil, 2)
                if not (halo and core) then break end
                halo:SetBlendMode("ADD")
                core:SetBlendMode("ADD")
                fx.arcs[i] = { halo, core }
            end
        end
        local btn = CreateFrame("Button", nil, frame)
        btn:SetSize(20, 20)
        btn:SetPoint("TOPLEFT", frame, "TOPRIGHT", 1, -52)
        btn:SetFrameLevel((frame:GetFrameLevel() or 1) + 12)           -- au-dessus des flammes
        if frame.cqBackBtn then frame.cqBackBtn:SetFrameLevel((frame:GetFrameLevel() or 1) + 12) end
        btn.icon = btn:CreateTexture(nil, "ARTWORK")
        btn.icon:SetAllPoints()
        local function Show()
            local st = STYLES[Style(fx)]
            btn.icon:SetTexture("Interface\\Icons\\" .. (st[3] or "Spell_Frost_Stun"))
            Dress(fx)
        end
        local function Hint(self)
            local st = STYLES[Style(fx)]
            CQ.Tip(self, string.format(T("Bords : %s", "Edges: %s"), T(st[1], st[2])), 1, 0.82, 0)
            GameTooltip:AddLine(T("Clic : changer l'animation.", "Click: change the animation."), 1, 1, 1)
            GameTooltip:Show()
        end
        btn:SetScript("OnClick", function(self)
            safe("nouveautés", function()
                DB.newsEdge = Style(fx) % #STYLES + 1
                for _, apply in ipairs(all) do apply() end
                Hint(self)
            end)
        end)
        btn:SetScript("OnEnter", function(self) safe("nouveautés", Hint, self) end)
        btn:SetScript("OnLeave", CQ.TipHide)
        fx:SetScript("OnUpdate", function(self, el) safe("nouveautés", Animate, self, el) end)
        all[#all + 1] = Show
        frame:HookScript("OnShow", Show)
        CQ.UseDB(function() Show() end)              -- un cadre déjà affiché (l'horloge) n'a pas de OnShow
        frame.fx, frame.fxBtn = fx, btn
    end
end

CQ.AddEdge = AddEdge                    -- la fenêtre des réglages a les mêmes bords (Options.lua)

-- l'horloge : mêmes bords ; son bouton, à gauche à l'intérieur, seulement au survol
if CQ.clock then
    local clock = CQ.clock
    AddEdge(clock, clock.bg, 1)
    local btn = clock.fxBtn
    btn:ClearAllPoints()
    btn:SetSize(14, 14)
    btn:SetPoint("TOPLEFT", clock, "TOPLEFT", 4, -48)
    btn:Hide()
    clock:HookScript("OnUpdate", function()
        local over = (clock.bg.IsMouseOver and clock.bg:IsMouseOver()) and true or false
        if over ~= btn:IsShown() then btn:SetShown(over) end
    end)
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
    AddEdge(win, nil, 5, 2)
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

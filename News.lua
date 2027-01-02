-- ChillQuest - « Premiers pas » et « Nouveautés » (demandé le 30/12) : une fenêtre au lancement du jeu, avec
-- une case « Ne plus afficher ». Elle revient une fois à chaque nouvelle version (NEWS_VERSION).
local ADDON, CQ = ...
local C_Timer = CQ.Timer
local T, safe, On = CQ.T, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local NEWS_VERSION = "1.19.0"      -- à changer avec les textes ci-dessous à chaque version

-- { page des réglages ouverte au clic (nil : aucune), icône, texte }
local PAGES = {
    news = {
        { "conso", "INV_Misc_Coin_02", function() return T("|cff66ccffEnchères|r : on te dit quand quelqu'un vend moins cher.",
            "|cff66ccffAuctions|r: told when someone sells cheaper.") end },
        { "bags", "INV_Misc_Coin_01", function() return T("|cff66ccffOr|r : survole ton or, en bas des sacs, pour tous tes personnages.",
            "|cff66ccffGold|r: hover your gold under the bags for all characters.") end },
        { "dungeons", "INV_Box_01", function() return T("|cff66ccffDonjon|r : le butin dans le bilan de sortie.",
            "|cff66ccffDungeon|r: your loot in the end summary.") end },
        { nil, "INV_Misc_Spyglass_01", function() return T("|cff66ccffFenêtres|r : un curseur à droite règle leur visibilité.",
            "|cff66ccffWindows|r: a slider on the right sets their visibility.") end },
        { "general", "INV_Misc_Book_09", function() return T("|cff66ccffAstuce du jour|r : une fonction à découvrir à la connexion.",
            "|cff66ccffTip of the day|r: discover a feature at login.") end },
        { "arrows", "Ability_Hunter_Pathfinding", function() return T("|cff66ccffBoussole|r : clignote à l'approche, son ancre la déplace.",
            "|cff66ccffCompass|r: blinks as you get close, drag its anchor.") end },
        { nil, "Ability_Mount_Gryphon_01", function() return T("|cff66ccffVols|r : la durée dès le premier vol.",
            "|cff66ccffFlights|r: the time from the very first flight.") end },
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
    -- chaque fenêtre a son choix (31/12) ; sans choix propre, l'ancien réglage commun puis celui d'origine
    local function Style(fx) return DB and ((DB.edges and DB.edges[fx.key]) or DB.newsEdge) or fx.def end
    -- un point du tour du cadre : t de 0 à 1, depuis le coin haut gauche, et la direction vers l'extérieur
    local function Around(t, w, h)
        local r = math.min(9, w / 2, h / 2)
        local top, side, turn = w - 2 * r, h - 2 * r, math.pi * r / 2
        local d = (t % 1) * (2 * top + 2 * side + 4 * turn)
        local function Corner(cx, cy, from)
            local a = from - d / r
            return cx + r * math.cos(a), cy + r * math.sin(a), math.cos(a), math.sin(a)
        end
        if d < top then return r + d, 0, 0, 1 end
        d = d - top
        if d < turn then return Corner(w - r, -r, math.pi / 2) end
        d = d - turn
        if d < side then return w, -r - d, 1, 0 end
        d = d - side
        if d < turn then return Corner(w - r, r - h, 0) end
        d = d - turn
        if d < top then return w - r - d, -h, 0, -1 end
        d = d - top
        if d < turn then return Corner(r, r - h, -math.pi / 2) end
        d = d - turn
        if d < side then return 0, r - h + d, -1, 0 end
        d = d - side
        return Corner(r, -r, -math.pi)
    end
    local rnd = math.random
    local GLOW = "Interface\\GLUES\\MODELS\\UI_Draenei\\GenericGlow64"      -- halo rond et doux
    local STAR = "Interface\\Cooldown\\star4"
    local ARC = 96                                  -- points du tour pour l'éclair

    -- braises : des flammes qui lèchent le cadre, quelques escarbilles
    local function Fire(fx, w, h, now)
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
        fx.def, fx.key = def or 1, frame:GetName()
        fx.k = (frame == CQ.clock or frame.cqSmall) and 0.6 or 1
        fx:Hide()                                    -- rien ne tourne tant qu'un style n'est pas posé
        fx:SetPoint("TOPLEFT", anchor or frame, "TOPLEFT", inset, -inset)
        fx:SetPoint("BOTTOMRIGHT", anchor or frame, "BOTTOMRIGHT", -inset, inset)
        fx:SetFrameLevel((frame:GetFrameLevel() or 1) + 8)
        fx.sparks, fx.arcs, fx.pts = {}, {}, {}
        for i = 1, N do
            local t = fx:CreateTexture(nil, "OVERLAY")
            t:SetBlendMode("ADD")
            fx.sparks[i] = t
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
        btn:SetSize(18, 18)
        if frame.cqBackBtn then
            btn:SetPoint("RIGHT", frame.cqBackBtn, "LEFT", -4, 0)         -- à côté de celui du fond
        else
            btn:SetPoint("TOPLEFT", frame, "TOPRIGHT", 1, -52)
        end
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
                DB.edges = DB.edges or {}
                DB.edges[fx.key] = Style(fx) % #STYLES + 1          -- cette fenêtre seulement
                Show()
                Hint(self)
            end)
        end)
        btn:SetScript("OnEnter", function(self) safe("nouveautés", Hint, self) end)
        btn:SetScript("OnLeave", CQ.TipHide)
        fx:SetScript("OnUpdate", function(self, el) safe("nouveautés", Animate, self, el) end)
        all[#all + 1] = Show
        CQ.ApplyEdges = function() for _, apply in ipairs(all) do apply() end end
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
    btn:SetPoint("TOPRIGHT", clock, "TOPRIGHT", -46, -5)   -- près des icônes du haut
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
    win.under = solid                                     -- retiré quand un fond est choisi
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

------------------------------------------------------------------ astuce du jour (02/01)
-- une petite carte, une fois par jour à la connexion : une fonction à la fois, avec un bouton vers son réglage.
-- Même forme que les lignes ci-dessus : { page des réglages (nil : aucune), icône, texte }
local TIPS = {
    { "general", "INV_Misc_Spyglass_02", function() return T("Dans les réglages, la recherche en haut à gauche trouve tout.",
        "In the settings, the search box at the top left finds everything.") end },
    { "all", "INV_Misc_Spyglass_03", function() return T("L'onglet « Tout d'un coup d'œil » allume ou éteint chaque fonction.",
        "The « At a glance » tab turns each feature on or off.") end },
    { "chat", "INV_Letter_01", function() return T("Dans le tchat, la flèche haut rappelle tes derniers messages.",
        "In chat, the up arrow recalls your last messages.") end },
    { "bags", "INV_Misc_Coin_01", function() return T("Dans les sacs, la pièce d'or sert à marquer ce qu'il faut vendre.",
        "In the bags, the gold coin lets you mark what to sell.") end },
    { "bags", "INV_Misc_Bag_08", function() return T("Clique sur le titre d'une catégorie des sacs pour la replier.",
        "Click a bag category title to collapse it.") end },
    { nil, "INV_Misc_Spyglass_01", function() return T("Survole une fenêtre : le curseur à droite règle sa visibilité.",
        "Hover a window: the slider on the right sets its visibility.") end },
    { nil, "INV_Fabric_Linen_01", function() return T("La petite pièce de tissu, près d'une fenêtre, change son fond.",
        "The small piece of cloth next to a window changes its background.") end },
    { nil, "Ability_Rogue_Sprint", function() return T("Déplacer un cadre : glisse la petite ancre au coin.",
        "Move a frame: drag the small corner anchor.") end },
    { "plus", "INV_Potion_54", function() return T("En quittant une ville, on te rappelle s'il manque une potion ou un bandage.",
        "Leaving a town, you are reminded if a potion or a bandage is missing.") end },
    { "plus", "INV_Misc_QuestionMark", function() return T("L'infobulle d'un composant indique où te le procurer.",
        "A reagent's tooltip tells you where to get it.") end },
}
local card
local function BuildCard()
    card = CreateFrame("Frame", "ChillQuestTip", UIParent)
    card:SetSize(380, 104)
    card:SetPoint("TOP", UIParent, "TOP", 0, -260)
    card:SetFrameStrata("HIGH")
    card:EnableMouse(true)
    card:Hide()
    card.bg = card:CreateTexture(nil, "BACKGROUND")
    card.bg:SetAllPoints()
    card.bg:SetColorTexture(0.05, 0.05, 0.07, 0.95)
    if CQ.Dress then CQ.Dress(card.bg, 0.96) end
    card.head = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    card.head:SetPoint("TOPLEFT", 12, -10)
    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(30, 30)
    card.icon:SetPoint("TOPLEFT", 12, -32)
    card.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    card.text = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    card.text:SetPoint("TOPLEFT", 52, -32)
    card.text:SetWidth(314)
    card.text:SetJustifyH("LEFT")
    local ok, x = pcall(CreateFrame, "Button", nil, card, "UIPanelCloseButton")
    if ok and x then
        x:SetPoint("TOPRIGHT", 0, 0)
        x:SetScript("OnClick", function() card:Hide() end)
    end
    card.open = CQ.MakeButton(card, "Voir le réglage", "Show the setting", 120, 0.2, 0.4, 0.22)
    card.open:SetPoint("BOTTOMRIGHT", -10, 10)
    card.open:SetScript("OnClick", function()
        card:Hide()
        if card.page and CQ.OpenOptions then safe("astuce", CQ.OpenOptions, card.page) end
    end)
    card.stop = CQ.MakeButton(card, "Plus d'astuces", "No more tips", 110, 0.27, 0.27, 0.3)
    card.stop:SetPoint("BOTTOMLEFT", 10, 10)
    card.stop:SetScript("OnClick", function() DB.tips = false card:Hide() end)
end

-- se referme toute seule au bout de 40 s, sauf si la souris est dessus
local shown = 0
local function Fold(mine)
    C_Timer.After(40, function()
        if mine ~= shown or not card:IsShown() then return end
        if card.IsMouseOver and card:IsMouseOver() then Fold(mine) else card:Hide() end
    end)
end

local function ShowTip()
    if not DB then return end
    if not card then BuildCard() end
    DB.tipAt = (DB.tipAt or 0) % #TIPS + 1
    local tip = TIPS[DB.tipAt]
    card.page = tip[1]
    card.head:SetText(T("Astuce du jour", "Tip of the day"))
    card.icon:SetTexture("Interface\\Icons\\" .. tip[2])
    card.text:SetText(tip[3]())
    card.open:SetShown(tip[1] ~= nil)
    card:Show()
    shown = shown + 1
    Fold(shown)
end
CQ.ShowTip = function() safe("astuce", ShowTip) end
On("PLAYER_REGEN_DISABLED", function() if card then card:Hide() end end)

On("PLAYER_ENTERING_WORLD", function(isLogin)
    if isLogin ~= true then return end
    C_Timer.After(9, function()                 -- après la fenêtre des nouveautés, et jamais en même temps
        safe("astuce", function()
            if not DB or DB.tips == false or (InCombatLockdown and InCombatLockdown()) then return end
            if (win and win:IsShown()) or (ChillQuestWelcome and ChillQuestWelcome:IsShown()) then return end
            local today = date and date("%Y-%m-%d")
            if today and DB.tipDay == today then return end
            DB.tipDay = today
            ShowTip()
        end)
    end)
end)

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

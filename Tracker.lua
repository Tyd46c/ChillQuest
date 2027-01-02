-- ChillQuest - suivi des quêtes (comme EnhancedQuestTracker) : les quêtes du journal regroupées par zone, la
-- zone où tu es en premier, triées par niveau, en couleur selon la difficulté, avec leurs objectifs.
--   * une quête qui a un objet à utiliser a son bouton à gauche (un clic utilise l'objet) ;
--   * clic sur une quête : le journal s'ouvre dessus ; clic droit : la flèche de ChillQuest vers elle
--     (si Questie connaît l'endroit) ; Maj + clic : la cacher du suivi (elle revient au /reload) ;
--   * le suivi du jeu peut être caché ; Alt + glisser pour déplacer celui de ChillQuest ;
--   * en combat le jeu interdit de bouger les boutons d'objet : la liste se met à jour à la fin du combat.
-- Idée d'EnhancedQuestTracker (Sam Taylor), écrite pour ChillQuest : rien n'y est recopié (pas d'annonce
-- dans le groupe : ChillQuest n'envoie jamais de message).
-- Si EnhancedQuestTracker est chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, safe = CQ.T, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local WIDTH, LINE = 260, 15
local hiddenNow = {}

local function Deferred() return CQ.AddOnLoaded("EnhancedQuestTracker") end
local function Active() return DB ~= nil and DB.tracker.on and not Deferred() end
local function Busy() return InCombatLockdown and InCombatLockdown() end

------------------------------------------------------------------ lecture du journal
-- Filtres (demandés le 24/12, bouton en haut du suivi) : seulement cette zone, cacher les quêtes grises,
-- cacher les quêtes à rendre ou ne garder qu'elles, cacher les objectifs ; et chaque zone se replie d'un clic.
local function Gray(level)
    local c = GetQuestDifficultyColor and GetQuestDifficultyColor(level)
    return type(c) == "table" and c.r and math.abs(c.r - c.g) < 0.02 and math.abs(c.g - c.b) < 0.02 or false
end

-- quête de donjon ou de raid : son étiquette (jeu) ou sa zone dans la liste des donjons (Questie)
local INSTANCE_TAG = { [81] = true, [62] = true, [88] = true, [89] = true, [85] = true }
local instCache, dungeonNames = {}, nil
local function IsInstanceQuest(e)
    local v = instCache[e.id]
    if v ~= nil then return v end
    v = false
    if C_QuestLog.GetQuestTagInfo then
        local ok, info = pcall(C_QuestLog.GetQuestTagInfo, e.id)
        if ok and type(info) == "table" and INSTANCE_TAG[info.tagID] then v = true end
    end
    if not v then
        if dungeonNames == nil then
            dungeonNames = {}
            local ok, list = pcall(function() return CQ.DungeonList and CQ.DungeonList() end)
            for _, d in ipairs(ok and type(list) == "table" and list or {}) do if d.name then dungeonNames[d.name] = true end end
        end
        v = dungeonNames[e.zone or ""] == true
        if next(dungeonNames) == nil then dungeonNames = nil return v end      -- Questie pas encore prêt : redemander
    end
    instCache[e.id] = v
    return v
end
-- distance à la quête (en mètres), d'après le jeu ; nil : inconnue
local function QuestDist(id)
    if not C_QuestLog.GetDistanceSqToQuest then return nil end
    local ok, d = pcall(C_QuestLog.GetDistanceSqToQuest, id)
    if ok and type(d) == "number" and d >= 0 then return math.sqrt(d) end
end

-- étiquette courte, comme les sites de quêtes : + élite / groupe, D donjon, R raid, P JcJ (texte complet dans l'infobulle)
local TAGS = { [1] = { "+", "Groupe", "Group" }, [81] = { "D", "Donjon", "Dungeon" }, [62] = { "R", "Raid", "Raid" },
               [88] = { "R", "Raid", "Raid" }, [89] = { "R", "Raid", "Raid" }, [41] = { "P", "JcJ", "PvP" } }
local function TagOf(e)
    if C_QuestLog.GetQuestTagInfo then
        local ok, info = pcall(C_QuestLog.GetQuestTagInfo, e.id)
        if ok and type(info) == "table" then
            local t = TAGS[info.tagID]
            if t then return t[1], T(t[2], t[3]) .. ((e.group or 0) > 1 and (" " .. e.group) or "") end
            if info.isElite then return "+", T("Élite", "Elite") end
        end
    end
    if (e.group or 0) > 1 then return "+", T("Groupe", "Group") .. " " .. e.group end
end
local function XpOf(id)
    if not GetQuestLogRewardXP then return nil end
    local ok, xp = pcall(GetQuestLogRewardXP, id)
    if ok and type(xp) == "number" and xp > 0 then return xp end
end
-- minuteur d'une quête chronométrée : l'heure de fin (GetTime), ou nil
local function EndsAt(id)
    if not C_QuestLog.GetTimeAllowed then return nil end
    local ok, total, elapsed = pcall(C_QuestLog.GetTimeAllowed, id)
    if ok and type(total) == "number" and total > 0 and type(elapsed) == "number" then return GetTime() + total - elapsed end
end
-- direction de la quête (N, NE, E...) d'après sa position sur ta carte, si le jeu la donne
local DIRS = { { "E", "E" }, { "NE", "NE" }, { "N", "N" }, { "NO", "NW" }, { "O", "W" }, { "SO", "SW" }, { "S", "S" }, { "SE", "SE" } }
local spots, spotsMap = {}, nil
local function ReadSpots()
    for k in pairs(spots) do spots[k] = nil end
    local m, px, py = CQ.PlayerPos and CQ.PlayerPos()
    spotsMap = m
    if not (m and px and C_QuestLog.GetQuestsOnMap) then return end
    local ok, list = pcall(C_QuestLog.GetQuestsOnMap, m)
    if not (ok and type(list) == "table") then return end
    local w, h = 1.5, 1
    if C_Map and C_Map.GetMapWorldSize then
        local okS, ww, hh = pcall(C_Map.GetMapWorldSize, m)
        if okS and type(ww) == "number" and ww > 0 and type(hh) == "number" and hh > 0 then w, h = ww, hh end
    end
    for _, q in ipairs(list) do
        if q.questID and q.x and q.y then
            local a = math.atan2(-(q.y - py) * h, (q.x - px) * w)          -- 0 = est, vers le nord = +
            spots[q.questID] = DIRS[(math.floor((a / (2 * math.pi)) * 8 + 0.5) % 8) + 1]
        end
    end
end
local pinLabel = function() return "|TInterface\\Buttons\\UI-CheckBox-Check:12:12:0:0:32:32:0:32:0:32:255:210:0|t" .. T("Épinglées", "Pinned") end
local searchText                    -- la recherche en cours (en minuscules), nil : aucune

local function Gather()
    local tr = DB.tracker
    tr.pinned = tr.pinned or {}
    ReadSpots()
    local zones, order, total, filtered = {}, {}, 0, 0
    for _, e in ipairs(CQ.questLog or {}) do               -- lu par Quests.lua : le journal n'est pas relu ici
        if not hiddenNow[e.id] then
            total = total + 1
            local lvl, ready = e.level or 0, e.ready and true or false
            local skip = (tr.hideGray and not ready and Gray(lvl)) or (tr.hideReady and ready) or (tr.onlyReady and not ready)
                or (searchText and not tostring(e.title or ""):lower():find(searchText, 1, true))
                or (tr.hideInstance and IsInstanceQuest(e))
            if skip then
                filtered = filtered + 1
            else
                local zone = tr.pinned[e.id] and pinLabel() or (e.zone or "?")
                if not zones[zone] then zones[zone] = {} order[#order + 1] = zone end
                local item
                if GetQuestLogSpecialItemInfo and e.index then
                    local okI, link, icon = pcall(GetQuestLogSpecialItemInfo, e.index)
                    if okI and link then item = { link = link, icon = icon } end
                end
                table.insert(zones[zone], { id = e.id, title = e.title, level = lvl, index = e.index, item = item, done = ready,
                    dist = QuestDist(e.id), dir = spots[e.id], xp = XpOf(e.id), ends = EndsAt(e.id), pinned = tr.pinned[e.id],
                    tag = nil, tagName = nil })
                local q = zones[zone][#zones[zone]]
                q.tag, q.tagName = TagOf(e)
            end
        end
    end
    local here = GetRealZoneText and GetRealZoneText()
    -- tri (demandé le 24/12) : par niveau (du plus bas au plus haut) ou par distance (du plus près au plus loin) ;
    -- par distance, les zones aussi vont de la plus proche à la plus lointaine
    local byDist = tr.sort == "distance"
    local FAR = 1e9
    for _, z in ipairs(order) do
        table.sort(zones[z], function(a, b)
            if byDist and (a.dist or FAR) ~= (b.dist or FAR) then return (a.dist or FAR) < (b.dist or FAR) end
            if a.level ~= b.level then return a.level < b.level end
            return (a.title or "") < (b.title or "")
        end)
    end
    local near = {}
    for _, z in ipairs(order) do near[z] = zones[z][1] and zones[z][1].dist or FAR end
    local pinned = pinLabel()
    table.sort(order, function(a, b)
        if (a == pinned) ~= (b == pinned) then return a == pinned end       -- les épinglées tout en haut
        if (a == here) ~= (b == here) then return a == here end
        if byDist and near[a] ~= near[b] then return near[a] < near[b] end
        return a < b
    end)
    -- seulement les quêtes de la zone où tu es (les autres sont comptées, pas montrées)
    local elsewhere = 0
    if tr.zoneOnly and here then
        local kept = {}
        for _, z in ipairs(order) do
            if z == here or z == pinned then kept[#kept + 1] = z else elsewhere = elsewhere + #zones[z] end
        end
        order = kept
    end
    return zones, order, elsewhere, here, total, filtered
end

------------------------------------------------------------------ le cadre
-- allure (24/12) : fond sombre dégradé avec le liseré des infobulles, titre doré « Quêtes » et bouton de filtres,
-- titres de zone dorés (repliables, avec leur nombre et un trait fin), coche verte pour les quêtes à rendre,
-- compteurs d'objectifs en couleur (rouge : rien fait, jaune : en cours, vert : fini).
local TOP = 24                                -- hauteur de la barre de titre
local frame = CreateFrame("Frame", "ChillQuestTracker", UIParent)
frame:SetSize(WIDTH, 20)
frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -80, -260)
frame:Hide()
if CQ.Movable then CQ.Movable(frame, "tracker", true) end
local trackerBg = CreateFrame("Frame", nil, frame)            -- le fond, un peu plus grand que la liste
trackerBg:SetPoint("TOPLEFT", -6, 6)
trackerBg:SetPoint("BOTTOMRIGHT", 6, -4)
trackerBg:SetFrameLevel(math.max(0, (frame:GetFrameLevel() or 1) - 1))
if CQ.Shade then CQ.Shade(trackerBg, 0.05, 0.05, 0.08) else
    local bg = trackerBg:CreateTexture(nil, "BACKGROUND") bg:SetAllPoints() bg:SetColorTexture(0, 0, 0, 0.45)
end
if trackerBg.cqShade then trackerBg.cqShade:SetAlpha(0.7) end
if CQ.WinFade then CQ.WinFade(frame, trackerBg) end           -- curseur de visibilité (ChillQuest.lua)
if CQ.Edge then CQ.Edge(trackerBg, 0.55, 0.5, 0.42, 0.8, 12, 0) end

local head = frame:CreateFontString(nil, "OVERLAY")
head:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
head:SetPoint("TOPLEFT", 22, -4)
head:SetTextColor(1, 0.82, 0)
head:SetWidth(WIDTH - 68)                     -- jamais sous les boutons de recherche et de filtres (vu le 27/12)
head:SetJustifyH("LEFT")
head:SetWordWrap(false)
-- tout le cadre se replie (demandé le 27/12) : il ne reste que la ligne du titre ; retenu
local foldBtn = CreateFrame("Button", "ChillQuestTrackerFoldButton", frame)
foldBtn:SetSize(16, 16)
foldBtn:SetPoint("TOPLEFT", 2, -3)
foldBtn.sign = foldBtn:CreateTexture(nil, "ARTWORK")
foldBtn.sign:SetAllPoints()
foldBtn:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD")
foldBtn:SetScript("OnClick", function()
    DB.tracker.folded = not DB.tracker.folded or nil
    CQ.TipHide()
    CQ.UpdateTracker()
end)
foldBtn:SetScript("OnEnter", function(self)
    CQ.Tip(self, DB.tracker.folded and T("Déplier le suivi", "Expand the tracker")
        or T("Replier le suivi", "Collapse the tracker"), 1, 0.82, 0)
    GameTooltip:Show()
end)
foldBtn:SetScript("OnLeave", CQ.TipHide)
-- journal presque plein : un bouton sous le titre du suivi ouvre « Faire de la place » (dedans, et non
-- au-dessus : il recouvrait la minicarte, vu le 27/12)
local roomBtn = CQ.MakeButton(frame, nil, nil, WIDTH - 12, 0.6, 0.25, 0.15)
roomBtn:SetHeight(20)
roomBtn:SetScript("OnClick", function() if CQ.MakeRoom then safe("place", CQ.MakeRoom) end end)
roomBtn:Hide()
CQ.TrackerRoomButton = roomBtn
local function ShowRoom(total)
    local ok, v = pcall(function() return C_QuestLog.GetMaxNumQuestsCanAccept() end)
    local max = (ok and type(v) == "number" and v > 0) and v or 40
    roomBtn:SetShown(total >= max - 2)
    roomBtn.txt:SetText(string.format(T("Journal %d/%d : faire de la place", "Log %d/%d: make room"), total, max))
end
local headLine = frame:CreateTexture(nil, "ARTWORK")
headLine:SetPoint("TOPLEFT", 0, -TOP + 3)
headLine:SetPoint("TOPRIGHT", 0, -TOP + 3)
headLine:SetHeight(1)
headLine:SetColorTexture(1, 0.82, 0, 0.35)

-- format d'écran (27/12) : la taille du suivi selon la forme de l'écran ; il reste au bord droit (le ramener
-- vers le centre le mettait en plein champ de vision, vu le 27/12). « Non » remet l'ancienne taille et place
-- { nom, taille }
local FORMATS = { { "4:3", 0.85 }, { "16:10", 0.95 }, { "16:9", 1 }, { "21:9", 1.15 }, { "32:9", 1.35 } }

-- « auto » : d'après la taille réelle de l'écran (5:4 compte comme 4:3)
local function Detect()
    local w, h
    if GetPhysicalScreenSize then w, h = GetPhysicalScreenSize() end
    if not (w and h and h > 0) then w, h = UIParent:GetWidth(), UIParent:GetHeight() end
    local r = (w and h and h > 0) and w / h or 16 / 9
    return r < 1.45 and 1 or r < 1.7 and 2 or r < 2 and 3 or r < 2.8 and 4 or 5
end
-- 0 : non ; 1 : auto ; 2 à 6 : un format choisi
local function Preset(n)
    if n == 1 then return FORMATS[Detect()] end
    return FORMATS[(n or 0) - 1]
end
CQ.ScreenFormatName = function(n)
    if n == 1 then return "Auto" end
    return FORMATS[(n or 0) - 1] and FORMATS[n - 1][1] or T("Non", "Off")
end
CQ.ScreenFormat = function(n)
    if InCombatLockdown() then
        CQ.Print("|cffff5555" .. T("Pas en combat : réessaie après.", "Not in combat: try again afterwards.") .. "|r")
        return
    end
    n = math.floor(n or 0) % (#FORMATS + 2)
    local tr = DB.tracker
    DB.pos = DB.pos or {}
    local was = tr.screen or 0
    if n ~= 0 and was == 0 then tr.before = DB.pos.tracker or false end
    tr.screen, tr.screenV = n, 2
    tr.scale = nil                                      -- le format choisi reprend la main sur la taille tirée
    local p = Preset(n)
    local scale = p and p[2] or 1
    local pos = tr.before or { point = "TOPRIGHT", x = -80, y = -260 }
    if p then
        pos = { point = "TOPRIGHT", x = -math.floor(80 / scale), y = math.floor(-260 / scale) }
        DB.pos.tracker = pos
    elseif was ~= 0 then
        DB.pos.tracker = tr.before or nil
        tr.before = nil
    end
    frame:SetScale(scale)
    frame:ClearAllPoints()
    frame:SetPoint(pos.point, UIParent, pos.point, pos.x, pos.y)
    if p and C_Timer and C_Timer.After then C_Timer.After(0.2, CQ.TrackerClearBars) end
end
CQ.On("PLAYER_LOGIN", function()
    local p = Preset(DB.tracker.screen)
    if not p then return end
    if DB.tracker.screenV ~= 2 then CQ.ScreenFormat(DB.tracker.screen) else frame:SetScale(p[2]) end
end)

CQ.QuestTag = TagOf                      -- « + » : groupe ou élite (même règle que le suivi)
CQ.IsInstanceQuest = IsInstanceQuest       -- la fenêtre « Faire de la place » s'en sert

-- jamais sous les barres verticales de droite (vu le 27/12) : si des boutons recouvrent le suivi, il se range
-- juste à leur gauche. Regardé à la connexion et quand on choisit un format ; jamais en combat.
local BAR_BUTTONS = { "MultiBarRightButton", "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button",
    "MultiBar7Button", "ChillQuestConsButton" }

-- côtés d'un cadre, en pixels d'écran : gauche, droite, haut, bas
local function Box(f)
    local ok, l, r, t, b, k = pcall(function()
        return f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom(), f:GetEffectiveScale()
    end)
    if ok and l and r and t and b and k then return l * k, r * k, t * k, b * k end
end

local function ClearBars()
    if InCombatLockdown() or not frame:IsShown() then return end
    local _, right, top, bottom = Box(frame)
    local _, screenR, screenT = Box(UIParent)
    if not (right and screenR) then return end
    local edge
    for _, prefix in ipairs(BAR_BUTTONS) do
        for i = 1, 24 do
            local btn = _G[prefix .. i]
            if btn and btn.IsVisible and btn:IsVisible() then
                local l, _, t, b = Box(btn)
                if l and l > screenR * 0.6 and b < top and t > bottom and (not edge or l < edge) then edge = l end
            end
        end
    end
    local k = frame:GetEffectiveScale()
    if not edge or right <= edge - 8 * k then return end
    local x = math.floor((edge - screenR) / k - 10)
    local y = math.floor((top - screenT) / k)
    frame:ClearAllPoints()
    frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", x, y)
    DB.pos = DB.pos or {}
    DB.pos.tracker = { point = "TOPRIGHT", x = x, y = y }
end
CQ.TrackerClearBars = function() safe("suivi : barres", ClearBars) end
CQ.On("PLAYER_ENTERING_WORLD", function()
    if C_Timer and C_Timer.After then C_Timer.After(4, CQ.TrackerClearBars) end
end)

-- le menu des filtres
local menu = CreateFrame("Frame", "ChillQuestTrackerFilters", UIParent, "BackdropTemplate")
menu:SetFrameStrata("DIALOG")
menu:Hide()
menu:EnableMouse(true)
menu.bg = menu:CreateTexture(nil, "BACKGROUND")        -- un fond plein (vu le 24/12 : sans lui, la liste se voyait au travers)
menu.bg:SetAllPoints()
menu.bg:SetColorTexture(0.05, 0.05, 0.07, 1)
if CQ.Skin then CQ.Skin(menu, false, true) end
if menu.bg.SetVertexColor then menu.bg:SetVertexColor(1, 1, 1, 1) end
local CHECK = "|TInterface\\Buttons\\UI-CheckBox-Check:16:16:0:0|t"
local FILTERS = {
    { "zoneOnly", "Seulement cette zone", "This zone only" },
    { "hideGray", "Cacher les quêtes grises", "Hide gray quests" },
    { "hideReady", "Cacher les quêtes à rendre", "Hide quests to turn in", off = "onlyReady" },
    { "onlyReady", "Seulement les quêtes à rendre", "Only quests to turn in", off = "hideReady" },
    { "hideInstance", "Cacher les quêtes de donjon / raid", "Hide dungeon / raid quests" },
    { "hideObj", "Cacher les objectifs", "Hide objectives" },
    { "hideDist", "Cacher distances et directions", "Hide distances and directions" },
    { "hideBar", "Cacher les barres de progression", "Hide progress bars" },
}
menu.rows = {}
local function MenuPaint()
    for _, r in ipairs(menu.rows) do
        local f = r.f
        if f.sort then
            r.txt:SetText("|cffffd100" .. (DB.tracker.sort == "distance" and T("Tri : du plus près au plus loin", "Sort: nearest first")
                or T("Tri : du plus bas niveau au plus haut", "Sort: lowest level first")) .. "|r")
        elseif f.screen then
            r.txt:SetText("|cffffd100" .. T("Format d'écran : ", "Screen format: ") .. CQ.ScreenFormatName(DB.tracker.screen or 0) .. "|r")
        else
            local label = f.fold and (DB.tracker.allFolded and T("Tout déplier", "Expand all") or T("Tout replier", "Collapse all"))
                or T(f[2], f[3])
            r.txt:SetText((not f.fold and DB.tracker[f[1]]) and (CHECK .. " " .. label) or ("     " .. label))
        end
    end
end
do
    local list = { { sort = true } }
    for _, f in ipairs(FILTERS) do list[#list + 1] = f end
    list[#list + 1] = { fold = true }
    list[#list + 1] = { screen = true }
    local y = -12
    for _, f in ipairs(list) do
        local b = CreateFrame("Button", nil, menu)
        b:SetSize(216, 20)
        b:SetPoint("TOPLEFT", 12, y)
        b.txt = b:CreateFontString(nil, "OVERLAY")
        b.txt:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
        b.txt:SetPoint("LEFT", 2, 0)
        b.txt:SetTextColor(1, 1, 1)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints() hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight") hl:SetBlendMode("ADD")
        b.f = f
        b:SetScript("OnClick", function()
            local tr = DB.tracker
            if f.sort then
                tr.sort = tr.sort ~= "distance" and "distance" or "level"
            elseif f.screen then
                CQ.ScreenFormat((tr.screen or 0) + 1)
            elseif f.fold then
                tr.allFolded = not tr.allFolded
                tr.collapsed = {}
                if tr.allFolded then for _, e in ipairs(CQ.questLog or {}) do tr.collapsed[e.zone or "?"] = true end end
            else
                tr[f[1]] = not tr[f[1]]
                if tr[f[1]] and f.off then tr[f.off] = false end
            end
            MenuPaint()
            CQ.UpdateTracker()
        end)
        menu.rows[#menu.rows + 1] = { b = b, txt = b.txt, f = f }
        y = y - 21
    end
    menu:SetSize(300, -y + 12)
end

local filterBtn = CreateFrame("Button", "ChillQuestTrackerFilterButton", frame)
filterBtn:SetSize(18, 18)
filterBtn:SetPoint("TOPRIGHT", 0, -2)
filterBtn.icon = filterBtn:CreateTexture(nil, "ARTWORK")
filterBtn.icon:SetAllPoints()
filterBtn.icon:SetTexture("Interface\\Icons\\INV_Misc_Spyglass_03")
filterBtn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
if CQ.Edge then CQ.Edge(filterBtn, 0.6, 0.55, 0.45, 0.9, 8, 2) end
filterBtn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
filterBtn:SetScript("OnClick", function(self)
    if menu:IsShown() then menu:Hide() return end
    MenuPaint()
    menu:ClearAllPoints()
    menu:SetPoint("TOPRIGHT", self, "BOTTOMRIGHT", 4, -4)
    menu:Show()
end)
filterBtn:SetScript("OnEnter", function(self)
    CQ.Tip(self, T("Filtres du suivi", "Tracker filters"), 1, 0.82, 0)
    GameTooltip:AddLine(T("Clic : choisir les quêtes à montrer. Clic sur un titre de zone : la replier.",
        "Click: choose which quests to show. Click a zone title: collapse it."), 1, 1, 1, true)
    GameTooltip:Show()
end)
filterBtn:SetScript("OnLeave", CQ.TipHide)
frame:HookScript("OnHide", function() menu:Hide() end)

-- la recherche (demandée le 24/12) : la loupe à côté des filtres ouvre un champ ; Échap le vide et le ferme
local search
local function TopH() return TOP + ((search and search:IsShown()) and 22 or 0) end
local searchBtn = CreateFrame("Button", "ChillQuestTrackerSearchButton", frame)
searchBtn:SetSize(18, 18)
searchBtn:SetPoint("RIGHT", filterBtn, "LEFT", -6, 0)
searchBtn.icon = searchBtn:CreateTexture(nil, "ARTWORK")
searchBtn.icon:SetAllPoints()
searchBtn.icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01")
searchBtn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
if CQ.Edge then CQ.Edge(searchBtn, 0.6, 0.55, 0.45, 0.9, 8, 2) end
searchBtn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
do
    local ok, eb = pcall(CreateFrame, "EditBox", "ChillQuestTrackerSearch", frame, "InputBoxTemplate")
    if not (ok and eb) then eb = CreateFrame("EditBox", "ChillQuestTrackerSearch", frame) end
    search = eb
    eb:SetSize(WIDTH - 16, 18)
    eb:SetPoint("TOPLEFT", 8, -TOP + 1)
    eb:SetAutoFocus(false)
    if eb.SetFontObject and ChatFontNormal then eb:SetFontObject(ChatFontNormal) end
    eb:Hide()
    local function Apply(self)
        local s = (self:GetText() or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        searchText = s ~= "" and s or nil
        CQ.UpdateTracker()
    end
    eb:SetScript("OnTextChanged", Apply)
    eb:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() self:Hide() searchText = nil CQ.UpdateTracker() end)
    eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
end
searchBtn:SetScript("OnClick", function()
    if search:IsShown() then search:SetText("") search:ClearFocus() search:Hide() searchText = nil
    else
        DB.tracker.folded = nil
        search:Show() search:SetFocus()
    end
    CQ.UpdateTracker()
end)
searchBtn:SetScript("OnEnter", function(self)
    CQ.Tip(self, T("Chercher une quête", "Search a quest"), 1, 0.82, 0)
    GameTooltip:AddLine(T("Tape une partie du nom ; Échap pour tout revoir.", "Type part of the name; Escape to see everything again."), 1, 1, 1, true)
    GameTooltip:Show()
end)
searchBtn:SetScript("OnLeave", CQ.TipHide)

-- la case volante de l'objet de quête (demandé le 24/12, détachée du suivi le 01/01) : l'objet de la quête la
-- plus proche, et aussi les objets de quête utilisables des sacs, que le jeu n'annonce pas au suivi (vu le 01/01 :
-- « Ronce de Yeh'kinya »). Une touche se choisit dans Échap > Options > Raccourcis ; contenu changé hors combat.
local near = CreateFrame("Button", "ChillQuestNearestItem", UIParent, "SecureActionButtonTemplate")
do
    local buttons, special = {}, nil

    local function Style(b)
        b:SetSize(40, 40)
        b:RegisterForClicks("AnyUp", "AnyDown")
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        if CQ.Edge then CQ.Edge(b, 1, 0.82, 0.2, 1, 12, 3) end
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            if self.link then GameTooltip:SetHyperlink(self.link) end
            if self.quest then GameTooltip:AddLine(T("Quête la plus proche : ", "Nearest quest: ") .. self.quest, 1, 0.82, 0) end
            if self.why then GameTooltip:AddLine(self.why, 1, 0.82, 0, true) end
            GameTooltip:AddLine(T("Objet de quête : un clic l'utilise.", "Quest item: click to use it."), 0.6, 1, 0.6)
            if self == near then
                local key = GetBindingKey and GetBindingKey("CLICK ChillQuestNearestItem:LeftButton")
                GameTooltip:AddLine(key and string.format(T("Touche : %s", "Key: %s"), key)
                    or T("Une touche se choisit dans Échap > Options > Raccourcis > AddOns.", "Pick a key in Esc > Options > Keybindings > AddOns."), 0.6, 0.8, 1, true)
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:Hide()
        buttons[#buttons + 1] = b
        return b
    end

    Style(near)
    near:SetPoint("CENTER", UIParent, "CENTER", 260, -120)
    if CQ.Movable then CQ.Movable(near, "questItem", true) end

    -- « pour la région où je suis » (demandé le 01/01) : la quête est rangée dans cette zone au journal, ou
    -- le jeu lui montre un point sur la carte où tu es
    local function Here(id)
        local zone = GetRealZoneText and GetRealZoneText()
        if not zone or zone == "" then return true end
        for _, e in ipairs(CQ.questLog or {}) do
            if e.id == id and e.zone == zone then return true end
        end
        local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
        if map and C_QuestLog.GetQuestsOnMap then
            local ok, list = pcall(C_QuestLog.GetQuestsOnMap, map)
            for _, p in ipairs(ok and type(list) == "table" and list or {}) do
                if p.questID == id then return true end
            end
        end
        return false
    end

    -- un objet des sacs : celui d'une quête d'ici ? La quête est donnée par le jeu, par un objectif qui
    -- porte le nom de l'objet, ou par Questie (objet remis, exigé ou demandé). Aucune quête du journal :
    -- avec Questie on le cache (vu le 01/01 : des objets d'ailleurs restaient affichés) ; sans lui on le
    -- montre, faute de pouvoir en être sûr.
    local function ItemHere(id, questID)
        local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
        local Q
        if QuestieLoader and QuestieLoader.ImportModule then
            local ok, m = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieDB")
            if ok and type(m) == "table" then Q = m.QueryQuestSingle end
        end
        local function Asks(quest)
            local ok, source = pcall(Q, quest, "sourceItemId")
            if ok and source == id then return true end
            local ok2, needed = pcall(Q, quest, "requiredSourceItems")
            for _, n in ipairs(ok2 and type(needed) == "table" and needed or {}) do
                if n == id then return true end
            end
            local ok3, goals = pcall(Q, quest, "objectives")
            for _, n in ipairs(ok3 and type(goals) == "table" and type(goals[3]) == "table" and goals[3] or {}) do
                if type(n) == "table" and n[1] == id then return true end
            end
            return false
        end
        local found = false
        for _, e in ipairs(CQ.questLog or {}) do
            local mine = e.id == questID
            if not mine and name and C_QuestLog.GetQuestObjectives then
                for _, o in ipairs(C_QuestLog.GetQuestObjectives(e.id) or {}) do
                    if type(o.text) == "string" and CQ.Plain(o.text) and o.text:find(name, 1, true) then mine = true end
                end
            end
            if not mine and Q then mine = Asks(e.id) end
            if mine then
                if Here(e.id) then return true, e end
                found = true
            end
        end
        return not found and not Q
    end

    -- les objets de quête des sacs qu'on peut utiliser (ils ont un effet « Utiliser : »)
    local function BagItems()
        local list, seen = {}, {}
        local C = C_Container
        local spellOf = (C_Item and C_Item.GetItemSpell) or GetItemSpell
        if not (C and C.GetContainerItemInfo and C.GetContainerItemQuestInfo and spellOf) then return list end
        for bag = 0, 4 do
            for slot = 1, (C.GetContainerNumSlots(bag) or 0) do
                local info = C.GetContainerItemInfo(bag, slot)
                local id = info and info.itemID
                if id and not seen[id] then
                    seen[id] = true
                    local q = C.GetContainerItemQuestInfo(bag, slot)
                    local class = C_Item and C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(id))
                    local ok, spell = pcall(spellOf, id)
                    if ok and spell and ((q and q.isQuestItem) or class == 12) then
                        local here, quest = ItemHere(id, q and q.questID)
                        if here then
                            list[#list + 1] = { use = "item:" .. id, link = info.hyperlink or ("item:" .. id), icon = info.iconFileID,
                                why = quest and (T("Quête : ", "Quest: ") .. quest.title .. " (" .. quest.zone .. ")") }
                        end
                    end
                end
            end
        end
        return list
    end

    local function Fill()
        if not DB or (InCombatLockdown and InCombatLockdown()) then return end
        local list = {}
        if DB.tracker.nearItem ~= false then
            if special then list[1] = special end
            for _, e in ipairs(BagItems()) do
                local id = e.use:match("%d+")
                if not (special and tostring(special.link):match("item:" .. id .. "%f[%D]")) and #list < 4 then list[#list + 1] = e end
            end
        end
        for i = 1, math.max(#list, #buttons) do
            local b, e = buttons[i], list[i]
            if not b and e then
                b = Style(CreateFrame("Button", "ChillQuestQuestItem" .. i, UIParent, "SecureActionButtonTemplate"))
                b:SetPoint("LEFT", buttons[i - 1], "RIGHT", 6, 0)
            end
            if e then
                b.link, b.quest, b.why = e.link, e.quest, e.why
                b.icon:SetTexture(e.icon)
                b:SetAttribute("type", "item")
                b:SetAttribute("item", e.use)
                b:Show()
            elseif b then
                b:Hide()
            end
        end
    end

    CQ.TrackerNearestItem = function(zones, order)
        local best
        for _, z in ipairs(order) do
            for _, q in ipairs(zones[z]) do
                if q.item and not q.done and Here(q.id)
                    and (not best or (q.dist or 1e9) < (best.dist or 1e9)) then best = q end
            end
        end
        special = best and { use = best.item.link, link = best.item.link, icon = best.item.icon, quest = best.title } or nil
        Fill()
    end
    CQ.On("BAG_UPDATE_DELAYED", function() CQ.safe("objet de quête", Fill) end)
    CQ.On("PLAYER_REGEN_ENABLED", function() CQ.safe("objet de quête", Fill) end)
    CQ.On("PLAYER_ENTERING_WORLD", function() CQ.safe("objet de quête", Fill) end)
    CQ.On("ZONE_CHANGED_NEW_AREA", function() CQ.safe("objet de quête", Fill) end)
end
_G["BINDING_NAME_CLICK ChillQuestNearestItem:LeftButton"] = T("Objet de la quête la plus proche", "Nearest quest item")

local texts, clicks, items, heads, rights, bars = {}, {}, {}, {}, {}, {}
local timed = {}                    -- [texte de droite] = heure de fin : le minuteur avance chaque seconde

local function Right(i)
    local fs = rights[i]
    if fs then return fs end
    fs = frame:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    fs:SetJustifyH("RIGHT")
    rights[i] = fs
    return fs
end
-- barre fine sous la quête : la part des objectifs faits
local function Bar(i)
    local b = bars[i]
    if b then return b end
    b = { bg = frame:CreateTexture(nil, "ARTWORK"), fill = frame:CreateTexture(nil, "OVERLAY") }
    b.bg:SetHeight(2) b.fill:SetHeight(2)
    b.bg:SetColorTexture(1, 1, 1, 0.12)
    bars[i] = b
    return b
end
local function Clock(s)
    s = math.max(0, math.floor(s))
    return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

local function Text(i)
    local fs = texts[i]
    if fs then return fs end
    fs = frame:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.8)
    fs:SetJustifyH("LEFT")
    fs:SetWidth(WIDTH - 22)
    fs:SetWordWrap(false)
    texts[i] = fs
    return fs
end

local function Click(i)
    local b = clicks[i]
    if b then return b end
    b = CreateFrame("Button", nil, frame)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints() hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight") hl:SetBlendMode("ADD") hl:SetAlpha(0.5)
    b:SetScript("OnClick", function(self, mouse)
        local q = self.q
        if not q then return end
        if IsControlKeyDown and IsControlKeyDown() then              -- épingler / désépingler (tout en haut)
            DB.tracker.pinned = DB.tracker.pinned or {}
            DB.tracker.pinned[q.id] = not DB.tracker.pinned[q.id] or nil
            CQ.UpdateTracker()
        elseif IsShiftKeyDown() then
            hiddenNow[q.id] = true
            CQ.UpdateTracker()
        elseif mouse == "RightButton" then
            if CQ.PointToQuest then CQ.PointToQuest(q.id) end
        else
            if CQ.SelectQuest then CQ.SelectQuest(q.id) end
        end
    end)
    b:SetScript("OnEnter", function(self)
        local q = self.q
        CQ.Tip(self, q.title, 1, 0.82, 0)
        if q.tagName then GameTooltip:AddLine(q.tagName, 1, 0.5, 0.25) end
        if q.xp then GameTooltip:AddLine(string.format(T("Récompense : %d XP", "Reward: %d XP"), q.xp), 0.6, 0.8, 1) end
        if q.dist then GameTooltip:AddLine(string.format(T("À %d m", "%d m away"), math.floor(q.dist + 0.5)), 0.8, 0.8, 0.8) end
        GameTooltip:AddLine(T("Clic : la choisir (puis L pour le journal). Clic droit : la flèche. Maj + clic : cacher. Ctrl + clic : épingler.",
            "Click: select it (then L for the quest log). Right-click: the arrow. Shift + click: hide. Ctrl + click: pin."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", CQ.TipHide)
    clicks[i] = b
    return b
end

-- titre de zone : un bouton (clic = replier / déplier), son signe + ou -, et un trait fin dessous
local function Head(i)
    local h = heads[i]
    if h then return h end
    h = CreateFrame("Button", nil, frame)
    h:SetSize(WIDTH, LINE + 2)
    h.sign = h:CreateTexture(nil, "ARTWORK")
    h.sign:SetSize(12, 12)
    h.sign:SetPoint("LEFT", 2, 0)
    h.line = h:CreateTexture(nil, "ARTWORK")
    h.line:SetPoint("BOTTOMLEFT", 18, 0)
    h.line:SetPoint("BOTTOMRIGHT", 0, 0)
    h.line:SetHeight(1)
    local hl = h:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints() hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight") hl:SetBlendMode("ADD") hl:SetAlpha(0.4)
    h:SetScript("OnClick", function(self)
        local tr = DB.tracker
        tr.collapsed = tr.collapsed or {}
        tr.collapsed[self.zone] = not tr.collapsed[self.zone] or nil
        CQ.UpdateTracker()
    end)
    h:SetScript("OnEnter", function(self)
        CQ.Tip(self, self.zone, 1, 0.82, 0)
        GameTooltip:AddLine(DB.tracker.collapsed and DB.tracker.collapsed[self.zone] and T("Clic : déplier", "Click: expand")
            or T("Clic : replier", "Click: collapse"), 1, 1, 1)
        GameTooltip:Show()
    end)
    h:SetScript("OnLeave", CQ.TipHide)
    heads[i] = h
    return h
end

local function Item(i)
    local b = items[i]
    if b then return b end
    b = CreateFrame("Button", "ChillQuestTrackerItem" .. i, frame, "SecureActionButtonTemplate")
    b:SetSize(18, 18)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if CQ.Edge then CQ.Edge(b, 0.5, 0.45, 0.38, 0.9, 8, 2) end
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        if self.link then GameTooltip:SetHyperlink(self.link) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    items[i] = b
    return b
end

local function Color(level)
    local c = GetQuestDifficultyColor and GetQuestDifficultyColor(level)
    if type(c) == "table" and c.r then return string.format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) end
    return "|cffffd100"
end

local READY = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12:0:0|t "

-- ligne trop longue (vu le 27/12 : « … saumâtre : 0/... ») : c'est le nom qu'on raccourcit, jamais le compte
local function Truncated(fs)
    if not fs.IsTruncated then return false end
    local ok, v = pcall(fs.IsTruncated, fs)
    return ok and v == true
end
local function FitObjective(fs, text, finished, render)
    if not Truncated(fs) then return end
    local name, count = text:match("^(.-)(%s*:%s*%d+%s*/%s*%d+)%s*$")
    if not name then return end
    for _ = 1, 40 do
        name = name:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")        -- un caractère de moins (accents compris)
        if #name < 6 then return end
        fs:SetText(render((name:gsub("%s+$", "")) .. "…" .. count, finished))
        if not Truncated(fs) then return end
    end
end
CQ.FitObjective = FitObjective
-- « Coffre de Smotts : 0/1 » : le compteur en couleur selon l'avancée
local function Objective(text, finished)
    if finished then return "|cff7f7f7f" .. text .. "|r" end
    local head, a, b = text:match("^(.-)(%d+)%s*/%s*(%d+)%s*$")
    a, b = tonumber(a), tonumber(b)
    if not (a and b and b > 0) then return "|cffdddddd" .. text .. "|r" end
    local col = a <= 0 and "|cffff6060" or (a >= b and "|cff55ff55" or "|cffffd040")
    return "|cffdddddd" .. head .. "|r" .. col .. a .. "/" .. b .. "|r"
end

-- quêtes prises il y a moins de 15 minutes : « Nouveau » dans le suivi (demandé le 30/12)
local fresh = {}
CQ.On("QUEST_ACCEPTED", function(a, b) local id = b or a if id then fresh[id] = GetTime() end end)

-- taille au choix (demandé le 31/12) : on tire le coin en bas à droite pour la largeur (les titres longs
-- tiennent), la molette sur ce coin change la taille de l'ensemble
local sizer = CreateFrame("Button", "ChillQuestTrackerSizer", frame)
sizer:SetSize(16, 16)
sizer:SetPoint("BOTTOMRIGHT", trackerBg, "BOTTOMRIGHT", -1, 1)
sizer:SetFrameLevel((frame:GetFrameLevel() or 1) + 10)
sizer.tex = sizer:CreateTexture(nil, "OVERLAY")
sizer.tex:SetAllPoints()
sizer.tex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
sizer:SetAlpha(0.6)

local function Frozen() return DB and DB.clock and DB.clock.locked end
local function Place()                                   -- le coin haut gauche, en pixels d'écran
    local l, t = frame.GetLeft and frame:GetLeft(), frame.GetTop and frame:GetTop()
    if not (l and t) then return end
    local e = frame:GetEffectiveScale()
    return l * e, t * e
end
local function Pin(left, top)                            -- il ne bouge pas quand la taille change
    if not left then return end
    local e = frame:GetEffectiveScale()
    local up = UIParent:GetTop() * UIParent:GetEffectiveScale()
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", left / e, (top - up) / e)
    DB.pos = DB.pos or {}
    DB.pos.tracker = { point = "TOPLEFT", x = math.floor(left / e + 0.5), y = math.floor((top - up) / e + 0.5) }
end
local function Width(w)
    w = math.max(200, math.min(520, math.floor(w / 10 + 0.5) * 10))
    if w == (DB.tracker.width or 260) then return end
    DB.tracker.width = w
    CQ.UpdateTracker()
end
local function Drag(self)
    if not self.from then return end
    if InCombatLockdown() then self.from = nil self:SetScript("OnUpdate", nil) return end
    local x = GetCursorPosition()
    Width(self.from.width + (x - self.from.x) / self.from.scale)
end
sizer:SetScript("OnMouseDown", function(self)
    if not DB or InCombatLockdown() or Frozen() or not GetCursorPosition then return end
    Pin(Place())
    self.from = { x = (GetCursorPosition()), width = DB.tracker.width or 260,
                  scale = (frame.GetEffectiveScale and frame:GetEffectiveScale()) or 1 }
    self:SetScript("OnUpdate", function(me) safe("suivi", Drag, me) end)
end)
sizer:SetScript("OnMouseUp", function(self)
    if not self.from then return end
    safe("suivi", Drag, self)
    self.from = nil
    self:SetScript("OnUpdate", nil)
end)
sizer:SetScript("OnHide", function(self) self.from = nil self:SetScript("OnUpdate", nil) end)
sizer:EnableMouseWheel(true)
sizer:SetScript("OnMouseWheel", function(_, delta)
    if not DB or InCombatLockdown() or Frozen() then return end
    local left, top = Place()
    local s = (frame.GetScale and frame:GetScale() or 1) + (delta > 0 and 0.05 or -0.05)
    s = math.max(0.6, math.min(2, math.floor(s * 20 + 0.5) / 20))
    DB.tracker.scale = s
    frame:SetScale(s)
    Pin(left, top)
end)
sizer:SetScript("OnEnter", function(self)
    self:SetAlpha(1)
    CQ.Tip(self, T("Taille du suivi", "Tracker size"), 1, 0.82, 0)
    GameTooltip:AddLine(T("Tirer : plus large ou plus étroit", "Drag: wider or narrower"), 1, 1, 1)
    GameTooltip:AddLine(T("Molette : plus grand ou plus petit", "Mouse wheel: bigger or smaller"), 1, 1, 1)
    GameTooltip:Show()
end)
sizer:SetScript("OnLeave", function(self) self:SetAlpha(0.6) CQ.TipHide() end)

local dirty = false
local function Refresh()
    if Busy() then dirty = true return end
    dirty = false
    if not Active() then frame:Hide() return end
    local tr = DB.tracker
    WIDTH = tr.width or 260
    frame:SetWidth(WIDTH)
    head:SetWidth(WIDTH - 68)
    roomBtn:SetWidth(WIDTH - 12)
    if search then search:SetWidth(WIDTH - 16) end
    for _, h in ipairs(heads) do h:SetWidth(WIDTH) end
    if tr.scale then frame:SetScale(tr.scale) end
    sizer:SetShown(not tr.folded and not Frozen())
    local zones, order, elsewhere, here, total, filtered = Gather()
    ShowRoom(total)
    local fold = tr.folded
    foldBtn.sign:SetTexture(fold and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
    if fold then
        roomBtn:Hide()
        if search:IsShown() then search:SetText("") search:ClearFocus() search:Hide() searchText = nil end
    end
    local line, nItem, nClick, nHead, y = 0, 0, 0, 0, TopH()
    if roomBtn:IsShown() then
        roomBtn:ClearAllPoints()
        roomBtn:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -y)
        y = y + 24
    end
    local nRight, nBar, readyN, readyXp = 0, 0, 0, 0
    local objCache = {}                        -- les objectifs ne sont lus qu'une fois par quête (barre + lignes)
    local function Objs(id)
        local c = objCache[id]
        if not c then c = { pcall(C_QuestLog.GetQuestObjectives, id) } objCache[id] = c end
        return c[1], c[2]
    end
    for k in pairs(timed) do timed[k] = nil end
    local max = tr.max or 30
    local shownQuests = 0
    local function Put(text, indent)
        line = line + 1
        local fs = Text(line)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", frame, "TOPLEFT", 20 + (indent or 0), -y)
        fs:SetText(text)
        fs:SetWidth(WIDTH - 22 - (indent or 0))
        fs:Show()
        y = y + LINE
        return fs
    end
    for zi, z in ipairs(fold and {} or order) do
        if line >= max then break end
        if zi > 1 then y = y + 3 end
        local folded = tr.collapsed and tr.collapsed[z]
        nHead = nHead + 1
        local h = Head(nHead)
        h.zone = z
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -y + 1)
        h.sign:SetTexture(folded and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
        local isHere = z == here
        h.line:SetColorTexture(1, 0.82, 0, isHere and 0.45 or 0.2)
        h:Show()
        local col = isHere and "|cffffd100" or "|cffc8a860"
        Put(col .. z .. "|r |cff9a9a9a(" .. #zones[z] .. ")|r", 0)
        y = y + 2
        if not folded then
            for _, q in ipairs(zones[z]) do
                if line >= max then break end
                shownQuests = shownQuests + 1
                local done = q.done
                local top = y
                local title = done and ("|cff55ff55" .. (q.title or "?") .. "|r")
                    or (Color(q.level) .. (q.title or "?") .. "|r")
                if fresh[q.id] and GetTime() - fresh[q.id] < 900 and tr.fresh ~= false then
                    title = "|cff33ccff" .. T("Nouveau", "New!") .. "|r " .. title
                end
                local tag = q.tag and ("|cffff8040" .. q.tag .. "|r") or ""
                local fsT = Put((done and READY or "") .. Color(q.level) .. "[" .. q.level .. "]|r" .. tag .. " " .. title, 4)
                -- à droite : le minuteur (rouge) ou la distance et la direction
                local rtxt
                if q.ends then rtxt = "|cffff5050" .. Clock(q.ends - GetTime()) .. "|r"
                elseif q.dist and not done then
                    local d = q.dist >= 1000 and string.format("%.1f km", q.dist / 1000) or string.format("%d m", math.floor(q.dist + 0.5))
                    rtxt = "|cffb0b0b0" .. d .. (q.dir and (" " .. T(q.dir[1], q.dir[2])) or "") .. "|r"
                end
                if rtxt and not tr.hideDist then
                    nRight = nRight + 1
                    local r = Right(nRight)
                    r:ClearAllPoints()
                    r:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -top)
                    r:SetText(rtxt)
                    r:Show()
                    timed[r] = q.ends
                    fsT:SetWidth(WIDTH - 26 - 56)
                end
                if not tr.hideBar then
                    local frac = done and 1 or nil
                    if not frac and C_QuestLog.GetQuestObjectives then
                        local okO, objs = Objs(q.id)
                        local have, need = 0, 0
                        for _, o in ipairs(okO and type(objs) == "table" and objs or {}) do
                            local n, r = tonumber(o.numFulfilled), tonumber(o.numRequired)
                            if n and r and r > 0 then have, need = have + math.min(n, r), need + r
                            elseif o.finished ~= nil then have, need = have + (o.finished and 1 or 0), need + 1 end
                        end
                        if need > 0 then frac = have / need end
                    end
                    if frac then
                        nBar = nBar + 1
                        local b = Bar(nBar)
                        local w = WIDTH - 28
                        b.bg:ClearAllPoints() b.bg:SetPoint("TOPLEFT", frame, "TOPLEFT", 24, -(top + LINE - 1)) b.bg:SetWidth(w)
                        b.fill:ClearAllPoints() b.fill:SetPoint("TOPLEFT", b.bg, "TOPLEFT") b.fill:SetWidth(math.max(1, w * frac))
                        if frac >= 1 then b.fill:SetColorTexture(0.3, 0.9, 0.3, 0.8)
                        elseif frac > 0 then b.fill:SetColorTexture(1, 0.8, 0.2, 0.8)
                        else b.fill:SetColorTexture(1, 0.35, 0.35, 0.5) end
                        b.bg:Show() b.fill:Show()
                        y = y + 2
                    end
                end
                nClick = nClick + 1
                local c = Click(nClick)
                c.q = q
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", frame, "TOPLEFT", 20, -top)
                c:SetSize(WIDTH - 20, LINE)
                c:Show()
                if q.item then
                    nItem = nItem + 1
                    local b = Item(nItem)
                    b.link = q.item.link
                    b.icon:SetTexture(q.item.icon)
                    b:SetAttribute("type", "item")
                    b:SetAttribute("item", q.item.link)
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -top + 2)
                    b:Show()
                end
                if not done and not tr.hideObj and C_QuestLog.GetQuestObjectives then
                    local okO, objs = Objs(q.id)
                    local list = {}
                    for _, o in ipairs(okO and objs or {}) do
                        if o.text and o.text ~= "" then
                            list[#list + 1] = setmetatable({ text = CQ.Plural(o.text) }, { __index = o })
                        end
                    end
                    -- beaucoup d'objectifs (vu le 20/12 : les pages des « Vertes collines », quinze lignes
                    -- presque pareilles) : seulement ceux qui restent, trois au plus, et le compte du reste
                    -- même début pour tous (« Les vertes collines de Strangleronce… ») : la ligne coupée cachait
                    -- justement ce qui les distingue ; on retire ce début commun, mot entier
                    local cut = 0
                    if #list > 1 then
                        local first = list[1].text
                        cut = #first
                        for k = 2, #list do
                            local s, n = list[k].text, 0
                            while n < cut and n < #s and s:byte(n + 1) == first:byte(n + 1) do n = n + 1 end
                            cut = n
                        end
                        local sp = first:sub(1, cut):match("^.*()[%s,%-:]")      -- dernière coupure de mot
                        cut = (sp and sp > 12) and sp or 0
                        -- « …page 4 » plutôt que « …4 » : un nombre seul garde le mot d'avant
                        if cut > 0 and first:sub(cut + 1):match("^%d") then
                            local back = first:sub(1, cut - 1):match("^.*()[%s,%-:]")
                            cut = (back and back > 12) and back or 0
                        end
                    end
                    if cut > 0 then
                        local copy = {}
                        for k, o in ipairs(list) do
                            copy[k] = { text = "…" .. o.text:sub(cut + 1):gsub("^[%s,%-:]+", ""), finished = o.finished }
                        end
                        list = copy
                    end
                    local shown, finished = list, 0
                    if #list > 3 then
                        shown = {}
                        for _, o in ipairs(list) do
                            if o.finished then finished = finished + 1 elseif #shown < 3 then shown[#shown + 1] = o end
                        end
                    end
                    for _, o in ipairs(shown) do
                        if line >= max then break end
                        local function Line(text, finished) return "|cff808080·|r " .. Objective(text, finished) end
                        FitObjective(Put(Line(o.text, o.finished), 14), o.text, o.finished, Line)
                    end
                    if shown ~= list and line < max then
                        local rest = #list - finished - #shown
                        Put("|cff808080" .. string.format(T("- %d/%d faits", "- %d/%d done"), finished, #list)
                            .. (rest > 0 and string.format(T(", encore %d autres", ", %d more to go"), rest) or "") .. "|r", 14)
                    end
                end
            end
        end
    end
    if not fold and (elsewhere or 0) > 0 and line < max then
        y = y + 3
        Put("|cff808080" .. string.format(T("+%d quêtes dans d'autres zones", "+%d quests in other zones"), elsewhere) .. "|r", 0)
    end
    for i = line + 1, #texts do texts[i]:Hide() end
    for i = nClick + 1, #clicks do clicks[i]:Hide() end
    for i = nItem + 1, #items do items[i]:Hide() end
    for i = nHead + 1, #heads do heads[i]:Hide() end
    for i = nRight + 1, #rights do rights[i]:Hide() end
    for i = nBar + 1, #bars do bars[i].bg:Hide() bars[i].fill:Hide() end
    for _, e in ipairs(CQ.questLog or {}) do
        if e.ready then readyN = readyN + 1 readyXp = readyXp + (XpOf(e.id) or 0) end
    end
    if CQ.TrackerNearestItem then CQ.TrackerNearestItem(zones, order) end
    local count = total - filtered - (elsewhere or 0)
    local active = tr.zoneOnly or tr.hideGray or tr.hideReady or tr.onlyReady or tr.hideObj or tr.hideInstance or searchText ~= nil
    head:SetText(T("Quêtes", "Quests") .. " |cffffffff" .. count .. "|r" .. (count ~= total and ("|cff9a9a9a/" .. total .. "|r") or "")
        .. (readyN > 0 and ("  |cff55ff55" .. READY .. readyN .. (readyXp > 0 and (" · " .. (readyXp >= 10000 and string.format("%dk", math.floor(readyXp / 1000 + 0.5)) or readyXp) .. " XP") or "") .. "|r") or ""))
    if Truncated(head) then
        local okT, text = pcall(head.GetText, head)
        if okT and type(text) == "string" then head:SetText((text:gsub(" XP|r", "|r"):gsub("  |cff55ff55", " |cff55ff55"))) end
    end
    filterBtn.icon:SetVertexColor(active and 1 or 0.75, active and 0.85 or 0.75, active and 0.3 or 0.75)
    frame:SetHeight(math.max(TopH() + 4, y + 2))
    frame:SetShown(total > 0)
end

------------------------------------------------------------------ cacher le suivi du jeu
-- Forever (vu le 20/12) : le jeu replace lui-même son suivi (mode Édition), ce qui annulait l'ancien
-- « changer de parent » : les deux listes s'empilaient. Maintenant : on le cache, et on le recache à
-- chaque fois qu'il se remontre (jamais en combat : le jeu l'interdit, on reprend à la sortie).
-- 2e essai le même jour : cacher ne tenait toujours pas. En plus : rendu transparent (même si le jeu le
-- remontre, on ne le voit plus), recaché un instant après chaque Show du jeu (pas pendant son propre
-- calcul), et un relevé dans ChillQuestDB.tracker.diag pour comprendre s'il résiste encore.
local function WantHidden() return Active() and DB.tracker.hideBlizzard end
local NAMES = { "QuestWatchFrame", "ObjectiveTrackerFrame", "WatchFrame" }
local HideBlizzard

local function HideOne(f)
    if Busy() then dirty = true return end
    pcall(f.SetAlpha, f, 0)
    pcall(f.Hide, f)
end

local function Later()
    if C_Timer and C_Timer.After then C_Timer.After(0.1, function() safe("suivi", HideBlizzard) end) end
end

HideBlizzard = function()
    local diag = {}
    for _, name in ipairs(NAMES) do
        local f = _G[name]
        if type(f) == "table" and f.Hide then
            if not f.cqHooked then
                f.cqHooked = true
                local function Again() if WantHidden() then Later() end end
                if f.HookScript then pcall(f.HookScript, f, "OnShow", Again) end
                if hooksecurefunc then
                    pcall(hooksecurefunc, f, "Show", Again)
                    pcall(hooksecurefunc, f, "SetShown", Again)
                    pcall(hooksecurefunc, f, "SetAlpha", function(self, a)
                        if WantHidden() and a and a > 0 then Later() end
                    end)
                end
            end
            if WantHidden() then
                HideOne(f)
            elseif f.cqWasHidden and not Busy() then
                pcall(f.SetAlpha, f, 1)              -- l'option vient d'être décochée : on le rend
                pcall(f.Show, f)
            end
            f.cqWasHidden = WantHidden() and true or nil
            local okS, shown = pcall(f.IsShown, f)
            local okA, alpha = pcall(f.GetAlpha, f)
            diag[name] = { shown = okS and shown or "?", alpha = okA and alpha or "?" }
        end
    end
    if DB and DB.tracker then
        diag.want, diag.combat = WantHidden() and true or false, Busy() and true or false
        DB.tracker.diag = diag
    end
end

CQ.UpdateTracker = function() safe("suivi", Refresh) safe("suivi", function() HideBlizzard() end) end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", CQ.Auto(function(_, event)
    if event == "PLAYER_REGEN_ENABLED" and not dirty then return end
    CQ.UpdateTracker()
    if event == "PLAYER_ENTERING_WORLD" and C_Timer and C_Timer.After then
        C_Timer.After(3, function() safe("suivi", HideBlizzard) end)    -- le jeu installe son suivi tard
    end
end))
CQ.OnQuestLog = function() CQ.UpdateTracker() end       -- après chaque lecture du journal par Quests.lua
CQ.OnLanguage(function() CQ.UpdateTracker() end)
-- minuteur des quêtes chronométrées : seul le texte change, chaque seconde, et seulement s'il y en a une
if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(1, function()
        for r, ends in pairs(timed) do
            if ends and r:IsShown() then r:SetText("|cffff5050" .. Clock(ends - GetTime()) .. "|r") end
        end
    end)
end
-- tri par distance : l'ordre change en marchant ; on remet la liste à jour toutes les 5 s (rien sinon)
if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(5, function()
        if DB and (DB.tracker.sort == "distance" or not DB.tracker.hideDist) and frame:IsShown() and not Busy() then CQ.UpdateTracker() end
    end)
end

------------------------------------------------------------------ quête terminée : proposer la suivante
-- (28/12) deux choix au plus : la plus proche, ou la première du suivi (ton tri et tes filtres). Rien ne
-- change sans clic ; la carte s'en va seule après 30 secondes.
do
    CQ.NextQuests = function(doneId)
        local zones, order = Gather()
        local collapsed = DB.tracker.collapsed or {}
        local nearest, mine
        for _, z in ipairs(order) do
            for _, q in ipairs(zones[z]) do
                if not q.done and q.id ~= doneId then
                    if not mine and not collapsed[z] then mine = q end
                    if q.dist and (not nearest or q.dist < nearest.dist) then nearest = q end
                end
            end
        end
        return nearest, mine
    end

    local card = CreateFrame("Frame", "ChillQuestNextAsk", UIParent)
    card:SetSize(320, 84)
    card:SetPoint("TOP", UIParent, "TOP", 0, -260)
    card:SetFrameStrata("HIGH")
    card:Hide()
    card.bg = card:CreateTexture(nil, "BACKGROUND")
    card.bg:SetAllPoints()
    card.bg:SetColorTexture(0.05, 0.05, 0.08, 0.9)
    if CQ.Edge then CQ.Edge(card, 0.55, 0.5, 0.42, 0.9, 10, 0) end
    if CQ.Movable then CQ.Movable(card, "nextAsk", true) end
    card.title = card:CreateFontString(nil, "OVERLAY")
    card.title:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
    card.title:SetPoint("TOP", 0, -7)
    card.title:SetTextColor(1, 0.82, 0)
    local close = CreateFrame("Button", nil, card, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetSize(24, 24)

    local function Choice(i)
        local b = CreateFrame("Button", "ChillQuestNextAsk" .. i, card)
        b:SetSize(306, 24)
        b:SetPoint("TOP", 0, -26 - (i - 1) * 27)
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetAllPoints()
        b.bg:SetColorTexture(1, 1, 1, 0.09)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b.txt = b:CreateFontString(nil, "OVERLAY")
        b.txt:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
        b.txt:SetPoint("LEFT", 6, 0)
        b.txt:SetWidth(294)
        b.txt:SetWordWrap(false)
        b:SetScript("OnClick", function(self)
            card:Hide()
            if not self.quest then return end
            if CQ.SelectQuest then safe("suite", CQ.SelectQuest, self.quest, true) end
            if CQ.PointToQuest then safe("suite", CQ.PointToQuest, self.quest, true) end
        end)
        return b
    end
    local choices = { Choice(1), Choice(2) }

    local shown = 0
    CQ.OfferNext = function(doneId)
        if not DB or DB.questNext == false then return end
        local nearest, mine = CQ.NextQuests(doneId)
        local list = {}
        if nearest then
            local d = nearest.dist >= 1000 and string.format("%.1f km", nearest.dist / 1000)
                or string.format("%d m", math.floor(nearest.dist + 0.5))
            list[1] = { nearest, T("La plus proche : ", "Nearest: ") .. nearest.title .. " |cffb0b0b0(" .. d .. ")|r" }
        end
        if mine and not (nearest and mine.id == nearest.id) then
            list[#list + 1] = { mine, T("Selon mon tri : ", "My order: ") .. mine.title }
        end
        if #list == 0 then return end
        card.title:SetText(T("Et ensuite ?", "What next?"))
        for i, b in ipairs(choices) do
            local e = list[i]
            b.quest = e and e[1].id or nil
            b.txt:SetText(e and e[2] or "")
            b:SetShown(e ~= nil)
        end
        card:SetHeight(32 + #list * 27)
        card:Show()
        shown = shown + 1
        local mineShown = shown                              -- une carte plus récente garde ses 30 secondes
        C_Timer.After(30, function() if shown == mineShown then card:Hide() end end)
    end
end

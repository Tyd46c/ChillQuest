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

local function Gather()
    local tr = DB.tracker
    local zones, order, total, filtered = {}, {}, 0, 0
    for _, e in ipairs(CQ.questLog or {}) do               -- lu par Quests.lua : le journal n'est pas relu ici
        if not hiddenNow[e.id] then
            total = total + 1
            local lvl, ready = e.level or 0, e.ready and true or false
            local skip = (tr.hideGray and not ready and Gray(lvl)) or (tr.hideReady and ready) or (tr.onlyReady and not ready)
                or (tr.hideInstance and IsInstanceQuest(e))
            if skip then
                filtered = filtered + 1
            else
                local zone = e.zone or "?"
                if not zones[zone] then zones[zone] = {} order[#order + 1] = zone end
                local item
                if GetQuestLogSpecialItemInfo and e.index then
                    local okI, link, icon = pcall(GetQuestLogSpecialItemInfo, e.index)
                    if okI and link then item = { link = link, icon = icon } end
                end
                table.insert(zones[zone], { id = e.id, title = e.title, level = lvl, index = e.index, item = item, done = ready,
                    dist = tr.sort == "distance" and QuestDist(e.id) or nil })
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
    table.sort(order, function(a, b)
        if (a == here) ~= (b == here) then return a == here end
        if byDist and near[a] ~= near[b] then return near[a] < near[b] end
        return a < b
    end)
    -- seulement les quêtes de la zone où tu es (les autres sont comptées, pas montrées)
    local elsewhere = 0
    if tr.zoneOnly and here then
        local kept = {}
        for _, z in ipairs(order) do
            if z == here then kept[#kept + 1] = z else elsewhere = elsewhere + #zones[z] end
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
if CQ.Edge then CQ.Edge(trackerBg, 0.55, 0.5, 0.42, 0.8, 12, 0) end

local head = frame:CreateFontString(nil, "OVERLAY")
head:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
head:SetPoint("TOPLEFT", 4, -4)
head:SetTextColor(1, 0.82, 0)
local headLine = frame:CreateTexture(nil, "ARTWORK")
headLine:SetPoint("TOPLEFT", 0, -TOP + 3)
headLine:SetPoint("TOPRIGHT", 0, -TOP + 3)
headLine:SetHeight(1)
headLine:SetColorTexture(1, 0.82, 0, 0.35)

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
}
menu.rows = {}
local function MenuPaint()
    for _, r in ipairs(menu.rows) do
        local f = r.f
        if f.sort then
            r.txt:SetText("|cffffd100" .. (DB.tracker.sort == "distance" and T("Tri : du plus près au plus loin", "Sort: nearest first")
                or T("Tri : du plus bas niveau au plus haut", "Sort: lowest level first")) .. "|r")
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
    menu:SetSize(240, -y + 12)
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

local texts, clicks, items, heads = {}, {}, {}, {}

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
        if IsShiftKeyDown() then
            hiddenNow[q.id] = true
            CQ.UpdateTracker()
        elseif mouse == "RightButton" then
            if CQ.PointToQuest then CQ.PointToQuest(q.id) end
        else
            if CQ.SelectQuest then CQ.SelectQuest(q.id) end
        end
    end)
    b:SetScript("OnEnter", function(self)
        CQ.Tip(self, self.q.title, 1, 0.82, 0)
        GameTooltip:AddLine(T("Clic : la choisir (puis L pour le journal). Clic droit : la flèche. Maj + clic : cacher.",
            "Click: select it (then L for the quest log). Right-click: the arrow. Shift + click: hide."), 1, 1, 1, true)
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
-- « Coffre de Smotts : 0/1 » : le compteur en couleur selon l'avancée
local function Objective(text, finished)
    if finished then return "|cff7f7f7f" .. text .. "|r" end
    local head, a, b = text:match("^(.-)(%d+)%s*/%s*(%d+)%s*$")
    a, b = tonumber(a), tonumber(b)
    if not (a and b and b > 0) then return "|cffdddddd" .. text .. "|r" end
    local col = a <= 0 and "|cffff6060" or (a >= b and "|cff55ff55" or "|cffffd040")
    return "|cffdddddd" .. head .. "|r" .. col .. a .. "/" .. b .. "|r"
end

local dirty = false
local function Refresh()
    if Busy() then dirty = true return end
    dirty = false
    if not Active() then frame:Hide() return end
    local tr = DB.tracker
    local zones, order, elsewhere, here, total, filtered = Gather()
    local line, nItem, nClick, nHead, y = 0, 0, 0, 0, TOP
    local max = tr.max or 30
    local shownQuests = 0
    local function Put(text, indent)
        line = line + 1
        local fs = Text(line)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", frame, "TOPLEFT", 20 + (indent or 0), -y)
        fs:SetText(text)
        fs:Show()
        y = y + LINE
        return fs
    end
    for zi, z in ipairs(order) do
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
                Put((done and READY or "") .. Color(q.level) .. "[" .. q.level .. "]|r " .. title, 4)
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
                    local okO, objs = pcall(C_QuestLog.GetQuestObjectives, q.id)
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
                        Put("|cff808080·|r " .. Objective(o.text, o.finished), 14)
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
    if (elsewhere or 0) > 0 and line < max then
        y = y + 3
        Put("|cff808080" .. string.format(T("+%d quêtes dans d'autres zones", "+%d quests in other zones"), elsewhere) .. "|r", 0)
    end
    for i = line + 1, #texts do texts[i]:Hide() end
    for i = nClick + 1, #clicks do clicks[i]:Hide() end
    for i = nItem + 1, #items do items[i]:Hide() end
    for i = nHead + 1, #heads do heads[i]:Hide() end
    local count = total - filtered - (elsewhere or 0)
    local active = tr.zoneOnly or tr.hideGray or tr.hideReady or tr.onlyReady or tr.hideObj or tr.hideInstance
    head:SetText(T("Quêtes", "Quests") .. " |cffffffff" .. count .. "|r" .. (count ~= total and ("|cff9a9a9a/" .. total .. "|r") or ""))
    filterBtn.icon:SetVertexColor(active and 1 or 0.75, active and 0.85 or 0.75, active and 0.3 or 0.75)
    frame:SetHeight(math.max(TOP + 4, y + 2))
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
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" and not dirty then return end
    CQ.UpdateTracker()
    if event == "PLAYER_ENTERING_WORLD" and C_Timer and C_Timer.After then
        C_Timer.After(3, function() safe("suivi", HideBlizzard) end)    -- le jeu installe son suivi tard
    end
end)
CQ.OnQuestLog = function() CQ.UpdateTracker() end       -- après chaque lecture du journal par Quests.lua
CQ.OnLanguage(function() CQ.UpdateTracker() end)
-- tri par distance : l'ordre change en marchant ; on remet la liste à jour toutes les 5 s (rien sinon)
if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(5, function()
        if DB and DB.tracker.sort == "distance" and frame:IsShown() and not Busy() then CQ.UpdateTracker() end
    end)
end

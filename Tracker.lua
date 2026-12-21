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

local WIDTH, LINE = 250, 14
local hiddenNow = {}

local function Deferred() return CQ.AddOnLoaded("EnhancedQuestTracker") end
local function Active() return DB ~= nil and DB.tracker.on and not Deferred() end
local function Busy() return InCombatLockdown and InCombatLockdown() end

------------------------------------------------------------------ lecture du journal
local function Gather()
    local zones, order = {}, {}
    for _, e in ipairs(CQ.questLog or {}) do               -- lu par Quests.lua : le journal n'est pas relu ici
        if not hiddenNow[e.id] then
            local zone = e.zone or "?"
            if not zones[zone] then zones[zone] = {} order[#order + 1] = zone end
            local item
            if GetQuestLogSpecialItemInfo and e.index then
                local okI, link, icon = pcall(GetQuestLogSpecialItemInfo, e.index)
                if okI and link then item = { link = link, icon = icon } end
            end
            table.insert(zones[zone], { id = e.id, title = e.title, level = e.level or 0, index = e.index, item = item, done = e.ready })
        end
    end
    local here = GetRealZoneText and GetRealZoneText()
    table.sort(order, function(a, b)
        if (a == here) ~= (b == here) then return a == here end
        return a < b
    end)
    for _, z in ipairs(order) do table.sort(zones[z], function(a, b) return a.level < b.level end) end
    return zones, order
end

------------------------------------------------------------------ le cadre
local frame = CreateFrame("Frame", "ChillQuestTracker", UIParent)
frame:SetSize(WIDTH, 20)
frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -80, -260)
frame:Hide()
if CQ.Movable then CQ.Movable(frame, "tracker", true) end
-- un fond sombre : la liste reste lisible sur l'herbe ou la neige (demandé le 20/12)
local trackerBg = frame:CreateTexture(nil, "BACKGROUND")
trackerBg:SetPoint("TOPLEFT", -4, 4)
trackerBg:SetPoint("BOTTOMRIGHT", 4, -2)
trackerBg:SetColorTexture(0, 0, 0, 0.45)

local texts, clicks, items = {}, {}, {}

local function Text(i)
    local fs = texts[i]
    if fs then return fs end
    fs = frame:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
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
    b:SetScript("OnClick", function(self, mouse)
        local q = self.q
        if not q then return end
        if IsShiftKeyDown() then
            hiddenNow[q.id] = true
            CQ.UpdateTracker()
        elseif mouse == "RightButton" then
            if CQ.PointToQuest then CQ.PointToQuest(q.id) end
        else
            if QuestMapFrame_OpenToQuestDetails then pcall(QuestMapFrame_OpenToQuestDetails, q.id)
            elseif QuestLog_OpenToQuest then pcall(QuestLog_OpenToQuest, q.index)
            elseif ToggleQuestLog then ToggleQuestLog() end
        end
    end)
    b:SetScript("OnEnter", function(self)
        CQ.Tip(self, self.q.title, 1, 0.82, 0)
        GameTooltip:AddLine(T("Clic : le journal. Clic droit : la flèche. Maj + clic : cacher.",
            "Click: quest log. Right-click: the arrow. Shift + click: hide."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", CQ.TipHide)
    clicks[i] = b
    return b
end

local function Item(i)
    local b = items[i]
    if b then return b end
    b = CreateFrame("Button", "ChillQuestTrackerItem" .. i, frame, "SecureActionButtonTemplate")
    b:SetSize(18, 18)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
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

local dirty = false
local function Refresh()
    if Busy() then dirty = true return end
    dirty = false
    if not Active() then frame:Hide() return end
    local zones, order = Gather()
    local line, nItem, nClick, y = 0, 0, 0, 0
    local max = DB.tracker.max or 30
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
    for _, z in ipairs(order) do
        if line >= max then break end
        Put("|cff66ccff" .. z .. "|r")
        for _, q in ipairs(zones[z]) do
            if line >= max then break end
            local done = q.done
            local top = y
            Put(Color(q.level) .. "[" .. q.level .. "] " .. (q.title or "?") .. "|r" .. (done and T("  |cff55ff55(à rendre)|r", "  |cff55ff55(turn in)|r") or ""), 4)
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
            if not done and C_QuestLog.GetQuestObjectives then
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
                    Put((o.finished and "|cff808080" or "|cffdddddd") .. "- " .. o.text .. "|r", 12)
                end
                if shown ~= list and line < max then
                    local rest = #list - finished - #shown
                    Put("|cff808080" .. string.format(T("- %d/%d faits", "- %d/%d done"), finished, #list)
                        .. (rest > 0 and string.format(T(", encore %d autres", ", %d more to go"), rest) or "") .. "|r", 12)
                end
            end
        end
        y = y + 4
    end
    for i = line + 1, #texts do texts[i]:Hide() end
    for i = nClick + 1, #clicks do clicks[i]:Hide() end
    for i = nItem + 1, #items do items[i]:Hide() end
    frame:SetHeight(math.max(20, y))
    frame:SetShown(line > 0)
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

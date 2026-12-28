-- ChillQuest - les quêtes : rappel des quêtes à rendre en quittant une zone, chaînes et objectifs,
-- bouton « prochaine quête » (avec la distance), parcours TomTom, mode lecture, copie d'une quête
-- pour le programme ChillQuest Claude.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, SetL, Print, safe, Toast, On = CQ.T, CQ.SetL, CQ.Print, CQ.safe, CQ.Toast, CQ.On
local Tip, TipHide, TrendText = CQ.Tip, CQ.TipHide, CQ.TrendText
local SavePos, ApplyPos, TomTomOK, DistanceTo = CQ.SavePos, CQ.ApplyPos, CQ.TomTomOK, CQ.DistanceTo
local DB
CQ.UseDB(function(db) DB = db end)
-- tchat silencieux : le trajet s'annonce à l'écran, pas dans la discussion (27/12)
local function RouteSay(msg)
    if type(ChillQuestDB) == "table" and ChillQuestDB.quietChat ~= false and CQ.Toast then CQ.Toast(msg) else CQ.Print(msg) end
end

------------------------------------------------------------------ journal de quêtes
local function ScanLog()
    local list, header = {}, nil
    if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo) then return list end
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        if info then
            if info.isHeader then
                header = info.title
            elseif not info.isHidden and info.questID then
                local id = info.questID
                local ready = (C_QuestLog.ReadyForTurnIn and C_QuestLog.ReadyForTurnIn(id))
                    or (C_QuestLog.IsComplete and C_QuestLog.IsComplete(id))
                list[#list + 1] = { id = id, title = info.title or "?", zone = header or "?", ready = ready and true or false,
                    level = info.level or 0, index = i, group = info.suggestedGroup }
            end
        end
    end
    CQ.questLog = list                         -- le suivi des quêtes (Tracker.lua) s'en sert sans relire le journal
    if CQ.OnQuestLog then CQ.OnQuestLog() end
    return list
end

------------------------------------------------------------------ quêtes à rendre
local lastZone

local function ReadyInZone(zone)
    local out = {}
    for _, q in ipairs(ScanLog()) do
        if q.ready and (not zone or q.zone == zone) then out[#out + 1] = q end
    end
    return out
end

local function CheckLeave(newZone)
    if not DB.remind or not lastZone or lastZone == "" or newZone == lastZone then return end
    local ready = ReadyInZone(lastZone)
    if #ready == 0 then return end
    local names = {}
    for i, q in ipairs(ready) do
        if i <= 3 then names[#names + 1] = q.title end
    end
    local more = #ready > 3 and (" +" .. (#ready - 3)) or ""
    local msg = string.format(T("Tu quittes %s avec %d quête(s) à rendre :\n|cffffd100%s|r%s",
                                "Leaving %s with %d quest(s) to turn in:\n|cffffd100%s|r%s"),
        lastZone, #ready, table.concat(names, ", "), more)
    Toast(msg)
    Print((msg:gsub("\n", " ")))
    if DB.sound and PlaySound and SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE then
        PlaySound(SOUNDKIT.IG_QUEST_LIST_COMPLETE)
    end
end

local function PrintReady()
    local ready = ReadyInZone(nil)
    if #ready == 0 then Print(T("Aucune quête à rendre. Tout est en ordre !", "No quest to turn in. All good!")) return end
    Print(string.format(T("%d quête(s) à rendre :", "%d quest(s) to turn in:"), #ready))
    for _, q in ipairs(ready) do
        Print(string.format("  - %s |cff999999(%s)|r", q.title, q.zone))
    end
end

------------------------------------------------------------------ chaînes et objectifs
local function ChainInfo(questID)
    if not (C_QuestLine and C_QuestLine.GetQuestLineInfo and C_QuestLine.GetQuestLineQuests) then return end
    local ok, info = pcall(C_QuestLine.GetQuestLineInfo, questID)
    if not ok or type(info) ~= "table" or not info.questLineID then return end
    local ok2, ids = pcall(C_QuestLine.GetQuestLineQuests, info.questLineID)
    if not ok2 or type(ids) ~= "table" or #ids < 2 then return end
    for i, id in ipairs(ids) do
        if id == questID then return info.questLineName, i, #ids end
    end
    return info.questLineName, nil, #ids
end

local function ChainText(questID)
    local name, i, n = ChainInfo(questID)
    if not name then return nil end
    if i then
        return string.format(T("Chaîne « %s » : étape %d sur %d", "Chain \"%s\": step %d of %d"), name, i, n)
    end
    return string.format(T("Chaîne « %s » (%d quêtes)", "Chain \"%s\" (%d quests)"), name, n)
end

-- objectifs d'une quête : { {text=, done=}, ... }
local Plural = CQ.Plural

local function Objectives(questID)
    local out = {}
    if C_QuestLog and C_QuestLog.GetQuestObjectives then
        local ok, objs = pcall(C_QuestLog.GetQuestObjectives, questID)
        if ok and type(objs) == "table" then
            for _, o in ipairs(objs) do
                if o.text and o.text ~= "" then
                    out[#out + 1] = { text = Plural(o.text), done = o.finished and true or false }
                end
            end
        end
    end
    return out
end

local function ObjLine(o)
    return (o.done and "|cff55ff55[ok]|r " or "|cffffd100[ ]|r ") .. o.text
end

-- description et « quoi faire » d'UNE quête du journal. Le jeu peut rendre le texte de la quête SÉLECTIONNÉE
-- dans le journal, quel que soit l'index donné (copie de la mauvaise quête, 2026-12-13) : on sélectionne la
-- quête le temps de la lecture, puis on remet la sélection d'avant.
local function QuestLogText(questID)
    if not (GetQuestLogQuestText and C_QuestLog.GetLogIndexForQuestID) then return nil end
    local idx = C_QuestLog.GetLogIndexForQuestID(questID)
    if not idx then return nil end
    local canSel = C_QuestLog.SetSelectedQuest and C_QuestLog.GetSelectedQuest
    local before = canSel and C_QuestLog.GetSelectedQuest()
    if canSel and before ~= questID then pcall(C_QuestLog.SetSelectedQuest, questID) end
    local ok, desc, obj = pcall(GetQuestLogQuestText, idx)
    if canSel and before ~= questID and before and before ~= 0 then pcall(C_QuestLog.SetSelectedQuest, before) end
    if ok then return desc, obj end
end

-- texte « quoi faire » de la quête (résumé des objectifs écrit par le jeu)
local function ObjectiveSummary(questID)
    local _, obj = QuestLogText(questID)
    if type(obj) == "string" and obj ~= "" then return obj end
end

-- quête que le joueur regarde dans le journal ouvert (journal classique ou carte du monde), sinon nil
local function ViewedLogQuest()
    local open = (QuestLogFrame and QuestLogFrame:IsShown()) or (WorldMapFrame and WorldMapFrame:IsShown())
    if not (open and C_QuestLog.GetSelectedQuest) then return nil end
    local id = C_QuestLog.GetSelectedQuest()
    if not id or id == 0 then return nil end
    for _, q in ipairs(ScanLog()) do
        if q.id == id then return q end
    end
end

local function PrintChains()
    local any = false
    for _, q in ipairs(ScanLog()) do
        local t = ChainText(q.id)
        if t then
            any = true
            Print(q.title .. T(" : ", ": ") .. t)
        end
    end
    if not any then
        Print(T("Aucune chaîne détectée (ou données de chaînes indisponibles sur ce client).",
                "No quest chain found (or chain data unavailable on this client)."))
    end
end

------------------------------------------------------------------ bouton « prochaine quête »
-- choisir une quête sans ouvrir la carte depuis l'addon (corrigé le 24/12) : une carte ouverte par un
-- addon reste « touchée », et le jeu refuse ensuite de l'afficher en combat ou de partager une quête.
-- La quête est sélectionnée et suivie : la touche L du jeu l'ouvre ensuite proprement.
CQ.SelectQuest = function(id, quiet)
    if type(id) ~= "number" then return end
    if C_QuestLog and C_QuestLog.SetSelectedQuest then pcall(C_QuestLog.SetSelectedQuest, id) end
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then pcall(C_SuperTrack.SetSuperTrackedQuestID, id) end
    if not quiet then
        local key = GetBindingKey and GetBindingKey("TOGGLEQUESTLOG") or "L"
        Print(string.format(T("Quête choisie : appuie sur %s pour la voir dans le journal.",
            "Quest selected: press %s to see it in the quest log."), "|cffffd100" .. key .. "|r"))
    end
end

local nextBtn = CreateFrame("Button", "ChillQuestNext", UIParent)
nextBtn:SetSize(340, 58)
nextBtn:SetFrameStrata("MEDIUM")
nextBtn:SetClampedToScreen(true)
nextBtn:SetMovable(true)
nextBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
nextBtn:RegisterForDrag("LeftButton")
nextBtn.bg = nextBtn:CreateTexture(nil, "BACKGROUND")
nextBtn.bg:SetAllPoints()
nextBtn.bg:SetColorTexture(0, 0, 0, 0.35)
if CQ.Dress then CQ.Dress(nextBtn.bg, 0.6) end      -- allure commune (24/12)
nextBtn.l1 = nextBtn:CreateFontString(nil, "OVERLAY")
nextBtn.l1:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
nextBtn.l1:SetPoint("TOP", 0, -5)
nextBtn.l1:SetWidth(330)
nextBtn.l1:SetWordWrap(false)
nextBtn.l2 = nextBtn:CreateFontString(nil, "OVERLAY")
nextBtn.l2:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
nextBtn.l2:SetPoint("TOP", 0, -23)
nextBtn.l2:SetWidth(330)
nextBtn.l2:SetWordWrap(false)
nextBtn.l2:SetTextColor(0.8, 0.8, 0.8)
nextBtn.l3 = nextBtn:CreateFontString(nil, "OVERLAY")
nextBtn.l3:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
nextBtn.l3:SetPoint("BOTTOM", 0, 5)
nextBtn.l3:SetWidth(330)
nextBtn.l3:SetWordWrap(false)
nextBtn.l3:SetTextColor(1, 1, 1)

local candidates, candIdx = {}, 1
local DistanceFallback            -- définie plus bas (distance réelle d'une quête d'une autre zone)
local shownQ, qLastD, qTrend, qTrendFor
local shownL2                     -- texte de la ligne 2 déjà affiché (réécrit seulement s'il change)

-- ligne 2 : zone, distance (m en français, yd en anglais, comme le jeu), mot parlant (couleur) et
-- tendance (plus près / plus loin)
local function QuestLine(q)
    local txt = q.zone or ""
    local d = q.dist
    if d then
        local word, col
        if d <= 40 then word, col = T("sur place", "right here"), "55ff55"
        elseif d <= 100 then word, col = T("tout près", "very close"), "aaff44"
        elseif d <= 250 then word, col = T("tu approches", "getting close"), "ffff44"
        elseif d <= 600 then word, col = T("loin", "far"), "ff9933"
        else word, col = T("très loin", "very far"), "ff5555" end
        if qTrendFor ~= q.id then qLastD, qTrend, qTrendFor = nil, nil, q.id end
        if qLastD and math.abs(d - qLastD) >= 3 then qTrend = d < qLastD and -1 or 1 end
        if not qLastD or math.abs(d - qLastD) >= 3 then qLastD = d end
        txt = string.format(T("%s - |cff%s%d m %s|r %s", "%s - |cff%s%d yd %s|r %s"), txt, col,
            math.floor(d + 0.5), word, TrendText(qTrend))
    end
    txt = txt .. string.format("   (%d/%d)", candIdx, #candidates)
    if txt ~= shownL2 then
        shownL2 = txt
        nextBtn.l2:SetText(txt)
    end
end

-- tri des quêtes : à rendre d'abord (distance divisée par 2), puis la plus proche
local function ByKey(a, b) return a.key < b.key end

-- distance d'une quête : celle du jeu (zone courante), sinon calculée d'après son lieu (autre zone du continent)
local function QuestDist(q)
    local d = C_QuestLog.GetDistanceSqToQuest and C_QuestLog.GetDistanceSqToQuest(q.id)
    if d then return math.sqrt(d) end
    return DistanceFallback and DistanceFallback(q) or nil
end

local function UpdateQuestDist()       -- rafraîchissement rapide : seulement la ligne de distance
    if not (DB and shownQ and nextBtn:IsShown()) then return end
    shownQ.dist = QuestDist(shownQ)
    QuestLine(shownQ)
end

-- scanned : le journal déjà lu (après une rafale, la lecture est partagée avec les mobs de quête)
local function RefreshNext(scanned)
    if not DB or not DB.nextq.shown then nextBtn:Hide() return end
    local list = type(scanned) == "table" and scanned or ScanLog()
    for _, q in ipairs(list) do
        local d = C_QuestLog.GetDistanceSqToQuest and C_QuestLog.GetDistanceSqToQuest(q.id)
        q.dist = d and math.sqrt(d) or nil
        q.key = (d or 1e12) * (q.ready and 0.5 or 1)
    end
    shownQ = nil
    table.sort(list, ByKey)
    candidates = list
    if candIdx > #candidates then candIdx = 1 end
    local q = candidates[candIdx]
    if not q then
        nextBtn.l1:SetText(T("Aucune quête en cours", "No active quest"))
        nextBtn.l1:SetTextColor(0.7, 0.7, 0.7)
        shownL2 = T("Va en prendre une !", "Go pick one up!")
        nextBtn.l2:SetText(shownL2)
        nextBtn.l3:SetText("")
        nextBtn:Show()
        return
    end
    -- ligne « quoi faire » : premier objectif non terminé
    local todo
    if q.ready then
        todo = T("Objectifs terminés : va la rendre !", "Objectives complete: go turn it in!")
    else
        for _, o in ipairs(Objectives(q.id)) do
            if not o.done then todo = o.text break end
        end
    end
    nextBtn.l3:SetText(todo or "")
    if q.ready then
        nextBtn.l1:SetText(T("À rendre : ", "Turn in: ") .. q.title)
        nextBtn.l1:SetTextColor(1, 0.82, 0)
    else
        nextBtn.l1:SetText(T("Prochaine : ", "Next: ") .. q.title)
        nextBtn.l1:SetTextColor(0.5, 1, 0.5)
    end
    shownQ = q
    q.dist = q.dist or QuestDist(q)
    QuestLine(q)
    nextBtn:Show()
end

nextBtn:SetScript("OnDragStart", function(self)
    if not DB.clock.locked then self:StartMoving() end
end)
nextBtn:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    SavePos(self, DB.nextq)
end)
if CQ.Grip then CQ.Grip(nextBtn) end

------------------------------------------------------------------ TomTom : parcours vers la quête
local wp = {}   -- notre point : uid, questID, mapID, x, y

-- Ce que vise la flèche de TomTom en ce moment (TomTom le dit par un événement public). Sert à savoir si la
-- flèche est toujours sur notre quête, ou si elle est partie ailleurs (autre quête, point /way...).
local arrowUid, arrowHooked
local function HookArrow()
    if arrowHooked or not (CQ.TomTom and CQ.TomTom.RegisterCallback) then return end
    arrowHooked = true
    pcall(CQ.TomTom.RegisterCallback, "ChillQuestRoute", "ArrowTargetChanged", function(_, uid) arrowUid = uid end)
    local p = CQ.TomTom.private                       -- cible déjà posée avant nous
    if p and p.GetCrazyArrowTarget then
        local ok, uid = pcall(p.GetCrazyArrowTarget)
        if ok and uid then arrowUid = uid end
    end
end

-- le point existe-t-il encore chez TomTom ? (il le retire seul à l'arrivée)
local function IsValid(uid)
    if uid == nil then return false end
    if not CQ.TomTom.IsValidWaypoint then return true end
    local ok, valid = pcall(CQ.TomTom.IsValidWaypoint, CQ.TomTom, uid)
    return ok and valid == true
end

local function ReadArrival() return CQ.TomTom.db.profile.arrow.arrival end
local function ArrivalDistance()
    local ok, v = pcall(ReadArrival)
    return (ok and type(v) == "number") and v or 10
end

-- La flèche de TomTom sur ce point. TomTom ne le fait de lui-même qu'à la création d'un point, et pas du tout
-- si un point identique existait déjà : la flèche restait alors sur l'ancien, donc sur une autre quête.
local function PointArrowAt(uid, title)
    if arrowUid == uid then return end
    if CQ.TomTom.SetCrazyArrow then pcall(CQ.TomTom.SetCrazyArrow, CQ.TomTom, uid, ArrivalDistance(), title) end
end

-- où envoyer le joueur : prochain point de passage (gère les changements de zone),
-- sinon le repère de la quête sur la carte du joueur ou une carte parente
local function FindQuestLocation(questID)
    if C_QuestLog.GetNextWaypoint then
        local ok, mapID, x, y = pcall(C_QuestLog.GetNextWaypoint, questID)
        if ok and mapID and x and y then return mapID, x, y end
    end
    if C_QuestLog.GetQuestsOnMap and C_Map and C_Map.GetBestMapForUnit then
        local map = C_Map.GetBestMapForUnit("player")
        local guard = 0
        while map and map ~= 0 and guard < 8 do
            guard = guard + 1
            for _, info in ipairs(C_QuestLog.GetQuestsOnMap(map) or {}) do
                if info.questID == questID and info.x and info.y then return map, info.x, info.y end
            end
            local mi = C_Map.GetMapInfo(map)
            map = mi and mi.parentMapID
        end
    end
end

local lastTarget   -- dernière quête pour laquelle un parcours a été créé (évite les doublons en mode auto)

local function RemoveWaypoint()
    lastTarget = nil
    local uid = wp.uid
    wp.uid, wp.questID, wp.mapID, wp.x, wp.y = nil, nil, nil, nil, nil
    if uid and TomTomOK() and CQ.TomTom.RemoveWaypoint then pcall(CQ.TomTom.RemoveWaypoint, CQ.TomTom, uid) end
end

-- Questie connaît les lieux des objectifs (monstres, objets, entrées de grottes...) :
-- on lui demande d'abord de placer la flèche TomTom, avec toutes ses précautions
local function TryQuestie(q)
    if not (QuestieLoader and QuestieLoader.ImportModule) then return false end
    local ok, TU = pcall(QuestieLoader.ImportModule, QuestieLoader, "TrackerUtils")
    if not ok or type(TU) ~= "table" or type(TU.SetQuestTomTomTarget) ~= "function" then return false end
    local ok2, res = pcall(TU.SetQuestTomTomTarget, q.id)
    return ok2 and res == true
end

local questieArrow   -- ce que visait la flèche juste après que Questie l'a posée (pour ne pas le refaire pour rien)

-- Met la flèche sur la quête q. Le point vient d'abord du jeu : le même repère que sa carte et sa flèche de
-- quête, avec le nom de la quête. Questie ne sert que quand le jeu ne donne aucune position (il pose alors un
-- point au nom d'un monstre ou d'un objet, qu'on prendrait pour une autre quête). Au bout du compte la flèche
-- est sur cette quête, même si elle était partie ailleurs.
-- Renvoie true (et "Questie" si c'est Questie qui l'a posée), ou false et la raison à afficher.
local function SetWaypoint(q)
    if not TomTomOK() then return false, T("TomTom absent", "TomTom missing") end
    HookArrow()
    local mapID, x, y = FindQuestLocation(q.id)
    if not mapID then
        if lastTarget == q.id and not wp.uid and questieArrow ~= nil and arrowUid == questieArrow then
            return true, "Questie"                 -- déjà posée par Questie, et la flèche y est toujours
        end
        if TryQuestie(q) then
            RemoveWaypoint()          -- notre ancien point : Questie gère maintenant la flèche
            lastTarget = q.id
            questieArrow = arrowUid
            return true, "Questie"
        end
        return false, T("emplacement inconnu pour cette quête", "unknown location for this quest")
    end
    questieArrow = nil
    -- déjà posé au bon endroit, et toujours là : on ne le refait pas, on remet seulement la flèche dessus
    if wp.uid and wp.questID == q.id and wp.mapID == mapID and wp.x == x and wp.y == y and IsValid(wp.uid) then
        PointArrowAt(wp.uid, q.title)
        lastTarget = q.id
        return true
    end
    RemoveWaypoint()
    local uid = CQ.TomTom:AddWaypoint(mapID, x, y, {
        title = q.title, from = "ChillQuest", persistent = false, crazy = true,
    })
    if not uid then return false, T("TomTom a refusé le point", "TomTom refused the waypoint") end
    wp.uid, wp.questID, wp.mapID, wp.x, wp.y = uid, q.id, mapID, x, y
    PointArrowAt(uid, q.title)
    lastTarget = q.id
    return true
end

-- garde le point à jour : retiré si la quête a quitté le journal, déplacé si son lieu change
local function SyncWaypoint()
    if not (wp.uid and wp.questID) then return end
    if C_QuestLog.GetLogIndexForQuestID and not C_QuestLog.GetLogIndexForQuestID(wp.questID) then
        RemoveWaypoint()
        return
    end
    -- la flèche est partie ailleurs (autre quête, point /way, corps...) : on ne la reprend pas de nous-mêmes,
    -- seul un clic le fait ; on lâche notre point
    if arrowUid ~= nil and arrowUid ~= wp.uid then
        RemoveWaypoint()
        return
    end
    local mapID, x, y = FindQuestLocation(wp.questID)
    if mapID and (mapID ~= wp.mapID or x ~= wp.x or y ~= wp.y) then
        local id, title = wp.questID, C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(wp.questID) or "?"
        SetWaypoint({ id = id, title = title })
    end
end

DistanceFallback = function(q)
    local m, x, y = FindQuestLocation(q.id)
    if m then return DistanceTo(m, x, y) end
end

nextBtn:SetScript("OnClick", function(_, btn)
    local q = candidates[candIdx]
    if btn == "RightButton" then
        if #candidates > 0 then candIdx = candIdx % #candidates + 1 end
        RefreshNext()
        return
    end
    if not q then return end
    if IsShiftKeyDown() then              -- Maj + clic : efface le parcours
        RemoveWaypoint()
        Print(T("Parcours effacé.", "Route cleared."))
        return
    end
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then
        safe("suivi", C_SuperTrack.SetSuperTrackedQuestID, q.id)   -- avant le point, pour ne pas l'annuler
    end
    local ok, why = SetWaypoint(q)
    if ok then
        RouteSay(T("Parcours TomTom vers : ", "TomTom route to: ") .. "|cffffd100" .. q.title .. "|r"
            .. (why == "Questie" and (" |cff999999" .. T("(objectif le plus proche, via Questie)",
                "(nearest objective, via Questie)") .. "|r") or ""))
    else
        Print(T("Suivi : ", "Tracking: ") .. q.title
            .. (why and (" |cffff9955" .. string.format(T("(pas de parcours : %s)", "(no route: %s)"), why) .. "|r") or ""))
    end
    CQ.SelectQuest(q.id, true)
end)
nextBtn:SetScript("OnEnter", function(self)
    Tip(self, T("ChillQuest - Prochaine quête", "ChillQuest - Next quest"))
    local q = candidates[candIdx]
    if q then
        GameTooltip:AddLine(q.title, 1, 1, 1)
        local c = ChainText(q.id)
        if c then GameTooltip:AddLine(c, 0.7, 0.9, 1) end
        local sum = ObjectiveSummary(q.id)
        if sum then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(T("Quoi faire :", "What to do:"), 1, 0.82, 0)
            GameTooltip:AddLine(sum, 1, 1, 1, true)
        end
        local objs = Objectives(q.id)
        if #objs > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(T("Objectifs :", "Objectives:"), 1, 0.82, 0)
            for _, o in ipairs(objs) do GameTooltip:AddLine(ObjLine(o), 1, 1, 1, true) end
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(T("Clic gauche : ouvrir la quête + parcours TomTom", "Left-click: open the quest + TomTom route"), 0.6, 0.6, 0.6)
    GameTooltip:AddLine(T("Maj + clic : effacer le parcours", "Shift-click: clear the route"), 0.6, 0.6, 0.6)
    GameTooltip:AddLine(T("Clic droit : quête suivante", "Right-click: next quest"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
nextBtn:SetScript("OnLeave", TipHide)

local function ApplyNext()
    ApplyPos(nextBtn, DB.nextq)
    RefreshNext()
end

-- /chill quete : détail de la quête du bouton
local function PrintQuestDetails()
    local q = candidates[candIdx]
    if not q then Print(T("Aucune quête en cours.", "No active quest.")) return end
    Print("|cffffd100" .. q.title .. "|r (" .. q.zone .. ")")
    local sum = ObjectiveSummary(q.id)
    if sum then Print(T("Quoi faire : ", "What to do: ") .. sum) end
    for _, o in ipairs(Objectives(q.id)) do Print("  " .. ObjLine(o)) end
    local c = ChainText(q.id)
    if c then Print(c) end
end

------------------------------------------------------------------ mode lecture
local dim = CreateFrame("Frame", nil, UIParent)
dim:SetAllPoints(UIParent)
dim:SetFrameStrata("DIALOG")
dim:EnableMouse(false)
dim.tex = dim:CreateTexture(nil, "BACKGROUND")
dim.tex:SetAllPoints()
dim:Hide()

local origStrata

local function ReadOn()
    if not (DB.read.enabled and QuestFrame) then return end
    origStrata = origStrata or QuestFrame:GetFrameStrata()
    dim.tex:SetColorTexture(0, 0, 0, DB.read.dim or 0.55)
    dim:Show()
    QuestFrame:SetFrameStrata("FULLSCREEN_DIALOG")
    QuestFrame:SetScale(DB.read.scale or 1.25)
end

local function ReadOff()
    dim:Hide()
    if QuestFrame then
        QuestFrame:SetScale(1)
        if origStrata then QuestFrame:SetFrameStrata(origStrata) end
    end
end

-- panneau « À FAIRE » sous la fenêtre de quête : le résumé des objectifs en gros
local todo = CreateFrame("Frame", nil, UIParent)
todo:SetSize(360, 60)
todo:SetFrameStrata("FULLSCREEN_DIALOG")
todo.bg = todo:CreateTexture(nil, "BACKGROUND")
todo.bg:SetAllPoints()
todo.bg:SetColorTexture(0, 0, 0, 0.75)
if CQ.Dress then CQ.Dress(todo.bg, 0.85) end      -- allure commune (24/12)
todo.title = todo:CreateFontString(nil, "OVERLAY")
todo.title:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
todo.title:SetPoint("TOPLEFT", 10, -8)
todo.title:SetTextColor(1, 0.82, 0)
SetL(todo.title, "À FAIRE", "TO DO")
todo.text = todo:CreateFontString(nil, "OVERLAY")
todo.text:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
todo.text:SetPoint("TOPLEFT", 10, -26)
todo.text:SetWidth(340)
todo.text:SetJustifyH("LEFT")
CQ.Movable(todo, "todo")                                  -- glisser : il reste à cette place ensuite
todo:Hide()

local function ShowTodo()
    if not (DB and DB.read.enabled and QuestFrame and GetObjectiveText) then return end
    local ok, txt = pcall(GetObjectiveText)
    if not ok or type(txt) ~= "string" or txt == "" then todo:Hide() return end
    todo.text:SetText(txt)
    todo:SetHeight((todo.text:GetStringHeight() or 16) + 38)
    if not CQ.PlaceSaved(todo) then                         -- pas déplacé : sous la fenêtre de quête
        todo:ClearAllPoints()
        todo:SetPoint("TOPLEFT", QuestFrame, "BOTTOMLEFT", 0, 0)
    end
    todo:Show()
end

local function HookReading()
    if not QuestFrame then return end
    QuestFrame:HookScript("OnShow", function() safe("lecture", ReadOn) end)
    QuestFrame:HookScript("OnHide", function() todo:Hide() safe("lecture", ReadOff) end)
end

------------------------------------------------------------------ copier une quête pour Claude
-- Boîte de texte déjà sélectionnée : Ctrl+C, puis le petit programme « ChillQuest Claude » (PC)
-- détecte le texte copié (il commence par [ChillQuest]) et affiche la réponse. Rien n'est envoyé
-- depuis le jeu.
local copyFrame = CreateFrame("Frame", "ChillQuestCopy", UIParent)
copyFrame:SetSize(520, 250)
copyFrame:SetPoint("CENTER")
copyFrame:SetFrameStrata("FULLSCREEN_DIALOG")
copyFrame:EnableMouse(true)
CQ.Movable(copyFrame, "copy")
copyFrame.bg = copyFrame:CreateTexture(nil, "BACKGROUND")
copyFrame.bg:SetAllPoints()
copyFrame.bg:SetColorTexture(0, 0, 0, 0.9)
copyFrame.title = copyFrame:CreateFontString(nil, "OVERLAY")
copyFrame.title:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
copyFrame.title:SetPoint("TOP", 0, -8)
SetL(copyFrame.title, "Ctrl+C pour copier le texte de la quête (Échap = fermer)",
    "Ctrl+C to copy the quest text (Esc = close)")
copyFrame.edit = CreateFrame("EditBox", nil, copyFrame)
copyFrame.edit:SetMultiLine(true)
copyFrame.edit:SetAutoFocus(true)
copyFrame.edit:SetFont(STANDARD_TEXT_FONT, 12, "")
copyFrame.edit:SetPoint("TOPLEFT", 12, -30)
copyFrame.edit:SetPoint("BOTTOMRIGHT", -12, 12)
copyFrame.edit:SetTextColor(1, 1, 1)
copyFrame.title:SetTextColor(1, 0.82, 0)
copyFrame:Hide()
CQ.Skin(copyFrame, true)
table.insert(UISpecialFrames, "ChillQuestCopy")          -- Échap ferme la fenêtre

local copyOrig = ""
copyFrame.edit:SetScript("OnEscapePressed", function() copyFrame:Hide() end)
copyFrame.edit:SetScript("OnTextChanged", function(self, user)
    if user and self:GetText() ~= copyOrig then          -- lecture seule : on remet le texte
        self:SetText(copyOrig)
        self:HighlightText()
    end
end)
copyFrame.edit:SetScript("OnKeyUp", function(_, key)
    if key == "C" and IsControlKeyDown() then
        copyFrame:Hide()
        Print(T("Copié ! Colle-le où tu veux (Ctrl+V).", "Copied! Paste it wherever you like (Ctrl+V)."))
    end
end)

local function PlayerWhere()
    local parts = {}
    local zone, sub = GetRealZoneText and GetRealZoneText() or "", GetSubZoneText and GetSubZoneText() or ""
    if zone ~= "" then parts[#parts + 1] = zone end
    if sub ~= "" and sub ~= zone then parts[#parts + 1] = sub end
    local s = table.concat(parts, " / ")
    if C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition then
        local ok, map = pcall(C_Map.GetBestMapForUnit, "player")
        if ok and map then
            local ok2, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
            if ok2 and pos and pos.GetXY then
                local x, y = pos:GetXY()
                if x and y and (x > 0 or y > 0) then s = s .. string.format(" (%.1f, %.1f)", x * 100, y * 100) end
            end
        end
    end
    return s
end

local function BuildQuestText(question)
    local lines = { "[ChillQuest]" }
    local function add(label, v) if v and v ~= "" then lines[#lines + 1] = label .. v end end
    local dialogOpen = QuestFrame and QuestFrame:IsShown() and GetTitleText and GetTitleText() ~= ""
    if dialogOpen then
        add(T("Quête (fenêtre du PNJ) : ", "Quest (NPC window): "), GetTitleText())
        add(T("Texte : ", "Text: "), GetQuestText and GetQuestText())
        add(T("Objectif : ", "Objective: "), GetObjectiveText and GetObjectiveText())
    else
        -- d'abord la quête regardée dans le journal ouvert, sinon celle du bouton « prochaine quête »
        local q = ViewedLogQuest() or candidates[candIdx]
        if not q then return nil end
        add(T("Quête : ", "Quest: "), q.title)
        add(T("Zone de la quête : ", "Quest zone: "), q.zone)
        lines[#lines + 1] = T("État : ", "Status: ")
            .. (q.ready and T("objectifs terminés, à rendre", "objectives complete, ready to turn in") or T("en cours", "in progress"))
        add("", ChainText(q.id))
        local desc, obj = QuestLogText(q.id)
        add(T("Description : ", "Description: "), desc)
        add(T("Quoi faire (texte du journal) : ", "What to do (quest log text): "), obj)
        local objs = Objectives(q.id)
        if #objs > 0 then
            lines[#lines + 1] = T("Objectifs :", "Objectives:")
            for _, o in ipairs(objs) do
                lines[#lines + 1] = "- " .. o.text .. (o.done and T(" (fait)", " (done)") or "")
            end
        end
    end
    add(T("Position du joueur : ", "Player position: "), PlayerWhere())
    local lvl, class = UnitLevel and UnitLevel("player"), UnitClass and select(1, UnitClass("player"))
    if lvl then add(T("Joueur : ", "Player: "), string.format(T("niveau %d %s", "level %d %s"), lvl, class or "")) end
    add(T("Question : ", "Question: "), (question and question ~= "") and question or nil)
    return table.concat(lines, "\n")
end

-- boîte de copie pour n'importe quel texte (ex. l'arbre de talents) ; fr/en : son titre (nil : celui des quêtes)
local function ShowText(txt, fr, en)
    if fr then
        copyFrame.title:SetText(T(fr, en))
    else
        copyFrame.title:SetText(T("Ctrl+C pour copier le texte de la quête (Échap = fermer)",
            "Ctrl+C to copy the quest text (Esc = close)"))
    end
    copyOrig = txt
    -- Pas de CopyToClipboard : cette fonction est protégée. Un addon qui l'appelle déclenche
    -- ADDON_ACTION_FORBIDDEN (vu dans BugGrabber le 18/12/2026, 16 fois) et rien n'est copié. La boîte s'ouvre,
    -- texte déjà sélectionné : Ctrl+C.
    copyFrame.edit:SetText(txt)
    copyFrame:Show()
    copyFrame.edit:SetFocus()
    copyFrame.edit:HighlightText()
end

local function ShowCopy(question)
    local txt = BuildQuestText(question)
    if not txt then
        Print(T("Aucune quête à copier (ouvre une quête chez un PNJ ou prends-en une).",
                "No quest to copy (open a quest at an NPC or pick one up)."))
        return
    end
    ShowText(txt)
end

------------------------------------------------------------------ événements
-- Le journal envoie QUEST_LOG_UPDATE en rafales (chaque objectif, chaque butin de quête, parfois plusieurs
-- fois par seconde) : on regroupe, le bouton et le parcours sont refaits une seule fois, 0,2 s après.
-- Le journal n'est lu qu'une fois : les autres modules abonnés (mobs de quête) reçoivent la même lecture.
local refreshPending = false
local burstListeners = {}
local function AfterLogBurst(fn) burstListeners[#burstListeners + 1] = fn end

local function RefreshAfterBurst()
    refreshPending = false
    if not DB then return end
    local list = ScanLog()
    safe("prochaine", RefreshNext, list)
    safe("parcours", SyncWaypoint)
    for i = 1, #burstListeners do safe("journal", burstListeners[i], list) end
end
local function RefreshSoon()
    if refreshPending then return end
    refreshPending = true
    C_Timer.After(0.2, RefreshAfterBurst)
end

-- Quête prête à rendre (suggestion du 20/12) : quand le dernier objectif d'une quête est rempli, un
-- grand message, une ligne dans le tchat et un petit son ; la flèche part vers celui qui la reprend
-- (réglable). La première lecture du journal (connexion, /reload) ne dit rien : seulement ce qui
-- change pendant qu'on joue.
local wasReady, readySeeded = {}, false
AfterLogBurst(function(list)
    local now = {}
    for _, q in ipairs(list) do now[q.id] = q end
    if readySeeded and DB.questReady ~= false then
        for id, q in pairs(now) do
            if q.ready and wasReady[id] == false then
                Toast("|cff55ff55" .. T("Quête terminée !", "Quest complete!") .. "|r\n" .. q.title)
                Print(string.format(T("|cff55ff55Quête prête à rendre :|r %s", "|cff55ff55Quest ready to turn in:|r %s"), q.title))
                if DB.sound and DB.questReadySound ~= false and PlaySound then
                    pcall(PlaySound, (SOUNDKIT and SOUNDKIT.UI_QUEST_ROLLING_FORWARD_01) or 618, "Master")
                end
                if DB.questReadyArrow ~= false then pcall(SetWaypoint, { id = id, title = q.title }) end
                if CQ.OfferNext then safe("suite", CQ.OfferNext, id) end
            end
        end
    end
    wasReady = {}
    for id, q in pairs(now) do wasReady[id] = q.ready end
    readySeeded = true
end)

On("PLAYER_LOGIN", function()
    ApplyNext()
    HookReading()
    C_Timer.NewTicker(3, function() if DB then safe("prochaine", RefreshNext) end end)
    C_Timer.NewTicker(0.5, function() safe("distance quete", UpdateQuestDist) end)
end)

On("PLAYER_ENTERING_WORLD", function()
    if not DB then return end
    local z = GetRealZoneText and GetRealZoneText() or ""
    if (not lastZone or lastZone == "") and z ~= "" then lastZone = z end
end)

On("ZONE_CHANGED_NEW_AREA", function()
    if not DB then return end
    local z = GetRealZoneText and GetRealZoneText() or ""
    if z == "" then return end
    safe("rappel", CheckLeave, z)
    lastZone = z
    RefreshNext()
end)

On("QUEST_ACCEPTED", function(a, b)
    if not DB then return end
    local questID = b or a
    if DB.chains and questID then
        C_Timer.After(0.6, function()
            local t = ChainText(questID)
            if t then Print(t) end
        end)
    end
    if questID then
        C_Timer.After(0.8, function()
            local objs = Objectives(questID)
            if #objs > 0 then
                Print(T("À faire :", "To do:"))
                for _, o in ipairs(objs) do Print("  " .. ObjLine(o)) end
            end
        end)
    end
    RefreshSoon()
end)

On("QUEST_DETAIL", function() ShowTodo() end)
On("QUEST_PROGRESS", function() todo:Hide() end)
On("QUEST_COMPLETE", function() todo:Hide() end)
On("QUEST_FINISHED", function() todo:Hide() end)

-- quête suivie n'importe où (tracker Blizzard, Questie...) : parcours TomTom si l'option est active
On("SUPER_TRACKING_CHANGED", function()
    if not (DB and DB.auto and C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID) then return end
    local id = C_SuperTrack.GetSuperTrackedQuestID()
    if not id or id == 0 then return end
    local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id) or "?"
    local announce = lastTarget ~= id             -- le message une seule fois par quête
    -- pas de « déjà fait » ici : si la flèche est partie ailleurs entre-temps, elle revient sur la quête suivie
    -- (SetWaypoint ne refait rien quand tout est déjà en place)
    local ok = SetWaypoint({ id = id, title = title })
    if ok and announce then RouteSay(T("Parcours TomTom vers : ", "TomTom route to: ") .. "|cffffd100" .. title .. "|r") end
end)

On("QUEST_TURNED_IN", RefreshSoon)
On("QUEST_LOG_UPDATE", function() if DB then RefreshSoon() end end)

-- langue changée en jeu : le bouton est réécrit tout de suite
CQ.OnLanguage(function()
    shownL2 = nil
    if DB then RefreshNext() end
end)

------------------------------------------------------------------ ce que les autres fichiers utilisent
CQ.ApplyNext, CQ.RefreshNext, CQ.PrintReady, CQ.PrintChains = ApplyNext, RefreshNext, PrintReady, PrintChains
CQ.PrintQuestDetails, CQ.ShowCopy, CQ.SetWaypoint = PrintQuestDetails, ShowCopy, SetWaypoint
CQ.ScanLog, CQ.AfterLogBurst, CQ.ShowText = ScanLog, AfterLogBurst, ShowText
CQ.CurrentQuest = function() return candidates[candIdx] end
CQ.ReadyCount = function() return #ReadyInZone(nil) end
-- quête dont la flèche TomTom est en cours (pour la remettre après la mort)
CQ.WaypointQuest = function() return wp.questID or lastTarget end
CQ.PointToQuest = function(id, quiet)         -- flèche vers une quête (clic droit dans le suivi)
    local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id)
    local ok, why = SetWaypoint({ id = id, title = title })
    if not ok and why and not quiet then Print(why) end
    return ok
end
CQ.ChainInfo = ChainInfo

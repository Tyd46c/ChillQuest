-- ChillQuest : confort pour le "chill quest"
-- 1) rappel des quetes terminees non rendues en quittant une zone
-- 2) etape de chaine de quetes (si le client fournit les donnees)
-- 3) bilan de session cosy
-- 4) bouton "prochaine quete"
-- 5) mode lecture des textes de quete
-- 6) horloge en gros + temps de jeu

local ADDON = ...
local DB

------------------------------------------------------------------ utilitaires
local defaults = {
    clock  = { shown = true, locked = false, h24 = true, scale = 1, point = "TOP", x = 0, y = -24 },
    nextq  = { shown = true, point = "TOP", x = 0, y = -110 },
    read   = { enabled = true, scale = 1.25, dim = 0.55 },
    range  = { shown = true, point = "CENTER", x = 0, y = -150 },
    recipes = { shown = true, size = 12, alpha = 0.8 },
    nextLine = true,    -- bouton sablier avec niveau + prix du prochain lot (clic droit : version courte)
    corpse = true,      -- mort : la fleche TomTom guide vers le corps (false = desactive)
    corpseUi = { point = "CENTER", x = 0, y = 120 },
    -- fleche au sol sous le personnage (/chill fleche) : hauteur et taille au zoom de reference ;
    -- mode "fixe" = boussole en bas de l'ecran, au-dessus des barres d'action (fx/fy : depuis le bas, au milieu)
    arrowFeet = { on = false, y = -62, size = 46, v = 2, mode = "sol", fx = 0, fy = 190, fsize = 34 },
    nextLevels = 3,     -- infobulle du sablier : 1 = prochain niveau seulement, 3 = trois prochains (Maj + clic)
    remind = true,
    chains = true,
    sound  = true,
    auto   = false,   -- parcours TomTom automatique des qu'une quete est suivie (n'importe ou)
}

local function merge(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            merge(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

-- Fil de messages a l'ecran : les messages de ChillQuest y apparaissent (meme si le tchat de WoW est cache),
-- restent ~15 s puis s'effacent. Ils vont aussi dans le tchat.
local feed = CreateFrame("ScrollingMessageFrame", "ChillQuestFeed", UIParent)
feed:SetSize(560, 200)
feed:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 24, 230)
feed:SetFrameStrata("MEDIUM")
feed:SetFontObject(GameFontNormal)
feed:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
feed:SetJustifyH("LEFT")
feed:SetMaxLines(60)
feed:SetFading(true)
feed:SetTimeVisible(15)
feed:SetFadeDuration(3)
feed:EnableMouse(false)
feed:EnableMouseWheel(false)

local function Print(msg)
    local line = "|cff66ccffChillQuest|r " .. tostring(msg)
    -- tchat de WoW visible : on ecrit dedans seulement (sinon les deux textes se superposent) ;
    -- tchat cache (/tc) : on utilise la bande de messages flottante
    local okv, vis = pcall(function() return DEFAULT_CHAT_FRAME:IsVisible() end)
    if not (okv and vis) then pcall(feed.AddMessage, feed, line) end
    DEFAULT_CHAT_FRAME:AddMessage(line)
end

local errShown = {}
local function safe(name, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and not errShown[name] then
        errShown[name] = true
        Print("|cffff5555erreur (" .. name .. ")|r " .. tostring(err))
    end
    return ok
end

local function FmtDur(sec)
    sec = math.max(0, math.floor(sec or 0))
    local d = math.floor(sec / 86400)
    local h = math.floor((sec % 86400) / 3600)
    local m = math.floor((sec % 3600) / 60)
    if d > 0 then return string.format("%dj %dh", d, h) end
    if h > 0 then return string.format("%dh%02d", h, m) end
    return string.format("%d min", m)
end

local function Money(c)
    local sign = c < 0 and "-" or "+"
    c = math.abs(c)
    if GetCoinTextureString then
        return sign .. GetCoinTextureString(c)
    end
    return string.format("%s%dg %ds %dc", sign, c / 10000, (c % 10000) / 100, c % 100)
end

------------------------------------------------------------------ journal de quetes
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
                table.insert(list, { id = id, title = info.title or "?", zone = header or "?", ready = ready and true or false })
            end
        end
    end
    return list
end

------------------------------------------------------------------ message flottant (toast)
local toast = CreateFrame("Frame", nil, UIParent)
toast:SetSize(640, 70)
toast:SetPoint("TOP", UIParent, "TOP", 0, -200)
toast:SetFrameStrata("HIGH")
toast.text = toast:CreateFontString(nil, "OVERLAY")
toast.bg = toast:CreateTexture(nil, "BACKGROUND")   -- fond sombre pour bien le voir
toast.bg:SetPoint("TOPLEFT", -12, 10)
toast.bg:SetPoint("BOTTOMRIGHT", 12, -10)
toast.bg:SetColorTexture(0, 0, 0, 0.6)
toast.text:SetFont(STANDARD_TEXT_FONT, 24, "OUTLINE")
toast.text:SetPoint("CENTER")
toast.text:SetJustifyH("CENTER")
toast:Hide()
local toastToken = 0

local function Toast(msg)
    toastToken = toastToken + 1
    local mine = toastToken
    toast.text:SetText(msg)
    toast:SetAlpha(1)
    toast:Show()
    if C_Timer and C_Timer.After then
        C_Timer.After(10, function()
            if mine == toastToken then
                if UIFrameFadeOut then UIFrameFadeOut(toast, 1.5, 1, 0) end
                C_Timer.After(1.6, function() if mine == toastToken then toast:Hide() end end)
            end
        end)
    end
end

------------------------------------------------------------------ 1) quetes a rendre
local lastZone

local function ReadyInZone(zone)
    local out = {}
    for _, q in ipairs(ScanLog()) do
        if q.ready and (not zone or q.zone == zone) then table.insert(out, q) end
    end
    return out
end

local function CheckLeave(newZone)
    if not DB.remind or not lastZone or lastZone == "" or newZone == lastZone then return end
    local ready = ReadyInZone(lastZone)
    if #ready == 0 then return end
    local names = {}
    for i, q in ipairs(ready) do
        if i <= 3 then table.insert(names, q.title) end
    end
    local more = #ready > 3 and (" +" .. (#ready - 3)) or ""
    local msg = string.format("Tu quittes %s avec %d quete(s) a rendre :\n|cffffd100%s|r%s",
        lastZone, #ready, table.concat(names, ", "), more)
    Toast(msg)
    Print(msg:gsub("\n", " "))
    if DB.sound and PlaySound and SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE then
        PlaySound(SOUNDKIT.IG_QUEST_LIST_COMPLETE)
    end
end

local function PrintReady()
    local ready = ReadyInZone(nil)
    if #ready == 0 then Print("Aucune quete a rendre. Tout est en ordre !") return end
    Print(#ready .. " quete(s) a rendre :")
    for _, q in ipairs(ready) do
        Print(string.format("  - %s |cff999999(%s)|r", q.title, q.zone))
    end
end

------------------------------------------------------------------ 2) chaines de quetes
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
        return string.format("Chaine \"%s\" : etape %d sur %d", name, i, n)
    end
    return string.format("Chaine \"%s\" (%d quetes)", name, n)
end

-- objectifs d'une quete : { {text=, done=}, ... }
local function Objectives(questID)
    local out = {}
    if C_QuestLog and C_QuestLog.GetQuestObjectives then
        local ok, objs = pcall(C_QuestLog.GetQuestObjectives, questID)
        if ok and type(objs) == "table" then
            for _, o in ipairs(objs) do
                if o.text and o.text ~= "" then
                    table.insert(out, { text = o.text, done = o.finished and true or false })
                end
            end
        end
    end
    return out
end

local function ObjLine(o)
    return (o.done and "|cff55ff55[ok]|r " or "|cffffd100[ ]|r ") .. o.text
end

-- texte "quoi faire" de la quete (resume des objectifs ecrit par le jeu)
local function ObjectiveSummary(questID)
    if not (GetQuestLogQuestText and C_QuestLog.GetLogIndexForQuestID) then return nil end
    local idx = C_QuestLog.GetLogIndexForQuestID(questID)
    if not idx then return nil end
    local ok, _, obj = pcall(GetQuestLogQuestText, idx)
    if ok and type(obj) == "string" and obj ~= "" then return obj end
end

local function PrintChains()
    local any = false
    for _, q in ipairs(ScanLog()) do
        local t = ChainText(q.id)
        if t then
            any = true
            Print(string.format("%s : %s", q.title, t))
        end
    end
    if not any then
        Print("Aucune chaine detectee (ou donnees de chaines indisponibles sur ce client).")
    end
end

------------------------------------------------------------------ 3) bilan de session
local S = {
    start = time(), xp = 0, questXP = 0, levels = 0, quests = 0,
    zones = {}, zoneList = {}, best = nil, bestQ = -1, startMoney = 0,
    lastXP = 0, lastMax = 1,
}

local function NoteZone()
    local z = GetRealZoneText and GetRealZoneText() or ""
    if z ~= "" and not S.zones[z] then
        S.zones[z] = true
        table.insert(S.zoneList, z)
    end
end

local function SummaryLines(s, dur, money)
    local lines = {}
    table.insert(lines, "Duree : " .. FmtDur(dur))
    local perH = dur > 60 and math.floor(s.xp / (dur / 3600)) or 0
    table.insert(lines, string.format("XP gagnee : %d (dont quetes : %d)%s", s.xp, s.questXP,
        perH > 0 and string.format(" ~ %d/h", perH) or ""))
    table.insert(lines, "Niveaux gagnes : " .. s.levels)
    table.insert(lines, "Quetes rendues : " .. s.quests)
    table.insert(lines, "Argent : " .. Money(money or 0))
    if s.zoneList and #s.zoneList > 0 then
        table.insert(lines, "Zones visitees : " .. table.concat(s.zoneList, ", "))
    end
    if s.best then table.insert(lines, "Meilleur objet : " .. s.best) end
    return lines
end

local function PrintSummary(which)
    if which == "dernier" or which == "last" then
        local l = DB.last
        if not l then Print("Pas encore de session precedente enregistree.") return end
        Print("Derniere session (" .. date("%d/%m %H:%M", l.t) .. ") :")
        for _, ln in ipairs(SummaryLines(l, l.dur, l.money)) do Print("  " .. ln) end
        return
    end
    Print("Bilan de la session en cours :")
    local dur = time() - S.start
    for _, ln in ipairs(SummaryLines(S, dur, GetMoney() - S.startMoney)) do Print("  " .. ln) end
end

local lootPatterns = {}
local function BuildLootPatterns()
    for _, g in ipairs({ LOOT_ITEM_SELF, LOOT_ITEM_PUSHED_SELF, LOOT_ITEM_SELF_MULTIPLE, LOOT_ITEM_PUSHED_SELF_MULTIPLE }) do
        if g then
            local p = g:gsub("([%^%$%(%)%.%[%]%*%+%-%?%%])", "%%%1")
            p = p:gsub("%%%%s", "(.+)"):gsub("%%%%d", "%%d+")
            table.insert(lootPatterns, "^" .. p .. "$")
        end
    end
end

local function OnLoot(msg)
    for _, p in ipairs(lootPatterns) do
        local link = msg:match(p)
        if link then
            link = link:match("(|c.-|h|r)") or link
            local q = select(3, GetItemInfo(link)) or 0
            if q > S.bestQ then S.bestQ, S.best = q, link end
            return
        end
    end
end

------------------------------------------------------------------ 6) temps de jeu + horloge
local played = { total = nil, level = nil, at = nil }

local function RequestPlayed()
    if not RequestTimePlayed then return end
    local frames = {}
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local f = _G["ChatFrame" .. i]
        if f and f.IsEventRegistered and f:IsEventRegistered("TIME_PLAYED_MSG") then
            f:UnregisterEvent("TIME_PLAYED_MSG")
            table.insert(frames, f)
        end
    end
    RequestTimePlayed()
    C_Timer.After(3, function()
        for _, f in ipairs(frames) do f:RegisterEvent("TIME_PLAYED_MSG") end
    end)
end

local function PlayedNow()
    if not played.total then return nil, nil end
    local e = GetTime() - played.at
    return played.total + e, played.level + e
end

local clock = CreateFrame("Frame", "ChillQuestClock", UIParent)
clock:SetSize(230, 64)
clock:SetFrameStrata("MEDIUM")
clock:SetClampedToScreen(true)
clock:SetMovable(true)
clock:EnableMouse(true)
clock:RegisterForDrag("LeftButton")
clock.bg = clock:CreateTexture(nil, "BACKGROUND")
clock.bg:SetAllPoints()
clock.bg:SetColorTexture(0, 0, 0, 0.35)
clock.time = clock:CreateFontString(nil, "OVERLAY")
clock.time:SetFont(STANDARD_TEXT_FONT, 32, "OUTLINE")
clock.time:SetPoint("TOP", 0, -6)
clock.sub = clock:CreateFontString(nil, "OVERLAY")
clock.sub:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
clock.sub:SetPoint("BOTTOM", 0, 6)
clock.sub:SetTextColor(0.85, 0.85, 0.85)

local function SavePos(frame, store)
    local p, _, _, x, y = frame:GetPoint(1)
    store.point, store.x, store.y = p, x, y
end

local function ApplyPos(frame, store)
    frame:ClearAllPoints()
    frame:SetPoint(store.point or "TOP", UIParent, store.point or "TOP", store.x or 0, store.y or 0)
end

clock:SetScript("OnDragStart", function(self)
    if not DB.clock.locked then self:StartMoving() end
end)
clock:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    SavePos(self, DB.clock)
end)
clock:SetScript("OnMouseUp", function(_, btn)
    if btn == "RightButton" then
        DB.clock.h24 = not DB.clock.h24
    end
end)
clock:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("ChillQuest - Horloge", 0.4, 0.8, 1)
    local sh, sm = GetGameTime()
    GameTooltip:AddDoubleLine("Heure du royaume", string.format("%02d:%02d", sh, sm), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("Session", FmtDur(time() - S.start), 1, 1, 1, 1, 1, 1)
    local t, l = PlayedNow()
    if t then
        GameTooltip:AddDoubleLine("Temps de jeu total", FmtDur(t), 1, 1, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine("Temps de jeu ce niveau", FmtDur(l), 1, 1, 1, 1, 1, 1)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Clic droit : 12h / 24h", 0.6, 0.6, 0.6)
    GameTooltip:AddLine("Glisser : deplacer (/chill verrou)", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
clock:SetScript("OnLeave", function() GameTooltip:Hide() end)

local acc = 0
clock:SetScript("OnUpdate", function(self, el)
    acc = acc + el
    if acc < 0.5 then return end
    acc = 0
    if DB.clock.h24 then
        self.time:SetText(date("%H:%M"))
    else
        self.time:SetText((date("%I:%M %p"):gsub("^0", "")))
    end
    local t = PlayedNow()
    self.sub:SetText("Session " .. FmtDur(time() - S.start) .. (t and ("   |   Total " .. FmtDur(t)) or ""))
end)

local function ApplyClock()
    ApplyPos(clock, DB.clock)
    clock:SetScale(DB.clock.scale or 1)
    clock:SetShown(DB.clock.shown)
end

------------------------------------------------------------------ 4) prochaine quete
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
local DistanceFallback            -- definie plus bas (distance reelle d'une quete d'une autre zone)
local shownQ, qLastD, qTrend, qTrendFor

-- ligne 2 : zone, distance en m, mot parlant (couleur) et tendance (plus pres / plus loin)
local function QuestLine(q)
    local txt = q.zone or ""
    local d = q.dist
    if d then
        local word, col
        if d <= 40 then word, col = "sur place", "55ff55"
        elseif d <= 100 then word, col = "tout pres", "aaff44"
        elseif d <= 250 then word, col = "tu approches", "ffff44"
        elseif d <= 600 then word, col = "loin", "ff9933"
        else word, col = "tres loin", "ff5555" end
        if qTrendFor ~= q.id then qLastD, qTrend, qTrendFor = nil, nil, q.id end
        if qLastD and math.abs(d - qLastD) >= 3 then
            qTrend = d < qLastD and "|cff55ff55plus pres|r" or "|cffff7777plus loin|r"
        end
        if not qLastD or math.abs(d - qLastD) >= 3 then qLastD = d end
        txt = string.format("%s - |cff%s%d m %s|r %s", txt, col, math.floor(d + 0.5), word, qTrend or "")
    end
    nextBtn.l2:SetText(txt .. string.format("   (%d/%d)", candIdx, #candidates))
end

-- distance d'une quete : celle du jeu (zone courante), sinon calculee d'apres son lieu (autre zone du continent)
local function QuestDist(q)
    local d = C_QuestLog.GetDistanceSqToQuest and C_QuestLog.GetDistanceSqToQuest(q.id)
    if d then return math.sqrt(d) end
    return DistanceFallback and DistanceFallback(q) or nil
end

local function UpdateQuestDist()       -- rafraichissement rapide : seulement la ligne de distance
    if not (DB and shownQ and nextBtn:IsShown()) then return end
    shownQ.dist = QuestDist(shownQ)
    QuestLine(shownQ)
end

local function RefreshNext()
    if not DB or not DB.nextq.shown then nextBtn:Hide() return end
    local list = ScanLog()
    for _, q in ipairs(list) do
        local d = C_QuestLog.GetDistanceSqToQuest and C_QuestLog.GetDistanceSqToQuest(q.id)
        q.dist = d and math.sqrt(d) or nil
        q.key = (d or 1e12) * (q.ready and 0.5 or 1)
    end
    shownQ = nil
    table.sort(list, function(a, b) return a.key < b.key end)
    candidates = list
    if candIdx > #candidates then candIdx = 1 end
    local q = candidates[candIdx]
    if not q then
        nextBtn.l1:SetText("Aucune quete en cours")
        nextBtn.l1:SetTextColor(0.7, 0.7, 0.7)
        nextBtn.l2:SetText("Va en prendre une !")
        nextBtn.l3:SetText("")
        nextBtn:Show()
        return
    end
    -- ligne "quoi faire" : premier objectif non termine
    local todo
    if q.ready then
        todo = "Objectifs termines : va la rendre !"
    else
        for _, o in ipairs(Objectives(q.id)) do
            if not o.done then todo = o.text break end
        end
    end
    nextBtn.l3:SetText(todo or "")
    if q.ready then
        nextBtn.l1:SetText("A rendre : " .. q.title)
        nextBtn.l1:SetTextColor(1, 0.82, 0)
    else
        nextBtn.l1:SetText("Prochaine : " .. q.title)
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
------------------------------------------------------------------ TomTom : parcours vers la quete
local wp = {}   -- notre waypoint : uid, questID, mapID, x, y

local function TomTomOK()
    return TomTom ~= nil and TomTom.AddWaypoint ~= nil
end

------------------------------------------------------------------ fleche au sol, sous le personnage
-- Un addon ne peut pas dessiner dans le monde en 3D, seulement sur l'ecran. Mais le personnage est toujours
-- au milieu de l'ecran : on dessine sous ses pieds un anneau "couche" (une ellipse : un cercle au sol vu
-- par la camera) et, sur cet anneau, la fleche vue de dessus de TomTom, aplatie de la meme facon, du cote
-- ou il faut aller. L'ensemble suit le zoom de la camera, et les clics passent au travers.
-- La cible, la direction et la distance viennent des fonctions publiques de TomTom : la fleche au sol
-- montre exactement ce que montrerait la fleche de TomTom, dont elle prend la place.
-- Le jeu ne dit pas ou est le personnage a l'ecran quand la camera s'incline : l'anneau colle aux pieds
-- a l'angle habituel seulement. Deuxieme mode, "fixe" : la meme fleche en vraie boussole (un cercle) a une
-- place fixe de l'ecran, au-dessus des barres d'action ; elle ne depend ni du zoom ni de l'angle.
-- (Bloc "do ... end" : ses variables restent internes. Lua 5.1 limite le fichier a 200 variables
-- de premier niveau, et ChillQuest en est tout pres.)
local ApplyGroundArrow, GroundCommand
do
local GROUND_K = 0.42             -- aplatissement : la camera regarde le sol en biais
local GROUND_DOTS = 32
local GROUND_IMG = "Interface\\AddOns\\TomTom\\Images\\Modern\\ArrowNavTopDownColour"
local groundTarget, groundHooked, groundResolver, groundRingR, groundRingK, groundArrived
local groundTuning = false        -- panneau de reglage ouvert : la fleche se montre meme sans destination
local groundDragging = false      -- la boussole est glissee a la souris : on ne la replace pas
local groundMouse = false         -- la boussole capte la souris (seulement pendant le reglage, en mode fixe)

local ground = CreateFrame("Frame", "ChillQuestGroundArrow", UIParent)
ground:SetSize(10, 10)
ground:SetFrameStrata("BACKGROUND")
ground:EnableMouse(false)
ground:SetMovable(true)
ground:SetClampedToScreen(true)
ground:RegisterForDrag("LeftButton")
ground:Hide()
ground.dots = {}
for i = 1, GROUND_DOTS do
    ground.dots[i] = ground:CreateTexture(nil, "BACKGROUND")
end
ground.arrow = ground:CreateTexture(nil, "ARTWORK")
ground.dist = ground:CreateFontString(nil, "OVERLAY")
ground.dist:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")

-- La fleche habituelle de TomTom ne disparait pas vraiment : on la confie a un parent invisible. TomTom
-- continue ainsi tout son travail (arrivee, point suivant le plus proche...) sans qu'elle se voie ni
-- capte les clics. On la lui rend telle quelle quand la fleche au sol est coupee.
local tomtomHider = CreateFrame("Frame", nil, UIParent)
tomtomHider:SetAlpha(0)

local function SetTomTomArrowHidden(hide)
    local a = _G.TomTomCrazyArrow
    if not a then return end
    if hide then
        if a:GetParent() ~= tomtomHider then a:SetParent(tomtomHider) end
        a:EnableMouse(false)
    elseif a:GetParent() == tomtomHider then
        a:SetParent(UIParent)
        if TomTom and TomTom.ShowHideCrazyArrow then pcall(TomTom.ShowHideCrazyArrow, TomTom) end
    end
end

-- s'abonne aux changements de cible de la fleche TomTom (une seule fois)
local function GroundHook()
    if groundHooked or not (TomTom and TomTom.RegisterCallback) then return end
    groundHooked = true
    pcall(TomTom.RegisterCallback, "ChillQuest", "ArrowTargetChanged", function(_, uid) groundTarget = uid end)
    pcall(TomTom.RegisterCallback, "ChillQuest", "ArrowSettingsApplied", function()
        if DB and DB.arrowFeet and DB.arrowFeet.on then SetTomTomArrowHidden(true) end
    end)
    local p = TomTom.private                       -- cible deja posee avant nous (points sauvegardes...)
    if p and p.GetCrazyArrowTarget then
        local ok, uid = pcall(p.GetCrazyArrowTarget)
        if ok and uid then groundTarget = uid end
    end
    if TomTom.GetSpriteRotateTexCoordsResolver then
        local ok, fn = pcall(TomTom.GetSpriteRotateTexCoordsResolver, TomTom, 2304, 3072, 256, 256, 9, 12)
        if ok and type(fn) == "function" then groundResolver = fn end
    end
    -- TomTom recent : sa fleche vue de dessus ; sinon, la fleche de la minicarte du jeu
    ground.arrow:SetTexture(groundResolver and GROUND_IMG or "Interface\\Minimap\\MinimapArrow")
end

local function GroundDistText(yards)
    local m = yards * 0.9144
    if m >= 1000 then return (string.format("%.1f km", m / 1000):gsub("%.", ",")) end
    return string.format("%d m", math.floor(m + 0.5))
end

-- facteur de taille selon le zoom de la camera (1 = zoom du reglage) ; nil = vue a la premiere personne
local function GroundZoomFactor()
    local z = GetCameraZoom and tonumber(GetCameraZoom())
    if not z then return 1 end
    if z < 1 then return nil end
    local f = (DB.arrowFeet.zoom or z) / z
    if f < 0.45 then f = 0.45 elseif f > 2 then f = 2 end
    return f
end

local function UpdateGround()
    local af = DB and DB.arrowFeet
    if not (af and af.on and TomTom and TomTom.GetDistanceToWaypoint) then
        ground:Hide()
        return
    end
    local dist, dir
    local facing = GetPlayerFacing and GetPlayerFacing()
    if groundTarget and type(facing) == "number" then
        local okD, d = pcall(TomTom.GetDistanceToWaypoint, TomTom, groundTarget)
        local okA, a = pcall(TomTom.GetDirectionToWaypoint, TomTom, groundTarget)
        if okD and okA and type(d) == "number" and type(a) == "number" then dist, dir = d, a end
    end
    -- pendant le reglage, sans destination : la fleche se montre quand meme, droit devant
    local demo = (not dist) and groundTuning
    if demo then dir, facing = 0, 0 end
    -- mode "fixe" (boussole) : un vrai cercle a une place fixe de l'ecran, sans zoom ;
    -- mode "sol" : l'ellipse sous les pieds, qui suit le zoom de la camera
    local fixed = af.mode == "fixe"
    local f = fixed and 1 or GroundZoomFactor()
    local K = fixed and 1 or GROUND_K
    -- pas de destination, autre continent, donjon (le jeu cache la position), vue a la premiere personne (sol)
    if not ((dist or demo) and f) then
        ground:Hide()
        return
    end
    -- la boussole ne capte la souris que pendant le reglage (pour la glisser) : sinon les clics passent au travers
    local wantMouse = (groundTuning and fixed) and true or false
    if wantMouse ~= groundMouse then
        groundMouse = wantMouse
        ground:EnableMouse(wantMouse)
    end
    local R = (fixed and (af.fsize or 34) or (af.size or 46)) * f
    if not groundDragging then                         -- pendant un glisser, c'est la souris qui place le cadre
        ground:ClearAllPoints()
        if fixed then
            ground:SetPoint("CENTER", UIParent, "BOTTOM", af.fx or 0, af.fy or 190)
        else
            ground:SetPoint("CENTER", UIParent, "CENTER", 0, (af.y or -62) * f)
        end
    end

    local arrival = 10
    local okP, prof = pcall(function() return TomTom.db.profile.arrow.arrival end)
    if okP and type(prof) == "number" then arrival = prof end
    local arrived = (not demo) and dist <= arrival

    -- l'anneau : ne bouge qu'avec le zoom (ou le mode) ; au sol, points du fond plus petits et plus pales
    -- (profondeur) ; vert et pulsant a l'arrivee
    if groundRingR ~= R or groundRingK ~= K or arrived or groundArrived ~= arrived then
        local pulse = arrived and (0.55 + 0.45 * math.sin(GetTime() * 6)) or 1
        local moved = groundRingR ~= R or groundRingK ~= K
        for i, t in ipairs(ground.dots) do
            local th = (i - 1) / GROUND_DOTS * 2 * math.pi
            local back = fixed and 0 or (math.cos(th) + 1) / 2   -- 1 = fond de l'anneau (loin), 0 = devant
            if moved then
                local s = (2.8 - back) * f
                if fixed then t:SetSize(s * 1.2, s * 1.2) else t:SetSize(s * 1.5, s) end
                t:ClearAllPoints()
                t:SetPoint("CENTER", ground, "CENTER", R * math.sin(th), R * K * math.cos(th))
            end
            if arrived then
                t:SetColorTexture(0.35, 1, 0.35, (0.95 - 0.4 * back) * pulse)
            else
                t:SetColorTexture(1, 0.82, 0.25, fixed and 0.8 or (0.65 - 0.35 * back))
            end
        end
        if moved then ground:SetSize(2 * R + 16, 2 * R * K + 16) end     -- zone saisissable pour glisser la boussole
        groundRingR, groundRingK, groundArrived = R, K, arrived
    end

    if arrived then
        ground.arrow:Hide()
        ground.dist:SetText("|cff55ff55Arrive !|r")
    else
        -- angle par rapport a la ou regarde le personnage : 0 = devant (haut de l'ellipse), + = a gauche
        local a = dir - facing
        local W = R
        ground.arrow:ClearAllPoints()
        ground.arrow:SetPoint("CENTER", ground, "CENTER", -R * math.sin(a), R * K * math.cos(a))
        if groundResolver then
            ground.arrow:SetSize(W, W * K)          -- fleche vue de dessus, aplatie comme le sol (boussole : pas aplatie)
            ground.arrow:SetTexCoord(groundResolver(a))
        else
            ground.arrow:SetSize(W * 0.6, W * 0.6)
            ground.arrow:SetRotation(a)
        end
        ground.arrow:Show()
        ground.dist:SetText(demo and "|cffffd100Reglage|r" or GroundDistText(dist))
    end
    ground.dist:ClearAllPoints()
    ground.dist:SetPoint("TOP", ground, "CENTER", 0, -R * K - 4)
    ground:Show()
end

-- boussole, pendant le reglage : on la glisse a la souris ; sa place est gardee depuis le bas de l'ecran
ground:SetScript("OnDragStart", function(self)
    groundDragging = true
    self:StartMoving()
end)
ground:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    groundDragging = false
    local cx, cy = self:GetCenter()
    local ux = UIParent:GetCenter()
    if cx and cy and ux and DB and DB.arrowFeet then
        DB.arrowFeet.fx = math.floor(cx - ux + 0.5)
        DB.arrowFeet.fy = math.floor(cy + 0.5)
    end
    safe("fleche au sol", UpdateGround)
end)

local groundAcc = 0
local groundDriver = CreateFrame("Frame")
groundDriver:SetScript("OnUpdate", function(_, el)
    groundAcc = groundAcc + el
    if groundAcc < 0.03 then return end
    groundAcc = 0
    safe("fleche au sol", UpdateGround)
end)

-- met en place (ou retire) la fleche au sol selon le reglage
local function ApplyCore()
    if not DB then return end
    GroundHook()
    if DB.arrowFeet.on and not DB.arrowFeet.zoom and GetCameraZoom then
        local z = tonumber(GetCameraZoom())
        if z and z >= 1 then DB.arrowFeet.zoom = z end   -- le zoom du moment sert de reference
    end
    SetTomTomArrowHidden(DB.arrowFeet.on)
    groundRingR = nil
    UpdateGround()
end

-- ---- reglage par boutons : un petit panneau a cote de la fleche -----------------------------------------
-- Au sol : chaque clic prend le zoom du moment comme reference (on regle a son zoom habituel).
-- Boussole fixe : hauteur et taille ne dependent pas du zoom ; on peut aussi la glisser a la souris.
local STEP = 4                    -- pas des boutons (pixels)
local STEP_FIXED_Y = 12           -- boussole : pas plus grand pour la monter / descendre (elle part de bas)

-- vy, vs : -1, 0 ou 1 (hauteur, taille) ; reset : valeurs par defaut du mode en cours
local function TuneGround(vy, vs, reset)
    local af = DB.arrowFeet
    local d = defaults.arrowFeet
    if af.mode == "fixe" then
        if reset then
            af.fx, af.fy, af.fsize = d.fx, d.fy, d.fsize
        else
            af.fy = math.max(0, math.min(2000, (af.fy or d.fy) + vy * STEP_FIXED_Y))
            af.fsize = math.max(16, math.min(90, (af.fsize or d.fsize) + vs * STEP))
        end
    else
        local f = af.on and GroundZoomFactor() or 1
        if reset then
            af.y, af.size = d.y, d.size
        else
            af.y = math.floor((af.y or -62) * f + 0.5) + vy * STEP
            af.size = math.max(20, math.min(120, math.floor((af.size or 46) * f + 0.5) + vs * STEP))
        end
        local z = GetCameraZoom and tonumber(GetCameraZoom())
        if z and z >= 1 then af.zoom = z end
    end
    af.on = true
    ApplyCore()
end

-- (meme style que les autres boutons de ChillQuest ; MakeButton est defini plus bas dans le fichier)
local tune = CreateFrame("Frame", "ChillQuestGroundTune", UIParent)
tune:SetSize(190, 156)
tune:SetPoint("CENTER", UIParent, "CENTER", 210, -40)      -- a droite du personnage
tune:SetFrameStrata("HIGH")
tune:SetClampedToScreen(true)
tune:SetMovable(true)
tune:EnableMouse(true)
tune:RegisterForDrag("LeftButton")
tune:SetScript("OnDragStart", function(self) self:StartMoving() end)
tune:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
tune:SetScript("OnHide", function()
    groundTuning = false
    if groundDragging then ground:StopMovingOrSizing() groundDragging = false end
end)
tune.bg = tune:CreateTexture(nil, "BACKGROUND")
tune.bg:SetAllPoints()
tune.bg:SetColorTexture(0, 0, 0, 0.85)
tune.title = tune:CreateFontString(nil, "OVERLAY")
tune.title:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
tune.title:SetPoint("TOP", 0, -6)
tune.title:SetTextColor(1, 0.82, 0)
tune.title:SetText("Fleche au sol")
tune.hint = tune:CreateFontString(nil, "OVERLAY")
tune.hint:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
tune.hint:SetPoint("TOP", 0, -21)
tune.hint:SetWidth(176)                                     -- le texte passe a la ligne dans le panneau
tune.hint:SetJustifyH("CENTER")
tune.hint:SetTextColor(0.75, 0.75, 0.75)
tune.hint:SetText("Cale l'anneau sur tes pieds, a ton zoom habituel")
tune:Hide()
table.insert(UISpecialFrames, "ChillQuestGroundTune")      -- Echap ferme le panneau

local function TuneButton(label, x, y, r, g, b, fn)
    local btn = CreateFrame("Button", nil, tune)
    btn:SetSize(84, 20)
    btn:SetPoint("TOPLEFT", x, y)
    btn.bg = btn:CreateTexture(nil, "BACKGROUND")
    btn.bg:SetAllPoints()
    btn.bg:SetColorTexture(r, g, b, 0.9)
    btn.txt = btn:CreateFontString(nil, "OVERLAY")
    btn.txt:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    btn.txt:SetPoint("CENTER")
    btn.txt:SetText(label)
    btn:SetScript("OnClick", function() safe("reglage fleche", fn) end)
    return btn
end

-- le mode en cours (sol / boussole) : titre, conseil, et celui des deux boutons de mode qui est actif
local RefreshTune
local function SetGroundMode(mode)
    local af = DB.arrowFeet
    af.mode, af.on = mode, true
    ApplyCore()
    RefreshTune()
end

tune.btnSol = TuneButton("Au sol", 8, -50, 0.2, 0.2, 0.24, function() SetGroundMode("sol") end)
tune.btnFixe = TuneButton("Boussole", 98, -50, 0.2, 0.2, 0.24, function() SetGroundMode("fixe") end)
TuneButton("Monter", 8, -76, 0.2, 0.2, 0.24, function() TuneGround(1, 0) end)
TuneButton("Descendre", 98, -76, 0.2, 0.2, 0.24, function() TuneGround(-1, 0) end)
TuneButton("Plus grand", 8, -100, 0.2, 0.2, 0.24, function() TuneGround(0, 1) end)
TuneButton("Plus petit", 98, -100, 0.2, 0.2, 0.24, function() TuneGround(0, -1) end)
TuneButton("Par defaut", 8, -130, 0.27, 0.27, 0.3, function() TuneGround(0, 0, true) end)
TuneButton("OK", 98, -130, 0.18, 0.49, 0.29, function() tune:Hide() end)

RefreshTune = function()
    local fixed = DB and DB.arrowFeet and DB.arrowFeet.mode == "fixe"
    tune.title:SetText(fixed and "Boussole fixe" or "Fleche au sol")
    tune.hint:SetText(fixed and "Glisse la boussole au-dessus de tes barres d'action"
                             or "Cale l'anneau sur tes pieds, a ton zoom habituel")
    -- le mode actif en vert
    tune.btnSol.bg:SetColorTexture(fixed and 0.2 or 0.18, fixed and 0.2 or 0.49, fixed and 0.24 or 0.29, 0.9)
    tune.btnFixe.bg:SetColorTexture(fixed and 0.18 or 0.2, fixed and 0.49 or 0.2, fixed and 0.29 or 0.24, 0.9)
end

local function OpenTune()
    DB.arrowFeet.tuned = true
    groundTuning = true
    groundRingR = nil
    RefreshTune()
    tune:Show()
    UpdateGround()
end

-- tout ce que font /chill fleche et les boutons des options
GroundCommand = function(arg)
    if not (TomTom and TomTom.GetDirectionToWaypoint and TomTom.RegisterCallback) then
        Print("La fleche au sol a besoin de TomTom (version recente).")
        return
    end
    local af = DB.arrowFeet
    if arg == "haut" or arg == "bas" or arg == "plus" or arg == "moins" then
        TuneGround(arg == "haut" and 1 or arg == "bas" and -1 or 0,
                   arg == "plus" and 1 or arg == "moins" and -1 or 0)
        return
    end
    if arg == "regler" or arg == "reglage" then
        if not af.on then af.on = true ApplyCore() end
        OpenTune()
        return
    end
    if arg == "fixe" or arg == "boussole" or arg == "sol" then      -- change de mode (et allume la fleche)
        SetGroundMode(arg == "sol" and "sol" or "fixe")
        if af.mode == "fixe" then
            Print("Boussole fixe : la meme fleche, en bas de l'ecran, quel que soit l'angle de la camera."
                .. " |cff999999Pour la placer : /chill fleche regler. Retour au sol : /chill fleche sol.|r")
        else
            Print("Fleche au sol sous ton personnage."
                .. " |cff999999Pour la boussole en bas de l'ecran : /chill fleche fixe.|r")
        end
        if not af.tuned then OpenTune() end              -- premiere fois : on ouvre le reglage
        return
    end
    af.on = not af.on
    ApplyCore()
    if af.on then
        local what = af.mode == "fixe" and "Boussole fixe en bas de l'ecran" or "Fleche au sol sous ton personnage"
        Print(what .. " (la fleche habituelle de TomTom est masquee)."
            .. " |cff999999Reglage : bouton dans /chill (options) ou /chill fleche regler.|r")
        if not af.tuned then OpenTune() end              -- premiere fois : on ouvre le reglage
    else
        tune:Hide()
        Print("Fleche coupee : la fleche de TomTom est revenue a sa place.")
    end
end

-- au chargement : applique le reglage ; fleche active mais jamais reglee (ancien reglage converti) ->
-- on propose le panneau de reglage, une seule fois
ApplyGroundArrow = function()
    ApplyCore()
    if DB and DB.arrowFeet.on and not DB.arrowFeet.tuned and TomTom and TomTom.RegisterCallback then OpenTune() end
end
end -- fin du bloc de la fleche au sol

-- ou envoyer le joueur : prochain point de passage (gere les changements de zone),
-- sinon le repere de la quete sur la carte du joueur ou une carte parente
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

local lastTarget   -- derniere quete pour laquelle un parcours a ete cree (evite les doublons en mode auto)

local function RemoveWaypoint()
    lastTarget = nil
    local uid = wp.uid
    wp.uid, wp.questID, wp.mapID, wp.x, wp.y = nil, nil, nil, nil, nil
    if uid and TomTomOK() and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, uid) end
end

-- Questie connait les lieux des objectifs (monstres, objets, entrees de grottes...) :
-- on lui demande d'abord de placer la fleche TomTom, avec toutes ses precautions
local function TryQuestie(q)
    if not (QuestieLoader and QuestieLoader.ImportModule) then return false end
    local ok, TU = pcall(QuestieLoader.ImportModule, QuestieLoader, "TrackerUtils")
    if not ok or type(TU) ~= "table" or type(TU.SetQuestTomTomTarget) ~= "function" then return false end
    local ok2, res = pcall(TU.SetQuestTomTomTarget, q.id)
    return ok2 and res == true
end

local function SetWaypoint(q)
    if not TomTomOK() then return false, "TomTom absent" end
    if TryQuestie(q) then
        RemoveWaypoint()          -- notre ancien point : Questie gere maintenant la fleche
        lastTarget = q.id
        return true, "Questie"
    end
    local mapID, x, y = FindQuestLocation(q.id)
    if not mapID then return false, "emplacement inconnu pour cette quete" end
    RemoveWaypoint()
    local uid = TomTom:AddWaypoint(mapID, x, y, {
        title = q.title, from = "ChillQuest", persistent = false, crazy = true,
    })
    if not uid then return false, "TomTom a refuse le point" end
    wp.uid, wp.questID, wp.mapID, wp.x, wp.y = uid, q.id, mapID, x, y
    lastTarget = q.id
    return true
end

-- garde le point a jour : retire-le si la quete a quitte le journal, deplace-le si son lieu change
local function SyncWaypoint()
    if not (wp.uid and wp.questID) then return end
    if C_QuestLog.GetLogIndexForQuestID and not C_QuestLog.GetLogIndexForQuestID(wp.questID) then
        RemoveWaypoint()
        return
    end
    local mapID, x, y = FindQuestLocation(wp.questID)
    if mapID and (mapID ~= wp.mapID or x ~= wp.x or y ~= wp.y) then
        local id, title = wp.questID, C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(wp.questID) or "?"
        SetWaypoint({ id = id, title = title })
    end
end

------------------------------------------------------------------ mort : la fleche TomTom guide vers le corps
-- Fantome = la fleche prend le corps a la place de la quete ; vivant = on remet la quete.
local corpseWp        -- { uid, m, x, y } : notre point vers le corps
local corpseQuest     -- quete dont le parcours a ete remplace (a remettre au retour a la vie)

local function CorpsePos()
    if not (C_DeathInfo and C_DeathInfo.GetCorpseMapPosition and C_Map and C_Map.GetBestMapForUnit) then return end
    local map, guard = C_Map.GetBestMapForUnit("player"), 0
    while map and map ~= 0 and guard < 8 do          -- le corps peut etre sur la carte parente
        guard = guard + 1
        local ok, pos = pcall(C_DeathInfo.GetCorpseMapPosition, map)
        if ok and pos then
            local x, y = pos.x, pos.y
            if not x and pos.GetXY then x, y = pos:GetXY() end
            if x and y then return map, x, y end
        end
        local mi = C_Map.GetMapInfo(map)
        map = mi and mi.parentMapID
    end
end

-- indicateur de distance au corps : metres exacts (distance reelle sur la carte du monde), mot parlant,
-- couleur, et tendance (tu te rapproches / tu t'eloignes). 40 m = distance de reanimation du corps.
local CORPSE_RANGE = 40
local corpseUi = CreateFrame("Frame", "ChillQuestCorpse", UIParent)
corpseUi:SetSize(240, 46)
corpseUi:SetFrameStrata("HIGH")
corpseUi:SetClampedToScreen(true)
corpseUi:SetMovable(true)
corpseUi:EnableMouse(true)
corpseUi:RegisterForDrag("LeftButton")
corpseUi.bg = corpseUi:CreateTexture(nil, "BACKGROUND")
corpseUi.bg:SetAllPoints()
corpseUi.bg:SetColorTexture(0, 0, 0, 0.45)
corpseUi.head = corpseUi:CreateFontString(nil, "OVERLAY")
corpseUi.head:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
corpseUi.head:SetPoint("TOP", 0, -5)
corpseUi.dist = corpseUi:CreateFontString(nil, "OVERLAY")
corpseUi.dist:SetFont(STANDARD_TEXT_FONT, 16, "OUTLINE")
corpseUi.dist:SetPoint("BOTTOM", 0, 6)
corpseUi:Hide()
local corpsePosApplied, corpseLastD, corpseTrend, corpseAnnounced
corpseUi:SetScript("OnDragStart", function(self) if not DB.clock.locked then self:StartMoving() end end)
corpseUi:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() SavePos(self, DB.corpseUi) end)

-- distance en m entre le joueur et un point de carte ; nil si ce n'est pas sur le meme continent/instance
local function DistanceTo(map, x, y)
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition and C_Map.GetWorldPosFromMapPos
            and CreateVector2D) then return nil end
    local pm = C_Map.GetBestMapForUnit("player")
    local pp = pm and C_Map.GetPlayerMapPosition(pm, "player")
    if not pp then return nil end
    local px, py = pp:GetXY()
    if not px then return nil end
    local ok1, c1, w1 = pcall(C_Map.GetWorldPosFromMapPos, pm, CreateVector2D(px, py))
    local ok2, c2, w2 = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if not (ok1 and ok2 and w1 and w2 and c1 == c2) then return nil end
    local dx, dy = w1.x - w2.x, w1.y - w2.y
    return math.sqrt(dx * dx + dy * dy)
end

DistanceFallback = function(q)
    local m, x, y = FindQuestLocation(q.id)
    if m then return DistanceTo(m, x, y) end
end

local function CorpseVerdict(d)
    if d <= CORPSE_RANGE then return "Ressuscitable !", "55ff55" end
    if d <= 100 then return "Tout pres", "aaff44" end
    if d <= 250 then return "Tu approches", "ffff44" end
    if d <= 600 then return "Loin", "ff9933" end
    return "Tres loin", "ff5555"
end

local function UpdateCorpseUi()
    if not (DB and corpseWp) then corpseUi:Hide() corpseLastD, corpseTrend, corpseAnnounced = nil, nil, nil return end
    if not corpsePosApplied then ApplyPos(corpseUi, DB.corpseUi) corpsePosApplied = true end
    local d = DistanceTo(corpseWp.m, corpseWp.x, corpseWp.y)
    if d then
        local word, col = CorpseVerdict(d)
        if corpseLastD and math.abs(d - corpseLastD) >= 3 then
            corpseTrend = d < corpseLastD and "|cff55ff55plus pres|r" or "|cffff7777plus loin|r"
        end
        if not corpseLastD or math.abs(d - corpseLastD) >= 3 then corpseLastD = d end
        corpseUi.head:SetText("Ton corps : |cff" .. col .. word .. "|r")
        corpseUi.dist:SetText(string.format("|cff%s%d m|r  %s", col, math.floor(d + 0.5), corpseTrend or ""))
        if d <= CORPSE_RANGE and not corpseAnnounced then
            corpseAnnounced = true
            Print("|cff55ff55Tu es a portee de ton corps : tu peux ressusciter.|r")
            Toast("|cff55ff55Ton corps est a portee|r\n|cffffd100Tu peux ressusciter|r")
        end
    else
        corpseUi.head:SetText("Ton corps")
        corpseUi.dist:SetText("|cffaaaaaa autre zone ou donjon|r")
    end
    corpseUi:Show()
end

local function DropCorpseWaypoint()
    local c = corpseWp
    corpseWp = nil
    if c and c.uid and TomTomOK() and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, c.uid) end
    UpdateCorpseUi()                    -- plus de corps : l'indicateur disparait
end

-- appelee a chaque evenement de mort/vie et toutes les 5 s : pose, deplace ou retire le point du corps
local function SyncCorpse()
    if not DB or DB.corpse == false then return end
    if not TomTomOK() then return end
    if UnitIsGhost and UnitIsGhost("player") then
        local m, x, y = CorpsePos()
        if not m then return end                      -- corps pas encore connu (esprit pas libere)
        if corpseWp and corpseWp.m == m and corpseWp.x == x and corpseWp.y == y then return end
        local first = corpseWp == nil
        if first then corpseQuest = wp.questID or lastTarget end
        DropCorpseWaypoint()
        local uid = TomTom:AddWaypoint(m, x, y, { title = "Ton corps", from = "ChillQuest", persistent = false, crazy = true })
        if not uid then return end
        corpseWp = { uid = uid, m = m, x = x, y = y }
        UpdateCorpseUi()
        if first then
            Print("|cffffd100Fleche TomTom vers ton corps.|r |cff999999La quete reviendra quand tu seras ressuscite.|r")
        end
    elseif corpseWp then                              -- ressuscite : on retire le corps, on remet la quete
        DropCorpseWaypoint()
        local id = corpseQuest
        corpseQuest = nil
        if id and C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(id) then
            local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id) or "?"
            SetWaypoint({ id = id, title = title })
        end
    end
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
        Print("Parcours efface.")
        return
    end
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then
        safe("suivi", C_SuperTrack.SetSuperTrackedQuestID, q.id)   -- avant le waypoint, pour ne pas l'annuler
    end
    local ok, why = SetWaypoint(q)
    if ok then
        Print("Parcours TomTom vers : |cffffd100" .. q.title .. "|r"
            .. (why == "Questie" and " |cff999999(objectif le plus proche, via Questie)|r" or ""))
    else
        Print("Suivi : " .. q.title .. (why and (" |cffff9955(pas de parcours : " .. why .. ")|r") or ""))
    end
    if QuestMapFrame_OpenToQuestDetails and ShowUIPanel and WorldMapFrame then
        safe("ouvrir", function() ShowUIPanel(WorldMapFrame); QuestMapFrame_OpenToQuestDetails(q.id) end)
    end
end)
nextBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("ChillQuest - Prochaine quete", 0.4, 0.8, 1)
    local q = candidates[candIdx]
    if q then
        GameTooltip:AddLine(q.title, 1, 1, 1)
        local c = ChainText(q.id)
        if c then GameTooltip:AddLine(c, 0.7, 0.9, 1) end
        local sum = ObjectiveSummary(q.id)
        if sum then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Quoi faire :", 1, 0.82, 0)
            GameTooltip:AddLine(sum, 1, 1, 1, true)
        end
        local objs = Objectives(q.id)
        if #objs > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Objectifs :", 1, 0.82, 0)
            for _, o in ipairs(objs) do GameTooltip:AddLine(ObjLine(o), 1, 1, 1, true) end
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Clic gauche : ouvrir la quete + parcours TomTom", 0.6, 0.6, 0.6)
    GameTooltip:AddLine("Maj + clic : effacer le parcours", 0.6, 0.6, 0.6)
    GameTooltip:AddLine("Clic droit : quete suivante", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
nextBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

local function ApplyNext()
    ApplyPos(nextBtn, DB.nextq)
    RefreshNext()
end

------------------------------------------------------------------ 5) mode lecture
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

-- panneau "A FAIRE" sous la fenetre de quete : le resume des objectifs en gros
local todo = CreateFrame("Frame", nil, UIParent)
todo:SetSize(360, 60)
todo:SetFrameStrata("FULLSCREEN_DIALOG")
todo.bg = todo:CreateTexture(nil, "BACKGROUND")
todo.bg:SetAllPoints()
todo.bg:SetColorTexture(0, 0, 0, 0.75)
todo.title = todo:CreateFontString(nil, "OVERLAY")
todo.title:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
todo.title:SetPoint("TOPLEFT", 10, -8)
todo.title:SetTextColor(1, 0.82, 0)
todo.title:SetText("A FAIRE")
todo.text = todo:CreateFontString(nil, "OVERLAY")
todo.text:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
todo.text:SetPoint("TOPLEFT", 10, -26)
todo.text:SetWidth(340)
todo.text:SetJustifyH("LEFT")
todo:Hide()

local function ShowTodo()
    if not (DB and DB.read.enabled and QuestFrame and GetObjectiveText) then return end
    local ok, txt = pcall(GetObjectiveText)
    if not ok or type(txt) ~= "string" or txt == "" then todo:Hide() return end
    todo.text:SetText(txt)
    todo:SetHeight((todo.text:GetStringHeight() or 16) + 38)
    todo:ClearAllPoints()
    todo:SetPoint("TOPLEFT", QuestFrame, "BOTTOMLEFT", 0, 0)
    todo:Show()
end

local function HookReading()
    if not QuestFrame then return end
    QuestFrame:HookScript("OnShow", function() safe("lecture", ReadOn) end)
    QuestFrame:HookScript("OnHide", function() todo:Hide() safe("lecture", ReadOff) end)
end

------------------------------------------------------------------ copier une quete pour Claude
-- Boite de texte deja selectionnee : Ctrl+C, puis le petit programme "ChillQuest Claude" (PC)
-- detecte le texte copie et affiche la reponse. Rien n'est envoye depuis le jeu.
local copyFrame = CreateFrame("Frame", "ChillQuestCopy", UIParent)
copyFrame:SetSize(520, 250)
copyFrame:SetPoint("CENTER")
copyFrame:SetFrameStrata("FULLSCREEN_DIALOG")
copyFrame:EnableMouse(true)
copyFrame.bg = copyFrame:CreateTexture(nil, "BACKGROUND")
copyFrame.bg:SetAllPoints()
copyFrame.bg:SetColorTexture(0, 0, 0, 0.9)
copyFrame.title = copyFrame:CreateFontString(nil, "OVERLAY")
copyFrame.title:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
copyFrame.title:SetPoint("TOP", 0, -8)
copyFrame.title:SetText("Ctrl+C pour copier, puis regarde la fenetre \"ChillQuest Claude\" (Echap = fermer)")
copyFrame.edit = CreateFrame("EditBox", nil, copyFrame)
copyFrame.edit:SetMultiLine(true)
copyFrame.edit:SetAutoFocus(true)
copyFrame.edit:SetFont(STANDARD_TEXT_FONT, 12, "")
copyFrame.edit:SetPoint("TOPLEFT", 12, -30)
copyFrame.edit:SetPoint("BOTTOMRIGHT", -12, 12)
copyFrame.edit:SetTextColor(1, 1, 1)
copyFrame:Hide()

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
        Print("Copie ! Regarde la fenetre ChillQuest Claude.")
    end
end)

local function PlayerWhere()
    local parts = {}
    local zone, sub = GetRealZoneText and GetRealZoneText() or "", GetSubZoneText and GetSubZoneText() or ""
    if zone ~= "" then table.insert(parts, zone) end
    if sub ~= "" and sub ~= zone then table.insert(parts, sub) end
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
    local L = { "[ChillQuest]" }
    local function add(label, v) if v and v ~= "" then table.insert(L, label .. v) end end
    local dialogOpen = QuestFrame and QuestFrame:IsShown() and GetTitleText and GetTitleText() ~= ""
    if dialogOpen then
        add("Quete (fenetre du PNJ) : ", GetTitleText())
        add("Texte : ", GetQuestText and GetQuestText())
        add("Objectif : ", GetObjectiveText and GetObjectiveText())
    else
        local q = candidates[candIdx]
        if not q then return nil end
        add("Quete : ", q.title)
        add("Zone de la quete : ", q.zone)
        table.insert(L, "Etat : " .. (q.ready and "objectifs termines, a rendre" or "en cours"))
        add("", ChainText(q.id))
        local idx = C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(q.id)
        if idx and GetQuestLogQuestText then
            local ok, desc, obj = pcall(GetQuestLogQuestText, idx)
            if ok then
                add("Description : ", desc)
                add("Quoi faire (texte du journal) : ", obj)
            end
        end
        local objs = Objectives(q.id)
        if #objs > 0 then
            table.insert(L, "Objectifs :")
            for _, o in ipairs(objs) do
                table.insert(L, "- " .. o.text .. (o.done and " (fait)" or ""))
            end
        end
    end
    add("Position du joueur : ", PlayerWhere())
    local lvl, class = UnitLevel and UnitLevel("player"), UnitClass and select(1, UnitClass("player"))
    if lvl then add("Joueur : ", string.format("niveau %d %s", lvl, class or "")) end
    add("Question : ", (question and question ~= "") and question or nil)
    return table.concat(L, "\n")
end

local function ShowCopy(question)
    local txt = BuildQuestText(question)
    if not txt then Print("Aucune quete a copier (ouvre une quete chez un PNJ ou prends-en une).") return end
    copyOrig = txt
    -- copie automatique dans le presse-papiers si le jeu le permet (plus besoin de Ctrl+C)
    if type(CopyToClipboard) == "function" then
        local ok = pcall(CopyToClipboard, txt)
        if ok then
            Print("|cff55ff55Quete copiee !|r La reponse arrive dans la fenetre du traducteur (bouton ChillQuest).")
            return
        end
    end
    copyFrame.edit:SetText(txt)
    copyFrame:Show()
    copyFrame.edit:SetFocus()
    copyFrame.edit:HighlightText()
end

------------------------------------------------------------------ boite a idees
-- Tes idees / suggestions sont gardees dans la sauvegarde de l'addon (DB.ideas). Elles sont ecrites
-- sur le disque au /reload ou a la deconnexion : on peut ensuite les relire dans
-- WTF\Account\<compte>\SavedVariables\ChillQuest.lua
local ideaFrame = CreateFrame("Frame", "ChillQuestIdea", UIParent)
ideaFrame:SetSize(440, 120)
ideaFrame:SetPoint("CENTER", 0, 120)
ideaFrame:SetFrameStrata("FULLSCREEN_DIALOG")
ideaFrame:EnableMouse(true)
ideaFrame.bg = ideaFrame:CreateTexture(nil, "BACKGROUND")
ideaFrame.bg:SetAllPoints()
ideaFrame.bg:SetColorTexture(0, 0, 0, 0.9)
ideaFrame.title = ideaFrame:CreateFontString(nil, "OVERLAY")
ideaFrame.title:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
ideaFrame.title:SetPoint("TOP", 0, -8)
ideaFrame.title:SetTextColor(1, 0.82, 0)
ideaFrame.title:SetText("Une suggestion ou une nouvelle idee pour ChillQuest ?")
ideaFrame.editBg = ideaFrame:CreateTexture(nil, "ARTWORK")
ideaFrame.editBg:SetPoint("TOPLEFT", 12, -30)
ideaFrame.editBg:SetPoint("TOPRIGHT", -12, -30)
ideaFrame.editBg:SetHeight(26)
ideaFrame.editBg:SetColorTexture(0.15, 0.15, 0.18, 1)
ideaFrame.edit = CreateFrame("EditBox", nil, ideaFrame)
ideaFrame.edit:SetAutoFocus(true)
ideaFrame.edit:SetMaxLetters(400)
ideaFrame.edit:SetFont(STANDARD_TEXT_FONT, 13, "")
ideaFrame.edit:SetPoint("TOPLEFT", 18, -33)
ideaFrame.edit:SetPoint("TOPRIGHT", -18, -33)
ideaFrame.edit:SetHeight(20)
ideaFrame.edit:SetTextColor(1, 1, 1)
ideaFrame:Hide()

local function MakeButton(parent, label, w, r, g, b)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(w, 22)
    btn.bg = btn:CreateTexture(nil, "BACKGROUND")
    btn.bg:SetAllPoints()
    btn.bg:SetColorTexture(r, g, b, 0.9)
    btn.txt = btn:CreateFontString(nil, "OVERLAY")
    btn.txt:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    btn.txt:SetPoint("CENTER")
    btn.txt:SetText(label)
    return btn
end

local function AddIdea(text)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return false end
    DB.ideas = DB.ideas or {}
    local ctx = {}
    local z = GetRealZoneText and GetRealZoneText() or ""
    if z ~= "" then table.insert(ctx, z) end
    local q = candidates[candIdx]
    table.insert(DB.ideas, {
        t = time(), text = text, zone = z,
        quest = q and q.title or nil,
        v = (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version")) or (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or nil,
    })
    Print("Idee enregistree (" .. #DB.ideas .. " au total). Elle arrivera toute seule dans ChillQuest Claude apres un /reload ou a la deconnexion.")
    return true
end

local function SaveIdeaFromBox()
    if AddIdea(ideaFrame.edit:GetText()) then
        ideaFrame.edit:SetText("")
        ideaFrame:Hide()
    end
end

ideaFrame.save = MakeButton(ideaFrame, "Enregistrer", 110, 0.18, 0.49, 0.29)
ideaFrame.save:SetPoint("BOTTOMRIGHT", -12, 12)
ideaFrame.save:SetScript("OnClick", SaveIdeaFromBox)
ideaFrame.cancel = MakeButton(ideaFrame, "Annuler", 90, 0.27, 0.27, 0.3)
ideaFrame.cancel:SetPoint("RIGHT", ideaFrame.save, "LEFT", -8, 0)
ideaFrame.cancel:SetScript("OnClick", function() ideaFrame:Hide() end)
ideaFrame.hint = ideaFrame:CreateFontString(nil, "OVERLAY")
ideaFrame.hint:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
ideaFrame.hint:SetPoint("BOTTOMLEFT", 14, 16)
ideaFrame.hint:SetTextColor(0.7, 0.7, 0.7)
ideaFrame.hint:SetText("Entree = enregistrer   |   Echap = annuler   (ou ecris-la dans ChillQuest Claude)")
ideaFrame.edit:SetScript("OnEnterPressed", SaveIdeaFromBox)
ideaFrame.edit:SetScript("OnEscapePressed", function() ideaFrame:Hide() end)

local function ToggleIdeaBox()
    if ideaFrame:IsShown() then
        ideaFrame:Hide()
    else
        ideaFrame:Show()
        ideaFrame.edit:SetFocus()
    end
end

-- bouton "Idee" accroche au coin de l'horloge (il se cache avec elle)
local ideaBtn = MakeButton(clock, "Idee", 40, 0.23, 0.44, 0.83)
ideaBtn:SetHeight(16)
ideaBtn:SetPoint("TOPRIGHT", clock, "BOTTOMRIGHT", 0, -3)
ideaBtn:SetScript("OnClick", ToggleIdeaBox)
ideaBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Une idee, une suggestion ?", 0.4, 0.8, 1)
    local n = DB and DB.ideas and #DB.ideas or 0
    GameTooltip:AddLine(n .. " idee(s) enregistree(s)", 1, 1, 1)
    GameTooltip:AddLine("Clic : ecrire une idee   |   /chill idees : la liste", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
ideaBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- bouton "/reload" accroche au coin gauche de l'horloge (equivalent de taper /reload)
local reloadBtn = MakeButton(clock, "/reload", 52, 0.7, 0.3, 0.2)
reloadBtn:SetHeight(16)
reloadBtn:SetPoint("TOPLEFT", clock, "BOTTOMLEFT", 0, -3)   -- rangee de boutons EN DESSOUS de l'horloge
reloadBtn:SetScript("OnClick", function()
    if InCombatLockdown and InCombatLockdown() then
        Print("|cffff5555Impossible de recharger en combat.|r")
        return
    end
    safe("reload", ReloadUI)
end)
reloadBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Recharger l'interface (/reload)", 0.4, 0.8, 1)
    GameTooltip:AddLine("Sauvegarde aussi tes idees sur le disque.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
reloadBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- bouton "Copier" a droite du bouton /reload (equivalent de /chill copier)
local copyBtn = MakeButton(clock, "Copier", 52, 0.23, 0.44, 0.83)
copyBtn:SetHeight(16)
copyBtn:SetPoint("LEFT", reloadBtn, "RIGHT", 6, 0)
copyBtn:SetScript("OnClick", function() ShowCopy("") end)
copyBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Copier la quete pour ChillQuest Claude", 0.4, 0.8, 1)
    GameTooltip:AddLine("Equivalent de /chill copier. Puis Ctrl+C.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
copyBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- bouton "Tchat" : cache / montre le tchat de WoW (equivalent de /tc, addon ToggleChatVisibility)
local chatBtn = MakeButton(clock, "Tchat", 52, 0.5, 0.35, 0.7)
chatBtn:SetHeight(16)
chatBtn:SetPoint("LEFT", copyBtn, "RIGHT", 6, 0)
chatBtn:SetScript("OnClick", function()
    if type(ToggleChat_Toggle) == "function" then
        safe("tchat", ToggleChat_Toggle)
    else
        Print("|cffff5555L'addon ToggleChatVisibility n'est pas charge|r (redemarre le jeu).")
    end
end)
chatBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Cacher / montrer le tchat de WoW", 0.4, 0.8, 1)
    GameTooltip:AddLine("Equivalent de /tc", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
chatBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

local function PrintIdeas()
    local list = DB.ideas or {}
    if #list == 0 then Print("Aucune idee enregistree. Clique sur le bouton Idee de l'horloge ou tape /chill idee ton texte.") return end
    Print(#list .. " idee(s) :")
    for i, it in ipairs(list) do
        Print(string.format("  %d. %s |cff999999(%s%s)|r", i, it.text, date("%d/%m", it.t or 0),
            it.zone and it.zone ~= "" and (", " .. it.zone) or ""))
    end
end

------------------------------------------------------------------ cadre de portee de l'ennemi cible
-- Mesure par objets (IsItemInRange) : paliers 5/8/10/30/40 m. Tout est protege par pcall et par
-- un test de type, car ce client peut renvoyer des valeurs secretes.
-- Le jeu ne donne PAS la distance exacte d'un ennemi (seulement "a portee ou non" pour un objet donne) :
-- on teste plusieurs objets de portees croissantes pour encadrer la distance. Un objet inconnu du client
-- est simplement ignore.
-- (Bloc "do ... end" : ses variables restent internes, voir la limite de 200 variables plus bas.)
local PreloadRangeItems, ApplyRange, UpdateRange, PrintRangeDebug, ResetRangeTiers
do
local rangeTiers = { { 5, 37727 }, { 8, 34368 }, { 10, 32321 }, { 15, 33069 }, { 20, 10645 }, { 25, 24268 },
                     { 30, 835 }, { 35, 24269 }, { 40, 28767 }, { 45, 23836 }, { 60, 32825 }, { 80, 35278 } }

-- Le client ne repond pour un objet que s'il l'a deja en memoire : on les demande tous au demarrage
-- (sinon seuls quelques paliers repondent et la fourchette est grossiere, ex. "entre 20 et 30 m").
PreloadRangeItems = function()
    for _, t in ipairs(rangeTiers) do
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, t[2]) end
        local gi = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        if gi then pcall(gi, t[2]) end
    end
end

local function ItemRange(item, unit)
    local fn = (C_Item and C_Item.IsItemInRange) or IsItemInRange
    if not fn then return nil end
    local ok, r = pcall(fn, item, unit)
    if not ok then return nil end
    if r == true or r == 1 then return true end
    if r == false or r == 0 then return false end
    return nil
end

-- Sur un client "vanilla" (WoW Forever), la plupart des objets ci-dessus n'existent pas (ils viennent des
-- extensions). On mesure donc aussi avec :
--   - les distances d'interaction du jeu (duel 10 m, echange 11 m, suivre 28 m), valables pour tous ;
--   - les sorts du livre du joueur : le jeu dit toujours si la cible est a portee d'un sort.
local interactTiers = { { 10, 3 }, { 11, 2 }, { 28, 4 } }
local allTiers        -- tous les paliers tries par distance : { d =, kind = "item"|"interact"|"spell", ... }

local function SpellMaxRange(id)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, id)
        if ok and type(info) == "table" and type(info.maxRange) == "number" then return info.maxRange, info.name end
    end
    if GetSpellInfo then
        local ok, name, _, _, _, _, mx = pcall(GetSpellInfo, id)
        if ok and type(mx) == "number" then return mx, name end
    end
end

local function ForEachSpellbookSpell(fn)
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookItemInfo then
        local found = 0
        pcall(function()
            local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
            for i = 1, C_SpellBook.GetNumSpellBookSkillLines() do
                local line = C_SpellBook.GetSpellBookSkillLineInfo(i)
                if line then
                    for j = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
                        local it = C_SpellBook.GetSpellBookItemInfo(j, bank)
                        if it and it.spellID and not it.isPassive then found = found + 1 fn(it.spellID) end
                    end
                end
            end
        end)
        if found > 0 then return end
    end
    if GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemInfo then
        pcall(function()
            for i = 1, GetNumSpellTabs() do
                local _, _, offset, num = GetSpellTabInfo(i)
                for j = offset + 1, offset + num do
                    local kind, id = GetSpellBookItemInfo(j, BOOKTYPE_SPELL or "spell")
                    if kind == "SPELL" and id then fn(id) end
                end
            end
        end)
    end
end

local function BuildRangeTiers()
    allTiers = {}
    for _, t in ipairs(rangeTiers) do table.insert(allTiers, { d = t[1], kind = "item", key = t[2] }) end
    for _, t in ipairs(interactTiers) do table.insert(allTiers, { d = t[1], kind = "interact", key = t[2] }) end
    -- sorts : jusqu'a 4 sorts par portee (certains ne visent que les amis : on essaie le suivant)
    local byRange = {}
    ForEachSpellbookSpell(function(id)
        local mx, name = SpellMaxRange(id)
        if type(mx) == "number" and mx >= 5 and mx <= 60 and name then
            local r = math.floor(mx + 0.5)
            local tier = byRange[r]
            if not tier then
                tier = { d = r, kind = "spell", spells = {} }
                byRange[r] = tier
                table.insert(allTiers, tier)
            end
            if #tier.spells < 4 then table.insert(tier.spells, { id = id, name = name }) end
        end
    end)
    -- "Attaque" (auto-attaque, connue de toutes les classes) : portee de melee, environ 5 m
    local meleeName = select(2, SpellMaxRange(6603))
    if meleeName then table.insert(allTiers, { d = 5, kind = "spell", spells = { { id = 6603, name = meleeName } } }) end
    table.sort(allTiers, function(a, b) return a.d < b.d end)
end

local function SpellInRange(sp, unit)
    if C_Spell and C_Spell.IsSpellInRange then
        local ok, r = pcall(C_Spell.IsSpellInRange, sp.id, unit)
        if ok and (r == true or r == false) then return r end
    end
    if IsSpellInRange then
        local ok, r = pcall(IsSpellInRange, sp.name, unit)
        if ok then
            if r == 1 or r == true then return true end
            if r == 0 or r == false then return false end
        end
    end
    return nil
end

-- true / false / nil (on ne sait pas mesurer avec ce palier)
local function TierInRange(t, unit)
    if t.kind == "item" then return ItemRange(t.key, unit) end
    if t.kind == "interact" then
        if not CheckInteractDistance then return nil end
        local ok, r = pcall(CheckInteractDistance, unit, t.key)
        if not ok then return nil end
        if r == true or r == 1 then return true end
        if r == false or r == 0 then return false end
        return nil
    end
    for _, sp in ipairs(t.spells) do                 -- sort : le premier qui donne une reponse
        local r = SpellInRange(sp, unit)
        if r ~= nil then return r end
    end
    return nil
end

-- renvoie : (distance maxi, distance mini) : "entre 8 et 10 m" = (10, 8) ; plus loin que tout ce qu'on sait
-- mesurer = (99, derniere portee depassee) ; nil si on ne sait pas mesurer
local function MeasureRange(unit)
    if not allTiers then BuildRangeTiers() end
    local lastOut
    for _, t in ipairs(allTiers) do
        local r = TierInRange(t, unit)
        if r == true then return t.d, lastOut or 0 end
        if r == false then lastOut = t.d end
    end
    if lastOut then return 99, lastOut end
    return nil
end

-- distance exacte en m si le client donne la position de la cible (UnitPosition : normalement reserve aux
-- membres du groupe ; on essaie quand meme, tout est protege car les valeurs peuvent etre "secretes")
local function ExactDistance(unit)
    if not UnitPosition then return nil end
    local ok, d = pcall(function()
        local py, px, _, pi = UnitPosition("player")
        local ty, tx, _, ti = UnitPosition(unit)
        if type(px) ~= "number" or type(py) ~= "number" or type(tx) ~= "number" or type(ty) ~= "number" then
            return nil
        end
        if pi ~= nil and ti ~= nil and pi ~= ti then return nil end
        return math.sqrt((px - tx) ^ 2 + (py - ty) ^ 2)
    end)
    if ok and type(d) == "number" then return d end
    return nil
end

-- mot parlant, couleur (r, g, b) selon la distance maxi
local function RangeWord(d)
    if d <= 5 then return "Au contact", 0.33, 1, 0.33 end
    if d <= 10 then return "Tout pres", 0.66, 1, 0.27 end
    if d <= 20 then return "Proche", 1, 1, 0.27 end
    if d <= 30 then return "Distance de sort", 1, 0.8, 0.2 end
    if d <= 40 then return "Limite de portee", 1, 0.6, 0.2 end
    return "Trop loin", 1, 0.33, 0.33
end

local rangeFrame = CreateFrame("Frame", "ChillQuestRange", UIParent)
rangeFrame:SetSize(230, 58)
rangeFrame:SetFrameStrata("MEDIUM")
rangeFrame:SetClampedToScreen(true)
rangeFrame:SetMovable(true)
rangeFrame:EnableMouse(true)
rangeFrame:RegisterForDrag("LeftButton")
rangeFrame.bg = rangeFrame:CreateTexture(nil, "BACKGROUND")
rangeFrame.bg:SetAllPoints()
rangeFrame.bg:SetColorTexture(0.04, 0.04, 0.06, 0.7)
-- fine bordure de 1 pixel, de la couleur du verdict (vert au contact, orange a distance de sort, rouge trop loin...)
rangeFrame.edges = {}
for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", "h" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "h" },
                     { "TOPLEFT", "BOTTOMLEFT", "w" }, { "TOPRIGHT", "BOTTOMRIGHT", "w" } }) do
    local t = rangeFrame:CreateTexture(nil, "BORDER")
    t:SetPoint(e[1])
    t:SetPoint(e[2])
    if e[3] == "h" then t:SetHeight(1) else t:SetWidth(1) end
    t:SetColorTexture(0.5, 0.5, 0.5, 0.9)
    table.insert(rangeFrame.edges, t)
end
local function RangeBorder(r, g, b)
    for _, t in ipairs(rangeFrame.edges) do t:SetColorTexture(r, g, b, 0.9) end
end
rangeFrame.name = rangeFrame:CreateFontString(nil, "OVERLAY")
rangeFrame.name:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
rangeFrame.name:SetPoint("TOP", 0, -5)
rangeFrame.name:SetWidth(220)
rangeFrame.name:SetWordWrap(false)
rangeFrame.state = rangeFrame:CreateFontString(nil, "OVERLAY")
rangeFrame.state:SetFont(STANDARD_TEXT_FONT, 15, "OUTLINE")
rangeFrame.state:SetPoint("TOP", 0, -22)
rangeFrame.trend = rangeFrame:CreateFontString(nil, "OVERLAY")
rangeFrame.trend:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
rangeFrame.trend:SetPoint("BOTTOM", 0, 5)
rangeFrame:Hide()
rangeFrame:SetScript("OnDragStart", function(self)
    if not DB.clock.locked then self:StartMoving() end
end)
rangeFrame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    SavePos(self, DB.range)
end)

local rangeAcc = 0
local rangeLastD, rangeLastName, rangeTrend
UpdateRange = function()
    if not (DB and DB.range and DB.range.shown) then rangeFrame:Hide() return end
    local ok, show = pcall(function()
        return UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target")
    end)
    if not (ok and show == true) then
        rangeFrame:Hide()
        rangeLastD, rangeTrend = nil, nil
        return
    end
    local okn, nm = pcall(UnitName, "target")
    nm = okn and type(nm) == "string" and nm or "Cible"
    rangeFrame.name:SetText(nm)
    if nm ~= rangeLastName then rangeLastName, rangeLastD, rangeTrend = nm, nil, nil end
    local exact = ExactDistance("target")
    local d, from = MeasureRange("target")
    if exact then
        -- distance exacte au metre pres
        local word, r, g, b = RangeWord(exact)
        rangeFrame.state:SetTextColor(r, g, b)
        RangeBorder(r, g, b)
        rangeFrame.state:SetText(string.format("%d m - %s", math.floor(exact + 0.5), word))
        if rangeLastD and math.abs(exact - rangeLastD) >= 2 then
            rangeTrend = exact < rangeLastD and "|cff55ff55plus pres|r" or "|cffff7777plus loin|r"
        end
        if not rangeLastD or math.abs(exact - rangeLastD) >= 2 then rangeLastD = exact end
        rangeFrame.trend:SetText("|cffdddddddistance exacte|r  " .. (rangeTrend or ""))
    elseif d == nil then
        rangeFrame.state:SetText("Distance inconnue")
        rangeFrame.state:SetTextColor(0.7, 0.7, 0.7)
        RangeBorder(0.5, 0.5, 0.5)
        rangeFrame.trend:SetText("")
    else
        local word, r, g, b = RangeWord(d)
        -- au-dela du dernier palier mesurable (30 m sur certains clients) : on ne sait pas si c'est 35 ou 100 m,
        -- donc pas de "Trop loin" tant qu'on n'a pas depasse 40 m
        if d == 99 and from < 40 then word, r, g, b = "Loin", 1, 0.6, 0.2 end
        rangeFrame.state:SetTextColor(r, g, b)
        RangeBorder(r, g, b)
        -- la distance exacte n'existe pas pour un ennemi : on donne la fourchette mesuree
        local span = d == 99 and string.format("plus de %d m", from)
            or (from > 0 and string.format("entre %d et %d m", from, d) or string.format("moins de %d m", d))
        rangeFrame.state:SetText(word)
        if rangeLastD and d ~= rangeLastD then rangeTrend = d < rangeLastD and "|cff55ff55plus pres|r" or "|cffff7777plus loin|r" end
        rangeLastD = d
        rangeFrame.trend:SetText("|cffdddddd" .. span .. "|r  " .. (rangeTrend or ""))
    end
    rangeFrame:Show()
end
rangeFrame:SetScript("OnUpdate", nil)
local rangeDriver = CreateFrame("Frame")
rangeDriver:SetScript("OnUpdate", function(_, el)
    rangeAcc = rangeAcc + el
    if rangeAcc < 0.2 then return end
    rangeAcc = 0
    safe("portee", UpdateRange)
end)

ApplyRange = function()
    ApplyPos(rangeFrame, DB.range)
    UpdateRange()
end

-- /chill portee : ce que le client repond pour la cible (pour savoir si la distance exacte est possible)
PrintRangeDebug = function()
    if not (UnitExists and UnitExists("target")) then
        Print("Cible un ennemi, puis retape |cffffd100/chill portee|r.")
        return
    end
    local function show(v)
        local ok, s = pcall(function() return type(v) == "number" and string.format("%.1f", v) or tostring(v) end)
        return ok and s or "(valeur secrete)"
    end
    local pOk, py, px, _, pi = pcall(UnitPosition or function() end, "player")
    local tOk, ty, tx, _, ti = pcall(UnitPosition or function() end, "target")
    Print("UnitPosition joueur : " .. show(px) .. ", " .. show(py) .. " (instance " .. show(pi) .. ")")
    Print("UnitPosition cible  : " .. show(tx) .. ", " .. show(ty) .. " (instance " .. show(ti) .. ")")
    local ex = ExactDistance("target")
    Print("Distance exacte : " .. (ex and string.format("|cff55ff55%d m|r (le client la donne)", math.floor(ex + 0.5))
        or "|cffff9955indisponible|r (le client ne donne pas la position d'un ennemi)"))
    if not allTiers then BuildRangeTiers() end
    local okT, badT, seenOk, seenBad, spellsUsed = {}, {}, {}, {}, {}
    for _, t in ipairs(allTiers) do
        if TierInRange(t, "target") == nil then
            if not seenBad[t.d] then seenBad[t.d] = true table.insert(badT, t.d) end
        elseif not seenOk[t.d] then
            seenOk[t.d] = true
            table.insert(okT, t.d)
        end
        if t.kind == "spell" then
            for _, sp in ipairs(t.spells) do                   -- le sort qui mesure vraiment (pas un sort d'ami)
                if SpellInRange(sp, "target") ~= nil then
                    table.insert(spellsUsed, sp.name .. " (" .. t.d .. " m)")
                    break
                end
            end
        end
    end
    for i = #badT, 1, -1 do if seenOk[badT[i]] then table.remove(badT, i) end end    -- mesure par un autre moyen
    Print("Paliers qui repondent : " .. (#okT > 0 and table.concat(okT, ", ") .. " m" or "aucun")
        .. "  |  sans reponse : " .. (#badT > 0 and table.concat(badT, ", ") .. " m" or "aucun"))
    Print("Sorts utilises : " .. (#spellsUsed > 0 and table.concat(spellsUsed, ", ") or "aucun"))
    local d, from = MeasureRange("target")
    Print("Fourchette mesuree : " .. (d and (d == 99 and ("plus de " .. from .. " m")
        or ("entre " .. (from or 0) .. " et " .. d .. " m")) or "inconnue"))
end
ResetRangeTiers = function() allTiers = nil end     -- nouveaux sorts : la liste des paliers sera refaite
end -- fin du bloc du cadre de portee

------------------------------------------------------------------ sorts a apprendre chez le maitre
-- Le jeu ne donne la liste des sorts du maitre que fenetre ouverte : on la memorise a chaque visite
-- (nom, niveau requis, etat), puis on rappelle ceux qui sont apprenables au passage de niveau,
-- a la connexion, ou avec /chill sorts. Les donnees viennent de ta derniere visite chez le maitre.
local function CharKey()
    return (UnitName("player") or "?") .. "-" .. ((GetRealmName and GetRealmName()) or "?")
end

local function CoinText(c)
    if not c or c <= 0 then return "gratuit" end
    -- icones de pieces (comme dans le sac) ; on n'affiche que les unites non nulles
    local g, s, cu = math.floor(c / 10000), math.floor((c % 10000) / 100), c % 100
    local t = {}
    if g > 0 then table.insert(t, g .. "|TInterface\\MoneyFrame\\UI-GoldIcon:14:14:2:0|t") end
    if s > 0 then table.insert(t, s .. "|TInterface\\MoneyFrame\\UI-SilverIcon:14:14:2:0|t") end
    if cu > 0 or #t == 0 then table.insert(t, cu .. "|TInterface\\MoneyFrame\\UI-CopperIcon:14:14:2:0|t") end
    return table.concat(t, " ")
end

local trainerOpen = false    -- vrai entre TRAINER_SHOW et TRAINER_CLOSED
local trainerIgnoreUntil = 0 -- nos propres changements de filtres declenchent TRAINER_UPDATE : on les ignore
local TRAINER_TYPES = { "available", "unavailable", "used" }

local function ClassKey()
    local _, token = UnitClass("player")
    return token or "?"
end

-- rang lisible ("Rang 2") ; le client Forever renvoie parfois un numero d'icone a la place : on l'ignore
local function CleanRank(r)
    if type(r) ~= "string" or r:match("^%d+$") or r == "available" or r == "unavailable" or r == "used" then
        return ""
    end
    return r
end

-- cle d'un sort : nom + rang, ou nom + niveau quand le rang est inconnu (sinon les rangs s'ecraseraient)
local function SpellKey(e)
    local r = CleanRank(e.r)
    return e.n .. "|" .. (r ~= "" and r or ("niv" .. tostring(e.l or 0)))
end

-- maitre de metier (cuisine, secourisme...) : ses recettes ne sont pas des sorts de classe
local function IsProfessionTrainer()
    if IsTradeskillTrainer then
        local ok, r = pcall(IsTradeskillTrainer)
        if ok and r then return true end
    end
    return false
end

-- catalogue de la classe : tous les sorts vus chez les maitres, cumules (sert a tous les personnages de la classe)
local function MergeClassCatalog(list)
    DB.classSpells = DB.classSpells or {}
    local cat = DB.classSpells[ClassKey()] or {}
    DB.classSpells[ClassKey()] = cat
    for _, e in ipairs(list) do
        cat[SpellKey(e)] = { n = e.n, r = CleanRank(e.r), l = e.l, c = e.c }
    end
end

-- fiche du personnage (niveau, classe) gardee dans la sauvegarde : utile pour comprendre un souci a distance
local function RememberChar(level)
    if not DB then return end
    DB.chars = DB.chars or {}
    local _, token = UnitClass("player")
    DB.chars[CharKey()] = { lvl = level or UnitLevel("player") or 0, class = token or "?", t = time() }
end

-- menage des donnees enregistrees par les versions precedentes : recettes de metier (niveau 0) melangees
-- aux sorts de classe, et numeros d'icone pris pour des rangs
local function CleanTrainerData()
    for class, cat in pairs(DB.classSpells or {}) do
        local clean = {}
        for _, e in pairs(cat) do
            if type(e) == "table" and e.n and (e.l or 0) > 0 then
                e.r = CleanRank(e.r)
                clean[SpellKey(e)] = e
            end
        end
        DB.classSpells[class] = clean
    end
    for char, rec in pairs(DB.trainer or {}) do
        local list = type(rec) == "table" and rec.list or {}
        local keep = {}
        for _, e in ipairs(list) do
            if (e.l or 0) > 0 then e.r = CleanRank(e.r) table.insert(keep, e) end
        end
        if #list > 0 and #keep == 0 then
            DB.trainer[char] = nil          -- c'etait la liste d'un maitre de metier : on l'oublie
        elseif type(rec) == "table" then
            rec.list = keep
        end
    end
end

local function ScanTrainer(announce)
    if not DB or not GetNumTrainerServices or not GetTrainerServiceInfo then return end
    if not trainerOpen then return end            -- fenetre fermee : les donnees du jeu ne veulent plus rien dire
    if IsProfessionTrainer() then return end      -- maitre de metier : on ne touche pas aux sorts de classe
    -- on coche un instant tous les filtres du maitre (sorts disponibles, trop haut niveau, deja appris) pour tout
    -- lire, puis on remet les filtres du joueur tels qu'ils etaient
    local saved
    if GetTrainerServiceTypeFilter and SetTrainerServiceTypeFilter then
        saved = {}
        for _, ty in ipairs(TRAINER_TYPES) do
            local on = GetTrainerServiceTypeFilter(ty)
            saved[ty] = on and true or false
            if not on then pcall(SetTrainerServiceTypeFilter, ty, 1) end
        end
    end
    local n = GetNumTrainerServices() or 0
    local list = {}
    for i = 1, n do
        local name, sub, cat = GetTrainerServiceInfo(i)
        -- selon le client, l'etat (available/unavailable/used/header) est en 2e ou 3e position
        local states = { available = true, unavailable = true, used = true, header = true }
        if states[sub or ""] then sub, cat = cat, sub end
        if name and cat ~= "header" then
            local lvl = GetTrainerServiceLevelReq and GetTrainerServiceLevelReq(i) or 0
            local cost = GetTrainerServiceCost and GetTrainerServiceCost(i) or 0
            table.insert(list, { n = name, r = CleanRank(sub), l = lvl or 0, c = cost or 0, s = cat or "" })
        end
    end
    if saved then
        for _, ty in ipairs(TRAINER_TYPES) do
            if not saved[ty] then pcall(SetTrainerServiceTypeFilter, ty, 0) end
        end
        trainerIgnoreUntil = GetTime() + 0.5
    end
    -- liste vide pendant que la fenetre est ouverte = plus rien a apprendre : on l'enregistre, sinon des sorts
    -- deja appris resteraient affiches sur le bouton
    DB.trainer = DB.trainer or {}
    DB.trainer[CharKey()] = { t = time(), list = list, lvl = UnitLevel("player") or 0 }
    RememberChar()
    MergeClassCatalog(list)
    return announce
end

-- prochains sorts (niveau superieur au niveau actuel), d'apres la liste du personnage, sinon le catalogue de la classe
local function UpcomingSpells(max)
    local lvl = UnitLevel("player") or 1
    local src = {}
    local rec = DB and DB.trainer and DB.trainer[CharKey()]
    if rec and #rec.list > 0 then
        src = rec.list
    elseif DB and DB.classSpells and DB.classSpells[ClassKey()] then
        for _, e in pairs(DB.classSpells[ClassKey()]) do table.insert(src, e) end
    end
    local out = {}
    for _, e in ipairs(src) do
        if (e.l or 0) > lvl and e.s ~= "used" then table.insert(out, e) end
    end
    table.sort(out, function(a, b) if a.l ~= b.l then return a.l < b.l end return a.n < b.n end)
    while max and #out > max do table.remove(out) end
    return out
end

local function Learnable()
    local rec = DB and DB.trainer and DB.trainer[CharKey()]
    if not rec then return nil end
    local lvl = UnitLevel("player") or 1
    local out = {}
    for _, e in ipairs(rec.list) do
        -- tout ce qui n'est pas deja appris et dont le niveau requis est atteint (le jeu ne donne pas toujours
        -- le meme texte d'etat selon la version du client)
        local used = (e.s == "used" or e.r == "used")
        if type(e.r) ~= "string" or e.r == "available" or e.r == "unavailable" or e.r == "used" then e.r = "" end  -- anciennes donnees / numero d'icone
        if not used and (not e.l or e.l <= lvl) then
            table.insert(out, e)
        end
    end
    return out, rec
end

local function PrintUpcoming(max)
    local up = UpcomingSpells(max)
    if #up == 0 then return end
    Print("|cffffd100Prochains sorts :|r")
    for _, e in ipairs(up) do
        Print(string.format("  niv %d : %s%s |cff999999(%s)|r", e.l, e.n, ((e.r or "") ~= "" and (" " .. e.r) or ""), CoinText(e.c)))
    end
end

-- tout le catalogue de la classe, par niveau, avec l'etat pour ce personnage
local function PrintClassCatalog()
    local cat = DB.classSpells and DB.classSpells[ClassKey()]
    if not cat or not next(cat) then
        Print("|cffff9900Catalogue vide :|r |cffffd100va voir ton maitre de classe|r et ouvre sa liste de sorts, je les retiendrai tous.")
        Toast("|cffff9900Catalogue de sorts vide|r\n|cffffd100Va voir ton maitre de classe|r")
        return
    end
    local state = {}
    local rec = DB.trainer and DB.trainer[CharKey()]
    for _, e in ipairs(rec and rec.list or {}) do state[SpellKey(e)] = e.s end
    local all = {}
    for _, e in pairs(cat) do table.insert(all, e) end
    table.sort(all, function(a, b) if a.l ~= b.l then return a.l < b.l end return a.n < b.n end)
    local lvl = UnitLevel("player") or 1
    -- on range chaque sort dans un groupe, puis on affiche une ligne par niveau (et pas une ligne par sort)
    local now, later, unknown, learned = {}, {}, {}, 0
    for _, e in ipairs(all) do
        local s = state[SpellKey(e)]
        if s == "used" then learned = learned + 1
        elseif (e.l or 0) > lvl then table.insert(later, e)
        elseif s then table.insert(now, e)
        else table.insert(unknown, e) end
    end
    local function label(e) return e.n .. (((e.r or "") ~= "") and (" " .. e.r) or "") end
    local function byLevel(list, maxGroups)
        local groups, order = {}, {}
        for _, e in ipairs(list) do
            local l = e.l or 0
            if not groups[l] then groups[l] = { names = {}, cost = 0 } table.insert(order, l) end
            table.insert(groups[l].names, label(e))
            groups[l].cost = groups[l].cost + (e.c or 0)
        end
        for i, l in ipairs(order) do
            if maxGroups and i > maxGroups then
                local rest = 0
                for j = i, #order do rest = rest + #groups[order[j]].names end
                Print(string.format("    |cff999999... et %d autre(s) sort(s) jusqu'au niveau %d|r", rest, order[#order]))
                break
            end
            local g = groups[l]
            Print(string.format("  |cffffd100niv %d|r : %s |cff999999(%s)|r", l, table.concat(g.names, ", "), CoinText(g.cost)))
        end
    end
    Print(string.format("|cffffd100Sorts de ta classe :|r %d connus de ChillQuest - |cff999999%d appris|r, |cff55ff55%d a apprendre|r, %d plus tard",
        #all, learned, #now, #later))
    if #now > 0 then
        Print("|cff55ff55A apprendre maintenant :|r")
        byLevel(now)
    end
    if #later > 0 then
        Print("|cffaaaaaaPlus tard :|r")
        byLevel(later, 8)
    end
    if #unknown > 0 then
        local names = {}
        for _, e in ipairs(unknown) do table.insert(names, label(e)) end
        Print("|cffaaaaaaPas encore verifies avec ce personnage|r (va voir ton maitre) : " .. table.concat(names, ", "))
    end
end

local function PrintLearnable(quietIfNone, withToast)
    local out, rec = Learnable()
    if not out then
        if not quietIfNone then
            Print("|cffff9900Je ne connais pas encore les sorts de ton maitre :|r |cffffd100va le voir une fois|r, je les memoriserai.")
            Toast("|cffff9900Sorts du maitre inconnus|r\n|cffffd100Va voir ton maitre de classe|r")
            PrintUpcoming(5)         -- d'apres le catalogue de la classe (autres personnages)
        end
        return
    end
    if #out == 0 then
        if not quietIfNone then
            Print("Aucun sort a apprendre d'apres ta derniere visite chez ton maitre (" .. date("%d/%m", rec.t) .. ").")
            PrintUpcoming(5)
        end
        return
    end
    local head = string.format("Tu as %d sort(s) a apprendre aupres de ton maitre :", #out)
    Print("|cffffd100" .. head .. "|r")
    local total = 0
    for _, e in ipairs(out) do
        total = total + (e.c or 0)
        Print(string.format("  - %s%s |cff999999(niv %s, %s)|r", e.n,
            (e.r ~= "" and (" " .. e.r) or ""), tostring(e.l or "?"), CoinText(e.c)))
    end
    Print("  |cffffd100Total : " .. CoinText(total) .. "|r")
    local have = GetMoney() or 0
    if have >= total then
        Print("  |cff55ff55Tu as assez d'argent pour tout acheter.|r")
    else
        Print("  |cffff5555Il te manque " .. CoinText(total - have) .. "|r |cff999999(tu as " .. CoinText(have) .. ")|r")
    end
    if not quietIfNone then PrintUpcoming(5) end
    if withToast then Toast(head .. "\n|cffffd100Va voir ton maitre de classe|r") end
    if DB.sound and PlaySound and SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE then
        PlaySound(SOUNDKIT.IG_QUEST_LIST_COMPLETE)
    end
end

-- petit bouton "livre" : visible seulement s'il y a des sorts a apprendre, avec leur nombre.
-- Survol = liste + prix + total ; clic = meme liste dans le tchat.
local sortsBtn = MakeButton(clock, "", 40, 0.55, 0.4, 0.1)
sortsBtn:SetHeight(16)
sortsBtn:SetPoint("TOPLEFT", reloadBtn, "BOTTOMLEFT", 0, -3)   -- 2e rangee, pour ne pas chevaucher le bouton Idee
sortsBtn.icon = sortsBtn:CreateTexture(nil, "ARTWORK")
sortsBtn.icon:SetSize(13, 13)
sortsBtn.icon:SetPoint("LEFT", 3, 0)
sortsBtn.icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
sortsBtn.txt:ClearAllPoints()
sortsBtn.txt:SetPoint("RIGHT", -4, 0)
sortsBtn:Hide()

local wasAffordable   -- nil = pas encore evalue (pas de "ding" a la connexion)
local function RefreshSortsBtn()
    local out = DB and Learnable()
    if out and #out > 0 then
        sortsBtn.txt:SetText(#out)
        sortsBtn:Show()
        local total = 0
        for _, e in ipairs(out) do total = total + (e.c or 0) end
        local ok = (GetMoney() or 0) >= total
        if ok and wasAffordable == false then      -- on vient de passer le cap : "ding"
            Print("|cff55ff55Tu as maintenant assez d'argent pour tes " .. #out .. " sort(s) !|r")
            Toast("Tu as assez d'argent\n|cffffd100Va voir ton maitre de classe|r")
            if DB.sound and PlaySound and SOUNDKIT then
                local id = SOUNDKIT.LEVELUP or SOUNDKIT.IG_QUEST_LIST_COMPLETE or SOUNDKIT.UI_70_ARTIFACT_FORGE_TRAIT_RANKUP
                if id then PlaySound(id) end
            end
        end
        wasAffordable = ok
    else
        sortsBtn:Hide()
        wasAffordable = nil
    end
end

sortsBtn:SetScript("OnClick", function() safe("sorts", PrintLearnable, false, false) end)
sortsBtn:SetScript("OnEnter", function(self)
    local out = Learnable()
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Sorts a apprendre chez ton maitre", 1, 0.82, 0)
    local total = 0
    for _, e in ipairs(out or {}) do
        total = total + (e.c or 0)
        GameTooltip:AddDoubleLine(e.n .. ((e.r or "") ~= "" and (" " .. e.r) or ""), CoinText(e.c), 1, 1, 1, 1, 1, 1)
    end
    GameTooltip:AddDoubleLine("Total", CoinText(total), 1, 0.82, 0, 1, 1, 1)
    local have = GetMoney() or 0
    if have >= total then
        GameTooltip:AddLine("Tu as assez d'argent", 0.3, 1, 0.3)
    else
        GameTooltip:AddDoubleLine("Il te manque", CoinText(total - have), 1, 0.3, 0.3, 1, 0.3, 0.3)
    end
    local up = UpcomingSpells(3)
    if #up > 0 then
        GameTooltip:AddLine("Prochains sorts :", 1, 0.82, 0)
        for _, e in ipairs(up) do
            GameTooltip:AddDoubleLine("niv " .. e.l .. " : " .. e.n, CoinText(e.c), 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
        end
    end
    GameTooltip:AddLine("Clic : afficher dans le tchat", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
sortsBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- bouton "Barres" : sorts d'un rang trop faible sur les barres, ou connus mais absents des barres.
-- Lit les resultats de l'addon vanThosBuffReminder (variable vanThosVBR). Cache s'il n'y a rien.
local barsBtn = MakeButton(clock, "", 40, 0.7, 0.2, 0.2)
barsBtn:SetHeight(16)
barsBtn.icon = barsBtn:CreateTexture(nil, "ARTWORK")
barsBtn.icon:SetSize(13, 13)
barsBtn.icon:SetPoint("LEFT", 3, 0)
barsBtn.icon:SetTexture("Interface\\Icons\\Ability_Marksmanship")
barsBtn.txt:ClearAllPoints()
barsBtn.txt:SetPoint("RIGHT", -4, 0)
barsBtn:Hide()

local function BarIssues()
    local v = _G.vanThosVBR
    if type(v) ~= "table" then return nil end
    return v.outdatedRanks or {}, v.unboundSpells or {}
end

-- bouton "sablier" : prochains sorts a apprendre (niveau du prochain lot) et leur cout, pour economiser a l'avance
local nextBtn = MakeButton(clock, "", 48, 0.25, 0.35, 0.55)
nextBtn:SetHeight(16)
nextBtn.icon = nextBtn:CreateTexture(nil, "ARTWORK")
nextBtn.icon:SetSize(13, 13)
nextBtn.icon:SetPoint("LEFT", 3, 0)
nextBtn.icon:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
nextBtn.txt:ClearAllPoints()
nextBtn.txt:SetPoint("RIGHT", -4, 0)
nextBtn:Hide()

-- prochains sorts regroupes par niveau : { {l=, spells={...}, cost=}, ... }
local function UpcomingGroups(maxGroups)
    local groups, byL = {}, {}
    for _, e in ipairs(UpcomingSpells()) do
        local g = byL[e.l]
        if not g then
            if maxGroups and #groups >= maxGroups then break end
            g = { l = e.l, spells = {}, cost = 0 }
            byL[e.l] = g
            table.insert(groups, g)
        end
        table.insert(g.spells, e)
        g.cost = g.cost + (e.c or 0)
    end
    return groups
end

local function SpellLabel(e) return e.n .. (((e.r or "") ~= "") and (" " .. e.r) or "") end

local function PrintNextSpells()
    local groups = UpcomingGroups(5)
    if #groups == 0 then
        Print("Aucun prochain sort connu. |cffffd100Va voir ton maitre de classe|r pour que je lise sa liste.")
        return
    end
    local have, cumul = GetMoney() or 0, 0
    Print("|cffffd100Prochains sorts et leur cout :|r")
    for _, g in ipairs(groups) do
        cumul = cumul + g.cost
        local names = {}
        for _, e in ipairs(g.spells) do table.insert(names, SpellLabel(e)) end
        Print(string.format("  |cffffd100niv %d|r : %s", g.l, table.concat(names, ", ")))
        Print(string.format("     |cff999999total %s, cumule %s|r", CoinText(g.cost), CoinText(cumul)))
    end
    local first = groups[1].cost
    if have >= first then
        Print("|cff55ff55Tu as deja de quoi payer les sorts du niveau " .. groups[1].l .. ".|r")
    else
        Print(string.format("|cffff9900Pour le niveau %d, il te manque %s.|r", groups[1].l, CoinText(first - have)))
    end
end

-- le bouton affiche en permanence le prochain lot : "Niv 24 - 2 po 58 pa", orange s'il manque de l'argent,
-- vert sinon (clic droit : version courte "24")
local function RefreshNextBtn()
    local groups = DB and UpcomingGroups(1) or {}
    local g = groups[1]
    if not g then nextBtn:Hide() return end
    if DB.nextLine then
        local color = (GetMoney() or 0) >= g.cost and "|cff55ff55" or "|cffffaa33"
        nextBtn.txt:SetText(string.format("%sNiv %d|r - %s", color, g.l, CoinText(g.cost)))
    else
        nextBtn.txt:SetText(tostring(g.l))
    end
    local w = tonumber(nextBtn.txt:GetStringWidth()) or 30
    nextBtn:SetWidth(math.max(48, w + 24))
    nextBtn:Show()
end

nextBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
nextBtn:SetScript("OnClick", function(self, button)
    if IsShiftKeyDown and IsShiftKeyDown() then
        DB.nextLevels = (DB.nextLevels == 1) and 3 or 1
        Print(DB.nextLevels == 1 and "Sablier : infobulle avec le prochain niveau seulement."
            or "Sablier : infobulle avec les 3 prochains niveaux.")
        if GameTooltip:IsOwned(self) then self:GetScript("OnEnter")(self) end
        return
    end
    if button == "RightButton" then
        DB.nextLine = not DB.nextLine
        safe("prochains sorts", RefreshNextBtn)
        Print(DB.nextLine and "Sablier : niveau et prix du prochain lot." or "Sablier : version courte (clic droit pour remettre le prix).")
        return
    end
    safe("prochains sorts", PrintNextSpells)
end)
nextBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Prochains sorts a apprendre", 1, 0.82, 0)
    local have, cumul = GetMoney() or 0, 0
    local groups = UpcomingGroups(DB.nextLevels == 1 and 1 or 3)
    for i, g in ipairs(groups) do
        cumul = cumul + g.cost
        GameTooltip:AddDoubleLine("Niveau " .. g.l, CoinText(g.cost), 1, 0.82, 0, 1, 1, 1)
        for _, e in ipairs(g.spells) do
            GameTooltip:AddDoubleLine("   " .. SpellLabel(e), CoinText(e.c), 0.85, 0.85, 0.85, 0.7, 0.7, 0.7)
        end
        if i > 1 then GameTooltip:AddDoubleLine("   cumule", CoinText(cumul), 0.6, 0.6, 0.6, 0.6, 0.6, 0.6) end
    end
    if groups[1] then
        local need = groups[1].cost
        if have >= need then
            GameTooltip:AddLine("Tu as de quoi payer le niveau " .. groups[1].l, 0.3, 1, 0.3)
        else
            GameTooltip:AddDoubleLine("Il te manque (niv " .. groups[1].l .. ")", CoinText(need - have), 1, 0.6, 0, 1, 0.6, 0)
        end
    end
    GameTooltip:AddLine("Clic : detail dans le tchat", 0.6, 0.6, 0.6)
    GameTooltip:AddLine("Clic droit : version courte / avec le prix", 0.6, 0.6, 0.6)
    GameTooltip:AddLine(DB.nextLevels == 1 and "Maj + clic : voir les 3 prochains niveaux"
        or "Maj + clic : voir le prochain niveau seulement", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
nextBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

local function LayoutRow2()   -- 2e rangee : Barres, Sorts, Prochains sorts, sans trou quand l'un est cache
    local prev
    for _, b in ipairs({ barsBtn, sortsBtn, nextBtn }) do
        b:ClearAllPoints()
        if prev then
            b:SetPoint("LEFT", prev, "RIGHT", 6, 0)
        else
            b:SetPoint("TOPLEFT", reloadBtn, "BOTTOMLEFT", 0, -3)
        end
        if b:IsShown() then prev = b end
    end
end

local function RefreshBarsBtn()
    local old, unb = BarIssues()
    local n = old and (#old + #unb) or 0
    if n > 0 then
        barsBtn.txt:SetText(n)
        barsBtn:Show()
    else
        barsBtn:Hide()
    end
    RefreshNextBtn()
    LayoutRow2()
end

barsBtn:SetScript("OnClick", function()
    local old, unb = BarIssues()
    if not old then Print("L'addon vanThosBuffReminder n'est pas charge.") return end
    if #old + #unb == 0 then Print("|cff55ff55Tes barres sont a jour.|r") return end
    for _, e in ipairs(old) do
        Print(string.format("  - %s : rang %s sur la barre, tu connais le rang %s", e.name, tostring(e.current), tostring(e.highest)))
    end
    for _, e in ipairs(unb) do Print("  - " .. e.name .. " : connu mais sur aucune barre") end
end)
barsBtn:SetScript("OnEnter", function(self)
    local old, unb = BarIssues()
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Barres d'action a corriger", 1, 0.82, 0)
    for _, e in ipairs(old or {}) do
        GameTooltip:AddDoubleLine(e.name, "rang " .. tostring(e.current) .. " -> " .. tostring(e.highest), 1, 1, 1, 1, 0.4, 0.4)
    end
    for _, e in ipairs(unb or {}) do
        GameTooltip:AddDoubleLine(e.name, "absent des barres", 1, 1, 1, 1, 0.8, 0.2)
    end
    GameTooltip:AddLine("Glisse le sort depuis le grimoire vers ta barre. Clic : tchat", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
barsBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

------------------------------------------------------------------ origine des composants (fenetre des metiers)
-- Quand une recette est selectionnee, un panneau (a gauche de la fenetre des metiers) liste ses composants :
-- combien tu en as, et OU les trouver (vendeurs, monstres, objets du monde). Les donnees viennent de la base
-- de l'addon QuestieDB (si elle est installee) + des vendeurs que tu as visites toi-meme (DB.vendorsSeen).
local function QDB(kind, id, field)
    local lib = _G.LibQuestieDB
    local ent = lib and lib[kind]
    if not (ent and ent.Get) then return nil end
    local ok, v = pcall(ent.Get, id, field)
    if ok then return v end
    return nil
end

local function AreaName(id)
    if type(id) ~= "number" or id == 0 then return nil end
    local ok, n = pcall(function() return C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(id) end)
    if ok and type(n) == "string" and n ~= "" then return n end
    return nil
end

local function NpcFriendly(id)       -- ecarte les vendeurs de la faction adverse
    local f = QDB("Npc", id, "friendlyToFaction")
    if type(f) ~= "string" then return true end
    local grp = UnitFactionGroup and UnitFactionGroup("player")
    local letter = (grp == "Horde" and "H") or (grp == "Alliance" and "A") or nil
    return (not letter) or f:find(letter, 1, true) ~= nil
end

-- sources (PNJ ou objets du monde) d'un objet : { {kind, id, name, zone, here}, ... }, ceux de ta zone d'abord
local function CollectSources(ids, kind, factionFilter)
    local items, seen = {}, {}
    if type(ids) ~= "table" then return items end
    local zoneNow = (GetZoneText and GetZoneText()) or ""
    for _, id in pairs(ids) do
        if type(id) == "number" and (not factionFilter or NpcFriendly(id)) then
            local name = QDB(kind, id, "name")
            if type(name) == "string" and name ~= "" then
                local zone = AreaName(QDB(kind, id, "zoneID"))
                local key = name .. "|" .. (zone or "")
                if not seen[key] then
                    seen[key] = true
                    table.insert(items, { kind = kind, id = id, name = name, zone = zone, here = (zone ~= nil and zone == zoneNow) })
                end
            end
        end
    end
    table.sort(items, function(a, b)
        if a.here ~= b.here then return a.here end
        return a.name < b.name
    end)
    return items
end

local LINK = "|cff9fd5ff"     -- couleur des lignes cliquables (point TomTom)

-- lignes d'origine d'un objet : { {text=, target=} } ; target = source cliquable
local function SourceRows(itemID)
    local rows = {}
    local function add(label, items, max)
        for i = 1, math.min(#items, max) do
            local e = items[i]
            local lead = (i == 1) and label or "      "
            table.insert(rows, { text = lead .. LINK .. e.name .. (e.zone and (" (" .. e.zone .. ")") or "") .. "|r", target = e })
        end
        if #items > max then table.insert(rows, { text = "|cff999999      +" .. (#items - max) .. " autres|r" }) end
    end
    local vend = CollectSources(QDB("Item", itemID, "vendors"), "Npc", true)
    add("|cff55ff55Vendeur :|r ", vend, 3)
    local seenV = DB and DB.vendorsSeen and DB.vendorsSeen[itemID]
    if seenV and seenV.n then
        local dup = false
        for _, e in ipairs(vend) do if e.name == seenV.n then dup = true end end
        if not dup then
            local where = seenV.n .. ((seenV.z and seenV.z ~= "") and (" (" .. seenV.z .. ")") or "")
            local t = (seenV.m and seenV.x and seenV.y) and { name = seenV.n, map = seenV.m, x = seenV.x, y = seenV.y } or nil
            table.insert(rows, { text = "|cff55ff55Vu chez un vendeur :|r " .. (t and (LINK .. where .. "|r") or where), target = t })
        end
    end
    local drops = CollectSources(QDB("Item", itemID, "npcDrops"), "Npc", false)
    add("|cffffd100Butin" .. (#drops > 3 and (" (" .. #drops .. " monstres)") or "") .. " :|r ", drops, 3)
    add("|cffffd100Dans :|r ", CollectSources(QDB("Item", itemID, "objectDrops"), "Object", false), 2)
    if #rows == 0 then
        local hasDb = _G.LibQuestieDB ~= nil
        table.insert(rows, { text = "|cff999999" .. (hasDb and "Origine inconnue (metier, quete ou recompense)."
            or "Base QuestieDB absente : visite un vendeur pour que je m'en souvienne.") .. "|r" })
    end
    return rows
end

------------------------------------------------------------------ point TomTom vers une source
local function QuestieZoneDB()
    if not (QuestieLoader and QuestieLoader.ImportModule) then return nil end
    local ok, Z = pcall(QuestieLoader.ImportModule, QuestieLoader, "ZoneDB")
    if ok and type(Z) == "table" then return Z end
end

local function AreaToMap(areaId)            -- zone de la base Questie -> numero de carte (TomTom)
    local Z = QuestieZoneDB()
    if Z and Z.GetUiMapIdByAreaId then
        local ok, m = pcall(Z.GetUiMapIdByAreaId, Z, areaId)
        if ok and type(m) == "number" and m > 0 then return m end
    end
end

-- toutes les positions d'une source : { {carte, x, y} } avec x, y entre 0 et 1 ; en donjon : son entree
local function SourcePoints(t)
    if t.map then return { { t.map, t.x, t.y } } end
    local pts = {}
    local spawns = QDB(t.kind, t.id, "spawns")
    if type(spawns) ~= "table" then return pts end
    for area, list in pairs(spawns) do
        if type(list) == "table" then
            for _, c in ipairs(list) do
                if type(c) == "table" and c[1] and c[2] then
                    if c[1] == -1 or c[2] == -1 then
                        local Z = QuestieZoneDB()
                        local ok, ent = false, nil
                        if Z and Z.GetDungeonLocation then ok, ent = pcall(Z.GetDungeonLocation, Z, area) end
                        if ok and type(ent) == "table" then
                            for _, e in ipairs(ent) do
                                local m = type(e) == "table" and AreaToMap(e[1])
                                if m then table.insert(pts, { m, e[2] / 100, e[3] / 100, dungeon = true }) end
                            end
                        end
                    else
                        local m = AreaToMap(area)
                        if m then table.insert(pts, { m, c[1] / 100, c[2] / 100 }) end
                    end
                end
            end
        end
    end
    return pts
end

local function PlayerPos()
    if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
    local m = C_Map.GetBestMapForUnit("player")
    if not m then return nil end
    if C_Map.GetPlayerMapPosition then
        local ok, pos = pcall(C_Map.GetPlayerMapPosition, m, "player")
        if ok and pos and pos.GetXY then
            local x, y = pos:GetXY()
            return m, x, y
        end
    end
    return m
end

local function BestPoint(pts)              -- le plus proche sur ta carte, sinon le premier
    local pm, px, py = PlayerPos()
    local best, bd
    for _, p in ipairs(pts) do
        local d = 10
        if pm and p[1] == pm then d = (px and ((p[2] - px) ^ 2 + (p[3] - py) ^ 2)) or 0.5 end
        if not bd or d < bd then best, bd = p, d end
    end
    return best
end

local compWp      -- dernier point TomTom pose depuis le panneau des composants

local function PointToSource(t)
    local p = BestPoint(SourcePoints(t))
    if not p then
        Print("Position inconnue pour " .. t.name .. " (pas de coordonnees dans la base).")
        return
    end
    local title = t.name .. (p.dungeon and " (entree du donjon)" or "")
    local mi = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(p[1])
    local mapName = (mi and mi.name) or ("carte " .. p[1])
    if TomTomOK() then
        if compWp and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, compWp) end
        compWp = TomTom:AddWaypoint(p[1], p[2], p[3], { title = title, from = "ChillQuest", persistent = false, crazy = true })
    elseif C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(p[1], p[2], p[3]))
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
    end
    Print(string.format("Point vers |cffffd100%s|r : %s %.1f %.1f", title, mapName, p[2] * 100, p[3] * 100))
end

local function ItemHave(id)
    local ok, n = pcall(function()
        if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id, true, false, true) end
        return GetItemCount(id, true)
    end)
    return (ok and tonumber(n)) or 0
end

local recipeOwner, recipePanel, recipeTitle, recipeSelected = {}, nil, nil, nil
local recipeRetry = false
local rowPool = {}

-- lignes du panneau pour une recette : { {text=, target=} }
local function BuildRecipeRows(recipeID)
    local ok, schem = pcall(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
    if not ok or type(schem) ~= "table" or not schem.reagentSlotSchematics then return nil end
    local basic = (Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic) or 1
    local rows, pending = {}, false
    for _, slot in ipairs(schem.reagentSlotSchematics) do
        local r = slot.reagents and slot.reagents[1]
        local id = r and r.itemID
        if id and (slot.reagentType == nil or slot.reagentType == basic) then
            local need = slot.quantityRequired or 1
            local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
            if not name then
                pending = true
                if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
                name = QDB("Item", id, "name") or ("objet " .. id)
            end
            local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
            local have = ItemHave(id)
            local state = (have >= need) and ("|cff55ff55" .. have .. "/" .. need .. "|r")
                or ("|cffff5555" .. have .. "/" .. need .. " (il manque " .. (need - have) .. ")|r")
            if #rows > 0 then table.insert(rows, { text = " ", gap = true }) end
            table.insert(rows, { text = (icon and ("|T" .. icon .. ":14|t ") or "") .. "|cffffffff" .. name .. "|r  " .. state })
            for _, r in ipairs(SourceRows(id)) do
                r.text = "   " .. r.text
                table.insert(rows, r)
            end
        end
    end
    if #rows == 0 then return nil end
    return rows, pending
end

local function GetRow(i)
    local b = rowPool[i]
    if b then return b end
    b = CreateFrame("Button", nil, recipePanel)
    b.txt = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.txt:SetPoint("TOPLEFT")
    b.txt:SetJustifyH("LEFT")
    b.txt:SetWordWrap(true)
    b:SetScript("OnClick", function(self)
        if self.target then safe("tomtom", PointToSource, self.target) end
    end)
    b:SetScript("OnEnter", function(self)
        if not self.target then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.target.name, 1, 1, 1)
        GameTooltip:AddLine(TomTomOK() and "Clic : fleche TomTom vers le plus proche" or "Clic : point sur la carte", 0.6, 0.8, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rowPool[i] = b
    return b
end

-- emplacement : position choisie par glisser-deposer, sinon a gauche de la fenetre des metiers s'il y a la place,
-- sinon a droite (apres le panneau de CallipsoUsedIn s'il est installe)
local function PlaceRecipePanel()
    recipePanel:ClearAllPoints()
    local pos = DB and DB.recipes and DB.recipes.pos
    if pos and pos[1] then
        recipePanel:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
        return
    end
    if DB and DB.recipes and DB.recipes.locked then
        recipePanel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -120)
        return
    end
    local left = tonumber(ProfessionsFrame:GetLeft()) or 0
    if left >= 370 then
        recipePanel:SetPoint("TOPRIGHT", ProfessionsFrame, "TOPLEFT", -2, -24)
    else
        local dx = 2
        local okc, loaded = pcall(function() return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("CallipsoUsedIn") end)
        if okc and loaded then dx = 276 end
        recipePanel:SetPoint("TOPLEFT", ProfessionsFrame, "TOPRIGHT", dx, -24)
    end
end

-- verrouille : le panneau quitte la fenetre des metiers (reste affiche meme fenetre fermee) et ne bouge plus
local function ApplyRecipeLock()
    if not recipePanel then return end
    local locked = DB and DB.recipes and DB.recipes.locked
    if locked then
        recipePanel:SetParent(UIParent)
        recipePanel:SetMovable(false)
        recipePanel:RegisterForDrag()
    else
        if ProfessionsFrame then recipePanel:SetParent(ProfessionsFrame) end
        recipePanel:SetMovable(true)
        recipePanel:RegisterForDrag("LeftButton")
    end
    if recipePanel.lockBtn then
        recipePanel.lockBtn.txt:SetText(locked and "|cff55ff55Verrouille|r" or "|cffaaaaaaVerrouiller|r")
    end
end

-- taille du texte (boutons A- / A+ du panneau) : la largeur du panneau suit
local function ApplyRecipeFont()
    if not recipePanel then return end
    local size = tonumber(DB and DB.recipes and DB.recipes.size) or 12
    size = math.max(9, math.min(24, size))
    local w = math.floor(380 * size / 12)
    recipePanel:SetWidth(w)
    recipePanel.textSize, recipePanel.textWidth = size, w - 20
    local alpha = tonumber(DB and DB.recipes and DB.recipes.alpha) or 0.8
    alpha = math.max(0.1, math.min(1, alpha))
    if recipePanel.bg then recipePanel.bg:SetColorTexture(0, 0, 0, alpha) end
end

local function RenderRecipePanel()
    local locked = DB and DB.recipes and DB.recipes.locked
    if not (DB and DB.recipes and DB.recipes.shown) or not recipeSelected or (not locked and not ProfessionsFrame) then
        if recipePanel then recipePanel:Hide() end
        return
    end
    if not recipePanel then
        recipePanel = CreateFrame("Frame", "ChillQuestRecipes", ProfessionsFrame)
        recipePanel:SetWidth(360)
        recipePanel:SetFrameStrata("HIGH")
        recipePanel:SetClampedToScreen(true)
        recipePanel:EnableMouse(true)
        recipePanel:SetMovable(true)
        recipePanel:RegisterForDrag("LeftButton")
        recipePanel:SetScript("OnDragStart", function(self) self:StartMoving() end)
        recipePanel:SetScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
            local l, t = self:GetLeft(), self:GetTop()
            if l and t and DB and DB.recipes then DB.recipes.pos = { "TOPLEFT", "BOTTOMLEFT", l, t } end
        end)
        local bg = recipePanel:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 0.8)
        recipePanel.bg = bg
        recipeTitle = recipePanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        recipeTitle:SetPoint("TOPLEFT", 10, -24)
        recipeTitle:SetText("|cffffd100Composants : ou les trouver|r")
        -- croix : ferme le panneau (et le deverrouille) ; il reviendra a la prochaine recette choisie
        local xb = CreateFrame("Button", nil, recipePanel)
        xb:SetSize(16, 16)
        xb:SetPoint("TOPRIGHT", -6, -6)
        xb.txt = xb:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        xb.txt:SetAllPoints()
        xb.txt:SetText("|cffff5555X|r")
        xb:SetScript("OnClick", function()
            if DB and DB.recipes then DB.recipes.locked = false end
            ApplyRecipeLock()
            recipePanel:Hide()
        end)
        -- replacer : position par defaut
        local rb = CreateFrame("Button", nil, recipePanel)
        rb:SetSize(54, 16)
        rb:SetPoint("TOPRIGHT", -26, -6)
        rb.txt = rb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        rb.txt:SetAllPoints()
        rb.txt:SetJustifyH("RIGHT")
        rb.txt:SetText("|cffaaaaaaReplacer|r")
        rb:SetScript("OnClick", function()
            if DB and DB.recipes then DB.recipes.pos = nil end
            PlaceRecipePanel()
        end)
        local lb = CreateFrame("Button", nil, recipePanel)
        lb:SetSize(74, 16)
        lb:SetPoint("TOPRIGHT", -84, -6)
        lb.txt = lb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lb.txt:SetAllPoints()
        lb.txt:SetJustifyH("RIGHT")
        lb:SetScript("OnClick", function()
            if not (DB and DB.recipes) then return end
            DB.recipes.locked = not DB.recipes.locked
            if DB.recipes.locked and not DB.recipes.pos then      -- on fige l'endroit ou il est maintenant
                local l, t = recipePanel:GetLeft(), recipePanel:GetTop()
                if l and t then DB.recipes.pos = { "TOPLEFT", "BOTTOMLEFT", l, t } end
            end
            ApplyRecipeLock()
            PlaceRecipePanel()
        end)
        recipePanel.lockBtn = lb
        -- 2e ligne : opacite du fond (Fond - / Fond +)
        local lab = recipePanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lab:SetPoint("TOPRIGHT", -52, -24)
        lab:SetText("Fond")
        for i, d in ipairs({ { "+", 0.1, -8 }, { "-", -0.1, -30 } }) do
            local ob = CreateFrame("Button", nil, recipePanel)
            ob:SetSize(18, 16)
            ob:SetPoint("TOPRIGHT", d[3], -22)
            ob.txt = ob:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            ob.txt:SetAllPoints()
            ob.txt:SetText(d[1])
            ob:SetScript("OnClick", function()
                if not (DB and DB.recipes) then return end
                local cur = tonumber(DB.recipes.alpha) or 0.8
                DB.recipes.alpha = math.floor(math.max(0.1, math.min(1, cur + d[2])) * 10 + 0.5) / 10
                RenderRecipePanel()
            end)
        end
        -- A- / A+ : taille du texte
        for i, d in ipairs({ { "A+", 1, -160 }, { "A-", -1, -178 } }) do
            local sb = CreateFrame("Button", nil, recipePanel)
            sb:SetSize(18, 16)
            sb:SetPoint("TOPRIGHT", d[3], -6)
            sb.txt = sb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            sb.txt:SetAllPoints()
            sb.txt:SetText(d[1])
            sb:SetScript("OnClick", function()
                if not (DB and DB.recipes) then return end
                local cur = tonumber(DB.recipes.size) or 12
                DB.recipes.size = math.max(9, math.min(24, cur + d[2]))
                RenderRecipePanel()
            end)
        end
    end
    local rows, pending = BuildRecipeRows(recipeSelected)
    if not rows then recipePanel:Hide() return end
    ApplyRecipeLock()
    ApplyRecipeFont()
    PlaceRecipePanel()
    -- une ligne par element ; les vendeurs, monstres et objets sont cliquables (point TomTom)
    local size, width = recipePanel.textSize or 12, recipePanel.textWidth or 360
    local y, all = -40, { "Composants : ou les trouver" }
    for i, r in ipairs(rows) do
        local b = GetRow(i)
        b.target = r.target
        b:EnableMouse(r.target ~= nil)       -- les autres lignes laissent glisser le panneau
        b.txt:SetFont(STANDARD_TEXT_FONT, size, "")
        b.txt:SetWidth(width)
        b.txt:SetText(r.text)
        local h = r.gap and math.floor(size / 2) or b.txt:GetStringHeight()
        b:SetSize(width, h)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 10, y)
        b:Show()
        y = y - h - 1
        table.insert(all, r.text)
    end
    for i = #rows + 1, #rowPool do rowPool[i]:Hide() end
    recipePanel.fullText = table.concat(all, "\n")      -- texte complet (tests, /chill debug)
    recipePanel:SetHeight(-y + 8)
    recipePanel:Show()
    if pending and not recipeRetry then      -- noms d'objets pas encore charges : on relit un peu plus tard
        recipeRetry = true
        C_Timer.After(0.7, function() recipeRetry = false safe("recettes", RenderRecipePanel) end)
    end
end

local function LearnVendor()
    if not DB or not GetMerchantNumItems or not GetMerchantItemLink then return end
    local npc = UnitName("npc") or UnitName("target")
    if type(npc) ~= "string" or npc == "" then return end
    DB.vendorsSeen = DB.vendorsSeen or {}
    local zone, count = GetZoneText() or "", 0
    local m, x, y = PlayerPos()                  -- ou tu es = ou est le vendeur (pour le point TomTom)
    for _ in pairs(DB.vendorsSeen) do count = count + 1 end
    for i = 1, GetMerchantNumItems() do
        local link = GetMerchantItemLink(i)
        local id = link and tonumber(link:match("item:(%d+)"))
        if id then
            local old = DB.vendorsSeen[id]
            if old and old.n == npc and not old.m and x then      -- ancienne entree sans position : on complete
                old.m, old.x, old.y = m, x, y
            elseif not old and count < 4000 then
                DB.vendorsSeen[id] = { n = npc, z = zone, m = x and m or nil, x = x, y = y }
                count = count + 1
            end
        end
    end
end

pcall(function()
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("ProfessionsRecipeListMixin.Event.OnRecipeSelected", function(_, recipeInfo)
            safe("recettes", function()
                if not recipeInfo or not recipeInfo.recipeID then return end
                recipeSelected = recipeInfo.recipeID
                if DB and DB.recipes then DB.recipes.last = recipeSelected end
                RenderRecipePanel()
            end)
        end, recipeOwner)
    end
end)

------------------------------------------------------------------ evenements
local ev = CreateFrame("Frame")
local handlers = {}

handlers.PLAYER_LOGIN = function()
    ChillQuestDB = ChillQuestDB or {}
    DB = ChillQuestDB
    -- ancien reglage de la fleche (la fleche TomTom deplacee, avant la fleche au sol) : on repart des valeurs
    -- par defaut, en gardant seulement le choix marche/arret
    if type(DB.arrowFeet) == "table" and DB.arrowFeet.v ~= 2 then
        DB.arrowFeet = { on = DB.arrowFeet.on and true or false, y = -62, size = 46, v = 2 }
    end
    merge(DB, defaults)
    safe("menage sorts", CleanTrainerData)
    safe("fiche perso", RememberChar)
    C_Timer.After(1, function() safe("fleche", ApplyGroundArrow) end)
    for _, delay in ipairs({ 1, 6, 20 }) do                  -- les donnees arrivent peu a peu du serveur
        C_Timer.After(delay, function() safe("paliers", PreloadRangeItems) end)
    end
    BuildLootPatterns()
    S.startMoney = GetMoney()
    S.lastXP, S.lastMax = UnitXP("player"), math.max(1, UnitXPMax("player"))
    ApplyClock()
    ApplyNext()
    ApplyRange()
    HookReading()
    RequestPlayed()
    C_Timer.NewTicker(3, function() if DB then safe("prochaine", RefreshNext) end end)
    C_Timer.NewTicker(0.5, function()
        safe("distance corps", UpdateCorpseUi)
        safe("distance quete", UpdateQuestDist)
    end)
    C_Timer.NewTicker(5, function()
        safe("sortsbtn", RefreshSortsBtn) safe("barresbtn", RefreshBarsBtn) safe("corps", SyncCorpse)
    end)
    safe("sortsbtn", RefreshSortsBtn)
    C_Timer.After(8, function() safe("barresbtn", RefreshBarsBtn) end)
    C_Timer.After(7, function()      -- panneau des composants verrouille : il revient apres /reload ou connexion
        if DB.recipes and DB.recipes.locked and DB.recipes.last then
            recipeSelected = DB.recipes.last
            safe("recettes", RenderRecipePanel)
        end
    end)
    C_Timer.After(6, function()
        if DB.last then
            Print(string.format("Derniere session : %s, %d niveau(x), %d quete(s) rendue(s). |cffffd100/chill bilan dernier|r pour le detail.",
                FmtDur(DB.last.dur), DB.last.levels, DB.last.quests))
        end
        local ready = ReadyInZone(nil)
        if #ready > 0 then Print(#ready .. " quete(s) a rendre dans ton journal (|cffffd100/chill rendre|r).") end
        safe("sorts", PrintLearnable, true, false)
    end)
end

handlers.PLAYER_ENTERING_WORLD = function()
    if not DB then return end
    local z = GetRealZoneText and GetRealZoneText() or ""
    if (not lastZone or lastZone == "") and z ~= "" then lastZone = z end
    NoteZone()
end

handlers.ZONE_CHANGED_NEW_AREA = function()
    if not DB then return end
    local z = GetRealZoneText and GetRealZoneText() or ""
    if z == "" then return end
    safe("rappel", CheckLeave, z)
    lastZone = z
    NoteZone()
    RefreshNext()
end

handlers.QUEST_ACCEPTED = function(a, b)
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
                Print("A faire :")
                for _, o in ipairs(objs) do Print("  " .. ObjLine(o)) end
            end
        end)
    end
    C_Timer.After(0.3, RefreshNext)
end

handlers.QUEST_DETAIL = function() ShowTodo() end
handlers.QUEST_PROGRESS = function() todo:Hide() end
handlers.QUEST_COMPLETE = function() todo:Hide() end
handlers.QUEST_FINISHED = function() todo:Hide() end

-- quete suivie n'importe ou (tracker Blizzard, Questie...) : parcours TomTom si l'option est active
handlers.SUPER_TRACKING_CHANGED = function()
    if not (DB and DB.auto and C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID) then return end
    local id = C_SuperTrack.GetSuperTrackedQuestID()
    if not id or id == 0 then return end
    if lastTarget == id then return end
    local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id) or "?"
    local ok = SetWaypoint({ id = id, title = title })
    if ok then Print("Parcours TomTom vers : |cffffd100" .. title .. "|r") end
end

-- nouveaux sorts appris : la liste des paliers de portee sera refaite a la prochaine mesure
handlers.SPELLS_CHANGED = function() ResetRangeTiers() end

-- mort, liberation de l'esprit, retour a la vie : le corps n'est connu qu'un instant apres la liberation
local function CheckCorpseSoon() C_Timer.After(1, function() safe("corps", SyncCorpse) end) end
handlers.PLAYER_DEAD = CheckCorpseSoon
handlers.PLAYER_ALIVE = CheckCorpseSoon            -- aussi envoye en devenant fantome
handlers.PLAYER_UNGHOST = CheckCorpseSoon

handlers.QUEST_TURNED_IN = function(_, xp)
    S.quests = S.quests + 1
    S.questXP = S.questXP + (xp or 0)
    C_Timer.After(0.3, RefreshNext)
end

handlers.QUEST_LOG_UPDATE = function()
    if DB then
        RefreshNext()
        SyncWaypoint()
    end
end

handlers.PLAYER_XP_UPDATE = function()
    local x, m = UnitXP("player"), math.max(1, UnitXPMax("player"))
    local gain = (x >= S.lastXP) and (x - S.lastXP) or ((S.lastMax - S.lastXP) + x)
    if gain > 0 and gain < 1e9 then S.xp = S.xp + gain end
    S.lastXP, S.lastMax = x, m
end

handlers.PLAYER_LEVEL_UP = function(newLevel)
    S.levels = S.levels + 1
    safe("fiche perso", RememberChar, tonumber(newLevel))
    S.lastXP, S.lastMax = 0, math.max(1, UnitXPMax("player"))
    if DB then
        C_Timer.After(2, RequestPlayed)
        C_Timer.After(4, function() safe("sorts", PrintLearnable, true, true) end)
    end
end

-- fenetre du maitre ouverte : on memorise sa liste de sorts (nouvelle lecture apres chaque apprentissage)
handlers.TRAINER_SHOW = function()
    trainerOpen = true
    if DB then C_Timer.After(0.6, function() safe("maitre", ScanTrainer) end) end
end
handlers.TRAINER_CLOSED = function()
    trainerOpen = false
    safe("sortsbtn", RefreshSortsBtn)
end
handlers.TRAINER_UPDATE = function()
    if GetTime() < trainerIgnoreUntil then return end     -- cause par nos propres changements de filtres
    if DB then safe("maitre", ScanTrainer) end
end

-- vendeur ouvert : on retient ce qu'il vend (origine des composants)
handlers.MERCHANT_SHOW = function() safe("vendeur", LearnVendor) end
-- sacs modifies : le panneau des composants se remet a jour
handlers.BAG_UPDATE_DELAYED = function()
    if recipePanel and recipePanel:IsShown() then safe("recettes", RenderRecipePanel) end
end

handlers.CHAT_MSG_LOOT = function(msg) if msg then safe("butin", OnLoot, msg) end end

handlers.TIME_PLAYED_MSG = function(total, level)
    played.total, played.level, played.at = total, level, GetTime()
end

handlers.PLAYER_LOGOUT = function()
    if not DB then return end
    DB.last = {
        t = time(), dur = time() - S.start, xp = S.xp, questXP = S.questXP,
        levels = S.levels, quests = S.quests, money = GetMoney() - S.startMoney,
        zoneList = S.zoneList, best = S.best,
    }
end

ev:SetScript("OnEvent", function(_, event, ...)
    local h = handlers[event]
    if h then safe(event, h, ...) end
end)
for name in pairs(handlers) do
    pcall(ev.RegisterEvent, ev, name)
end

------------------------------------------------------------------ commandes
local function Help()
    Print("commandes (/chill ou /cq) :")
    Print("  |cffffd100bilan|r [dernier]  - bilan de la session (en cours ou precedente)")
    Print("  |cffffd100rendre|r  - quetes terminees a rendre")
    Print("  |cffffd100sorts|r  - sorts a apprendre chez ton maitre (d'apres ta derniere visite)")
    Print("  |cffffd100sorts tous|r  - tous les sorts de ta classe vus chez les maitres, par niveau")
    Print("  |cffffd100portee|r  - (ennemi cible) ce que le jeu repond pour sa distance")
    Print("  |cffffd100fleche|r  - fleche au sol sous ton personnage (on/off) ; |cffffd100fleche regler|r : boutons pour la caler ;"
        .. " |cffffd100fleche fixe|r / |cffffd100fleche sol|r : boussole en bas de l'ecran, ou retour au sol")
    Print("  |cffffd100sorts prochains|r  - prochains sorts et ce qu'ils couteront (aussi : bouton sablier)")
    Print("  |cffffd100/chill|r (sans rien) ou |cffffd100options|r - fenetre d'options graphique")
    Print("  |cffffd100chaines|r - etapes de chaines de tes quetes")
    Print("  |cffffd100horloge|r - affiche/cache l'horloge   |  |cffffd100taille|r 1.5  - taille de l'horloge")
    Print("  |cffffd10012h|r / |cffffd10024h|r - format de l'heure")
    Print("  |cffffd100prochaine|r - affiche/cache le bouton prochaine quete")
    Print("  |cffffd100recettes|r - affiche/cache l'origine des composants dans la fenetre des metiers")
    Print("  |cffffd100lecture|r - mode lecture on/off   |  |cffffd100lecture|r 1.4 - taille du texte de quete")
    Print("  |cffffd100quete|r - detail de la quete affichee (quoi faire, objectifs, chaine)")
    Print("  |cffffd100idee|r [texte] - note une suggestion (ou bouton Idee de l'horloge)  |  |cffffd100idees|r - la liste  |  |cffffd100idee suppr|r N")
    Print("  |cffffd100copier|r [question] - copie la quete (ou celle du PNJ) pour le programme ChillQuest Claude")
    Print("  |cffffd100auto|r - parcours TomTom pour toute quete suivie (tracker Blizzard, Questie...) on/off")
    Print("  |cffffd100rappel|r - rappel des quetes a rendre on/off   |  |cffffd100son|r - son on/off")
    Print("  |cffffd100verrou|r - bloque/debloque le deplacement   |  |cffffd100reset|r - positions par defaut")
end

local function OnOff(v) return v and "|cff55ff55active|r" or "|cffff5555desactive|r" end

------------------------------------------------------------------ fenetre d'options (/chill)
local optFrame = CreateFrame("Frame", "ChillQuestOptions", UIParent)
optFrame:SetSize(320, 482)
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
table.insert(UISpecialFrames, "ChillQuestOptions") -- Echap ferme la fenetre

local optRows = {}
local function RefreshOptions()
    for _, r in ipairs(optRows) do r.refresh() end
end

local function AddToggle(y, label, get, set)
    local b = MakeButton(optFrame, "", 296, 0.2, 0.2, 0.24)
    b:SetPoint("TOP", 0, y)
    b.txt:ClearAllPoints()
    b.txt:SetPoint("LEFT", 8, 0)
    b.state = b:CreateFontString(nil, "OVERLAY")
    b.state:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    b.state:SetPoint("RIGHT", -8, 0)
    b.txt:SetText(label)
    b.refresh = function()
        local v = get()
        b.state:SetText(v and "|cff55ff55OUI|r" or "|cffff5555NON|r")
    end
    b:SetScript("OnClick", function() set(not get()); RefreshOptions() end)
    table.insert(optRows, b)
end

local function AddStepper(y, label, get, set, step, lo, hi)
    local fs = optFrame:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    fs:SetPoint("TOPLEFT", 14, y - 5)
    fs:SetText(label)
    local plus = MakeButton(optFrame, "+", 30, 0.2, 0.2, 0.24)
    plus:SetPoint("TOPRIGHT", -12, y)
    local val = optFrame:CreateFontString(nil, "OVERLAY")
    val:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    val:SetPoint("RIGHT", plus, "LEFT", -6, 0)
    val:SetWidth(40)
    local minus = MakeButton(optFrame, "-", 30, 0.2, 0.2, 0.24)
    minus:SetPoint("RIGHT", val, "LEFT", -6, 0)
    local function change(d)
        local n = math.floor(((get() or 1) + d * step) * 100 + 0.5) / 100
        set(math.max(lo, math.min(hi, n)))
        RefreshOptions()
    end
    plus:SetScript("OnClick", function() change(1) end)
    minus:SetScript("OnClick", function() change(-1) end)
    table.insert(optRows, { refresh = function() val:SetText(string.format("%.2f", get() or 1)) end })
end

local function BuildOptions()
    if optFrame.built then return end
    optFrame.built = true
    local y = -36
    AddToggle(y, "Horloge affichee", function() return DB.clock.shown end, function(v) DB.clock.shown = v; ApplyClock() end)
    y = y - 26
    AddToggle(y, "Heure au format 24h", function() return DB.clock.h24 end, function(v) DB.clock.h24 = v end)
    y = y - 26
    AddToggle(y, "Deplacement verrouille", function() return DB.clock.locked end, function(v) DB.clock.locked = v end)
    y = y - 26
    AddStepper(y, "Taille de l'horloge", function() return DB.clock.scale end,
        function(v) DB.clock.scale = v; ApplyClock() end, 0.25, 0.5, 3)
    y = y - 30
    AddToggle(y, "Bouton prochaine quete", function() return DB.nextq.shown end, function(v) DB.nextq.shown = v; ApplyNext() end)
    y = y - 26
    AddToggle(y, "Cadre portee de l'ennemi", function() return DB.range.shown end, function(v) DB.range.shown = v; UpdateRange() end)
    y = y - 26
    AddToggle(y, "Parcours TomTom auto", function() return DB.auto end, function(v) DB.auto = v end)
    y = y - 26
    AddToggle(y, "Fleche au sol / boussole fixe", function() return DB.arrowFeet.on end,
        function(v) if v ~= DB.arrowFeet.on then GroundCommand("") end end)
    y = y - 26
    local tuneBtn = MakeButton(optFrame, "Regler la fleche (sol / boussole)", 296, 0.23, 0.44, 0.83)
    tuneBtn:SetPoint("TOP", 0, y)
    tuneBtn:SetScript("OnClick", function() optFrame:Hide(); GroundCommand("regler") end)
    y = y - 28
    AddToggle(y, "Mode lecture des quetes", function() return DB.read.enabled end, function(v) DB.read.enabled = v end)
    y = y - 26
    AddStepper(y, "Taille du texte de quete", function() return DB.read.scale end,
        function(v) DB.read.scale = v end, 0.1, 1, 2)
    y = y - 30
    AddToggle(y, "Rappel des quetes a rendre", function() return DB.remind end, function(v) DB.remind = v end)
    y = y - 26
    AddToggle(y, "Etapes de chaines de quetes", function() return DB.chains end, function(v) DB.chains = v end)
    y = y - 26
    AddToggle(y, "Sons", function() return DB.sound end, function(v) DB.sound = v end)
    y = y - 34
    local reset = MakeButton(optFrame, "Positions par defaut", 150, 0.27, 0.27, 0.3)
    reset:SetPoint("TOPLEFT", 12, y)
    reset:SetScript("OnClick", function()
        DB.clock.point, DB.clock.x, DB.clock.y = defaults.clock.point, defaults.clock.x, defaults.clock.y
        DB.nextq.point, DB.nextq.x, DB.nextq.y = defaults.nextq.point, defaults.nextq.x, defaults.nextq.y
        ApplyClock(); ApplyNext()
    end)
    local idea = MakeButton(optFrame, "Ecrire une idee", 130, 0.23, 0.44, 0.83)
    idea:SetPoint("TOPRIGHT", -12, y)
    idea:SetScript("OnClick", function() optFrame:Hide(); ToggleIdeaBox() end)
    local close = MakeButton(optFrame, "Fermer", 100, 0.18, 0.49, 0.29)
    close:SetPoint("BOTTOM", 0, 12)
    close:SetScript("OnClick", function() optFrame:Hide() end)
end

local function ToggleOptions()
    if optFrame:IsShown() then optFrame:Hide() return end
    BuildOptions()
    RefreshOptions()
    optFrame:Show()
end

SLASH_CHILLQUEST1 = "/chill"
SLASH_CHILLQUEST2 = "/cq"
SlashCmdList["CHILLQUEST"] = function(msg)
    if not DB then Print("pas encore charge, reessaie dans un instant.") return end
    local cmd, arg = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    if cmd == "" or cmd == "options" or cmd == "option" or cmd == "config" then
        ToggleOptions()
    elseif cmd == "aide" or cmd == "help" or cmd == "?" then
        Help()
    elseif cmd == "bilan" then
        PrintSummary(arg)
    elseif cmd == "portee" then
        PrintRangeDebug()
    elseif cmd == "fleche" then
        GroundCommand(arg)
    elseif cmd == "rendre" then
        PrintReady()
    elseif cmd == "sorts" or cmd == "sort" or cmd == "maitre" then
        if arg == "tous" or arg == "tout" or arg == "classe" then
            PrintClassCatalog()
        elseif arg == "prochains" or arg == "prochain" or arg == "cout" then
            PrintNextSpells()
        elseif arg == "debug" then
            local rec = DB.trainer and DB.trainer[CharKey()]
            if not rec then Print("Aucune donnee de maitre memorisee.") return end
            Print(string.format("Niveau %d | %d entree(s) memorisee(s) le %s", UnitLevel("player") or 0, #rec.list, date("%d/%m %H:%M", rec.t)))
            for i, e in ipairs(rec.list) do
                if i > 14 then Print("  ...") break end
                Print(string.format("  %s [%s] niv=%s etat=%s prix=%s", e.n, e.r, tostring(e.l), tostring(e.s), tostring(e.c)))
            end
        else
            PrintLearnable(false, false)
        end
    elseif cmd == "chaines" or cmd == "chaine" then
        PrintChains()
    elseif cmd == "horloge" then
        DB.clock.shown = not DB.clock.shown
        ApplyClock()
        Print("Horloge " .. OnOff(DB.clock.shown))
    elseif cmd == "taille" then
        local n = tonumber(arg)
        if n and n >= 0.5 and n <= 3 then
            DB.clock.scale = n
            ApplyClock()
            Print("Taille de l'horloge : " .. n)
        else
            Print("Utilisation : /chill taille 1.5   (entre 0.5 et 3)")
        end
    elseif cmd == "12h" then
        DB.clock.h24 = false
    elseif cmd == "24h" then
        DB.clock.h24 = true
    elseif cmd == "recettes" or cmd == "recette" or cmd == "composants" then
        if arg == "reset" then
            DB.recipes.pos = nil
            Print("Position du panneau des composants remise par defaut.")
        else
            DB.recipes.shown = not DB.recipes.shown
            Print("Origine des composants (fenetre des metiers) " .. OnOff(DB.recipes.shown))
        end
        safe("recettes", RenderRecipePanel)
    elseif cmd == "prochaine" then
        DB.nextq.shown = not DB.nextq.shown
        ApplyNext()
        Print("Bouton prochaine quete " .. OnOff(DB.nextq.shown))
    elseif cmd == "lecture" then
        local n = tonumber(arg)
        if n then
            if n >= 1 and n <= 2 then
                DB.read.scale = n
                Print("Taille du texte de quete : " .. n)
            else
                Print("Utilisation : /chill lecture 1.4   (entre 1 et 2)")
            end
        else
            DB.read.enabled = not DB.read.enabled
            Print("Mode lecture " .. OnOff(DB.read.enabled))
        end
    elseif cmd == "quete" or cmd == "quoi" then
        local q = candidates[candIdx]
        if not q then Print("Aucune quete en cours.") return end
        Print("|cffffd100" .. q.title .. "|r (" .. q.zone .. ")")
        local sum = ObjectiveSummary(q.id)
        if sum then Print("Quoi faire : " .. sum) end
        for _, o in ipairs(Objectives(q.id)) do Print("  " .. ObjLine(o)) end
        local c = ChainText(q.id)
        if c then Print(c) end
    elseif cmd == "idee" or cmd == "idée" then
        local txt = (msg or ""):match("^%s*%S+%s*(.-)%s*$")
        local n = txt:lower():match("^suppr%s+(%d+)$")
        if n then
            n = tonumber(n)
            if DB.ideas and DB.ideas[n] then
                table.remove(DB.ideas, n)
                Print("Idee " .. n .. " supprimee.")
            else
                Print("Pas d'idee numero " .. n .. ".")
            end
        elseif txt == "" then
            ToggleIdeaBox()
        else
            AddIdea(txt)
        end
    elseif cmd == "idees" or cmd == "idées" then
        PrintIdeas()
    elseif cmd == "copier" or cmd == "claude" then
        -- on garde la casse de la question : on relit le message d'origine
        local q = (msg or ""):match("^%s*%S+%s*(.-)%s*$")
        ShowCopy(q)
    elseif cmd == "portee" or cmd == "portée" then
        DB.range.shown = not DB.range.shown
        UpdateRange()
        Print("Cadre de portee de l'ennemi " .. OnOff(DB.range.shown))
    elseif cmd == "auto" then
        DB.auto = not DB.auto
        Print("Parcours TomTom automatique (toute quete suivie) " .. OnOff(DB.auto))
    elseif cmd == "rappel" then
        DB.remind = not DB.remind
        Print("Rappel des quetes a rendre " .. OnOff(DB.remind))
    elseif cmd == "son" then
        DB.sound = not DB.sound
        Print("Son " .. OnOff(DB.sound))
    elseif cmd == "verrou" then
        DB.clock.locked = not DB.clock.locked
        Print("Deplacement " .. (DB.clock.locked and "|cffff5555verrouille|r" or "|cff55ff55possible|r"))
    elseif cmd == "reset" then
        DB.clock.point, DB.clock.x, DB.clock.y = defaults.clock.point, defaults.clock.x, defaults.clock.y
        DB.nextq.point, DB.nextq.x, DB.nextq.y = defaults.nextq.point, defaults.nextq.x, defaults.nextq.y
        DB.range.point, DB.range.x, DB.range.y = defaults.range.point, defaults.range.x, defaults.range.y
        ApplyClock()
        ApplyNext()
        ApplyRange()
        Print("Positions remises par defaut.")
    else
        Help()
    end
end

-- ChillQuest - la mort : la flèche TomTom guide vers le corps, puis revient à la quête une fois ressuscité.
-- Un petit cadre (déplaçable) donne la distance, un mot parlant et la tendance.
-- Fantôme = la flèche prend le corps à la place de la quête ; vivant = on remet la quête.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, Print, safe, Toast, On, TrendText = CQ.T, CQ.Print, CQ.safe, CQ.Toast, CQ.On, CQ.TrendText
local SavePos, ApplyPos, TomTomOK, DistanceTo = CQ.SavePos, CQ.ApplyPos, CQ.TomTomOK, CQ.DistanceTo
local DB
CQ.UseDB(function(db) DB = db end)

local corpseWp        -- { uid, m, x, y } : notre point vers le corps
local corpseQuest     -- quête dont le parcours a été remplacé (à remettre au retour à la vie)

local function CorpsePos()
    if not (C_DeathInfo and C_DeathInfo.GetCorpseMapPosition and C_Map and C_Map.GetBestMapForUnit) then return end
    local map, guard = C_Map.GetBestMapForUnit("player"), 0
    while map and map ~= 0 and guard < 8 do          -- le corps peut être sur la carte parente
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

-- indicateur de distance au corps : distance exacte (sur la carte du monde), mot parlant, couleur, et
-- tendance (tu te rapproches / tu t'éloignes). 40 = distance de réanimation du corps.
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
if CQ.Dress then CQ.Dress(corpseUi.bg, 0.7) end      -- allure commune (24/12)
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
if CQ.Grip then CQ.Grip(corpseUi) end

local function CorpseVerdict(d)
    if d <= CORPSE_RANGE then return T("Ressuscitable !", "Can resurrect!"), "55ff55" end
    if d <= 100 then return T("Tout près", "Very close"), "aaff44" end
    if d <= 250 then return T("Tu approches", "Getting close"), "ffff44" end
    if d <= 600 then return T("Loin", "Far"), "ff9933" end
    return T("Très loin", "Very far"), "ff5555"
end

local function UpdateCorpseUi()
    if not (DB and corpseWp) then corpseUi:Hide() corpseLastD, corpseTrend, corpseAnnounced = nil, nil, nil return end
    if not corpsePosApplied then ApplyPos(corpseUi, DB.corpseUi) corpsePosApplied = true end
    local d = DistanceTo(corpseWp.m, corpseWp.x, corpseWp.y)
    if d then
        local word, col = CorpseVerdict(d)
        if corpseLastD and math.abs(d - corpseLastD) >= 3 then corpseTrend = d < corpseLastD and -1 or 1 end
        if not corpseLastD or math.abs(d - corpseLastD) >= 3 then corpseLastD = d end
        corpseUi.head:SetText(T("Ton corps : ", "Your corpse: ") .. "|cff" .. col .. word .. "|r")
        corpseUi.dist:SetText(string.format(T("|cff%s%d m|r  %s", "|cff%s%d yd|r  %s"), col, math.floor(d + 0.5),
            TrendText(corpseTrend)))
        if d <= CORPSE_RANGE and not corpseAnnounced then
            corpseAnnounced = true
            Print("|cff55ff55" .. T("Tu es à portée de ton corps : tu peux ressusciter.",
                "Your corpse is in range: you can resurrect.") .. "|r")
            Toast("|cff55ff55" .. T("Ton corps est à portée", "Your corpse is in range") .. "|r\n|cffffd100"
                .. T("Tu peux ressusciter", "You can resurrect") .. "|r")
        end
    else
        corpseUi.head:SetText(T("Ton corps", "Your corpse"))
        corpseUi.dist:SetText("|cffaaaaaa " .. T("autre zone ou donjon", "other zone or dungeon") .. "|r")
    end
    corpseUi:Show()
end

-- la distance au corps est remise à jour toutes les 0,5 s, seulement tant qu'un corps est à rejoindre
local corpseTicker
local function TickCorpse() safe("distance corps", UpdateCorpseUi) end
local function WatchCorpse(on)
    if on and not corpseTicker then
        corpseTicker = C_Timer.NewTicker(0.5, TickCorpse)
    elseif not on and corpseTicker then
        corpseTicker:Cancel()
        corpseTicker = nil
    end
end

local function DropCorpseWaypoint()
    local c = corpseWp
    corpseWp = nil
    WatchCorpse(false)
    if c and c.uid and TomTomOK() and CQ.TomTom.RemoveWaypoint then pcall(CQ.TomTom.RemoveWaypoint, CQ.TomTom, c.uid) end
    UpdateCorpseUi()                    -- plus de corps : l'indicateur disparaît
end

-- appelée à chaque événement de mort/vie et toutes les 5 s : pose, déplace ou retire le point du corps
local function SyncCorpse()
    if not DB or DB.corpse == false then return end
    if not TomTomOK() then return end
    if UnitIsGhost and UnitIsGhost("player") then
        local m, x, y = CorpsePos()
        if not m then return end                      -- corps pas encore connu (esprit pas libéré)
        if corpseWp and corpseWp.m == m and corpseWp.x == x and corpseWp.y == y then return end
        local first = corpseWp == nil
        if first then corpseQuest = CQ.WaypointQuest() end
        DropCorpseWaypoint()
        local uid = CQ.TomTom:AddWaypoint(m, x, y, { title = T("Ton corps", "Your corpse"), from = "ChillQuest",
            persistent = false, crazy = true })
        if not uid then return end
        corpseWp = { uid = uid, m = m, x = x, y = y }
        UpdateCorpseUi()
        WatchCorpse(true)
        if first then
            Print("|cffffd100" .. T("Flèche TomTom vers ton corps.", "TomTom arrow to your corpse.") .. "|r |cff999999"
                .. T("La quête reviendra quand tu seras ressuscité.", "Your quest will come back once you are resurrected.") .. "|r")
        end
    elseif corpseWp then                              -- ressuscité : on retire le corps, on remet la quête
        DropCorpseWaypoint()
        local id = corpseQuest
        corpseQuest = nil
        if id and C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(id) then
            local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id) or "?"
            CQ.SetWaypoint({ id = id, title = title })
        end
    end
end

------------------------------------------------------------------ événements
-- vérification lente (le corps n'est connu qu'un moment après la libération de l'esprit) : très peu coûteuse
On("PLAYER_LOGIN", function()
    C_Timer.NewTicker(5, function() safe("corps", SyncCorpse) end)
end)

-- mort, libération de l'esprit, retour à la vie : le corps n'est connu qu'un instant après la libération
local function CheckCorpseSoon() C_Timer.After(1, function() safe("corps", SyncCorpse) end) end
On("PLAYER_DEAD", CheckCorpseSoon)
On("PLAYER_ALIVE", CheckCorpseSoon)            -- aussi envoyé en devenant fantôme
On("PLAYER_UNGHOST", CheckCorpseSoon)

CQ.OnLanguage(UpdateCorpseUi)
-- positions par défaut (options) : le cadre reprend tout de suite sa place
CQ.ApplyCorpsePos = function()
    if not DB then return end
    ApplyPos(corpseUi, DB.corpseUi)
    corpsePosApplied = true
end

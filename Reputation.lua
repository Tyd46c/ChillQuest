-- ChillQuest - réputation : à chaque gain (ou perte), une barre à l'écran montre la faction, le gain, le rang et
-- où tu en es (un message dans le tchat en plus, si on le veut) ; et la barre de réputation du jeu suit la
-- faction qui a le plus progressé.
--   * on compare les valeurs avant / après, sans lire le message du jeu : ça marche dans toutes les langues ;
--   * marche avec l'API du jeu moderne (C_Reputation) et avec l'ancienne (GetFactionInfo).
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, safe, Print = CQ.T, CQ.safe, CQ.Print
local DB
CQ.UseDB(function(db) DB = db end)

-- toutes les factions visibles : { [id ou nom] = { name, id, index, standing, min, max, value } }
local function Scan()
    local out = {}
    if C_Reputation and C_Reputation.GetNumFactions and C_Reputation.GetFactionDataByIndex then
        local okN, n = pcall(C_Reputation.GetNumFactions)
        for i = 1, (okN and tonumber(n)) or 0 do
            local ok, f = pcall(C_Reputation.GetFactionDataByIndex, i)
            if ok and type(f) == "table" and f.name and not (f.isHeader and not f.isHeaderWithRep) then
                out[f.factionID or f.name] = { name = f.name, id = f.factionID, index = i, standing = f.reaction,
                    min = f.currentReactionThreshold or 0, max = f.nextReactionThreshold or 0, value = f.currentStanding or 0,
                    watched = f.isWatched }
            end
        end
    elseif GetNumFactions and GetFactionInfo then
        local okN, n = pcall(GetNumFactions)
        for i = 1, (okN and tonumber(n)) or 0 do
            local ok, name, _, standing, min, max, value, _, _, isHeader, _, hasRep, watched, _, id = pcall(GetFactionInfo, i)
            if ok and name and (not isHeader or hasRep) then
                out[id or name] = { name = name, id = id, index = i, standing = standing, min = min or 0, max = max or 0,
                    value = value or 0, watched = watched }
            end
        end
    end
    return out
end

local function StandingName(s)
    local label = s and _G["FACTION_STANDING_LABEL" .. s]
    return type(label) == "string" and label or "?"
end

-- le message pour une faction qui a bougé de delta
local function Line(f, delta)
    local span = math.max(0, (f.max or 0) - (f.min or 0))
    local into = math.max(0, (f.value or 0) - (f.min or 0))
    local txt = string.format("|cff66ccff%s|r %s%+d|r", f.name, delta > 0 and "|cff55ff55" or "|cffff5555", delta)
    txt = txt .. "  " .. StandingName(f.standing)
    if span > 0 then
        txt = txt .. string.format(" %d / %d", into, span)
        if span > into then txt = txt .. "  |cff999999" .. string.format(T("(encore %d)", "(%d to go)"), span - into) .. "|r" end
    end
    return T("Réputation : ", "Reputation: ") .. txt
end
CQ.RepLine = Line

local before
local function Watch(f)
    if not (DB.rep.watch and f and not f.watched) then return end
    if C_Reputation and C_Reputation.SetWatchedFactionByID and f.id then
        pcall(C_Reputation.SetWatchedFactionByID, f.id)
    elseif SetWatchedFactionIndex and f.index then
        pcall(SetWatchedFactionIndex, f.index)
    end
end

------------------------------------------------------------------ la barre à l'écran
-- (demandée le 20/12 : un pirate de la Voile sanglante fait bouger 5 factions d'un coup, 5 lignes de tchat à
-- chaque fois) : une barre fine par faction qui vient de bouger, la plus récente en haut, 5 au plus ; le tout
-- disparaît une minute après le dernier gain. Alt + glisser pour la déplacer.
local ROWS, ROW_H, BAR_W, SHOW_FOR = 5, 16, 280, 60
local panel = CreateFrame("Frame", "ChillQuestRepBar", UIParent)
panel:SetSize(BAR_W + 8, ROW_H + 8)
panel:SetPoint("TOP", UIParent, "TOP", 0, -190)
panel:SetFrameStrata("MEDIUM")
panel:Hide()
panel.bg = panel:CreateTexture(nil, "BACKGROUND")
panel.bg:SetAllPoints()
panel.bg:SetColorTexture(0, 0, 0, 0.5)
if CQ.Dress then CQ.Dress(panel.bg, 0.75) end      -- allure commune (24/12)
if CQ.Movable then CQ.Movable(panel, "repbar", true) end

local rows = {}
local function Row(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("StatusBar", nil, panel)
    r:SetSize(BAR_W, ROW_H - 2)
    r:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -4 - (i - 1) * ROW_H)
    r:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.bg:SetColorTexture(0.15, 0.15, 0.15, 0.8)
    r.left = r:CreateFontString(nil, "OVERLAY")
    r.left:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    r.left:SetPoint("LEFT", 4, 0)
    r.right = r:CreateFontString(nil, "OVERLAY")
    r.right:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    r.right:SetPoint("RIGHT", -4, 0)
    rows[i] = r
    return r
end

local recent = {}          -- { { key, f, gain, t }, ... } : les factions qui viennent de bouger
local hideAt = 0

local function StandingColor(s)
    local c = s and FACTION_BAR_COLORS and FACTION_BAR_COLORS[s]
    if c and c.r then return c.r, c.g, c.b end
    return 0.2, 0.6, 1
end

local function Draw()
    if not (DB and DB.rep.on and DB.rep.bar) or #recent == 0 then panel:Hide() return end
    for i, e in ipairs(recent) do
        local f, r = e.f, Row(i)
        local span = math.max(1, (f.max or 0) - (f.min or 0))
        local into = math.max(0, math.min(span, (f.value or 0) - (f.min or 0)))
        r:SetMinMaxValues(0, span)
        r:SetValue(into)
        r:SetStatusBarColor(StandingColor(f.standing))
        r.left:SetText(string.format("%s  %s%+d|r", f.name, e.gain >= 0 and "|cff55ff55" or "|cffff5555", e.gain))
        r.right:SetText(string.format("%s  %d / %d", StandingName(f.standing), into, span))
        r:Show()
    end
    for i = #recent + 1, #rows do rows[i]:Hide() end
    panel:SetHeight(#recent * ROW_H + 6)
    panel:Show()
end
CQ.RepRows = function() return recent end

-- une faction a bougé de delta : elle remonte en haut ; ses gains s'additionnent tant que la barre est là
local function Remember(key, f, delta)
    local now = GetTime()
    for i, e in ipairs(recent) do
        if e.key == key then
            table.remove(recent, i)
            if now < hideAt then delta = delta + e.gain end
            break
        end
    end
    table.insert(recent, 1, { key = key, f = f, gain = delta, t = now })
    while #recent > ROWS do table.remove(recent) end
end

local function Compare()
    local now = Scan()
    if not before then before = now return end
    if not (DB and DB.rep.on) then before = now return end
    if GetTime() >= hideAt then recent = {} end           -- barre disparue : on repart de zéro
    local changed = {}
    for key, f in pairs(now) do
        local old = before[key]
        if old and f.value ~= old.value then changed[#changed + 1] = { key = key, f = f, delta = f.value - old.value } end
    end
    before = now
    if #changed == 0 then return end
    -- le plus gros gain en haut (et c'est lui que la barre du jeu suit)
    table.sort(changed, function(a, b) if a.delta ~= b.delta then return a.delta < b.delta end return a.f.name > b.f.name end)
    for _, c in ipairs(changed) do
        if DB.rep.chat then Print(Line(c.f, c.delta)) end
        Remember(c.key, c.f, c.delta)
    end
    hideAt = GetTime() + SHOW_FOR
    Draw()
    local top = changed[#changed]
    if top.delta > 0 then Watch(top.f) end
    C_Timer.After(SHOW_FOR + 0.1, function()
        if GetTime() >= hideAt then recent = {} panel:Hide() end
    end)
end
CQ.RepCompare = function() safe("réputation", Compare) end

local pending = false
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "UPDATE_FACTION" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", CQ.Auto(function(_, event)
    if event == "PLAYER_ENTERING_WORLD" then
        before = nil
        C_Timer.After(3, CQ.RepCompare)                -- première lecture, rien à dire
        return
    end
    if pending then return end                          -- plusieurs UPDATE_FACTION d'affilée : une seule lecture
    pending = true
    C_Timer.After(0.5, function() pending = false CQ.RepCompare() end)
end))

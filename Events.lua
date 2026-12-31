-- ChillQuest - les événements du jeu (demandé le 30/12, l'idée d'EventTracker en simple) : foire de
-- Sombrelune, fêtes... lus dans le calendrier du jeu (aucune date écrite dans l'addon). Un bouton sous
-- l'horloge donne la liste sur 30 jours ; une fois par jour, un rappel à l'écran dit ce qui est en cours.
local ADDON, CQ = ...
local C_Timer = CQ.Timer
local T, safe, On, Tip, TipHide = CQ.T, CQ.safe, CQ.On, CQ.Tip, CQ.TipHide
local DB
CQ.UseDB(function(db) DB = db end)

local AHEAD = 30

local function Stamp(t) return time({ year = t.year, month = t.month, day = t.monthDay or t.day, hour = 12 }) end

-- { { title, now = true/false, days = avant le début ou avant la fin } } ; nil : pas de calendrier
local function Upcoming()
    local cal = C_Calendar
    if not (cal and cal.GetMonthInfo and cal.GetNumDayEvents and cal.GetDayEvent and C_DateAndTime
        and C_DateAndTime.GetCurrentCalendarTime) then return nil end
    local today = C_DateAndTime.GetCurrentCalendarTime()
    local shown = cal.GetMonthInfo(0)
    if not (today and shown) then return nil end
    local offset = (today.year - shown.year) * 12 + today.month - shown.month
    local info = cal.GetMonthInfo(offset)
    if not info then return nil end
    local list, seen = {}, {}
    local day, last = today.monthDay, info.numDays
    for ahead = 0, AHEAD do
        if day > last then
            offset, day = offset + 1, 1
            info = cal.GetMonthInfo(offset)
            if not info then break end
            last = info.numDays
        end
        for i = 1, cal.GetNumDayEvents(offset, day) or 0 do
            local e = cal.GetDayEvent(offset, day, i)
            if e and e.calendarType == "HOLIDAY" and e.title and not seen[e.title] then
                seen[e.title] = true
                local item = { title = e.title, now = ahead == 0, days = ahead }
                if ahead == 0 and e.endTime then
                    item.days = math.max(0, math.floor((Stamp(e.endTime) - Stamp(today)) / 86400 + 0.5))
                end
                list[#list + 1] = item
            end
        end
        day = day + 1
    end
    return list, today
end

local function Line(e)
    if not e.now then return string.format(T("%s : dans %d j", "%s: in %d d"), e.title, e.days) end
    if e.days == 0 then return string.format(T("%s : dernier jour", "%s: last day"), e.title) end
    return string.format(T("%s : en cours, encore %d j", "%s: running, %d d left"), e.title, e.days)
end
CQ.EventLines = function()
    local list = Upcoming()
    if not list then return nil end
    local out = {}
    for _, e in ipairs(list) do out[#out + 1] = Line(e) end
    return out
end

local function Daily()
    if not DB or DB.events == false then return end
    local list, today = Upcoming()
    if not list then return end
    local stamp = today.year .. "-" .. today.month .. "-" .. today.monthDay
    if DB.eventsSeen == stamp then return end
    local now = {}
    for _, e in ipairs(list) do if e.now then now[#now + 1] = Line(e) end end
    if #now == 0 then return end
    DB.eventsSeen = stamp
    CQ.Notify("|cffffd100" .. table.concat(now, ", ") .. "|r")
end
CQ.EventsDaily = Daily

On("PLAYER_LOGIN", function()
    C_Timer.After(8, function()
        safe("événements", function()
            if C_Calendar and C_Calendar.OpenCalendar then C_Calendar.OpenCalendar() end     -- demande les données
        end)
        C_Timer.After(6, function() safe("événements", Daily) end)
    end)
end)

------------------------------------------------------------------ Hybris Guild Manager (demandé le 31/12)
-- Un autre addon, d'un autre auteur : quand il est installé et qu'on est dans une guilde, un bouton de
-- l'horloge l'ouvre (par sa propre commande /hgm ; rien n'est repris de son code).
On("PLAYER_LOGIN", function()
    C_Timer.After(10, function()
        safe("hybris", function()
            if CQ.HybrisButton or not (CQ.AddClockButton and CQ.AddOnLoaded("HybrisGuildManager")) then return end
            if not (IsInGuild and IsInGuild()) then return end
            if InCombatLockdown and InCombatLockdown() then return end
            local btn = CQ.MakeButton(CQ.clock or UIParent, nil, nil, 18, 0, 0, 0)
            CQ.Discreet(btn, "Interface\\AddOns\\HybrisGuildManager\\media\\HGMIcon")
            btn:SetScript("OnClick", function()
                local open = SlashCmdList and SlashCmdList.HYBRISGUILDMANAGER
                if open then safe("hybris", open, "") end
            end)
            btn:SetScript("OnEnter", function(self)
                Tip(self, "Hybris Guild Manager", 1, 0.82, 0)
                GameTooltip:AddLine(T("Clic : ouvrir la fenêtre de guilde.", "Click: open the guild window."), 1, 1, 1)
                GameTooltip:Show()
            end)
            btn:SetScript("OnLeave", TipHide)
            CQ.HybrisButton = btn
            CQ.AddClockButton(btn, "btnHybris")
            CQ.LayoutClockRow1()
        end)
    end)
end)

if CQ.AddClockButton and CQ.MakeButton then
    local btn = CQ.MakeButton(CQ.clock or UIParent, nil, nil, 18, 0, 0, 0)
    CQ.Discreet(btn, "Interface\\Icons\\INV_Misc_Ticket_Tarot_Madness")
    local function List(self)
        if C_Calendar and C_Calendar.OpenCalendar then pcall(C_Calendar.OpenCalendar) end
        Tip(self, T("Événements (30 jours)", "Events (30 days)"), 1, 0.82, 0)
        local lines = CQ.EventLines()
        if not lines then
            GameTooltip:AddLine(T("Le calendrier du jeu n'est pas disponible.", "The game calendar is not available."), 1, 1, 1, true)
        elseif #lines == 0 then
            GameTooltip:AddLine(T("Rien de prévu.", "Nothing planned."), 1, 1, 1)
        else
            for _, l in ipairs(lines) do GameTooltip:AddLine(l, 1, 1, 1) end
        end
        GameTooltip:Show()
    end
    btn:SetScript("OnEnter", function(self) safe("événements", List, self) end)
    btn:SetScript("OnClick", function(self) safe("événements", List, self) end)
    btn:SetScript("OnLeave", TipHide)
    CQ.EventsButton = btn
    CQ.AddClockButton(btn, "btnEvents")
end

-- ChillQuest - compte à rebours de groupe (idée du 21/12, la partie la plus simple de DBM et BigWigs) :
-- en groupe, un petit bouton « Pull » : un clic lance un décompte de 10 secondes pour tout le groupe avant
-- d'attaquer le boss ; clic droit : l'annule. Le décompte du jeu (C_PartyInfo.DoCountdown) s'affiche chez
-- tout le monde, même sans addon ; sans lui, ChillQuest écrit le décompte dans le tchat du groupe.
-- Rien à l'écran quand tu es seul. Glisser pour le déplacer.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, safe, On, Print, Tip, TipHide = CQ.T, CQ.safe, CQ.On, CQ.Print, CQ.Tip, CQ.TipHide
local DB
CQ.UseDB(function(db) DB = db end)

local function InGroup() return (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid()) or false end
local function Channel() return (IsInRaid and IsInRaid()) and "RAID" or "PARTY" end

local btn = CreateFrame("Button", "ChillQuestPull", UIParent)
btn:SetSize(54, 22)
btn:SetPoint("TOP", 0, -160)
btn:SetFrameStrata("MEDIUM")
btn.bg = btn:CreateTexture(nil, "BACKGROUND")
btn.bg:SetAllPoints()
btn.bg:SetColorTexture(0.45, 0.12, 0.1, 0.85)
btn.txt = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
btn.txt:SetPoint("CENTER")
btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
btn:Hide()
CQ.Movable(btn, "pull")

-- décompte écrit dans le tchat (quand le jeu n'a pas le sien) : 10, 5, 3, 2, 1, puis « Go »
local ticket = 0
local function ChatCountdown(sec)
    ticket = ticket + 1
    local mine = ticket
    local say = function(msg) if mine == ticket then pcall(SendChatMessage, msg, Channel()) end end
    say(string.format(T("Pull dans %d s", "Pull in %d s"), sec))
    for _, at in ipairs({ 5, 3, 2, 1 }) do
        if at < sec then C_Timer.After(sec - at, function() say(tostring(at)) end) end
    end
    C_Timer.After(sec, function() say(T(">> Go ! <<", ">> Go! <<")) end)
end

local function Start()
    if not InGroup() then Print(T("Le compte à rebours sert en groupe.", "The countdown is for groups.")) return end
    local sec = (DB and DB.pull and tonumber(DB.pull.sec)) or 10
    if C_PartyInfo and C_PartyInfo.DoCountdown then
        local ok = pcall(C_PartyInfo.DoCountdown, sec)
        if ok then return "game" end
    end
    ChatCountdown(sec)
    return "chat"
end

local function Cancel()
    if C_PartyInfo and C_PartyInfo.DoCountdown then pcall(C_PartyInfo.DoCountdown, 0) end
    if ticket > 0 then
        ticket = ticket + 1        -- les messages encore prévus ne partiront pas
        pcall(SendChatMessage, T("Pull annulé", "Pull cancelled"), Channel())
    end
end
CQ.PullStart, CQ.PullCancel = Start, Cancel

btn:SetScript("OnClick", function(_, button)
    if button == "RightButton" then safe("pull", Cancel) else safe("pull", Start) end
end)
btn:SetScript("OnEnter", function(self)
    Tip(self, T("Compte à rebours", "Countdown"), 1, 0.82, 0)
    local sec = (DB and DB.pull and DB.pull.sec) or 10
    GameTooltip:AddLine(string.format(T("Clic : %d secondes pour tout le groupe avant le pull.",
        "Click: %d seconds for the whole group before the pull."), sec), 1, 1, 1, true)
    GameTooltip:AddLine(T("Clic droit : l'annuler.", "Right-click: cancel it."), 1, 1, 1)
    GameTooltip:AddLine(T("Glisser : déplacer", "Drag: move"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
btn:SetScript("OnLeave", TipHide)

btn.txt:SetText("Pull")

local function Update()
    if not DB then return end
    btn:SetShown(DB.pull.on and InGroup() and true or false)
end
CQ.UpdatePull = function() safe("pull", Update) end

On("PLAYER_LOGIN", CQ.UpdatePull)
On("GROUP_ROSTER_UPDATE", CQ.UpdatePull)

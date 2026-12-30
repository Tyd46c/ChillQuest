-- ChillQuest - compteur de récolte (demandé le 30/12, l'idée de Gathering en simple) : après une cueillette
-- ou un coup de pioche, une petite ligne donne le nombre de plantes et de filons de la séance, et le rythme
-- par heure. Elle s'efface après 10 minutes sans récolte ; le compte repart alors de zéro.
local ADDON, CQ = ...
local C_Timer = CQ.Timer
local T = CQ.T
local DB
CQ.UseDB(function(db) DB = db end)

local IDLE, RATE_AFTER = 600, 300

local box = CreateFrame("Frame", "ChillQuestGatherRate", UIParent)
box:SetSize(230, 18)
box:SetPoint("TOP", UIParent, "TOP", 0, -90)
box.bg = box:CreateTexture(nil, "BACKGROUND")
box.bg:SetAllPoints()
box.bg:SetColorTexture(0, 0, 0, 0.55)
box.text = box:CreateFontString(nil, "OVERLAY")
box.text:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
box.text:SetPoint("CENTER")
box:Hide()
if CQ.Movable then CQ.Movable(box, "gatherRate", true) end

local run, token = nil, 0
CQ.GatherCount = function(kind)
    if not DB or DB.gatherRate == false then return end
    local now = GetTime()
    if not run or now - run.last > IDLE then run = { start = now, herb = 0, ore = 0 } end
    run.last = now
    run[kind == "ore" and "ore" or "herb"] = run[kind == "ore" and "ore" or "herb"] + 1
    local text = string.format(T("Récolte : %d plantes, %d filons", "Gathering: %d herbs, %d veins"), run.herb, run.ore)
    local spent = now - run.start
    if spent >= RATE_AFTER then
        text = text .. string.format(T(" (%d par heure)", " (%d per hour)"), math.floor((run.herb + run.ore) * 3600 / spent + 0.5))
    end
    box.text:SetText(text)
    box:SetWidth(math.max(230, (box.text:GetStringWidth() or 0) + 20))
    box:Show()
    token = token + 1
    local mine = token
    C_Timer.After(IDLE, function() if mine == token then box:Hide() end end)
end

-- ChillQuest - compteur de récolte (demandé le 30/12, l'idée de Gathering en simple) : après une cueillette
-- un coup de pioche, un dépeçage ou une prise à la pêche, une petite ligne donne le compte de la séance pour
-- tes métiers, et le rythme par heure. Elle s'efface après 10 minutes sans récolte ; le compte repart alors de zéro.
local ADDON, CQ = ...
local C_Timer = CQ.Timer
local T, safe, On = CQ.T, CQ.safe, CQ.On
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

-- dans l'ordre d'affichage ; spells : les rangs du métier (la pêche, que tout le monde peut apprendre,
-- n'apparaît qu'après une prise)
local KINDS = {
    { "herb", "plantes %d", "herbs %d", spells = { 2366, 2368, 3570, 11993 } },
    { "ore", "filons %d", "veins %d", spells = { 2575, 2576, 3564, 10248 } },
    { "skin", "peaux %d", "skins %d", spells = { 8613, 8617, 8618, 10768 } },
    { "fish", "pêche %d", "fishing %d" },
}
local SKIN = { [8613] = true, [8617] = true, [8618] = true, [10768] = true }

local function Has(k)
    for _, id in ipairs(k.spells or {}) do
        if IsPlayerSpell and IsPlayerSpell(id) then return true end
    end
    return false
end

local run, token = nil, 0
-- la ligne montrée dans l'horloge ("" : rien, ou trop ancienne)
CQ.GatherLine = function()
    if not (run and DB and DB.gatherRate ~= false) or GetTime() - run.last > IDLE then return "" end
    return "|cff99dd77" .. (run.text or "") .. "|r"
end

CQ.GatherCount = function(kind)
    if not DB or DB.gatherRate == false then return end
    local now = GetTime()
    if not run or now - run.last > IDLE then run = { start = now, total = 0 } end
    run.last = now
    run[kind] = (run[kind] or 0) + 1
    run.total = run.total + 1
    local parts = {}
    for _, k in ipairs(KINDS) do
        local n = run[k[1]] or 0
        if n > 0 or Has(k) then parts[#parts + 1] = string.format(T(k[2], k[3]), n) end
    end
    local text = string.format(T("Récolte : %s", "Gathering: %s"), table.concat(parts, ", "))
    local spent = now - run.start
    if spent >= RATE_AFTER then
        text = text .. string.format(T(" (%d par heure)", " (%d per hour)"), math.floor(run.total * 3600 / spent + 0.5))
    end
    run.text = text
    box.text:SetText(text)
    box:SetWidth(math.max(230, (box.text:GetStringWidth() or 0) + 20))
    box:SetShown(not (ChillQuestClock and ChillQuestClock:IsShown()))
    token = token + 1
    local mine = token
    C_Timer.After(IDLE, function() if mine == token then box:Hide() end end)
end

On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
    if unit == "player" and CQ.Plain(spellID) and SKIN[spellID] then safe("récolte", CQ.GatherCount, "skin") end
end)
-- une prise : le butin qui s'ouvre après la pêche
On("LOOT_OPENED", function()
    if IsFishingLoot and IsFishingLoot() then safe("récolte", CQ.GatherCount, "fish") end
end)

-- ChillQuest - survie (demandé le 01/01, avant le mode Hardcore) :
--   * respiration et fatigue : alarme quand il reste peu de temps ;
--   * ennemi dangereux ciblé : élite (hors instance) ou bien plus haut niveau que toi ; et le même
--     avertissement dès que sa barre de vie apparaît, avant de le cibler ;
--   * quête acceptée dangereuse : en groupe, ou bien plus haut niveau que toi ;
--   * « prêt à repartir » quand la vie et la mana sont pleines pendant que tu manges ou bois ;
--   * en quittant une ville ou une auberge : rappel s'il manque une potion de soins ou un bandage.
-- Rien ne tourne en continu : des événements du jeu et des minuteries.
local ADDON, CQ = ...
local T, safe, On = CQ.T, CQ.safe, CQ.On
local C_Timer = CQ.Timer
local DB
CQ.UseDB(function(db) DB = db end)

local function Read(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, a = pcall(f, ...)
    if ok and CQ.Plain(a) then return a end
end

------------------------------------------------------------------ respiration et fatigue
local WARN = { 20, 8 }                  -- secondes restantes
local turn = {}                         -- [minuterie] = numéro : une nouvelle ligne annule les anciennes alarmes
local TEXTS = {
    BREATH = function(s) return string.format(T("Remonte respirer ! Encore %d s", "Come up for air! %d s left"), s) end,
    EXHAUSTION = function(s) return string.format(T("Fatigue : fais demi-tour ! Encore %d s", "Fatigue: turn back! %d s left"), s) end,
}

local function Gasp(text)
    if DB.surv.breath == false or Read(UnitIsDeadOrGhost, "player") then return end
    CQ.Toast("|cffff5555" .. text .. "|r")
    if CQ.DangerTest then CQ.DangerTest() end           -- bord rouge et son d'alarme
end

local function Timer(name, value, _, scale, paused)
    local text = TEXTS[name]
    if not text then return end
    turn[name] = (turn[name] or 0) + 1
    if not (CQ.Plain(value) and CQ.Plain(scale)) or type(value) ~= "number" or type(scale) ~= "number" then return end
    if scale >= 0 or (paused and paused ~= 0) then return end        -- la jauge remonte
    local left, mine = value / 1000 / -scale, turn[name]
    for i, at in ipairs(WARN) do
        local wait, say = left - at, at
        if wait <= 0 then
            -- déjà sous ce seuil : une seule alarme, celle du seuil le plus bas atteint
            local lower = WARN[i + 1]
            wait, say = (not lower or left > lower) and 0 or nil, math.floor(left)
        end
        if wait then
            C_Timer.After(wait, function()
                if turn[name] == mine then safe("survie", Gasp, text(say)) end
            end)
        end
    end
end

On("MIRROR_TIMER_START", function(...) safe("survie", Timer, ...) end)
On("MIRROR_TIMER_STOP", function(name) if turn[name] then turn[name] = turn[name] + 1 end end)
On("PLAYER_DEAD", function() for name in pairs(turn) do turn[name] = turn[name] + 1 end end)

------------------------------------------------------------------ ennemi dangereux
local AGAIN, HIGHER, CALM = 120, 4, 20      -- CALM : entre deux alertes de loin (un camp d'élites en a dix)
local seen = {}
local lastFar

-- far : vu de loin, par sa barre de vie (les rares sont déjà annoncés par Rares.lua)
local function Look(unit, far)
    if not (DB and unit) then return end
    if DB.surv.foe == false then return end      -- « ennemi dangereux » coupé : de loin aussi (02/01)
    if far then
        if DB.surv.near == false or Read(IsInInstance) or Read(UnitOnTaxi, "player") then return end
        if lastFar and GetTime() - lastFar < CALM then return end
    end
    if not Read(UnitCanAttack, "player", unit) or Read(UnitIsPlayer, unit) then return end
    if Read(UnitIsDead, unit) then return end
    local mine, level = Read(UnitLevel, "player"), Read(UnitLevel, unit)
    local kind = Read(UnitClassification, unit)
    if far and DB.rares and DB.rares.on and (kind == "rare" or kind == "rareelite") then return end
    local skull = level == -1 or kind == "worldboss"
    local elite = (kind == "elite" or kind == "rareelite") and not Read(IsInInstance)    -- en donjon, tout l'est
    local high = mine and level and level - mine >= HIGHER
    if not (skull or elite or high) then return end
    local guid = Read(UnitGUID, unit)
    local now = GetTime()
    if guid then
        if seen[guid] and now - seen[guid] < AGAIN then return end
        seen[guid] = now
    end
    if far then lastFar = now end
    local what = (elite and (T("élite", "elite") .. " ") or "")
        .. ((skull or not level) and "??" or tostring(level))
    CQ.Toast("|cffff9933" .. string.format(T("Ennemi dangereux : %s (%s)", "Dangerous enemy: %s (%s)"),
        Read(UnitName, unit) or "?", what) .. "|r")
    if DB.sound and PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959) end
end

On("PLAYER_TARGET_CHANGED", function() safe("survie", Look, "target") end)
On("NAME_PLATE_UNIT_ADDED", function(unit) safe("survie", Look, unit, true) end)

------------------------------------------------------------------ quête dangereuse
local function Quest(id)
    if DB.surv.quest == false then return end
    local index = Read(C_QuestLog.GetLogIndexForQuestID, id)
    local info = index and C_QuestLog.GetInfo(index)
    if not info then return end
    local mine, level = Read(UnitLevel, "player"), tonumber(info.level) or 0
    local group = CQ.QuestTag and CQ.QuestTag({ id = id, group = info.suggestedGroup }) == "+"
        or (info.suggestedGroup or 0) > 1
    local high = mine and level - mine >= HIGHER
    if not (group or high) then return end
    CQ.Toast("|cffff9933" .. string.format(T("Quête dangereuse : %s (%s)", "Dangerous quest: %s (%s)"), info.title or "?",
        group and T("en groupe", "group") or (T("niveau", "level") .. " " .. level)) .. "|r")
end

On("QUEST_ACCEPTED", function(a, b)
    local id = b or a
    if id then C_Timer.After(1, function() safe("survie", Quest, id) end) end
end)

------------------------------------------------------------------ prêt à repartir
local MEALS = { 433, 430 }                  -- « Nourriture » et « Boisson » : leur nom dans la langue du jeu
local armed = false

local function Eating()
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return false end
    local names = { "Food", "Drink", "Nourriture", "Boisson" }
    for _, id in ipairs(MEALS) do
        local n = C_Spell and C_Spell.GetSpellName and Read(C_Spell.GetSpellName, id)
        if n then names[#names + 1] = n end
    end
    for _, n in ipairs(names) do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", n)
        if ok and aura then return true end
    end
    return false
end

local function Full()
    local h, hm = Read(UnitHealth, "player"), Read(UnitHealthMax, "player")
    local m, mm = Read(UnitPower, "player", 0), Read(UnitPowerMax, "player", 0)
    if not (h and hm and hm > 0) or h < hm then return false end
    return not (mm and mm > 0) or (m ~= nil and m >= mm)
end

local function Rest()
    if DB.surv.full == false or (InCombatLockdown and InCombatLockdown()) then armed = false return end
    -- armé seulement par un repas commencé alors qu'il manquait quelque chose
    if not Full() then
        armed = Eating()
    elseif armed then
        armed = false
        CQ.Toast("|cff66ff66" .. T("Prêt à repartir !", "Ready to go!") .. "|r")
        if DB.sound and PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE) or 878) end
    end
end

local rest = CreateFrame("Frame")
for _, e in ipairs({ "UNIT_HEALTH", "UNIT_POWER_UPDATE", "UNIT_AURA" }) do
    if rest.RegisterUnitEvent then pcall(rest.RegisterUnitEvent, rest, e, "player") else pcall(rest.RegisterEvent, rest, e) end
end
rest:SetScript("OnEvent", CQ.Auto(function(_, _, unit) if unit == "player" and DB then safe("survie", Rest) end end))

------------------------------------------------------------------ avant de partir
local QUIET, LEVEL = 600, 10
local resting, told

local function Leave()
    local now = Read(IsResting) and true or false
    local left = resting and not now
    resting = now
    if not left or DB.surv.town == false or not CQ.ConsScan then return end
    if (Read(UnitLevel, "player") or 1) < LEVEL or Read(UnitOnTaxi, "player") then return end
    if told and GetTime() - told < QUIET then return end
    local best = CQ.ConsScan()
    local missing = {}
    if not best.heal then missing[#missing + 1] = T("potion de soins", "healing potion") end
    if not best.bandage then missing[#missing + 1] = T("bandage", "bandage") end
    if #missing == 0 then return end
    told = GetTime()
    CQ.Toast("|cffffd100" .. T("Avant de partir, il te manque : ", "Before you go, you are missing: ")
        .. table.concat(missing, ", ") .. "|r")
end

On("PLAYER_ENTERING_WORLD", function() resting = Read(IsResting) and true or false end)
On("PLAYER_UPDATE_RESTING", function() safe("survie", Leave) end)

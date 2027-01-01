-- ChillQuest - survie (demandé le 01/01, avant le mode Hardcore) :
--   * respiration et fatigue : alarme quand il reste peu de temps ;
--   * ennemi dangereux ciblé : élite (hors instance) ou bien plus haut niveau que toi ;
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
local AGAIN, HIGHER = 120, 4
local seen = {}

local function Look()
    if DB.surv.foe == false then return end
    if not Read(UnitCanAttack, "player", "target") or Read(UnitIsPlayer, "target") then return end
    if Read(UnitIsDead, "target") then return end
    local mine, level = Read(UnitLevel, "player"), Read(UnitLevel, "target")
    local kind = Read(UnitClassification, "target")
    local skull = level == -1 or kind == "worldboss"
    local elite = (kind == "elite" or kind == "rareelite") and not Read(IsInInstance)    -- en donjon, tout l'est
    local high = mine and level and level - mine >= HIGHER
    if not (skull or elite or high) then return end
    local guid = Read(UnitGUID, "target")
    local now = GetTime()
    if guid then
        if seen[guid] and now - seen[guid] < AGAIN then return end
        seen[guid] = now
    end
    local what = (elite and (T("élite", "elite") .. " ") or "")
        .. ((skull or not level) and "??" or tostring(level))
    CQ.Toast("|cffff9933" .. string.format(T("Ennemi dangereux : %s (%s)", "Dangerous enemy: %s (%s)"),
        Read(UnitName, "target") or "?", what) .. "|r")
    if DB.sound and PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959) end
end

On("PLAYER_TARGET_CHANGED", function() safe("survie", Look) end)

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

-- ChillQuest - « ennemi en vue » (demandé le 30/12, l'idée de Spy en simple) : hors des instances, un joueur
-- de la faction adverse qui apparaît (plaque de nom, cible, survol) est annoncé à l'écran avec un son. Le
-- même joueur n'est pas répété avant 5 minutes. Rien n'est gardé sur les joueurs croisés.
local ADDON, CQ = ...
local T, safe, On = CQ.T, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local AGAIN = 300
local seen = {}

local function Plain(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, a = pcall(f, ...)
    if ok and CQ.Plain(a) then return a end
end

local function Look(unit)
    if not DB or DB.enemyNear == false or not unit then return end
    if Plain(IsInInstance) then return end
    if not (Plain(UnitIsPlayer, unit) and Plain(UnitCanAttack, "player", unit)) then return end
    local mine, theirs = Plain(UnitFactionGroup, "player"), Plain(UnitFactionGroup, unit)
    if not (mine and theirs) or mine == theirs then return end      -- duel : pas un ennemi
    local name = Plain(UnitName, unit)
    if not name then return end
    local now = GetTime()
    if seen[name] and now - seen[name] < AGAIN then return end
    seen[name] = now
    local level, class = Plain(UnitLevel, unit), Plain(UnitClass, unit)
    local what = (class and (class .. " ") or "") .. ((level and level > 0) and tostring(level) or "??")
    CQ.Toast("|cffff5555" .. string.format(T("Ennemi en vue : %s (%s)", "Enemy nearby: %s (%s)"), name, what) .. "|r")
    if DB.sound and PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959) end
end

local function See(unit) safe("ennemi en vue", Look, unit) end
On("NAME_PLATE_UNIT_ADDED", See)
On("PLAYER_TARGET_CHANGED", function() See("target") end)
On("UPDATE_MOUSEOVER_UNIT", function() See("mouseover") end)

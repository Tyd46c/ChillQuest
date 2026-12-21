-- ChillQuest - tes caractéristiques en un coup d'œil (idée du 21/12, comme Titan Panel Attributes) :
-- dans l'infobulle de l'horloge, tes chances de critique, de toucher, ta puissance d'attaque et des sorts,
-- l'esquive / la parade / le blocage, la régénération de mana. Seulement ce que le jeu donne et qui n'est pas
-- nul : un guerrier ne voit pas la puissance des sorts, un mage ne voit pas la parade.
local ADDON, CQ = ...
local T = CQ.T
local DB
CQ.UseDB(function(db) DB = db end)

local function Num(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if not ok then return nil end
    return CQ.Plain(a) and tonumber(a) or nil, CQ.Plain(b) and tonumber(b) or nil, CQ.Plain(c) and tonumber(c) or nil
end

local function Pct(v)
    local s = string.format("%.1f", v)
    return T((s:gsub("%.", ",")) .. " %", s .. "%")
end

-- meilleure valeur sur les écoles de magie (2 sacré ... 7 arcanes)
local function BestSchool(fn)
    if type(fn) ~= "function" then return nil end
    local best
    for school = 2, 7 do
        local v = Num(fn, school)
        if v and (not best or v > best) then best = v end
    end
    return best
end

-- lignes { libellé, valeur } (pour l'infobulle et les tests)
local function StatLines()
    local L = {}
    local function add(fr, en, v) L[#L + 1] = { T(fr, en), v } end
    local base, pos, neg = Num(UnitAttackPower, "player")
    local ap = base and (base + (pos or 0) + (neg or 0))
    local mana = select(1, Num(UnitPowerType, "player")) == 0
    if ap and ap > 0 then add("Puissance d'attaque", "Attack power", tostring(math.floor(ap))) end
    local crit = Num(GetCritChance)
    if crit and crit > 0 then add("Critique (mêlée)", "Crit (melee)", Pct(crit)) end
    local rcrit = Num(GetRangedCritChance)
    local _, class = UnitClass("player")
    if class == "HUNTER" and rcrit and rcrit > 0 then add("Critique (distance)", "Crit (ranged)", Pct(rcrit)) end
    local hit = Num(GetHitModifier)
    if hit and hit > 0 then add("Toucher", "Hit", Pct(hit)) end
    if mana then
        local sp = BestSchool(GetSpellBonusDamage)
        if sp and sp > 0 then add("Puissance des sorts", "Spell power", tostring(math.floor(sp))) end
        local heal = Num(GetSpellBonusHealing)
        if heal and heal > 0 then add("Bonus aux soins", "Bonus healing", tostring(math.floor(heal))) end
        local scrit = BestSchool(GetSpellCritChance)
        if scrit and scrit > 0 then add("Critique (sorts)", "Crit (spells)", Pct(scrit)) end
        local shit = Num(GetSpellHitModifier)
        if shit and shit > 0 then add("Toucher (sorts)", "Hit (spells)", Pct(shit)) end
        local regen, casting = Num(GetManaRegen)
        if regen and regen > 0 then
            add("Mana par seconde", "Mana per second",
                string.format(T("%d (%d en lançant)", "%d (%d while casting)"), math.floor(regen + 0.5), math.floor((casting or 0) + 0.5)))
        end
    end
    local dodge = Num(GetDodgeChance)
    if dodge and dodge > 0 then add("Esquive", "Dodge", Pct(dodge)) end
    local parry = Num(GetParryChance)
    if parry and parry > 0 then add("Parade", "Parry", Pct(parry)) end
    local block = Num(GetBlockChance)
    if block and block > 0 then add("Blocage", "Block", Pct(block)) end
    local _, armor = Num(UnitArmor, "player")
    if armor and armor > 0 then add("Armure", "Armor", tostring(math.floor(armor))) end
    return L
end
CQ.StatLines = StatLines

CQ.StatsTip = function(tip)
    if not (DB and DB.stats and DB.stats.on) then return end
    local L = StatLines()
    if #L == 0 then return end
    tip:AddLine(" ")
    tip:AddLine(T("Tes caractéristiques", "Your stats"), 1, 0.82, 0)
    for _, l in ipairs(L) do tip:AddDoubleLine(l[1], l[2], 1, 1, 1, 1, 1, 1) end
end

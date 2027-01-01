-- ChillQuest - la limite des donjons (idée du 21/12, comme Nova Instance Tracker, en simple) :
-- le jeu n'accepte que 5 donjons différents par heure (pour tout le compte). ChillQuest compte tes entrées :
--   * en entrant dans un NOUVEAU donjon : « donjon 3 sur 5 cette heure-ci », et quand une place se libère ;
--   * dans l'infobulle de l'horloge : combien d'entrées dans l'heure, et dans combien de temps une place se libère ;
--   * en sortant : le bilan du passage (durée, or gagné, XP gagnée).
-- Revenir dans le même donjon (après une mort, par exemple) ne compte pas ; après « réinitialiser les
-- donjons », la prochaine entrée compte de nouveau.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, safe, On, Print = CQ.T, CQ.safe, CQ.On, CQ.Print
local DB
CQ.UseDB(function(db) DB = db end)

local LIMIT, HOUR = 5, 3600

local function Enabled() return DB and DB.inst and DB.inst.on end

-- entrées de la dernière heure (les plus vieilles sont oubliées)
local function Recent()
    local now, keep = time(), {}
    for _, e in ipairs(DB.inst.list or {}) do
        if now - (e.t or 0) < HOUR then keep[#keep + 1] = e end
    end
    DB.inst.list = keep
    return keep
end

-- nombre d'entrées dans l'heure, et secondes avant qu'une place se libère (0 : il en reste)
local function Status()
    local list = Recent()
    local wait = 0
    if #list >= LIMIT then wait = HOUR - (time() - list[#list - LIMIT + 1].t) end
    return #list, wait
end
CQ.InstanceStatus = Status

local function Mins(sec) return math.max(1, math.floor(sec / 60 + 0.5)) end

------------------------------------------------------------------ le passage en cours
local run         -- { name, start, money, xp, lastXP, lastMax }

local function XPGain()
    if not run then return 0 end
    local cur, max = UnitXP("player") or 0, UnitXPMax("player") or 0
    local gain = cur - (run.lastXP or cur)
    if gain < 0 then gain = gain + (run.lastMax or max) end           -- niveau gagné entre deux mesures
    run.xp = (run.xp or 0) + gain
    run.lastXP, run.lastMax = cur, max
    return run.xp
end
On("PLAYER_XP_UPDATE", function() if run then safe("donjons", XPGain) end end)

-- ce que j'ai ramassé de vert ou mieux pendant le passage (01/01)
local function MyLoot(msg)
    if not (run and type(msg) == "string" and CQ.Plain(msg)) then return end
    local got = false
    for _, f in ipairs({ LOOT_ITEM_SELF or "You receive loot: %s.", LOOT_ITEM_PUSHED_SELF or "You receive item: %s.",
        LOOT_ITEM_SELF_MULTIPLE or "You receive loot: %sx%d.", LOOT_ITEM_PUSHED_SELF_MULTIPLE or "You receive item: %sx%d." }) do
        local start = f:match("^(.-)%%s")
        if start and start ~= "" and msg:sub(1, #start) == start then got = true break end
    end
    local link = got and msg:match("|c.-|Hitem:.-|h|r")
    if not link then return end
    local quality = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(link)
    if not quality and GetItemInfo then quality = select(3, GetItemInfo(link)) end
    if (quality or 0) < 2 then return end
    run.loot = run.loot or {}
    run.loot[#run.loot + 1] = link
end
On("CHAT_MSG_LOOT", function(msg) if run then safe("donjons", MyLoot, msg) end end)

local function EndRun()
    if not run then return end
    local dur = time() - run.start
    local money = (GetMoney() or 0) - run.money
    local xp = XPGain()
    local r = run
    run = nil
    if dur < 60 then return end
    Print(string.format(T("Fin de %s : %s, %s%s, %d XP.", "End of %s: %s, %s%s, %d XP."), r.name, CQ.FmtDur(dur),
        money < 0 and "-" or "+", CQ.Money(math.abs(money)), xp))
    if r.loot then
        local shown = table.concat(r.loot, " ", 1, math.min(#r.loot, 5))
        if #r.loot > 5 then shown = shown .. " +" .. (#r.loot - 5) end
        Print(string.format(T("Butin : %s", "Loot: %s"), shown))
    end
end

local function Enter(name)
    local list = Recent()
    local seen = false                -- déjà entré dans l'heure, sans réinitialisation : on y revient (mort, sortie...)
    for _, e in ipairs(list) do if e.n == name and not e.r then seen = true end end
    if not seen then
        list[#list + 1] = { t = time(), n = name }
        local n, wait = Status()
        local msg = string.format(T("Donjon %d sur %d cette heure-ci (%s).", "Dungeon %d of %d this hour (%s)."), n, LIMIT, name)
        if n >= LIMIT then
            msg = msg .. " |cffff7777" .. string.format(T("Limite atteinte : prochaine place dans %d min.",
                "Limit reached: next slot in %d min."), Mins(wait)) .. "|r"
        elseif n == LIMIT - 1 then
            msg = msg .. " |cffffd100" .. T("Plus qu'une place.", "Only one slot left.") .. "|r"
        end
        if n >= LIMIT - 1 then CQ.Notify(msg) else Print(msg) end
    end
    if not run or run.name ~= name then
        run = { name = name, start = time(), money = GetMoney() or 0, xp = 0, lastXP = UnitXP("player") or 0, lastMax = UnitXPMax("player") or 0 }
    end
end

On("PLAYER_ENTERING_WORLD", function()
    if not Enabled() or not (IsInInstance and GetInstanceInfo) then return end
    safe("donjons", function()
        local inside, kind = IsInInstance()
        if inside and (kind == "party" or kind == "raid") then
            local name = GetInstanceInfo()
            if type(name) == "string" and name ~= "" then Enter(name) end
        else
            EndRun()
        end
    end)
end)

-- « Mortemines a été réinitialisé. » : la prochaine entrée comptera
local RESET = (type(INSTANCE_RESET_SUCCESS) == "string" and INSTANCE_RESET_SUCCESS) or "%s has been reset."
local RESET_PATTERN = "^" .. RESET:gsub("[%^%$%(%)%.%[%]%*%+%-%?%%]", "%%%0"):gsub("%%%%s", "(.+)") .. "$"
On("CHAT_MSG_SYSTEM", function(msg)
    if not Enabled() or type(msg) ~= "string" then return end
    local which = msg:match(RESET_PATTERN)
    if not which then return end
    for _, e in ipairs(DB.inst.list or {}) do
        if e.n == which then e.r = true end            -- réinitialisé : y entrer de nouveau comptera
    end
end)

-- une place se libère : on le dit (vérifié une fois par minute, seulement si la limite était atteinte)
local full = false
C_Timer.NewTicker(60, function()
    if not Enabled() then return end
    local n = Status()
    if n >= LIMIT then full = true
    elseif full then
        full = false
        CQ.Notify(T("Une place de donjon s'est libérée.", "A dungeon slot is free again."))
    end
end)

-- infobulle de l'horloge
CQ.InstanceTip = function(tip)
    if not Enabled() then return end
    local n, wait = Status()
    if n == 0 then return end
    tip:AddDoubleLine(T("Donjons cette heure", "Dungeons this hour"),
        string.format("%d / %d", n, LIMIT) .. (wait > 0 and string.format(T(" (place dans %d min)", " (slot in %d min)"), Mins(wait)) or ""),
        1, 1, 1, n >= LIMIT and 1 or 1, n >= LIMIT and 0.45 or 1, n >= LIMIT and 0.45 or 1)
end

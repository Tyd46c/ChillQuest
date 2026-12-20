-- ChillQuest - réputation : à chaque gain (ou perte), un message dit la faction, le gain, le rang et ce qu'il
-- reste avant le rang suivant ; et la barre de réputation du jeu suit la dernière faction qui a bougé.
--   * on compare les valeurs avant / après, sans lire le message du jeu : ça marche dans toutes les langues ;
--   * marche avec l'API du jeu moderne (C_Reputation) et avec l'ancienne (GetFactionInfo).
local ADDON, CQ = ...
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

local function Compare()
    local now = Scan()
    if not before then before = now return end
    if not (DB and DB.rep.on) then before = now return end
    local last
    for key, f in pairs(now) do
        local old = before[key]
        if old and f.value ~= old.value then
            Print(Line(f, f.value - old.value))
            if f.value > old.value then last = f end
        end
    end
    before = now
    if last then Watch(last) end
end
CQ.RepCompare = function() safe("réputation", Compare) end

local pending = false
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "UPDATE_FACTION" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" then
        before = nil
        C_Timer.After(3, CQ.RepCompare)                -- première lecture, rien à dire
        return
    end
    if pending then return end                          -- plusieurs UPDATE_FACTION d'affilée : une seule lecture
    pending = true
    C_Timer.After(0.5, function() pending = false CQ.RepCompare() end)
end)

-- ChillQuest - remerciement automatique : quand un joueur te donne un buff (Intelligence des arcanes,
-- Marque du fauve...), ton personnage le remercie avec l'émote du jeu (/merci : animation et voix).
-- Idée de Kindred, en simple. Sur ce jeu, le journal de combat est fermé aux addons : on regarde les
-- buffs qui t'arrivent (événement UNIT_AURA) et qui les a lancés.
-- Pour ne pas fatiguer les autres :
--   * seulement les vrais buffs (2 minutes ou plus), pas les soins sur la durée ;
--   * pas en combat, pas en groupe (ton soigneur te buffe sans arrêt), pas dans les 5 s qui suivent un
--     écran de chargement (les buffs déjà là reviennent tous d'un coup) ;
--   * une fois toutes les 10 minutes au plus pour le même joueur.
-- Le jeu cache parfois ces informations (valeurs « secrètes ») : on ne dit alors rien. Si le jeu refuse
-- l'émote, on n'essaie plus de la session.
-- Si Kindred est encore chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, Print, safe, On = CQ.T, CQ.Print, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local MIN_DURATION = 120     -- secondes : en dessous, ce n'est pas un buff qu'on « donne »
local AGAIN = 600            -- secondes avant de remercier de nouveau le même joueur
local SETTLE = 5             -- secondes de calme après un écran de chargement

local lastThanks = {}        -- [GUID du joueur] = moment du dernier merci
local quietUntil = 0
local refused = false

local function Active()
    return DB ~= nil and DB.thanks.on and not refused and not CQ.AddOnLoaded("Kindred")
end

-- valeur lisible (pas cachée par le jeu)
local Plain = CQ.Plain                 -- valeur lisible (ni « secrète » ni interdite) : ChillQuest.lua

local function PlayerName(guid)
    if type(GetPlayerInfoByGUID) ~= "function" then return nil end
    local ok, _, _, _, _, _, name, realm = pcall(GetPlayerInfoByGUID, guid)
    if not ok or not Plain(name) or type(name) ~= "string" or name == "" then return nil end
    -- WoW Forever donne parfois un nom de famille : le nom complet suffit alors, sans royaume
    local okR, surnames = pcall(RegionalUniqueNamesEnabled or function() return false end)
    if okR and surnames == true then return name end
    if Plain(realm) and type(realm) == "string" and realm ~= "" then
        local home = (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName()) or ""
        realm = realm:gsub("[%s%-]", "")
        if realm ~= home:gsub("[%s%-]", "") then return name .. "-" .. realm end
    end
    return name
end

local function SendThanks(name, guid, spell)
    if not Active() or InCombatLockdown() then return end
    local ok, restricted
    if C_ChatInfo and type(C_ChatInfo.PerformEmote) == "function" then
        ok, restricted = pcall(C_ChatInfo.PerformEmote, "THANK", name, true)
        if ok and restricted == true then ok = false end          -- le jeu répond « restreint »
    elseif type(DoEmote) == "function" then
        ok = pcall(DoEmote, "THANK", name)
    end
    if not ok then
        refused = true
        Print("|cff999999" .. T("Le jeu refuse l'émote /merci : remerciements arrêtés pour cette session.",
            "The game refuses the /thank emote: thanks stopped for this session.") .. "|r")
        return
    end
    lastThanks[guid] = GetTime()
    Print("|cff999999" .. string.format(T("Merci envoyé à %s (%s).", "Thanked %s (%s)."), name, spell) .. "|r")
end

-- un buff qui vient d'arriver sur toi : faut-il remercier ? (lu en pcall : une valeur cachée = on ne dit rien)
local function Consider(aura)
    if type(aura) ~= "table" or not Plain(aura.isHelpful) or aura.isHelpful == false then return end
    local duration, name = aura.duration, aura.name
    if not (Plain(duration) and type(duration) == "number" and duration >= MIN_DURATION) then return end
    local guid
    local src = aura.sourceUnit
    if Plain(src) and type(src) == "string" and src ~= "" then guid = UnitGUID(src) end
    if not guid and C_UnitAuras and C_UnitAuras.GetAuraCasterGUID and Plain(aura.auraInstanceID) then
        guid = C_UnitAuras.GetAuraCasterGUID("player", aura.auraInstanceID)
    end
    if not (Plain(guid) and type(guid) == "string" and guid:match("^Player%-")) then return end
    if guid == UnitGUID("player") then return end
    if lastThanks[guid] and GetTime() - lastThanks[guid] < AGAIN then return end
    local who = PlayerName(guid)
    if not who then return end
    lastThanks[guid] = GetTime()                  -- plusieurs buffs du même joueur : un seul merci
    local spell = (Plain(name) and type(name) == "string") and name or T("un buff", "a buff")
    C_Timer.After(1 + math.random() * 1.5, function() safe("merci", SendThanks, who, guid, spell) end)
end

local watch = CreateFrame("Frame")
watch:RegisterUnitEvent("UNIT_AURA", "player")
watch:SetScript("OnEvent", CQ.Auto(function(_, _, unit, info)
    if unit ~= "player" or not Active() or GetTime() < quietUntil or InCombatLockdown() then return end
    if IsInGroup and IsInGroup() and not DB.thanks.group then return end
    if type(info) ~= "table" or not Plain(info) then return end
    local ok, full, added = pcall(function() return info.isFullUpdate, info.addedAuras end)
    if not ok or full == true or type(added) ~= "table" then return end     -- tout recompté : rien de nouveau
    for _, aura in ipairs(added) do pcall(Consider, aura) end
end))

On("PLAYER_ENTERING_WORLD", function() quietUntil = GetTime() + SETTLE end)

-- /chill merci [groupe]
local function ThanksCommand(arg)
    if arg == "groupe" or arg == "group" then
        DB.thanks.group = not DB.thanks.group
    else
        DB.thanks.on = not DB.thanks.on
    end
    local function yes(v) return v and T("|cff55ff55oui|r", "|cff55ff55yes|r") or T("|cffff5555non|r", "|cffff5555no|r") end
    Print(string.format(T("Remerciement automatique : %s (aussi en groupe : %s).", "Automatic thanks: %s (also in a group: %s)."),
        yes(DB.thanks.on), yes(DB.thanks.group)))
end

CQ.ThanksCommand = ThanksCommand

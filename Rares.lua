-- ChillQuest - alerte « monstre rare » : un message, un bandeau et un son quand un monstre rare (portrait
-- au dragon argenté) apparaît près de toi : sa plaque de nom, ta cible, ou son repère sur la minicarte.
-- Idée de RareScanner, en très simple : pas de carte des rares, pas de liste de butin.
-- Le même monstre n'est annoncé qu'une fois toutes les 5 minutes.
-- Le jeu cache certaines informations sur les monstres dans certaines situations (valeurs « secrètes ») :
-- toute lecture qui échoue est simplement ignorée, sans message d'erreur.
-- Si RareScanner est encore chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local T, Print, On = CQ.T, CQ.Print, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local AGAIN = 300            -- secondes avant de réannoncer le même monstre
local seen = {}

local function Active() return DB ~= nil and DB.rares.on and not CQ.AddOnLoaded("RareScanner") end

local function Announce(key, name, extra)
    local now = GetTime()
    if seen[key] and now - seen[key] < AGAIN then return end
    seen[key] = now
    Print("|cffc0c0ff" .. string.format(T("Monstre rare en vue : %s%s", "Rare monster nearby: %s%s"), name, extra or "") .. "|r")
    if CQ.Toast then CQ.Toast("|cffc0c0ff" .. T("Rare : ", "Rare: ") .. name .. "|r") end
    if DB.sound and DB.rares.sound and PlaySound and SOUNDKIT then PlaySound(SOUNDKIT.RAID_WARNING or 8959) end
end

local function CheckUnit(unit)
    local cls = UnitClassification(unit)
    if cls ~= "rare" and cls ~= "rareelite" then return end
    if UnitIsDead(unit) or UnitIsPlayer(unit) then return end
    local name = UnitName(unit)
    if type(name) ~= "string" or name == "" then return end
    local level = UnitLevel(unit)
    local extra = ""
    if type(level) == "number" and level > 0 then extra = string.format(T(" (niveau %d", " (level %d"), level) end
    if cls == "rareelite" then
        extra = extra == "" and T(" (élite)", " (elite)") or extra .. T(", élite)", ", elite)")
    elseif extra ~= "" then
        extra = extra .. ")"
    end
    Announce(UnitGUID(unit) or name, name, extra)
end

local function Check(unit)
    if not Active() or not unit then return end
    pcall(CheckUnit, unit)            -- valeur cachée par le jeu : on ne dit rien
end

On("NAME_PLATE_UNIT_ADDED", Check)
On("PLAYER_TARGET_CHANGED", function() Check("target") end)

-- repère d'un rare sur la minicarte (si le jeu en montre pour ce monstre)
local function CheckVignette(id)
    local info = C_VignetteInfo.GetVignetteInfo(id)
    if not (info and type(info.name) == "string" and info.name ~= "") then return end
    local atlas = type(info.atlasName) == "string" and info.atlasName or ""
    if not atlas:find("Kill") then return end           -- les rares à tuer ; pas les trésors
    Announce(info.objectGUID or ("vignette" .. tostring(id)), info.name)
end
On("VIGNETTE_MINIMAP_UPDATED", function(id, onMinimap)
    if not Active() or not onMinimap or not (C_VignetteInfo and C_VignetteInfo.GetVignetteInfo) then return end
    pcall(CheckVignette, id)
end)

-- /chill rares [son]
local function RaresCommand(arg)
    if arg == "son" or arg == "sound" then
        DB.rares.sound = not DB.rares.sound
    else
        DB.rares.on = not DB.rares.on
    end
    local function yes(v) return v and T("|cff55ff55oui|r", "|cff55ff55yes|r") or T("|cffff5555non|r", "|cffff5555no|r") end
    Print(string.format(T("Alerte monstre rare : %s (son : %s).", "Rare monster alert: %s (sound: %s)."), yes(DB.rares.on), yes(DB.rares.sound)))
end

CQ.RaresCommand = RaresCommand

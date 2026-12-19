-- ChillQuest - export SimulationCraft (comme l'addon Simulationcraft) : /chill simc donne le texte de ton
-- personnage (classe, niveau, race, métiers, talents, équipement) à coller dans SimulationCraft ou Raidbots.
-- Idée de l'addon Simulationcraft (équipe SimC), écrite pour ChillQuest : rien n'y est recopié.
--   * talents : la chaîne d'import du jeu (comme le bouton « Exporter » des talents) ;
--   * équipement : objet, enchantement, gemmes, bonus, lus dans le lien de l'objet ;
--   * Forever : le jeu donne le nom de famille en 2e valeur de UnitName, et parfois pas de royaume.
local ADDON, CQ = ...
local T, Print, safe = CQ.T, CQ.Print, CQ.safe

local SLOTS = {
    { "HeadSlot", "head" }, { "NeckSlot", "neck" }, { "ShoulderSlot", "shoulder" }, { "BackSlot", "back" },
    { "ChestSlot", "chest" }, { "ShirtSlot", "shirt" }, { "TabardSlot", "tabard" }, { "WristSlot", "wrist" },
    { "HandsSlot", "hands" }, { "WaistSlot", "waist" }, { "LegsSlot", "legs" }, { "FeetSlot", "feet" },
    { "Finger0Slot", "finger1" }, { "Finger1Slot", "finger2" }, { "Trinket0Slot", "trinket1" },
    { "Trinket1Slot", "trinket2" }, { "MainHandSlot", "main_hand" }, { "SecondaryHandSlot", "off_hand" },
    { "RangedSlot", "ranged" }, { "AmmoSlot", "ammo" },
}
local PROFS = {
    [171] = "alchemy", [164] = "blacksmithing", [333] = "enchanting", [202] = "engineering", [182] = "herbalism",
    [773] = "inscription", [755] = "jewelcrafting", [165] = "leatherworking", [186] = "mining", [393] = "skinning",
    [197] = "tailoring",
}

-- « Night Elf » -> « night_elf » (le format de SimC)
local function Token(s)
    s = tostring(s or ""):lower():gsub("[%s%-]+", "_"):gsub("[^%w_]", "")
    return s
end

-- ",id=123,enchant_id=..,gem_id=a/b,bonus_id=x/y" depuis « |Hitem:id:enchant:gem1:gem2:gem3:gem4:... »
local function ItemOptions(link)
    local body = link:match("|Hitem:([^|]+)|h") or link:match("item:([%-%d:]+)")
    if not body then return nil end
    local f = {}
    for v in (body .. ":"):gmatch("([^:]*):") do f[#f + 1] = tonumber(v) or 0 end
    local out = { ",id=" .. (f[1] or 0) }
    if (f[2] or 0) > 0 then out[#out + 1] = "enchant_id=" .. f[2] end
    local gems = {}
    for i = 3, 6 do gems[#gems + 1] = f[i] or 0 end
    while #gems > 0 and gems[#gems] == 0 do gems[#gems] = nil end
    if #gems > 0 then out[#out + 1] = "gem_id=" .. table.concat(gems, "/") end
    -- après : suffixe, unique, niveau, spé, modificateurs, contexte, puis le nombre de bonus et les bonus
    local n = f[13] or 0
    if n > 0 then
        local bonus = {}
        for i = 1, n do bonus[#bonus + 1] = f[13 + i] or 0 end
        out[#out + 1] = "bonus_id=" .. table.concat(bonus, "/")
    end
    return table.concat(out, ",")
end

local function Talents()
    local lines = {}
    local SI, Traits = C_SpecializationInfo, C_Traits
    if not (SI and SI.GetCombatConfigIDForSpecGroup and Traits and Traits.GenerateImportString) then return lines end
    local active = (SI.GetActiveSpecGroup and SI.GetActiveSpecGroup()) or 1
    local ok, config = pcall(SI.GetCombatConfigIDForSpecGroup, active)
    if ok and config then
        local ok2, s = pcall(Traits.GenerateImportString, config)
        if ok2 and type(s) == "string" and s ~= "" then lines[#lines + 1] = "talents=" .. s end
    end
    if #lines == 0 then
        lines[#lines + 1] = "# " .. T("Talents pas encore donnés par le jeu : réessaie /chill simc dans un instant.",
            "Talents not given by the game yet: try /chill simc again in a moment.")
    end
    return lines
end

local function Profile()
    local name, surname = UnitName("player")
    if type(surname) == "string" and surname ~= "" then name = name .. " " .. surname end
    local _, class = UnitClass("player")
    local _, race = UnitRace("player")
    if race == "Scourge" then race = "Undead" end
    local realm = GetRealmName and GetRealmName() or ""
    local region = (GetCurrentRegionName and GetCurrentRegionName()) or "eu"
    local version, build, _, toc = GetBuildInfo()
    local L = {
        "# " .. name .. " - " .. date("%Y-%m-%d %H:%M") .. " - " .. region .. (realm ~= "" and ("/" .. realm) or ""),
        "# ChillQuest " .. tostring((C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or "") .. " - WoW " .. tostring(version) .. "." .. tostring(build) .. ", TOC " .. tostring(toc),
        "",
        Token(class) .. '="' .. name .. '"',
        "level=" .. UnitLevel("player"),
        "race=" .. Token(race),
        "region=" .. Token(region),
    }
    if realm ~= "" then L[#L + 1] = "server=" .. Token(realm) end
    L[#L + 1] = "role=attack"
    if GetProfessions and GetProfessionInfo then
        local profs = {}
        for _, idx in pairs({ GetProfessions() }) do
            local ok, _, _, rank, _, _, _, id = pcall(GetProfessionInfo, idx)
            if ok and PROFS[id] then profs[#profs + 1] = PROFS[id] .. "=" .. tostring(rank) end
        end
        if #profs > 0 then L[#L + 1] = "professions=" .. table.concat(profs, "/") end
    end
    L[#L + 1] = "spec=unknown"
    L[#L + 1] = ""
    for _, line in ipairs(Talents()) do L[#L + 1] = line end
    L[#L + 1] = ""
    for _, s in ipairs(SLOTS) do
        local id = GetInventorySlotInfo(s[1])
        local link = id and GetInventoryItemLink("player", id)
        if link then
            local itemName = link:match("%[(.-)%]")
            if itemName then L[#L + 1] = "# " .. itemName end
            local opts = ItemOptions(link)
            if opts then L[#L + 1] = s[2] .. "=" .. opts end
        elseif s[1] == "AmmoSlot" and id then
            -- Forever : la munition n'a pas de lien, seulement son numéro
            local ammo = GetInventoryItemID("player", id)
            if ammo and ammo > 0 then L[#L + 1] = "ammo=,id=" .. ammo end
        end
    end
    return table.concat(L, "\n")
end
CQ.SimcProfile = Profile

CQ.SimcCommand = function()
    if CQ.AddOnLoaded("Simulationcraft") then
        Print(T("Simulationcraft est chargé : tape /simc.", "Simulationcraft is loaded: type /simc."))
        return
    end
    local ok, txt = pcall(Profile)
    if not ok then Print(T("Export impossible : ", "Export failed: ") .. tostring(txt)) return end
    CQ.ShowText(txt, "Ctrl+C pour copier ton profil SimulationCraft (Échap = fermer)",
        "Ctrl+C to copy your SimulationCraft profile (Esc = close)")
end

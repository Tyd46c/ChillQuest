-- ChillQuest - ce que donne le désenchantement (idée du 21/12, comme Disenchant Buddy, en simple) :
-- au survol d'une arme ou d'une armure verte, bleue ou violette, une ligne dit ce que le désenchantement
-- donnerait (poussière, essence, éclat, avec les chances), et sa valeur à l'hôtel des ventes si ChillQuest
-- connaît les prix (Auction.lua).
-- Tables du jeu d'origine (contenu vanilla de Forever), d'après le niveau de l'objet : des faits du jeu, pas
-- le code d'un autre addon.
local ADDON, CQ = ...
local T, safe = CQ.T, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

-- composants : numéro de l'objet, nom de secours (si le jeu ne l'a pas encore en mémoire)
local MAT = {
    [10940] = { "Poussière étrange", "Strange Dust" },
    [11083] = { "Poussière d'âme", "Soul Dust" },
    [11137] = { "Poussière de vision", "Vision Dust" },
    [11176] = { "Poussière de rêve", "Dream Dust" },
    [16204] = { "Poussière d'illusion", "Illusion Dust" },
    [10938] = { "Essence magique inférieure", "Lesser Magic Essence" },
    [10939] = { "Essence magique supérieure", "Greater Magic Essence" },
    [10998] = { "Essence astrale inférieure", "Lesser Astral Essence" },
    [11082] = { "Essence astrale supérieure", "Greater Astral Essence" },
    [11134] = { "Essence mystique inférieure", "Lesser Mystic Essence" },
    [11135] = { "Essence mystique supérieure", "Greater Mystic Essence" },
    [11174] = { "Essence du néant inférieure", "Lesser Nether Essence" },
    [11175] = { "Essence du néant supérieure", "Greater Nether Essence" },
    [16202] = { "Essence éternelle inférieure", "Lesser Eternal Essence" },
    [16203] = { "Essence éternelle supérieure", "Greater Eternal Essence" },
    [10978] = { "Petit éclat scintillant", "Small Glimmering Shard" },
    [11084] = { "Grand éclat scintillant", "Large Glimmering Shard" },
    [11138] = { "Petit éclat luisant", "Small Glowing Shard" },
    [11139] = { "Grand éclat luisant", "Large Glowing Shard" },
    [11177] = { "Petit éclat radieux", "Small Radiant Shard" },
    [11178] = { "Grand éclat radieux", "Large Radiant Shard" },
    [14343] = { "Petit éclat brillant", "Small Brilliant Shard" },
    [14344] = { "Grand éclat brillant", "Large Brilliant Shard" },
    [20725] = { "Cristal du Néant", "Nexus Crystal" },
}

-- objets verts : niveau maximum de la tranche, puis { composant, min, max, chance } ;
-- armure : poussière 75 %, essence 20 %, éclat 5 % ; arme : essence et poussière échangées
local GREEN = {
    { 15, { 10940, 1, 2 }, { 10938, 1, 2 } },
    { 20, { 10940, 2, 3 }, { 10939, 1, 2 }, { 10978, 1, 1 } },
    { 25, { 10940, 4, 6 }, { 10998, 1, 2 }, { 10978, 1, 1 } },
    { 30, { 11083, 1, 2 }, { 11082, 1, 2 }, { 11084, 1, 1 } },
    { 35, { 11083, 2, 5 }, { 11134, 1, 2 }, { 11138, 1, 1 } },
    { 40, { 11137, 1, 2 }, { 11135, 1, 2 }, { 11139, 1, 1 } },
    { 45, { 11137, 2, 5 }, { 11174, 1, 2 }, { 11177, 1, 1 } },
    { 50, { 11176, 1, 2 }, { 11175, 1, 2 }, { 11178, 1, 1 } },
    { 55, { 11176, 2, 5 }, { 16202, 1, 2 }, { 14343, 1, 1 } },
    { 60, { 16204, 1, 2 }, { 16203, 1, 2 }, { 14344, 1, 1 } },
    { 999, { 16204, 2, 5 }, { 16203, 2, 3 }, { 14344, 1, 1 } },
}
-- objets bleus : un éclat (presque toujours)
local BLUE = {
    { 25, 10978 }, { 30, 11084 }, { 35, 11138 }, { 40, 11139 }, { 45, 11177 }, { 50, 11178 },
    { 55, 14343 }, { 999, 14344 },
}
-- objets violets : éclats ou cristal du Néant
local EPIC = {
    { 45, 11177, 2, 4 }, { 50, 11178, 2, 4 }, { 55, 14343, 2, 4 }, { 60, 20725, 1, 1 }, { 999, 20725, 1, 2 },
}

local function Band(list, ilvl)
    for _, b in ipairs(list) do if ilvl <= b[1] then return b end end
end

-- ce que donne un objet : { {id, min, max, chance}, ... } ou nil (pas désenchantable)
local function Outcome(itemID)
    if not (C_Item and C_Item.GetItemInfo and itemID) then return nil end
    local _, _, quality, ilvl, _, _, _, _, equip, _, _, class = C_Item.GetItemInfo(itemID)
    if type(quality) ~= "number" or type(ilvl) ~= "number" or ilvl < 5 then return nil end
    if class ~= 2 and class ~= 4 then return nil end                                -- arme, armure
    if equip == "INVTYPE_BODY" or equip == "INVTYPE_TABARD" then return nil end      -- chemise, tabard
    if quality == 2 then
        local b = Band(GREEN, ilvl)
        local weapon = class == 2
        local out = {}
        out[#out + 1] = { b[2][1], b[2][2], b[2][3], weapon and 20 or 75 }
        out[#out + 1] = { b[3][1], b[3][2], b[3][3], weapon and 75 or 20 }
        if b[4] then out[#out + 1] = { b[4][1], b[4][2], b[4][3], 5 } end
        table.sort(out, function(x, y) return x[4] > y[4] end)
        return out
    elseif quality == 3 then
        if ilvl < 11 then return nil end
        local b = Band(BLUE, ilvl)
        return { { b[2], 1, 1, 100 } }
    elseif quality == 4 then
        if ilvl < 40 then return nil end
        local b = Band(EPIC, ilvl)
        return { { b[2], b[3], b[4], 100 } }
    end
end
CQ.DisenchantOutcome = Outcome

local function MatName(id)
    local n = C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if type(n) == "string" and n ~= "" then return n end
    local m = MAT[id]
    return m and T(m[1], m[2]) or tostring(id)
end

-- valeur moyenne à l'hôtel des ventes (nil : un prix manque)
local function Value(out)
    if not CQ.AHPrice then return nil end
    local total = 0
    for _, o in ipairs(out) do
        local p = CQ.AHPrice(o[1])
        if not p then return nil end
        total = total + p * (o[2] + o[3]) / 2 * o[4] / 100
    end
    return math.floor(total + 0.5)
end

local function AddLines(tip, data)
    if not (DB and DB.detip and DB.detip.on) then return end
    local id = type(data) == "table" and data.id
    if not id and tip.GetItem then
        local ok, _, link = pcall(tip.GetItem, tip)
        id = ok and link and tonumber(link:match("item:(%d+)"))
    end
    local out = Outcome(id)
    if not out then return end
    local parts = {}
    for _, o in ipairs(out) do
        local n = (o[2] == o[3]) and tostring(o[2]) or (o[2] .. "-" .. o[3])
        parts[#parts + 1] = n .. " " .. MatName(o[1]) .. (o[4] < 100 and (" |cff999999" .. o[4] .. " %|r") or "")
    end
    tip:AddLine("|cffb48ef0" .. T("Désenchanter :", "Disenchant:") .. "|r " .. table.concat(parts, ", "), 1, 1, 1, true)
    local v = Value(out)
    if v and v > 0 then
        tip:AddLine("|cffb48ef0" .. T("Valeur à l'hôtel des ventes : ", "Auction house value: ") .. "|r≈ " .. CQ.Money(v), 1, 1, 1)
    end
    tip:Show()
end
CQ.DisenchantTip = AddLines

if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
        if tip == GameTooltip or tip == ItemRefTooltip then safe("désenchantement", AddLines, tip, data) end
    end)
end

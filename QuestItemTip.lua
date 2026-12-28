-- ChillQuest - objets de quête dans l'infobulle (comme Plumber) : au survol d'un objet des sacs qui sert à
-- une quête (ou qui en commence une), le titre de la quête et où tu en es : en cours, prête à rendre, déjà
-- faite.
-- Idée de Plumber (Peterodox), écrite pour ChillQuest : rien n'y est recopié.
-- Si Plumber est chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local T, safe = CQ.T, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local function Title(id)
    if C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local ok, t = pcall(C_QuestLog.GetTitleForQuestID, id)
        if ok and type(t) == "string" and t ~= "" then return t end
    end
end

local function AddLines(tip)
    if not (DB and DB.questtip.on) or CQ.AddOnLoaded("Plumber") then return end
    local info = tip.processingInfo
    if not (info and info.getterName == "GetBagItem" and info.getterArgs) then return end
    local bag, slot = info.getterArgs[1], info.getterArgs[2]
    if not (bag and slot and C_Container.GetContainerItemQuestInfo) then return end
    local q = C_Container.GetContainerItemQuestInfo(bag, slot)
    local id = q and q.questID
    if not id then return end
    local title = Title(id)
    if not title then return end
    tip:AddLine(" ")
    tip:AddLine(T("Quête : ", "Quest: ") .. title, 1, 0.82, 0, true)
    if C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(id) then
        if C_QuestLog.ReadyForTurnIn and C_QuestLog.ReadyForTurnIn(id) then
            tip:AddLine(T("Prête à rendre", "Ready to turn in"), 0.1, 1, 0.1)
        else
            tip:AddLine(T("En cours", "In progress"), 0.1, 1, 0.1)
        end
    elseif C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(id) then
        tip:AddLine(T("Déjà faite", "Already done"), 0.5, 0.5, 0.5)
    elseif not q.isActive then
        tip:AddLine(T("Commence une quête", "Starts a quest"), 1, 0.82, 0)
    end
    tip:Show()
end

if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip)
        if tip == GameTooltip then safe("objet de quête", AddLines, tip) end
    end)
end

------------------------------------------------------------------ où s'en procurer (28/12)
-- Deux sources, rien d'inventé : ce que tu as vu toi-même (marchands visités, butin ramassé), et la base de
-- Questie si elle est là (interrogée en direct, rien n'en est recopié).
local MAX = 2
local KINDS = { [0] = true, [5] = true, [7] = true, [15] = true }     -- consommables, composants, métiers, divers
local cache = {}

local function Zone() return (GetRealZoneText and GetRealZoneText()) or "" end
local function ID(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) end

local function Learn(id, how, name)
    if not (DB and id and CQ.Plain(name) and type(name) == "string") then return end
    DB.sources = DB.sources or {}
    local e = DB.sources[id] or {}
    DB.sources[id] = e
    e[how] = e[how] or {}
    local n = 0
    for _ in pairs(e[how]) do n = n + 1 end
    if e[how][name] or n < 4 then e[how][name] = Zone() cache[id] = nil end
end

CQ.On("MERCHANT_SHOW", function()
    safe("sources", function()
        if not (GetMerchantNumItems and GetMerchantItemID) then return end
        local who = UnitName("npc")
        for i = 1, GetMerchantNumItems() or 0 do Learn(GetMerchantItemID(i), "v", who) end
    end)
end)
CQ.On("LOOT_OPENED", function()
    safe("sources", function()
        if not (GetNumLootItems and GetLootSlotLink and GetLootSourceInfo and UnitGUID) then return end
        local guid = UnitGUID("target")
        if not (guid and CQ.Plain(guid)) then return end
        for i = 1, GetNumLootItems() or 0 do
            if GetLootSourceInfo(i) == guid then Learn(ID(GetLootSlotLink(i)), "d", UnitName("target")) end
        end
    end)
end)

local function FromQuestie(id)
    if not (QuestieLoader and QuestieLoader.ImportModule) then return end
    local ok, DBQ = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieDB")
    if not (ok and type(DBQ) == "table" and DBQ.QueryItemSingle and DBQ.QueryNPCSingle) then return end
    local function Ask(fn, a, key)
        local good, v = pcall(fn, a, key)
        if good then return v end
    end
    local mine = UnitFactionGroup and UnitFactionGroup("player") == "Horde" and "H" or "A"
    local function Names(ids, vendor)
        local out, here, zone = {}, {}, Zone()
        if type(ids) ~= "table" then return out end
        for i = 1, math.min(#ids, 60) do
            local npc = ids[i]
            local name = Ask(DBQ.QueryNPCSingle, npc, "name")
            local side = vendor and Ask(DBQ.QueryNPCSingle, npc, "friendlyToFaction")
            if type(name) == "string" and (not vendor or not side or side:find(mine, 1, true)) then
                local area = Ask(DBQ.QueryNPCSingle, npc, "zoneID")
                local z = area and C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(area) or ""
                local list = (z == zone) and here or out
                list[#list + 1] = { name, z }
            end
        end
        for i = #here, 1, -1 do table.insert(out, 1, here[i]) end      -- ta zone d'abord
        return out
    end
    return Names(Ask(DBQ.QueryItemSingle, id, "vendors"), true), Names(Ask(DBQ.QueryItemSingle, id, "npcDrops"))
end

local function Text(seen, known)
    local out, done = {}, {}
    local function add(name, z)
        if #out < MAX and not done[name] then
            done[name] = true
            out[#out + 1] = (z and z ~= "") and (name .. " (" .. z .. ")") or name
        end
    end
    for name, z in pairs(seen or {}) do add(name, z) end
    for _, e in ipairs(known or {}) do add(e[1], e[2]) end
    return #out > 0 and table.concat(out, ", ") or nil
end

local function Where(id)
    local key = Zone()
    local c = cache[id]
    if c and c.zone == key then return c.sold, c.drop end
    local mine = (DB.sources and DB.sources[id]) or {}
    local vendors, drops = FromQuestie(id)
    c = { zone = key, sold = Text(mine.v, vendors), drop = Text(mine.d, drops) }
    cache[id] = c
    return c.sold, c.drop
end
CQ.ItemWhere = function(id) if DB then return Where(id) end end

local function AddWhere(tip, data)
    if not DB or DB.whereTip == false then return end
    local id = data and data.id
    if type(id) ~= "number" or not CQ.Plain(id) then return end
    local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local class = info and select(6, info(id))
    if not KINDS[class or -1] then return end
    local sold, drop = Where(id)
    if sold then tip:AddLine(T("Vendu par : ", "Sold by: ") .. sold, 0.6, 0.85, 1, true) end
    if drop then tip:AddLine(T("Tombe sur : ", "Drops from: ") .. drop, 0.6, 0.85, 1, true) end
    if sold or drop then tip:Show() end
end
CQ.AddWhereLines = AddWhere

if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
        if tip == GameTooltip then safe("où trouver", AddWhere, tip, data) end
    end)
end

-- ChillQuest - inventaire de tous tes personnages : ChillQuest note ce que chaque personnage a dans ses sacs
-- (à chaque changement) et dans sa banque (à chaque visite au banquier). Au survol d'un objet, l'infobulle
-- dit qui d'autre en a, et où : « Glagla : 12 (sacs 2 · banque 10) ».
--   * un personnage n'est connu qu'après une connexion avec ChillQuest ; sa banque, après une visite ;
--   * si Syndicator, Altoholic ou Baganator (qui le font déjà) sont chargés, ChillQuest les laisse faire.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, safe = CQ.T, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local MAX_LINES = 8

local function Deferred()
    return CQ.AddOnLoaded("Syndicator") or CQ.AddOnLoaded("Altoholic") or CQ.AddOnLoaded("Baganator")
end

local function CharKey() return (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "") end

local function Count(bags)
    local out = {}
    for _, bag in ipairs(bags) do
        local okN, n = pcall(C_Container.GetContainerNumSlots, bag)
        for slot = 1, (okN and tonumber(n)) or 0 do
            local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
            local id = ok and type(info) == "table" and info.itemID
            if id then out[id] = (out[id] or 0) + (tonumber(info.stackCount) or 1) end
        end
    end
    return out
end

local function MyBags()
    local list = {}
    local last = (NUM_BAG_SLOTS or 4) + (NUM_REAGENTBAG_SLOTS or 0)
    for bag = 0, last do list[#list + 1] = bag end
    return list
end

local function Me()
    local chars = DB.alts.chars
    local key = CharKey()
    local rec = chars[key]
    if type(rec) ~= "table" then rec = { bags = {}, bank = {} } chars[key] = rec end
    local _, class = UnitClass("player")
    rec.class = class
    return rec
end

local bankOpen = false
local function Save()
    if not (DB and DB.alts.on) then return end
    local rec = Me()
    rec.bags = Count(MyBags())
    if GetMoney then rec.money = GetMoney() end
    if bankOpen and CQ.BankBags then rec.bank = Count(CQ.BankBags()) end
    -- la banque de compte (commune à tous) : retenue à chaque visite, pour la retrouver loin du banquier
    if bankOpen and CQ.AccountBags then
        local acc = CQ.AccountBags()
        if #acc > 0 then DB.alts.warband = Count(acc) DB.alts.warbandT = time() end
    end
    rec.t = time()
end
CQ.AltsSave = function() safe("personnages", Save) end

-- qui a cet objet : { { name, class, bags, bank, total }, ... } du plus au moins fourni ; me = true : moi aussi
local function Owners(id, me)
    local out = {}
    local mine = CharKey()
    local realm = GetRealmName and GetRealmName() or ""
    for key, rec in pairs(DB and DB.alts.chars or {}) do
        if type(rec) == "table" and (me or key ~= mine) then
            local b = (rec.bags and rec.bags[id]) or 0
            local k = (rec.bank and rec.bank[id]) or 0
            if b + k > 0 then
                local name = key:gsub("%-" .. realm:gsub("%p", "%%%0") .. "$", "")
                out[#out + 1] = { name = name, class = rec.class, bags = b, bank = k, total = b + k, me = key == mine }
            end
        end
    end
    table.sort(out, function(a, c) if a.total ~= c.total then return a.total > c.total end return a.name < c.name end)
    return out
end
CQ.AltsOwners = Owners

-- l'or de chaque personnage (01/01) : { { name, class, money }, ... } du plus riche au moins riche, et le total
local function Gold()
    local out, total = {}, 0
    local realm = GetRealmName and GetRealmName() or ""
    for key, rec in pairs(DB and DB.alts.chars or {}) do
        if type(rec) == "table" and rec.money then
            local name = key:gsub("%-" .. realm:gsub("%p", "%%%0") .. "$", "")
            out[#out + 1] = { name = name, class = rec.class, money = rec.money }
            total = total + rec.money
        end
    end
    table.sort(out, function(a, b) if a.money ~= b.money then return a.money > b.money end return a.name < b.name end)
    return out, total
end
CQ.AltsGold = Gold

-- recherche dans ce qui est retenu (21/12) : combien d'objets dont le nom contient le texte, dans
-- ma banque et dans la banque de compte -> bank, warband
local function RememberedFind(text)
    if not DB then return 0, 0 end
    local fold = CQ.Fold or string.lower
    local want = fold(text or "")
    if want == "" then return 0, 0 end
    local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local function N(map)
        local n = 0
        for id, c in pairs(type(map) == "table" and map or {}) do
            local name = fn and fn(id)
            if name and fold(name):find(want, 1, true) then n = n + (tonumber(c) or 0) end
        end
        return n
    end
    local me = DB.alts.chars[CharKey()]
    return N(me and me.bank), N(DB.alts.warband)
end
CQ.RememberedFind = RememberedFind

local function ClassColor(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c and c.r then return string.format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) end
    return "|cffffffff"
end

-- « 12 (sacs 2 · banque 10) »
local function Detail(o)
    local parts = {}
    if o.bags > 0 then parts[#parts + 1] = string.format(T("sacs %d", "bags %d"), o.bags) end
    if o.bank > 0 then parts[#parts + 1] = string.format(T("banque %d", "bank %d"), o.bank) end
    return o.total .. ((o.bags > 0 and o.bank > 0) and ("  |cff999999(" .. table.concat(parts, " · ") .. ")|r")
        or ("  |cff999999(" .. parts[1] .. ")|r"))
end
CQ.AltsDetail = Detail

CQ.AltsGoldTip = function(tip)
    if not (DB and DB.alts.on) then return end
    CQ.AltsSave()
    local list, total = Gold()
    tip:AddLine(T("Or de tes personnages", "Your characters' gold"), 1, 0.82, 0)
    for _, o in ipairs(list) do
        tip:AddDoubleLine(ClassColor(o.class) .. o.name .. "|r", CQ.Money(o.money), 1, 1, 1, 1, 1, 1)
    end
    if #list > 1 then tip:AddDoubleLine(T("Total", "Total"), CQ.Money(total), 1, 0.82, 0, 1, 1, 1) end
end

local function AddLines(tip, data)
    if not (DB and DB.alts.on) or Deferred() then return end
    local id = type(data) == "table" and data.id
    if not id then return end
    -- moi : seulement ma banque (mes sacs, je les vois), et seulement loin du banquier
    local list = {}
    for _, o in ipairs(Owners(id, true)) do
        if not o.me then list[#list + 1] = o
        elseif o.bank > 0 and not bankOpen then
            list[#list + 1] = { name = T("Toi", "You"), class = o.class, bags = 0, bank = o.bank, total = o.bank }
        end
    end
    local wb = (not bankOpen) and type(DB.alts.warband) == "table" and DB.alts.warband[id] or 0
    if wb > 0 then
        list[#list + 1] = { name = T("Banque de compte", "Warband bank"), bags = 0, bank = wb, total = wb, warband = true }
    end
    if #list == 0 then return end
    tip:AddLine(" ")
    for i, o in ipairs(list) do
        if i > MAX_LINES then
            tip:AddLine("|cff999999" .. string.format(T("… et %d autres", "… and %d more"), #list - MAX_LINES) .. "|r")
            break
        end
        local name = o.warband and ("|cff66ccff" .. o.name .. "|r") or (ClassColor(o.class) .. o.name .. "|r")
        tip:AddDoubleLine(name, o.warband and tostring(o.total) or Detail(o), 1, 1, 1, 1, 1, 1)
    end
    tip:Show()
end

if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
        if tip == GameTooltip or tip == ItemRefTooltip then safe("personnages", AddLines, tip, data) end
    end)
end

local pending = false
local function Soon()
    if pending then return end
    pending = true
    C_Timer.After(1, function() pending = false CQ.AltsSave() end)
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED", "PLAYER_MONEY" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", CQ.Auto(function(_, event)
    if event == "BANKFRAME_OPENED" then
        bankOpen = true
        C_Timer.After(0.5, CQ.AltsSave)          -- le temps que le jeu remplisse la banque
        return
    end
    if event == "BANKFRAME_CLOSED" then
        -- pas de relecture ici : banque fermée, le jeu peut la rendre vide, et on effacerait ce qu'on sait
        bankOpen = false
        return
    end
    Soon()
end))

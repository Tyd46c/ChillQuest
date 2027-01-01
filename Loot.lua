-- ChillQuest - butin (comme la fenêtre de butin de Plumber) :
--   * ramassage rapide : tout est pris dès que le butin s'ouvre (avec le ramassage automatique du jeu, ou
--     toujours si « Toujours tout ramasser » est allumé) ;
--   * une petite liste montre ce qui vient d'être ramassé (icône, nom en couleur, quantité), les mêmes objets
--     regroupés ; elle s'efface après quelques secondes. Alt + glisser pour la déplacer ;
--   * un objet qui demande confirmation (lié quand ramassé, jet de dés) reste dans la fenêtre du jeu.
-- Idée de Plumber (Peterodox), écrite pour ChillQuest : rien n'y est recopié.
-- Si Plumber est chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local T, safe = CQ.T, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local LINES, HOLD = 8, 5

local function Deferred() return CQ.AddOnLoaded("Plumber") end
local function Active() return DB ~= nil and DB.loot.on and not Deferred() end

------------------------------------------------------------------ la liste de ce qui a été ramassé
local feed = CreateFrame("Frame", "ChillQuestLootFeed", UIParent)
feed:SetSize(230, LINES * 22)
feed:SetPoint("LEFT", UIParent, "CENTER", 160, 40)
feed:Hide()
if CQ.Movable then CQ.Movable(feed, "lootfeed", true) end

local rows = {}
for i = 1, LINES do
    local r = CreateFrame("Frame", nil, feed)
    r:SetSize(230, 20)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * 22)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20)
    r.icon:SetPoint("LEFT")
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.text = r:CreateFontString(nil, "OVERLAY")
    r.text:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.text:SetJustifyH("LEFT")
    r:Hide()
    rows[i] = r
end

local entries = {}            -- { name, icon, quality, count, at }

local function Draw()
    local now = GetTime()
    for i = #entries, 1, -1 do
        if now - entries[i].at > HOLD + 1 then table.remove(entries, i) end
    end
    for i = 1, LINES do
        local e, r = entries[i], rows[i]
        if e then
            local color = (ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[e.quality or 1]) or { hex = "|cffffffff" }
            r.icon:SetTexture(e.icon)
            r.text:SetText((color.hex or "|cffffffff") .. (e.name or "?") .. "|r" .. ((e.count or 1) > 1 and (" ×" .. e.count) or ""))
            local left = HOLD + 1 - (now - e.at)
            r:SetAlpha(math.max(0, math.min(1, left)))
            r:Show()
        else
            r:Hide()
        end
    end
    feed:SetShown(#entries > 0)
end

local acc = 0
feed:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    if acc < 0.1 then return end
    acc = 0
    Draw()
end)

local function Add(name, icon, quality, count)
    if not (DB and DB.loot.list) or not name then return end
    for _, e in ipairs(entries) do
        if e.name == name then
            e.count, e.at = (e.count or 1) + (count or 1), GetTime()
            Draw()
            return
        end
    end
    table.insert(entries, 1, { name = name, icon = icon, quality = quality, count = count or 1, at = GetTime() })
    while #entries > LINES do table.remove(entries) end
    Draw()
end
CQ.LootFeedAdd = Add

------------------------------------------------------------------ ramassage rapide
local slots = {}               -- [case] = { name, icon, quality, count } relevés à l'ouverture
local tried = {}

local function Read()
    slots = {}
    local n = GetNumLootItems and GetNumLootItems() or 0
    for i = 1, n do
        local ok, icon, name, count, _, quality, locked = pcall(GetLootSlotInfo, i)
        if ok and name then slots[i] = { name = name, icon = icon, quality = quality, count = count, locked = locked } end
    end
end

local function TakeAll()
    local n = GetNumLootItems and GetNumLootItems() or 0
    for i = n, 1, -1 do
        local has = (not LootSlotHasItem) or LootSlotHasItem(i)
        if has and not tried[i] and not (slots[i] and slots[i].locked) then
            tried[i] = true
            LootSlot(i)
        end
    end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "LOOT_READY", "LOOT_SLOT_CLEARED", "LOOT_CLOSED" }) do ev:RegisterEvent(e) end
ev:SetScript("OnEvent", CQ.Auto(function(_, event, arg)
    if not Active() then return end
    if event == "LOOT_READY" then
        safe("butin", Read)
        local auto = arg
        if DB.loot.force then
            -- « Toujours tout ramasser » : sauf si la touche du jeu qui inverse le ramassage est tenue
            auto = not (IsModifiedClick and IsModifiedClick("AUTOLOOTTOGGLE"))
        end
        if auto and DB.loot.fast then safe("butin", TakeAll) end
    elseif event == "LOOT_SLOT_CLEARED" then
        local s = slots[arg]
        if s then Add(s.name, s.icon, s.quality, s.count) slots[arg] = nil end
    elseif event == "LOOT_CLOSED" then
        slots, tried = {}, {}
    end
end))

------------------------------------------------------------------ objet spécial à garder (demandé le 01/01)
-- Un objet unique qu'on peut utiliser et qui n'est ni un équipement ni une potion connue : souvent la clé d'un
-- secret (la massette qui frappe un gong). On l'annonce quand il arrive dans les sacs, et les sacs le rangent
-- avec les objets de quête.
do
    local T, safe, On = CQ.T, CQ.safe, CQ.On
    local C_Timer = CQ.Timer
    local DB
    CQ.UseDB(function(db) DB = db end)

    -- pierre de foyer, gemmes de mana, pierres de soins : uniques aussi, mais sans secret
    local PLAIN = {}
    for _, id in ipairs({ 6948, 5514, 5513, 8007, 8008, 5512, 5511, 5509, 5510, 9421,
        19004, 19005, 19006, 19007, 19008, 19009, 19010, 19011, 19012, 19013 }) do PLAIN[id] = true end

    local cache, had = {}, nil

    -- la ligne « Utiliser : ... » d'un objet spécial ; false : ordinaire ; nil : bulle pas encore connue
    local function Special(id)
        if cache[id] ~= nil then return cache[id] end
        if PLAIN[id] or not (C_Item and C_Item.GetItemInfoInstant and C_TooltipInfo and C_TooltipInfo.GetItemByID) then return false end
        local class = select(6, C_Item.GetItemInfoInstant(id))
        if class ~= 0 and class ~= 15 then cache[id] = false return false end
        local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
        local lines = ok and type(data) == "table" and data.lines
        if not lines or #lines < 2 then return nil end
        local unique, use = false, nil
        for _, l in ipairs(lines) do
            local text = l.leftText
            if type(text) == "string" and CQ.Plain(text) then
                if text == (ITEM_UNIQUE or "Unique") then unique = true end
                if text:find(ITEM_SPELL_TRIGGER_ONUSE or "Use:", 1, true) == 1 then use = text end
            end
        end
        cache[id] = (unique and use) or false
        return cache[id]
    end
    CQ.SpecialItem = function(id) return DB ~= nil and DB.loot.special ~= false and id ~= nil and Special(id) or false end

    local function Scan()
        local C = C_Container
        if not (DB and C and C.GetContainerItemInfo) then return end
        local now = {}
        for bag = 0, 4 do
            for slot = 1, (C.GetContainerNumSlots(bag) or 0) do
                local info = C.GetContainerItemInfo(bag, slot)
                local id = info and info.itemID
                if id then now[id] = info.hyperlink or true end
            end
        end
        if had then
            for id, link in pairs(now) do
                if not had[id] then
                    local use = CQ.SpecialItem(id)
                    if use then
                        local name = (C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (link ~= true and link) or "?"
                        CQ.Toast("|cff66ccff" .. string.format(T("Objet spécial, garde-le : %s", "Special item, keep it: %s"), name) .. "|r\n" .. use)
                        if DB.sound and PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE) or 878) end
                    elseif use == nil then
                        now[id] = nil                                -- bulle pas prête : au prochain passage
                    end
                end
            end
        end
        had = now
    end

    -- ce qui est déjà dans les sacs à la connexion n'est pas annoncé
    local ready = false
    On("PLAYER_ENTERING_WORLD", function()
        C_Timer.After(5, function() ready = true safe("objet spécial", Scan) end)
    end)
    On("BAG_UPDATE_DELAYED", function() if ready then safe("objet spécial", Scan) end end)
end

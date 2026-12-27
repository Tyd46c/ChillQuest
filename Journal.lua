-- ChillQuest - journal d'aventure (idée du 23/12, inspirée de Total RP : rien n'y est recopié).
-- Un carnet de route par personnage, écrit tout seul, avec la date :
--   * chaque niveau gagné ;
--   * la première visite de chaque zone et de chaque donjon ;
--   * chaque objet rare (bleu) ou mieux que tu obtiens ;
--   * chaque palier de 25 points dans un métier.
-- On le relit dans la roue dentée (« Mon journal d'aventure ») : les plus récents en bas, molette pour remonter.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, safe, On = CQ.T, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local MAX = 500
local function Me() return (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "") end
local function Book()
    DB.journal = DB.journal or {}
    DB.journal[Me()] = DB.journal[Me()] or { seen = {}, list = {} }
    return DB.journal[Me()]
end

local Refresh
local function Write(text)
    if not (DB and DB.journalOn ~= false) then return end
    local b = Book()
    b.list[#b.list + 1] = { t = time(), text = text }
    while #b.list > MAX do table.remove(b.list, 1) end
    if Refresh then Refresh() end
end
CQ.JournalWrite = Write

-- une seule fois par endroit (zones et donjons)
local function FirstVisit()
    if not DB then return end
    local zone = GetRealZoneText and GetRealZoneText() or ""
    if zone == "" then return end
    local b = Book()
    if b.seen[zone] then return end
    b.seen[zone] = true
    local inInstance, kind = false, nil
    if IsInInstance then inInstance, kind = IsInInstance() end
    if inInstance and (kind == "party" or kind == "raid") then
        Write(string.format(T("Premier passage au donjon : %s", "First time in the dungeon: %s"), zone))
    else
        Write(string.format(T("Découverte de %s", "Discovered %s"), zone))
    end
end
On("ZONE_CHANGED_NEW_AREA", function() safe("journal", FirstVisit) end)
On("PLAYER_ENTERING_WORLD", function() if DB then C_Timer.After(3, function() safe("journal", FirstVisit) end) end end)

-- souvenirs de chaque niveau (27/12) : le temps de jeu passé et les zones traversées depuis le précédent
local mark                                          -- GetTime() jusqu'où le temps est déjà compté
local function Count()
    if not DB then return end
    local b = Book()
    local now = GetTime()
    if mark then b.secs = (b.secs or 0) + (now - mark) end
    mark = now
    local zone = GetRealZoneText and GetRealZoneText() or ""
    if zone ~= "" then
        b.zones = b.zones or {}
        for _, z in ipairs(b.zones) do if z == zone then return end end
        if #b.zones < 12 then b.zones[#b.zones + 1] = zone end
    end
end
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_LOGOUT" }) do
    On(e, function() safe("journal", Count) end)
end
local function Memory()
    local b, out = Book(), {}
    Count()
    if b.counted then                               -- le premier niveau après l'installation serait incomplet
        local min = math.floor((b.secs or 0) / 60)
        out[#out + 1] = string.format(T("%d h %d min de jeu", "%dh %dmin played"), math.floor(min / 60), min % 60)
        if b.zones and #b.zones > 0 then out[#out + 1] = table.concat(b.zones, ", ") end
    end
    b.counted, b.secs, b.zones = true, 0, nil
    Count()
    return #out > 0 and (" |cff999999(" .. table.concat(out, " · ") .. ")|r") or ""
end

On("PLAYER_LEVEL_UP", function(level)
    safe("journal", function()
        Write(string.format(T("Niveau %s atteint !", "Reached level %s!"), tostring(level or "?")) .. Memory())
    end)
end)

-- objets rares ou mieux : « Vous recevez le butin : [objet]. » (le tien seulement)
local selfPatterns
local function OnLoot(msg)
    if type(msg) ~= "string" or not CQ.Plain(msg) then return end
    if not selfPatterns then
        selfPatterns = {}
        for _, g in ipairs({ LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE, LOOT_ITEM_PUSHED_SELF, LOOT_ITEM_PUSHED_SELF_MULTIPLE,
                             LOOT_ITEM_CREATED_SELF }) do
            if type(g) == "string" then
                local p = g:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%d%%%$s", "(.+)"):gsub("%%%d%%%$d", "%%d+")
                selfPatterns[#selfPatterns + 1] = "^" .. p:gsub("%%s", "(.+)"):gsub("%%d", "%%d+")
            end
        end
    end
    for _, p in ipairs(selfPatterns) do
        local link = msg:match(p)
        if link then
            local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
            local ok, _, _, quality = pcall(get, link)
            if ok and type(quality) == "number" and quality >= 3 then
                Write(string.format(T("Obtenu : %s", "Got: %s"), link))
            end
            return
        end
    end
end
On("CHAT_MSG_LOOT", function(msg) safe("journal", OnLoot, msg) end)

-- métiers : un palier tous les 25 points
local skillPattern
On("CHAT_MSG_SKILL", function(msg)
    safe("journal", function()
        if type(msg) ~= "string" or not CQ.Plain(msg) then return end
        if not skillPattern then
            local f = type(SKILL_RANK_UP) == "string" and SKILL_RANK_UP or "Your skill in %s has increased to %d."
            f = f:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%d%%%$s", "(.+)"):gsub("%%%d%%%$d", "(%%d+)")
            skillPattern = "^" .. f:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)") .. "$"
        end
        local name, rank = msg:match(skillPattern)
        rank = tonumber(rank)
        if name and rank and rank % 25 == 0 then
            Write(string.format(T("%s : %d points", "%s: %d points"), name, rank))
        end
    end)
end)

------------------------------------------------------------------ la fenêtre
local win = CreateFrame("Frame", "ChillQuestJournal", UIParent)
win:SetSize(460, 340)
win:SetPoint("CENTER")
win:SetFrameStrata("DIALOG")
win:Hide()
win.bg = win:CreateTexture(nil, "BACKGROUND")
win.bg:SetAllPoints()
win.bg:SetColorTexture(0.03, 0.025, 0.02, 0.94)
if CQ.Skin then CQ.Skin(win, true) end
if CQ.Movable then CQ.Movable(win, "journal", true) end
table.insert(UISpecialFrames, "ChillQuestJournal")
win.title = win:CreateFontString(nil, "OVERLAY")
win.title:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
win.title:SetPoint("TOPLEFT", 12, -9)
win.title:SetTextColor(1, 0.82, 0)
win.text = CreateFrame("ScrollingMessageFrame", nil, win)
win.text:SetPoint("TOPLEFT", 12, -32)
win.text:SetPoint("BOTTOMRIGHT", -12, 12)
win.text:SetFontObject(GameFontHighlight)
win.text:SetJustifyH("LEFT")
win.text:SetFading(false)
win.text:SetMaxLines(MAX)
win.text:EnableMouseWheel(true)
win.text:SetScript("OnMouseWheel", function(self, d) if d > 0 then self:ScrollUp() else self:ScrollDown() end end)
win.text:SetHyperlinksEnabled(true)
win.text:SetScript("OnHyperlinkEnter", function(self, link)
    GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
    pcall(GameTooltip.SetHyperlink, GameTooltip, link)
    GameTooltip:Show()
end)
win.text:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)

Refresh = function()
    if not (DB and win:IsShown()) then return end
    win.title:SetText(string.format(T("Journal d'aventure de %s", "%s's adventure journal"), UnitName("player") or "?"))
    win.text:Clear()
    local list = Book().list
    if #list == 0 then
        win.text:AddMessage("|cff999999" .. T("Rien encore : le journal s'écrit tout seul pendant que tu joues.",
            "Nothing yet: the journal writes itself while you play.") .. "|r")
    end
    for _, e in ipairs(list) do
        win.text:AddMessage("|cffaaaaaa" .. date(T("%d/%m/%Y %H:%M", "%m/%d/%Y %H:%M"), e.t) .. "|r  " .. e.text)
    end
    win.text:ScrollToBottom()
end
win:SetScript("OnShow", function() safe("journal", Refresh) end)
CQ.JournalToggle = function() win:SetShown(not win:IsShown()) end
CQ.JournalList = function() return Book().list end

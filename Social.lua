-- ChillQuest - en groupe et entre joueurs (demandé le 27/12) :
--   1. mage : « portail Forgefer » ou « de l'eau » chuchoté : un bouton le fait, invite et répond (sur ton clic) ;
--   2. tirage de butin : « mieux que le tien » ou non, le choix reste le tien ;
--   3. courrier avec objets ou argent qui expire dans moins de 3 jours ;
--   4. en rejoignant un groupe : ce qu'il faut refaire avant le donjon ;
--   5. compagnons de route : avec qui tu as groupé, une étoile, une note.
local ADDON, CQ = ...
local C_Timer = CQ.Timer
local T, safe, On, Tip, TipHide, Plain = CQ.T, CQ.safe, CQ.On, CQ.Tip, CQ.TipHide, CQ.Plain
local DB
CQ.UseDB(function(db)
    DB = db
    DB.assist = DB.assist or {}
    DB.mates = DB.mates or {}
    DB.mailExpiry = DB.mailExpiry or {}
end)

local function On_(key) return DB and DB.assist and DB.assist[key] ~= false end
local function Busy() return InCombatLockdown and InCombatLockdown() end
local function SpellName(id)
    return (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id)) or nil
end
local function Known(id)
    for _, f in ipairs({ IsPlayerSpell, IsSpellKnown }) do
        if type(f) == "function" then local ok, k = pcall(f, id) if ok and k then return true end end
    end
    return false
end
local function Box(name, w, h, point, y, key, template)
    local f = CreateFrame(template and "Button" or "Frame", name, UIParent, template)
    f:SetSize(w, h)
    f:SetPoint(point, UIParent, point, 0, y)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(0.05, 0.05, 0.08, 0.88)
    if CQ.Edge then CQ.Edge(f, 0.55, 0.5, 0.42, 0.9, 10, 0) end
    f.txt = f:CreateFontString(nil, "OVERLAY")
    f.txt:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    f.txt:SetPoint("LEFT", 8, 0)
    f.txt:SetPoint("RIGHT", -8, 0)
    f:Hide()
    if CQ.Movable then CQ.Movable(f, key, true) end
    return f
end

------------------------------------------------------------------ 1. portail ou eau demandés
-- { sort, mots qui désignent la ville }
local PORTALS = {
    { 11416, { "forgefer", "ironforge", "if" } }, { 10059, { "hurlevent", "stormwind", "sw" } },
    { 11419, { "darnassus", "darna" } }, { 11417, { "orgrimmar", "orgri", "org" } },
    { 11418, { "fossoyeuse", "undercity", "uc" } }, { 11420, { "pitons", "thunder bluff", "tb" } },
}
local function Word(text, w) return (" " .. text .. " "):find("%f[%a]" .. w .. "%f[%A]") ~= nil end
local function Wanted(text)
    text = text:lower()
    if #text > 80 then return nil end
    if Word(text, "portail") or Word(text, "portal") or Word(text, "port") then
        for _, p in ipairs(PORTALS) do
            for _, w in ipairs(p[2]) do
                if Word(text, w) and Known(p[1]) then return p[1] end
            end
        end
        return nil
    end
    if (Word(text, "eau") or Word(text, "water")) and Known(5504) then return 5504 end
    if (Word(text, "nourriture") or Word(text, "food") or Word(text, "pain")) and Known(587) then return 587 end
end
CQ.AskWanted = Wanted

local pending                                        -- { sender, spell, name, at }
CQ.AskEntry = function()
    local p = pending
    if not (p and On_("ask")) or GetTime() - p.at >= 60 then pending = nil return nil end
    local who = p.sender:match("^[^-]+") or p.sender
    return { key = "ask", type = "spell", value = p.name, glow = true,
        icon = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(p.spell), title = who .. " : " .. p.name,
        hint = T("Clic : lancer le sort, l'inviter et répondre « J'arrive ! »", "Click: cast, invite and answer \"On my way!\""),
        post = function(_, down)
            if down or pending ~= p then return end
            pending = nil
            local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
            if invite then pcall(invite, p.sender) end
            if CQ.ChatSend then CQ.ChatSend(T("J'arrive !", "On my way!"), "WHISPER", p.sender) end
            C_Timer.After(0, function() if CQ.UpdateExtras then CQ.UpdateExtras() end end)
        end }
end
On("CHAT_MSG_WHISPER", function(text, sender)
    local _, class = UnitClass("player")
    if class ~= "MAGE" or not On_("ask") or Busy() or not (Plain(text) and Plain(sender)) then return end
    if type(text) ~= "string" or type(sender) ~= "string" then return end
    local spell = Wanted(text)
    local name = spell and SpellName(spell)
    if not name then return end
    pending = { sender = sender, spell = spell, name = name, at = GetTime() }
    if CQ.Toast then
        CQ.Toast((sender:match("^[^-]+") or sender) .. " : " .. name .. ". "
            .. T("Clique l'icône qui brille.", "Click the glowing icon."))
    end
    if CQ.UpdateExtras then CQ.UpdateExtras() end
    C_Timer.After(61, function() if CQ.UpdateExtras then CQ.UpdateExtras() end end)
end)

------------------------------------------------------------------ 2. tirage de butin
local roll = Box("ChillQuestRollTip", 320, 30, "CENTER", 120, "roll")
On("START_LOOT_ROLL", function(id)
    if not (On_("roll") and GetLootRollItemLink and CQ.LootVerdict) then return end
    local function Show()
        local link = GetLootRollItemLink(id)
        if not link then return end
        local canNeed = GetLootRollItemInfo and select(6, GetLootRollItemInfo(id))
        local kind, pct = CQ.LootVerdict(link)
        local msg
        if canNeed == false then msg = "|cff9a9a9a" .. T("tu ne peux pas le porter", "you can't use it") .. "|r"
        elseif kind == "empty" then msg = "|cff55ff55" .. T("place vide chez toi", "you have nothing there") .. "|r"
        elseif kind == "better" then msg = "|cff55ff55" .. T("mieux que le tien", "better than yours") .. " (+" .. pct .. " %)|r"
        elseif kind == "worse" then msg = "|cffff8080" .. T("pas mieux que le tien", "not better than yours") .. "|r" end
        if not msg then return end
        roll.txt:SetText(link .. " : " .. msg)
        roll:Show()
        C_Timer.After(20, function() roll:Hide() end)
    end
    safe("tirage", Show)
end)

------------------------------------------------------------------ 3. courrier qui expire
local function Me() return UnitName("player") or "?" end
On("MAIL_INBOX_UPDATE", function()
    if not (DB and GetInboxNumItems and GetInboxHeaderInfo) then return end
    local list = {}
    for i = 1, GetInboxNumItems() or 0 do
        local _, _, _, _, money, _, days, items = GetInboxHeaderInfo(i)
        if type(days) == "number" and ((items or 0) > 0 or (money or 0) > 0) then
            list[#list + 1] = math.floor(time() + days * 86400)
        end
    end
    DB.mailExpiry[Me()] = #list > 0 and list or nil
end)
local function Expiring()
    local n, soon = 0, nil
    for _, at in ipairs(DB and DB.mailExpiry[Me()] or {}) do
        local left = at - time()
        if left > 0 and left < 3 * 86400 then n = n + 1 if not soon or left < soon then soon = left end end
    end
    return n, soon
end
local function MailWarn()
    if not On_("mailexp") then return end
    local n, soon = Expiring()
    if n > 0 and CQ.Toast then
        CQ.Toast(string.format(T("Courrier : %d lettre(s) avec objets ou argent, la première expire dans %d j.",
            "Mail: %d letter(s) with items or money, the first one expires in %d d."), n, math.ceil(soon / 86400)))
    end
end
CQ.MailWarn = MailWarn
On("PLAYER_ENTERING_WORLD", function() C_Timer.After(20, function() safe("courrier", MailWarn) end) end)

------------------------------------------------------------------ 4. avant le donjon
local ready = Box("ChillQuestReadyCard", 260, 60, "TOP", -230, "ready")
ready.txt:SetJustifyH("LEFT")
ready:EnableMouse(true)
ready:SetScript("OnMouseUp", function() ready:Hide() end)
local function Icon(tex) return "|TInterface\\Icons\\" .. tex .. ":16|t " end
local function Count(ids)
    local f, n = (C_Item and C_Item.GetItemCount) or GetItemCount, 0
    for _, id in ipairs(ids) do local ok, c = pcall(f, id) n = n + (ok and tonumber(c) or 0) end
    return n
end
-- « bien nourri » : nil quand le jeu ne permet pas de lire les buffs
local function WellFed()
    local name = SpellName(19705)
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not (name and get) then return nil end
    for i = 1, 40 do
        local ok, a = pcall(get, "player", i, "HELPFUL")
        if not ok then return nil end
        if not a then return false end
        if Plain(a.name) and a.name == name then return true end
    end
    return false
end
local function Missing()
    local out = {}
    local low = 1
    for slot = 1, 18 do
        if GetInventoryItemDurability then
            local cur, max = GetInventoryItemDurability(slot)
            if cur and max and max > 0 then low = math.min(low, cur / max) end
        end
    end
    if low < 0.5 then
        out[#out + 1] = Icon("Trade_BlackSmithing") .. string.format(T("Réparer (%d %%)", "Repair (%d%%)"), math.floor(low * 100))
    end
    local free = 0
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local f = C_Container and C_Container.GetContainerNumFreeSlots
        local ok, n = pcall(f or function() return 0 end, bag)
        free = free + (ok and tonumber(n) or 0)
    end
    if free < 4 then out[#out + 1] = Icon("INV_Misc_Bag_08") .. string.format(T("Sacs : %d place(s)", "Bags: %d slot(s)"), free) end
    local _, class = UnitClass("player")
    if class == "MAGE" then
        local water = Count({ 5350, 2288, 2136, 3772, 8077, 8078, 8079 })
        if Known(5504) and water < 10 then out[#out + 1] = Icon("INV_Drink_07") .. string.format(T("Eau : %d", "Water: %d"), water) end
        if Known(1459) and Count({ 17020 }) == 0 and Known(23028) then
            out[#out + 1] = Icon("INV_Misc_Dust_01") .. T("Plus de poudre des arcanes", "Out of arcane powder")
        end
    end
    if WellFed() == false then out[#out + 1] = Icon("Spell_Misc_Food") .. T("Pas encore bien nourri", "Not well fed yet") end
    return out
end
CQ.ReadyMissing = Missing
local function Ready()
    if not On_("ready") or Busy() then return end
    local out = Missing()
    if #out == 0 then return end
    ready.txt:SetText("|cffffd100" .. T("Avant le donjon", "Before the dungeon") .. "|r\n" .. table.concat(out, "\n"))
    ready:SetHeight(28 + #out * 17)
    local actions = ChillQuestActions and ChillQuestActions:IsShown()
    if CQ.UnderClock then CQ.UnderClock(ready, actions and 60 or 0) end
    ready:Show()
    C_Timer.After(15, function() ready:Hide() end)
end

------------------------------------------------------------------ niveau gagné : le dire à la guilde (sur clic)
local ding = CreateFrame("Button", "ChillQuestDingButton", UIParent)
ding:SetSize(230, 28)
ding:SetPoint("CENTER", UIParent, "CENTER", 0, 180)
ding.bg = ding:CreateTexture(nil, "BACKGROUND")
ding.bg:SetAllPoints()
ding.bg:SetColorTexture(0.05, 0.05, 0.08, 0.88)
if CQ.Edge then CQ.Edge(ding, 0.55, 0.5, 0.42, 0.9, 10, 0) end
ding.txt = ding:CreateFontString(nil, "OVERLAY")
ding.txt:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
ding.txt:SetPoint("CENTER")
ding:RegisterForClicks("LeftButtonUp", "RightButtonUp")
ding:Hide()
ding:SetScript("OnClick", function(self, button)
    if button ~= "RightButton" and self.level and CQ.ChatSend then
        CQ.ChatSend(string.format(T("Niveau %d !", "Level %d!"), self.level), "GUILD")
    end
    self.level = nil
    self:Hide()
end)
On("PLAYER_LEVEL_UP", function(level)
    if not (On_("ding") and IsInGuild and IsInGuild() and tonumber(level)) then return end
    ding.level = tonumber(level)
    ding.txt:SetText(string.format(T("Annoncer le niveau %d à la guilde", "Tell the guild about level %d"), ding.level))
    ding:Show()
    C_Timer.After(30, function() ding:Hide() end)
end)

------------------------------------------------------------------ métier : ce qui fait encore monter
-- fenêtre d'un métier ouverte : les recettes qui peuvent encore te donner un point et dont tu as les composants
local skill = Box("ChillQuestSkillUp", 270, 60, "LEFT", 0, "skillup")
skill.txt:SetJustifyH("LEFT")
local COLOR = { [0] = "|cffff8040", [1] = "|cffffff00", [2] = "|cff40c040" }     -- orange, jaune, vert
local function Rising()
    local ui = C_TradeSkillUI
    if not (ui and ui.GetAllRecipeIDs and ui.GetRecipeInfo) then return {} end
    local ok, ids = pcall(ui.GetAllRecipeIDs)
    local out = {}
    for _, id in ipairs(ok and type(ids) == "table" and ids or {}) do
        local okI, r = pcall(ui.GetRecipeInfo, id)
        if okI and type(r) == "table" and r.learned and COLOR[r.relativeDifficulty] and (tonumber(r.numAvailable) or 0) > 0 then
            out[#out + 1] = { name = r.name or "?", n = r.numAvailable, d = r.relativeDifficulty }
        end
    end
    table.sort(out, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.name < b.name end)
    return out
end
local function ShowRising()
    if not On_("skillup") then skill:Hide() return end
    local list = Rising()
    if #list == 0 then skill:Hide() return end
    local text = "|cffffd100" .. T("Font encore monter", "Still give skill") .. "|r"
    local n = math.min(#list, 8)
    for i = 1, n do
        text = text .. "\n" .. COLOR[list[i].d] .. list[i].name .. "|r  x" .. list[i].n
    end
    skill.txt:SetText(text)
    skill:SetHeight(24 + n * 15)
    skill:Show()
end
for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE" }) do
    On(e, function() safe("métiers", ShowRising) end)
end
On("TRADE_SKILL_CLOSE", function() skill:Hide() end)

------------------------------------------------------------------ 5. compagnons de route
local seen = {}
local function Known_(m) return m and (m.n > 0 or m.fav or m.note) end
local function Meet()
    if not DB or (IsInRaid and IsInRaid()) then return end
    for i = 1, 4 do
        local name = UnitName("party" .. i)
        if name and Plain(name) and name ~= UNKNOWNOBJECT and not seen[name] then
            seen[name] = true
            local m = DB.mates[name]
            if Known_(m) and On_("mates") and CQ.Toast then
                CQ.Toast(string.format(T("Tu as déjà groupé avec %s (%d fois).", "You've grouped with %s before (%d times)."), name, m.n)
                    .. (m.note and (" " .. m.note) or ""))
            end
            -- compté après 3 min ensemble : un groupe pour changer de couche ne fait pas un compagnon
            local token = {}
            seen[name] = token
            C_Timer.After(180, function()
                if seen[name] ~= token then return end          -- le groupe a été quitté entre-temps
                for j = 1, 4 do
                    local other = UnitName("party" .. j)
                    if other and Plain(other) and other == name then
                        local k = DB.mates[name] or { n = 0 }
                        k.n, k.last = k.n + 1, time()
                        DB.mates[name] = k
                        return
                    end
                end
            end)
        end
    end
end
On("GROUP_ROSTER_UPDATE", function()
    if IsInGroup and IsInGroup() then
        safe("compagnons", Meet)
    else
        seen = {}
    end
end)
On("PLAYER_ENTERING_WORLD", function()
    -- « avant le donjon » : seulement en y entrant, pas dès qu'on rejoint un groupe pour quêter (vu le 28/12)
    local inside, kind
    if IsInInstance then inside, kind = IsInInstance() end
    if inside and kind == "party" then C_Timer.After(5, function() safe("donjon", Ready) end) end
    if IsInGroup and IsInGroup() then  -- déjà groupé (rechargement, entrée d'instance) : pas compté deux fois
        for i = 1, 4 do local n = UnitName("party" .. i) if n and Plain(n) then seen[n] = seen[n] or true end end
    end
end)

local ROWS = 12
local win = Box("ChillQuestMates", 380, 80, "CENTER", 40, "mates")
win:SetFrameStrata("DIALOG")
table.insert(UISpecialFrames, "ChillQuestMates")
win.title = win:CreateFontString(nil, "OVERLAY")
win.title:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
win.title:SetPoint("TOPLEFT", 10, -8)
win.title:SetTextColor(1, 0.82, 0)
local x = CreateFrame("Button", nil, win, "UIPanelCloseButton")
x:SetSize(24, 24)
x:SetPoint("TOPRIGHT", -2, -2)
x:SetScript("OnClick", function() win:Hide() end)
local rows, Refresh = {}, nil
StaticPopupDialogs.CHILLQUEST_NOTE = {
    text = "%s", button1 = OKAY or "OK", button2 = CANCEL or "X", hasEditBox = 1, timeout = 0, whileDead = 1, hideOnEscape = 1,
    OnAccept = function(self, name)
        local box = self.editBox or self.EditBox
        local m = DB and DB.mates[name]
        if not (box and m) then return end
        local note = (box:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
        m.note = note ~= "" and note:sub(1, 80) or nil
        Refresh()
    end,
}
local function Row(i)
    if rows[i] then return rows[i] end
    local b = CreateFrame("Button", nil, win)
    b:SetSize(352, 18)
    b:SetPoint("TOPLEFT", 14, -30 - (i - 1) * 19)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.txt = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.txt:SetAllPoints()
    b.txt:SetJustifyH("LEFT")
    b.txt:SetWordWrap(false)
    b:SetScript("OnClick", function(self, button)
        local m = self.name and DB.mates[self.name]
        if not m then return end
        if button == "RightButton" then m.fav = not m.fav or nil Refresh()
        elseif StaticPopup_Show then StaticPopup_Show("CHILLQUEST_NOTE", self.name, nil, self.name) end
    end)
    b:SetScript("OnEnter", function(self)
        if not self.name then return end
        Tip(self, self.name, 1, 0.82, 0, "ANCHOR_RIGHT")
        GameTooltip:AddLine(T("Clic : écrire une note. Clic droit : mettre ou retirer l'étoile.",
            "Click: write a note. Right-click: add or remove the star."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", TipHide)
    rows[i] = b
    return b
end
Refresh = function()
    if not (DB and win:IsShown()) then return end
    win.title:SetText(T("Compagnons de route", "Travel companions"))
    local names = {}
    for n in pairs(DB.mates) do names[#names + 1] = n end
    table.sort(names, function(a, b)
        local ma, mb = DB.mates[a], DB.mates[b]
        if (ma.fav and 1 or 0) ~= (mb.fav and 1 or 0) then return ma.fav == true end
        return (ma.last or 0) > (mb.last or 0)
    end)
    local n = math.min(#names, ROWS)
    for i = 1, math.max(1, n) do
        local r, name = Row(i), names[i]
        r.name = name
        local m = name and DB.mates[name]
        r.txt:SetText(m and ((m.fav and "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:14|t " or "     ") .. name
            .. "  |cff9a9a9a" .. string.format(T("%d fois", "%d times"), m.n) .. "|r" .. (m.note and ("  |cffffd100" .. m.note .. "|r") or ""))
            or ("|cff999999" .. T("(personne pour l'instant)", "(nobody yet)") .. "|r"))
        r:Show()
    end
    for i = math.max(1, n) + 1, #rows do rows[i]:Hide() end
    win:SetHeight(38 + math.max(1, n) * 19)
end
win:SetScript("OnShow", function() safe("compagnons", Refresh) end)
CQ.MatesToggle = function() win:SetShown(not win:IsShown()) end

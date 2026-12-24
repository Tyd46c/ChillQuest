-- ChillQuest - petites aides de jeu (demandées le 24/12) :
--   1. combien avant le niveau : au-dessus du cadre de la cible, « encore ~23 comme lui pour le niveau 41 »
--      (ChillQuest retient l'XP que chaque monstre t'a donnée) ;
--   2. minuteur des contrôles : Métamorphose, Assommer, Peur, Entraves, Hibernation, Nova de givre ; un son
--      et un avertissement 5 s avant le réveil (pour les contrôles de 15 s ou plus) ;
--   3. « Contresort ! » : ta cible lance un sort interruptible et ton interruption est prête (mage, voleur,
--      guerrier, chaman) : un gros texte au centre de l'écran tant que dure le sort ;
--   4. le PNJ le plus proche : ChillQuest retient les marchands, réparateurs et maîtres que tu visites ; le
--      bouton « PNJ » sous l'horloge pose la flèche sur le plus proche de ce continent ;
--   5. trop de monstres : 3 monstres ou plus te ciblent en combat (lu sur les barres de vie au-dessus des
--      têtes) : « 3 monstres sur toi ! » ;
--   6. XP reposée : en te déconnectant hors d'une auberge ou d'une ville, un rappel (elle monte 4 fois moins vite).
-- Rien ne tourne au repos : le minuteur et le compte des monstres ne vivent que quand il le faut. Si le jeu cache
-- une valeur aux addons (« secrète »), l'aide concernée se tait simplement.
local ADDON, CQ = ...
local T, Print, safe, On = CQ.T, CQ.Print, CQ.safe, CQ.On
local Plain = CQ.Plain
local DB
CQ.UseDB(function(db)
    DB = db
    DB.assist = DB.assist or {}
    DB.npcs = DB.npcs or {}
    DB.xpMobs = DB.xpMobs or {}
end)
local function On_(key) return DB and DB.assist and DB.assist[key] ~= false end
CQ.AssistOn = On_

local function Busy() return InCombatLockdown and InCombatLockdown() end
local function Same(a, b)
    if not UnitIsUnit then return a == b end
    local ok, r = pcall(UnitIsUnit, a, b)
    return ok and Plain(r) and r and true or false
end
local function SpellName(id)
    return (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id)) or nil
end
local function Known(id)
    for _, f in ipairs({ IsPlayerSpell, IsSpellKnown }) do
        if type(f) == "function" then local ok, k = pcall(f, id) if ok and k then return true end end
    end
    return false
end
local function Ready(id)                               -- vrai si le sort n'est pas en recharge (hors recharge globale)
    if not (C_Spell and C_Spell.GetSpellCooldown) then return true end
    local ok, c = pcall(C_Spell.GetSpellCooldown, id)
    if not (ok and type(c) == "table") or not (Plain(c.startTime) and Plain(c.duration)) then return true end
    return (c.startTime or 0) == 0 or (c.duration or 0) <= 1.5 or (c.startTime + c.duration - GetTime()) <= 0
end

------------------------------------------------------------------ le gros texte au centre
local shout = CreateFrame("Frame", "ChillQuestShout", UIParent)
shout:SetSize(600, 40)
shout:SetPoint("CENTER", 0, 200)
shout:SetFrameStrata("HIGH")
shout:Hide()
shout.text = shout:CreateFontString(nil, "OVERLAY")
shout.text:SetFont(STANDARD_TEXT_FONT, 28, "THICKOUTLINE")
shout.text:SetAllPoints()
local function ShoutTick(self)
    if self.hold then return end
    local age = GetTime() - (self.at or 0)
    if age > (self.dur or 2) + 0.5 then self:Hide() self:SetScript("OnUpdate", nil)
    elseif age > (self.dur or 2) then self:SetAlpha(((self.dur or 2) + 0.5 - age) * 2) end
end
-- hold : reste jusqu'à ShoutHide (le sort à interrompre) ; sinon dur secondes
local function Shout(msg, r, g, b, dur, hold, tag)
    shout.text:SetText(msg)
    shout.text:SetTextColor(r or 1, g or 0.3, b or 0.3)
    shout.at, shout.dur, shout.hold, shout.tag = GetTime(), dur or 2, hold, tag
    shout:SetAlpha(1)
    shout:Show()
    shout:SetScript("OnUpdate", ShoutTick)
    if DB and DB.sound ~= false and PlaySound and SOUNDKIT then
        pcall(PlaySound, SOUNDKIT.RAID_WARNING or SOUNDKIT.IG_ABILITY_ICON_DROP or 8959)
    end
end
local function ShoutHide(tag)
    if shout:IsShown() and (not tag or shout.tag == tag) then shout:Hide() shout:SetScript("OnUpdate", nil) end
end
CQ.Shout, CQ.ShoutHide = Shout, ShoutHide

------------------------------------------------------------------ 1. combien avant le niveau
local xpPattern
local function XpPattern()
    local f = COMBATLOG_XPGAIN_FIRSTPERSON
    if type(f) ~= "string" then return nil end
    if xpPattern and xpPattern[1] == f then return xpPattern[2] end
    local p = f:gsub("%.$", "")
    p = p:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    p = p:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
    xpPattern = { f, "^" .. p }
    return xpPattern[2]
end
local kills = (ChillQuestTargetFrame or TargetFrame or UIParent):CreateFontString("ChillQuestKillsToLevel", "OVERLAY")
kills:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
kills:SetPoint("BOTTOMLEFT", ChillQuestTargetFrame or TargetFrame or UIParent, "TOPLEFT", 4, 3)
kills:SetTextColor(0.7, 0.85, 1)
local function UpdateKills()
    kills:SetText("")
    if not (On_("kills") and DB) then return end
    if not (UnitExists("target") and not UnitIsPlayer("target")) then return end
    local okA, can = pcall(UnitCanAttack, "player", "target")
    if not (okA and Plain(can) and can) then return end
    local name = UnitName("target")
    if not (Plain(name) and name) then return end
    local xp = DB.xpMobs[name]
    local cap = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
    local lvl = UnitLevel("player") or 1
    if not xp or xp <= 0 or lvl >= cap then return end
    local cur, max = UnitXP("player") or 0, UnitXPMax("player") or 0
    if not (Plain(cur) and Plain(max)) or max <= 0 then return end
    local n = math.ceil(math.max(1, max - cur) / xp)
    kills:SetText(string.format(T("encore ~%d comme lui pour le niveau %d", "~%d more like this for level %d"), n, lvl + 1))
end
CQ.KillsToLevelUpdate = function() safe("avant le niveau", UpdateKills) end
CQ.KillsToLevelText = function() return kills:GetText() end
On("CHAT_MSG_COMBAT_XP_GAIN", function(msg)
    safe("avant le niveau", function()
        if not (DB and Plain(msg) and type(msg) == "string") then return end
        local p = XpPattern()
        if not p then return end
        local name, xp = msg:match(p)
        xp = tonumber(xp)
        if name and xp and xp > 0 then DB.xpMobs[name] = xp end
        UpdateKills()
    end)
end)
On("PLAYER_TARGET_CHANGED", CQ.KillsToLevelUpdate)
On("PLAYER_XP_UPDATE", CQ.KillsToLevelUpdate)
On("PLAYER_LEVEL_UP", function() C_Timer.After(0.5, CQ.KillsToLevelUpdate) end)

------------------------------------------------------------------ 2. minuteur des contrôles
-- [numéro du sort] = durée en secondes (JcE) ; le nom du contrôle vient du jeu
local CC = {
    [118] = 20, [12824] = 30, [12825] = 40, [12826] = 50, [28271] = 50, [28272] = 50,   -- Métamorphose
    [122] = 8, [865] = 8, [6131] = 8, [10230] = 8,                                       -- Nova de givre
    [6770] = 25, [2070] = 35, [11297] = 45,                                              -- Assommer
    [5782] = 10, [6213] = 15, [6215] = 20,                                               -- Peur
    [9484] = 30, [9485] = 40, [10955] = 50,                                              -- Entraves des morts-vivants
    [2637] = 20, [18657] = 30, [18658] = 40,                                             -- Hibernation
}
CQ.AssistCC = CC
local cc = CreateFrame("StatusBar", "ChillQuestCC", UIParent)
cc:SetSize(200, 16)
cc:SetPoint("CENTER", 0, 160)
cc:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
cc:SetStatusBarColor(0.4, 0.6, 1)
cc:Hide()
cc.bg = cc:CreateTexture(nil, "BACKGROUND")
cc.bg:SetAllPoints()
cc.bg:SetColorTexture(0, 0, 0, 0.6)
cc.text = cc:CreateFontString(nil, "OVERLAY")
cc.text:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
cc.text:SetPoint("CENTER")
if CQ.Movable then CQ.Movable(cc, "cc") end
local function CCStop() cc:Hide() cc:SetScript("OnUpdate", nil) cc.run = nil end
local function CCTick(self)
    local r = self.run
    if not r then CCStop() return end
    local left = r.ends - GetTime()
    if left <= 0 then CCStop() return end
    -- la cible est celle du contrôle et le jeu montre ses effets : contrôle cassé ?
    if r.guid and UnitGUID then
        local ok, g = pcall(UnitGUID, "target")
        if ok and Plain(g) and g == r.guid and CQ.GetUnitAura and GetTime() - r.start > 1 then
            local found, readable = false, true
            for i = 1, 40 do
                local okA, d = pcall(CQ.GetUnitAura, "target", i, "HARMFUL")
                if not okA then readable = false break end
                if not d then break end
                if not Plain(d.name) then readable = false break end
                if d.name == r.name then found = true break end
            end
            if readable and not found then CCStop() return end
        end
    end
    self:SetValue(left)
    self.text:SetText(string.format(T("%s : %d s", "%s: %d s"), r.name, math.ceil(left)))
    if r.total >= 15 and left <= 5 and not r.warned then
        r.warned = true
        self:SetStatusBarColor(1, 0.5, 0.1)
        Shout(string.format(T("%s : réveil dans 5 s !", "%s: wakes in 5 s!"), r.name), 1, 0.6, 0.2, 1.5)
    end
end
CQ.CCTick = function() CCTick(cc) end
local function OnCC(id)
    local dur = CC[id]
    if not (dur and On_("cc")) then return end
    local g
    if UnitGUID then local ok, v = pcall(UnitGUID, "target") if ok and Plain(v) then g = v end end
    cc.run = { name = SpellName(id) or "?", total = dur, start = GetTime(), ends = GetTime() + dur, guid = g }
    cc:SetMinMaxValues(0, dur)
    cc:SetStatusBarColor(0.4, 0.6, 1)
    cc:Show()
    cc:SetScript("OnUpdate", CCTick)
    CCTick(cc)
end

------------------------------------------------------------------ 3. « Contresort ! »
local INTERRUPT = { MAGE = { 2139 }, ROGUE = { 1766 }, WARRIOR = { 6552, 72 }, SHAMAN = { 8042 } }
local function MyInterrupt()
    local _, class = UnitClass("player")
    for _, id in ipairs(INTERRUPT[class or ""] or {}) do
        if Known(id) and Ready(id) then return id end
    end
end
local function CheckCast()
    if not On_("interrupt") then return end
    if not UnitExists("target") then ShoutHide("kick") return end
    local okA, can = pcall(UnitCanAttack, "player", "target")
    if not (okA and Plain(can) and can) then return end
    local name, notInt
    if UnitCastingInfo then
        local r = { pcall(UnitCastingInfo, "target") }
        if r[1] and r[2] then name, notInt = r[2], r[9] end
    end
    if not name and UnitChannelInfo then
        local r = { pcall(UnitChannelInfo, "target") }
        if r[1] and r[2] then name, notInt = r[2], r[8] end
    end
    if not name or not Plain(name) or not Plain(notInt) or notInt then ShoutHide("kick") return end
    local id = MyInterrupt()
    if not id then return end
    Shout(string.format(T("%s ! (%s)", "%s! (%s)"), SpellName(id) or "?", name), 1, 0.25, 0.25, 2, true, "kick")
end
CQ.AssistCheckCast = function() safe("interruption", CheckCast) end
for _, e in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START" }) do
    On(e, function(unit) if unit == "target" then CQ.AssistCheckCast() end end)
end
for _, e in ipairs({ "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED",
                     "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_CHANNEL_STOP" }) do
    On(e, function(unit) if unit == "target" then ShoutHide("kick") end end)
end
On("PLAYER_TARGET_CHANGED", function() ShoutHide("kick") CQ.AssistCheckCast() end)

On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, id)
    if unit ~= "player" or type(id) ~= "number" or not Plain(id) then return end
    safe("contrôles", OnCC, id)
    -- ton interruption vient de partir : le gros texte n'a plus lieu d'être
    local _, class = UnitClass("player")
    for _, k in ipairs(INTERRUPT[class or ""] or {}) do if k == id then ShoutHide("kick") end end
end)

------------------------------------------------------------------ 4. le PNJ le plus proche
local KINDS = {
    repair = { "réparateur", "repairer" }, vendor = { "marchand", "vendor" }, trainer = { "maître de classe", "class trainer" },
}
local function World(map, x, y)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D and map and x and y) then return end
    local ok, cont, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if ok and cont and pos then return cont, pos.x, pos.y end
end
local function Remember(kind)
    if not DB then return end
    local name = UnitName("npc")
    if not (Plain(name) and name) then return end
    local m, x, y = CQ.PlayerPos()
    if not (m and x and y and Plain(x) and Plain(y)) or (x == 0 and y == 0) then return end
    local key = name .. "@" .. m
    local e = DB.npcs[key] or {}
    e.n, e.m, e.x, e.y = name, m, x, y
    e[kind] = true
    DB.npcs[key] = e
end
On("MERCHANT_SHOW", function()
    safe("pnj", function()
        Remember("vendor")
        if CanMerchantRepair and CanMerchantRepair() then Remember("repair") end
    end)
end)
On("TRAINER_SHOW", function()
    safe("pnj", function()
        local trade = IsTradeskillTrainer and IsTradeskillTrainer()
        if not trade then Remember("trainer") end
    end)
end)
local function Nearest(kind)
    local m, x, y = CQ.PlayerPos()
    local c0, wx, wy = World(m, x, y)
    if not c0 then return end
    local best, bd
    for _, e in pairs(DB.npcs or {}) do
        if e[kind] then
            local c, ex, ey = World(e.m, e.x, e.y)
            if c == c0 then
                local d = math.sqrt((ex - wx) ^ 2 + (ey - wy) ^ 2)
                if not bd or d < bd then best, bd = e, d end
            end
        end
    end
    return best, bd
end
CQ.NearestNpc = Nearest
local function GoTo(kind)
    local e, d = Nearest(kind)
    local k = KINDS[kind]
    if not e then
        Print(string.format(T("Aucun %s connu sur ce continent : ChillQuest retient ceux que tu visites.",
            "No known %s on this continent: ChillQuest remembers the ones you visit."), T(k[1], k[2])))
        return
    end
    if CQ.TomTom and CQ.TomTom.AddWaypoint then
        CQ.TomTom:AddWaypoint(e.m, e.x, e.y, { title = e.n, from = "ChillQuest", persistent = false, crazy = true })
    end
    Print(string.format(T("Flèche vers %s (%s), à %d m.", "Arrow to %s (%s), %d yd away."), e.n, T(k[1], k[2]), math.floor(d + 0.5)))
end
CQ.GoToNpc = GoTo

local menu = CreateFrame("Frame", "ChillQuestNpcMenu", UIParent, "BackdropTemplate")
menu:SetSize(150, 84)
menu:SetFrameStrata("DIALOG")
menu:Hide()
if CQ.Skin then CQ.Skin(menu, false, true) end
do
    local prev
    for _, kind in ipairs({ "repair", "vendor", "trainer" }) do
        local k = KINDS[kind]
        local label = k[1]:gsub("^%l", string.upper)
        local b = CQ.MakeButton(menu, label, (k[2]:gsub("^%l", string.upper)), 136, 0.23, 0.44, 0.83)
        b:SetPoint("TOP", prev or menu, prev and "BOTTOM" or "TOP", 0, prev and -3 or -6)
        b:SetScript("OnClick", function() menu:Hide() safe("pnj", GoTo, kind) end)
        prev = b
    end
end
if CQ.AddClockButton and CQ.MakeButton then
    local btn = CQ.MakeButton(UIParent, "PNJ", "NPC", 36, 0.27, 0.27, 0.3)
    btn:SetHeight(18)
    btn:SetScript("OnClick", function(self)
        if menu:IsShown() then menu:Hide() return end
        menu:ClearAllPoints()
        menu:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -2)
        menu:Show()
    end)
    btn:SetScript("OnEnter", function(self)
        CQ.Tip(self, T("Le PNJ le plus proche", "The nearest NPC"), 1, 0.82, 0)
        GameTooltip:AddLine(T("Réparateur, marchand ou maître de classe : la flèche te guide vers le plus proche que tu as déjà visité.",
            "Repairer, vendor or class trainer: the arrow guides you to the nearest one you have visited."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", CQ.TipHide)
    CQ.NpcButton = btn
    CQ.AddClockButton(btn, "btnNpc")
end

------------------------------------------------------------------ 5. trop de monstres sur toi
local mobs = CreateFrame("Frame")
local mobAcc, mobLast, mobWarnAt = 0, 0, -100
local function CountMobs()
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return 0 end
    local n = 0
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if not ok or type(plates) ~= "table" then return 0 end
    for _, p in ipairs(plates) do
        local u = p.namePlateUnitToken or (p.UnitFrame and p.UnitFrame.unit)
        if u and not UnitIsPlayer(u) then
            local okA, can = pcall(UnitCanAttack, "player", u)
            if okA and Plain(can) and can and Same(u .. "target", "player") then n = n + 1 end
        end
    end
    return n
end
CQ.CountMobsOnMe = CountMobs
local function MobTick(self, dt)
    mobAcc = mobAcc + (dt or 0)
    if mobAcc < 0.5 then return end
    mobAcc = 0
    local n = CountMobs()
    if n >= 3 and mobLast < 3 and GetTime() - mobWarnAt > 10 then
        mobWarnAt = GetTime()
        Shout(string.format(T("%d monstres sur toi !", "%d monsters on you!"), n), 1, 0.45, 0.1, 2)
    end
    mobLast = n
end
CQ.MobTick = function() MobTick(mobs, 1) end
On("PLAYER_REGEN_DISABLED", function()
    if On_("mobs") then mobLast, mobAcc = 0, 0 mobs:SetScript("OnUpdate", MobTick) end
end)
On("PLAYER_REGEN_ENABLED", function() mobs:SetScript("OnUpdate", nil) end)

------------------------------------------------------------------ 6. XP reposée à la déconnexion
On("PLAYER_CAMPING", function()
    safe("repos", function()
        if not On_("camp") or not IsResting or IsResting() then return end
        local cap = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
        if (UnitLevel("player") or 1) >= cap then return end
        Print("|cffffd100" .. T("Tu n'es pas dans une auberge ni une ville : ton XP reposée montera 4 fois moins vite.",
            "You are not in an inn or a city: your rested XP will build 4 times slower.") .. "|r")
    end)
end)

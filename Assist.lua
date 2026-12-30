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
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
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
shout.text:SetShadowOffset(2, -2)
shout.text:SetShadowColor(0, 0, 0, 0.9)
-- un bandeau sombre qui s'efface sur les côtés, derrière le texte (allure commune, 24/12)
for i, side in ipairs({ "LEFT", "RIGHT" }) do
    local band = shout:CreateTexture(nil, "BACKGROUND")
    band:SetPoint("TOP", 0, 6) band:SetPoint("BOTTOM", 0, -6)
    band:SetPoint(side == "LEFT" and "LEFT" or "RIGHT")
    band:SetPoint(side == "LEFT" and "RIGHT" or "LEFT", shout, "CENTER")
    band:SetColorTexture(1, 1, 1, 1)
    local clear, dark = CreateColor and CreateColor(0, 0, 0, 0), CreateColor and CreateColor(0, 0, 0, 0.55)
    if not (band.SetGradient and clear and pcall(band.SetGradient, band, "HORIZONTAL", i == 1 and clear or dark, i == 1 and dark or clear)) then
        band:SetColorTexture(0, 0, 0, 0.35)
    end
end
if CQ.Pop then CQ.Pop(shout.text:GetParent()) end
local function ShoutTick(self)
    if self.hold then return end
    local age = GetTime() - (self.at or 0)
    if age > (self.dur or 2) + 0.5 then self:Hide() self:SetScript("OnUpdate", nil)
    elseif age > (self.dur or 2) then self:SetAlpha(((self.dur or 2) + 0.5 - age) * 2) end
end
-- hold : reste jusqu'à ShoutHide (le sort à interrompre) ; sinon dur secondes
local function Shout(msg, r, g, b, dur, hold, tag, silent)
    shout.text:SetFont(STANDARD_TEXT_FONT, tag == "kick" and 40 or 28, "THICKOUTLINE")
    if tag ~= "kick" and ChillQuestKick then ChillQuestKick:Hide() end
    shout.text:SetText(msg)
    shout.text:SetTextColor(r or 1, g or 0.3, b or 0.3)
    shout.at, shout.dur, shout.hold, shout.tag = GetTime(), dur or 2, hold, tag
    shout:SetAlpha(1)
    shout:Show()
    shout:SetScript("OnUpdate", ShoutTick)
    if not silent and DB and DB.sound ~= false and PlaySound and SOUNDKIT then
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
local killsShort                  -- la version courte, pour la boîte de distance (Range.lua)
CQ.KillsShort = function() return killsShort end
CQ.KillsHide = function(hide) kills:SetAlpha(hide and 0 or 1) end   -- déjà dans la boîte de distance
local function UpdateKills()
    kills:SetText("")
    killsShort = nil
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
    killsShort = string.format(T("~%d avant le niv. %d", "~%d to level %d"), n, lvl + 1)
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
        if name and xp and xp > 0 then
            DB.xpMobs[name] = xp
            if CQ.NoteXpRate then CQ.NoteXpRate(name, xp) end
        end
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
    [20066] = 6,                                                                         -- Repentir
    [710] = 20, [18647] = 30,                                                            -- Bannissement
    [339] = 12, [1062] = 15, [5195] = 18, [5196] = 21, [9852] = 24, [9853] = 27,         -- Sarments
    [2094] = 10,                                                                         -- Cécité
    [19386] = 12, [24132] = 12, [24133] = 12,                                            -- Piqûre de wyverne
    [1513] = 10, [14326] = 15, [14327] = 20,                                             -- Effrayer une bête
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
cc.icon = cc:CreateTexture(nil, "ARTWORK")
cc.icon:SetSize(18, 18)
cc.icon:SetPoint("RIGHT", cc, "LEFT", -6, 0)
cc.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
if CQ.StyleBar then CQ.StyleBar(cc) end      -- allure commune (24/12)
if CQ.Movable then CQ.Movable(cc, "cc") end
local function CCStop() cc:Hide() cc:SetScript("OnUpdate", nil) cc.run = nil end
local ccAcc = 0
local function CCTick(self, dt)
    local r = self.run
    if not r then CCStop() return end
    ccAcc = ccAcc + (dt or 1)
    if ccAcc < 0.1 then return end                     -- 10 fois par seconde suffit
    ccAcc = 0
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
    cc.icon:SetTexture((C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)) or (GetSpellTexture and GetSpellTexture(id)))
    cc:SetMinMaxValues(0, dur)
    cc:SetStatusBarColor(0.4, 0.6, 1)
    cc:Show()
    cc:SetScript("OnUpdate", CCTick)
    CCTick(cc)
end

------------------------------------------------------------------ 3. « Contresort ! »
local INTERRUPT = { MAGE = { 2139 }, ROGUE = { 1766 }, WARRIOR = { 6552, 72 }, SHAMAN = { 8042 },
    PRIEST = { 15487 }, PALADIN = { 10308, 5589, 5588, 853 }, DRUID = { 16979, 8983, 6798, 5211 } }
local function MyInterrupt()
    local _, class = UnitClass("player")
    for _, id in ipairs(INTERRUPT[class or ""] or {}) do
        -- druide : Sonner et Charge farouche ne servent que dans la bonne forme
        local usable = true
        if class == "DRUID" and C_Spell and C_Spell.IsSpellUsable then usable = C_Spell.IsSpellUsable(id) ~= false end
        if usable and Known(id) and Ready(id) then return id end
    end
end
-- (28/12, « on a du mal à voir qu'il faut couper ») : en plus du texte, plus grand, l'icône de ton sort
-- d'interruption qui bat dans un cadre rouge. C'est un signal, pas un bouton.
local kick = CreateFrame("Frame", "ChillQuestKick", UIParent)
kick:SetSize(72, 72)
kick:SetPoint("CENTER", UIParent, "CENTER", 0, 130)
kick:SetFrameStrata("HIGH")
kick:Hide()
kick.glow = kick:CreateTexture(nil, "BACKGROUND")
kick.glow:SetPoint("TOPLEFT", -7, 7)
kick.glow:SetPoint("BOTTOMRIGHT", 7, -7)
kick.glow:SetColorTexture(1, 0.1, 0.1, 1)
kick.icon = kick:CreateTexture(nil, "ARTWORK")
kick.icon:SetAllPoints()
kick.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
pcall(function()                                     -- le battement ; sans lui, le cadre reste rouge fixe
    local group = kick.glow:CreateAnimationGroup()
    local fade = group:CreateAnimation("Alpha")
    fade:SetFromAlpha(1) fade:SetToAlpha(0.15) fade:SetDuration(0.25)
    group:SetLooping("BOUNCE")
    kick:SetScript("OnShow", function() group:Play() end)
end)
if CQ.Movable then CQ.Movable(kick, "kick", true) end
if shout.HookScript then shout:HookScript("OnHide", function() kick:Hide() end) end

local function Kick(id, msg)
    Shout(msg, 1, 0.25, 0.25, 2, true, "kick")
    kick.icon:SetTexture(C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id))
    kick:SetAlpha(1)
    kick:Show()
end
-- depuis les options : voir l'alerte 5 secondes, pour la placer (l'ancre au coin)
CQ.KickPreview = function()
    local _, class = UnitClass("player")
    local id = (INTERRUPT[class or ""] or INTERRUPT.MAGE)[1]
    Kick(id, string.format("%s !", SpellName(id) or "?"))
    C_Timer.After(5, function() ShoutHide("kick") end)
end

local function CheckCast()
    if not On_("interrupt") then return end
    if not UnitExists("target") then ShoutHide("kick") return end
    local okA, can = pcall(UnitCanAttack, "player", "target")
    if not (okA and Plain(can) and can) then return end
    local name, notInt
    if UnitCastingInfo then
        local r = { pcall(UnitCastingInfo, "target") }
        if r[1] and type(r[2]) ~= "nil" then name, notInt = r[2], r[9] end
    end
    if type(name) == "nil" and UnitChannelInfo then
        local r = { pcall(UnitChannelInfo, "target") }
        if r[1] and type(r[2]) ~= "nil" then name, notInt = r[2], r[8] end
    end
    if type(name) == "nil" then ShoutHide("kick") return end
    -- le jeu peut cacher aux addons le nom du sort et « interruptible » : on prévient quand même
    local hidden = type(notInt) ~= "nil" and not Plain(notInt)
    if not hidden and notInt then ShoutHide("kick") return end
    local id = MyInterrupt()
    if not id then return end
    local spell = SpellName(id) or "?"
    Kick(id, Plain(name) and string.format(T("%s ! (%s)", "%s! (%s)"), spell, name) or (spell .. " !"))
    if hidden then                                   -- le jeu seul sait : il rend l'alerte invisible si besoin
        for _, f in ipairs({ shout, kick }) do
            if f.SetAlphaFromBoolean then pcall(f.SetAlphaFromBoolean, f, notInt, 0, 1) end
        end
    end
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
        CQ.Notify("|cffffd100" .. T("Tu n'es pas dans une auberge ni une ville : ton XP reposée montera 4 fois moins vite.",
            "You are not in an inn or a city: your rested XP will build 4 times slower.") .. "|r")
    end)
end)

------------------------------------------------------------------ 7. compétences d'arme (demandé le 24/12)
-- En vanilla, une compétence d'arme basse fait rater tes coups. Les compétences d'arme et la défense sont les
-- lignes dont le maximum vaut 5 fois ton niveau. Rappel (une fois par niveau) pour les armes que tu portes.
local function WeaponSkills()
    local out = {}
    if not (GetNumSkillLines and GetSkillLineInfo) then return out end
    local lvl = UnitLevel("player") or 1
    local okN, n = pcall(GetNumSkillLines)
    if not (okN and type(n) == "number") then return out end
    for i = 1, n do
        local ok, name, header, _, rank, _, _, max = pcall(GetSkillLineInfo, i)
        if ok and not header and type(name) == "string" and type(rank) == "number" and max == 5 * lvl then
            out[#out + 1] = { name = name, rank = rank, max = max }
        end
    end
    return out
end
CQ.WeaponSkills = WeaponSkills
local function WornTypes()
    local t = {}
    for _, slot in ipairs({ 16, 17, 18 }) do
        local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
        if link then
            local info = { (C_Item and C_Item.GetItemInfo or GetItemInfo)(link) }
            if type(info[7]) == "string" then t[#t + 1] = info[7] end
        end
    end
    return t
end
local function Worn(skill, types)
    for _, s in ipairs(types) do
        if s == skill or s:find(skill, 1, true) == 1 or skill:find(s, 1, true) == 1 then return true end
    end
    return false
end
local function SkillReminder()
    if not (DB and On_("skills")) then return end
    local lvl = UnitLevel("player") or 1
    if DB.assist.skillWarned == lvl then return end
    local types, late = WornTypes(), {}
    for _, s in ipairs(WeaponSkills()) do
        if s.max - s.rank >= 25 and Worn(s.name, types) then late[#late + 1] = string.format("%s %d / %d", s.name, s.rank, s.max) end
    end
    if #late == 0 then return end
    DB.assist.skillWarned = lvl
    CQ.Notify("|cffffd100" .. T("Compétence d'arme en retard : ", "Weapon skill lagging behind: ") .. table.concat(late, ", ")
        .. T(". Frappe un peu avec : sinon tes coups ratent plus souvent.", ". Hit things with it a bit: otherwise you miss more often.") .. "|r")
end
CQ.SkillReminder = function() safe("compétences", SkillReminder) end
On("PLAYER_LEVEL_UP", function() C_Timer.After(3, CQ.SkillReminder) end)
On("PLAYER_ENTERING_WORLD", function() C_Timer.After(12, CQ.SkillReminder) end)

------------------------------------------------------------------ 8. les monstres qui rapportent le plus
-- XP par minute de combat, par monstre et par zone (le temps depuis le début du combat ou le monstre d'avant)
local fightFrom
On("PLAYER_REGEN_DISABLED", function() fightFrom = GetTime() end)
local function NoteRate(name, xp)
    if not (DB and fightFrom and On_("best")) then return end
    local secs = math.max(3, GetTime() - fightFrom)
    fightFrom = GetTime()
    local m = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if not m then return end
    DB.xpRates = DB.xpRates or {}
    DB.xpRates[m] = DB.xpRates[m] or {}
    local e = DB.xpRates[m][name] or { xp = xp, secs = secs, n = 0 }
    e.n = math.min(10, e.n + 1)
    e.xp = xp
    e.secs = e.secs + (secs - e.secs) / e.n                 -- moyenne des 10 derniers, à peu près
    DB.xpRates[m][name] = e
end
CQ.NoteXpRate = NoteRate
local function BestHere(k)
    local m = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local list = {}
    for name, e in pairs((DB.xpRates or {})[m or 0] or {}) do list[#list + 1] = { name, e.xp * 60 / e.secs } end
    table.sort(list, function(a, b) return a[2] > b[2] end)
    while #list > (k or 3) do table.remove(list) end
    return list
end
CQ.BestMobsHere = BestHere

------------------------------------------------------------------ 9. invitations des amis et de la guilde
-- éteint au départ ; une invitation d'un inconnu reste comme avant
local function Trusted(name, guid)
    if guid and Plain(guid) then
        if C_FriendList and C_FriendList.IsFriend then local ok, f = pcall(C_FriendList.IsFriend, guid) if ok and f then return true end end
        if IsGuildMember then local ok, g = pcall(IsGuildMember, guid) if ok and g then return true end end
        if C_BattleNet and C_BattleNet.GetGameAccountInfoByGUID then
            local ok, i = pcall(C_BattleNet.GetGameAccountInfoByGUID, guid)
            if ok and i then return true end
        end
    end
    if name and C_FriendList and C_FriendList.GetFriendInfo then
        local ok, i = pcall(C_FriendList.GetFriendInfo, name)
        if ok and i then return true end
    end
    return false
end
On("PARTY_INVITE_REQUEST", function(name, _, _, _, _, _, guid)
    safe("invitations", function()
        if not (DB and DB.assist.invite == true) or not (Plain(name) and name) then return end
        if not Trusted(name, guid) then return end
        if AcceptGroup then AcceptGroup() end
        if StaticPopup_Hide then StaticPopup_Hide("PARTY_INVITE") end
        Print(string.format(T("Invitation de %s acceptée (ami ou guilde).", "Invite from %s accepted (friend or guild)."), name))
    end)
end)

------------------------------------------------------------------ 10. recharges de métier
-- [nom affiché] = sorts (le premier connu sert) ; le sel : objet (Saupoudreuse de sel)
local PROFCD = {
    { fr = "Transmutation", en = "Transmute", spells = { 17187, 11479, 11480, 17559, 17560, 17561, 17562, 17563, 17564, 17565, 17566 } },
    { fr = "Étoffe lunaire", en = "Mooncloth", spells = { 18560 } },
    { fr = "Sel raffiné", en = "Refined salt", item = 15846 },
}
local function Char() return (UnitName("player") or "?") end
local function CdLeft(e)
    if e.spells then
        for _, id in ipairs(e.spells) do
            if Known(id) then
                if not (C_Spell and C_Spell.GetSpellCooldown) then return nil end
                local ok, c = pcall(C_Spell.GetSpellCooldown, id)
                if not (ok and type(c) == "table" and Plain(c.startTime) and Plain(c.duration)) then return nil end
                if (c.startTime or 0) == 0 or (c.duration or 0) <= 1.5 then return 0 end
                return math.max(0, c.startTime + c.duration - GetTime())
            end
        end
    elseif e.item and ((C_Item and C_Item.GetItemCount) or GetItemCount or function() return 0 end)(e.item) > 0 then
        local f = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
        if not f then return nil end
        local ok, s, d = pcall(f, e.item)
        if not (ok and Plain(s) and Plain(d)) then return nil end
        if (s or 0) == 0 then return 0 end
        return math.max(0, s + d - GetTime())
    end
end
local function ScanProf()
    if not (DB and On_("profcd")) then return end
    DB.profCD = DB.profCD or {}
    local mine = DB.profCD[Char()] or {}
    for _, e in ipairs(PROFCD) do
        local left = CdLeft(e)
        if left then
            mine[e.fr] = time() + math.floor(left)
        end
    end
    DB.profCD[Char()] = mine
end
CQ.ScanProfCD = function() safe("recharges", ScanProf) end
local notified = {}
local function ProfTick()
    if not (DB and On_("profcd")) then return end
    ScanProf()
    for _, e in ipairs(PROFCD) do
        local at = (DB.profCD[Char()] or {})[e.fr]
        if at then
            if at <= time() and notified[e.fr] == false then
                CQ.Notify("|cff55ff55" .. string.format(T("%s : de nouveau prête !", "%s: ready again!"), T(e.fr, e.en)) .. "|r")
            end
            notified[e.fr] = at <= time()
        end
    end
end
CQ.ProfTick = function() safe("recharges", ProfTick) end
On("PLAYER_ENTERING_WORLD", function() C_Timer.After(10, CQ.ProfTick) end)
On("TRADE_SKILL_CLOSE", function() C_Timer.After(1, CQ.ScanProfCD) end)
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(60, CQ.ProfTick) end

------------------------------------------------------------------ 11. pourquoi je suis mort
-- les 5 derniers coups reçus (journal de combat) ; si le jeu le cache aux addons, rien n'est dit
local hits = {}
local cleu = CreateFrame("Frame")
-- (corrigé le 24/12) le journal de combat est interdit aux addons sur ce client : s'y brancher affichait
-- « ChillQuest a été bloqué ». On lit UNIT_COMBAT (les chiffres de dégâts du portrait) ; l'attaquant = la cible.
local function OnHit(unit, action, _, amount)
    if unit ~= "player" or not (Plain(action) and Plain(amount)) then return end
    if action ~= "WOUND" or type(amount) ~= "number" or amount <= 0 then return end
    local src = UnitExists and UnitExists("target") and UnitCanAttack and UnitCanAttack("player", "target") and UnitName("target")
    if not Plain(src) then src = nil end
    hits[#hits + 1] = { src = src or "?", spell = T("Coup", "Melee"), n = amount, t = GetTime() }
    if #hits > 5 then table.remove(hits, 1) end
end
cleu:SetScript("OnEvent", CQ.Auto(function(_, _, ...) safe("mort", OnHit, ...) end))
local function DeathOn()
    if not (DB and On_("death")) then cleu:UnregisterAllEvents() return end
    if cleu.RegisterUnitEvent then pcall(cleu.RegisterUnitEvent, cleu, "UNIT_COMBAT", "player")
    else pcall(cleu.RegisterEvent, cleu, "UNIT_COMBAT") end
end
CQ.DeathRecapOn = function() safe("mort", DeathOn) end
On("PLAYER_LOGIN", CQ.DeathRecapOn)
CQ.DeathHit = function(src, spell, n) hits[#hits + 1] = { src = src, spell = spell, n = n, t = GetTime() } end
On("PLAYER_DEAD", function()
    safe("mort", function()
        if not On_("death") or #hits == 0 then return end
        local recent = {}
        for _, h in ipairs(hits) do if GetTime() - h.t < 15 then recent[#recent + 1] = h end end
        if #recent == 0 then return end
        local parts = {}
        for i = #recent, 1, -1 do parts[#parts + 1] = string.format("%s %d", recent[i].spell, recent[i].n) end
        Print("|cffff7777" .. string.format(T("Tué par %s : %s", "Killed by %s: %s"), recent[#recent].src, table.concat(parts, ", ")) .. "|r")
        hits = {}
    end)
end)

------------------------------------------------------------------ l'infobulle de l'horloge
CQ.AssistTip = function(tip)
    if not DB then return end
    if On_("skills") then
        local late = {}
        for _, s in ipairs(WeaponSkills()) do if s.rank < s.max then late[#late + 1] = s end end
        if #late > 0 then
            tip:AddLine(" ")
            tip:AddLine(T("Compétences d'arme", "Weapon skills"), 1, 0.82, 0)
            for _, s in ipairs(late) do
                local r, g = 1, 1
                if s.max - s.rank >= 25 then r, g = 1, 0.5 end
                tip:AddDoubleLine(s.name, s.rank .. " / " .. s.max, 1, 1, 1, r, g, g == 1 and 1 or 0.3)
            end
        end
    end
    if On_("best") then
        local best = BestHere(3)
        if #best > 0 then
            tip:AddLine(" ")
            tip:AddLine(T("Ici, ce qui rapporte le plus", "Here, what pays best"), 1, 0.82, 0)
            for _, b in ipairs(best) do tip:AddDoubleLine(b[1], string.format(T("%d XP/min", "%d XP/min"), math.floor(b[2] + 0.5)), 1, 1, 1, 1, 1, 1) end
        end
    end
    if On_("profcd") and DB.profCD then
        local lines = {}
        for who, list in pairs(DB.profCD) do
            for _, e in ipairs(PROFCD) do
                local at = list[e.fr]
                if at then
                    local left = at - time()
                    lines[#lines + 1] = { who .. " - " .. T(e.fr, e.en), left <= 0 and T("prête", "ready")
                        or string.format(T("dans %d h %02d", "in %d h %02d"), math.floor(left / 3600), math.floor(left % 3600 / 60)) }
                end
            end
        end
        if #lines > 0 then
            table.sort(lines, function(a, b) return a[1] < b[1] end)
            tip:AddLine(" ")
            tip:AddLine(T("Recharges de métier", "Profession cooldowns"), 1, 0.82, 0)
            for _, l in ipairs(lines) do tip:AddDoubleLine(l[1], l[2], 1, 1, 1, 1, 1, 1) end
        end
    end
end

------------------------------------------------------------------ 12. « Bois d'abord ! » (demandé le 24/12)
-- hors combat, un monstre ciblé et moins de 40 % de mana : un bouton avec ta meilleure boisson (un clic la boit)
local drink = CreateFrame("Button", "ChillQuestDrinkFirst", UIParent, "SecureActionButtonTemplate")
drink:SetSize(190, 30)
drink:SetPoint("CENTER", 0, -140)
drink:SetFrameStrata("HIGH")
drink:RegisterForClicks("AnyUp", "AnyDown")
drink:SetAttribute("type", "item")
drink:Hide()
drink.bg = drink:CreateTexture(nil, "BACKGROUND")
drink.bg:SetAllPoints()
drink.bg:SetColorTexture(0.05, 0.2, 0.45, 0.9)
drink.icon = drink:CreateTexture(nil, "ARTWORK")
drink.icon:SetSize(26, 26)
drink.icon:SetPoint("LEFT", 2, 0)
drink.txt = drink:CreateFontString(nil, "OVERLAY")
drink.txt:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
drink.txt:SetPoint("LEFT", drink.icon, "RIGHT", 6, 0)
drink.txt:SetTextColor(0.6, 0.85, 1)
if CQ.StyleAction then CQ.StyleAction(drink, 0.06, 0.22, 0.48) end     -- allure commune (24/12)
if CQ.Pop then CQ.Pop(drink) end
if CQ.Movable then CQ.Movable(drink, "drinkFirst") end
local function ManaPct()
    if not (UnitPower and UnitPowerMax) then return nil end
    local pt = UnitPowerType and UnitPowerType("player")
    if pt ~= nil and pt ~= 0 then return nil end                        -- pas de mana (guerrier, voleur...)
    local ok1, cur = pcall(UnitPower, "player", 0)
    local ok2, max = pcall(UnitPowerMax, "player", 0)
    if not (ok1 and ok2 and Plain(cur) and Plain(max)) or not max or max <= 0 then return nil end
    return cur * 100 / max
end
local function DrinkCheck()
    if Busy() then return end
    local pct = ManaPct()
    local show = On_("drink") and pct and pct < 40 and UnitExists("target") and not UnitIsPlayer("target")
        and not UnitIsDeadOrGhost("target")
    if show then
        local okA, can = pcall(UnitCanAttack, "player", "target")
        show = okA and Plain(can) and can
    end
    local best = show and CQ.ConsScan and CQ.ConsScan()
    local d = best and best.drink
    if not d then drink:Hide() return end
    drink:SetAttribute("item", "item:" .. d.id)
    drink.icon:SetTexture(C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(d.id))
    drink.txt:SetText(string.format(T("Bois d'abord ! (%d %% de mana)", "Drink first! (%d%% mana)"), math.floor(pct)))
    drink:Show()
end
CQ.DrinkCheck = function() safe("boire", DrinkCheck) end
On("PLAYER_TARGET_CHANGED", CQ.DrinkCheck)
On("PLAYER_REGEN_DISABLED", function() drink:Hide() end)
On("PLAYER_REGEN_ENABLED", function() C_Timer.After(0.5, CQ.DrinkCheck) end)
On("UNIT_POWER_UPDATE", function(unit) if unit == "player" and drink:IsShown() then CQ.DrinkCheck() end end)

------------------------------------------------------------------ à sec de mana (27/12) : l'émote /pdm
-- En groupe, quand un sort échoue faute de mana : l'émote du jeu, au plus une fois toutes les 30 s. Le mana
-- lui-même est souvent caché aux addons en combat : on écoute le message d'erreur, qui, lui, se lit.
local lastOom, oomRefused = -30, false
On("UI_ERROR_MESSAGE", function(a, b)
    if oomRefused or not (DB and DB.assist.oom == true and IsInGroup and IsInGroup()) then return end
    local msg = b or a
    if not (Plain(msg) and msg == (ERR_OUT_OF_MANA or "Pas assez de mana")) then return end
    if GetTime() - lastOom < 30 then return end
    lastOom = GetTime()
    local ok, restricted
    if C_ChatInfo and type(C_ChatInfo.PerformEmote) == "function" then
        ok, restricted = pcall(C_ChatInfo.PerformEmote, "OOM", nil, true)
        if ok and restricted == true then ok = false end
    elseif type(DoEmote) == "function" then
        ok = pcall(DoEmote, "OOM")
    end
    if not ok then
        oomRefused = true
        if CQ.Toast then
            CQ.Toast(T("Le jeu refuse l'émote « à sec de mana » : arrêtée pour cette session.",
                "The game refuses the out of mana emote: stopped for this session."))
        end
    end
end)

------------------------------------------------------------------ petits conforts (27/12)
-- 1. jeter un objet rare : le mot demandé par le jeu s'écrit tout seul (le clic de confirmation reste à toi)
local function FillDelete()
    if not (On_("delword") and StaticPopup_Visible and DELETE_ITEM_CONFIRM_STRING) then return end
    for _, which in ipairs({ "DELETE_GOOD_ITEM", "DELETE_GOOD_QUEST_ITEM" }) do
        local name, dialog = StaticPopup_Visible(which)
        if name then
            dialog = dialog or _G[name]
            local box = (dialog and (dialog.editBox or dialog.EditBox)) or _G[name .. "EditBox"]
            if box then box:SetText(DELETE_ITEM_CONFIRM_STRING) end
        end
    end
end
On("DELETE_ITEM_CONFIRM", function() C_Timer.After(0, function() safe("jeter", FillDelete) end) end)

-- 2. cinématiques déjà vues : la première fois on regarde, ensuite elle est passée (mémoire pour le compte)
local function Seen(key)
    if not (On_("cine") and DB) then return false end
    DB.seenCine = DB.seenCine or {}
    local seen = DB.seenCine[key]
    DB.seenCine[key] = true
    return seen == true
end
On("CINEMATIC_START", function()
    safe("cinématique", function()
        local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
        local sub = GetSubZoneText and GetSubZoneText()
        if Seen("c:" .. tostring(map) .. ":" .. tostring(sub)) then
            C_Timer.After(0.2, function()
                if CinematicFrame_CancelCinematic then CinematicFrame_CancelCinematic()
                elseif StopCinematic then StopCinematic() end
            end)
        end
    end)
end)
On("PLAY_MOVIE", function(movie)
    safe("cinématique", function()
        if Seen("m:" .. tostring(movie)) then
            C_Timer.After(0.2, function() if MovieFrame and MovieFrame:IsShown() then MovieFrame:Hide() end end)
        end
    end)
end)

-- 3. invitations de guilde et chartes d'inconnus : refusées (éteint au départ)
local function Refuse() return DB and DB.assist.noguild == true end
On("GUILD_INVITE_REQUEST", function(who)
    safe("guilde", function()
        if not (Refuse() and DeclineGuild) then return end
        DeclineGuild()
        if StaticPopup_Hide then StaticPopup_Hide("GUILD_INVITE") end
        if GuildInviteFrame then GuildInviteFrame:Hide() end
        if Plain(who) and who then Print(string.format(T("Invitation de guilde refusée : %s.", "Guild invite declined: %s."), who)) end
    end)
end)
On("PETITION_SHOW", function()
    safe("guilde", function()
        if not (Refuse() and GetPetitionInfo and ClosePetition) then return end
        local mine = select(6, GetPetitionInfo())
        if Plain(mine) and mine == false then ClosePetition() end       -- jamais ta propre charte
    end)
end)

-- 4. résurrection ou invocation proposée : gros texte et son, rappelé une fois si la fenêtre est toujours là
local function Offer(msg, popups)
    if not On_("offer") then return end
    Shout(msg, 0.5, 1, 0.6, 6)
    C_Timer.After(25, function()
        if not StaticPopup_Visible then return end
        for _, which in ipairs(popups) do
            if StaticPopup_Visible(which) then Shout(msg, 0.5, 1, 0.6, 6) return end
        end
    end)
end
On("RESURRECT_REQUEST", function()
    safe("offre", Offer, T("Résurrection proposée : accepte-la !", "Resurrection offered: accept it!"),
        { "RESURRECT", "RESURRECT_NO_SICKNESS", "RESURRECT_NO_TIMER" })
end)
On("CONFIRM_SUMMON", function()
    safe("offre", Offer, T("On t'invoque : accepte !", "You are being summoned: accept!"), { "CONFIRM_SUMMON" })
end)

------------------------------------------------------------------ objets de quête qui scintillent (27/12)
-- un réglage caché du jeu ; l'ancienne valeur est gardée pour la remettre quand on éteint
local SPARKLE = "outlineModeShowLootEffectWhenDisabled"
CQ.QuestSparkle = function()
    safe("scintillement", function()
        if not (DB and C_CVar and C_CVar.GetCVar and C_CVar.SetCVar) then return end
        local now = C_CVar.GetCVar(SPARKLE)
        if now == nil then return end                       -- le jeu n'a pas ce réglage
        if DB.assist.sparkle == true then
            if now ~= "1" then DB.assist.sparkleBefore = now C_CVar.SetCVar(SPARKLE, "1") end
        elseif DB.assist.sparkleBefore then
            C_CVar.SetCVar(SPARKLE, DB.assist.sparkleBefore)
            DB.assist.sparkleBefore = nil
        end
    end)
end
On("PLAYER_ENTERING_WORLD", CQ.QuestSparkle)

------------------------------------------------------------------ icône qui clignote dans la barre des tâches (27/12)
-- le jeu ne clignote que si tu es sur une autre fenêtre
local function Flash()
    if On_("flash") and FlashClientIcon then FlashClientIcon() end
end
for _, e in ipairs({ "PARTY_INVITE_REQUEST", "CHAT_MSG_WHISPER", "CONFIRM_SUMMON", "RESURRECT_REQUEST", "READY_CHECK" }) do
    On(e, function() safe("clignote", Flash) end)
end
local flying
On("PLAYER_CONTROL_LOST", function()
    C_Timer.After(2, function() if UnitOnTaxi and UnitOnTaxi("player") then flying = true end end)
end)
On("PLAYER_CONTROL_GAINED", function()
    if flying then flying = nil safe("clignote", Flash) end      -- fin du vol
end)

------------------------------------------------------------------ images par seconde et latence (27/12, éteint au départ)
local perf, ticker
local function PerfTick()
    if not (perf and DB and DB.assist.perf == true) then return end
    local fps = GetFramerate and GetFramerate() or 0
    local ms = 0
    if GetNetStats then ms = select(4, GetNetStats()) or select(3, GetNetStats()) or 0 end
    perf:SetText(string.format("|cffcccccc%d %s · %d ms|r", math.floor(fps + 0.5), T("img/s", "fps"), ms))
end
CQ.PerfLine = function()
    safe("images par seconde", function()
        local on = DB and DB.assist.perf == true
        if on and CQ.clock and not perf then
            perf = CQ.clock:CreateFontString("ChillQuestPerf", "OVERLAY")
            perf:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
            perf:SetPoint("TOPRIGHT", CQ.clock, "TOPLEFT", -6, -4)      -- à côté : rien d'autre ne bouge
        end
        if perf then perf:SetShown(on) end
        if on and not ticker and C_Timer.NewTicker then ticker = C_Timer.NewTicker(2, PerfTick)
        elseif not on and ticker then ticker:Cancel() ticker = nil end
        PerfTick()
    end)
end
On("PLAYER_ENTERING_WORLD", CQ.PerfLine)

------------------------------------------------------------------ totems du chaman (27/12)
-- une petite rangée : l'icône de chaque totem posé et les secondes qui lui restent
local totems, totemTick
local function TotemLoop()
    if not totems then return end
    local any = false
    for slot = 1, 4 do
        local f = totems[slot]
        local ok, have, _, start, dur, icon = pcall(GetTotemInfo, slot)
        local left
        if ok and Plain(start) and Plain(dur) and start and dur and dur > 0 then left = start + dur - GetTime() end
        if On_("totems") and ok and Plain(have) and have and (not left or left > 0) then
            any = true
            f.icon:SetTexture(icon)
            f.text:SetText(left and (left >= 60 and string.format("%d m", math.ceil(left / 60)) or tostring(math.ceil(left))) or "")
            f.text:SetTextColor(1, (left and left < 10) and 0.4 or 1, (left and left < 10) and 0.3 or 1)
            f:Show()
        else
            f:Hide()
        end
    end
    totems:SetShown(any)
    if any and not totemTick and C_Timer.NewTicker then totemTick = C_Timer.NewTicker(1, TotemLoop)
    elseif not any and totemTick then totemTick:Cancel() totemTick = nil end
end
local function Totems()
    local _, class = UnitClass("player")
    if class ~= "SHAMAN" or not GetTotemInfo then return end
    if not totems then
        totems = CreateFrame("Frame", "ChillQuestTotems", UIParent)
        totems:SetSize(4 * 34, 30)
        totems:SetPoint("CENTER", 0, -200)
        for slot = 1, 4 do
            local f = CreateFrame("Frame", nil, totems)
            f:SetSize(30, 30)
            f:SetPoint("LEFT", (slot - 1) * 34, 0)
            f.icon = f:CreateTexture(nil, "ARTWORK")
            f.icon:SetAllPoints()
            f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            f.text = f:CreateFontString(nil, "OVERLAY")
            f.text:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
            f.text:SetPoint("BOTTOM", 0, -12)
            totems[slot] = f
        end
        if CQ.Movable then CQ.Movable(totems, "totems") end
    end
    TotemLoop()
end
CQ.UpdateTotems = function() safe("totems", Totems) end
On("PLAYER_TOTEM_UPDATE", CQ.UpdateTotems)
On("PLAYER_ENTERING_WORLD", CQ.UpdateTotems)

------------------------------------------------------------------ combat discret (27/12)
-- En combat, l'horloge, le suivi des quêtes et « Prochaine quête » deviennent presque transparents.
local FADED = { "ChillQuestClock", "ChillQuestTracker", "ChillQuestNext" }
local before = {}
local function Fade(on)
    CQ.combatFaded = on and true or nil
    for _, name in ipairs(FADED) do
        local f = _G[name]
        if f and f.SetAlpha then
            if on and before[name] == nil then
                before[name] = f:GetAlpha() or 1
                f:SetAlpha(0.3)
            elseif not on and before[name] then
                f:SetAlpha(before[name])
                before[name] = nil
            end
        end
    end
end
CQ.CombatFade = function(on) safe("combat discret", Fade, on and On_("fight")) end
On("PLAYER_REGEN_DISABLED", function() CQ.CombatFade(true) end)
On("PLAYER_REGEN_ENABLED", function() CQ.CombatFade(false) end)

------------------------------------------------------------------ 13. résumé du donjon en y entrant
local lastDungeon
local function DungeonSummary()
    if not (DB and On_("dungeon") and IsInInstance) then return end
    local inInst, kind = IsInInstance()
    if not inInst or kind ~= "party" then lastDungeon = nil return end
    local name = GetInstanceInfo and GetInstanceInfo()
    if not (Plain(name) and name) or name == lastDungeon then return end
    lastDungeon = name
    if not (CQ.DungeonList and CQ.DungeonQuestsOf) then return end
    local d
    for _, e in ipairs(CQ.DungeonList() or {}) do if e.name == name then d = e break end end
    if not d then return end
    local log, todo = {}, 0
    for _, q in ipairs(CQ.DungeonQuestsOf(d)) do
        if q.state == "log" then log[#log + 1] = q.name elseif q.state == "todo" then todo = todo + 1 end
    end
    local msg = "|cffffd100" .. name .. "|r : "
    if #log > 0 then
        msg = msg .. string.format(T("%d quête(s) à faire ici : %s.", "%d quest(s) to do here: %s."), #log, table.concat(log, ", "))
    else
        msg = msg .. T("aucune quête de ton journal ici.", "none of your quests here.")
    end
    if todo > 0 then
        msg = msg .. " " .. string.format(T("%d autre(s) que tu aurais pu prendre (liste des quêtes du donjon, page Quêtes des options).",
            "%d other(s) you could have taken (dungeon quest list, Quests page of the options)."), todo)
    end
    Print(msg)
end
CQ.DungeonSummary = function() safe("donjon", DungeonSummary) end
On("PLAYER_ENTERING_WORLD", function() C_Timer.After(4, CQ.DungeonSummary) end)

------------------------------------------------------------------ 14. rappel de pause (éteint au départ)
local playFrom = GetTime()
local breaks = 0
local function BreakTick()
    if not (DB and DB.assist.pause == true) then return end
    local h = (GetTime() - playFrom) / 3600
    if h >= 2 * (breaks + 1) then
        breaks = breaks + 1
        local n = 2 * breaks
        Shout(string.format(T("%d h de jeu : une petite pause ?", "%d h of play: a little break?"), n), 0.5, 1, 0.6, 4)
        Print(string.format(T("%d h de jeu : une petite pause ? (bois un verre d'eau, toi aussi)", "%d h of play: a little break? (have a glass of water, you too)"), n))
    end
end
CQ.BreakTick = function() safe("pause", BreakTick) end
CQ.BreakReset = function() playFrom, breaks = GetTime(), 0 end
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(60, CQ.BreakTick) end

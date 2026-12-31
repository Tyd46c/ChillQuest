-- ChillQuest - la session : bilan (XP, quêtes rendues, argent, zones, meilleur objet), horloge et temps
-- de jeu, boîte à idées, boutons sous l'horloge (Idée, /reload, Copier, Tchat).
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, SetL, Print, safe, FmtDur, On = CQ.T, CQ.SetL, CQ.Print, CQ.safe, CQ.FmtDur, CQ.On
local Tip, TipHide, SavePos, ApplyPos, MakeButton = CQ.Tip, CQ.TipHide, CQ.SavePos, CQ.ApplyPos, CQ.MakeButton
local DB
CQ.UseDB(function(db) DB = db end)

------------------------------------------------------------------ bilan de session
local S = {
    start = time(), xp = 0, questXP = 0, levels = 0, quests = 0,
    zones = {}, zoneList = {}, best = nil, bestQ = -1, startMoney = 0,
    lastXP = 0, lastMax = 1,
    skills = {},             -- métiers montés pendant la session : { { n = nom, from = avant, to = après } }
}

-- idée du 23/12 : les points de métier gagnés dans le bilan (« Herboristerie 150 → 162 »)
local skillPattern
local function OnSkill(msg)
    if type(msg) ~= "string" or not CQ.Plain(msg) then return end
    if not skillPattern then
        local f = type(SKILL_RANK_UP) == "string" and SKILL_RANK_UP or "Your skill in %s has increased to %d."
        f = f:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%d%%%$s", "(.+)"):gsub("%%%d%%%$d", "(%%d+)")
        f = f:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
        skillPattern = "^" .. f .. "$"
    end
    local name, rank = msg:match(skillPattern)
    rank = tonumber(rank)
    if not (name and rank) then return end
    for _, e in ipairs(S.skills) do
        if e.n == name then e.to = rank return end
    end
    S.skills[#S.skills + 1] = { n = name, from = rank - 1, to = rank }
end
CQ.SessionSkill = OnSkill

-- idée du 23/12 (Accountant) : d'où vient l'or et où il part. Chaque changement d'argent est rangé selon
-- ce qui est ouvert à ce moment-là (marchand, maître, courrier, hôtel des ventes, butin, quête...).
S.gold = {}                                      -- [catégorie] = cuivre gagné (+) ou dépensé (-)
local context, repairing, lastMoney = nil, false, nil
local GOLD_NAMES = {
    quest = { "quêtes", "quests" }, loot = { "butin", "loot" }, sell = { "ventes", "sales" }, buy = { "achats", "purchases" },
    repair = { "réparations", "repairs" }, train = { "formations", "training" }, mail = { "courrier", "mail" },
    ah = { "hôtel des ventes", "auction house" }, taxi = { "vols", "flights" }, other = { "autre", "other" },
}
local GOLD_ORDER = { "quest", "loot", "sell", "ah", "mail", "buy", "repair", "train", "taxi", "other" }
local function OnMoney()
    local now = GetMoney()
    if lastMoney == nil then lastMoney = now return end
    local d = now - lastMoney
    lastMoney = now
    if d == 0 then return end
    local cat = context or "other"
    if cat == "merchant" then cat = repairing and d < 0 and "repair" or (d > 0 and "sell" or "buy") end
    repairing = false
    S.gold[cat] = (S.gold[cat] or 0) + d
end
CQ.SessionMoney = OnMoney
local function Ctx(open, close, name)
    On(open, function() context = name end)
    if close then On(close, function() if context == name then context = nil end end) end
end
Ctx("MERCHANT_SHOW", "MERCHANT_CLOSED", "merchant")
Ctx("TRAINER_SHOW", "TRAINER_CLOSED", "train")
Ctx("MAIL_SHOW", "MAIL_CLOSED", "mail")
Ctx("AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "ah")
Ctx("TAXIMAP_OPENED", "TAXIMAP_CLOSED", "taxi")
Ctx("LOOT_OPENED", "LOOT_CLOSED", "loot")
Ctx("QUEST_COMPLETE", "QUEST_FINISHED", "quest")
On("CHAT_MSG_MONEY", function() if not context then context = "loot" C_Timer.After(0.5, function() if context == "loot" then context = nil end end) end end)
if hooksecurefunc and type(RepairAllItems) == "function" then hooksecurefunc("RepairAllItems", function() repairing = true end) end
On("PLAYER_MONEY", function() if DB then safe("argent", OnMoney) end end)

local function GoldLine(gold)
    if type(gold) ~= "table" then return nil end
    local parts = {}
    for _, k in ipairs(GOLD_ORDER) do
        local v = gold[k]
        if v and v ~= 0 then parts[#parts + 1] = T(GOLD_NAMES[k][1], GOLD_NAMES[k][2]) .. " " .. (v < 0 and "-" or "+") .. CQ.Money(math.abs(v)) end
    end
    if #parts == 0 then return nil end
    return T("  dont : ", "  of which: ") .. table.concat(parts, ", ")
end

local function NoteZone()
    local z = GetRealZoneText and GetRealZoneText() or ""
    if z ~= "" and not S.zones[z] then
        S.zones[z] = true
        S.zoneList[#S.zoneList + 1] = z
    end
end

-- gain ou perte d'argent de la session, avec son signe
local function Money(c)
    return (c < 0 and "-" or "+") .. CQ.Money(math.abs(c))
end

local function SummaryLines(s, dur, money)
    local lines = {}
    lines[#lines + 1] = T("Durée : ", "Duration: ") .. FmtDur(dur)
    local perH = dur > 60 and math.floor(s.xp / (dur / 3600)) or 0
    lines[#lines + 1] = string.format(T("XP gagnée : %d (dont quêtes : %d)%s", "XP gained: %d (from quests: %d)%s"),
        s.xp, s.questXP, perH > 0 and string.format(" ~ %d/h", perH) or "")
    lines[#lines + 1] = T("Niveaux gagnés : ", "Levels gained: ") .. s.levels
    lines[#lines + 1] = T("Quêtes rendues : ", "Quests turned in: ") .. s.quests
    lines[#lines + 1] = T("Argent : ", "Money: ") .. Money(money or 0)
    local g = GoldLine(s.gold)
    if g then lines[#lines + 1] = g end
    if s.zoneList and #s.zoneList > 0 then
        lines[#lines + 1] = T("Zones visitées : ", "Zones visited: ") .. table.concat(s.zoneList, ", ")
    end
    if type(s.skills) == "table" and #s.skills > 0 then
        local parts = {}
        for _, e in ipairs(s.skills) do parts[#parts + 1] = string.format("%s %d > %d", e.n, e.from, e.to) end
        lines[#lines + 1] = T("Métiers : ", "Professions: ") .. table.concat(parts, ", ")
    end
    if s.best then lines[#lines + 1] = T("Meilleur objet : ", "Best item: ") .. s.best end
    return lines
end

-- last = true : la session précédente (enregistrée à la déconnexion)
local function PrintSummary(last)
    if last then
        local l = DB.last
        if not l then Print(T("Pas encore de session précédente enregistrée.", "No previous session saved yet.")) return end
        Print(string.format(T("Dernière session (%s) :", "Last session (%s):"), date(T("%d/%m %H:%M", "%b %d %H:%M"), l.t)))
        for _, ln in ipairs(SummaryLines(l, l.dur, l.money)) do Print("  " .. ln) end
        return
    end
    Print(T("Bilan de la session en cours :", "Current session summary:"))
    local dur = time() - S.start
    for _, ln in ipairs(SummaryLines(S, dur, GetMoney() - S.startMoney)) do Print("  " .. ln) end
end

-- butin : les messages du jeu (dans sa langue) servent de modèles pour reconnaître nos objets
local lootPatterns = {}
local function BuildLootPatterns()
    for _, g in ipairs({ LOOT_ITEM_SELF, LOOT_ITEM_PUSHED_SELF, LOOT_ITEM_SELF_MULTIPLE, LOOT_ITEM_PUSHED_SELF_MULTIPLE }) do
        if g then
            local p = g:gsub("([%^%$%(%)%.%[%]%*%+%-%?%%])", "%%%1")
            p = p:gsub("%%%%s", "(.+)"):gsub("%%%%d", "%%d+")
            lootPatterns[#lootPatterns + 1] = "^" .. p .. "$"
        end
    end
end

local function OnLoot(msg)
    for _, p in ipairs(lootPatterns) do
        local link = msg:match(p)
        if link then
            link = link:match("(|c.-|h|r)") or link
            -- Forever n'a plus GetItemInfo en fonction globale (seulement C_Item.GetItemInfo)
            local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
            local q = 0
            if info then
                local ok, _, _, quality = pcall(info, link)
                q = (ok and tonumber(quality)) or 0
            end
            if q > S.bestQ then S.bestQ, S.best = q, link end
            return
        end
    end
end

------------------------------------------------------------------ temps de jeu + horloge
local played = { total = nil, level = nil, at = nil }

-- demande le temps de jeu au serveur sans l'afficher dans le tchat
local function RequestPlayed()
    if not RequestTimePlayed then return end
    local frames = {}
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local f = _G["ChatFrame" .. i]
        if f and f.IsEventRegistered and f:IsEventRegistered("TIME_PLAYED_MSG") then
            f:UnregisterEvent("TIME_PLAYED_MSG")
            frames[#frames + 1] = f
        end
    end
    RequestTimePlayed()
    C_Timer.After(3, function()
        for _, f in ipairs(frames) do f:RegisterEvent("TIME_PLAYED_MSG") end
    end)
end

local function PlayedNow()
    if not played.total then return nil, nil end
    local e = GetTime() - played.at
    return played.total + e, played.level + e
end

local clock = CreateFrame("Frame", "ChillQuestClock", UIParent)
clock:SetSize(230, 78)
clock:SetFrameStrata("MEDIUM")
clock:SetClampedToScreen(true)
clock:SetMovable(true)
clock:EnableMouse(true)
clock:RegisterForDrag("LeftButton")
clock.bg = clock:CreateTexture(nil, "BACKGROUND")
clock.bg:SetAllPoints()
clock.bg:SetColorTexture(0, 0, 0, 0.35)
if CQ.Dress then CQ.Dress(clock.bg, 0.95) end      -- allure commune (24/12)
clock.time = clock:CreateFontString(nil, "OVERLAY")
clock.time:SetFont(STANDARD_TEXT_FONT, 32, "OUTLINE")
clock.time:SetPoint("TOP", 8, -6)          -- un peu à droite : deux icônes à gauche (31/12)
clock.sub = clock:CreateFontString(nil, "OVERLAY")
clock.sub:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
clock.sub:SetPoint("BOTTOM", 0, 6)
clock.sub:SetTextColor(0.85, 0.85, 0.85)
clock.rest = clock:CreateFontString(nil, "OVERLAY")     -- XP de repos, entre l'heure et la ligne Session
clock.rest:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
clock.rest:SetPoint("BOTTOM", 0, 21)
clock.xph = clock:CreateFontString(nil, "OVERLAY")      -- XP par heure : une ligne de plus quand il y en a
clock.xph:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
clock.xph:SetPoint("BOTTOM", 0, 35)
clock.gold = clock:CreateFontString(nil, "OVERLAY")     -- or gagné par heure (20/12)
clock.gold:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
clock.gold:SetPoint("BOTTOM", 0, 49)
clock.hearth = clock:CreateFontString(nil, "OVERLAY")   -- pierre de foyer : où elle ramène, et quand elle sera prête
clock.hearth:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
clock.hearth:SetPoint("BOTTOM", 0, 49)

clock.gather = clock:CreateFontString(nil, "OVERLAY")   -- compteur de récolte (GatherRate.lua), dans l'horloge
clock.gather:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")

-- allure (30/12, « faire plus propre ») : un seul bloc opaque (heure, lignes et boutons), lignes centrées
-- sans icônes, barre d'XP sous l'heure, un trait avant « Session » et un avant les boutons
do
    local function Rule(y)
        local t = clock:CreateTexture(nil, "ARTWORK")
        t:SetColorTexture(1, 1, 1, 0.12)
        t:SetHeight(1)
        t:SetPoint("BOTTOMLEFT", 10, y)
        t:SetPoint("BOTTOMRIGHT", -10, y)
        return t
    end
    clock.subRule = Rule(23)
    clock.footRule = Rule(0)
    clock.xpBar = CreateFrame("StatusBar", nil, clock)
    clock.xpBar:SetPoint("TOPLEFT", 10, -41)
    clock.xpBar:SetPoint("TOPRIGHT", -10, -41)
    clock.xpBar:SetHeight(3)
    clock.xpBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    clock.xpBar:SetStatusBarColor(0.58, 0.25, 0.85)
    clock.xpBar:SetMinMaxValues(0, 1)
    local back = clock.xpBar:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(1, 1, 1, 0.08)
end
-- le fond descend sous l'horloge pour entourer les rangées de boutons (0, 1 ou 2)
CQ.ClockFoot = function(rows)
    local h = rows > 0 and (rows * 22 + 6) or 0
    clock.bg:ClearAllPoints()
    clock.bg:SetPoint("TOPLEFT", clock, "TOPLEFT")
    clock.bg:SetPoint("BOTTOMRIGHT", clock, "BOTTOMRIGHT", 0, -h)
    clock.footRule:SetShown(rows > 0)
end

-- pierre de foyer (ajoutée le 20/12) : l'endroit lié et le temps de recharge ; nil sans pierre dans les sacs
local HEARTHSTONE = 6948
local function Hearth()
    local count = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(HEARTHSTONE)) or (GetItemCount and GetItemCount(HEARTHSTONE)) or 0
    if (tonumber(count) or 0) <= 0 then return nil end
    local okB, where = pcall(GetBindLocation or function() end)
    where = (okB and type(where) == "string" and where ~= "") and where or "?"
    local left = 0
    local cd = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if cd then
        local okC, start, dur = pcall(cd, HEARTHSTONE)
        if okC and tonumber(start) and tonumber(dur) and start > 0 and dur > 1.5 then
            left = math.max(0, start + dur - GetTime())
        end
    end
    return where, left
end
CQ.Hearth = Hearth
-- XP de repos : nombre, part d'un niveau (en %), au repos (auberge, ville) ? nil au niveau max ou sans API
local function Rested()
    if not GetXPExhaustion then return nil end
    local cap = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
    if (UnitLevel("player") or 1) >= cap then return nil end
    local max = UnitXPMax("player") or 0
    if max <= 0 then return nil end
    local ok, r = pcall(GetXPExhaustion)
    r = (ok and tonumber(r)) or 0
    local resting = IsResting and IsResting() and true or false
    return r, math.floor(r * 100 / max + 0.5), resting
end

-- rythme d'XP de la session : XP par heure et secondes avant le prochain niveau (nil : trop tôt pour le dire,
-- moins de 5 minutes ou rien gagné encore, ou niveau maximum)
local function XpRate()
    local dur = time() - S.start
    if dur < 300 or S.xp <= 0 then return nil end
    local cap = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
    if (UnitLevel("player") or 1) >= cap then return nil end
    local perH = S.xp * 3600 / dur
    local left = math.max(0, (UnitXPMax("player") or 0) - (UnitXP("player") or 0))
    return perH, left * 3600 / perH
end
CQ.XpRate = XpRate

-- 12345 -> « 12,3k » (« 12.3k » en anglais)
local function Short(n)
    if n < 1000 then return tostring(math.floor(n)) end
    local s = string.format("%.1fk", n / 1000)
    return T((s:gsub("%.", ",")), s)
end

-- « 1 h 05 » / « 42 min » : assez précis, et le texte ne change qu'une fois par minute
local function Eta(sec)
    local m = math.max(1, math.floor(sec / 60 + 0.5))
    if m < 60 then return m .. " min" end
    if m >= 6000 then return "99 h+" end
    return string.format("%d h %02d", math.floor(m / 60), m % 60)
end

local function RestText()
    if not DB.clock.rested then return "" end
    local r, pct, resting = Rested()
    if not r then return "" end
    local color = pct > 0 and "|cff66ccff" or "|cff999999"
    return color .. string.format(T("XP de repos : %d %%", "Rested XP: %d%%"), pct) .. "|r"
        .. (resting and ("  |cff55ff55" .. T("zZ au repos", "zZ resting") .. "|r") or "")
end

-- ligne du rythme d'XP, au-dessus de l'XP de repos ("" : rien à montrer, l'horloge garde sa taille)
local function XphText()
    if not DB.clock.xph then return "" end
    local perH, eta = XpRate()
    if not perH then return "" end
    return "|cffffd100" .. string.format(T("%s XP/h · niveau dans %s", "%s XP/h · level in %s"),
        Short(perH), Eta(eta)) .. "|r"
end

-- or gagné par heure depuis le début de la session (butin vendu, quêtes... moins les dépenses), arrondi à
-- la pièce d'argent pour que le texte ne bouge pas à chaque seconde ; rien les 5 premières minutes
local function GoldText()
    if DB.clock.gph == false then return "" end
    local dur = time() - S.start
    if dur < 300 then return "" end
    local gain = (GetMoney() or 0) - S.startMoney
    local perH = math.floor(math.abs(gain) * 3600 / dur / 100) * 100
    if perH == 0 then return "" end
    return string.format(T("|cffe6cc80Or :|r %s%s|cffe6cc80 / h|r", "|cffe6cc80Gold:|r %s%s|cffe6cc80 / h|r"),
        gain < 0 and "|cffff6666-|r" or "+", CQ.Money(perH))
end
CQ.GoldText = function() return DB and GoldText() or "" end

local function HearthText()
    if not DB.clock.hearth then return "" end
    local where, left = Hearth()
    if not where then return "" end
    return "|cffd9b38c" .. string.format(T("Foyer : %s", "Hearth: %s"), where) .. "|r  "
        .. (left > 0 and ("|cff999999" .. Eta(left) .. "|r") or ("|cff55ff55" .. T("prête", "ready") .. "|r"))
end

clock:SetScript("OnDragStart", function(self)
    if not DB.clock.locked and not (InCombatLockdown and InCombatLockdown()) then self:StartMoving() end
end)
-- combat commencé pendant le glisser : l'horloge (qui porte le bouton des portails) est protégée, on la
-- lâche à la sortie du combat (en combat on ne la touche pas du tout : plus sûr que IsProtected)
local function Fight() return InCombatLockdown and InCombatLockdown() end
local clockPending = false
local function DropClock(self)
    if Fight() then clockPending = true return end
    clockPending = false
    self:StopMovingOrSizing()
    if CQ.Snap then pcall(CQ.Snap, self) end
    SavePos(self, DB.clock)
end
clock:SetScript("OnDragStop", DropClock)
if CQ.Grip then CQ.Grip(clock) end
CQ.On("PLAYER_REGEN_ENABLED", function() if clockPending then DropClock(clock) end end)
clock:SetScript("OnMouseUp", function(_, btn)
    if btn == "RightButton" then
        DB.clock.h24 = not DB.clock.h24
    end
end)
clock:SetScript("OnEnter", function(self)
    Tip(self, T("ChillQuest - Horloge", "ChillQuest - Clock"))
    local sh, sm = GetGameTime()
    GameTooltip:AddDoubleLine(T("Heure du royaume", "Realm time"), string.format("%02d:%02d", sh, sm), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("Session", FmtDur(time() - S.start), 1, 1, 1, 1, 1, 1)
    local t, l = PlayedNow()
    if t then
        GameTooltip:AddDoubleLine(T("Temps de jeu total", "Total time played"), FmtDur(t), 1, 1, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine(T("Temps de jeu ce niveau", "Time played this level"), FmtDur(l), 1, 1, 1, 1, 1, 1)
    end
    local r, pct, resting = Rested()
    if r then
        GameTooltip:AddDoubleLine(T("XP de repos", "Rested XP"),
            string.format(T("%d (%d %% d'un niveau)", "%d (%d%% of a level)"), r, pct), 1, 1, 1, 1, 1, 1)
        GameTooltip:AddLine(resting
            and T("Au repos : l'XP de repos monte (jusqu'à un niveau et demi).", "Resting: rested XP is building up (up to one and a half levels).")
            or T("Déconnecte-toi dans une auberge ou une capitale pour en gagner.", "Log out in an inn or a capital city to earn some."),
            0.6, 0.6, 0.6)
    end
    local perH, eta = XpRate()
    if perH then
        GameTooltip:AddDoubleLine(T("XP par heure (session)", "XP per hour (session)"),
            tostring(math.floor(perH)), 1, 1, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine(T("Prochain niveau, à ce rythme", "Next level, at this pace"), Eta(eta), 1, 1, 1, 1, 1, 1)
    end
    local where, left = Hearth()
    if where then
        GameTooltip:AddDoubleLine(T("Pierre de foyer", "Hearthstone"), where, 1, 1, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine(T("Prête dans", "Ready in"), left > 0 and Eta(left) or T("prête", "ready"), 1, 1, 1, 1, 1, 1)
    end
    if CQ.InstanceTip then safe("donjons", CQ.InstanceTip, GameTooltip) end        -- Instances.lua
    if CQ.RaidTip then safe("raids", CQ.RaidTip, GameTooltip) end                  -- Extras.lua
    if CQ.StatsTip then safe("caractéristiques", CQ.StatsTip, GameTooltip) end      -- Stats.lua
    if CQ.AssistTip then safe("aides", CQ.AssistTip, GameTooltip) end              -- Assist.lua
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(T("Clic droit : 12h / 24h", "Right-click: 12h / 24h"), 0.6, 0.6, 0.6)
    GameTooltip:AddLine(T("Glisser : déplacer", "Drag: move"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
clock:SetScript("OnLeave", TipHide)

-- l'horloge se remet à jour une fois par seconde (seulement quand elle est affichée : le jeu n'appelle pas
-- OnUpdate d'un cadre caché), et ne réécrit ses textes que quand ils changent (une fois par minute)
local acc = 1
local shownTime, shownSub, shownRest, shownXph, shownHearth, shownGold
-- discrète tant que la souris n'est pas dessus (30/12), réglable : Options > Horloge
local hoverAcc, shownAlpha = 0, nil
-- le curseur vertical, sur le bord droit, seulement au survol : en haut bien visible, en bas presque effacée.
-- (les valeurs d'un curseur vertical montent vers le bas : on le lit à l'envers)
-- curseur de visibilité (31/12, un seul modèle pour les trois blocs) : posé contre le bord droit, à l'extérieur,
-- sur toute la hauteur ; en haut = 100 %. On le tire, ou on tourne la molette dessus pour aller de 1 en 1.
local function Fader(f, get, set)
    local bar = CreateFrame("Slider", nil, f)
    bar:SetOrientation("VERTICAL")
    bar:SetPoint("TOPLEFT", f.bg, "TOPRIGHT", 0, -1)
    bar:SetPoint("BOTTOMLEFT", f.bg, "BOTTOMRIGHT", 0, 1)
    bar:SetWidth(14)
    bar:SetFrameStrata("HIGH")
    bar:SetMinMaxValues(20, 100)          -- le jeu met le minimum en haut : la valeur est retournée (120 - v)
    bar:SetValueStep(1)
    if bar.SetObeyStepOnDrag then bar:SetObeyStepOnDrag(true) end
    bar:EnableMouse(true)
    local back = bar:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0.05, 0.05, 0.08, 0.85)
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(1, 0.82, 0, 1)
    thumb:SetSize(12, 5)
    bar:SetThumbTexture(thumb)
    local value = bar:CreateFontString(nil, "OVERLAY")
    value:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    value:SetPoint("LEFT", bar, "RIGHT", 3, 0)
    bar.value = value
    bar:Hide()
    local function Hint(self)
        Tip(self, string.format(T("Visibilité sans la souris : %d %%", "Visibility without the mouse: %d%%"), get()))
        GameTooltip:AddLine(T("Molette : de 1 en 1", "Mouse wheel: one at a time"), 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end
    local function Set(v)
        set(v)
        value:SetText(v .. " %")
        if bar:IsMouseOver() then Hint(bar) end
    end
    bar:SetScript("OnValueChanged", function(_, v, byUser)
        if not DB then return end
        if byUser then Set(math.floor(120 - v + 0.5)) else value:SetText(get() .. " %") end
    end)
    bar:EnableMouseWheel(true)
    bar:SetScript("OnMouseWheel", function(self, delta)
        if not DB then return end
        local v = math.max(20, math.min(100, get() + (delta > 0 and 1 or -1)))
        Set(v)
        self:SetValue(120 - v)
    end)
    bar:SetScript("OnEnter", function(self) safe("horloge", Hint, self) end)
    bar:SetScript("OnLeave", TipHide)
    return bar
end
local slider = Fader(clock, function() return math.max(20, DB.clock.idle or 50) end,
    function(v) DB.clock.idle = v shownAlpha = nil end)
clock.slider = slider
local function Veil(self)
    if not DB then return end
    local over = self.bg.IsMouseOver and self.bg:IsMouseOver()
    local onSlider = slider:IsShown() and ((slider.IsMouseOver and slider:IsMouseOver())
        or (slider.IsDraggingThumb and slider:IsDraggingThumb()))
    local show = (over or onSlider) and true or false
    if show ~= slider:IsShown() then
        if show then slider:SetValue(120 - math.max(20, DB.clock.idle or 50)) end
        slider:SetShown(show)
    end
    local a = 1
    if onSlider or not over then          -- sur le curseur : on montre le résultat du réglage
        a = math.max(20, DB.clock.idle or 50) / 100
        if CQ.combatFaded then a = math.min(a, 0.3) end
    end
    if a ~= shownAlpha then
        shownAlpha = a
        self:SetAlpha(a)
    end
    if self.sizer then self.sizer:SetShown((over or self.sizer.from) and true or false) end
    for _, p in ipairs(CQ.clockParts or {}) do
        local bar = p.slider
        local onBar = bar:IsShown() and ((bar.IsMouseOver and bar:IsMouseOver())
            or (bar.IsDraggingThumb and bar:IsDraggingThumb()))
        local on = ((p.IsMouseOver and p:IsMouseOver()) or onBar or p.sizer.from) and true or false
        if on ~= bar:IsShown() then
            if on then bar:SetValue(120 - p.idle()) end
            bar:SetShown(on)
        end
        local v = 1
        if onBar or not on then
            v = p.idle() / 100
            if CQ.combatFaded then v = math.min(v, 0.3) end
        end
        p:SetAlpha(v)
        p.sizer:SetShown(on)
    end
end
CQ.ClockRelayout = function() shownRest, acc = nil, 1 end
CQ.ClockVeil = function() shownAlpha = nil Veil(clock) end
clock:SetScript("OnUpdate", function(self, el)
    hoverAcc = hoverAcc + el
    if hoverAcc >= 0.1 then
        hoverAcc = 0
        Veil(self)
    end
    acc = acc + el
    if acc < 1 or not DB then return end
    acc = 0
    local hm = DB.clock.h24 and date("%H:%M") or (date("%I:%M %p"):gsub("^0", ""))
    if hm ~= shownTime then
        shownTime = hm
        -- « 10:38 PM » est bien plus large : plus petit, pour ne toucher aucune icône
        self.time:SetFont(STANDARD_TEXT_FONT, DB.clock.h24 and 32 or 24, "OUTLINE")
        self.time:SetText(hm)
    end
    local t = PlayedNow()
    local sub = "Session " .. FmtDur(time() - S.start) .. (t and ("   |   Total " .. FmtDur(t)) or "")
    if sub ~= shownSub then
        shownSub = sub
        self.sub:SetText(sub)
    end
    local rest, xph, hearth = RestText(), XphText(), HearthText()
    local gold = GoldText()
    local max = UnitXPMax("player") or 0
    local cap = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
    local xp = (max > 0 and (UnitLevel("player") or 1) < cap) and (UnitXP("player") or 0) / max
    if xp then self.xpBar:SetValue(xp) end
    self.xpBar:SetShown(xp and true or false)
    local gather = CQ.GatherLine and CQ.GatherLine() or ""
    if rest ~= shownRest or xph ~= shownXph or hearth ~= shownHearth or gold ~= shownGold or gather ~= self.cqGather then
        self.cqGather = gather
        shownRest, shownXph, shownHearth, shownGold = rest, xph, hearth, gold
        -- les lignes présentes s'empilent au-dessus de « Session » ; l'horloge grandit d'une ligne par ligne
        -- en plus de la première
        local y, n = 27, 0
        for _, l in ipairs({ { self.rest, rest }, { self.xph, xph }, { self.gold, gold }, { self.hearth, hearth },
            { self.gather, gather } }) do
            l[1]:SetText(l[2])
            if l[2] ~= "" then
                l[1]:ClearAllPoints()
                l[1]:SetPoint("BOTTOM", 0, y)
                y, n = y + 16, n + 1
            end
        end
        -- le bouton des portails est accroché à l'horloge : en combat elle devient protégée et ne peut
        -- plus changer de taille ; on réessaie à la seconde suivante
        if InCombatLockdown and InCombatLockdown() then
            shownRest = nil
        else
            if self.infoPart then              -- les lignes sont à part : l'horloge ne garde que l'heure
                self:SetHeight(50)
                self.infoPart:SetHeight(32 + 16 * n)       -- un peu d'air au-dessus de la première ligne
            else
                self:SetHeight(72 + 16 * n)
            end
        end
    end
end)

local function ApplyClock()
    ApplyPos(clock, DB.clock)
    clock:SetScale(DB.clock.scale or 1)
    clock:SetShown(DB.clock.shown)
end

------------------------------------------------------------------ boîte à idées
-- Tes idées / suggestions sont gardées dans la sauvegarde de l'addon (DB.ideas). Elles sont écrites
-- sur le disque au /reload ou à la déconnexion : on peut ensuite les relire dans
-- WTF\Account\<compte>\SavedVariables\ChillQuest.lua
local ideaFrame = CreateFrame("Frame", "ChillQuestIdea", UIParent)
ideaFrame:SetSize(440, 120)
ideaFrame:SetPoint("CENTER", 0, 120)
ideaFrame:SetFrameStrata("FULLSCREEN_DIALOG")
ideaFrame:EnableMouse(true)
CQ.Movable(ideaFrame, "idea")
ideaFrame.bg = ideaFrame:CreateTexture(nil, "BACKGROUND")
ideaFrame.bg:SetAllPoints()
ideaFrame.bg:SetColorTexture(0, 0, 0, 0.9)
ideaFrame.title = ideaFrame:CreateFontString(nil, "OVERLAY")
ideaFrame.title:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
ideaFrame.title:SetPoint("TOP", 0, -8)
ideaFrame.title:SetTextColor(1, 0.82, 0)
SetL(ideaFrame.title, "Une suggestion ou une nouvelle idée pour ChillQuest ?", "A suggestion or a new idea for ChillQuest?")
CQ.Skin(ideaFrame)
table.insert(UISpecialFrames, "ChillQuestIdea")          -- Échap ferme la fenêtre
ideaFrame.editBg = ideaFrame:CreateTexture(nil, "ARTWORK")
ideaFrame.editBg:SetPoint("TOPLEFT", 12, -30)
ideaFrame.editBg:SetPoint("TOPRIGHT", -12, -30)
ideaFrame.editBg:SetHeight(26)
ideaFrame.editBg:SetColorTexture(0.15, 0.15, 0.18, 1)
ideaFrame.edit = CreateFrame("EditBox", nil, ideaFrame)
ideaFrame.edit:SetAutoFocus(true)
ideaFrame.edit:SetMaxLetters(400)
ideaFrame.edit:SetFont(STANDARD_TEXT_FONT, 13, "")
ideaFrame.edit:SetPoint("TOPLEFT", 18, -33)
ideaFrame.edit:SetPoint("TOPRIGHT", -18, -33)
ideaFrame.edit:SetHeight(20)
ideaFrame.edit:SetTextColor(1, 1, 1)
ideaFrame:Hide()

local function AddIdea(text)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return false end
    DB.ideas = DB.ideas or {}
    local z = GetRealZoneText and GetRealZoneText() or ""
    local q = CQ.CurrentQuest and CQ.CurrentQuest()
    DB.ideas[#DB.ideas + 1] = {
        t = time(), text = text, zone = z,
        quest = q and q.title or nil,
        v = (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version")) or (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or nil,
    }
    Print(string.format(T("Idée enregistrée (%d au total). Clic droit sur le bouton Idée : la liste.",
        "Idea saved (%d in total). Right-click the Idea button: the list."), #DB.ideas))
    return true
end

local function DeleteIdea(n)
    if DB.ideas and DB.ideas[n] then
        table.remove(DB.ideas, n)
        Print(string.format(T("Idée %d supprimée.", "Idea %d deleted."), n))
    else
        Print(string.format(T("Pas d'idée numéro %d.", "No idea number %d."), n))
    end
end

local function SaveIdeaFromBox()
    if AddIdea(ideaFrame.edit:GetText()) then
        ideaFrame.edit:SetText("")
        ideaFrame:Hide()
    end
end

ideaFrame.save = MakeButton(ideaFrame, "Enregistrer", "Save", 110, 0.18, 0.49, 0.29)
ideaFrame.save:SetPoint("BOTTOMRIGHT", -12, 12)
ideaFrame.save:SetScript("OnClick", SaveIdeaFromBox)
ideaFrame.cancel = MakeButton(ideaFrame, "Annuler", "Cancel", 90, 0.27, 0.27, 0.3)
ideaFrame.cancel:SetPoint("RIGHT", ideaFrame.save, "LEFT", -8, 0)
ideaFrame.cancel:SetScript("OnClick", function() ideaFrame:Hide() end)
ideaFrame.hint = ideaFrame:CreateFontString(nil, "OVERLAY")
ideaFrame.hint:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
ideaFrame.hint:SetPoint("BOTTOMLEFT", 14, 16)
ideaFrame.hint:SetTextColor(0.7, 0.7, 0.7)
SetL(ideaFrame.hint, "Entrée = enregistrer   |   Échap = annuler", "Enter = save   |   Esc = cancel")
ideaFrame.edit:SetScript("OnEnterPressed", SaveIdeaFromBox)
ideaFrame.edit:SetScript("OnEscapePressed", function() ideaFrame:Hide() end)

local function ToggleIdeaBox()
    if ideaFrame:IsShown() then
        ideaFrame:Hide()
    else
        ideaFrame:Show()
        ideaFrame.edit:SetFocus()
    end
end

local function PrintIdeas()
    local list = DB.ideas or {}
    if #list == 0 then
        Print(T("Aucune idée enregistrée. Clique sur l'icône Idée sous l'horloge.",
                "No idea saved yet. Click the Idea icon under the clock."))
        return
    end
    Print(string.format(T("%d idée(s) :", "%d idea(s):"), #list))
    for i, it in ipairs(list) do
        Print(string.format("  %d. %s |cff999999(%s%s)|r", i, it.text, date(T("%d/%m", "%b %d"), it.t or 0),
            it.zone and it.zone ~= "" and (", " .. it.zone) or ""))
    end
end

-- demandé le 23/12 : « Voir la liste » et « Vider la liste » dans la fenêtre, à la souris (vider : on confirme)
ideaFrame:SetHeight(132)
StaticPopupDialogs.CHILLQUEST_CLEAR_IDEAS = {
    text = "%s", button1 = YES or "Oui", button2 = NO or "Non",
    OnAccept = function()
        local n = DB.ideas and #DB.ideas or 0
        DB.ideas = {}
        Print(string.format(T("Liste des idées vidée (%d supprimée(s)).", "Idea list emptied (%d deleted)."), n))
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}
local function ClearIdeas()
    local n = DB.ideas and #DB.ideas or 0
    if n == 0 then Print(T("La liste des idées est déjà vide.", "The idea list is already empty.")) return end
    if StaticPopup_Show then
        StaticPopup_Show("CHILLQUEST_CLEAR_IDEAS", string.format(T("Supprimer tes %d idée(s) enregistrée(s) ?", "Delete your %d saved idea(s)?"), n))
    end
end
CQ.ClearIdeas = ClearIdeas
ideaFrame.list = MakeButton(ideaFrame, "Voir mes idées", "See my ideas", 110, 0.27, 0.27, 0.3)
ideaFrame.list:SetHeight(20)
ideaFrame.list:SetPoint("TOPLEFT", 12, -64)
ideaFrame.list:SetScript("OnClick", function() PrintIdeas() end)
ideaFrame.clear = MakeButton(ideaFrame, "Effacer mes idées", "Delete my ideas", 120, 0.55, 0.16, 0.14)
ideaFrame.clear:SetHeight(20)
ideaFrame.clear:SetPoint("LEFT", ideaFrame.list, "RIGHT", 8, 0)
ideaFrame.clear:SetScript("OnClick", ClearIdeas)

------------------------------------------------------------------ boutons sous l'horloge
-- bouton « Idée » accroché au coin de l'horloge (il se cache avec elle)
local ideaBtn = MakeButton(clock, "Idée", "Idea", 40, 0.23, 0.44, 0.83)
ideaBtn:SetHeight(18)
ideaBtn:SetPoint("TOPRIGHT", clock, "BOTTOMRIGHT", 0, -3)
ideaBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
ideaBtn:SetScript("OnClick", function(_, button)
    if button == "RightButton" then PrintIdeas() else ToggleIdeaBox() end
end)
ideaBtn:SetScript("OnEnter", function(self)
    Tip(self, T("Une idée, une suggestion ?", "An idea, a suggestion?"))
    local n = DB and DB.ideas and #DB.ideas or 0
    GameTooltip:AddLine(string.format(T("%d idée(s) enregistrée(s)", "%d idea(s) saved"), n), 1, 1, 1)
    GameTooltip:AddLine(T("Clic : écrire une idée   |   Clic droit : la liste", "Click: write an idea   |   Right-click: the list"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
ideaBtn:SetScript("OnLeave", TipHide)

-- roue dentée, en haut à droite dans l'horloge : la fenêtre d'options (comme /chill)
local optBtn = CreateFrame("Button", nil, clock)
optBtn:SetSize(16, 16)
optBtn:SetPoint("TOPRIGHT", -4, -4)
optBtn.icon = optBtn:CreateTexture(nil, "ARTWORK")
optBtn.icon:SetAllPoints()
optBtn.icon:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
optBtn:SetAlpha(0.7)
optBtn:SetScript("OnClick", function() CQ.ToggleOptions() end)
optBtn:SetScript("OnEnter", function(self)
    self:SetAlpha(1)
    Tip(self, T("Options de ChillQuest", "ChillQuest options"))
    GameTooltip:AddLine(T("Clic : ouvrir / fermer", "Click: open / close"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
optBtn:SetScript("OnLeave", function(self) self:SetAlpha(0.7) TipHide() end)

-- « FR » / « EN », en haut à gauche dans l'horloge : passer dans l'autre langue (comme /chill langue)
local langBtn = CreateFrame("Button", nil, clock)
langBtn:SetSize(22, 14)
langBtn:SetPoint("TOPLEFT", 5, -4)
langBtn.txt = langBtn:CreateFontString(nil, "OVERLAY")
langBtn.txt:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
langBtn.txt:SetPoint("LEFT")
langBtn.txt:SetTextColor(0.75, 0.75, 0.75)
-- le code de la langue en cours (FR, EN, DE...), réécrit quand elle change
local function LangCode() langBtn.txt:SetText((CQ.Lang and CQ.Lang() or "fr"):upper()) end
LangCode()
CQ.OnLanguage(LangCode)
CQ.UseDB(function() C_Timer.After(0, LangCode) end)
langBtn:SetScript("OnClick", function() CQ.OtherLanguage() LangCode() end)
langBtn:SetScript("OnEnter", function(self)
    Tip(self, "Langue / Language")
    GameTooltip:AddLine(CQ.LANG_NAMES[CQ.Lang()] or CQ.Lang(), 1, 1, 1)
    GameTooltip:AddLine(T("Clic : anglais / langue du jeu. Autres langues : options, onglet Général.",
        "Click: English / game language. Other languages: options, General tab."), 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
end)
langBtn:SetScript("OnLeave", TipHide)

-- bouton « /reload » au coin gauche, sous l'horloge (équivalent de taper /reload)
local reloadBtn = MakeButton(clock, "/reload", "/reload", 52, 0.7, 0.3, 0.2)
reloadBtn:SetHeight(18)
reloadBtn:SetPoint("TOPLEFT", clock, "BOTTOMLEFT", 0, -3)
reloadBtn:SetScript("OnClick", function()
    if InCombatLockdown and InCombatLockdown() then
        Print("|cffff5555" .. T("Impossible de recharger en combat.", "Cannot reload during combat.") .. "|r")
        return
    end
    safe("reload", ReloadUI)
end)
reloadBtn:SetScript("OnEnter", function(self)
    Tip(self, T("Recharger l'interface (/reload)", "Reload the interface (/reload)"))
    GameTooltip:AddLine(T("Sauvegarde aussi tes idées sur le disque.", "Also saves your ideas to disk."), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
reloadBtn:SetScript("OnLeave", TipHide)

-- bouton « Copier » à droite du bouton /reload (équivalent de /chill copier)
local copyBtn = MakeButton(clock, "Copier", "Copy", 52, 0.23, 0.44, 0.83)
copyBtn:SetHeight(18)
copyBtn:SetPoint("LEFT", reloadBtn, "RIGHT", 6, 0)
copyBtn:SetScript("OnClick", function() CQ.ShowCopy("") end)
copyBtn:SetScript("OnEnter", function(self)
    Tip(self, T("Copier le texte de la quête", "Copy the quest text"))
    GameTooltip:AddLine(T("Pour le coller ailleurs (Ctrl+V).", "To paste it elsewhere (Ctrl+V)."),
        0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
copyBtn:SetScript("OnLeave", TipHide)

-- Cacher / montrer le tchat de WoW (repris de ToggleChatVisibility, de Tuxx) : toutes les fenêtres de tchat
-- et leurs onglets. On note lesquelles étaient affichées pour remettre exactement les mêmes. Tant que le
-- tchat est caché, une fenêtre que le jeu réaffiche est recachée aussitôt. Les messages de ChillQuest
-- passent alors par la bande à l'écran. Si l'addon ToggleChatVisibility est encore chargé, on le laisse faire.
local chatHooked = {}
local function ChatFrames()
    local list, i = {}, 1
    while _G["ChatFrame" .. i] do list[i] = _G["ChatFrame" .. i] i = i + 1 end
    return list
end

local function HideChat()
    for i, frame in ipairs(ChatFrames()) do
        if not chatHooked[frame] then
            chatHooked[frame] = true
            hooksecurefunc(frame, "Show", function(self) if DB and DB.chat.hidden then self:Hide() end end)
        end
        frame:Hide()
        local tab = _G["ChatFrame" .. i .. "Tab"]
        if tab then tab:Hide() end
    end
end

local function ToggleChat()
    if CQ.AddOnLoaded("ToggleChatVisibility") and type(ToggleChat_Toggle) == "function" then
        ToggleChat_Toggle()
        return
    end
    if not DB.chat.hidden then
        local saved = {}
        for i, frame in ipairs(ChatFrames()) do
            local tab = _G["ChatFrame" .. i .. "Tab"]
            saved[i] = { frame = frame:IsShown() and true or false, tab = tab and tab:IsShown() and true or false }
        end
        DB.chat.saved, DB.chat.hidden = saved, true
        HideChat()
    else
        DB.chat.hidden = false
        for i, frame in ipairs(ChatFrames()) do
            local s = DB.chat.saved[i] or { frame = i == 1, tab = i == 1 }
            local tab = _G["ChatFrame" .. i .. "Tab"]
            frame:SetShown(s.frame)
            if tab then tab:SetShown(s.tab) end
        end
    end
end
CQ.ToggleChat = function() safe("tchat", ToggleChat) end

-- /tc et /togglechat, comme avant
SLASH_CHILLQUESTTC1, SLASH_CHILLQUESTTC2 = "/tc", "/togglechat"
SlashCmdList.CHILLQUESTTC = function() CQ.ToggleChat() end

local chatBtn = MakeButton(clock, "Tchat", "Chat", 52, 0.5, 0.35, 0.7)
chatBtn:SetHeight(18)
chatBtn:SetPoint("LEFT", copyBtn, "RIGHT", 6, 0)
chatBtn:SetScript("OnClick", function() CQ.ToggleChat() end)
chatBtn:SetScript("OnEnter", function(self)
    Tip(self, T("Cacher / montrer le tchat de WoW", "Hide / show the WoW chat"))
    GameTooltip:AddLine(T("Équivalent de /tc", "Same as /tc"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
chatBtn:SetScript("OnLeave", TipHide)

-- Les boutons sous l'horloge en petites icônes discrètes (demandé le 20/12 : les gros boutons colorés
-- prenaient trop de place), en une seule rangée ; chacun s'affiche ou non (Options > Horloge). Les
-- boutons du maître de classe (Trainer.lua) suivent sur la même rangée.
CQ.Discreet(reloadBtn, "Interface\\Buttons\\UI-RefreshButton")
CQ.Discreet(copyBtn, "Interface\\Icons\\INV_Misc_Note_01")
CQ.Discreet(ideaBtn, "Interface\\Icons\\INV_Misc_Note_06")
CQ.Discreet(chatBtn, "Interface\\ChatFrame\\UI-ChatIcon-Chat-Up")
local ROW1 = { { reloadBtn, "btnReload" }, { copyBtn, "btnCopy" }, { ideaBtn, "btnIdea" }, { chatBtn, "btnChat" } }
-- range la rangée ; rend le dernier bouton affiché (nil s'il n'y en a aucun)
local rowLast
local function LayoutRow1()
    local prev
    for _, e in ipairs(ROW1) do
        local b, key = e[1], e[2]
        local on = not DB or DB.clock[key] ~= false
        b:ClearAllPoints()
        local host, rel = clock, "BOTTOMLEFT"                -- sous l'horloge, ou dans le bloc détaché
        if CQ.ClockSlot then host, rel = CQ.ClockSlot() end
        if b.GetParent and b:GetParent() ~= host then b:SetParent(host) end
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", host, rel, 8, -5) end
        b:SetShown(on)
        if on then prev = b end
    end
    rowLast = prev
    if CQ.ClockFoot then CQ.ClockFoot(prev and 1 or 0) end
    if CQ.LayoutClockRow2 then CQ.LayoutClockRow2(true) end
end
CQ.LayoutClockRow1 = function() safe("horloge", LayoutRow1) end
-- un bouton d'un autre fichier sur cette rangée (la loupe de Search.lua) ; key : son réglage « affiché »
CQ.AddClockButton = function(btn, key)
    btn:SetParent(clock)                                -- s'efface et se cache avec l'horloge
    ROW1[#ROW1 + 1] = { btn, key }
    safe("horloge", LayoutRow1)
end
CQ.ClockRowLast = function() return rowLast end
CQ.UseDB(function() C_Timer.After(0, function() safe("horloge", LayoutRow1) end) end)
LayoutRow1()

------------------------------------------------------------------ horloge en morceaux et à la taille voulue
-- (demandé le 31/12) Les lignes d'informations et les boutons peuvent quitter l'horloge : chaque morceau se
-- déplace par son ancre. Au survol, un coin en bas à droite se tire pour agrandir ou rétrécir.
do
    local KEYS = { info = { flag = "splitInfo", scale = "infoScale", pos = "clockInfo", y = -130 },
                   btns = { flag = "splitButtons", scale = "btnScale", pos = "clockButtons", y = -280 } }
    local parts = {}
    CQ.clockParts = {}
    local function Fighting() return InCombatLockdown and InCombatLockdown() end

    -- le coin qu'on tire ; la place du coin haut gauche ne bouge pas
    local function Sizer(frame, corner, get, set, keep)
        local g = CreateFrame("Button", nil, frame)
        g:SetSize(14, 14)
        g:SetPoint("BOTTOMRIGHT", corner, "BOTTOMRIGHT", -1, 1)
        g:SetFrameLevel((frame:GetFrameLevel() or 1) + 10)
        g.tex = g:CreateTexture(nil, "OVERLAY")
        g.tex:SetAllPoints()
        g.tex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
        g:Hide()
        local function Move(self)
            local from = self.from
            if not from then return end
            if Fighting() then self.from = nil self:SetScript("OnUpdate", nil) return end
            local x = GetCursorPosition()
            local s = math.max(0.5, math.min(3, from.scale * (1 + (x - from.x) / from.width)))
            s = math.floor(s * 20 + 0.5) / 20
            set(s)
            frame:SetScale(s)
            if from.left then
                local eff = frame:GetEffectiveScale()
                local up = UIParent:GetTop() * UIParent:GetEffectiveScale()
                frame:ClearAllPoints()
                frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", from.left / eff, (from.top - up) / eff)
            end
        end
        g:SetScript("OnMouseDown", function(self)
            if Fighting() or (DB and DB.clock.locked) or not GetCursorPosition then return end
            local eff = (frame.GetEffectiveScale and frame:GetEffectiveScale()) or 1
            local left, top = frame.GetLeft and frame:GetLeft(), frame.GetTop and frame:GetTop()
            self.from = { x = (GetCursorPosition()), scale = get(), width = math.max(1, (frame:GetWidth() or 230) * eff),
                          left = left and top and left * eff, top = left and top and top * eff }
            self:SetScript("OnUpdate", function(me) safe("horloge", Move, me) end)
        end)
        g:SetScript("OnMouseUp", function(self)
            if not self.from then return end
            safe("horloge", Move, self)
            if self.from and self.from.left then keep() end
            self.from = nil
            self:SetScript("OnUpdate", nil)
        end)
        g:SetScript("OnEnter", function(self)
            Tip(self, T("Tire pour changer la taille", "Drag to resize"), 1, 0.82, 0)
            GameTooltip:Show()
        end)
        g:SetScript("OnLeave", TipHide)
        return g
    end

    -- le curseur d'un bloc détaché : sa transparence à lui
    local function Slider(f, key)
        f.idle = function() return math.max(20, DB.clock[key] or DB.clock.idle or 50) end
        f.slider = Fader(f, f.idle, function(v) DB.clock[key] = v end)
    end

    local function Part(which)
        if parts[which] then return parts[which] end
        local k = KEYS[which]
        local f = CreateFrame("Frame", which == "info" and "ChillQuestClockInfo" or "ChillQuestClockButtons", UIParent)
        f:SetSize(230, 60)
        f:SetPoint("TOP", UIParent, "TOP", 0, k.y)
        f:SetFrameStrata("MEDIUM")
        f.bg = f:CreateTexture(nil, "BACKGROUND")
        f.bg:SetAllPoints()
        f.bg:SetColorTexture(0, 0, 0, 0.35)
        if CQ.Dress then CQ.Dress(f.bg, 0.95) end
        CQ.Movable(f, k.pos, true)
        Slider(f, which == "info" and "infoIdle" or "btnIdle")
        f.cqSmall = true                                     -- petits effets, comme l'horloge
        if CQ.AddEdge then
            CQ.AddEdge(f, f.bg, 1)
            local btn = f.fxBtn                               -- son propre bouton, à gauche, au survol
            btn:ClearAllPoints()
            btn:SetSize(14, 14)
            btn:SetPoint("TOPRIGHT", f, "TOPLEFT", 0, -14)
            btn:Hide()
            f:HookScript("OnUpdate", function()
                local over = ((f.bg.IsMouseOver and f.bg:IsMouseOver())
                    or (btn.IsMouseOver and btn:IsMouseOver())) and true or false
                if over ~= btn:IsShown() then btn:SetShown(over) end
            end)
        end
        f.sizer = Sizer(f, f, function() return DB.clock[k.scale] or DB.clock.scale or 1 end,
            function(s) DB.clock[k.scale] = s end,
            function()
                local p, _, _, x, y = f:GetPoint(1)
                DB.pos = DB.pos or {}
                DB.pos[k.pos] = { point = p, x = math.floor((x or 0) + 0.5), y = math.floor((y or 0) + 0.5) }
            end)
        parts[which] = f
        return f
    end

    clock.sizer = Sizer(clock, clock.bg, function() return DB.clock.scale or 1 end,
        function(s) DB.clock.scale = s end, function() SavePos(clock, DB.clock) end)

    CQ.ClockSlot = function()
        if DB and DB.clock.splitButtons then return Part("btns"), "TOPLEFT" end
        return clock, "BOTTOMLEFT"
    end
    local Foot = CQ.ClockFoot
    CQ.ClockFoot = function(rows)
        if DB and DB.clock.splitButtons then
            local f = Part("btns")
            f:SetHeight(rows * 22 + 8)
            f:SetShown(rows > 0 and clock:IsShown())
            rows = 0
        end
        Foot(rows)
    end

    local function Apply()
        if not DB or Fighting() then return end
        for which, k in pairs(KEYS) do
            if DB.clock[k.flag] then
                local f = Part(which)
                f:SetScale(DB.clock[k.scale] or DB.clock.scale or 1)
                CQ.PlaceSaved(f)
                f:SetShown(clock:IsShown())
            elseif parts[which] then
                parts[which]:Hide()
            end
        end
        -- les lignes et « Session » changent de cadre
        local info = DB.clock.splitInfo and Part("info") or nil
        local host = info or clock
        clock.infoPart = info
        for _, key in ipairs({ "rest", "xph", "gold", "hearth", "gather", "sub" }) do
            local line = clock[key]
            if line then
                line:SetParent(host)
                line:ClearAllPoints()
                line:SetPoint("BOTTOM", host, "BOTTOM", 0, 6)
            end
        end
        clock.subRule:SetParent(host)
        clock.subRule:ClearAllPoints()
        clock.subRule:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 10, 23)
        clock.subRule:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -10, 23)
        CQ.clockParts = {}
        for which, f in pairs(parts) do
            if DB.clock[KEYS[which].flag] then CQ.clockParts[#CQ.clockParts + 1] = f end
        end
        CQ.ClockRelayout()
        if CQ.LayoutClockRow1 then CQ.LayoutClockRow1() end
        if CQ.ApplyEdges then CQ.ApplyEdges() end
    end
    CQ.ApplyClockSplit = function() safe("horloge", Apply) end
    -- tout détacher ou tout réunir (le bouton au survol de l'horloge)
    CQ.ToggleClockSplit = function()
        if not DB or Fighting() then return end
        local on = not (DB.clock.splitInfo and DB.clock.splitButtons)
        DB.clock.splitInfo, DB.clock.splitButtons = on, on
        CQ.ApplyClockSplit()
    end
    clock:HookScript("OnShow", function() CQ.ApplyClockSplit() end)
    clock:HookScript("OnHide", function() for _, f in pairs(parts) do f:Hide() end end)
    CQ.UseDB(function() C_Timer.After(0, function() CQ.ApplyClockSplit() end) end)
    On("PLAYER_REGEN_ENABLED", function() CQ.ApplyClockSplit() end)

    local cut = CreateFrame("Button", nil, clock)
    cut:SetSize(14, 14)
    cut:SetPoint("TOPRIGHT", clock, "TOPRIGHT", -64, -5)
    cut.icon = cut:CreateTexture(nil, "ARTWORK")
    cut.icon:SetAllPoints()
    cut.icon:SetTexture("Interface\\Icons\\Trade_Tailoring")
    cut:Hide()
    cut:SetScript("OnClick", function() CQ.ToggleClockSplit() end)
    cut:SetScript("OnEnter", function(self)
        Tip(self, T("Détacher / réunir les morceaux", "Detach / join the parts"), 1, 0.82, 0)
        GameTooltip:AddLine(T("Les lignes et les boutons se déplacent alors chacun de leur côté.",
            "The lines and the buttons can then be moved separately."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    cut:SetScript("OnLeave", TipHide)
    clock.cut = cut
    clock:HookScript("OnUpdate", function()
        local over = (clock.bg.IsMouseOver and clock.bg:IsMouseOver()) and true or false
        if over ~= cut:IsShown() then cut:SetShown(over) end
    end)
end

------------------------------------------------------------------ événements
-- Un /reload (ou une reconnexion de moins de 2 minutes) ne recommence pas la session (vu le 20/12 :
-- « Session 0 min » et plus d'XP/h après un /reload) : la session en cours est notée à la déconnexion
-- (DB.live) et reprise ici, pour le même personnage.
local RESUME = 120
local function Me() return (UnitGUID and UnitGUID("player")) or UnitName("player") or "?" end
local resumed = false
local function Resume()
    local L = DB.live
    DB.live = nil
    if type(L) ~= "table" or L.who ~= Me() or type(L.t) ~= "number" or time() - L.t > RESUME or time() < L.t then return end
    for _, k in ipairs({ "start", "xp", "questXP", "levels", "quests", "startMoney", "bestQ" }) do
        if type(L[k]) == "number" then S[k] = L[k] end
    end
    S.best = L.best
    if type(L.skills) == "table" then S.skills = L.skills end
    if type(L.gold) == "table" then S.gold = L.gold end
    if type(L.zoneList) == "table" then
        S.zoneList, S.zones = L.zoneList, {}
        for _, z in ipairs(L.zoneList) do S.zones[z] = true end
    end
    if L.prevLast ~= nil then DB.last = L.prevLast end    -- « dernière session » = la vraie précédente
    resumed = true
end
CQ.SessionResumed = function() return resumed end

On("PLAYER_LOGIN", function()
    BuildLootPatterns()
    S.startMoney = GetMoney()
    lastMoney = GetMoney()
    S.lastXP, S.lastMax = UnitXP("player"), math.max(1, UnitXPMax("player"))
    safe("session", Resume)
    ApplyClock()
    RequestPlayed()
    -- tchat caché à la dernière session : on le recache (les fenêtres arrivent un peu après la connexion)
    if DB.chat.hidden and not CQ.AddOnLoaded("ToggleChatVisibility") then
        C_Timer.After(2, function() if DB.chat.hidden then safe("tchat", HideChat) end end)
    end
end)

On("PLAYER_ENTERING_WORLD", function() if DB then NoteZone() end end)
On("ZONE_CHANGED_NEW_AREA", function()
    if DB and GetRealZoneText and GetRealZoneText() ~= "" then NoteZone() end
end)

On("QUEST_TURNED_IN", function(_, xp)
    S.quests = S.quests + 1
    S.questXP = S.questXP + (xp or 0)
end)

On("PLAYER_XP_UPDATE", function()
    local x, m = UnitXP("player"), math.max(1, UnitXPMax("player"))
    local gain = (x >= S.lastXP) and (x - S.lastXP) or ((S.lastMax - S.lastXP) + x)
    if gain > 0 and gain < 1e9 then S.xp = S.xp + gain end
    S.lastXP, S.lastMax = x, m
end)

On("PLAYER_LEVEL_UP", function()
    S.levels = S.levels + 1
    S.lastXP, S.lastMax = 0, math.max(1, UnitXPMax("player"))
    if DB then C_Timer.After(2, RequestPlayed) end
end)

On("CHAT_MSG_LOOT", function(msg) if msg then safe("butin", OnLoot, msg) end end)
On("CHAT_MSG_SKILL", function(msg) safe("métiers", OnSkill, msg) end)

On("TIME_PLAYED_MSG", function(total, level)
    played.total, played.level, played.at = total, level, GetTime()
end)

On("PLAYER_LOGOUT", function()
    if not DB then return end
    DB.live = {
        who = Me(), t = time(), start = S.start, xp = S.xp, questXP = S.questXP, levels = S.levels,
        quests = S.quests, startMoney = S.startMoney, bestQ = S.bestQ, best = S.best, zoneList = S.zoneList,
        skills = S.skills, gold = S.gold, prevLast = DB.last,
    }
    DB.last = {
        t = time(), dur = time() - S.start, xp = S.xp, questXP = S.questXP,
        levels = S.levels, quests = S.quests, money = GetMoney() - S.startMoney,
        zoneList = S.zoneList, best = S.best, skills = S.skills, gold = S.gold,
    }
end)

------------------------------------------------------------------ ce que les autres fichiers utilisent
CQ.clock, CQ.reloadBtn, CQ.ApplyClock, CQ.PrintSummary = clock, reloadBtn, ApplyClock, PrintSummary
CQ.AddIdea, CQ.DeleteIdea, CQ.ToggleIdeaBox, CQ.PrintIdeas = AddIdea, DeleteIdea, ToggleIdeaBox, PrintIdeas

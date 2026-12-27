-- ChillQuest - mobs de quête : les monstres utiles à une quête en cours sont mis en évidence sur leur
-- plaque de nom (cadre doré qui pulse, grand point d'exclamation au-dessus de la tête, et ce qu'il reste
-- à faire : « 3/8 », ou « Patte de gnoll 2/8 » pour un objet à ramasser sur eux), avec une ligne dans
-- l'infobulle si Questie ne l'écrit pas déjà. Le cadre s'éteint dès que l'objectif est rempli. Il ne se
-- voit que si les plaques de nom des ennemis sont affichées (touche V).
--
-- Comment on les reconnaît :
--   * toujours : par leur NOM, lu dans les objectifs « à tuer » du journal de quêtes. Ça marche dans
--     toutes les langues, car le nom du monstre et le texte de l'objectif viennent du même client ;
--   * avec la base QuestieDB (facultative) : aussi par leur NUMÉRO de monstre, et les monstres qui
--     lâchent un objet de quête (impossible à savoir sans cette base).
-- Le cadre est posé sur la plaque du jeu (C_NamePlate), pas sur celle d'un addon : il marche avec les
-- plaques de Blizzard, de Plater, etc. Tout ce qui lit une unité est protégé (pcall) : ce client peut
-- renvoyer des valeurs secrètes.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, Print, safe, On = CQ.T, CQ.Print, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

------------------------------------------------------------------ ce qu'on cherche
-- kills : objectifs « à tuer » pas encore remplis (reconnaissance par le nom)
-- byNpc[numéro du monstre] : objectifs que ce monstre fait avancer (d'après QuestieDB)
-- Une entrée : { quest = titre, text = texte de l'objectif, have =, need =, item = vrai si objet à ramasser }
local kills, byNpc, built = {}, {}, false

-- avancement d'un objectif : les champs du jeu, sinon le « 3/8 » du texte
local function Progress(o)
    local have, need = tonumber(o.numFulfilled), tonumber(o.numRequired)
    if have and need and need > 0 then return have, need end
    local h, n = tostring(o.text or ""):match("(%d+)%s*/%s*(%d+)")
    if h then return tonumber(h), tonumber(n) end
end

-- texte de l'objectif sans le compteur : « Patte de gnoll : 2/8 » ou « 2/8 Patte de gnoll » -> « Patte de gnoll »
local function Core(text)
    local s = tostring(text or ""):gsub("^%s*%d+%s*/%s*%d+%s*", "")
    s = s:gsub("%s*:?%s*%d+%s*/%s*%d+%s*$", "")
    return s
end

-- le nom du monstre figure dans le texte de l'objectif, en mots entiers (« Loup des bois » dans
-- « Loup des bois tué : 3/8 », mais pas « Loup » dans « Louveteau tué : 1/4 »)
local LETTER = "[%a\128-\255]"
local function NameIn(text, name)
    local s, e = text:find(name, 1, true)
    if not s then return false end
    if s > 1 and text:sub(s - 1, s - 1):match(LETTER) then return false end
    if text:sub(e + 1, e + 1):match(LETTER) then return false end
    return true
end

local function Add(key, e)
    local list = byNpc[key]
    if not list then
        list = {}
        byNpc[key] = list
    end
    for i = 1, #list do if list[i] == e then return end end
    list[#list + 1] = e
end

local function QDB(kind, id, field)
    local lib = _G.LibQuestieDB
    local ent = lib and lib[kind]
    if not (ent and ent.Get) then return nil end
    local ok, v = pcall(ent.Get, id, field)
    if ok then return v end
end

-- objectifs d'après QuestieDB : {1} monstres, {3} objets, {5} crédits de mise à mort (plusieurs monstres
-- comptent pour un). Le 3e champ (ou le 4e pour {5}) = numéro de l'objectif dans le journal.
local function FromQuestie(questID, title, list)
    local qo = QDB("Quest", questID, "objectives")
    if type(qo) ~= "table" then return end
    local function entry(idx, text)
        local e = type(idx) == "number" and list[idx]
        if e then
            if e.done then return nil end
            return e
        end
        -- objectif absent du journal (numérotation différente) : on marque quand même, sans compteur
        return { quest = title, text = type(text) == "string" and text or title }
    end
    for _, c in ipairs(type(qo[1]) == "table" and qo[1] or {}) do
        if type(c) == "table" and type(c[1]) == "number" then
            local e = entry(c[3], c[2])
            if e then Add(c[1], e) end
        end
    end
    for _, kc in ipairs(type(qo[5]) == "table" and qo[5] or {}) do
        if type(kc) == "table" then
            local e = entry(kc[4], kc[3])
            if e then
                for _, npc in ipairs(type(kc[1]) == "table" and kc[1] or {}) do
                    if type(npc) == "number" then Add(npc, e) end
                end
                if type(kc[2]) == "number" then Add(kc[2], e) end
            end
        end
    end
    for _, it in ipairs(type(qo[3]) == "table" and qo[3] or {}) do
        if type(it) == "table" and type(it[1]) == "number" then
            local e = entry(it[3], it[2])
            if e then
                e.item = true
                local drops = QDB("Item", it[1], "npcDrops")
                for _, npc in pairs(type(drops) == "table" and drops or {}) do
                    if type(npc) == "number" then Add(npc, e) end
                end
            end
        end
    end
end

-- scanned : le journal déjà lu par Quests.lua ({ id, title, ready }), sinon on le lit
local function Rebuild(scanned)
    kills, byNpc, built = {}, {}, true
    if not (C_QuestLog and C_QuestLog.GetQuestObjectives) then return end
    for _, q in ipairs(type(scanned) == "table" and scanned or CQ.ScanLog()) do
        if not q.ready then                      -- quête terminée : plus rien à chercher
            local title = q.title or "?"
            local ok, objs = pcall(C_QuestLog.GetQuestObjectives, q.id)
            local list = {}
            for k, o in ipairs(ok and type(objs) == "table" and objs or {}) do
                if type(o) == "table" and type(o.text) == "string" and o.text ~= "" then
                    local have, need = Progress(o)
                    local e = { quest = title, text = CQ.Plural(o.text), have = have, need = need, done = o.finished and true or false,
                                item = o.type == "item" or nil }
                    list[k] = e
                    if not e.done and (o.type == "monster" or o.type == nil) then kills[#kills + 1] = e end
                end
            end
            FromQuestie(q.id, title, list)
        end
    end
end

------------------------------------------------------------------ une unité est-elle un mob de quête ?
-- numéro du monstre, lu dans son identifiant : Creature-0-1234-0-12-299-0000ABCD -> 299
local function NpcID(unit)
    local g = UnitGUID and UnitGUID(unit)
    if type(g) ~= "string" then return nil end
    local kind, npc = g:match("^(%a+)%-[^-]*%-[^-]*%-[^-]*%-[^-]*%-(%d+)")
    if kind == "Creature" or kind == "Vehicle" then return tonumber(npc) end
end

-- liste des objectifs que cette unité fait avancer, ou nil
local function Match(unit)
    local ok, res = pcall(function()
        if UnitIsPlayer and UnitIsPlayer(unit) then return nil end
        local out = {}
        local npc = NpcID(unit)
        for _, e in ipairs(npc and byNpc[npc] or {}) do out[#out + 1] = e end
        if #out == 0 and #kills > 0 then
            local name = UnitName(unit)
            if type(name) == "string" and name ~= "" then
                for _, e in ipairs(kills) do
                    if NameIn(e.text, name) then out[#out + 1] = e end
                end
            end
        end
        if #out > 0 then return out end
    end)
    if ok then return res end
end

-- ce qui s'écrit à droite de la plaque : « 3/8 », « Patte de gnoll 2/8 »...
local function Label(entries)
    local parts, seen = {}, {}
    for _, e in ipairs(entries) do
        local count = (e.have and e.need) and (e.have .. "/" .. e.need) or nil
        local p = count
        if e.item then
            local core = Core(e.text)
            p = (core ~= "" and core or T("objet", "item")) .. (count and (" " .. count) or "")
        end
        p = p or T("quête", "quest")
        if not seen[p] then
            seen[p] = true
            parts[#parts + 1] = p
        end
    end
    return table.concat(parts, " · ")
end

-- pour le cadre de la cible (TargetInfo.lua) : « Loup tué 3/8 », ou nil
CQ.UnitQuestLabel = function(unit)
    local m = Match(unit)
    return m and Label(m) or nil
end

------------------------------------------------------------------ cadre sur la plaque de nom
local decos = {}       -- [plaque] = notre cadre (créé une fois par plaque, les plaques sont recyclées)
local units = {}       -- [unité] = plaque, pour les plaques visibles

-- une animation en boucle aller-retour (« BOUNCE ») : le cadre qui pulse, l'icône qui flotte
local function Loop(region, kind, setup)
    local ag = region:CreateAnimationGroup()
    ag:SetLooping("BOUNCE")
    local a = ag:CreateAnimation(kind)
    a:SetDuration(0.6)
    a:SetSmoothing("IN_OUT")
    setup(a)
    return ag
end

local function Deco(plate)
    local d = decos[plate]
    if d then return d end
    d = CreateFrame("Frame", nil, plate)
    -- le cadre doré, dans son propre cadre pour pulser seul (le texte et l'icône restent nets)
    d.border = CreateFrame("Frame", nil, d)
    d.border:SetAllPoints()
    d.edges = {}
    local sides = { { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }
    for i, s in ipairs(sides) do
        local t = d.border:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(1, 0.82, 0, 0.95)
        t:SetPoint(s[1])
        t:SetPoint(s[2])
        if i <= 2 then t:SetHeight(3) else t:SetWidth(3) end
        d.edges[i] = t
    end
    d.pulse = Loop(d.border, "Alpha", function(a)
        if a.SetFromAlpha then a:SetFromAlpha(1) a:SetToAlpha(0.2) else a:SetChange(-0.8) end
    end)
    -- un grand « ! » doré au-dessus de la tête (au-dessus du nom), qui flotte : visible de loin
    d.icon = d:CreateTexture(nil, "OVERLAY")
    d.icon:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
    d.icon:SetSize(30, 30)
    d.icon:SetPoint("BOTTOM", d, "TOP", 0, 14)
    d.bob = Loop(d.icon, "Translation", function(a) a:SetOffset(0, 6) end)
    d.text = d:CreateFontString(nil, "OVERLAY")
    d.text:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    d.text:SetTextColor(1, 0.82, 0)
    -- sous la barre, centré (vu le 20/12 : à droite, il passait sous le niveau de la plaque et les noms
    -- de plusieurs objets se chevauchaient) ; deux lignes au plus
    d.text:SetPoint("TOP", d, "BOTTOM", 0, -2)
    d.text:SetWidth(200)
    d.text:SetJustifyH("CENTER")
    if d.text.SetWordWrap then d.text:SetWordWrap(true) end
    if d.text.SetMaxLines then d.text:SetMaxLines(2) end
    d:SetScript("OnHide", function(self)
        self.pulse:Stop()
        self.bob:Stop()
    end)
    d:Hide()
    decos[plate] = d
    return d
end

-- en mouvement pour un monstre qui compte ; immobile pour un monstre déjà frappé par un autre joueur
local function Animate(d, on)
    for _, ag in ipairs({ d.pulse, d.bob }) do
        if not on then ag:Stop()
        elseif not ag:IsPlaying() then ag:Play() end
    end
end

-- barre de vie VISIBLE de la plaque, sinon la plaque elle-même. Plater (unitFrame) d'abord : il cache la
-- plaque de Blizzard (UnitFrame), dont la barre n'est alors plus à la bonne place.
local function Bar(uf)
    local b = type(uf) == "table" and (uf.healthBar or uf.HealthBar or uf.Health)
    if type(b) == "table" and b.IsVisible and b:IsVisible() then return b end
end

local function Anchor(plate)
    local ok, bar = pcall(function() return Bar(plate.unitFrame) or Bar(plate.UnitFrame) end)
    return ok and bar or plate
end

local function Update(unit)
    local plate = units[unit]
    if not plate then return end
    local entries = DB and DB.mobs.on and Match(unit)
    local d = decos[plate]
    if not entries then
        if d then d:Hide() end
        return
    end
    d = Deco(plate)
    local a = Anchor(plate)
    d:ClearAllPoints()
    d:SetPoint("TOPLEFT", a, "TOPLEFT", -3, 3)
    d:SetPoint("BOTTOMRIGHT", a, "BOTTOMRIGHT", 3, -3)
    pcall(d.SetFrameLevel, d, (a:GetFrameLevel() or 1) + 5)
    d.text:SetText(Label(entries))
    -- monstre déjà frappé par un autre joueur : il ne comptera pas pour toi, cadre estompé et immobile
    local okT, tapped = pcall(function() return UnitIsTapDenied and UnitIsTapDenied(unit) == true end)
    tapped = okT and tapped
    d:SetAlpha(tapped and 0.35 or 1)
    d:Show()
    Animate(d, not tapped)
end

local function PlateOf(unit)
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if not (ok and type(plate) == "table") then return nil end
    local okF, forbidden = pcall(function() return plate.IsForbidden and plate:IsForbidden() end)
    if not okF or forbidden then return nil end       -- plaque interdite aux addons (amis en donjon...)
    return plate
end

-- plaques déjà à l'écran (après un /reload, ou à la mise en marche)
local function Rescan()
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
    local ok, list = pcall(C_NamePlate.GetNamePlates)
    for _, p in ipairs(ok and type(list) == "table" and list or {}) do
        local u = p.namePlateUnitToken
        if type(u) == "string" and not units[u] and PlateOf(u) == p then units[u] = p end
    end
end

local function Refresh(scanned)
    Rebuild(scanned)
    Rescan()
    for u in pairs(units) do Update(u) end
end

-- Le journal change souvent (chaque monstre tué, en rafales) : Quests.lua regroupe les mises à jour et
-- le lit une seule fois, puis nous passe cette lecture.
CQ.AfterLogBurst(function(scanned) Refresh(scanned) end)

-- arrivée en jeu (connexion, /reload, changement de continent) : les plaques déjà à l'écran
On("PLAYER_ENTERING_WORLD", function()
    C_Timer.After(1, function() if DB then safe("mobs", Refresh) end end)
end)

On("NAME_PLATE_UNIT_ADDED", function(unit)
    if not DB then return end
    local plate = PlateOf(unit)
    if not plate then return end
    -- une plaque recyclée garde peut-être l'unité d'avant
    for u, p in pairs(units) do if p == plate then units[u] = nil end end
    units[unit] = plate
    if not built then Rebuild() end
    Update(unit)
end)

On("NAME_PLATE_UNIT_REMOVED", function(unit)
    local plate = units[unit]
    units[unit] = nil
    if plate and decos[plate] then decos[plate]:Hide() end
end)

-- un autre joueur frappe le monstre (ou le lâche) : le cadre s'estompe ou revient
On("UNIT_FLAGS", function(unit) if units[unit] then Update(unit) end end)

------------------------------------------------------------------ infobulle
-- Questie écrit déjà la quête dans l'infobulle des monstres (si ses infobulles sont activées) :
-- dans ce cas on n'ajoute rien, pour ne pas l'écrire deux fois.
local function QuestieTips()
    local ok, on = pcall(function()
        local q = _G.Questie
        return q and q.db and q.db.profile and q.db.profile.enableTooltips
    end)
    return ok and on and true or false
end

local function OnTooltipUnit(tip)
    if not (DB and DB.mobs.on and DB.mobs.tip) or QuestieTips() then return end
    local ok, _, unit = pcall(tip.GetUnit, tip)
    if not (ok and type(unit) == "string") then return end
    if not built then Rebuild() end
    local entries = Match(unit)
    if not entries then return end
    for _, e in ipairs(entries) do
        tip:AddLine("|cffffd100" .. T("Quête : ", "Quest: ") .. "|r" .. e.quest .. " |cff999999-|r " .. e.text, 1, 1, 1)
    end
    tip:Show()
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType
        and Enum.TooltipDataType.Unit then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tip)
        if tip == GameTooltip then safe("infobulle", OnTooltipUnit, tip) end
    end)
elseif GameTooltip then
    pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", function(tip) safe("infobulle", OnTooltipUnit, tip) end)
end

------------------------------------------------------------------ /chill mobs liste
local function OnOff(v)
    return v and ("|cff55ff55" .. T("activé", "on") .. "|r") or ("|cffff5555" .. T("désactivé", "off") .. "|r")
end

local function PrintWanted()
    Rebuild()
    local items, order = {}, {}       -- objectifs « objet » -> noms des monstres qui le lâchent
    for npc, list in pairs(byNpc) do
        for _, e in ipairs(list) do
            if e.item then
                if not items[e] then
                    items[e] = {}
                    order[#order + 1] = e
                end
                local n = QDB("Npc", npc, "name")
                if type(n) == "string" and n ~= "" then items[e][#items[e] + 1] = n end
            end
        end
    end
    Print(T("Mobs de quête en évidence ", "Quest mob highlight ") .. OnOff(DB.mobs.on)
        .. T(" ; ligne dans l'infobulle ", " ; tooltip line ") .. OnOff(DB.mobs.tip)
        .. (QuestieTips() and (" |cff999999" .. T("(déjà écrite par Questie)", "(already written by Questie)") .. "|r") or ""))
    if #kills == 0 and #order == 0 then
        Print(T("Aucun mob de quête à chercher en ce moment.", "No quest mob to look for right now."))
        return
    end
    for _, e in ipairs(kills) do
        Print("  |cffffd100" .. T("à tuer", "to kill") .. "|r  " .. e.text .. " |cff999999(" .. e.quest .. ")|r")
    end
    for _, e in ipairs(order) do
        local names = items[e]
        table.sort(names)
        local shown = {}
        for i = 1, math.min(#names, 4) do shown[i] = names[i] end
        local more = #names > 4 and string.format(T(" +%d autres", " +%d more"), #names - 4) or ""
        Print("  |cffffd100" .. T("butin", "loot") .. "|r  " .. e.text .. " |cff999999(" .. e.quest .. ")|r"
            .. (#shown > 0 and (T(" : ", ": ") .. table.concat(shown, ", ") .. more) or ""))
    end
    if not _G.LibQuestieDB then
        Print("|cff999999" .. T("Base QuestieDB absente : seuls les mobs à tuer sont reconnus (par leur nom).",
            "QuestieDB database missing: only mobs to kill are recognized (by name).") .. "|r")
    end
end

------------------------------------------------------------------ plaques de nom de tous les ennemis
-- Le cadre et le « ! » ne peuvent se poser que sur une plaque de nom. Réglé pour n'en montrer qu'à la cible
-- (ou aux monstres en combat), le jeu n'en donne pas aux autres : ils ne sont pas mis en évidence. Deux
-- réglages du jeu : plaques des ennemis (touche V) et « toujours afficher ». ChillQuest ne les change que
-- si le joueur le demande (commande, ou ligne des options).
local PLATE_CVARS = { "nameplateShowEnemies", "nameplateShowAll" }

local function GetCV(name)
    local ok, v = pcall(function()
        if C_CVar and C_CVar.GetCVar then return C_CVar.GetCVar(name) end
        return GetCVar(name)
    end)
    if ok then return v end
end

local function SetCV(name, value)
    return pcall(function()
        if C_CVar and C_CVar.SetCVar then return C_CVar.SetCVar(name, value) end
        return SetCVar(name, value)
    end)
end

-- toutes les plaques des ennemis affichées ? (un réglage que ce client n'a pas ne compte pas)
local function AllPlatesShown()
    for _, name in ipairs(PLATE_CVARS) do
        local v = GetCV(name)
        if v ~= nil and tostring(v) ~= "1" then return false end
    end
    return true
end

local function SetAllPlates(on)
    if InCombatLockdown and InCombatLockdown() then
        Print(T("Plaques de nom : réglage impossible en combat, réessaie après.",
            "Nameplates: can't be changed in combat, try again after."))
        return false
    end
    if on then
        for _, name in ipairs(PLATE_CVARS) do SetCV(name, "1") end
        Print(T("Plaques de nom de tous les ennemis : affichées. Les mobs de quête autour de toi sont mis en évidence, même sans les cibler.",
            "Nameplates of all enemies: shown. Quest mobs around you are highlighted, even without targeting them."))
    else
        SetCV("nameplateShowAll", "0")
        Print(T("Plaques de nom : seulement ta cible et les monstres en combat (réglage du jeu par défaut).",
            "Nameplates: only your target and monsters in combat (game default)."))
    end
    C_Timer.After(0.5, function() safe("mobs", Refresh) end)
    return true
end

-- À la connexion, si les plaques ne sont pas toutes affichées : une petite fenêtre propose de le faire,
-- d'un clic. « Ne plus demander » la coupe (/chill mobs rappel, ou la ligne des options, pour changer d'avis).
local ask = CreateFrame("Frame", "ChillQuestPlatesAsk", UIParent)
ask:SetSize(460, 112)
ask:SetPoint("TOP", 0, -140)
ask:SetFrameStrata("DIALOG")
ask:EnableMouse(true)
CQ.Movable(ask, "platesAsk")
ask.bg = ask:CreateTexture(nil, "BACKGROUND")
ask.bg:SetAllPoints()
ask.bg:SetColorTexture(0, 0, 0, 0.85)
table.insert(UISpecialFrames, "ChillQuestPlatesAsk")     -- Échap = « plus tard »
CQ.Skin(ask, false, true)
ask.text = ask:CreateFontString(nil, "OVERLAY")
ask.text:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
ask.text:SetPoint("TOPLEFT", 12, -10)
ask.text:SetPoint("TOPRIGHT", -12, -10)
ask.text:SetJustifyH("LEFT")
ask.text:SetTextColor(1, 1, 1)
CQ.SetL(ask.text,
    "|cffffd100ChillQuest - mobs de quête|r\nLe jeu n'affiche pas la plaque de nom de tous les ennemis (souvent, seulement celle de ta cible). "
    .. "Sans plaque, un mob de quête ne peut pas être mis en évidence.",
    "|cffffd100ChillQuest - quest mobs|r\nThe game does not show the nameplate of every enemy (often, only your target's). "
    .. "Without a nameplate, a quest mob can't be highlighted.")
ask.yes = CQ.MakeButton(ask, "Afficher les plaques", "Show nameplates", 150, 0.18, 0.49, 0.29)
ask.yes:SetPoint("BOTTOMRIGHT", -10, 10)
ask.yes:SetScript("OnClick", function() if SetAllPlates(true) then ask:Hide() end end)
ask.later = CQ.MakeButton(ask, "Plus tard", "Later", 90, 0.27, 0.27, 0.3)
ask.later:SetPoint("RIGHT", ask.yes, "LEFT", -8, 0)
ask.later:SetScript("OnClick", function() ask:Hide() end)
ask.never = CQ.MakeButton(ask, "Ne plus demander", "Don't ask again", 130, 0.27, 0.27, 0.3)
ask.never:SetPoint("BOTTOMLEFT", 10, 10)
ask.never:SetScript("OnClick", function()
    DB.mobs.hint = false
    ask:Hide()
    Print(T("Mobs de quête : je ne demanderai plus. Ligne « Plaques de nom de tous les ennemis » dans les options si tu changes d'avis.",
        "Quest mobs: I won't ask again. \"Nameplates of all enemies\" line in the options if you change your mind."))
end)
ask:Hide()

On("PLAYER_LOGIN", function()
    C_Timer.After(9, function()
        if not (DB and DB.mobs.on and DB.mobs.hint ~= false) or AllPlatesShown() then return end
        ask:Show()
    end)
end)

-- commande /chill mobs [liste | infobulle | plaques [non] | rappel]
local function MobsCommand(arg)
    if arg == "liste" or arg == "list" or arg == "info" then
        PrintWanted()
        return
    end
    local word, rest = (arg or ""):match("^(%S*)%s*(.-)$")
    if word == "plaques" or word == "plaque" or word == "plates" or word == "nameplates" then
        SetAllPlates(not (rest == "non" or rest == "off" or rest == "no"))
        return
    end
    if word == "rappel" or word == "reminder" or word == "hint" then
        DB.mobs.hint = DB.mobs.hint == false
        Print(T("Mobs de quête : rappel des plaques de nom à la connexion ", "Quest mobs: nameplate reminder at login ")
            .. OnOff(DB.mobs.hint))
        return
    end
    if arg == "infobulle" or arg == "bulle" or arg == "tooltip" or arg == "tip" then
        DB.mobs.tip = not DB.mobs.tip
        Print(T("Mobs de quête : ligne dans l'infobulle ", "Quest mobs: tooltip line ") .. OnOff(DB.mobs.tip))
        return
    end
    DB.mobs.on = not DB.mobs.on
    safe("mobs", Refresh)
    Print(T("Mobs de quête en évidence ", "Quest mob highlight ") .. OnOff(DB.mobs.on))
end

CQ.RefreshMobs = function() safe("mobs", Refresh) end
CQ.PrintWanted, CQ.MobsCommand = PrintWanted, MobsCommand
CQ.AllPlatesShown, CQ.SetAllPlates = AllPlatesShown, SetAllPlates

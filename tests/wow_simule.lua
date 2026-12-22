-- Simulateur de l'API WoW pour tester ChillQuest hors du jeu (Lua 5.1, comme le client).
-- Il simule un petit monde (journal de quetes, maitre de classe, vendeur, sacs, argent, XP, zones,
-- minuteries, evenements). Une fonction du jeu NON simulee reste absente (nil) : si l'addon l'appelle
-- sans verifier, le test echoue, ce qui revele la dependance au lieu de la cacher.
-- Ce fichier n'est pas charge par le jeu (il n'est pas dans ChillQuest.toc).

SIM = {}

function SIM.reset_world()
    SIM.now = 100000
    SIM.timers = {}
    SIM.printed = {}
    SIM.feed = {}
    SIM.tooltip = {}
    SIM.sounds = 0
    SIM.callbacks = {}
    SIM.player = { name = "Testeur", level = 20, xp = 100, xpMax = 1000, money = 50000, faction = "Alliance" }
    SIM.zone = "Foret d'Elwynn"
    SIM.npc = nil
    SIM.quests = {}          -- { {header="Zone"}, {id=, title=, ready=, objectives={...}} }
    SIM.trainer = {}         -- { {name=, rank=, state="available"|"unavailable"|"used", level=, cost=} }
    SIM.merchant = {}        -- { itemID, ... }
    SIM.bags = {}            -- [itemID] = nombre
    SIM.items = {}           -- [itemID] = { name=, quality= }
    SIM.recipes = {}         -- [recipeID] = schema C_TradeSkillUI
    SIM.areas = {}           -- [areaID] = nom
    SIM.addons = {}          -- [nom] = true si charge
    SIM.superTracked = 0
    SIM.selectedQuest = 0    -- quete selectionnee dans le journal du jeu
    SIM.units = {}           -- [unite de plaque] = { name=, npc=, player=, tapped= } (monstres autour du joueur)
    SIM.plates = {}          -- [unite de plaque] = cadre de la plaque de nom
    SIM.talents = {}         -- { {node=, spell=, x=, y=, max=, rank=, tree=} } : l'arbre de talents
    SIM.talentPoints = 0     -- points de talent pas encore places
    SIM.talentTrees = 1      -- 1 : les trois branches dans un seul arbre (WoW Forever) ; 3 : un arbre par branche
    SIM.spellNames = {}      -- [numero de sort] = nom (dans la langue du client)
    SIM.known = {}           -- [numero de sort] = true : sort appris (IsPlayerSpell)
    SIM.equipped = {}        -- [emplacement] = numero d'objet equipe (18 : a distance, la baguette)
    SIM.resting = false      -- au repos (auberge, ville)
    SIM.rested = nil         -- XP de repos (GetXPExhaustion), nil = aucune
    SIM.macros = {}          -- { {name=, icon=, body=, perChar=} } : macros du joueur
    SIM.mapLevels = nil      -- [carte] = { min, max } : niveaux des zones ; nil = le jeu ne les donne pas (erreur)
    SIM.slots = {}           -- [sac] = { [case] = { itemID=, stackCount=, quality=, hasNoValue= } }
    SIM.repairCost = 0       -- prix de la réparation de tout l'équipement
    SIM.merchantRepairs = true
    SIM.repaired, SIM.sold = 0, {}
end

------------------------------------------------------------------ cadres (frames)
local frames = {}
SIM.frames = frames

local M = {}                 -- methodes des cadres
local function noop() end

function M:SetScript(n, f) self._scripts[n] = f end
function M:GetScript(n) return self._scripts[n] end
function M:HookScript(n, f)
    local old = self._scripts[n]
    self._scripts[n] = function(...) if old then old(...) end return f(...) end
end
function M:SetText(t) self._text = t end
function M:GetText() return self._text end
function M:SetFormattedText(fmt, ...) self._text = string.format(fmt, ...) end
function M:Show()
    local was = self._shown
    self._shown = true
    if not was and self._scripts.OnShow then self._scripts.OnShow(self) end
end
function M:Hide()
    if self._shown and self._scripts.OnHide then self._scripts.OnHide(self) end
    self._shown = false
end
function M:SetShown(v) if v then self:Show() else self:Hide() end end
function M:IsShown() return self._shown end
function M:IsVisible()
    if not self._shown then return false end
    if self._parent and self._parent.IsVisible then return self._parent:IsVisible() end
    return true
end
function M:SetParent(p) self._parent = p end
function M:GetParent() return self._parent end
function M:SetSize(w, h) self._w, self._h = w, h end
function M:SetWidth(w) self._w = w end
local function Garde(self, what) if self._protected and SIM.combat then error("ADDON_ACTION_BLOCKED : " .. what .. " en combat") end end
function M:SetHeight(h) Garde(self, "SetHeight") self._h = h end
function M:GetWidth() return self._w or 100 end
function M:GetHeight() return self._h or 100 end
function M:GetSize() return self:GetWidth(), self:GetHeight() end
function M:GetLeft() return self._left or 500 end
function M:GetTop() return self._top or 600 end
function M:GetRight() return self:GetLeft() + self:GetWidth() end
function M:GetBottom() return self:GetTop() - self:GetHeight() end
function M:GetCenter() return self:GetLeft() + self:GetWidth() / 2, self:GetTop() - self:GetHeight() / 2 end
function M:GetStringHeight()
    local t = self._text or ""
    local n = 1
    for _ in t:gmatch("\n") do n = n + 1 end
    return n * ((self._font and self._font[2]) or 12)
end
function M:GetStringWidth() return #(self._text or "") * 6 end
function M:GetEffectiveScale() return 1 end
function M:GetScale() return self._scale or 1 end
function M:SetScale(s) self._scale = s end
function M:SetPoint(...) self._points = self._points or {} table.insert(self._points, { ... }) end
function M:ClearAllPoints() self._points = {} end
function M:GetPoint(i)
    local p = self._points and self._points[i or 1]
    if not p then return end
    -- comme le jeu : toujours point, cadre de référence, point de référence, x, y
    if type(p[2]) == "number" or p[2] == nil then
        return p[1], self._parent, p[1], p[2] or 0, p[3] or 0
    end
    if type(p[3]) == "number" or p[3] == nil then
        return p[1], p[2], p[1], p[3] or 0, p[4] or 0
    end
    return p[1], p[2], p[3], p[4] or 0, p[5] or 0
end
function M:GetNumPoints() return self._points and #self._points or 0 end
function M:RegisterEvent(e) self._events[e] = true end
function M:UnregisterEvent(e) self._events[e] = nil end
-- evenement d'unite : seulement pour ces unites (le 1er argument de l'evenement)
function M:RegisterUnitEvent(e, ...)
    self._events[e] = true
    self._unitFilter = self._unitFilter or {}
    local set = {}
    for i = 1, select("#", ...) do set[select(i, ...)] = true end
    self._unitFilter[e] = set
end
function M:UnregisterAllEvents() self._events = {} end
function M:IsEventRegistered(e) return self._events[e] == true end
function M:RegisterForDrag(...) self._drag = select("#", ...) > 0 end
function M:RegisterForClicks() end
function M:SetMovable(v) self._movable = v end
function M:IsMovable() return self._movable end
function M:StartMoving() Garde(self, "StartMoving") end
function M:StopMovingOrSizing() Garde(self, "StopMovingOrSizing") end
function M:GetName() return self._name end
function M:GetObjectType() return self._type end
function M:SetAlpha(a) self._alpha = a end
function M:GetAlpha() return self._alpha or 1 end
function M:SetFont(f, size, flags) self._font = { f, size, flags } return true end
function M:GetFont() if self._font then return unpack(self._font) end return "Fonts\\FRIZQT__.TTF", 12, "" end
function M:SetColorTexture(r, g, b, a) self._color = { r, g, b, a } end
function M:SetTexture(t) self._texture = t end
function M:SetTexCoord(...) self._texcoord = { ... } end
function M:SetRotation(r) self._rotation = r end
function M:EnableMouse(v) Garde(self, "EnableMouse") self._mouse = v and true or false end
function M:IsMouseEnabled() return self._mouse ~= false end
function M:GetTexture() return self._texture end
function M:SetVertexColor(r, g, b, a) self._vcolor = { r, g, b, a } end
function M:SetTextColor(r, g, b, a) self._tcolor = { r, g, b, a } end
function M:SetChecked(v) self._checked = v and true or false end
function M:GetChecked() return self._checked end
function M:SetValue(v) self._value = v end
function M:GetValue() return self._value or 0 end
function M:GetMinMaxValues() return self._min or 0, self._max or 1 end
function M:SetMinMaxValues(a, b) self._min, self._max = a, b end
function M:IsMouseOver() return false end
function M:SetVerticalScroll(v) self._vscroll = v end
function M:GetVerticalScroll() return self._vscroll or 0 end
function M:SetScrollChild(c) self._scrollChild = c end
function M:GetScrollChild() return self._scrollChild end
function M:GetFrameStrata() return self._strata or "MEDIUM" end
function M:SetFrameStrata(s) self._strata = s end
function M:GetFrameLevel() return 1 end
function M:GetNumLines() return 0 end
function M:IsForbidden() return false end
function M:AddMessage(m) table.insert(SIM.feed, m) end
function M:AddLine(t) table.insert(SIM.tooltip, t or "") end
function M:AddDoubleLine(a, b) table.insert(SIM.tooltip, (a or "") .. " | " .. (b or "")) end
function M:SetOwner() SIM.tooltip = {} end
function M:CreateFontString(name, layer, tmpl) return SIM.NewRegion("FontString", name, self) end
function M:CreateTexture(name, layer) return SIM.NewRegion("Texture", name, self) end
function M:CreateAnimationGroup() return SIM.NewRegion("AnimationGroup", nil, self) end
function M:CreateAnimation(kind)
    local a = SIM.NewRegion("Animation", nil, self)
    a._kind = kind
    return a
end
-- groupe d'animations : en cours ou non (le jeu les joue lui-meme, ici on note seulement l'etat)
function M:Play() self._playing = true end
function M:Stop() self._playing = false end
function M:IsPlaying() return self._playing == true end
function M:SetLooping(l) self._looping = l end

-- methode connue -> la vraie ; autre methode (Majuscule) -> sans effet ; champ inconnu -> nil (comme le jeu)
local Meta = { __index = function(t, k)
    if M[k] then return M[k] end
    if type(k) == "string" and k:match("^%u") then return noop end
    return nil
end }

function SIM.NewRegion(kind, name, parent)
    local o = setmetatable({ _type = kind, _name = name, _parent = parent, _scripts = {}, _events = {}, _shown = true }, Meta)
    table.insert(frames, o)
    if name then _G[name] = o end
    return o
end

function CreateFrame(kind, name, parent, template)
    local o = SIM.NewRegion(kind or "Frame", name, parent)
    -- modele securise du jeu (SecureActionButtonTemplate, SecureHandlerStateTemplate...) : cadre protege
    if type(template) == "string" and template:find("Secure") then o._protected = true end
    return o
end

-- attributs (boutons securises) ; un cadre protege refuse les changements en combat, comme le jeu
function M:SetAttribute(k, v)
    if self._protected and SIM.combat then error("ADDON_ACTION_BLOCKED : SetAttribute en combat") end
    self._attrs = self._attrs or {}
    self._attrs[k] = v
end
function M:GetAttribute(k) return self._attrs and self._attrs[k] end
function M:IsProtected() return self._protected == true end
function M:SetID(i) self._id = i end
function M:GetID() return self._id or 0 end
function M:IsObjectType(t) return self._type == t end
function M:SetFrameRef(k, frame) self._refs = self._refs or {} self._refs[k] = frame end
-- en-tete securise : enveloppe le OnClick d'un cadre (le code n'est pas execute ici, il est garde)
function M:WrapScript(frame, script, pre)
    SIM.wraps = SIM.wraps or {}
    table.insert(SIM.wraps, { header = self, frame = frame, script = script, pre = pre })
end

------------------------------------------------------------------ evenements, minuteries, commandes
function SIM.fire(event, ...)
    for _, f in ipairs(frames) do
        local filter = f._unitFilter and f._unitFilter[event]
        if f._events[event] and f._scripts.OnEvent and (not filter or filter[(...)]) then
            f._scripts.OnEvent(f, event, ...)
        end
    end
end

C_Timer = {}
function C_Timer.After(d, fn) table.insert(SIM.timers, { at = SIM.now + d, fn = fn }) end
function C_Timer.NewTicker(d, fn, n)
    local t = { every = d, fn = fn, left = n, cancelled = false }
    t.at = SIM.now + d
    function t:Cancel() self.cancelled = true end
    function t:IsCancelled() return self.cancelled end
    table.insert(SIM.timers, t)
    return t
end
C_Timer.NewTimer = function(d, fn) return C_Timer.NewTicker(d, fn, 1) end

function SIM.advance(sec)
    local target = SIM.now + sec
    while true do
        local best, bi = nil, nil
        for i, t in ipairs(SIM.timers) do
            if not t.cancelled and t.at <= target and (not best or t.at < best.at) then best, bi = t, i end
        end
        if not best then break end
        SIM.now = best.at
        if best.every then
            best.at = best.at + best.every
            if best.left then
                best.left = best.left - 1
                if best.left <= 0 then table.remove(SIM.timers, bi) end
            end
        else
            table.remove(SIM.timers, bi)
        end
        best.fn(best)
    end
    SIM.now = target
end

SlashCmdList = {}
hash_SlashCmdList = {}
function SIM.slash(text)
    local cmd, rest = text:match("^(/%S+)%s*(.-)$")
    for key, fn in pairs(SlashCmdList) do
        local i = 1
        while _G["SLASH_" .. key .. i] do
            if _G["SLASH_" .. key .. i] == cmd then return fn(rest) end
            i = i + 1
        end
    end
    error("commande inconnue : " .. tostring(cmd))
end

EventRegistry = {}
function EventRegistry:RegisterCallback(name, fn, owner)
    SIM.callbacks[name] = SIM.callbacks[name] or {}
    table.insert(SIM.callbacks[name], { fn = fn, owner = owner })
end
function EventRegistry:TriggerEvent(name, ...)
    for _, c in ipairs(SIM.callbacks[name] or {}) do c.fn(c.owner, ...) end
end

function hooksecurefunc(a, b, c)
    if type(a) == "string" then
        local old = _G[a]
        _G[a] = function(...) local r = { old(...) } b(...) return unpack(r) end
    else
        local old = a[b]
        a[b] = function(...) local r = { old(...) } c(...) return unpack(r) end
    end
end

------------------------------------------------------------------ joueur, monde
time = function(t) if t then return os.time(t) end return SIM.now end
date = os.date
GetTime = function() return SIM.now end
GetGameTime = function() return 14, 30 end
GetServerTime = function() return SIM.now end

UnitName = function(u)
    if SIM.units[u] then return SIM.units[u].name end
    if u == "player" then return SIM.player.name end
    if u == "target" and SIM.enemy then return SIM.enemy.name end
    if u == "npc" or u == "target" then return SIM.npc end
end
UnitLevel = function(u) return u == "player" and SIM.player.level or 1 end
UnitXP = function() return SIM.player.xp end
UnitXPMax = function() return SIM.player.xpMax end
UnitClass = function() return "Guerrier", "WARRIOR", 1 end
UnitRace = function() return "Humain", "Human", 1 end
UnitFactionGroup = function() return SIM.player.faction, SIM.player.faction end
UnitExists = function(u)
    return u == "player" or (u == "target" and SIM.enemy ~= nil) or ((u == "target" or u == "npc") and SIM.npc ~= nil)
end
UnitCanAttack = function(a, b) return b == "target" and SIM.enemy ~= nil end
UnitIsDead = function() return false end
UnitGUID = function(u)
    local m = SIM.units[u]
    if m then
        if m.player then return "Player-0-00000002" end
        return "Creature-0-1234-0-12-" .. tostring(m.npc or 0) .. "-0000ABCD"
    end
    return "Player-0-00000001"
end
UnitIsPlayer = function(u) return u == "player" or (SIM.units[u] ~= nil and SIM.units[u].player == true) end
UnitIsTapDenied = function(u) return SIM.units[u] ~= nil and SIM.units[u].tapped == true end
GetMoney = function() return SIM.player.money end
GetRealmName = function() return "" end
GetLocale = function() return "frFR" end
InCombatLockdown = function() return SIM.combat == true end
-- reglages du jeu (CVar) : par defaut, les plaques de nom de tous les ennemis sont affichees
SIM.cvars = { nameplateShowEnemies = "1", nameplateShowAll = "1" }
GetCVar = function(name) return SIM.cvars[name] end
SetCVar = function(name, value) SIM.cvars[name] = tostring(value) end
SIM.shift = false
IsShiftKeyDown = function() return SIM.shift end
IsControlKeyDown = function() return false end
IsAltKeyDown = function() return false end
PlaySound = function() SIM.sounds = SIM.sounds + 1 end
SOUNDKIT = { IG_QUEST_LIST_COMPLETE = 878, LEVELUP = 888, RAID_WARNING = 8959 }
RequestTimePlayed = function() end
UIFrameFadeOut = function() end
ShowUIPanel = function() end
HideUIPanel = function() end
QuestMapFrame_OpenToQuestDetails = function() end
GetCoinTextureString = function(c)
    return string.format("%dg %ds %dc", math.floor(c / 10000), math.floor((c % 10000) / 100), c % 100)
end
NUM_CHAT_WINDOWS = 10
UISpecialFrames = {}
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
LOOT_ITEM_SELF = "Vous recevez le butin : %s."
LOOT_ITEM_SELF_MULTIPLE = "Vous recevez le butin : %sx%d."
LOOT_ITEM_PUSHED_SELF = "Vous recevez l'objet : %s."
LOOT_ITEM_PUSHED_SELF_MULTIPLE = "Vous recevez l'objet : %sx%d."
Enum = { CraftingReagentType = { Modifying = 0, Basic = 1, Finishing = 2 }, TooltipDataType = { Unit = 2 } }

GetRealZoneText = function() return SIM.zone end
GetZoneText = function() return SIM.zone end
GetSubZoneText = function() return "" end
GetMinimapZoneText = function() return SIM.zone end

C_Map = {}
SIM.playerMap, SIM.playerX, SIM.playerY = 1429, 0.40, 0.60
SIM.mapNames = { [1429] = "Foret d'Elwynn", [1453] = "Hurlevent", [1411] = "Durotar", [1436] = "Marche de l'Ouest" }
C_Map.GetBestMapForUnit = function() return SIM.playerMap end
C_Map.GetMapInfo = function(id) return { mapID = id, name = SIM.mapNames[id] or ("carte " .. id), mapType = 3 } end
C_Map.GetAreaInfo = function(id) return SIM.areas[id] end
C_Map.GetPlayerMapPosition = function(m)
    if m ~= SIM.playerMap or not SIM.playerX then return nil end
    return { GetXY = function() return SIM.playerX, SIM.playerY end }
end
-- position dans le monde (en m) : une carte = un rectangle 4000 x 3000 m ; deux cartes de continents differents = pas de distance
CreateVector2D = function(x, y) return { x = x, y = y } end
SIM.mapContinent = {}        -- [carte] = continent (0 par defaut)
SIM.noWorldPos = false       -- vrai = le jeu ne sait pas situer ce point (donjon, autre instance)
C_Map.GetWorldPosFromMapPos = function(map, v)
    if SIM.noWorldPos then return nil end
    return SIM.mapContinent[map] or 0, { x = v.x * 4000, y = v.y * 3000 }
end
SIM.userWaypoint = nil
C_Map.SetUserWaypoint = function(p) SIM.userWaypoint = p end
UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { map = m, x = x, y = y } end }

-- TomTom (addon facultatif) : retient les points poses ; SIM.no_tomtom() le retire
SIM.waypoints = {}
SIM.removed_waypoints = {}
-- fleche de TomTom (fonctions publiques d'un TomTom recent) : cible, direction, distance, changements de cible
SIM.tomtom = { target = nil, dist = nil, dir = 0, applied = 0 }
SIM.tomtomCallbacks = {}
-- la fleche change de cible : distance et direction inchangees, les abonnes sont prevenus
local function arrowTo(uid)
    SIM.tomtom.target = uid
    for _, fn in pairs(SIM.tomtomCallbacks.ArrowTargetChanged or {}) do fn("ArrowTargetChanged", uid) end
end
-- Comme le vrai TomTom : la fleche ne se met sur un point (crazy) qu'a sa CREATION ; si un point identique
-- (meme carte, meme position, meme titre) existe deja, on rend celui-la sans toucher a la fleche, qui reste
-- ou elle etait. Retirer le point vise vide la fleche.
TomTom = {
    AddWaypoint = function(self, m, x, y, opts)
        local title = opts and opts.title
        for i, w in ipairs(SIM.waypoints) do
            if not w.removed and w.map == m and w.x == x and w.y == y and w.title == title then return i end
        end
        table.insert(SIM.waypoints, { map = m, x = x, y = y, title = title, from = opts and opts.from })
        local uid = #SIM.waypoints
        if opts and opts.crazy then arrowTo(uid) end
        return uid
    end,
    RemoveWaypoint = function(self, uid)
        table.insert(SIM.removed_waypoints, uid)
        local w = SIM.waypoints[uid]
        if w then w.removed = true end
        if SIM.tomtom.target == uid then arrowTo(nil) end
    end,
    IsValidWaypoint = function(self, uid)
        local w = SIM.waypoints[uid]
        return w ~= nil and not w.removed
    end,
    SetCrazyArrow = function(self, uid, dist, title) arrowTo(uid) end,
}
TomTom.private = { GetCrazyArrowTarget = function() return SIM.tomtom.target end }
TomTom.RegisterCallback = function(owner, event, fn)
    SIM.tomtomCallbacks[event] = SIM.tomtomCallbacks[event] or {}
    SIM.tomtomCallbacks[event][owner] = fn
end
TomTom.GetDistanceToWaypoint = function(self, uid)
    if uid ~= nil and uid == SIM.tomtom.target then return SIM.tomtom.dist end
end
TomTom.GetDirectionToWaypoint = function(self, uid)
    if uid ~= nil and uid == SIM.tomtom.target and SIM.tomtom.dist then return SIM.tomtom.dir end
end
TomTom.GetSpriteRotateTexCoordsResolver = function(self, texW, texH, fw, fh, cols, rows)
    local n = cols * rows
    return function(angle)
        local cell = math.floor(angle / (2 * math.pi) * n + 0.5) % n
        local c, r = cell % cols, math.floor(cell / cols)
        return c * fw / texW, (c + 1) * fw / texW, r * fh / texH, (r + 1) * fh / texH
    end
end
TomTom.ShowHideCrazyArrow = function() SIM.tomtom.applied = SIM.tomtom.applied + 1 end
TomTom.db = { profile = { arrow = { arrival = 15 } } }
-- TomTom vise un point : uid, distance (m du jeu), direction (radians, 0 = nord, sens inverse des aiguilles)
function SIM.tomtom_target(uid, dist, dir)
    SIM.tomtom.dist, SIM.tomtom.dir = dist, dir or 0
    arrowTo(uid)
end
-- orientation du personnage et zoom de la camera
SIM.facing, SIM.zoom = 0, 15
GetPlayerFacing = function() return SIM.facing end
GetCameraZoom = function() return SIM.zoom end
-- mort : SIM.ghost = vrai quand le joueur est fantome ; SIM.corpse = { carte, x, y } ou nil (esprit pas libere)
SIM.ghost, SIM.corpse = false, nil
UnitIsGhost = function() return SIM.ghost end
C_DeathInfo = {
    GetCorpseMapPosition = function(map)
        if SIM.corpse and SIM.corpse[1] == map then
            return { x = SIM.corpse[2], y = SIM.corpse[3] }
        end
    end,
}
function SIM.no_tomtom() TomTom = nil end
function SIM.last_waypoint() return SIM.waypoints[#SIM.waypoints] end

-- module de zones de Questie (zone de la base -> carte ; entrees de donjon)
SIM.areaToMap = { [12] = 1429, [1519] = 1453, [14] = 1411, [40] = 1436 }
SIM.dungeons = {}       -- [areaId de donjon] = { {areaId, x, y}, ... }
QuestieLoader = { ImportModule = function(self, name)
    if name == "ZoneDB" then
        return {
            GetUiMapIdByAreaId = function(z, a) return SIM.areaToMap[a] end,
            GetDungeonLocation = function(z, a) return SIM.dungeons[a] end,
        }
    end
end }

C_AddOns = {}
C_AddOns.IsAddOnLoaded = function(n) return SIM.addons[n] == true end
C_AddOns.GetAddOnMetadata = function(n, field) if field == "Version" then return "test" end end
GetAddOnMetadata = C_AddOns.GetAddOnMetadata

------------------------------------------------------------------ quetes
C_QuestLog = {}
local function questById(id)
    for i, q in ipairs(SIM.quests) do if q.id == id then return q, i end end
end
C_QuestLog.GetNumQuestLogEntries = function() return #SIM.quests end
C_QuestLog.GetInfo = function(i)
    local q = SIM.quests[i]
    if not q then return nil end
    if q.header then return { title = q.header, isHeader = true } end
    return { title = q.title, questID = q.id, isHeader = false, isHidden = false, level = q.level or 20 }
end
C_QuestLog.ReadyForTurnIn = function(id) local q = questById(id) return q and q.ready or false end
C_QuestLog.IsComplete = C_QuestLog.ReadyForTurnIn
C_QuestLog.GetLogIndexForQuestID = function(id) local _, i = questById(id) return i end
C_QuestLog.GetTitleForQuestID = function(id) local q = questById(id) return q and q.title end
C_QuestLog.GetQuestsOnMap = function() return {} end
SIM.questPoints = {}     -- [questID] = { map, x, y } : lieu de la quete pour le parcours
C_QuestLog.GetNextWaypoint = function(id)
    local p = SIM.questPoints[id]
    if p then return p[1], p[2], p[3] end
end
SIM.questDistSq = {}     -- [questID] = distance au carre (comme le jeu, pour les quetes de la zone courante)
C_QuestLog.GetDistanceSqToQuest = function(id) return SIM.questDistSq[id] end
C_QuestLog.GetQuestObjectives = function(id)
    local q = questById(id)
    return q and q.objectives or {}
end
C_QuestLog.IsOnQuest = function(id) return questById(id) ~= nil end
C_QuestLog.SetSelectedQuest = function(id) SIM.selectedQuest = id end
C_QuestLog.GetSelectedQuest = function() return SIM.selectedQuest end
-- abandon : la quete selectionnee quitte le journal (SIM.refuseAbandon[id] = le serveur la garde)
SIM.refuseAbandon = {}
C_QuestLog.CanAbandonQuest = function(id) return questById(id) ~= nil end
C_QuestLog.SetAbandonQuest = function() SIM.abandonArmed = SIM.selectedQuest end
C_QuestLog.AbandonQuest = function()
    local id = SIM.abandonArmed
    SIM.abandonArmed = nil
    local q, i = questById(id)
    if q and not SIM.refuseAbandon[id] then table.remove(SIM.quests, i) end
end
-- fenetres de confirmation du jeu : SIM.popup = nom de la derniere ouverte
StaticPopupDialogs = {}
YES, NO = "Oui", "Non"
StaticPopup_Show = function(name) SIM.popup = name return {} end
function SIM.accept_popup()
    local d = StaticPopupDialogs[SIM.popup]
    SIM.popup = nil
    if d and d.OnAccept then d.OnAccept() end
end
C_SuperTrack = {}
C_SuperTrack.GetSuperTrackedQuestID = function() return SIM.superTracked end
C_SuperTrack.SetSuperTrackedQuestID = function(id) SIM.superTracked = id end
GetTitleText = function() return "Une quete de test" end
GetQuestText = function() return "Il faut aider le village." end
GetObjectiveText = function() return "Tuer 5 loups." end
-- comme le jeu (cas le pire) : le texte rendu est celui de la quete SELECTIONNEE dans le journal,
-- quel que soit l'index donne. Une quete avec desc= / objText= rend son propre texte.
GetQuestLogQuestText = function(i)
    local q = questById(SIM.selectedQuest)
    if q and q.desc then return q.desc, q.objText or "" end
    return "Description", "Tuer 5 loups."
end

------------------------------------------------------------------ maitre de classe, vendeur, objets, metiers
-- fenetre du maitre : comme dans le jeu, la liste ne montre que les types coches dans les filtres
-- (par defaut, les sorts deja appris sont masques). Changer un filtre declenche TRAINER_UPDATE.
-- Comme sur Forever (vu le 19/12) : la liste ne suit un changement de filtre qu'un peu APRES (au
-- TRAINER_UPDATE qui suit), pas tout de suite. trainerShown = filtres appliques a la liste.
SIM.trainerFilter = { available = true, unavailable = true, used = false }
SIM.trainerShown = { available = true, unavailable = true, used = false }
local function trainerVisible()
    local out = {}
    for _, s in ipairs(SIM.trainer) do
        if SIM.trainerShown[s.state or "available"] then table.insert(out, s) end
    end
    return out
end
GetNumTrainerServices = function() return #trainerVisible() end
GetTrainerServiceInfo = function(i)
    local s = trainerVisible()[i]
    if s then return s.name, s.rank or "", s.state or "available" end
end
SIM.tradeskillTrainer = false   -- vrai = maitre de metier (cuisine, secourisme...)
IsTradeskillTrainer = function() return SIM.tradeskillTrainer and 1 or nil end
GetTrainerServiceLevelReq = function(i) local s = trainerVisible()[i] return s and s.level or 1 end
GetTrainerServiceCost = function(i) local s = trainerVisible()[i] return s and s.cost or 0 end
GetTrainerServiceTypeFilter = function(ty) return SIM.trainerFilter[ty] and 1 or nil end
SetTrainerServiceTypeFilter = function(ty, on)
    SIM.trainerFilter[ty] = (on == 1 or on == true)
    C_Timer.After(0, function()
        for k, v in pairs(SIM.trainerFilter) do SIM.trainerShown[k] = v end
        SIM.fire("TRAINER_UPDATE")
    end)
end

GetMerchantNumItems = function() return #SIM.merchant end
GetMerchantItemLink = function(i)
    local id = SIM.merchant[i]
    if not id then return nil end
    local it = SIM.items[id] or {}
    return "|cffffffff|Hitem:" .. id .. "::::::::20:::::|h[" .. (it.name or ("objet " .. id)) .. "]|h|r"
end

C_Item = {}
C_Item.GetItemCount = function(id) return SIM.bags[id] or 0 end
GetItemCount = C_Item.GetItemCount
C_Item.GetItemNameByID = function(id) return SIM.items[id] and SIM.items[id].name end
C_Item.GetItemIconByID = function(id) return 134400 end
-- SIM.itemClass[numero] = classe d'objet (2 : arme, 4 : armure/bouclier)
C_Item.GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, (SIM.itemClass or {})[id] or 2 end
SIM.itemLoads = {}       -- objets que l'addon a demandes au serveur
C_Item.RequestLoadItemDataByID = function(id) SIM.itemLoads[id] = true end
GetItemInfo = function(link)
    local id = type(link) == "number" and link or tonumber(tostring(link):match("item:(%d+)"))
    local it = id and SIM.items[id]
    if it then return it.name, link, it.quality or 1, it.ilvl, nil, nil, it.subName, it.stack, it.loc, nil, it.price or 0, it.class, it.sub end
end
C_Item.GetItemInfo = GetItemInfo
-- comme sur WoW Forever (1.60.1, vu en jeu le 19/12) : plus de GetItemInfo en fonction globale
GetItemInfo = nil

-- sacs et marchand
C_Container = {}
-- SIM.bagSize[sac] : cases d'un sac posé (16 par défaut) ; 0 = emplacement vide
SIM.bagSize = {}
C_Container.GetContainerNumSlots = function(bag)
    if SIM.bagSize[bag] then return SIM.bagSize[bag] end
    return SIM.slots[bag] and 16 or 0
end
C_Container.ContainerIDToInventoryID = function(bag) return 30 + bag end
-- curseur : un objet pris dans un sac ; PutItemInBag le pose comme sac (l'ancien sac va à sa place)
SIM.cursor_item = nil
-- objet en main + clic sur une case : posé (case libre), combiné (même objet, jusqu'à la pile pleine :
-- le reste reste à sa place) ou échangé. SIM.noMerge[numero] : le jeu refuse de combiner (autre royaume).
SIM.noMerge = {}
SIM.refuseBag = {}       -- [sac] = true : le jeu refuse d'y poser un objet (« ne peut pas aller dans ce sac »)
C_Container.PickupContainerItem = function(bag, slot)
    local info = SIM.slots[bag] and SIM.slots[bag][slot]
    local c = SIM.cursor_item
    if not c then
        if info then SIM.cursor_item = { bag = bag, slot = slot, info = info } end
        return
    end
    SIM.cursor_item = nil
    if c.bag == bag and c.slot == slot then return end
    SIM.slots[bag] = SIM.slots[bag] or {}
    if not info then
        if SIM.refuseBag[bag] then SIM.cursor_item = c return end
        SIM.slots[bag][slot] = c.info
        SIM.slots[c.bag][c.slot] = nil
    elseif info.itemID == c.info.itemID then
        if SIM.noMerge[info.itemID] then return end
        local max = (SIM.items[info.itemID] or {}).stack or 1
        local n = math.min(max - (info.stackCount or 1), c.info.stackCount or 1)
        if n <= 0 then return end
        info.stackCount = (info.stackCount or 1) + n
        c.info.stackCount = (c.info.stackCount or 1) - n
        if c.info.stackCount <= 0 then SIM.slots[c.bag][c.slot] = nil end
    else
        SIM.slots[bag][slot], SIM.slots[c.bag][c.slot] = c.info, info
    end
end
CursorHasItem = function() return SIM.cursor_item ~= nil end
SIM.equippedBag = {}     -- sac -> numéro de l'objet sac posé là
PutItemInBag = function(inv)
    local c, target = SIM.cursor_item, inv - 30
    if not c then return end
    local it = SIM.items[c.info.itemID]
    if not (it and it.bagSize) then return end       -- pas un sac : le jeu refuse, l'objet reste en main
    SIM.cursor_item = nil
    local old = SIM.equippedBag[target]
    SIM.slots[c.bag][c.slot] = old and { itemID = old, stackCount = 1, quality = 1,
        hyperlink = "|Hitem:" .. old .. "|h[" .. SIM.items[old].name .. "]|h" } or nil
    SIM.equippedBag[target] = c.info.itemID
    SIM.bagSize[target] = it.bagSize
    SIM.slots[target] = SIM.slots[target] or {}
    SIM.bagSwaps = (SIM.bagSwaps or 0) + 1
end
-- un sac dans les sacs : SIM.bag_bag(sac, case, numero, nom, cases)
function SIM.bag_bag(bag, slot, id, name, size)
    SIM.items[id] = { name = name, quality = 1, price = 10, class = 1, sub = 0, subName = "Sac", bagSize = size }
    SIM.slots[bag] = SIM.slots[bag] or {}
    SIM.slots[bag][slot] = { itemID = id, stackCount = 1, quality = 1, hyperlink = "|Hitem:" .. id .. "|h[" .. name .. "]|h" }
end
C_TooltipInfo = C_TooltipInfo or {}
C_TooltipInfo.GetBagItem = function(bag, slot)
    local info = SIM.slots[bag] and SIM.slots[bag][slot]
    local it = info and SIM.items[info.itemID]
    if not it then return nil end
    local lines = { { leftText = it.name } }
    if it.bagSize then lines[#lines + 1] = { leftText = "Sac de " .. it.bagSize .. " emplacements" } end
    return { lines = lines }
end
C_Container.GetContainerItemInfo = function(bag, slot) return SIM.slots[bag] and SIM.slots[bag][slot] end
C_Container.UseContainerItem = function(bag, slot)
    local info = SIM.slots[bag] and SIM.slots[bag][slot]
    if not info then return end
    SIM.slots[bag][slot] = nil
    table.insert(SIM.sold, info.itemID)
    SIM.player.money = SIM.player.money + (SIM.items[info.itemID].price or 0) * (info.stackCount or 1)
end
-- une pièce d'équipement : SIM.gear_item(sac, case, numero, { name, quality, price, ilvl, loc, class, sub, bound })
function SIM.gear_item(bag, slot, id, g)
    SIM.items[id] = { name = g.name or ("objet " .. id), quality = g.quality or 2, price = g.price or 100,
                      ilvl = g.ilvl, loc = g.loc, class = g.class, sub = g.sub }
    SIM.slots[bag] = SIM.slots[bag] or {}
    SIM.slots[bag][slot] = { itemID = id, stackCount = 1, quality = g.quality or 2, isBound = g.bound ~= false,
                             hyperlink = "|cff1eff00|Hitem:" .. id .. "|h[" .. (g.name or id) .. "]|h|r",
                             hasNoValue = (g.price or 100) == 0 }
end
-- range un objet dans un sac : SIM.bag_item(sac, case, numero, nom, qualite, prix, nombre)
function SIM.bag_item(bag, slot, id, name, quality, price, count)
    SIM.items[id] = { name = name, quality = quality, price = price }
    SIM.slots[bag] = SIM.slots[bag] or {}
    SIM.slots[bag][slot] = { itemID = id, stackCount = count or 1, quality = quality, hasNoValue = (price or 0) == 0 }
end
C_Container.SortBags = function() SIM.sorted = (SIM.sorted or 0) + 1 end
-- sacs du jeu : SIM.openBags[sac] = true quand le jeu le tient ouvert ; leurs cadres ContainerFrame1..6
SIM.openBags = {}
for i = 1, 6 do SIM.NewRegion("Frame", "ContainerFrame" .. i, UIParent)._shown = false end
ContainerFrameCombinedBags = SIM.NewRegion("Frame", "ContainerFrameCombinedBags", UIParent)
ContainerFrameCombinedBags._shown = false
IsBagOpen = function(bag) return SIM.openBags[bag] and 1 or nil end
local function AnyOpen() for b = 0, 4 do if SIM.openBags[b] then return true end end return false end
OpenAllBags = function() for b = 0, 4 do SIM.openBags[b] = true end end
CloseAllBags = function() SIM.openBags = {} end
ToggleAllBags = function() if AnyOpen() then CloseAllBags() else OpenAllBags() end end
OpenBackpack = function() SIM.openBags[0] = true end
CloseBackpack = function() SIM.openBags[0] = nil end
ToggleBackpack = function() SIM.openBags[0] = (not SIM.openBags[0]) or nil end
-- boîte aux lettres : SIM.mail = { {sender=, money=, cod=, items={id, ...}} }
SIM.mail = {}
GetInboxNumItems = function() return #SIM.mail, #SIM.mail end
GetInboxHeaderInfo = function(i)
    local m = SIM.mail[i]
    if not m then return end
    return nil, nil, m.sender or "PNJ", m.subject or "", m.money or 0, m.cod or 0, 30, #(m.items or {}), false, false,
        false, true, m.gm or false
end
GetInboxItem = function(i, slot)
    local m = SIM.mail[i]
    local id = m and m.items and m.items[slot]
    if id then return "objet " .. id, id, 134400, 1 end
end
local function MailEmpty(i)
    local m = SIM.mail[i]
    if m and (m.money or 0) == 0 and #(m.items or {}) == 0 and not m.text then table.remove(SIM.mail, i) end
end
TakeInboxMoney = function(i)
    local m = SIM.mail[i]
    if not m then return end
    SIM.player.money = SIM.player.money + (m.money or 0)
    m.money = 0
    MailEmpty(i)
end
TakeInboxItem = function(i, slot)
    local m = SIM.mail[i]
    if not (m and m.items and m.items[slot]) then return end
    if (m.cod or 0) > 0 then error("objet contre remboursement pris") end
    SIM.taken = SIM.taken or {}
    table.insert(SIM.taken, table.remove(m.items, slot))
    MailEmpty(i)
end
-- buffs du joueur, par nom : SIM.auras[nom] = true ; SIM.aurasSecret = true : le jeu refuse la lecture
SIM.auras = {}
C_UnitAuras = {}
C_UnitAuras.GetAuraDataBySpellName = function(unit, name)
    if SIM.aurasSecret then error("Auras cannot be accessed when secret") end
    if unit == "player" and SIM.auras[name] then return { name = name } end
end
IsMounted = function() return SIM.mounted == true end
UnitIsDeadOrGhost = function() return SIM.dead == true end
UnitOnTaxi = function() return false end
UnitClassification = function(u)
    local m = SIM.units[u]
    if m then return m.class or "normal" end
    return "normal"
end
CanMerchantRepair = function() return SIM.merchantRepairs end
GetRepairAllCost = function() return SIM.repairCost, SIM.repairCost > 0 end
RepairAllItems = function(guild)
    if guild then error("reparation avec la banque de guilde") end
    SIM.player.money = SIM.player.money - SIM.repairCost
    SIM.repaired, SIM.repairCost = SIM.repaired + SIM.repairCost, 0
end

C_TradeSkillUI = {}
C_TradeSkillUI.GetRecipeSchematic = function(rid) return SIM.recipes[rid] end

------------------------------------------------------------------ cadres du jeu
UIParent = SIM.NewRegion("Frame", "UIParent")
UIParent._w, UIParent._h, UIParent._left, UIParent._top = 1920, 1080, 0, 1080     -- l'ecran : 1920 x 1080, coin bas gauche = 0,0
WorldFrame = SIM.NewRegion("Frame", "WorldFrame")
for i = 1, 6 do _G["ContainerFrame" .. i]._parent = UIParent end       -- les sacs du jeu
ContainerFrameCombinedBags._parent = UIParent
MailFrame = SIM.NewRegion("Frame", "MailFrame", UIParent)
InboxFrame = SIM.NewRegion("Frame", "InboxFrame", MailFrame)
-- minicarte ronde de 140 x 140 en haut a droite (centre en 1830, 990) ; position de la souris
Minimap = SIM.NewRegion("Frame", "Minimap", UIParent)
Minimap._w, Minimap._h, Minimap._left, Minimap._top = 140, 140, 1760, 1060
SIM.cursor = { 0, 0 }
GetCursorPosition = function() return SIM.cursor[1], SIM.cursor[2] end
DEFAULT_CHAT_FRAME = SIM.NewRegion("ScrollingMessageFrame", "ChatFrame1")
DEFAULT_CHAT_FRAME.AddMessage = function(self, m) table.insert(SIM.printed, m) end
-- deux autres fenetres de tchat (la 2 cachee, comme un onglet pas selectionne) et leurs onglets
ChatFrame1 = DEFAULT_CHAT_FRAME
ChatFrame2 = SIM.NewRegion("ScrollingMessageFrame", "ChatFrame2")
ChatFrame2._shown = false
ChatFrame3 = SIM.NewRegion("ScrollingMessageFrame", "ChatFrame3")
ChatFrame1Tab = SIM.NewRegion("Button", "ChatFrame1Tab")
ChatFrame2Tab = SIM.NewRegion("Button", "ChatFrame2Tab")
GameTooltip = SIM.NewRegion("GameTooltip", "GameTooltip")
SIM.tooltip = {}                 -- lignes de la derniere infobulle affichee
GameTooltip.SetOwner = function() SIM.tooltip = {} end
GameTooltip.AddLine = function(_, t) table.insert(SIM.tooltip, tostring(t)) end
GameTooltip.AddDoubleLine = function(_, a, b) table.insert(SIM.tooltip, tostring(a) .. " | " .. tostring(b)) end
-- infobulles du jeu moderne : les addons s'abonnent par type (unite, objet...) et completent l'infobulle
SIM.tooltipPostCalls = {}
TooltipDataProcessor = {
    AddTooltipPostCall = function(kind, fn)
        SIM.tooltipPostCalls[kind] = SIM.tooltipPostCalls[kind] or {}
        table.insert(SIM.tooltipPostCalls[kind], fn)
    end,
}
GameTooltip.GetUnit = function(self) return UnitName(self._unit), self._unit end
-- la souris passe sur une unite : renvoie le texte de l'infobulle
function SIM.hover_unit(unit)
    GameTooltip:SetOwner()
    GameTooltip._unit = unit
    GameTooltip:AddLine(UnitName(unit) or "?")
    for _, fn in ipairs(SIM.tooltipPostCalls[Enum.TooltipDataType.Unit] or {}) do fn(GameTooltip, {}) end
    GameTooltip._unit = nil
    return table.concat(SIM.tooltip, "\n")
end
QuestFrame = SIM.NewRegion("Frame", "QuestFrame")
QuestFrame._shown = false    -- comme le jeu : fermee tant qu'on ne parle pas a un PNJ
QuestFrameDetailPanel = SIM.NewRegion("Frame", "QuestFrameDetailPanel")
QuestDetailScrollFrame = SIM.NewRegion("ScrollFrame", "QuestDetailScrollFrame")
QuestInfoDescriptionText = SIM.NewRegion("FontString", "QuestInfoDescriptionText")
QuestInfoObjectivesText = SIM.NewRegion("FontString", "QuestInfoObjectivesText")
QuestInfoTitleHeader = SIM.NewRegion("FontString", "QuestInfoTitleHeader")
QuestInfoRewardText = SIM.NewRegion("FontString", "QuestInfoRewardText")
QuestProgressText = SIM.NewRegion("FontString", "QuestProgressText")
QuestFrameGreetingPanel = SIM.NewRegion("Frame", "QuestFrameGreetingPanel")
GameFontNormal, GameFontHighlight, GameFontNormalSmall, GameFontHighlightSmall = {}, {}, {}, {}
GameFontNormalLarge, GameFontHighlightLarge, ChatFontNormal = {}, {}, {}

function SIM.open_professions()
    if not ProfessionsFrame then ProfessionsFrame = SIM.NewRegion("Frame", "ProfessionsFrame", UIParent) end
    ProfessionsFrame._shown = true
    return ProfessionsFrame
end
function SIM.close_professions()
    if ProfessionsFrame then ProfessionsFrame:Hide() end
end
function SIM.select_recipe(rid)
    EventRegistry:TriggerEvent("ProfessionsRecipeListMixin.Event.OnRecipeSelected", { recipeID = rid })
end

------------------------------------------------------------------ talents (systeme moderne C_Traits)
-- Comme WoW Forever : les trois branches classiques cote a cote, dans un seul arbre (SIM.talentTrees = 1),
-- ou un arbre par branche (3). Nœud n -> entree n*10 -> definition n*100 -> numero de sort.
local function talentByNode(id)
    for _, t in ipairs(SIM.talents) do if t.node == id then return t end end
end
C_ClassTalents = { GetActiveConfigID = function() return 7 end }
C_Traits = {}
C_Traits.GetConfigInfo = function(id)
    if SIM.talentTrees == 3 then return { treeIDs = { 101, 102, 103 } } end
    return { treeIDs = { 100 } }
end
C_Traits.GetTreeNodes = function(treeID)
    local out = {}
    for _, t in ipairs(SIM.talents) do
        if SIM.talentTrees ~= 3 or 100 + (t.tree or 1) == treeID then table.insert(out, t.node) end
    end
    return out
end
C_Traits.GetNodeInfo = function(cfg, nodeID)
    local t = talentByNode(nodeID)
    if not t then return { ID = 0, maxRanks = 0 } end
    local edges = {}         -- t.unlocks = { nœuds } : les flèches de l'arbre (ce talent en débloque d'autres)
    for _, target in ipairs(t.unlocks or {}) do edges[#edges + 1] = { targetNode = target, type = 2, visualStyle = 1, isActive = true } end
    return { ID = nodeID, posX = t.x, posY = t.y, maxRanks = t.max, currentRank = t.rank or 0, ranksPurchased = t.rank or 0,
             activeEntry = { entryID = nodeID * 10 }, entryIDs = { nodeID * 10 }, isVisible = true, visibleEdges = edges }
end
C_Traits.GetEntryInfo = function(cfg, entryID) return { definitionID = entryID * 10 } end
C_Traits.GetDefinitionInfo = function(defID)
    local t = talentByNode(defID / 100)
    return { spellID = t and t.spell }
end
C_Traits.GetTreeCurrencyInfo = function() return { { quantity = SIM.talentPoints } } end
C_Spell = {}
C_Spell.GetSpellName = function(id) return SIM.spellNames[id] end
C_Spell.GetSpellTexture = function(id) return 100000 + id end
C_Spell.GetSpellSubtext = function(id) return SIM.subtexts and SIM.subtexts[id] end     -- « Rang 3 »

-- le joueur place un point dans un talent (comme un clic dans la fenetre des talents)
function SIM.learn_talent(spell)
    for _, t in ipairs(SIM.talents) do
        if t.spell == spell then t.rank = (t.rank or 0) + 1 end
    end
    SIM.talentPoints = math.max(0, SIM.talentPoints - 1)
    SIM.fire("TRAIT_NODE_CHANGED")
    SIM.fire("TRAIT_CONFIG_UPDATED", 7)
end

-- le joueur retire un point (annulation, ou maître de classe pour tout réinitialiser)
function SIM.unlearn_talent(spell)
    for _, t in ipairs(SIM.talents) do
        if t.spell == spell and (t.rank or 0) > 0 then t.rank = t.rank - 1 end
    end
    SIM.talentPoints = SIM.talentPoints + 1
    SIM.fire("TRAIT_NODE_CHANGED")
    SIM.fire("TRAIT_CONFIG_UPDATED", 7)
end

-- fenetre des talents (chargee a la demande, comme celle de Blizzard) : un bouton par nœud
SIM.talentButtons = {}
function SIM.open_talents()
    if not PlayerSpellsFrame then
        PlayerSpellsFrame = SIM.NewRegion("Frame", "PlayerSpellsFrame", UIParent)
        PlayerSpellsFrame._shown = false
        local tf = SIM.NewRegion("Frame", nil, PlayerSpellsFrame)
        PlayerSpellsFrame.TalentsFrame = tf
        tf.GetTalentButtonByNodeID = function(self, nodeID)
            if not SIM.talentButtons[nodeID] then
                local b = SIM.NewRegion("Button", nil, tf)
                b.nodeID = nodeID
                SIM.talentButtons[nodeID] = b
            end
            return SIM.talentButtons[nodeID]
        end
        SIM.fire("ADDON_LOADED", "Blizzard_PlayerSpells")
    end
    PlayerSpellsFrame._shown = true
    local fn = PlayerSpellsFrame._scripts.OnShow
    if fn then fn(PlayerSpellsFrame) end
end
function SIM.close_talents() PlayerSpellsFrame:Hide() end
-- cadre vert de ChillQuest : visible ?, numero du nœud du bouton encadre, texte
function SIM.talent_glow()
    local g = ChillQuestGuideGlow
    local p = g._points and g._points[1]
    local btn = p and p[2]
    return g:IsShown() == true, btn and btn.nodeID, g.text._text
end

------------------------------------------------------------------ chargement de l'addon
-- comme le jeu : chaque fichier de ChillQuest.toc, dans l'ordre, recoit le nom de l'addon et la MEME table
function SIM.load_addon(paths)
    if type(paths) == "string" then paths = { paths } end
    local ns = {}
    for i = 1, #paths do
        local chunk, err = loadfile(paths[i])
        if not chunk then error(err) end
        chunk("ChillQuest", ns)
    end
    SIM.ns = ns
end

-- texte de tous les messages affiches par l'addon (tchat + bande flottante)
function SIM.output()
    return table.concat(SIM.printed, "\n")
end
-- erreurs interceptees par safe() de l'addon (message en francais ou en anglais)
function SIM.errors()
    local out = {}
    for _, m in ipairs(SIM.printed) do
        if m:find("erreur (", 1, true) or m:find("error (", 1, true) then table.insert(out, m) end
    end
    return table.concat(out, "\n")
end
function SIM.clear_output() SIM.printed = {} SIM.feed = {} end

-- sauvegarde -> texte Lua (comme le fichier SavedVariables du jeu), pour simuler un /reload
function SIM.serialize(v)
    local t = type(v)
    if t == "table" then
        local parts = {}
        for k, x in pairs(v) do
            local key = type(k) == "string" and string.format("[%q]", k) or ("[" .. tostring(k) .. "]")
            if type(x) ~= "function" then table.insert(parts, key .. "=" .. SIM.serialize(x)) end
        end
        return "{" .. table.concat(parts, ",") .. "}"
    elseif t == "string" then
        return string.format("%q", v)
    elseif t == "number" or t == "boolean" then
        return tostring(v)
    end
    return "nil"
end

-- clic sur un bouton de l'addon, retrouve par le texte de son libelle (champ .txt)
-- (libelle identique d'abord, sinon libelle qui le contient)
function SIM.click(label)
    for pass = 1, 2 do
        for _, f in ipairs(frames) do
            local t = rawget(f, "txt")
            local s = t and t._text
            if type(s) == "string" and f._scripts.OnClick
                and ((pass == 1 and s == label) or (pass == 2 and s:find(label, 1, true))) then
                f._scripts.OnClick(f, "LeftButton")
                return true
            end
        end
    end
    error("bouton introuvable : " .. label)
end

-- cadre dont l'icone (champ .icon) utilise cette texture : renvoie visible?, texte du libelle
function SIM.icon_button(texture_part)
    for _, f in ipairs(frames) do
        local ic = rawget(f, "icon")
        if ic and type(ic._texture) == "string" and ic._texture:find(texture_part, 1, true) then
            local t = rawget(f, "txt")
            return f:IsShown(), t and t._text
        end
    end
end

-- un tour d'affichage : appelle le script OnUpdate de chaque cadre VISIBLE (el secondes ecoulees).
-- Comme le jeu : un cadre cache (ou dont un parent est cache) ne recoit pas OnUpdate.
SIM.onupdateCalls = 0
function SIM.onupdate(el)
    for _, f in ipairs(frames) do
        local fn = f._scripts and f._scripts.OnUpdate
        if fn and f:IsVisible() then
            SIM.onupdateCalls = SIM.onupdateCalls + 1
            fn(f, el or 0.3)
        end
    end
end

-- noms des cadres qui recoivent OnUpdate en ce moment (ce qui "tourne" a chaque image)
function SIM.active_onupdate()
    local out = {}
    for _, f in ipairs(frames) do
        if f._scripts and f._scripts.OnUpdate and f:IsVisible() then out[#out + 1] = f._name or "?" end
    end
    return table.concat(out, ",")
end

-- plaques de nom : comme le jeu, une plaque (cadre de base) avec la plaque de Blizzard dedans
-- (UnitFrame.healthBar) ; elles sont recyclees (SIM.add_plate(unite, infos, plaque_reutilisee))
C_NamePlate = {}
C_NamePlate.GetNamePlateForUnit = function(u) return SIM.plates[u] end
C_NamePlate.GetNamePlates = function()
    local out = {}
    for _, p in pairs(SIM.plates) do table.insert(out, p) end
    return out
end
function SIM.add_plate(unit, info, plate)
    SIM.units[unit] = info
    if not plate then
        plate = SIM.NewRegion("Frame", nil, WorldFrame)
        plate.UnitFrame = SIM.NewRegion("Frame", nil, plate)
        plate.UnitFrame.healthBar = SIM.NewRegion("StatusBar", nil, plate.UnitFrame)
    end
    plate.namePlateUnitToken = unit
    SIM.plates[unit] = plate
    SIM.fire("NAME_PLATE_UNIT_ADDED", unit)
    return plate
end
function SIM.remove_plate(unit)
    SIM.fire("NAME_PLATE_UNIT_REMOVED", unit)
    local p = SIM.plates[unit]
    SIM.plates[unit] = nil
    SIM.units[unit] = nil
    return p
end
-- le cadre de ChillQuest sur une plaque : visible ?, texte a cote, transparence
function SIM.plate_mark(unit, plate)
    plate = plate or SIM.plates[unit]
    for _, f in ipairs(frames) do
        if f._parent == plate and rawget(f, "edges") then
            return f:IsShown() == true, f.text._text, f:GetAlpha()
        end
    end
    return false
end
-- le grand « ! » au-dessus de la tete et les animations : texture du « ! », cadre qui pulse ?, « ! » qui flotte ?
function SIM.plate_anim(unit)
    local plate = SIM.plates[unit]
    for _, f in ipairs(frames) do
        if f._parent == plate and rawget(f, "edges") then
            return f.icon._texture, f.pulse:IsPlaying(), f.bob:IsPlaying()
        end
    end
end

-- le joueur cible un ennemi (ou plus rien : nil), comme dans le jeu : PLAYER_TARGET_CHANGED
function SIM.target(enemy)
    SIM.enemy = enemy
    SIM.fire("PLAYER_TARGET_CHANGED")
end

-- UnitPosition : par defaut le client ne donne pas la position d'un ennemi (SIM.unitPos vide)
SIM.unitPos = {}             -- [unite] = { x, y } en m, si le client la donnait
UnitPosition = function(u)
    local p = SIM.unitPos[u]
    if p then return p[2], p[1], 0, 1 end
end

-- ennemi cible a une distance donnee : IsItemInRange repond "a portee" si l'objet porte assez loin
SIM.enemy = nil              -- { name = , dist = metres } ou nil (pas de cible)
SIM.rangeItems = { [37727] = 5, [34368] = 8, [32321] = 10, [33069] = 15, [10645] = 20, [24268] = 25,
                   [835] = 30, [24269] = 35, [28767] = 40, [23836] = 45, [32825] = 60, [35278] = 80 }
-- deplace le joueur (UnitPosition) ; si l'ennemi a une position (SIM.enemy.pos), sa distance en decoule
function SIM.move_player(x, y)
    SIM.unitPos.player = { x, y }
    local e = SIM.enemy
    if e and e.pos then e.dist = math.sqrt((x - e.pos[1]) ^ 2 + (y - e.pos[2]) ^ 2) end
end

C_Item.IsItemInRange = function(id, unit)
    local r = SIM.rangeItems[id]
    if not (SIM.enemy and r) then return nil end
    return SIM.enemy.dist <= r
end

-- livre de sorts du joueur (API de la version vanilla) : SIM.spells = { {id=, name=, range=, harmful=} }
SIM.spells = {}
-- deux onglets comme le jeu : « Général » (vide ici), puis celui de la classe ; s.rank = « Rang 2 »,
-- s.passive = sort passif
GetNumSpellTabs = function() return 2 end
GetSpellTabInfo = function(i)
    if i == 1 then return "General", nil, 0, 0 end
    if i == 2 then return "Classe", nil, 0, #SIM.spells end
end
GetSpellBookItemInfo = function(j) local s = SIM.spells[j] if s then return "SPELL", s.id end end
GetSpellBookItemName = function(j) local s = SIM.spells[j] if s then return s.name, s.rank end end
IsPassiveSpell = function(id)
    for _, s in ipairs(SIM.spells) do if s.id == id then return s.passive == true end end
    return false
end
-- barres d'action : SIM.actions[case] = { "spell", id } ou { "macro", numero }
SIM.actions = {}
GetActionInfo = function(slot) local a = SIM.actions[slot] if a then return a[1], a[2] end end
GetMacroSpell = function(i) return SIM.macroSpells and SIM.macroSpells[i] end
SIM.cursor_spell = nil
PickupSpell = function(id) if SIM.combat then error("ADDON_ACTION_BLOCKED : PickupSpell en combat") end SIM.cursor_spell = id end
PlaceAction = function(slot)
    if SIM.combat then error("ADDON_ACTION_BLOCKED : PlaceAction en combat") end
    if SIM.cursor_spell then SIM.actions[slot] = { "spell", SIM.cursor_spell } SIM.cursor_spell = nil end
end
ClearCursor = function() SIM.cursor_spell = nil SIM.cursor_item = nil end
-- enchantement d'arme : SIM.weapon = { main = secondes ou nil, off = secondes ou nil }
SIM.weapon = {}
GetWeaponEnchantInfo = function()
    local m, o = SIM.weapon.main, SIM.weapon.off
    return m ~= nil, m and m * 1000 or 0, 0, m and 1 or nil, o ~= nil, o and o * 1000 or 0, 0, o and 1 or nil
end
GetSpellInfo = function(id)
    for _, s in ipairs(SIM.spells) do
        if s.id == id then return s.name, nil, 136243, 0, 0, s.range, s.id end
    end
end
IsSpellInRange = function(name, unit)
    for _, s in ipairs(SIM.spells) do
        if s.name == name then
            if not (s.harmful and SIM.enemy) then return nil end       -- sort d'ami sur un ennemi : pas de reponse
            return SIM.enemy.dist <= s.range and 1 or 0
        end
    end
end
-- distances d'interaction (duel 9,9 / echange 11,11 / suivre 28) : SIM.interact = vrai pour qu'elles repondent
SIM.interact = false
CheckInteractDistance = function(unit, idx)
    if not (SIM.interact and SIM.enemy) then return nil end
    local r = ({ [3] = 9.9, [2] = 11.11, [4] = 28 })[idx]
    if not r then return nil end
    return SIM.enemy.dist <= r
end

-- raccourcis : ceux du joueur (SIM.keyBindings[touche] = action) et les prioritaires des addons
SIM.keyBindings = {}
SIM.overrides = {}           -- [proprietaire] = { [touche] = action }
SIM.stateDrivers = {}        -- [cadre] = { [etat] = condition }
GetBindingAction = function(key)
    for _, list in pairs(SIM.overrides) do if list[key] then return list[key] end end
    return SIM.keyBindings[key] or ""
end
SetOverrideBinding = function(owner, prio, key, action)
    if SIM.combat then error("ADDON_ACTION_BLOCKED : SetOverrideBinding en combat") end
    SIM.overrides[owner] = SIM.overrides[owner] or {}
    SIM.overrides[owner][key] = action
end
ClearOverrideBindings = function(owner)
    if SIM.combat then error("ADDON_ACTION_BLOCKED : ClearOverrideBindings en combat") end
    SIM.overrides[owner] = nil
end
RegisterStateDriver = function(frame, state, cond)
    if SIM.combat then error("ADDON_ACTION_BLOCKED : RegisterStateDriver en combat") end
    SIM.stateDrivers[frame] = SIM.stateDrivers[frame] or {}
    SIM.stateDrivers[frame][state] = cond
end
EnumerateFrames = function(prev)
    local i = 0
    if prev then for j, f in ipairs(SIM.frames) do if f == prev then i = j break end end end
    return SIM.frames[i + 1]
end
-- toutes les touches liees a une action par un addon (ex. "TOGGLEPINGLISTENER")
function SIM.override_keys(action)
    local out = {}
    for _, list in pairs(SIM.overrides) do
        for k, a in pairs(list) do if a == action then out[#out + 1] = k end end
    end
    table.sort(out)
    return table.concat(out, ",")
end

-- equipement, repos, XP de repos
GetInventoryItemID = function(unit, slot) return SIM.equipped[slot] end
-- touches du clavier : SIM.bindings[nom] = touche (Bindings.xml)
SIM.bindings = {}
GetBindingKey = function(name) return SIM.bindings[name] end
-- usure : SIM.durability[emplacement] = { actuelle, max } ; munitions : SIM.ammo (emplacement 0)
SIM.durability, SIM.ammo, SIM.shots, SIM.class = {}, nil, 0, nil
GetInventoryItemDurability = function(slot) local d = SIM.durability[slot] if d then return d[1], d[2] end end
GetInventorySlotInfo = function(name) if name == "AmmoSlot" then return 0 end return 1 end
GetInventoryItemCount = function(unit, slot) if slot == 0 then return SIM.ammo or 0 end return 1 end
Screenshot = function() SIM.shots = SIM.shots + 1 end
local baseUnitClass = UnitClass
UnitClass = function(u)
    if SIM.class and (u == "player" or u == nil) then return SIM.class, SIM.class, 1 end
    return baseUnitClass(u)
end
IsResting = function() return SIM.resting end
GetXPExhaustion = function() return SIM.rested end
function SIM.set_resting(v)
    SIM.resting = v
    SIM.fire("PLAYER_UPDATE_RESTING")
end

-- sorts appris (API moderne) et macros du joueur ; MAX_CHARACTER_MACROS comme le jeu
IsPlayerSpell = function(id) return SIM.known[id] == true end
MAX_CHARACTER_MACROS = 18
GetNumMacros = function()
    local g, c = 0, 0
    for _, m in ipairs(SIM.macros) do if m.perChar then c = c + 1 else g = g + 1 end end
    return g, c
end
GetMacroIndexByName = function(name)
    for i, m in ipairs(SIM.macros) do if m.name == name then return i end end
    return 0
end
CreateMacro = function(name, icon, body, perChar)
    if SIM.combat then error("Cannot create macros in combat") end
    if #name > 16 then error("nom de macro trop long : " .. name) end
    local _, c = GetNumMacros()
    if perChar and c >= MAX_CHARACTER_MACROS then error("Too many macros") end
    table.insert(SIM.macros, { name = name, icon = icon, body = body, perChar = perChar and true or false })
    SIM.fire("UPDATE_MACROS")
    return #SIM.macros
end
GetMacroInfo = function(i) local m = SIM.macros[i] if m then return m.name, m.icon, m.body end end
EditMacro = function(i, name, icon, body)
    local m = SIM.macros[i]
    if not m then error("macro inconnue") end
    if name then m.name = name end
    if body then m.body = body end
    SIM.fire("UPDATE_MACROS")
    return i
end
function SIM.macro(name)
    for _, m in ipairs(SIM.macros) do if m.name == name then return m end end
end
-- niveaux des zones donnes par le jeu : seulement si un test remplit SIM.mapLevels
C_Map.GetMapLevels = function(id)
    if not SIM.mapLevels then error("GetMapLevels non simule") end
    local l = SIM.mapLevels[id]
    if l then return l[1], l[2], 0, 0 end
end

-- clic (gauche par defaut, ou "RightButton") sur un bouton a icone
function SIM.click_icon(texture_part, button)
    for _, f in ipairs(frames) do
        local ic = rawget(f, "icon")
        if ic and type(ic._texture) == "string" and ic._texture:find(texture_part, 1, true) and f._scripts.OnClick then
            f._scripts.OnClick(f, button or "LeftButton")
            return true
        end
    end
    error("bouton introuvable : " .. texture_part)
end

-- survol d'un bouton a icone : renvoie le texte de l'infobulle
function SIM.hover_icon(texture_part)
    for _, f in ipairs(frames) do
        local ic = rawget(f, "icon")
        if ic and type(ic._texture) == "string" and ic._texture:find(texture_part, 1, true) and f._scripts.OnEnter then
            f._scripts.OnEnter(f)
            return table.concat(SIM.tooltip, "\n")
        end
    end
    error("bouton introuvable : " .. texture_part)
end

-- erreurs Lua (ancien jeu) : le gestionnaire d'erreurs ; SIM.lua_error(msg) = une erreur d'un addon
SIM.shownByGame = {}
local errorHandler = function(msg) table.insert(SIM.shownByGame, msg) end
geterrorhandler = function() return errorHandler end
seterrorhandler = function(fn) errorHandler = fn end
function SIM.lua_error(msg) errorHandler(msg) end
debugstack = function() return "Interface/AddOns/Test/pile.lua:1: in function <test>" end
debuglocals = function() return "x = 1" end
GetBuildInfo = function() return "1.60.1", "70291", "Dec 1 2026", 16001 end

-- emotes (remerciements) : SIM.emotes = { "THANK Ami", ... } ; SIM.emoteRefused = le jeu refuse
SIM.emotes = {}
C_ChatInfo = {}
C_ChatInfo.PerformEmote = function(token, target)
    if SIM.emoteRefused then error("ADDON_ACTION_FORBIDDEN") end
    table.insert(SIM.emotes, token .. " " .. tostring(target))
    return false
end
SIM.guidNames = { ["Player-0-00000002"] = { "Ami", "" } }      -- [GUID] = { nom, royaume }
GetPlayerInfoByGUID = function(guid)
    local p = SIM.guidNames[guid]
    if p then return "Mage", "MAGE", "Humain", "Human", 2, p[1], p[2] end
end
IsInGroup = function() return SIM.group == true end

-- peche : canal en cours (SIM.channel = numero du sort), clic de raccourci provisoire
UnitChannelInfo = function(u)
    if u == "player" and SIM.channel then return "Peche", "", 0, 0, 0, false, false, SIM.channel end
end
SetOverrideBindingClick = function(owner, prio, key, button)
    if SIM.combat then error("ADDON_ACTION_BLOCKED : SetOverrideBindingClick en combat") end
    SIM.overrides[owner] = SIM.overrides[owner] or {}
    SIM.overrides[owner][key] = "CLICK " .. button
end
IsMouseButtonDown = function() return false end
GetNumLootItems = function() return 0 end
IsPlayerMoving = function() return SIM.moving == true end
SIM.itemSub = {}             -- [objet] = sous-classe (20 : canne a peche)
local oldInstant = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(id)
    local a, b, c, d, e, f = oldInstant(id)
    return a, b, c, d, e, f, SIM.itemSub[id]
end

-- texte d'un cadre visible (fontstring) contenant un motif
function SIM.all_frames() return frames end

function SIM.find_text(pattern)
    for _, f in ipairs(frames) do
        if type(f._text) == "string" and f._text:find(pattern, 1, true) then return f._text, f end
    end
end

SIM.reset_world()

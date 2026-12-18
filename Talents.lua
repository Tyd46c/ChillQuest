-- ChillQuest - guide de talents : les builds de Builds.lua, le prochain point à placer (message à chaque
-- niveau, /chill talents), et ce talent encadré en vert dans la fenêtre des talents.
--
-- WoW Forever utilise le système de talents moderne de Blizzard (C_Traits) avec les trois arbres
-- classiques côte à côte. Les talents des builds sont désignés par leur NUMÉRO de sort, le même dans
-- toutes les langues : le nom affiché vient du jeu. /chill talents export donne ces numéros.
-- ChillQuest ne place jamais un point lui-même et n'ouvre jamais la fenêtre des talents : toucher à la
-- fenêtre de Blizzard depuis un addon peut casser les barres d'action en combat. Le joueur clique.
local ADDON, CQ = ...
local T, Print, safe, On = CQ.T, CQ.Print, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local FIRST_LEVEL = 10        -- premier point de talent ; ensuite un point par niveau

------------------------------------------------------------------ les builds
local function ClassToken()
    local ok, _, token = pcall(UnitClass, "player")
    if ok then return token end
end

local function CharKey()
    return (UnitName("player") or "?") .. "-" .. ((GetRealmName and GetRealmName()) or "")
end

-- lignes du build { {sort, rang visé}, ... } -> un point par rang, dans l'ordre : { {spell=, rank=}, ... }
local function Expand(steps)
    local points, reached = {}, {}
    for _, s in ipairs(type(steps) == "table" and steps or {}) do
        local spell, target = type(s) == "table" and tonumber(s[1]), type(s) == "table" and tonumber(s[2])
        if spell and target then
            for r = (reached[spell] or 0) + 1, target do points[#points + 1] = { spell = spell, rank = r } end
            if target > (reached[spell] or 0) then reached[spell] = target end
        end
    end
    return points
end

-- Les builds de la classe : ceux de Builds.lua, puis ceux que le joueur a importés (own = son entrée dans
-- DB.talents.custom). Les points dépliés sont gardés à part, jamais dans les données enregistrées.
local ownBuilds = setmetatable({}, { __mode = "k" })
local function ClassBuilds()
    local class = ClassToken() or ""
    local list = {}
    local base = CQ.BUILDS and CQ.BUILDS[class]
    for _, b in ipairs(type(base) == "table" and base or {}) do list[#list + 1] = b end
    local own = DB.talents.custom and DB.talents.custom[class]
    for _, c in ipairs(type(own) == "table" and own or {}) do
        local w = ownBuilds[c]
        if not w then
            w = { key = c.key, fr = c.name, en = c.name, steps = c.steps, own = c }
            ownBuilds[c] = w
        end
        list[#list + 1] = w
    end
    return list
end

-- points du personnage que ce build prévoit aussi
local function Score(b, tree)
    local want, s = {}, 0
    for _, p in ipairs(b.points) do want[p.spell] = p.rank end
    for _, t in ipairs(tree.list) do
        if (t.rank or 0) > 0 then s = s + math.min(t.rank, want[t.spell] or 0) end
    end
    return s
end

local ReadTree

-- Le build suivi : celui choisi par le joueur (2e valeur : true) ; sinon celui qui colle le mieux aux
-- talents déjà placés ; sans aucun talent placé (ou arbre illisible), le premier build de la classe.
local function CurrentBuild(tree)
    local list = ClassBuilds()
    if #list == 0 then return nil end
    for _, x in ipairs(list) do if not x.points then x.points = Expand(x.steps) end end
    local want = DB.talents.choice[CharKey()]
    for _, x in ipairs(list) do if x.key == want then return x, true end end
    tree = tree or ReadTree()
    local best, bestScore, me = list[1], 0, CharKey()
    for _, x in ipairs(tree and list or {}) do
        -- l'arbre enregistré par ce personnage colle forcément à ses talents, mais n'a rien de plus à lui dire
        local s = (x.own and x.own.from == me) and 0 or Score(x, tree)
        if s > bestScore then best, bestScore = x, s end
    end
    return best, false
end

local function BuildName(b) return T(b.fr or b.key, b.en or b.fr or b.key) end

------------------------------------------------------------------ l'arbre du jeu
local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, id)
        if ok and type(n) == "string" then return n end
    end
    if GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, id)
        if ok and type(n) == "string" then return n end
    end
end

local function SpellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, t = pcall(C_Spell.GetSpellTexture, id)
        if ok and t then return t end
    end
end

local function ActiveConfig()
    if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetConfigInfo
            and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo) then return nil end
    local ok, configID = pcall(C_ClassTalents.GetActiveConfigID)
    if not (ok and configID) then return nil end
    local okI, info = pcall(C_Traits.GetConfigInfo, configID)
    local trees = okI and type(info) == "table" and info.treeIDs
    if type(trees) ~= "table" or not trees[1] then return nil end
    return configID, trees
end

-- numéro du sort, nom et icône d'un talent (nœud de l'arbre)
local function NodeSpell(configID, n)
    local entryID = (type(n.activeEntry) == "table" and n.activeEntry.entryID) or (type(n.entryIDs) == "table" and n.entryIDs[1])
    if not (entryID and C_Traits.GetEntryInfo and C_Traits.GetDefinitionInfo) then return nil end
    local okE, e = pcall(C_Traits.GetEntryInfo, configID, entryID)
    if not (okE and type(e) == "table" and e.definitionID) then return nil end
    local okD, d = pcall(C_Traits.GetDefinitionInfo, e.definitionID)
    if not (okD and type(d) == "table" and d.spellID) then return nil end
    local name = (type(d.overrideName) == "string" and d.overrideName ~= "") and d.overrideName or SpellName(d.spellID)
    return d.spellID, name, d.overrideIcon or SpellIcon(d.spellID)
end

-- Un seul arbre pour les trois branches (ou deux) : on les sépare là où les talents sont le plus
-- écartés en largeur, puis on numérote les rangées de haut en bas dans chaque branche.
local function PlaceTrees(list, separate)
    if not separate then
        local xs, seen = {}, {}
        for _, t in ipairs(list) do
            if not seen[t.x] then seen[t.x] = true; xs[#xs + 1] = t.x end
        end
        table.sort(xs)
        local gaps = {}
        for i = 2, #xs do gaps[#gaps + 1] = { d = xs[i] - xs[i - 1], at = i } end
        table.sort(gaps, function(a, b) return a.d > b.d end)
        local cut = {}
        for i = 1, math.min(2, #gaps) do cut[gaps[i].at] = true end
        local group, of = 1, {}
        for i, x in ipairs(xs) do
            if cut[i] then group = group + 1 end
            of[x] = group
        end
        for _, t in ipairs(list) do t.tree = of[t.x] end
    end
    local ys = {}
    for _, t in ipairs(list) do
        ys[t.tree] = ys[t.tree] or {}
        ys[t.tree][t.y] = true
    end
    local rowOf = {}
    for tree, set in pairs(ys) do
        local l = {}
        for y in pairs(set) do l[#l + 1] = y end
        table.sort(l)
        rowOf[tree] = {}
        for i, y in ipairs(l) do rowOf[tree][y] = i end
    end
    for _, t in ipairs(list) do t.row = rowOf[t.tree][t.y] end
end

-- l'arbre de talents du personnage : { list, bySpell, configID, trees }, ou nil si le client ne le donne pas
ReadTree = function()
    local configID, trees = ActiveConfig()
    if not configID then return nil end
    local list, bySpell = {}, {}
    for ti, treeID in ipairs(trees) do
        local okN, nodes = pcall(C_Traits.GetTreeNodes, treeID)
        for _, nodeID in ipairs(okN and type(nodes) == "table" and nodes or {}) do
            local ok, n = pcall(C_Traits.GetNodeInfo, configID, nodeID)
            if ok and type(n) == "table" and n.isVisible ~= false and (tonumber(n.maxRanks) or 0) > 0 then
                local spell, name, icon = NodeSpell(configID, n)
                if spell then
                    local unlocks = {}          -- les flèches de l'arbre : les talents que celui-ci débloque
                    for _, e in ipairs(type(n.visibleEdges) == "table" and n.visibleEdges or {}) do
                        if type(e) == "table" and e.targetNode then unlocks[#unlocks + 1] = e.targetNode end
                    end
                    local t = { nodeID = nodeID, spell = spell, name = name or ("#" .. spell), icon = icon,
                                rank = tonumber(n.currentRank or n.ranksPurchased) or 0, max = tonumber(n.maxRanks),
                                tree = ti, x = tonumber(n.posX) or 0, y = tonumber(n.posY) or 0, unlocks = unlocks }
                    list[#list + 1] = t
                    bySpell[spell] = t
                end
            end
        end
    end
    if #list == 0 then return nil end
    PlaceTrees(list, #trees >= 3)
    return { list = list, bySpell = bySpell, configID = configID, trees = trees }
end

-- points de talent pas encore placés
local function Unspent(tree)
    if tree and C_Traits.GetTreeCurrencyInfo then
        local ok, cur = pcall(C_Traits.GetTreeCurrencyInfo, tree.configID, tree.trees[1], false)
        if ok and type(cur) == "table" and type(cur[1]) == "table" and type(cur[1].quantity) == "number" then
            return cur[1].quantity
        end
    end
    if UnitCharacterPoints then
        local ok, p = pcall(UnitCharacterPoints, "player")
        if ok and type(p) == "number" then return p end
    end
end

-- Prochain point du build : son numéro, le point, le talent de l'arbre (nil s'il n'y est pas : build à
-- corriger, on s'arrête là plutôt que d'envoyer le joueur plus loin dans l'arbre). Rien = build terminé.
local function NextPoint(b, tree)
    for i, p in ipairs(b.points) do
        local t = tree.bySpell[p.spell]
        if not t then return i, p, nil end
        if (t.rank or 0) < p.rank then return i, p, t end
    end
end

local function TalentText(p, t)
    if not t then
        return "|cffff5555" .. string.format(T("talent introuvable dans ton arbre (sort %d) : build à corriger",
            "talent not found in your tree (spell %d): the build needs fixing"), p.spell) .. "|r"
    end
    return "|cffffd100" .. t.name .. "|r " .. p.rank .. "/" .. (t.max or p.rank)
        .. " |cff999999(" .. string.format(T("arbre %d", "tree %d"), t.tree or 0) .. ")|r"
end

------------------------------------------------------------------ /chill talents
local function NoTree()
    Print(T("Je ne trouve pas l'arbre de talents de ce personnage (pas encore de talents ?).",
        "I can't read this character's talent tree (no talents yet?)."))
end

local function NoBuild()
    Print(T("Pas encore de build pour ta classe dans ChillQuest.", "No build for your class in ChillQuest yet.")
        .. " |cff999999" .. T("(/chill talents importer : ton propre build, lien du calculateur Icy Veins)",
            "(/chill talents import: your own build, Icy Veins calculator link)") .. "|r")
end

local function PrintGuide()
    local tree = ReadTree()
    if not tree then NoTree() return end
    local b = CurrentBuild(tree)
    if not b then NoBuild() return end
    local n = #ClassBuilds()
    Print(T("Guide de talents : ", "Talent guide: ") .. "|cffffd100" .. BuildName(b) .. "|r"
        .. (n > 1 and (" |cff999999" .. string.format(T("(%d builds : /chill talents liste)", "(%d builds: /chill talents list)"), n) .. "|r") or ""))
    local i, p, t = NextPoint(b, tree)
    if not i then
        Print(T("Build terminé : tous ses points sont placés.", "Build complete: all its points are placed."))
        return
    end
    Print(string.format(T("Points placés selon le build : %d/%d", "Points placed following the build: %d/%d"), i - 1, #b.points))
    local free = Unspent(tree)
    if free and free > 0 then
        Print(string.format(T("%d point(s) à placer maintenant.", "%d point(s) to place now."), free))
    end
    Print(T("Prochain : ", "Next: ") .. TalentText(p, t) .. string.format(T(" - niveau %d", " - level %d"), FIRST_LEVEL + i - 1))
    for k = i + 1, math.min(i + 4, #b.points) do
        local q = b.points[k]
        Print("  " .. string.format(T("niveau %d : ", "level %d: "), FIRST_LEVEL + k - 1) .. TalentText(q, tree.bySpell[q.spell]))
    end
end

local function PrintBuilds()
    local list = ClassBuilds()
    if #list == 0 then NoBuild() return end
    local cur, chosen = CurrentBuild()
    local mark = chosen and T("(choisi)", "(chosen)") or T("(suivi : le plus proche de tes talents)", "(followed: closest to your talents)")
    Print(T("Builds de ta classe (/chill talents choisir N) :", "Builds for your class (/chill talents choose N):"))
    for i, b in ipairs(list) do
        Print(string.format("  %d. %s%s%s", i, BuildName(b),
            b.own and (" |cff999999" .. (b.own.from and T("(enregistré)", "(saved)") or T("(importé)", "(imported)")) .. "|r") or "",
            b == cur and (" |cff55ff55" .. mark .. "|r") or ""))
    end
    Print("  |cff999999" .. T("/chill talents importer : ton propre build (lien du calculateur Icy Veins) ; /chill talents enregistrer : l'arbre de ce personnage",
        "/chill talents import: your own build (Icy Veins calculator link) ; /chill talents save: this character's tree") .. "|r")
end

------------------------------------------------------------------ fenêtre des talents : cadre vert
-- Notre propre cadre (enfant de l'écran, pas de la fenêtre de Blizzard), simplement posé sur le bouton.
local glow = CreateFrame("Frame", "ChillQuestGuideGlow", UIParent)
glow:SetFrameStrata("FULLSCREEN_DIALOG")
for i, s in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
    local e = glow:CreateTexture(nil, "OVERLAY")
    e:SetColorTexture(0.2, 1, 0.3, 1)
    e:SetPoint(s[1])
    e:SetPoint(s[2])
    if i <= 2 then e:SetHeight(3) else e:SetWidth(3) end
end
glow.text = glow:CreateFontString(nil, "OVERLAY")
glow.text:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
glow.text:SetTextColor(0.2, 1, 0.3)
glow.text:SetPoint("BOTTOM", glow, "TOP", 0, 2)
glow:Hide()

local function HideGlow()
    glow:Hide()
    glow.btn = nil
end

-- tant qu'il est affiché : il disparaît avec le bouton (fenêtre fermée, autre onglet)
glow:SetScript("OnUpdate", function(self)
    local b = self.btn
    if not b then HideGlow() return end
    local ok, vis = pcall(b.IsVisible, b)        -- (sans fonction créée à chaque image)
    if not (ok and vis) then HideGlow() end
end)

-- fenêtres de talents connues : celle de Blizzard, ou celle de WoW Forever (un grand cadre au nom en « Talent »)
local roots = {}
local RefreshGlow, PlaceImportButton

local function AddRoot(f)
    if type(f) ~= "table" or roots[f] then return end
    roots[f] = true
    pcall(f.HookScript, f, "OnShow", function()
        C_Timer.After(0.1, function() safe("talents", RefreshGlow) end)
        safe("talents", PlaceImportButton, f, true)
    end)
    pcall(f.HookScript, f, "OnHide", function()
        HideGlow()
        safe("talents", PlaceImportButton, f, false)
    end)
end

local function FindRoots()
    AddRoot(_G.PlayerSpellsFrame)
    AddRoot(_G.PlayerTalentFrame)
    AddRoot(_G.ClassTalentFrame)
    if not EnumerateFrames then return end
    local f = EnumerateFrames()
    while f do
        local ok, name = pcall(f.GetName, f)
        if ok and type(name) == "string" and name:find("Talent") and not name:find("^ChillQuest") then
            local okP, parent = pcall(f.GetParent, f)
            local okW, w = pcall(f.GetWidth, f)
            if okP and (parent == UIParent or parent == nil) and okW and type(w) == "number" and w >= 300 then AddRoot(f) end
        end
        f = EnumerateFrames(f)
    end
end

local function IconOf(btn)
    for _, key in ipairs({ "Icon", "icon" }) do
        local r = rawget(btn, key)
        if type(r) == "table" and r.GetTexture then
            local ok, tex = pcall(r.GetTexture, r)
            if ok and tex then return tex end
        end
    end
end

-- le bouton d'un talent : demandé à la fenêtre (Blizzard), sinon cherché par son numéro de nœud ou son icône
local function FindButton(root, t)
    local tf = rawget(root, "TalentsFrame") or root
    local get = rawget(tf, "GetTalentButtonByNodeID") or tf.GetTalentButtonByNodeID
    if type(get) == "function" then
        local ok, btn = pcall(get, tf, t.nodeID)
        if ok and type(btn) == "table" then return btn end
    end
    local function walk(f, depth)
        if depth > 8 then return nil end
        local okC, kids = pcall(function() return { f:GetChildren() } end)
        for _, c in ipairs(okC and kids or {}) do
            local okS, shown = pcall(c.IsShown, c)
            if okS and shown then
                if rawget(c, "nodeID") == t.nodeID or (t.icon and IconOf(c) == t.icon) then return c end
                local hit = walk(c, depth + 1)
                if hit then return hit end
            end
        end
    end
    local ok, btn = pcall(walk, tf, 0)
    if ok then return btn end
end

RefreshGlow = function()
    if not (DB and DB.talents.on) then HideGlow() return end
    local root
    for f in pairs(roots) do
        local ok, vis = pcall(f.IsVisible, f)
        if ok and vis then root = f break end
    end
    if not root then HideGlow() return end
    safe("talents", PlaceImportButton, root, true)     -- aussi pour une fenêtre déjà ouverte quand on l'a trouvée
    local tree = ReadTree()
    local b = tree and CurrentBuild(tree)
    local i, p, t
    if b then i, p, t = NextPoint(b, tree) end
    local btn = t and FindButton(root, t)
    if not btn then HideGlow() return end
    glow.btn = btn
    glow:ClearAllPoints()
    glow:SetPoint("TOPLEFT", btn, "TOPLEFT", -4, 4)
    glow:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 4, -4)
    glow.text:SetText(T("Prochain ", "Next ") .. p.rank .. "/" .. (t.max or p.rank))
    glow:Show()
end

------------------------------------------------------------------ messages : niveau gagné, point placé
local lastAnnounce

local function Announce(force)
    if not (DB and DB.talents.on) then return end
    local tree = ReadTree()
    local free = tree and Unspent(tree)
    if not (free and free > 0) then return end
    local b = CurrentBuild(tree)
    if not b then return end
    local i, p, t = NextPoint(b, tree)
    if not i then return end
    local key = b.key .. ":" .. i .. ":" .. free
    if key == lastAnnounce and not force then return end
    lastAnnounce = key
    Print(T("Point de talent à placer : ", "Talent point to place: ") .. TalentText(p, t)
        .. (free > 1 and (" |cff999999" .. string.format(T("(%d points libres)", "(%d free points)"), free) .. "|r") or ""))
end

------------------------------------------------------------------ l'ordre des points placés
-- Le jeu donne les rangs des talents, pas l'ordre dans lequel on les a pris : on le note au fil des clics,
-- DB.talents.log["Nom-Royaume"] = { sort, sort, ... } (un par point). Les points placés sans ChillQuest
-- (avant la 1.2.0, addon coupé) n'y sont pas : « Enregistrer mon arbre » les remet en tête.
local known          -- rangs vus à la dernière lecture : [sort] = rang (nil : arbre pas encore lu)

local function Ranks(tree)
    local r = {}
    for _, t in ipairs(tree.list) do r[t.spell] = t.rank or 0 end
    return r
end

-- de haut en bas, de gauche à droite, une branche après l'autre
local function ByPosition(a, b)
    if a.tree ~= b.tree then return a.tree < b.tree end
    if a.row ~= b.row then return a.row < b.row end
    return a.x < b.x
end

local function RecordPoints(tree)
    tree = tree or ReadTree()
    if not tree then return end
    local now, me = Ranks(tree), CharKey()
    if known then
        local log = DB.talents.log[me] or {}
        for spell, old in pairs(known) do                  -- points retirés : les derniers notés s'en vont
            for _ = 1, old - (now[spell] or 0) do
                for i = #log, 1, -1 do
                    if log[i] == spell then table.remove(log, i) break end
                end
            end
        end
        local list = {}                                     -- points ajoutés (plusieurs d'un coup : dans l'ordre de l'arbre)
        for _, t in ipairs(tree.list) do list[#list + 1] = t end
        table.sort(list, ByPosition)
        for _, t in ipairs(list) do
            for _ = 1, (now[t.spell] or 0) - (known[t.spell] or 0) do log[#log + 1] = t.spell end
        end
        DB.talents.log[me] = #log > 0 and log or nil
    end
    known = now
end

-- un point placé (ou retiré) : regroupé, le jeu envoie plusieurs événements pour un clic
local pending = false
local function Changed()
    if pending then return end
    pending = true
    C_Timer.After(0.3, function()
        pending = false
        if not DB then return end
        safe("talents", RecordPoints)
        safe("talents", RefreshGlow)
        safe("talents", Announce, false)
    end)
end

On("PLAYER_LOGIN", function()
    safe("talents", FindRoots)
    C_Timer.After(1, function() safe("talents", RecordPoints) end)      -- les rangs de départ
    C_Timer.After(7, function() safe("talents", Announce, false) end)
end)
On("ADDON_LOADED", function(name)
    if type(name) == "string" and (name:find("Talent") or name:find("Spell")) then safe("talents", FindRoots) end
end)
On("PLAYER_LEVEL_UP", function()
    if DB then C_Timer.After(2, function() safe("talents", Announce, true) end) end
end)
On("TRAIT_CONFIG_UPDATED", Changed)
On("TRAIT_NODE_CHANGED", Changed)
On("CHARACTER_POINTS_CHANGED", Changed)
On("PLAYER_TALENT_UPDATE", Changed)

------------------------------------------------------------------ export de l'arbre
local function ExportText()
    local tree = ReadTree()
    if not tree then return nil end
    local list = {}
    for _, t in ipairs(tree.list) do list[#list + 1] = t end
    table.sort(list, ByPosition)
    local lines = {
        "-- ChillQuest : " .. T("arbre de talents", "talent tree") .. " " .. tostring(ClassToken()) .. " ("
            .. tostring(GetLocale and GetLocale() or "?") .. ")",
        "-- " .. T("{ numéro du sort, rang max }, -- arbre.rangée nom (rang actuel/max)",
            "{ spell number, max rank }, -- tree.row name (current rank/max)"),
    }
    for _, t in ipairs(list) do
        lines[#lines + 1] = string.format("{ %d, %d }, -- %d.%d %s (%d/%d)", t.spell, t.max or 1, t.tree, t.row, t.name,
            t.rank or 0, t.max or 1)
    end
    return table.concat(lines, "\n")
end

local function Export()
    local txt = ExportText()
    if not txt then NoTree() return end
    CQ.ShowText(txt, "Ctrl+C pour copier ton arbre de talents (Échap = fermer)", "Ctrl+C to copy your talent tree (Esc = close)")
end

------------------------------------------------------------------ build personnel : un lien Icy Veins
-- Le calculateur de talents Icy Veins (icy-veins.com/wow-forever/talent-calculator) garde l'ordre des
-- clics dans son lien : « .../mage-talent-calculator#tc-CCBBB...~version », un caractère par point.
-- Builds.lua donne, pour chaque classe, le talent de chaque caractère (CQ.ICYVEINS_LINKS).
local SLUGS = { warrior = "WARRIOR", paladin = "PALADIN", hunter = "HUNTER", rogue = "ROGUE", priest = "PRIEST",
                shaman = "SHAMAN", mage = "MAGE", warlock = "WARLOCK", druid = "DRUID" }
local MAX_POINTS = 51

local function ClassName(class)
    return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class
end

-- une liste de points { sort, sort, ... } -> lignes du build { {sort, rang visé}, ... }
local function Compress(order)
    local steps, rank = {}, {}
    for _, spell in ipairs(order) do
        rank[spell] = (rank[spell] or 0) + 1
        local last = steps[#steps]
        if last and last[1] == spell then last[2] = rank[spell] else steps[#steps + 1] = { spell, rank[spell] } end
    end
    return steps
end

-- le texte collé -> classe, lignes du build, nombre de points, code, points par branche ; ou nil, message d'erreur
local function ParseLink(text)
    text = (text or ""):gsub("%s", "")
    if text == "" then return nil, T("colle d'abord le lien.", "paste the link first.") end
    local slug = text:match("wow%-forever/(%a+)%-talent%-calculator")
    local class = slug and SLUGS[slug:lower()]
    if slug and not class then
        return nil, string.format(T("classe « %s » inconnue dans ce lien.", "unknown class \"%s\" in this link."), slug)
    end
    class = class or ClassToken()
    local code = text:match("#tc%-(%w+)") or text:match("^tc%-(%w+)") or text:match("^(%w+)~") or text:match("^(%w+)$")
    if not code then
        return nil, T("ce n'est pas un lien du calculateur de talents Icy Veins (il contient « #tc- »).",
            "this is not an Icy Veins talent calculator link (it contains \"#tc-\").")
    end
    local tbl = CQ.ICYVEINS_LINKS and class and CQ.ICYVEINS_LINKS[class]
    if type(tbl) ~= "table" then return nil, T("classe inconnue.", "unknown class.") end
    local order, rank, perTree = {}, {}, { 0, 0, 0 }
    for c in code:gmatch(".") do
        local t = tbl[c]
        if not t then
            return nil, string.format(T("le caractère « %s » ne correspond à aucun talent : lien d'une autre classe ou talent retiré du jeu.",
                "character \"%s\" matches no talent: link of another class, or talent removed from the game."), c)
        end
        rank[c] = (rank[c] or 0) + 1
        if rank[c] > t[2] then
            return nil, string.format(T("un talent dépasse son rang maximum (%d).", "a talent goes past its max rank (%d)."), t[2])
        end
        order[#order + 1] = t[1]
        if perTree[t[3]] then perTree[t[3]] = perTree[t[3]] + 1 end
    end
    if #order > MAX_POINTS then
        return nil, string.format(T("%d points : il n'y en a que %d (niveaux 10 à 60).", "%d points: there are only %d (levels 10 to 60)."),
            #order, MAX_POINTS)
    end
    return class, Compress(order), #order, code, perTree
end

-- les mêmes points dans le même ordre
local function SameSteps(a, b)
    local pa, pb = Expand(a), Expand(b)
    if #pa ~= #pb then return false end
    for i = 1, #pa do
        if pa[i].spell ~= pb[i].spell then return false end
    end
    return true
end

-- un nom pas encore pris dans la liste : « Mon build 0/3/0 », sinon « Mon build 0/3/0 (2) », ...
local function FreeName(list, name)
    local taken = {}
    for _, c in ipairs(list) do taken[c.name or ""] = true end
    local n, i = name, 1
    while taken[n] and i < 99 do
        i = i + 1
        n = name .. " (" .. i .. ")"
    end
    return n
end

-- Un lien -> un build de la classe du lien, suivi tout de suite si c'est celle du personnage. Sans nom, il
-- s'appelle d'après ses points par branche (« Mon build 0/21/30 »). Un build déjà là (de Builds.lua ou déjà
-- importé) est repris tel quel, sans copie. Renvoie true, ou false et la raison (affichée par l'appelant).
local function ImportLink(text, name)
    local class, steps, n, code, perTree = ParseLink(text)
    if not class then return false, steps end
    name = (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local list = DB.talents.custom[class] or {}
    local key, label
    local base = CQ.BUILDS and CQ.BUILDS[class]
    for _, b in ipairs(type(base) == "table" and base or {}) do
        if not key and SameSteps(b.steps, steps) then key, label = b.key, BuildName(b) end
    end
    for _, c in ipairs(list) do
        if not key and SameSteps(c.steps, steps) then
            if name ~= "" then c.name, ownBuilds[c] = name, nil end
            key, label = c.key, c.name
        end
    end
    local new = not key
    if new then
        local id = tonumber(DB.talents.nextId) or 1
        DB.talents.nextId = id + 1
        if name == "" then name = string.format(T("Mon build %s", "My build %s"), table.concat(perTree, "/")) end
        local entry = { key = "perso" .. id, name = FreeName(list, name), steps = steps, link = code, at = time and time() or 0 }
        list[#list + 1] = entry
        DB.talents.custom[class] = list
        key, label = entry.key, entry.name
    end
    label = "|cffffd100" .. label .. "|r"
    if class == ClassToken() then
        DB.talents.choice[CharKey()] = key             -- importé pour le suivre : choisi tout de suite
        lastAnnounce = nil
        Print(new and string.format(T("Build importé et suivi : %s (%d points).", "Build imported and followed: %s (%d points)."), label, n)
            or (T("Ce build est déjà là, il est suivi : ", "This build is already there, now followed: ") .. label))
        safe("talents", RefreshGlow)
        PrintGuide()
    elseif new then
        Print(string.format(T("Build de %s importé : %s (%d points). Tes personnages de cette classe le trouveront dans /chill talents liste.",
            "%s build imported: %s (%d points). Your characters of that class will find it in /chill talents list."),
            ClassName(class), label, n))
    else
        Print(string.format(T("Ce build de %s est déjà là : %s.", "This %s build is already there: %s."), ClassName(class), label))
    end
    return true
end

local function ImportCommand(link, name)
    local ok, why = ImportLink(link, name)
    if not ok then Print("|cffff5555" .. T("Import impossible : ", "Can't import: ") .. "|r" .. why) end
end

-- /chill talents supprimer N : seulement un build importé
local function DeleteBuild(n)
    local b = ClassBuilds()[n]
    if not (b and b.own) then
        Print(T("Seuls tes builds importés ou enregistrés peuvent être supprimés (/chill talents liste : ils sont marqués).",
            "Only your imported or saved builds can be deleted (/chill talents list: they are marked)."))
        return
    end
    local list = DB.talents.custom[ClassToken() or ""] or {}
    for i, c in ipairs(list) do
        if c == b.own then table.remove(list, i) break end
    end
    lastAnnounce = nil
    Print(T("Build supprimé : ", "Build deleted: ") .. "|cffffd100" .. BuildName(b) .. "|r")
    safe("talents", RefreshGlow)
end

-- Les points de l'arbre actuel, dans l'ordre : d'abord ceux placés sans que ChillQuest les note (branche la
-- plus remplie d'abord, rangée par rangée, un talent après celui qui le débloque), puis ceux notés, tels quels.
local function OrderedPoints(tree)
    local now, used, noted = Ranks(tree), {}, {}
    for _, spell in ipairs(DB.talents.log[CharKey()] or {}) do
        if (used[spell] or 0) < (now[spell] or 0) then     -- un point noté puis retiré hors de notre vue : ignoré
            used[spell] = (used[spell] or 0) + 1
            noted[#noted + 1] = spell
        end
    end
    local perTree, list = {}, {}
    for _, t in ipairs(tree.list) do
        local n = (t.rank or 0) - (used[t.spell] or 0)
        if n > 0 then
            perTree[t.tree] = (perTree[t.tree] or 0) + n
            list[#list + 1] = t
        end
    end
    table.sort(list, function(a, b)
        if a.tree ~= b.tree and perTree[a.tree] ~= perTree[b.tree] then return perTree[a.tree] > perTree[b.tree] end
        return ByPosition(a, b)
    end)
    local unlockedBy = {}
    for _, t in ipairs(tree.list) do
        for _, target in ipairs(t.unlocks or {}) do unlockedBy[target] = t.nodeID end
    end
    for _ = 1, #list * #list do                             -- un talent passe derrière celui qui le débloque
        local moved = false
        for i, t in ipairs(list) do
            local src = unlockedBy[t.nodeID]
            local at
            for j = i + 1, #list do if list[j].nodeID == src then at = j end end
            if at then
                table.remove(list, i)
                table.insert(list, at, t)
                moved = true
                break
            end
        end
        if not moved then break end
    end
    local order = {}
    for _, t in ipairs(list) do
        for _ = 1, (t.rank or 0) - (used[t.spell] or 0) do order[#order + 1] = t.spell end
    end
    for _, spell in ipairs(noted) do order[#order + 1] = spell end
    return order, #noted
end

-- « Enregistrer mon arbre » : l'arbre de ce personnage devient un build pour ses autres personnages de la
-- classe. Un seul par personnage : l'enregistrer de nouveau le met à jour (même clé, ceux qui le suivent aussi).
local function SaveTree(name)
    local tree = ReadTree()
    if not tree then NoTree() return false end
    RecordPoints(tree)
    local order, noted = OrderedPoints(tree)
    if #order == 0 then
        Print(T("Aucun point de talent placé : rien à enregistrer.", "No talent point placed: nothing to save."))
        return false
    end
    local class, me = ClassToken() or "", CharKey()
    DB.talents.custom[class] = DB.talents.custom[class] or {}
    local list, entry = DB.talents.custom[class], nil
    for _, c in ipairs(list) do
        if c.from == me then entry = c end
    end
    local updated = entry ~= nil
    if not entry then
        local id = tonumber(DB.talents.nextId) or 1
        DB.talents.nextId = id + 1
        entry = { key = "perso" .. id, from = me }
        list[#list + 1] = entry
    end
    name = (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name ~= "" then
        entry.name = name
    elseif not entry.name then
        entry.name = string.format(T("Arbre de %s", "%s's tree"), UnitName("player") or "?")
    end
    entry.steps, entry.at, entry.link = Compress(order), time and time() or 0, nil
    ownBuilds[entry] = nil                                  -- points à redéplier
    lastAnnounce = nil
    Print(string.format(updated and T("Arbre mis à jour : %s (%d points, dont %d dans l'ordre où tu les as placés).",
            "Tree updated: %s (%d points, %d of them in the order you placed them).")
        or T("Arbre enregistré : %s (%d points, dont %d dans l'ordre où tu les as placés).",
            "Tree saved: %s (%d points, %d of them in the order you placed them)."),
        "|cffffd100" .. entry.name .. "|r", #order, noted)
        .. " |cff999999" .. T("Tes autres personnages de cette classe le trouveront dans /chill talents liste.",
            "Your other characters of this class will find it in /chill talents list.") .. "|r")
    return true
end

-- La fenêtre d'import : un seul champ ; le lien s'importe dès qu'il est collé (Ctrl+V). Son nom ne contient
-- pas « Talent » : AllClassPlan prend toute fenêtre ainsi nommée pour celle des talents, et y écrit.
local box = CreateFrame("Frame", "ChillQuestBuildImport", UIParent)
box:SetSize(540, 156)              -- textes posés l'un sous l'autre : un titre ou une aide sur deux lignes ne déborde pas
box:SetPoint("CENTER", 0, 120)
box:SetFrameStrata("FULLSCREEN_DIALOG")
box:EnableMouse(true)
CQ.Movable(box, "buildImport")
box.bg = box:CreateTexture(nil, "BACKGROUND")
box.bg:SetAllPoints()
box.bg:SetColorTexture(0, 0, 0, 0.9)
table.insert(UISpecialFrames, "ChillQuestBuildImport")   -- Échap ferme la fenêtre
CQ.Skin(box, false, true)          -- sans bande de titre : les textes sont empilés depuis le haut
-- un texte sur toute la largeur, sous « under » (ou en haut de la fenêtre)
local function Label(text_fr, text_en, under, gap, size, r, g, b)
    local fs = box:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    if under then
        fs:SetPoint("TOPLEFT", under, "BOTTOMLEFT", 0, -gap)
        fs:SetPoint("TOPRIGHT", under, "BOTTOMRIGHT", 0, -gap)
    else
        fs:SetPoint("TOPLEFT", 14, -gap)
        fs:SetPoint("TOPRIGHT", -14, -gap)
    end
    fs:SetJustifyH("LEFT")
    fs:SetTextColor(r, g, b)
    CQ.SetL(fs, text_fr, text_en)
    return fs
end
box.title = Label("Importer un build : colle ici un lien Icy Veins (Ctrl+V)",
    "Import a build: paste an Icy Veins link here (Ctrl+V)", nil, 10, 13, 1, 0.82, 0)
box.help = Label("Sur icy-veins.com/wow-forever/talent-calculator : place tes points dans l'ordre des niveaux, "
    .. "copie l'adresse de la page. Collée ici, le build est importé et suivi.",
    "On icy-veins.com/wow-forever/talent-calculator: place your points in level order, copy the page address. "
    .. "Pasted here, the build is imported and followed.",
    box.title, 6, 11, 0.7, 0.7, 0.7)
local fieldBg = box:CreateTexture(nil, "ARTWORK")
fieldBg:SetPoint("TOPLEFT", box.help, "BOTTOMLEFT", -2, -8)
fieldBg:SetPoint("TOPRIGHT", box.help, "BOTTOMRIGHT", 2, -8)
fieldBg:SetHeight(24)
fieldBg:SetColorTexture(0.15, 0.15, 0.18, 1)
box.link = CreateFrame("EditBox", nil, box)
box.link:SetAutoFocus(false)
box.link:SetMaxLetters(500)
box.link:SetFont(STANDARD_TEXT_FONT, 12, "")
box.link:SetPoint("TOPLEFT", fieldBg, "TOPLEFT", 6, -3)
box.link:SetPoint("BOTTOMRIGHT", fieldBg, "BOTTOMRIGHT", -6, 3)
box.link:SetTextColor(1, 1, 1)
box.status = Label("", "", fieldBg, 6, 11, 1, 0.33, 0.33)       -- la raison d'un refus, en rouge
box:Hide()

local function ImportFromBox()
    local ok, why = ImportLink(box.link:GetText())
    if ok then
        box.link:SetText("")
        box:Hide()
    else
        box.status:SetText(T("Import impossible : ", "Can't import: ") .. why)
    end
end

local function ShowImportBox()
    box.status:SetText("")
    box:Show()
    box.link:SetFocus()
end

box.ok = CQ.MakeButton(box, "Importer", "Import", 110, 0.18, 0.49, 0.29)
box.ok:SetPoint("BOTTOMRIGHT", -12, 12)
box.ok:SetScript("OnClick", ImportFromBox)
box.cancel = CQ.MakeButton(box, "Annuler", "Cancel", 90, 0.27, 0.27, 0.3)
box.cancel:SetPoint("RIGHT", box.ok, "LEFT", -8, 0)
box.cancel:SetScript("OnClick", function() box:Hide() end)
-- « Mon arbre actuel » : l'arbre de ce personnage, enregistré comme build (comme « Enregistrer mon arbre »)
box.tree = CQ.MakeButton(box, "Mon arbre actuel", "My current tree", 140, 0.23, 0.44, 0.83)
box.tree:SetPoint("BOTTOMLEFT", 12, 12)
box.tree:SetScript("OnEnter", function(self)
    CQ.Tip(self, T("Mon arbre actuel", "My current tree"), 1, 0.82, 0)
    GameTooltip:AddLine(T("L'arbre de ce personnage devient un build pour guider tes autres personnages de la classe.",
        "This character's tree becomes a build to guide your other characters of the class."), 1, 1, 1, true)
    GameTooltip:Show()
end)
box.tree:SetScript("OnLeave", CQ.TipHide)
box.tree:SetScript("OnClick", function()
    if SaveTree() then
        box.link:SetText("")
        box:Hide()
    end
end)
box.link:SetScript("OnEnterPressed", ImportFromBox)
box.link:SetScript("OnEscapePressed", function() box:Hide() end)
-- un lien complet (« #tc-...~version ») vient d'être collé : importé sans attendre ni Entrée ni clic
box.link:SetScript("OnTextChanged", function(self, userInput)
    box.status:SetText("")
    if userInput and (self:GetText() or ""):find("#tc%-%w+~%d+%-%x") then ImportFromBox() end
end)

-- Le bouton « Importer un build », dans le coin en bas à droite de la fenêtre des talents tant qu'elle est
-- ouverte. Celle de WoW Forever couvre presque tout l'écran : au-dessus d'elle, il n'y a pas la place ; en
-- bas à gauche, AllClassPlan écrit son prochain talent. Même plan que le cadre vert, sinon la fenêtre le
-- cacherait.
local winBtn = CQ.MakeButton(UIParent, "Importer un build", "Import a build", 140, 0.18, 0.49, 0.29)
box.windowButton = winBtn
winBtn:SetFrameStrata("FULLSCREEN_DIALOG")
winBtn:SetClampedToScreen(true)
winBtn:SetScript("OnClick", ShowImportBox)
winBtn:Hide()

PlaceImportButton = function(root, shown)
    if shown and DB and DB.talents.on then
        winBtn.root = root
        winBtn:ClearAllPoints()
        winBtn:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", -16, 10)
        winBtn:Show()
    elseif winBtn.root == root then
        winBtn:Hide()
        winBtn.root = nil
    end
end

------------------------------------------------------------------ commande /chill talents
local function OnOff(v)
    return v and ("|cff55ff55" .. T("activé", "on") .. "|r") or ("|cffff5555" .. T("désactivé", "off") .. "|r")
end

local function Choose(n)
    local list = ClassBuilds()
    local b = list[n]
    if not b then PrintBuilds() return end
    DB.talents.choice[CharKey()] = b.key
    lastAnnounce = nil
    Print(T("Build choisi : ", "Build chosen: ") .. "|cffffd100" .. BuildName(b) .. "|r")
    safe("talents", RefreshGlow)
    PrintGuide()
end

-- bouton des options : passe au build suivant de la classe
local function CycleBuild()
    local list, cur = ClassBuilds(), CurrentBuild()
    if #list == 0 then NoBuild() return end
    local idx = 1
    for i, b in ipairs(list) do if b == cur then idx = i end end
    Choose(idx % #list + 1)
end

-- arg : en minuscules sans accents (Options.lua) ; raw : le même texte tel que tapé (le lien garde sa casse)
local function TalentsCommand(arg, raw)
    local word, rest = (arg or ""):match("^(%S*)%s*(.-)$")
    if word == "export" or word == "exporter" or word == "arbre" or word == "tree" then
        Export()
    elseif word == "importer" or word == "import" or word == "coller" or word == "paste" then
        local link, name = (raw or ""):match("^%S+%s*(%S*)%s*(.-)%s*$")
        if link and link ~= "" then ImportCommand(link, name) else ShowImportBox() end
    elseif (raw or ""):find("#tc%-") then                   -- « /chill talents <lien> » : importé aussi
        ImportCommand(raw:match("^%s*(%S+)%s*(.-)%s*$"))
    elseif word == "enregistrer" or word == "sauver" or word == "sauvegarder" or word == "garder" or word == "save" then
        SaveTree((raw or ""):match("^%S+%s*(.-)%s*$"))
    elseif word == "supprimer" or word == "suppr" or word == "effacer" or word == "delete" or word == "del" or word == "remove" then
        local n = tonumber(rest)
        if n then DeleteBuild(n) else PrintBuilds() end
    elseif word == "liste" or word == "list" or word == "builds" then
        PrintBuilds()
    elseif word == "choisir" or word == "choix" or word == "choose" or word == "build" then
        local n = tonumber(rest)
        if n then Choose(n) else PrintBuilds() end
    elseif word == "off" or word == "non" or word == "on" or word == "oui" then
        DB.talents.on = (word == "on" or word == "oui")
        safe("talents", RefreshGlow)
        if not DB.talents.on then winBtn:Hide() end
        Print(T("Guide de talents ", "Talent guide ") .. OnOff(DB.talents.on))
    else
        PrintGuide()
    end
end

CQ.TalentsCommand, CQ.PrintTalents, CQ.ExportTalents, CQ.CycleBuild = TalentsCommand, PrintGuide, Export, CycleBuild
CQ.ImportBuildBox, CQ.SaveTalentTree, CQ.PrintTalentBuilds = ShowImportBox, SaveTree, PrintBuilds
CQ.RefreshTalentGlow = function() safe("talents", RefreshGlow) end
-- pour la feuille de route (Route.lua) : le build suivi (clé, nom, choisi par le joueur ?) et le choix par clé
CQ.CurrentBuildInfo = function()
    local b, chosen = CurrentBuild()
    if b then return b.key, BuildName(b), chosen end
end
CQ.ChooseBuildKey = function(key)
    for i, b in ipairs(ClassBuilds()) do
        if b.key == key then Choose(i) return true end
    end
    return false
end

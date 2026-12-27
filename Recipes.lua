-- ChillQuest - origine des composants (fenêtre des métiers).
-- Quand une recette est sélectionnée, un panneau (à gauche de la fenêtre des métiers) liste ses composants :
-- combien tu en as, et OÙ les trouver (vendeurs, monstres, objets du monde). Les données viennent de la base
-- de l'addon QuestieDB (si elle est installée) + des vendeurs que tu as visités toi-même (DB.vendorsSeen).
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, SetL, Print, safe, On = CQ.T, CQ.SetL, CQ.Print, CQ.safe, CQ.On
local TipHide, TomTomOK, PlayerPos = CQ.TipHide, CQ.TomTomOK, CQ.PlayerPos
local DB
CQ.UseDB(function(db) DB = db end)

local function QDB(kind, id, field)
    local lib = _G.LibQuestieDB
    local ent = lib and lib[kind]
    if not (ent and ent.Get) then return nil end
    local ok, v = pcall(ent.Get, id, field)
    if ok then return v end
    return nil
end

local function AreaName(id)
    if type(id) ~= "number" or id == 0 then return nil end
    local ok, n = pcall(function() return C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(id) end)
    if ok and type(n) == "string" and n ~= "" then return n end
    return nil
end

local function NpcFriendly(id)       -- écarte les vendeurs de la faction adverse
    local f = QDB("Npc", id, "friendlyToFaction")
    if type(f) ~= "string" then return true end
    local grp = UnitFactionGroup and UnitFactionGroup("player")
    local letter = (grp == "Horde" and "H") or (grp == "Alliance" and "A") or nil
    return (not letter) or f:find(letter, 1, true) ~= nil
end

-- sources (PNJ ou objets du monde) d'un objet : { {kind, id, name, zone, here}, ... }, ceux de ta zone d'abord
local function CollectSources(ids, kind, factionFilter)
    local items, seen = {}, {}
    if type(ids) ~= "table" then return items end
    local zoneNow = (GetZoneText and GetZoneText()) or ""
    for _, id in pairs(ids) do
        if type(id) == "number" and (not factionFilter or NpcFriendly(id)) then
            local name = QDB(kind, id, "name")
            if type(name) == "string" and name ~= "" then
                local zone = AreaName(QDB(kind, id, "zoneID"))
                local key = name .. "|" .. (zone or "")
                if not seen[key] then
                    seen[key] = true
                    items[#items + 1] = { kind = kind, id = id, name = name, zone = zone, here = (zone ~= nil and zone == zoneNow) }
                end
            end
        end
    end
    table.sort(items, function(a, b)
        if a.here ~= b.here then return a.here end
        return a.name < b.name
    end)
    return items
end

local LINK = "|cff9fd5ff"     -- couleur des lignes cliquables (point TomTom)

-- lignes d'origine d'un objet : { {text=, target=} } ; target = source cliquable
local function SourceRows(itemID)
    local rows = {}
    local function add(label, items, max)
        for i = 1, math.min(#items, max) do
            local e = items[i]
            local lead = (i == 1) and label or "      "
            rows[#rows + 1] = { text = lead .. LINK .. e.name .. (e.zone and (" (" .. e.zone .. ")") or "") .. "|r", target = e }
        end
        if #items > max then
            rows[#rows + 1] = { text = "|cff999999      " .. string.format(T("+%d autres", "+%d more"), #items - max) .. "|r" }
        end
    end
    local vend = CollectSources(QDB("Item", itemID, "vendors"), "Npc", true)
    add("|cff55ff55" .. T("Vendeur :", "Vendor:") .. "|r ", vend, 3)
    local seenV = DB and DB.vendorsSeen and DB.vendorsSeen[itemID]
    if seenV and seenV.n then
        local dup = false
        for _, e in ipairs(vend) do if e.name == seenV.n then dup = true end end
        if not dup then
            local where = seenV.n .. ((seenV.z and seenV.z ~= "") and (" (" .. seenV.z .. ")") or "")
            local t = (seenV.m and seenV.x and seenV.y) and { name = seenV.n, map = seenV.m, x = seenV.x, y = seenV.y } or nil
            rows[#rows + 1] = { text = "|cff55ff55" .. T("Vu chez un vendeur :", "Seen at a vendor:") .. "|r "
                .. (t and (LINK .. where .. "|r") or where), target = t }
        end
    end
    local drops = CollectSources(QDB("Item", itemID, "npcDrops"), "Npc", false)
    add("|cffffd100" .. T("Butin", "Drop") .. (#drops > 3 and string.format(T(" (%d monstres)", " (%d monsters)"), #drops) or "")
        .. T(" :", ":") .. "|r ", drops, 3)
    add("|cffffd100" .. T("Dans :", "In:") .. "|r ", CollectSources(QDB("Item", itemID, "objectDrops"), "Object", false), 2)
    if #rows == 0 then
        local hasDb = _G.LibQuestieDB ~= nil
        rows[#rows + 1] = { text = "|cff999999" .. (hasDb and T("Origine inconnue (métier, quête ou récompense).",
                "Unknown source (profession, quest or reward).")
            or T("Base QuestieDB absente : visite un vendeur pour que je m'en souvienne.",
                "QuestieDB database missing: visit a vendor so I remember it.")) .. "|r" }
    end
    return rows
end

------------------------------------------------------------------ point TomTom vers une source
local function QuestieZoneDB()
    if not (QuestieLoader and QuestieLoader.ImportModule) then return nil end
    local ok, Z = pcall(QuestieLoader.ImportModule, QuestieLoader, "ZoneDB")
    if ok and type(Z) == "table" then return Z end
end

local function AreaToMap(areaId)            -- zone de la base Questie -> numéro de carte (TomTom)
    local Z = QuestieZoneDB()
    if Z and Z.GetUiMapIdByAreaId then
        local ok, m = pcall(Z.GetUiMapIdByAreaId, Z, areaId)
        if ok and type(m) == "number" and m > 0 then return m end
    end
end

-- toutes les positions d'une source : { {carte, x, y} } avec x, y entre 0 et 1 ; en donjon : son entrée
local function SourcePoints(t)
    if t.map then return { { t.map, t.x, t.y } } end
    local pts = {}
    local spawns = QDB(t.kind, t.id, "spawns")
    if type(spawns) ~= "table" then return pts end
    for area, list in pairs(spawns) do
        if type(list) == "table" then
            for _, c in ipairs(list) do
                if type(c) == "table" and c[1] and c[2] then
                    if c[1] == -1 or c[2] == -1 then
                        local Z = QuestieZoneDB()
                        local ok, ent = false, nil
                        if Z and Z.GetDungeonLocation then ok, ent = pcall(Z.GetDungeonLocation, Z, area) end
                        if ok and type(ent) == "table" then
                            for _, e in ipairs(ent) do
                                local m = type(e) == "table" and AreaToMap(e[1])
                                if m then pts[#pts + 1] = { m, e[2] / 100, e[3] / 100, dungeon = true } end
                            end
                        end
                    else
                        local m = AreaToMap(area)
                        if m then pts[#pts + 1] = { m, c[1] / 100, c[2] / 100 } end
                    end
                end
            end
        end
    end
    return pts
end

local function BestPoint(pts)              -- le plus proche sur ta carte, sinon le premier
    local pm, px, py = PlayerPos()
    local best, bd
    for _, p in ipairs(pts) do
        local d = 10
        if pm and p[1] == pm then d = (px and ((p[2] - px) ^ 2 + (p[3] - py) ^ 2)) or 0.5 end
        if not bd or d < bd then best, bd = p, d end
    end
    return best
end

local compWp      -- dernier point TomTom posé depuis le panneau des composants

local function PointToSource(t)
    local p = BestPoint(SourcePoints(t))
    if not p then
        Print(string.format(T("Position inconnue pour %s (pas de coordonnées dans la base).",
            "Unknown position for %s (no coordinates in the database)."), t.name))
        return
    end
    local title = t.name .. (p.dungeon and T(" (entrée du donjon)", " (dungeon entrance)") or "")
    local mi = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(p[1])
    local mapName = (mi and mi.name) or string.format(T("carte %d", "map %d"), p[1])
    if TomTomOK() then
        if compWp and CQ.TomTom.RemoveWaypoint then pcall(CQ.TomTom.RemoveWaypoint, CQ.TomTom, compWp) end
        compWp = CQ.TomTom:AddWaypoint(p[1], p[2], p[3], { title = title, from = "ChillQuest", persistent = false, crazy = true })
    elseif C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(p[1], p[2], p[3]))
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
    end
    Print(string.format(T("Point vers |cffffd100%s|r : %s %.1f %.1f", "Waypoint to |cffffd100%s|r: %s %.1f %.1f"),
        title, mapName, p[2] * 100, p[3] * 100))
end

CQ.PointToSource = PointToSource        -- (aussi pour la fête du Voile d'hiver, WinterVeil.lua)
CQ.QDB, CQ.AreaName = QDB, AreaName

local function ItemHave(id)
    local ok, n = pcall(function()
        if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id, true, false, true) end
        return GetItemCount(id, true)
    end)
    return (ok and tonumber(n)) or 0
end

------------------------------------------------------------------ le panneau
local recipeOwner, recipePanel, recipeSelected = {}, nil, nil
local recipeRetry = false
local rowPool = {}

-- lignes du panneau pour une recette : { {text=, target=} }
local function BuildRecipeRows(recipeID)
    local ok, schem = pcall(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
    if not ok or type(schem) ~= "table" or not schem.reagentSlotSchematics then return nil end
    local basic = (Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic) or 1
    local rows, pending = {}, false
    local cost, unknown = 0, 0         -- coût des composants (prix de l'hôtel des ventes), composants sans prix
    for _, slot in ipairs(schem.reagentSlotSchematics) do
        local r = slot.reagents and slot.reagents[1]
        local id = r and r.itemID
        if id and (slot.reagentType == nil or slot.reagentType == basic) then
            local need = slot.quantityRequired or 1
            local p = CQ.AHPrice and CQ.AHPrice(id)
            if p then cost = cost + p * need else unknown = unknown + 1 end
            local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
            if not name then
                pending = true
                if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
                name = QDB("Item", id, "name") or string.format(T("objet %d", "item %d"), id)
            end
            local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
            local have = ItemHave(id)
            local state = (have >= need) and ("|cff55ff55" .. have .. "/" .. need .. "|r")
                or ("|cffff5555" .. have .. "/" .. need .. string.format(T(" (il manque %d)", " (%d missing)"), need - have) .. "|r")
            if #rows > 0 then rows[#rows + 1] = { text = " ", gap = true } end
            rows[#rows + 1] = { text = (icon and ("|T" .. icon .. ":14|t ") or "") .. "|cffffffff" .. name .. "|r  " .. state }
            for _, row in ipairs(SourceRows(id)) do
                row.text = "   " .. row.text
                rows[#rows + 1] = row
            end
        end
    end
    if #rows == 0 then return nil end
    local profit = CQ.CraftProfitRows and CQ.CraftProfitRows(schem, cost, unknown)
    if profit then
        rows[#rows + 1] = { text = " ", gap = true }
        for _, row in ipairs(profit) do rows[#rows + 1] = row end
    end
    return rows, pending
end

-- profit d'une fabrication (idée du 21/12, comme CraftProfit) : ce que coûtent les composants à l'hôtel des
-- ventes, ce que vaut l'objet fabriqué (hôtel des ventes, sinon le marchand), et la différence. Rien si
-- ChillQuest ne connaît aucun prix (aller voir l'hôtel des ventes pour qu'il les retienne).
function CQ.CraftProfitRows(schem, cost, unknown)
    if not (DB and DB.ah and DB.ah.on and DB.ah.profit ~= false) then return nil end
    local out = schem.outputItemID
    if not out then return nil end
    local qty = ((schem.quantityMin or 1) + (schem.quantityMax or schem.quantityMin or 1)) / 2
    local value, src = CQ.AHPrice and CQ.AHPrice(out), T("hôtel des ventes", "auction house")
    if cost == 0 and not value then return nil end       -- aucun prix de l'hôtel des ventes : rien à dire
    if not value then
        local okI, _, _, _, _, _, _, _, _, _, _, sell = pcall(C_Item.GetItemInfo, out)
        if okI and tonumber(sell) and sell > 0 then value, src = sell, T("marchand", "vendor") end
    end
    local M = CQ.Money
    local rows = { { text = "|cffffd100" .. T("Profit de la fabrication", "Crafting profit") .. "|r" } }
    local partial = unknown > 0 and string.format(T(" |cff999999(%d composant(s) sans prix)|r", " |cff999999(%d reagent(s) without a price)|r"), unknown) or ""
    rows[#rows + 1] = { text = "   " .. T("Coût des composants : ", "Reagents cost: ") .. M(cost) .. partial }
    if value then
        local total = math.floor(value * qty + 0.5)
        rows[#rows + 1] = { text = "   " .. T("Valeur de l'objet : ", "Item value: ") .. M(total) .. " |cff999999(" .. src .. ")|r" }
        if unknown == 0 then
            local diff = total - cost
            rows[#rows + 1] = { text = "   " .. (diff >= 0 and ("|cff55ff55" .. T("Gain : ", "Profit: ") .. M(diff))
                or ("|cffff5555" .. T("Perte : ", "Loss: ") .. M(-diff))) .. "|r" }
        end
    else
        rows[#rows + 1] = { text = "   |cff999999" .. T("Valeur de l'objet inconnue : regarde-le à l'hôtel des ventes.",
            "Item value unknown: look it up at the auction house.") .. "|r" }
    end
    return rows
end

local function GetRow(i)
    local b = rowPool[i]
    if b then return b end
    b = CreateFrame("Button", nil, recipePanel)
    b.txt = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.txt:SetPoint("TOPLEFT")
    b.txt:SetJustifyH("LEFT")
    b.txt:SetWordWrap(true)
    b:SetScript("OnClick", function(self)
        if self.target then safe("tomtom", PointToSource, self.target) end
    end)
    b:SetScript("OnEnter", function(self)
        if not self.target then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.target.name, 1, 1, 1)
        GameTooltip:AddLine(TomTomOK() and T("Clic : flèche TomTom vers le plus proche", "Click: TomTom arrow to the nearest one")
            or T("Clic : point sur la carte", "Click: map waypoint"), 0.6, 0.8, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", TipHide)
    rowPool[i] = b
    return b
end

-- emplacement : position choisie par glisser-déposer, sinon à gauche de la fenêtre des métiers s'il y a la
-- place, sinon à droite (après le panneau de CallipsoUsedIn s'il est installé)
local function PlaceRecipePanel()
    recipePanel:ClearAllPoints()
    local pos = DB and DB.recipes and DB.recipes.pos
    if pos and pos[1] then
        recipePanel:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
        return
    end
    if DB and DB.recipes and DB.recipes.locked then
        recipePanel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -120)
        return
    end
    local left = tonumber(ProfessionsFrame:GetLeft()) or 0
    if left >= 370 then
        recipePanel:SetPoint("TOPRIGHT", ProfessionsFrame, "TOPLEFT", -2, -24)
    else
        local dx = 2
        local okc, loaded = pcall(function() return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("CallipsoUsedIn") end)
        if okc and loaded then dx = 276 end
        recipePanel:SetPoint("TOPLEFT", ProfessionsFrame, "TOPRIGHT", dx, -24)
    end
end

-- verrouillé : le panneau quitte la fenêtre des métiers (reste affiché même fenêtre fermée) et ne bouge plus
local function ApplyRecipeLock()
    if not recipePanel then return end
    local locked = DB and DB.recipes and DB.recipes.locked
    if locked then
        recipePanel:SetParent(UIParent)
        recipePanel:SetMovable(false)
        recipePanel:RegisterForDrag()
    else
        if ProfessionsFrame then recipePanel:SetParent(ProfessionsFrame) end
        recipePanel:SetMovable(true)
        recipePanel:RegisterForDrag("LeftButton")
    end
    if recipePanel.lockBtn then
        recipePanel.lockBtn.txt:SetText(locked and ("|cff55ff55" .. T("Verrouillé", "Locked") .. "|r")
            or ("|cffaaaaaa" .. T("Verrouiller", "Lock") .. "|r"))
    end
end

-- taille du texte (boutons A- / A+ du panneau) : la largeur du panneau suit
local function ApplyRecipeFont()
    if not recipePanel then return end
    local size = tonumber(DB and DB.recipes and DB.recipes.size) or 12
    size = math.max(9, math.min(24, size))
    local w = math.floor(380 * size / 12)
    recipePanel:SetWidth(w)
    recipePanel.textSize, recipePanel.textWidth = size, w - 20
    local alpha = tonumber(DB and DB.recipes and DB.recipes.alpha) or 0.8
    alpha = math.max(0.1, math.min(1, alpha))
    if recipePanel.bg then recipePanel.bg:SetColorTexture(0, 0, 0, alpha) end
end

-- petit bouton texte du haut du panneau
local function PanelButton(w, x, y, font, justify)
    local b = CreateFrame("Button", nil, recipePanel)
    b:SetSize(w, 16)
    b:SetPoint("TOPRIGHT", x, y)
    b.txt = b:CreateFontString(nil, "OVERLAY", font)
    b.txt:SetAllPoints()
    if justify then b.txt:SetJustifyH(justify) end
    return b
end

local RenderRecipePanel

local function BuildRecipePanel()
    recipePanel = CreateFrame("Frame", "ChillQuestRecipes", ProfessionsFrame)
    recipePanel:SetWidth(360)
    recipePanel:SetFrameStrata("HIGH")
    recipePanel:SetClampedToScreen(true)
    recipePanel:EnableMouse(true)
    recipePanel:SetMovable(true)
    recipePanel:RegisterForDrag("LeftButton")
    recipePanel:SetScript("OnDragStart", function(self) self:StartMoving() end)
    recipePanel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local l, t = self:GetLeft(), self:GetTop()
        if l and t and DB and DB.recipes then DB.recipes.pos = { "TOPLEFT", "BOTTOMLEFT", l, t } end
    end)
    local bg = recipePanel:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.8)
    if CQ.Dress then CQ.Dress(bg, 0.88) end      -- allure commune (24/12)
    recipePanel.bg = bg
    local title = recipePanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", 10, -24)
    SetL(title, "|cffffd100Composants : où les trouver|r", "|cffffd100Reagents: where to find them|r")
    -- croix : ferme le panneau (et le déverrouille) ; il reviendra à la prochaine recette choisie
    local xb = PanelButton(16, -6, -6, "GameFontNormal")
    xb.txt:SetText("|cffff5555X|r")
    xb:SetScript("OnClick", function()
        if DB and DB.recipes then DB.recipes.locked = false end
        ApplyRecipeLock()
        recipePanel:Hide()
    end)
    -- replacer : position par défaut
    local rb = PanelButton(54, -26, -6, "GameFontHighlightSmall", "RIGHT")
    SetL(rb.txt, "|cffaaaaaaReplacer|r", "|cffaaaaaaReset|r")
    rb:SetScript("OnClick", function()
        if DB and DB.recipes then DB.recipes.pos = nil end
        PlaceRecipePanel()
    end)
    local lb = PanelButton(74, -84, -6, "GameFontHighlightSmall", "RIGHT")
    lb:SetScript("OnClick", function()
        if not (DB and DB.recipes) then return end
        DB.recipes.locked = not DB.recipes.locked
        if DB.recipes.locked and not DB.recipes.pos then      -- on fige l'endroit où il est maintenant
            local l, t = recipePanel:GetLeft(), recipePanel:GetTop()
            if l and t then DB.recipes.pos = { "TOPLEFT", "BOTTOMLEFT", l, t } end
        end
        ApplyRecipeLock()
        PlaceRecipePanel()
    end)
    recipePanel.lockBtn = lb
    -- 2e ligne : opacité du fond (Fond - / Fond +)
    local lab = recipePanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lab:SetPoint("TOPRIGHT", -52, -24)
    SetL(lab, "Fond", "Opacity")
    for _, d in ipairs({ { "+", 0.1, -8 }, { "-", -0.1, -30 } }) do
        local ob = PanelButton(18, d[3], -22, "GameFontNormal")
        ob.txt:SetText(d[1])
        ob:SetScript("OnClick", function()
            if not (DB and DB.recipes) then return end
            local cur = tonumber(DB.recipes.alpha) or 0.8
            DB.recipes.alpha = math.floor(math.max(0.1, math.min(1, cur + d[2])) * 10 + 0.5) / 10
            RenderRecipePanel()
        end)
    end
    -- + Courses : la recette dans la liste de courses
    local cb = PanelButton(70, -110, -22, "GameFontHighlightSmall", "RIGHT")
    SetL(cb.txt, "|cff88ccff+ Courses|r", "|cff88ccff+ Shopping|r")
    cb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(T("Ajouter cette recette à ta liste de courses", "Add this recipe to your shopping list"), 1, 1, 1)
        GameTooltip:AddLine(T("Clic droit : voir la liste", "Right-click: show the list"), 0.6, 0.8, 1)
        GameTooltip:Show()
    end)
    cb:SetScript("OnLeave", TipHide)
    cb:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    cb:SetScript("OnClick", function(_, button)
        if button == "RightButton" then CQ.ShopPrint() elseif recipeSelected then CQ.ShopAdd(recipeSelected) end
    end)
    recipePanel.shopBtn = cb
    -- A- / A+ : taille du texte
    for _, d in ipairs({ { "A+", 1, -160 }, { "A-", -1, -178 } }) do
        local sb = PanelButton(18, d[3], -6, "GameFontNormalSmall")
        sb.txt:SetText(d[1])
        sb:SetScript("OnClick", function()
            if not (DB and DB.recipes) then return end
            local cur = tonumber(DB.recipes.size) or 12
            DB.recipes.size = math.max(9, math.min(24, cur + d[2]))
            RenderRecipePanel()
        end)
    end
end

RenderRecipePanel = function()
    local locked = DB and DB.recipes and DB.recipes.locked
    if not (DB and DB.recipes and DB.recipes.shown) or not recipeSelected or (not locked and not ProfessionsFrame) then
        if recipePanel then recipePanel:Hide() end
        return
    end
    if not recipePanel then BuildRecipePanel() end
    local rows, pending = BuildRecipeRows(recipeSelected)
    if not rows then recipePanel:Hide() return end
    ApplyRecipeLock()
    ApplyRecipeFont()
    PlaceRecipePanel()
    -- une ligne par élément ; les vendeurs, monstres et objets sont cliquables (point TomTom)
    local size, width = recipePanel.textSize or 12, recipePanel.textWidth or 360
    local y, all = -40, { T("Composants : où les trouver", "Reagents: where to find them") }
    for i, r in ipairs(rows) do
        local b = GetRow(i)
        b.target = r.target
        b:EnableMouse(r.target ~= nil)       -- les autres lignes laissent glisser le panneau
        b.txt:SetFont(STANDARD_TEXT_FONT, size, "")
        b.txt:SetWidth(width)
        b.txt:SetText(r.text)
        local h = r.gap and math.floor(size / 2) or b.txt:GetStringHeight()
        b:SetSize(width, h)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 10, y)
        b:Show()
        y = y - h - 1
        all[#all + 1] = r.text
    end
    for i = #rows + 1, #rowPool do rowPool[i]:Hide() end
    recipePanel.fullText = table.concat(all, "\n")      -- texte complet (tests)
    recipePanel:SetHeight(-y + 8)
    recipePanel:Show()
    if pending and not recipeRetry then      -- noms d'objets pas encore chargés : on relit un peu plus tard
        recipeRetry = true
        C_Timer.After(0.7, function() recipeRetry = false safe("recettes", RenderRecipePanel) end)
    end
end

------------------------------------------------------------------ liste de courses (suggestion du 20/12)
-- « + Courses » dans le panneau d'une recette : ses composants vont dans une liste gardée pour le compte
-- (DB.shop), lisible partout (/chill courses, Options > Métiers) : ce qu'il manque encore, en comptant tes
-- sacs, ta banque et ce qu'ont tes autres personnages. Quand tu as tout pour une recette : un message.
local function AltHave(id)
    local n = 0
    for _, o in ipairs(CQ.AltsOwners and CQ.AltsOwners(id, false) or {}) do n = n + o.total end
    return n
end

local function ShopAdd(recipeID)
    local ok, schem = pcall(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
    if not ok or type(schem) ~= "table" or not schem.reagentSlotSchematics then return end
    local basic = (Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic) or 1
    local list = {}
    for _, slot in ipairs(schem.reagentSlotSchematics) do
        local r = slot.reagents and slot.reagents[1]
        if r and r.itemID and (slot.reagentType == nil or slot.reagentType == basic) then
            list[#list + 1] = { id = r.itemID, need = slot.quantityRequired or 1,
                name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(r.itemID)) or nil }
        end
    end
    if #list == 0 then return end
    DB.shop = DB.shop or {}
    local e = DB.shop[recipeID]
    if e then e.n = e.n + 1 else DB.shop[recipeID] = { name = schem.name or ("#" .. recipeID), n = 1, reagents = list, out = schem.outputItemID } end
    e = DB.shop[recipeID]
    e.done = nil
    Print(string.format(T("Ajouté à ta liste de courses : |cffffd100%s|r x%d  ", "Added to your shopping list: |cffffd100%s|r x%d  "), e.name, e.n)
        .. CQ.Link("Voir la liste", "Show the list", "shoplist", function() CQ.ShopOpen() end))
    if CQ.ShopRender then CQ.ShopRender() end
end
CQ.ShopAdd = function(id) safe("courses", ShopAdd, id) end

-- composants de toute la liste, additionnés : { {id, name, need, have, alts} }
local function ShopTotals()
    local byId, order = {}, {}
    for _, e in pairs(DB.shop or {}) do
        for _, r in ipairs(e.reagents) do
            local t = byId[r.id]
            if not t then
                t = { id = r.id, name = r.name, need = 0 }
                byId[r.id] = t
                order[#order + 1] = t
            end
            t.need = t.need + r.need * (e.n or 1)
            t.name = t.name or r.name
        end
    end
    for _, t in ipairs(order) do
        t.name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(t.id)) or t.name or ("#" .. t.id)
        t.have, t.alts = ItemHave(t.id), AltHave(t.id)
    end
    table.sort(order, function(a, b) return a.name < b.name end)
    return order
end

-- combien de composants manquent encore (pour ouvrir la liste à l'hôtel des ventes)
CQ.ShopMissing = function()
    if not (DB and next(DB.shop or {})) then return 0 end
    local n = 0
    for _, c in ipairs(ShopTotals()) do if c.need > c.have then n = n + 1 end end
    return n
end

-- La liste dans sa propre fenêtre (demandé le 20/12 : « mieux dans une fenêtre dédiée ») : les recettes
-- (un clic sur la croix en retire une), puis les composants additionnés, rouges tant qu'il en manque.
-- Elle se met à jour toute seule quand tes sacs changent.
local shopWin
local ShopRender
local function ShopRow(i)
    shopWin.rows = shopWin.rows or {}
    local r = shopWin.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, shopWin)
    r:SetSize(316, 18)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(16, 16)
    r.icon:SetPoint("LEFT")
    r.txt = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.txt:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.txt:SetPoint("RIGHT", -22, 0)
    r.txt:SetJustifyH("LEFT")
    r.txt:SetWordWrap(false)
    r.del = CreateFrame("Button", nil, r)
    r.del:SetSize(16, 16)
    r.del:SetPoint("RIGHT")
    r.del.t = r.del:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    r.del.t:SetAllPoints()
    r.del.t:SetText("|cffff5555x|r")
    r.del:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(T("En retirer une", "Remove one"), 1, 1, 1)
        GameTooltip:Show()
    end)
    r.del:SetScript("OnLeave", TipHide)
    r.del:SetScript("OnClick", function(self)
        local e = DB.shop[self.rid]
        if e then
            e.n = (e.n or 1) - 1
            if e.n <= 0 then DB.shop[self.rid] = nil end
        end
        ShopRender()
    end)
    -- « HV » : chercher ce composant à l'hôtel des ventes (seulement quand il est ouvert)
    r.ah = CreateFrame("Button", nil, r)
    r.ah:SetSize(22, 16)
    r.ah:SetPoint("RIGHT")
    r.ah.t = r.ah:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    r.ah.t:SetAllPoints()
    r.ah.t:SetText("|cff71d5ff" .. T("HV", "AH") .. "|r")
    r.ah:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(T("Chercher à l'hôtel des ventes", "Search the auction house"), 1, 1, 1)
        GameTooltip:Show()
    end)
    r.ah:SetScript("OnLeave", TipHide)
    r.ah:SetScript("OnClick", function(self) if self.id then CQ.AHSearch(self.id, self.name) end end)
    r.ah:Hide()
    shopWin.rows[i] = r
    return r
end

local function BuildShopWin()
    shopWin = CreateFrame("Frame", "ChillQuestShop", UIParent)
    shopWin:SetSize(340, 120)
    shopWin:SetPoint("CENTER", -300, 60)
    shopWin:SetFrameStrata("HIGH")
    shopWin:EnableMouse(true)
    shopWin:SetToplevel(true)
    shopWin.bg = shopWin:CreateTexture(nil, "BACKGROUND")
    shopWin.bg:SetAllPoints()
    shopWin.bg:SetColorTexture(0.05, 0.05, 0.07, 0.92)
    CQ.Skin(shopWin, true)
    CQ.Movable(shopWin, "shop")
    local title = shopWin:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", 0, -10)
    SetL(title, "Liste de courses", "Shopping list")
    shopWin.clear = CQ.MakeButton(shopWin, "Vider la liste", "Clear the list", 120, 0.45, 0.2, 0.2)
    shopWin.clear:SetPoint("BOTTOMRIGHT", -12, 10)
    shopWin.clear:SetScript("OnClick", function() CQ.ShopClear() end)
    shopWin.status = shopWin:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    shopWin.status:SetPoint("BOTTOMLEFT", 14, 38)
    shopWin.status:SetPoint("RIGHT", -12, 0)
    shopWin.status:SetJustifyH("LEFT")
    shopWin:SetScript("OnHide", function() end)
    if UISpecialFrames then table.insert(UISpecialFrames, "ChillQuestShop") end    -- Échap la ferme
    shopWin:Hide()
end

ShopRender = function()
    if not (shopWin and shopWin:IsShown()) then return end
    local y, i, all = -32, 0, {}
    local function Line(text, icon, rid, gap, ahId, ahName)
        i = i + 1
        local r = ShopRow(i)
        r.ah.id, r.ah.name = ahId, ahName
        r.ah:SetShown(ahId ~= nil and CQ.ahOpen == true)
        r:ClearAllPoints()
        y = y - (gap or 0)
        r:SetPoint("TOPLEFT", 12, y)
        r.icon:SetTexture(icon)
        r.icon:SetShown(icon ~= nil)
        r.txt:SetText(text)
        r.del.rid = rid
        r.del:SetShown(rid ~= nil)
        r:Show()
        y = y - 19
        all[#all + 1] = text
    end
    local rec = {}
    for rid, e in pairs(DB.shop or {}) do rec[#rec + 1] = { rid = rid, e = e } end
    table.sort(rec, function(a, b) return a.e.name < b.e.name end)
    if #rec == 0 then
        Line("|cffaaaaaa" .. T("Vide. Dans la fenêtre des métiers : une recette, puis « + Courses ».",
            "Empty. In the professions window: a recipe, then \"+ Shopping\".") .. "|r")
    else
        Line("|cffffd100" .. T("Recettes", "Recipes") .. "|r")
        for _, x in ipairs(rec) do
            local icon = x.e.out and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(x.e.out) or nil
            Line(x.e.name .. ((x.e.n or 1) > 1 and ("  |cffaaaaaax" .. x.e.n .. "|r") or ""), icon, x.rid)
        end
        Line("|cffffd100" .. T("Composants", "Reagents") .. "|r", nil, nil, 6)
        local missing, cost, priced = 0, 0, 0
        for _, c in ipairs(ShopTotals()) do
            local left = c.need - c.have
            local txt
            if left <= 0 then
                txt = "|cff55ff55" .. c.name .. "  " .. c.need .. "/" .. c.need .. "|r"
            else
                missing = missing + 1
                txt = "|cffff5555" .. c.name .. "  " .. c.have .. "/" .. c.need .. string.format(T(" (il manque %d)", " (%d missing)"), left) .. "|r"
                if c.alts > 0 then txt = txt .. "|cff999999" .. string.format(T(" · %d chez tes autres personnages", " · %d on your other characters"), c.alts) .. "|r" end
                local p = CQ.AHPrice and CQ.AHPrice(c.id)
                if p then cost, priced = cost + p * left, priced + 1 end
            end
            Line(txt, C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(c.id) or nil, nil, nil,
                left > 0 and c.id or nil, c.name)
        end
        if missing == 0 then
            shopWin.status:SetText("|cff55ff55" .. T("Tu as tout !", "You have everything!") .. "|r")
        elseif priced > 0 then           -- coût estimé avec les prix vus à l'hôtel des ventes
            shopWin.status:SetText(string.format(T("À acheter : environ %s", "To buy: about %s"), CQ.Money(cost))
                .. (priced < missing and ("|cff999999 " .. string.format(T("(%d sans prix)", "(%d unpriced)"), missing - priced) .. "|r") or ""))
            all[#all + 1] = shopWin.status:GetText()
        else
            shopWin.status:SetText("")
        end
    end
    if #rec == 0 then shopWin.status:SetText("") end
    for k = i + 1, #(shopWin.rows or {}) do shopWin.rows[k]:Hide() end
    shopWin:SetHeight(-y + 66)
    shopWin.fullText = table.concat(all, "\n")        -- texte complet (tests)
end

local function ShopPrint()                -- ouvre / ferme la fenêtre (le nom reste : boutons, lien, /chill courses)
    if not shopWin then BuildShopWin() end
    if shopWin:IsShown() then shopWin:Hide() return end
    shopWin:Show()
    ShopRender()
end
CQ.ShopPrint = function() safe("courses", ShopPrint) end
CQ.ShopRender = function() safe("courses", ShopRender) end
CQ.ShopOpen = function()
    if not shopWin then BuildShopWin() end
    shopWin:Show()
    safe("courses", ShopRender)
end
CQ.ShopClear = function()
    DB.shop = {}
    Print(T("Liste de courses vidée.", "Shopping list cleared."))
    safe("courses", ShopRender)
end
-- tout est là pour une recette de la liste : on le dit une fois
local function ShopCheck()
    for _, e in pairs(DB.shop or {}) do
        if not e.done then
            local all = true
            for _, r in ipairs(e.reagents) do
                if ItemHave(r.id) < r.need * (e.n or 1) then all = false break end
            end
            if all then
                e.done = true
                Print(string.format(T("|cff55ff55Courses : tu as tout pour|r %s", "|cff55ff55Shopping: you have everything for|r %s"), e.name))
            end
        end
    end
end
CQ.ShopCheck = function() if DB then safe("courses", ShopCheck) end end
------------------------------------------------------------------ vendeurs visités
local function LearnVendor()
    if not DB or not GetMerchantNumItems or not GetMerchantItemLink then return end
    local npc = UnitName("npc") or UnitName("target")
    if type(npc) ~= "string" or npc == "" then return end
    DB.vendorsSeen = DB.vendorsSeen or {}
    local zone, count = GetZoneText() or "", 0
    local m, x, y = PlayerPos()                  -- où tu es = où est le vendeur (pour le point TomTom)
    for _ in pairs(DB.vendorsSeen) do count = count + 1 end
    for i = 1, GetMerchantNumItems() do
        local link = GetMerchantItemLink(i)
        local id = link and tonumber(link:match("item:(%d+)"))
        if id then
            local old = DB.vendorsSeen[id]
            if old and old.n == npc and not old.m and x then      -- ancienne entrée sans position : on complète
                old.m, old.x, old.y = m, x, y
            elseif not old and count < 4000 then
                DB.vendorsSeen[id] = { n = npc, z = zone, m = x and m or nil, x = x, y = y }
                count = count + 1
            end
        end
    end
end

-- Boutons « + Courses » et « Liste de courses » collés sous la fenêtre des métiers (vu le 20/12 : le bouton
-- du panneau des composants passait inaperçu, le panneau ayant été déplacé à l'autre bout de l'écran).
local shopBar
local function BuildShopBar()
    if shopBar or not ProfessionsFrame then return end
    shopBar = CreateFrame("Frame", "ChillQuestShopBar", ProfessionsFrame)
    shopBar:SetSize(250, 24)
    shopBar:SetPoint("TOPRIGHT", ProfessionsFrame, "BOTTOMRIGHT", 0, -2)
    local add = CQ.MakeButton(shopBar, "+ Courses", "+ Shopping", 120, 0.18, 0.49, 0.29)
    add:SetPoint("RIGHT")
    add:SetScript("OnClick", function() if recipeSelected then CQ.ShopAdd(recipeSelected) end end)
    add:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(T("Ajouter cette recette à ta liste de courses", "Add this recipe to your shopping list"), 1, 1, 1)
        GameTooltip:Show()
    end)
    add:SetScript("OnLeave", TipHide)
    local list = CQ.MakeButton(shopBar, "Liste de courses", "Shopping list", 124, 0.23, 0.33, 0.5)
    list:SetPoint("RIGHT", add, "LEFT", -6, 0)
    list:SetScript("OnClick", function() CQ.ShopPrint() end)
    shopBar.add, shopBar.list = add, list
end
CQ.BuildShopBar = function() safe("courses", BuildShopBar) end

------------------------------------------------------------------ événements
pcall(function()
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("ProfessionsRecipeListMixin.Event.OnRecipeSelected", function(_, recipeInfo)
            safe("recettes", function()
                if not recipeInfo or not recipeInfo.recipeID then return end
                recipeSelected = recipeInfo.recipeID
                if DB and DB.recipes then DB.recipes.last = recipeSelected end
                BuildShopBar()
                RenderRecipePanel()
            end)
        end, recipeOwner)
    end
end)

On("PLAYER_LOGIN", function()
    C_Timer.After(7, function()      -- panneau des composants verrouillé : il revient après /reload ou connexion
        if DB.recipes and DB.recipes.locked and DB.recipes.last then
            recipeSelected = DB.recipes.last
            safe("recettes", RenderRecipePanel)
        end
    end)
end)

-- vendeur ouvert : on retient ce qu'il vend (origine des composants)
On("MERCHANT_SHOW", function() safe("vendeur", LearnVendor) end)
-- sacs modifiés : le panneau des composants se remet à jour
On("BAG_UPDATE_DELAYED", function()
    if recipePanel and recipePanel:IsShown() then safe("recettes", RenderRecipePanel) end
    CQ.ShopCheck()
    if CQ.ShopRender then CQ.ShopRender() end
end)

CQ.OnLanguage(function() if recipePanel and recipePanel:IsShown() then RenderRecipePanel() end end)
CQ.RenderRecipePanel = function() RenderRecipePanel() end

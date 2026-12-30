-- ChillQuest - passe-temps des trajets (demandé le 30/12) : sous la barre de vol ou de traversée, un bouton
-- ouvre deux petits jeux classiques à la souris, Memory (les paires) et le Taquin (les 15 cases à
-- remettre dans l'ordre). La fenêtre se ferme à l'arrivée et au combat ; la partie reste en place.
local ADDON, CQ = ...
local C_Timer = CQ.Timer
local T, safe, On = CQ.T, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local CELL, GAP, SIDE = 48, 4, 4
local ICONS = {
    "INV_Misc_Herb_07", "INV_Ore_Copper_01", "INV_Potion_51", "INV_Misc_Fish_02",
    "INV_Misc_Gem_Pearl_05", "INV_Misc_Food_14", "INV_Misc_Bag_08", "INV_Misc_Rune_01",
}
local BACK = "Interface\\Icons\\INV_Misc_QuestionMark"

local win = CreateFrame("Frame", "ChillQuestPastime", UIParent)
local board = SIDE * CELL + (SIDE - 1) * GAP
win:SetSize(board + 24, board + 92)
win:SetPoint("TOP", UIParent, "TOP", 0, -130)
win:SetFrameStrata("HIGH")
win:EnableMouse(true)
win.bg = win:CreateTexture(nil, "BACKGROUND")
win.bg:SetAllPoints()
win.bg:SetColorTexture(0.05, 0.05, 0.08, 0.95)
if CQ.Edge then CQ.Edge(win) end
win:Hide()
if CQ.Movable then CQ.Movable(win, "pastime") end

local status = win:CreateFontString(nil, "OVERLAY")
status:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
status:SetPoint("BOTTOM", win, "BOTTOM", 0, 36)
win.status = status

local cells = {}
local game = "memory"
local memory, taquin                 -- parties en cours
local Draw

------------------------------------------------------------------ Memory
local function NewMemory()
    local cards = {}
    for i = 1, SIDE * SIDE do cards[i] = math.floor((i + 1) / 2) end
    for i = #cards, 2, -1 do
        local j = math.random(i)
        cards[i], cards[j] = cards[j], cards[i]
    end
    memory = { cards = cards, found = {}, open = {}, tries = 0, pairs = 0 }
end
local function ClickMemory(i)
    local m = memory
    if m.found[i] or m.open[1] == i or #m.open >= 2 then return end
    m.open[#m.open + 1] = i
    if #m.open == 2 then
        m.tries = m.tries + 1
        local a, b = m.open[1], m.open[2]
        if m.cards[a] == m.cards[b] then
            m.found[a], m.found[b], m.open = true, true, {}
            m.pairs = m.pairs + 1
        else
            C_Timer.After(0.9, function() if memory == m then m.open = {} Draw() end end)
        end
    end
end

------------------------------------------------------------------ Taquin
-- case vide = 0 ; un clic sur une case voisine du vide la fait glisser
local function Neighbours(i)
    local out, row, col = {}, math.floor((i - 1) / SIDE), (i - 1) % SIDE
    if row > 0 then out[#out + 1] = i - SIDE end
    if row < SIDE - 1 then out[#out + 1] = i + SIDE end
    if col > 0 then out[#out + 1] = i - 1 end
    if col < SIDE - 1 then out[#out + 1] = i + 1 end
    return out
end
local function Solved(t)
    for i = 1, SIDE * SIDE - 1 do if t[i] ~= i then return false end end
    return true
end
-- mélangé par des glissements depuis l'ordre : la partie a toujours une solution
local function NewTaquin()
    local t = {}
    for i = 1, SIDE * SIDE do t[i] = i % (SIDE * SIDE) end
    local hole, from = SIDE * SIDE, nil
    for _ = 1, 120 do
        local n = Neighbours(hole)
        local pick = n[math.random(#n)]
        if pick == from then pick = n[math.random(#n)] end
        t[hole], t[pick] = t[pick], 0
        from, hole = hole, pick
    end
    if Solved(t) then t[hole], t[hole - 1] = t[hole - 1], 0 end
    taquin = { tiles = t, moves = 0 }
end
local function ClickTaquin(i)
    local t = taquin.tiles
    if Solved(t) or t[i] == 0 then return end
    for _, n in ipairs(Neighbours(i)) do
        if t[n] == 0 then
            t[n], t[i] = t[i], 0
            taquin.moves = taquin.moves + 1
            return
        end
    end
end

------------------------------------------------------------------ affichage
Draw = function()
    for i, c in ipairs(cells) do
        if game == "memory" then
            local shown = memory.found[i] or memory.open[1] == i or memory.open[2] == i
            c.icon:SetTexture(shown and ("Interface\\Icons\\" .. ICONS[memory.cards[i]]) or BACK)
            c.icon:SetAlpha(memory.found[i] and 0.45 or 1)
            c.icon:Show()
            c.num:SetText("")
            c.bg:SetColorTexture(0.15, 0.15, 0.2, 1)
        else
            local v = taquin.tiles[i]
            c.icon:Hide()
            c.num:SetText(v == 0 and "" or tostring(v))
            if v == 0 then c.bg:SetColorTexture(0, 0, 0, 0.4)
            elseif v == i then c.bg:SetColorTexture(0.16, 0.36, 0.2, 1)      -- à sa place
            else c.bg:SetColorTexture(0.2, 0.22, 0.34, 1) end
        end
    end
    if game == "memory" then
        status:SetText(memory.pairs == 8 and string.format(T("Gagné en %d essais !", "Won in %d tries!"), memory.tries)
            or string.format(T("Paires : %d/8, essais : %d", "Pairs: %d/8, tries: %d"), memory.pairs, memory.tries))
    else
        status:SetText(Solved(taquin.tiles) and string.format(T("Gagné en %d coups !", "Won in %d moves!"), taquin.moves)
            or string.format(T("Coups : %d", "Moves: %d"), taquin.moves))
    end
end

for i = 1, SIDE * SIDE do
    local c = CreateFrame("Button", "ChillQuestPastimeCell" .. i, win)
    c:SetSize(CELL, CELL)
    c:SetPoint("TOPLEFT", 12 + ((i - 1) % SIDE) * (CELL + GAP), -40 - math.floor((i - 1) / SIDE) * (CELL + GAP))
    c.bg = c:CreateTexture(nil, "BACKGROUND")
    c.bg:SetAllPoints()
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetPoint("TOPLEFT", 3, -3)
    c.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    c.num = c:CreateFontString(nil, "OVERLAY")
    c.num:SetFont(STANDARD_TEXT_FONT, 18, "OUTLINE")
    c.num:SetPoint("CENTER")
    c:SetScript("OnClick", function()
        safe("passe-temps", function()
            if game == "memory" then ClickMemory(i) else ClickTaquin(i) end
            Draw()
        end)
    end)
    cells[i] = c
end

local function Choose(which)
    game = which
    if game == "memory" and not memory then NewMemory() end
    if game == "taquin" and not taquin then NewTaquin() end
    if DB then DB.pastimeGame = game end
    Draw()
end

local function Button(fr, en, w, point, x, y, click)
    local b = CQ.MakeButton(win, fr, en, w, 0.2, 0.22, 0.34)
    b:SetPoint(point, win, point, x, y)
    b:SetScript("OnClick", function() safe("passe-temps", click) end)
    return b
end
win.btnMemory = Button("Memory", "Memory", 90, "TOPLEFT", 12, -10, function() Choose("memory") end)
win.btnTaquin = Button("Taquin", "15-puzzle", 90, "TOPLEFT", 108, -10, function() Choose("taquin") end)
win.btnNew = Button("Nouvelle partie", "New game", 110, "BOTTOMLEFT", 12, 8, function()
    if game == "memory" then NewMemory() else NewTaquin() end
    Draw()
end)
win.btnClose = Button("Fermer", "Close", 70, "BOTTOMRIGHT", -12, 8, function() win:Hide() end)

local function Toggle()
    if win:IsShown() then win:Hide() return end
    Choose(DB and DB.pastimeGame or "memory")
    win:Show()
end

-- le bouton sous la barre de trajet : montré et caché avec elle
local open
if CQ.TravelBar then
    open = CQ.MakeButton(CQ.TravelBar, "Passe-temps", "Pastime", 100, 0.2, 0.22, 0.34)
    open:SetPoint("TOP", CQ.TravelBar, "BOTTOM", 0, -6)
    open:SetScript("OnClick", function() safe("passe-temps", Toggle) end)
    CQ.TravelBar:HookScript("OnShow", function() open:SetShown(not DB or DB.pastime ~= false) end)
    CQ.TravelBar:HookScript("OnHide", function() win:Hide() end)       -- arrivé
end
CQ.PastimeButton, CQ.PastimeToggle = open, Toggle
On("PLAYER_REGEN_DISABLED", function() win:Hide() end)

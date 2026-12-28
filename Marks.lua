-- ChillQuest - barre des marques de cible (étoile, rond, losange, triangle, lune, carré, croix, tête de mort).
-- Clic gauche sur une marque : la pose sur ta cible (ou l'enlève si elle y est déjà).
-- Clic droit : la même marque au sol (marqueur de terrain), ou l'enlève.
-- Bouton rouge : clic gauche = enlève la marque de ta cible ; clic droit = enlève toutes les marques au sol.
--
-- Fonctionnement repris de l'addon QuickMark Forever (stphung, puis imbaMarZ pour Forever ; licence Apache 2.0),
-- réécrit pour ChillQuest. Poser une marque est une action protégée sur ce client : les boutons sont des
-- boutons sécurisés du jeu (SecureActionButtonTemplate, types « raidtarget » et « worldmarker »). Ils sont
-- créés au chargement (jamais en combat), et la barre ne bouge pas en combat : un changement demandé en
-- combat est fait à la sortie du combat.
-- Si l'addon QuickMark Forever est encore chargé, cette barre reste cachée (pas de doublon) ; ses réglages
-- (position, sens, taille) sont repris une fois.
local ADDON, CQ = ...
local T, Print, safe, On, Tip, TipHide = CQ.T, CQ.Print, CQ.safe, CQ.On, CQ.Tip, CQ.TipHide
local DB
CQ.UseDB(function(db) DB = db end)

local SIZE, GAP, PAD = 20, 5, 12
-- marqueurs au sol dans l'ordre des marques de cible (le jeu ne les numérote pas pareil)
local WORLD = { 5, 6, 3, 2, 7, 1, 4, 8 }
local NAMES = {
    { "Étoile", "Star" }, { "Rond", "Circle" }, { "Losange", "Diamond" }, { "Triangle", "Triangle" },
    { "Lune", "Moon" }, { "Carré", "Square" }, { "Croix", "Cross" }, { "Tête de mort", "Skull" },
}

local function Busy() return InCombatLockdown and InCombatLockdown() end

-- nom d'une marque : celui du jeu (RAID_TARGET_1...), sinon le nôtre
local function MarkName(i)
    local g = _G["RAID_TARGET_" .. i]
    if type(g) == "string" and g ~= "" then return g end
    return T(NAMES[i][1], NAMES[i][2])
end

------------------------------------------------------------------ la barre
local bar = CreateFrame("Frame", "ChillQuestMarks", UIParent)
bar:SetFrameStrata("MEDIUM")
bar:SetClampedToScreen(true)
bar:SetMovable(true)
bar:EnableMouse(true)
bar:RegisterForDrag("LeftButton")
bar.bg = bar:CreateTexture(nil, "BACKGROUND")
bar.bg:SetAllPoints()
bar:Hide()

bar:SetScript("OnDragStart", function(self)
    if DB and not DB.clock.locked and not Busy() then self:StartMoving() end
end)
bar:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if DB then CQ.SavePos(self, DB.marks) end
end)
if CQ.Grip then CQ.Grip(bar) end

local function Hover(btn, title, l1, l2)
    btn:SetScript("OnEnter", function(self)
        Tip(self, title(), 1, 0.82, 0, "ANCHOR_RIGHT")
        GameTooltip:AddLine(l1(), 1, 1, 1)
        GameTooltip:AddLine(l2(), 1, 1, 1)
        if DB and not DB.clock.locked then
            GameTooltip:AddLine(T("Glisser le fond de la barre : la déplacer", "Drag the bar's background: move it"), 0.6, 0.6, 0.6)
        end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", TipHide)
end

local icons = {}
for i = 1, 8 do
    local b = CreateFrame("Button", "ChillQuestMark" .. i, bar, "SecureActionButtonTemplate")
    b:SetSize(SIZE, SIZE)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("*type1", "raidtarget")          -- clic gauche : marque sur la cible
    b:SetAttribute("*marker1", i)
    b:SetAttribute("*action1", "toggle")
    b:SetAttribute("*unit1", "target")
    b:SetAttribute("*type2", "worldmarker")         -- clic droit : marque au sol
    b:SetAttribute("*marker2", WORLD[i])
    b:SetAttribute("*action2", "toggle")
    b:SetAttribute("checkselfcast", false)
    b:SetAttribute("checkfocuscast", false)
    Hover(b, function() return MarkName(i) end,
        function() return T("Clic : sur ta cible (reclic : l'enlève)", "Click: on your target (click again: removes it)") end,
        function() return T("Clic droit : au sol (reclic : l'enlève)", "Right-click: on the ground (click again: removes it)") end)
    icons[i] = b
end

local clear = CreateFrame("Button", "ChillQuestMarkClear", bar, "SecureActionButtonTemplate")
clear:SetSize(SIZE, SIZE)
clear.icon = clear:CreateTexture(nil, "ARTWORK")
clear.icon:SetAllPoints()
clear.icon:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
clear:RegisterForClicks("AnyUp")
clear:SetAttribute("useOnKeyDown", false)
clear:SetAttribute("type1", "raidtarget")
clear:SetAttribute("*type1", "raidtarget")
clear:SetAttribute("action", "clear")
clear:SetAttribute("unit", "target")
clear:SetAttribute("checkselfcast", false)
clear:SetAttribute("checkfocuscast", false)
clear:SetAttribute("type2", "worldmarker")
clear:SetAttribute("*type2", "worldmarker")
clear:SetAttribute("*action2", "clear")
Hover(clear, function() return T("Enlever les marques", "Remove marks") end,
    function() return T("Clic : celle de ta cible", "Click: the one on your target") end,
    function() return T("Clic droit : toutes celles au sol", "Right-click: all those on the ground") end)

------------------------------------------------------------------ disposition (jamais en combat)
local pending = false
local function Other() return CQ.AddOnLoaded("QuickMarkForever") end

local function Apply()
    if not DB then return end
    if Busy() then pending = true return end
    pending = false
    local m = DB.marks
    local long = PAD * 2 + 9 * SIZE + 8 * GAP - 2      -- 9 boutons (8 marques + effacer)
    bar:SetSize(m.horizontal and long or 48, m.horizontal and 48 or long)
    bar:SetScale(m.scale or 1)
    bar.bg:SetColorTexture(0, 0, 0, m.alpha or 0.3)
    -- le bouton « effacer » reste à côté de l'étoile, dans un sens comme dans l'autre
    local function place(btn, pos)
        btn:ClearAllPoints()
        if m.horizontal then
            btn:SetPoint("LEFT", PAD + pos * (SIZE + GAP), 0)
        else
            btn:SetPoint("TOP", 0, -PAD - pos * (SIZE + GAP))
        end
    end
    place(clear, m.inverted and 8 or 0)
    for i = 1, 8 do place(icons[i], m.inverted and (8 - i) or i) end
    bar:ClearAllPoints()
    bar:SetPoint(m.point or "BOTTOM", UIParent, m.point or "BOTTOM", m.x or 0, m.y or 0)
    bar:SetShown(m.shown and not Other())
end

-- réglages de QuickMark Forever (s'il est chargé) : repris une seule fois
local function ImportQuickMark()
    local q = QuickMarkDB
    if DB.marks.imported or type(q) ~= "table" then return end
    local m = DB.marks
    if q.point == q.relativePoint and q.point and q.xOfs and q.yOfs then
        m.point, m.x, m.y = q.point, q.xOfs, q.yOfs
    end
    if q.horizontal ~= nil then m.horizontal = q.horizontal and true or false end
    if q.inverted ~= nil then m.inverted = q.inverted and true or false end
    if tonumber(q.scale) then m.scale = tonumber(q.scale) end
    if tonumber(q.bg_color_a) then m.alpha = tonumber(q.bg_color_a) end
    if q.hidden ~= nil then m.shown = not q.hidden end
    m.imported = true
end

local function OnOff(v)
    return v and ("|cff55ff55" .. T("activé", "on") .. "|r") or ("|cffff5555" .. T("désactivé", "off") .. "|r")
end

local function Changed(msg)
    Apply()
    if pending then
        Print(T("Barre des marques : changement fait à la sortie du combat.", "Mark bar: change applied after combat."))
    elseif msg then
        Print(msg)
    end
end

-- /chill marques [horizontal | vertical | inverser | taille N | fond N | reset]
local function MarksCommand(arg)
    local m = DB.marks
    local word, rest = (arg or ""):match("^(%S*)%s*(.-)$")
    local n = tonumber(rest)
    if word == "horizontal" or word == "horizontale" then
        m.horizontal = true
        Changed(T("Barre des marques : horizontale.", "Mark bar: horizontal."))
    elseif word == "vertical" or word == "verticale" then
        m.horizontal = false
        Changed(T("Barre des marques : verticale.", "Mark bar: vertical."))
    elseif word == "inverser" or word == "inverse" or word == "invert" then
        m.inverted = not m.inverted
        Changed(m.inverted and T("Barre des marques : tête de mort en premier.", "Mark bar: skull first.")
            or T("Barre des marques : étoile en premier.", "Mark bar: star first."))
    elseif (word == "taille" or word == "size") and n and n >= 0.5 and n <= 3 then
        m.scale = n
        Changed(T("Taille de la barre des marques : ", "Mark bar size: ") .. n)
    elseif (word == "fond" or word == "background") and n and n >= 0 and n <= 1 then
        m.alpha = n
        Changed(T("Fond de la barre des marques : ", "Mark bar background: ") .. math.floor(n * 100 + 0.5) .. " %")
    elseif word == "reset" then
        local d = CQ.defaults.marks
        m.point, m.x, m.y = d.point, d.x, d.y
        Changed(T("Barre des marques remise à sa place.", "Mark bar moved back to its place."))
    elseif word == "" then
        m.shown = not m.shown
        Changed(T("Barre des marques ", "Mark bar ") .. OnOff(m.shown))
        if m.shown and Other() then
            Print(T("(cachée tant que l'addon QuickMark Forever est chargé)", "(hidden while the QuickMark Forever addon is loaded)"))
        end
    else
        Print(T("Utilisation : /chill marques [horizontal | vertical | inverser | taille 1.2 | fond 0.3 | reset]",
            "Usage: /chill marks [horizontal | vertical | invert | size 1.2 | background 0.3 | reset]"))
    end
end

On("PLAYER_LOGIN", function()
    if Other() then ImportQuickMark() end
    Apply()
end)
On("PLAYER_REGEN_ENABLED", function() if pending then safe("marques", Apply) end end)

CQ.ApplyMarks, CQ.MarksCommand = function() safe("marques", Apply) end, MarksCommand

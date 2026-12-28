-- ChillQuest - tiroir de la minicarte (comme MinimapButtonButton) : les boutons que les addons posent autour
-- de la minicarte sont rangés dans un tiroir, ouvert d'un clic sur un petit bouton.
-- Idée de MinimapButtonButton (Mangosniper), écrite pour ChillQuest : rien n'y est recopié.
--   * ramassés : les boutons LibDBIcon (la plupart des addons) et les enfants de la minicarte dont le nom
--     ressemble à un bouton (« ...MinimapButton », « LibDBIcon10_... ») ; jamais les épingles de carte
--     (HandyNotes, TomTom, Questie, GatherMate) ni un cadre protégé du jeu ;
--   * le bouton de ChillQuest reste au bord de la minicarte (réglage pour le ranger aussi) ;
--   * Alt + glisser le petit bouton pour le déplacer.
-- Si MinimapButtonButton est chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, Print, Tip, TipHide, safe = CQ.T, CQ.Print, CQ.Tip, CQ.TipHide, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local SIZE, GAP = 30, 2
local PIN = { "^HandyNotes", "^TomTom", "^HereBeDragons", "^Questie", "^GatherMate", "^[Pp]in", "^FarmHud" }
local LOOKS = { "^LibDBIcon10_", "MinimapButton", "MinimapFrame", "MinimapIcon", "[-_]Minimap[-_]", "Minimap$" }

local function Deferred() return CQ.AddOnLoaded("MinimapButtonButton") end
local function Active() return DB ~= nil and DB.minibag.on and not Deferred() end

local collected, isCollected = {}, {}

------------------------------------------------------------------ le petit bouton et le tiroir
local main = CreateFrame("Button", "ChillQuestMinibag", UIParent)
main:SetSize(22, 22)
main:SetPoint("TOPRIGHT", Minimap or UIParent, "BOTTOMLEFT", 18, 18)
main:SetFrameStrata("MEDIUM")
main:Hide()
main.bg = main:CreateTexture(nil, "BACKGROUND")
main.bg:SetAllPoints()
main.bg:SetColorTexture(0.05, 0.05, 0.07, 0.85)
main.icon = main:CreateTexture(nil, "ARTWORK")
main.icon:SetPoint("TOPLEFT", 3, -3)
main.icon:SetPoint("BOTTOMRIGHT", -3, 3)
main.icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_08")
main.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
main.count = main:CreateFontString(nil, "OVERLAY")
main.count:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
main.count:SetPoint("BOTTOMRIGHT", 2, -2)
-- Alt + glisser pour le déplacer, mais il reste cliquable sans Alt (en « cadre Alt », il perdait la souris
-- dès qu'on relâchait Alt) ; dans l'horloge, il ne bouge pas
main:SetScript("OnDragStart", function(self)
    if self.inClock or not (IsAltKeyDown and IsAltKeyDown()) then return end
    self:StartMoving()
end)
if CQ.Movable then CQ.Movable(main, "minibag") CQ.Grip(main, "minibag") end

local tray = CreateFrame("Frame", "ChillQuestMinibagTray", main)
tray:SetFrameStrata("HIGH")
tray:Hide()
tray.bg = tray:CreateTexture(nil, "BACKGROUND")
tray.bg:SetAllPoints()
tray.bg:SetColorTexture(0.05, 0.05, 0.07, 0.85)
CQ.AutoClose(tray, main)

-- les fonctions d'origine du cadre : l'addon d'un bouton ramassé ne peut plus le replacer lui-même
local Base = CreateFrame("Frame")
local SetPoint, ClearAllPoints, SetParent = Base.SetPoint, Base.ClearAllPoints, Base.SetParent
local function noop() end

local function Layout()
    local per = math.max(1, DB.minibag.perRow or 5)
    local shown = {}
    for _, b in ipairs(collected) do if b:IsShown() then shown[#shown + 1] = b end end
    for i, b in ipairs(shown) do
        local col, row = (i - 1) % per, math.floor((i - 1) / per)
        ClearAllPoints(b)
        SetPoint(b, "TOPRIGHT", tray, "TOPRIGHT", -GAP - col * (SIZE + GAP), -GAP - row * (SIZE + GAP))
    end
    local n = math.max(1, #shown)
    local cols, rows = math.min(n, per), math.ceil(n / per)
    tray:SetSize(cols * (SIZE + GAP) + GAP, rows * (SIZE + GAP) + GAP)
    tray:ClearAllPoints()
    if main.inClock then tray:SetPoint("TOPLEFT", main, "BOTTOMLEFT", 0, -2)   -- dans l'horloge : le tiroir s'ouvre dessous
    else tray:SetPoint("TOPRIGHT", main, "TOPLEFT", -2, 0) end
    main.count:SetText(#shown > 0 and #shown or "")
end

local function Collect(b)
    if isCollected[b] or b == main then return false end
    isCollected[b] = true
    collected[#collected + 1] = b
    SetParent(b, tray)
    b:SetFrameStrata("HIGH")
    if b.SetScale then b:SetScale(1) end
    b:SetScript("OnDragStart", nil)
    b:SetScript("OnDragStop", nil)
    b.ClearAllPoints, b.SetPoint, b.SetParent = noop, noop, noop
    if b.HookScript then
        b:HookScript("OnShow", function() safe("tiroir", Layout) end)
        b:HookScript("OnHide", function() safe("tiroir", Layout) end)
    end
    return true
end

local function LooksLikeButton(f)
    if type(f) ~= "table" or not f.GetName or not f.IsObjectType or (not f:IsObjectType("Frame") and not f:IsObjectType("Button")) then return false end
    if (f.IsForbidden and f:IsForbidden()) or (f.IsProtected and f:IsProtected()) then return false end
    local name = f:GetName()
    if type(name) ~= "string" then return false end
    if name == "ChillQuestMinimapButton" then return DB.minibag.own end
    if name:find("^ChillQuest") then return false end
    if issecurevariable and issecurevariable(_G, name) then return false end          -- un cadre du jeu
    for _, p in ipairs(PIN) do if name:find(p) then return false end end
    if name:find("%d$") and not name:find("^LibDBIcon10_") then return false end      -- épingles numérotées
    for _, p in ipairs(LOOKS) do if name:find(p) then return true end end
    return false
end

local function Scan()
    if not Active() then return end
    local added = false
    local LDI = LibStub and LibStub:GetLibrary("LibDBIcon-1.0", true)
    if LDI and LDI.GetButtonList then
        for _, name in ipairs(LDI:GetButtonList()) do
            local b = LDI:GetMinimapButton(name)
            if b and Collect(b) then added = true end
        end
    end
    if Minimap and Minimap.GetChildren then
        for _, child in ipairs({ Minimap:GetChildren() }) do
            if LooksLikeButton(child) and Collect(child) then added = true end
        end
    end
    if added then
        table.sort(collected, function(a, b) return (a:GetName() or "") < (b:GetName() or "") end)
    end
    Layout()
end

main:RegisterForClicks("LeftButtonUp", "RightButtonUp")
main:SetScript("OnClick", function(_, button)
    if button == "RightButton" then
        if CQ.OpenOptions then CQ.OpenOptions("general") end
        return
    end
    safe("tiroir", Scan)
    tray:SetShown(not tray:IsShown())
    DB.minibag.open = tray:IsShown()
end)
main:SetScript("OnEnter", function(self)
    Tip(self, T("Boutons des addons", "Addon buttons"), 1, 0.82, 0, "ANCHOR_LEFT")
    GameTooltip:AddLine(T("Clic : ouvrir / fermer le tiroir. Se déplace avec l'ancre au coin.",
        "Click: open / close the drawer. Move it with the corner anchor."), 1, 1, 1, true)
    GameTooltip:Show()
end)
main:SetScript("OnLeave", TipHide)

-- dans l'horloge (demandé le 20/12) : en haut à gauche, après « FR » ; sinon au bord de la minicarte
local function Dock()
    local clock = CQ.clock
    local want = DB.minibag.clock ~= false and clock ~= nil
    if want then
        main.inClock = true
        if main.cqGrip then main.cqGrip:Hide() end
        main:SetParent(clock)
        main:SetFrameStrata(clock:GetFrameStrata())
        main:SetFrameLevel((clock:GetFrameLevel() or 1) + 5)
        main:SetSize(16, 16)
        main:ClearAllPoints()
        main:SetPoint("TOPLEFT", clock, "TOPLEFT", 32, -4)   -- en haut à gauche, après « FR » (à droite, il touchait l'heure)
        main.bg:SetColorTexture(0, 0, 0, 0)
        main.icon:SetAllPoints()
        main:RegisterForDrag()                       -- pas de déplacement : sa place est dans l'horloge
    elseif main.inClock then
        main.inClock = nil
        if main.cqGrip then main.cqGrip:Show() end
        main:SetParent(UIParent)
        main:SetFrameStrata("MEDIUM")
        main:SetSize(22, 22)
        main.bg:SetColorTexture(0.05, 0.05, 0.07, 0.85)
        main.icon:ClearAllPoints()
        main.icon:SetPoint("TOPLEFT", 3, -3)
        main.icon:SetPoint("BOTTOMRIGHT", -3, 3)
        main:ClearAllPoints()
        local pos = DB.pos and DB.pos.minibag
        if pos and pos.point then main:SetPoint(pos.point, UIParent, pos.point, pos.x or 0, pos.y or 0)
        else main:SetPoint("TOPRIGHT", Minimap or UIParent, "BOTTOMLEFT", 18, 18) end
        main:RegisterForDrag("LeftButton")
    end
end

local function Apply()
    Dock()
    main:SetShown(Active() and true or false)
    if CQ.UpdatePorts then CQ.UpdatePorts() end   -- les portails se placent à côté du tiroir
    if Active() then
        Scan()
        tray:SetShown(DB.minibag.open and true or false)
    end
end
CQ.UpdateMinibag = function() safe("tiroir", Apply) end

-- les addons créent leurs boutons pendant la connexion, Questie un peu après
CQ.On("PLAYER_LOGIN", function()
    if not Active() then return end
    C_Timer.After(0, CQ.UpdateMinibag)
    C_Timer.After(2, CQ.UpdateMinibag)
    local LDI = LibStub and LibStub:GetLibrary("LibDBIcon-1.0", true)
    if LDI and LDI.RegisterCallback then
        pcall(LDI.RegisterCallback, "ChillQuestMinibag", "LibDBIcon_IconCreated", function() CQ.UpdateMinibag() end)
    end
end)

CQ.MinibagCommand = function(arg)
    if Deferred() then
        Print(T("MinimapButtonButton est chargé : ChillQuest lui laisse les boutons.",
            "MinimapButtonButton is loaded: ChillQuest leaves the buttons to it."))
        return
    end
    if arg == "liste" or arg == "list" then
        Scan()
        for _, b in ipairs(collected) do Print("  " .. (b:GetName() or "?")) end
        return
    end
    DB.minibag.on = not DB.minibag.on
    Apply()
    Print(T("Tiroir de la minicarte : ", "Minimap drawer: ") .. (DB.minibag.on and T("oui", "yes") or T("non", "no"))
        .. (DB.minibag.on and "" or T(" (/reload pour remettre les boutons autour de la minicarte)", " (/reload to put the buttons back around the minimap)")))
end

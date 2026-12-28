-- ChillQuest - fenêtres du jeu déplaçables (comme BlizzMove) : personnage, sorts, quêtes, marchand, carte...
--   * glisser la fenêtre (clic gauche maintenu sur son fond ou son titre) la déplace ;
--   * Ctrl + molette sur la fenêtre : plus grande / plus petite ;
--   * Maj + clic droit : retour à sa place et à sa taille d'origine ;
--   * la place est gardée jusqu'à la déconnexion, ou pour toujours (réglage « Garder la place des fenêtres »).
-- Le jeu replace ses fenêtres à chaque ouverture : on remet la nôtre juste après. Une fenêtre protégée du
-- jeu n'est jamais touchée en combat.
-- Idée de BlizzMove (Numy), écrite pour ChillQuest : rien n'y est recopié.
-- Si BlizzMove est chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, Print, safe = CQ.T, CQ.Print, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

-- les fenêtres prises en charge ; celles des parties du jeu chargées plus tard (talents, métiers, encan...)
-- sont essayées à chaque chargement d'une partie du jeu
local NAMES = {
    "CharacterFrame", "SpellBookFrame", "QuestLogFrame", "QuestFrame", "GossipFrame", "MerchantFrame",
    "MailFrame", "OpenMailFrame", "BankFrame", "FriendsFrame", "TradeFrame", "TaxiFrame", "LootFrame",
    "DressUpFrame", "PetStableFrame", "TabardFrame", "GuildRegistrarFrame", "PetitionFrame", "ItemTextFrame",
    "HelpFrame", "GameMenuFrame", "AddonList", "SettingsPanel", "WorldMapFrame", "PVEFrame", "PVPFrame",
    "QuestLogPopupDetailFrame", "QuestLogDetailFrame", "ChatConfigFrame", "ReadyCheckFrame", "LFGParentFrame",
    "AuctionFrame", "AuctionHouseFrame", "PlayerTalentFrame", "TalentFrame", "PlayerSpellsFrame",
    "TradeSkillFrame", "CraftFrame", "ClassTrainerFrame", "MacroFrame", "InspectFrame", "KeyBindingFrame",
    "AchievementFrame", "CollectionsJournal", "CommunitiesFrame", "EncounterJournal", "ProfessionsFrame",
    "ProfessionsBookFrame", "TimeManagerFrame", "CalendarFrame", "GuildBankFrame", "ItemSocketingFrame",
    "StableFrame", "FlightMapFrame", "ClickBindingFrame", "ChannelFrame", "InspectRecipeFrame",
    "DeathRecapFrame", "GuildControlUI", "TransmogrifyFrame", "WeeklyRewardsFrame",
}

local function Busy() return InCombatLockdown and InCombatLockdown() end
local function Deferred() return CQ.AddOnLoaded("BlizzMove") end
local function Active() return DB ~= nil and DB.move.on and not Deferred() end

local session = {}                   -- [nom] = { x, y, scale } jusqu'à la déconnexion
local hooked = {}

local function Store()
    if DB.move.keep then
        DB.move.frames = DB.move.frames or {}
        return DB.move.frames
    end
    return session
end

local function Blocked(f) return Busy() and f.IsProtected and f:IsProtected() end

-- remet la fenêtre à la place et à la taille choisies (le jeu vient peut-être de la replacer)
local function Restore(f)
    if not Active() or Blocked(f) then return end
    local s = Store()[f:GetName()]
    if not s then return end
    if s.scale then f:SetScale(s.scale) end
    if s.x then
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", s.x, s.y)
    end
end

local function Save(f)
    local name = f:GetName()
    local store = Store()
    local s = store[name] or {}
    -- GetLeft / GetTop et les décalages de SetPoint sont tous deux à l'échelle de la fenêtre
    local left, top = f:GetLeft(), f:GetTop()
    if left and top then s.x, s.y = left, top end
    store[name] = s
end

-- « Seulement avec Maj » : glisser sans Maj ne fait rien ; demandé le 22/12, une bulle le rappelle quand
-- la souris bouge, bouton gauche enfoncé, sur la fenêtre (pas pour un simple clic), au plus toutes les 20 s
local hint = CreateFrame("Frame")
hint:Hide()
local hintAt, lastHint = nil, -100
local function Cursor()
    local x, y = GetCursorPosition()
    return x or 0, y or 0
end
local function ShowHint()
    lastHint = GetTime()
    GameTooltip:SetOwner(UIParent, "ANCHOR_CURSOR")
    GameTooltip:AddLine(T("Prends l'ancre au coin haut gauche pour la déplacer", "Use the top left anchor to move it"), 1, 0.82, 0)
    GameTooltip:AddLine(T("Pour glisser aussi son fond : décoche « Fenêtres : par l'ancre seulement » dans les options.",
        "To drag its background too: untick \"Windows: anchor only\" in the options."), 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
    C_Timer.After(3, function() if GameTooltip:GetOwner() == UIParent then GameTooltip:Hide() end end)
end
hint:SetScript("OnUpdate", function(self)
    if not (IsMouseButtonDown and IsMouseButtonDown("LeftButton")) or not hintAt then self:Hide() return end
    local x, y = Cursor()
    if math.abs(x - hintAt[1]) + math.abs(y - hintAt[2]) > 12 then
        self:Hide()
        safe("fenetres", ShowHint)
    end
end)
CQ.MoveHintShown = function() return lastHint > 0 end

local moving
local function Begin(f)
    local placed = f.IsUserPlaced and f:IsUserPlaced()
    f:SetMovable(true)
    f:StartMoving()
    if f.SetUserPlaced then f:SetUserPlaced(placed and true or false) end   -- le jeu ne la retient pas lui-même
    moving = f
end
local function Finish(f)
    if moving ~= f then return end
    f:StopMovingOrSizing()
    if f.SetUserPlaced then f:SetUserPlaced(false) end
    moving = nil
    Save(f)
end
local function Reset(f)
    if Blocked(f) then return end
    Store()[f:GetName()] = nil
    f:SetScale(1)
    if UpdateUIPanelPositions then pcall(UpdateUIPanelPositions, f) end
end

local function OnMouseDown(f, button)
    if button ~= "LeftButton" or not Active() or Blocked(f) then return end
    if DB.move.shift and not (IsShiftKeyDown and IsShiftKeyDown()) then
        if GetTime() - lastHint > 20 then hintAt = { Cursor() } hint:Show() end
        return
    end
    Begin(f)
end

local function OnMouseUp(f, button)
    if not Active() then return end
    if button == "LeftButton" then
        Finish(f)
    elseif button == "RightButton" and IsShiftKeyDown and IsShiftKeyDown() then
        Reset(f)
    end
end

local function OnMouseWheel(f, delta)
    if not Active() or Blocked(f) or not (IsControlKeyDown and IsControlKeyDown()) then return end
    local old = f:GetScale() or 1
    local scale = math.max(0.5, math.min(2, old + 0.1 * delta))
    local left, top = f:GetLeft(), f:GetTop()
    f:SetScale(scale)
    local s = Store()[f:GetName()] or {}
    s.scale = scale
    if left and top then                         -- le coin haut gauche reste au même endroit de l'écran
        s.x, s.y = left * old / scale, top * old / scale
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", s.x, s.y)
    end
    Store()[f:GetName()] = s
end

local function Hook(name)
    if hooked[name] then return end
    local f = _G[name]
    if type(f) ~= "table" or not f.HookScript or not f.SetMovable then return end
    if f.IsForbidden and f:IsForbidden() then return end
    hooked[name] = true
    f:SetClampedToScreen(true)
    if CQ.Grip then
        CQ.Grip(f, nil, {
            down = function() safe("fenetres", function() if Active() and not Blocked(f) then Begin(f) end end) end,
            up = function() safe("fenetres", Finish, f) end,
            reset = function() safe("fenetres", Reset, f) end,
            shown = Active,
        })
    end
    if f.EnableMouse and not (f.IsMouseEnabled and f:IsMouseEnabled()) then pcall(f.EnableMouse, f, true) end
    f:HookScript("OnMouseDown", function(self, b) safe("fenetres", OnMouseDown, self, b) end)
    f:HookScript("OnMouseUp", function(self, b) safe("fenetres", OnMouseUp, self, b) end)
    f:HookScript("OnHide", function(self) if moving == self then self:StopMovingOrSizing() moving = nil end end)
    f:HookScript("OnShow", function(self)
        safe("fenetres", Restore, self)
        C_Timer.After(0, function() safe("fenetres", Restore, self) end)    -- après le placement du jeu
    end)
    -- Ctrl + molette : sans prendre la molette aux listes de la fenêtre si Ctrl n'est pas enfoncé
    if f.EnableMouseWheel and not (f.IsMouseWheelEnabled and f:IsMouseWheelEnabled()) then
        pcall(f.EnableMouseWheel, f, true)
    end
    f:HookScript("OnMouseWheel", function(self, d) safe("fenetres", OnMouseWheel, self, d) end)
end

-- en combat, le jeu refuse qu'on touche à ses fenêtres (vu le 21/12 : la fenêtre des métiers chargée
-- par un clic sur une barre d'action en plein combat -> « action protégée refusée ») : on attend la fin
local waitCombat = false
local function HookAll()
    if not Active() then return end
    if InCombatLockdown and InCombatLockdown() then waitCombat = true return end
    for _, name in ipairs(NAMES) do Hook(name) end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", CQ.Auto(function(_, event, name)
    if event == "ADDON_LOADED" and name == ADDON then return end
    if event == "PLAYER_REGEN_ENABLED" then
        if not waitCombat then return end
        waitCombat = false
    end
    -- une fenêtre chargée par un clic sur une barre d'action l'est pendant ce clic « protégé » : le jeu
    -- refuse alors qu'on y touche, même hors combat ; on attend la fin du clic (image suivante)
    if event == "ADDON_LOADED" and C_Timer and C_Timer.After then
        C_Timer.After(0, function() safe("fenetres", HookAll) end)
        return
    end
    safe("fenetres", HookAll)
end))
-- le jeu replace ses fenêtres côte à côte : on remet celles qui ont une place choisie
if hooksecurefunc and UpdateUIPanelPositions then
    hooksecurefunc("UpdateUIPanelPositions", function()
        if not Active() then return end
        for name in pairs(hooked) do
            local f = _G[name]
            if f and f:IsShown() then safe("fenetres", Restore, f) end
        end
    end)
end

CQ.UpdateMove = function() safe("fenetres", HookAll) end
CQ.MoveCommand = function(arg)
    if Deferred() then
        Print(T("BlizzMove est chargé : ChillQuest lui laisse les fenêtres.", "BlizzMove is loaded: ChillQuest leaves the windows to it."))
        return
    end
    if arg == "reset" or arg == "raz" then
        session = {}
        DB.move.frames = {}
        Print(T("Fenêtres : places d'origine (à leur prochaine ouverture).", "Windows: original places (next time they open)."))
        return
    end
    DB.move.on = not DB.move.on
    HookAll()
    Print(T("Fenêtres déplaçables : ", "Movable windows: ") .. (DB.move.on and T("oui", "yes") or T("non", "no")))
end

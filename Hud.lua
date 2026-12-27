-- ChillQuest - HUD de récolte (comme FarmHud) : la minicarte devient un grand calque transparent au centre
-- de l'écran ; on y voit les plantes, filons et trésors détectés autour de soi sans quitter le jeu des yeux.
--   * /chill hud (ou une touche : Échap > Options > Raccourcis > ChillQuest) l'allume et l'éteint ;
--   * points cardinaux autour du cercle, coordonnées au centre, carte qui tourne avec toi (réglable) ;
--   * les clics passent au travers (on peut continuer à jouer à la souris) ;
--   * tout revient comme avant en l'éteignant (place, taille, zoom, rotation de la minicarte).
-- Idée de FarmHud (Hizuro), écrite pour ChillQuest : rien n'y est recopié.
-- Si FarmHud est chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, Print, safe = CQ.T, CQ.Print, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local function Deferred() return CQ.AddOnLoaded("FarmHud") end

local hud = CreateFrame("Frame", "ChillQuestHud", UIParent)
hud:SetPoint("CENTER")
hud:SetFrameStrata("BACKGROUND")
hud:EnableMouse(false)
hud:Hide()

local letters = {}
-- { lettre fr, lettre en, angle } ; le texte est écrit à chaque mise en place (il manquait : lettres vides, vu le 20/12)
for i, t in ipairs({ { "N", "N", 0 }, { "O", "W", math.pi / 2 }, { "S", "S", math.pi }, { "E", "E", 3 * math.pi / 2 } }) do
    local fs = hud:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, 18, "OUTLINE")
    fs:SetTextColor(1, 0.82, 0, 0.8)
    fs.angle = t[3]
    fs.fr, fs.en = t[1], t[2]
    letters[i] = fs
end
local coords = hud:CreateFontString(nil, "OVERLAY")
coords:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
coords:SetTextColor(1, 0.82, 0, 0.8)

local close = CreateFrame("Button", nil, hud)
close:SetSize(110, 20)
close.txt = close:CreateFontString(nil, "OVERLAY")
close.txt:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
close.txt:SetPoint("CENTER")
close.txt:SetTextColor(1, 0.82, 0, 0.9)
close:SetScript("OnClick", function() CQ.ToggleHud(false) end)

local saved                      -- l'état de la minicarte avant le HUD
local hiddenKids = {}

local function Layout()
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    local size = math.min(w, h) * (DB.hud.size or 0.8)
    hud:SetSize(size, size)
    local scale = DB.hud.scale or 1.4
    Minimap:SetScale(scale)
    Minimap:SetSize(size / scale, size / scale)
    Minimap:ClearAllPoints()
    Minimap:SetPoint("CENTER", hud, "CENTER", 0, 0)
    coords:SetPoint("CENTER", hud, "CENTER", 0, -22)
    close:SetPoint("TOP", hud, "BOTTOM", 0, -4)
    close.txt:SetText(T("Fermer le HUD", "Close the HUD"))
    for _, fs in ipairs(letters) do fs:SetText(T(fs.fr, fs.en)) end
    -- relevé pour comprendre en jeu où tout se trouve (lu dans ChillQuestDB après un /reload)
    C_Timer.After(0.5, function()
        local function box(f)
            if not f or not f.GetLeft then return "?" end
            local l, b, ww, hh = f:GetLeft(), f:GetBottom(), f:GetWidth(), f:GetHeight()
            return string.format("%s,%s %sx%s", tostring(l and math.floor(l)), tostring(b and math.floor(b)),
                tostring(ww and math.floor(ww)), tostring(hh and math.floor(hh)))
        end
        local n = letters[1]
        DB.hud.diag = string.format("ecran %dx%d | hud %s | minimap %s (echelle %.2f, parent %s) | N '%s' %s visible=%s",
            w, h, box(hud), box(Minimap), Minimap:GetEffectiveScale() / UIParent:GetEffectiveScale(),
            tostring(Minimap:GetParent() == hud), tostring(n:GetText()), box(n), tostring(n:IsVisible()))
    end)
end

local function Place(facing)
    local r = (hud:GetWidth() or 300) / 2 + 12
    local rot = (DB.hud.rotate and facing) or 0
    for _, fs in ipairs(letters) do
        local a = fs.angle - rot
        fs:ClearAllPoints()
        fs:SetPoint("CENTER", hud, "CENTER", -math.sin(a) * r, math.cos(a) * r)
        fs:SetShown(DB.hud.cardinal and true or false)
    end
end

local acc = 0
hud:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    if acc < 0.05 then return end
    acc = 0
    local facing = GetPlayerFacing and GetPlayerFacing()
    Place(type(facing) == "number" and facing or 0)
    if DB.hud.coords then
        local _, x, y = CQ.PlayerPos()
        coords:SetText(x and string.format("%.1f, %.1f", x * 100, y * 100) or "")
    else
        coords:SetText("")
    end
end)

local function KidIsButton(f)
    local name = f.GetName and f:GetName()
    if type(name) ~= "string" then return false end
    return name:find("MinimapButton") or name:find("^LibDBIcon10_") or name:find("Minimap$") ~= nil
end

local function On()
    if saved or Deferred() or not Minimap then return end
    local m = Minimap
    saved = {
        parent = m:GetParent(), scale = m:GetScale(), w = m:GetWidth(), h = m:GetHeight(),
        strata = m:GetFrameStrata(), level = m:GetFrameLevel(), alpha = m:GetAlpha(),
        mouse = m:IsMouseEnabled(), wheel = m.IsMouseWheelEnabled and m:IsMouseWheelEnabled(),
        zoom = m.GetZoom and m:GetZoom(), points = {},
        rotate = GetCVar and GetCVar("rotateMinimap"),
    }
    for i = 1, m:GetNumPoints() do saved.points[i] = { m:GetPoint(i) } end
    -- les boutons des addons restent à la minicarte d'origine : on les cache le temps du HUD
    for _, kid in ipairs({ m:GetChildren() }) do
        if KidIsButton(kid) and kid:IsShown() then kid:Hide() hiddenKids[#hiddenKids + 1] = kid end
    end
    m:SetParent(hud)
    m:SetFrameStrata("BACKGROUND")
    m:SetFrameLevel(2)
    m:SetAlpha(DB.hud.alpha or 0)
    m:EnableMouse(false)
    if m.EnableMouseWheel then m:EnableMouseWheel(false) end
    if m.SetZoom then m:SetZoom(0) end
    if SetCVar and DB.hud.rotate ~= (saved.rotate == "1") then
        SetCVar("rotateMinimap", DB.hud.rotate and "1" or "0")
        if Minimap_UpdateRotationSetting then pcall(Minimap_UpdateRotationSetting) end
    end
    hud:Show()
    Layout()
end

local function Off()
    if not saved then return end
    local m, s = Minimap, saved
    hud:Hide()
    m:SetParent(s.parent)
    m:SetScale(s.scale or 1)
    m:SetSize(s.w, s.h)
    m:SetFrameStrata(s.strata)
    m:SetFrameLevel(s.level)
    m:SetAlpha(s.alpha or 1)
    m:EnableMouse(s.mouse and true or false)
    if m.EnableMouseWheel then m:EnableMouseWheel(s.wheel and true or false) end
    m:ClearAllPoints()
    for _, p in ipairs(s.points) do m:SetPoint(unpack(p)) end
    if s.zoom and m.SetZoom then m:SetZoom(s.zoom) end
    if SetCVar and s.rotate and GetCVar("rotateMinimap") ~= s.rotate then
        SetCVar("rotateMinimap", s.rotate)
        if Minimap_UpdateRotationSetting then pcall(Minimap_UpdateRotationSetting) end
    end
    for _, kid in ipairs(hiddenKids) do kid:Show() end
    hiddenKids = {}
    saved = nil
end

CQ.ToggleHud = function(force)
    if Deferred() then
        Print(T("FarmHud est chargé : ChillQuest lui laisse le HUD.", "FarmHud is loaded: ChillQuest leaves the HUD to it."))
        return
    end
    local want = force
    if want == nil then want = saved == nil end
    if want then safe("hud", On) else safe("hud", Off) end
    if CQ.RefreshMinimapLetters then safe("lettres minicarte", CQ.RefreshMinimapLetters) end
end
CQ.UpdateHud = function() if saved then safe("hud", Layout) Minimap:SetAlpha(DB.hud.alpha or 0) end end
CQ.HudShown = function() return saved ~= nil end
-- à la déconnexion, la minicarte reprend sa place (le réglage de rotation du jeu est gardé par le jeu)
CQ.On("PLAYER_LOGOUT", function() if saved then Off() end end)

------------------------------------------------------------------ lettres autour de la minicarte habituelle
-- N, O, S, E sur le bord de la minicarte (demandé le 20/12) ; elles tournent si la minicarte tourne,
-- et se cachent pendant le HUD (il a les siennes).
local mmFrame, mmLetters
local function MinimapLettersSetup()
    if mmFrame or not Minimap then return end
    mmFrame = CreateFrame("Frame", "ChillQuestMinimapLetters", Minimap)
    mmFrame:SetAllPoints(Minimap)
    mmFrame:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 10)
    mmLetters = {}
    for i, t in ipairs({ { "N", "N", 0 }, { "O", "W", math.pi / 2 }, { "S", "S", math.pi }, { "E", "E", 3 * math.pi / 2 } }) do
        local fs = mmFrame:CreateFontString(nil, "OVERLAY")
        fs:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
        if i == 1 then fs:SetTextColor(1, 0.35, 0.3) else fs:SetTextColor(1, 0.82, 0) end   -- le nord en rouge
        fs.angle, fs.fr, fs.en = t[3], t[1], t[2]
        mmLetters[i] = fs
    end
    Minimap:HookScript("OnSizeChanged", function() CQ.RefreshMinimapLetters() end)
end

local function Rotating() return GetCVar and GetCVar("rotateMinimap") == "1" end

local function PlaceMinimapLetters()
    if not mmFrame then return end
    local show = DB and DB.hud.mmLetters ~= false and saved == nil
    local r = (Minimap:GetWidth() or 140) / 2 + 2
    local rot = 0
    if show and Rotating() then
        local f = GetPlayerFacing and GetPlayerFacing()
        rot = type(f) == "number" and f or 0
    end
    for _, fs in ipairs(mmLetters) do
        fs:SetShown(show and true or false)
        if show then
            fs:SetText(T(fs.fr, fs.en))
            local a = fs.angle - rot
            fs:ClearAllPoints()
            fs:SetPoint("CENTER", mmFrame, "CENTER", -math.sin(a) * r, math.cos(a) * r)
        end
    end
    return show
end

-- placées une fois ; on ne suit le joueur en continu que si la minicarte tourne
local mmAcc = 0
local function Follow(_, dt)
    mmAcc = mmAcc + dt
    if mmAcc < 0.05 then return end
    mmAcc = 0
    safe("lettres minicarte", PlaceMinimapLetters)
end
CQ.RefreshMinimapLetters = function()
    if not mmFrame then return end
    local show = PlaceMinimapLetters()
    mmFrame:SetScript("OnUpdate", (show and Rotating()) and Follow or nil)
end
CQ.On("CVAR_UPDATE", function() safe("lettres minicarte", CQ.RefreshMinimapLetters) end)
CQ.On("PLAYER_LOGIN", function() safe("lettres minicarte", MinimapLettersSetup) safe("lettres minicarte", CQ.RefreshMinimapLetters) end)
CQ.MinimapLetters = function() return mmLetters end
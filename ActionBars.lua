-- ChillQuest - barres d'action (comme Bartender) : jusqu'à 10 barres de 12 boutons, placées où tu veux,
-- en ligne, en colonne ou en grille, à la taille et à l'espacement voulus ; visibles toujours, au survol,
-- en combat ; les barres du jeu (et leurs griffons) cachées ; bouton rouge hors de portée, bleu sans
-- mana ; touches abrégées ; tes raccourcis du jeu gardés.
-- Idée de Bartender4 (Nevcairiel) et de sa LibActionButton, écrite pour ChillQuest : rien n'y est recopié.
-- Éteint par défaut : il remplace les barres du jeu (/chill barres on, ou les options).
--
-- Comment ça marche :
--   * chaque barre est un « en-tête » sécurisé du jeu, et chaque bouton un bouton d'action sécurisé
--     (type « action », n° d'emplacement). Le jeu fait tout le travail protégé : lancer le sort au clic
--     ou à la touche, et changer la page de la barre 1 selon la posture, la forme ou le camouflage
--     (règle de page donnée au jeu, appliquée aussi en combat) ;
--   * emplacements : barre 1 = 1 à 12 (avec les pages), 2 = 61-72 (en bas à gauche du jeu), 3 = 49-60
--     (en bas à droite), 4 = 25-36 (à droite), 5 = 37-48 (à gauche), 6 = 13-24 (page 2), 7 à 10 =
--     73-120 (attention : guerrier, druide, voleur et prêtre s'en servent pour leurs postures et formes) ;
--   * raccourcis : les touches des barres du jeu (Barre d'action 1, barres 2 à 5) passent aux barres
--     ChillQuest qui en prennent la place ; les barres 6 à 10 ont leurs propres touches (mode « Assigner
--     les touches » : survoler un bouton, appuyer sur une touche) ;
--   * placement, taille, nombre de boutons : hors combat seulement (cadres protégés). La transparence
--     (survol, combat) marche à tout moment ;
--   * en combat, le jeu peut cacher certaines valeurs (portée, mana, recharge) : on ne lit que ce qu'il
--     montre, et rien ne casse sinon.
-- Si Bartender4, Dominos ou ElvUI est chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, Print, On, Tip, TipHide, safe = CQ.T, CQ.Print, CQ.On, CQ.Tip, CQ.TipHide, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local NUM_BARS, SIZE = 10, 36
local FIRST = { 1, 61, 49, 25, 37, 13, 73, 85, 97, 109 }       -- premier emplacement de chaque barre
local COMMAND = { "ACTIONBUTTON", "MULTIACTIONBAR1BUTTON", "MULTIACTIONBAR2BUTTON",
                  "MULTIACTIONBAR3BUTTON", "MULTIACTIONBAR4BUTTON" }     -- touches du jeu des barres 1 à 5
-- page de la barre 1 : pages choisies (Maj + molette du jeu), postures, formes, camouflage, contrôle
local PAGING = "[possessbar] 11; [bar:2] 2; [bar:3] 3; [bar:4] 4; [bar:5] 5; [bar:6] 6; "
    .. "[bonusbar:1] 7; [bonusbar:2] 8; [bonusbar:3] 9; [bonusbar:4] 10; 1"
local MODES = { "always", "hover", "combat", "hovercombat" }
local MODE_NAMES = {
    always = { "toujours", "always" }, hover = { "au survol", "on hover" },
    combat = { "en combat", "in combat" }, hovercombat = { "survol ou combat", "hover or combat" },
}

local function Busy() return InCombatLockdown and InCombatLockdown() end

local Plain = CQ.Plain                 -- valeur lisible (ni « secrète » ni interdite) : ChillQuest.lua

local function Deferred()
    return CQ.AddOnLoaded("Bartender4") or CQ.AddOnLoaded("Dominos") or CQ.AddOnLoaded("ElvUI")
end
local function Active() return DB ~= nil and DB.actionbars.on and not Deferred() end

local function BarDB(n)
    DB.actionbars.bars = DB.actionbars.bars or {}
    local b = DB.actionbars.bars[n]
    if not b then
        b = { shown = n <= 3, buttons = 12, columns = 12, scale = 1, spacing = 4, alpha = 1, mode = "always" }
        DB.actionbars.bars[n] = b
    end
    return b
end

local function Command(n, i)
    if COMMAND[n] then return COMMAND[n] .. i end
    return "CLICK ChillQuestBar" .. n .. "Button" .. i .. ":LeftButton"
end

------------------------------------------------------------------ touches abrégées
local SHORT = {
    { "SHIFT%-", "S" }, { "CTRL%-", "C" }, { "ALT%-", "A" }, { "META%-", "M" },
    { "MOUSEWHEELUP", "MwH" }, { "MOUSEWHEELDOWN", "MwB" }, { "MIDDLEMOUSE", "M3" },
    { "BUTTON(%d+)", "M%1" }, { "NUMPADPLUS", "N+" }, { "NUMPADMINUS", "N-" }, { "NUMPADMULTIPLY", "N*" },
    { "NUMPADDIVIDE", "N/" }, { "NUMPADDECIMAL", "N." }, { "NUMPAD", "N" }, { "SPACE", "Esp" },
    { "BACKSPACE", "Ret" }, { "PAGEUP", "PgH" }, { "PAGEDOWN", "PgB" }, { "INSERT", "Ins" },
    { "DELETE", "Suppr" }, { "HOME", "Déb" }, { "END", "Fin" }, { "CAPSLOCK", "Maj" },
}
local function ShortKey(key)
    if not key then return "" end
    if not DB.actionbars.shortKeys then
        return (GetBindingText and GetBindingText(key, "KEY_")) or key
    end
    for _, r in ipairs(SHORT) do key = key:gsub(r[1], r[2]) end
    return key
end

------------------------------------------------------------------ les barres et leurs boutons
local holder = CreateFrame("Frame", "ChillQuestBars", UIParent)     -- propriétaire des raccourcis
local bars = {}
local hoverBtn                                                      -- bouton sous la souris (touches)
local unlocked, dragging = false, false

-- un appel de méthode du bouton qui ne doit jamais casser (champs du modèle selon la version du jeu)
local function Try(obj, method, ...)
    if obj and obj[method] then return pcall(obj[method], obj, ...) end
end

local function Slot(b) return b:GetAttribute("action") end

-- un élément du modèle de bouton du jeu (icône, touche, compteur...) s'il existe vraiment
local function Field(b, key)
    local v = rawget(b, key)
    if type(v) == "table" then return v end
end

local function UpdateHotkey(b)
    local key = GetBindingKey and GetBindingKey(Command(b.cqBar, b.cqIndex))
    if b.HotKey then
        b.HotKey:SetText(DB.actionbars.hotkeys and ShortKey(key) or "")
        b.HotKey:SetShown(key ~= nil and DB.actionbars.hotkeys)
    end
end

local function UpdateCooldown(b, slot)
    local cd = b.cooldown
    if not cd then return end
    if C_ActionBar and C_ActionBar.GetActionCooldownDuration and cd.SetCooldownFromDurationObject then
        local ok, d = pcall(C_ActionBar.GetActionCooldownDuration, slot)
        if ok and d then if pcall(cd.SetCooldownFromDurationObject, cd, d) then return end end
    end
    if C_ActionBar and C_ActionBar.GetActionCooldown then
        local ok, info = pcall(C_ActionBar.GetActionCooldown, slot)
        if ok and type(info) == "table" then
            pcall(cd.SetCooldown, cd, info.startTime, info.duration, info.modRate)
            return
        end
    end
    if GetActionCooldown then
        local ok, start, dur = pcall(GetActionCooldown, slot)
        if ok then pcall(cd.SetCooldown, cd, start, dur) end
    end
end

-- couleur de l'icône : rouge hors de portée, bleu sans mana, gris inutilisable (si le jeu le dit)
local function UpdateUsable(b, slot)
    local icon = b.icon
    if not icon then return end
    if not DB.actionbars.colors then icon:SetVertexColor(1, 1, 1) return end
    local okR, range = pcall(function()
        if C_ActionBar and C_ActionBar.IsActionInRange then return C_ActionBar.IsActionInRange(slot) end
        if IsActionInRange then return IsActionInRange(slot) end
    end)
    local okU, usable, noMana = pcall(function()
        if C_ActionBar and C_ActionBar.IsUsableAction then return C_ActionBar.IsUsableAction(slot) end
        if IsUsableAction then return IsUsableAction(slot) end
    end)
    if okR and Plain(range) and (range == false or range == 0) then
        icon:SetVertexColor(0.85, 0.15, 0.15)
    elseif okU and Plain(noMana) and noMana then
        icon:SetVertexColor(0.45, 0.5, 1)
    elseif okU and Plain(usable) and usable == false then
        icon:SetVertexColor(0.4, 0.4, 0.4)
    else
        icon:SetVertexColor(1, 1, 1)
    end
end

local function UpdateState(b, slot)
    local okC, cur = pcall(IsCurrentAction or function() end, slot)
    local okA, auto = pcall(IsAutoRepeatAction or function() end, slot)
    local on = (okC and Plain(cur) and cur) or (okA and Plain(auto) and auto)
    if b.SetChecked then b:SetChecked(on and true or false) end
end

local function Update(b)
    local slot = Slot(b)
    if not slot then return end
    local has = HasAction and HasAction(slot)
    local tex = has and GetActionTexture and GetActionTexture(slot)
    if b.icon then
        b.icon:SetTexture(tex)
        b.icon:SetShown(tex ~= nil)
    end
    -- case vide : invisible, sauf « cases vides visibles », en déplaçant un sort, ou barres déverrouillées
    local grid = DB.actionbars.grid or dragging or unlocked
    b:SetAlpha((has or grid) and 1 or 0)
    if b.Count then
        local ok, n = pcall(GetActionCount or function() return 0 end, slot)
        local stack = has and IsConsumableAction and (IsConsumableAction(slot) or (IsStackableAction and IsStackableAction(slot)))
        if ok and stack then pcall(b.Count.SetText, b.Count, n) else b.Count:SetText("") end
    end
    if b.Name then
        local text = has and DB.actionbars.macroNames and GetActionText and GetActionText(slot) or ""
        b.Name:SetText(Plain(text) and text or "")
    end
    if b.Border then
        local eq = has and IsEquippedAction and IsEquippedAction(slot)
        b.Border:SetShown(eq and true or false)
        if eq then b.Border:SetVertexColor(0, 1, 0, 0.5) end
    end
    if b.cooldown and b.cooldown.SetHideCountdownNumbers then
        pcall(b.cooldown.SetHideCountdownNumbers, b.cooldown, not DB.actionbars.cdNumbers)
    end
    if has then
        UpdateCooldown(b, slot)
        UpdateUsable(b, slot)
        UpdateState(b, slot)
    else
        if b.cooldown then Try(b.cooldown, "Clear") end
        if b.SetChecked then b:SetChecked(false) end
    end
    UpdateHotkey(b)
end

local function ForEachButton(fn)
    for _, bar in ipairs(bars) do for _, b in ipairs(bar.buttons) do fn(b) end end
end
local function UpdateAll() ForEachButton(function(b) safe("barres", Update, b) end) end

local function NewButton(bar, i)
    local name = "ChillQuestBar" .. bar.n .. "Button" .. i
    local ok, b = pcall(CreateFrame, "CheckButton", name, bar.header, "ActionButtonTemplate, SecureActionButtonTemplate")
    if not ok or not b then b = CreateFrame("CheckButton", name, bar.header, "SecureActionButtonTemplate") end
    b.cqBar, b.cqIndex = bar.n, i
    b:SetSize(SIZE, SIZE)
    local icon, cd, hotkey, count = Field(b, "icon"), Field(b, "cooldown"), Field(b, "HotKey"), Field(b, "Count")
    if not icon then
        icon = b:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints()
    end
    if not cd then
        local okC, c = pcall(CreateFrame, "Cooldown", nil, b, "CooldownFrameTemplate")
        if okC and c then c:SetAllPoints() cd = c end
    end
    if not hotkey then
        hotkey = b:CreateFontString(nil, "OVERLAY")
        hotkey:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
        hotkey:SetPoint("TOPRIGHT", -2, -2)
    end
    if not count then
        count = b:CreateFontString(nil, "OVERLAY")
        count:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
        count:SetPoint("BOTTOMRIGHT", -2, 2)
    end
    b.icon, b.cooldown, b.HotKey, b.Count = icon, cd or false, hotkey, count
    b.Name, b.Border = Field(b, "Name") or false, Field(b, "Border") or false
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:RegisterForDrag("LeftButton", "RightButton")
    b:SetAttribute("type", "action")
    b:SetAttribute("index", i)
    b:SetAttribute("action", FIRST[bar.n] + i - 1)
    b:SetAttribute("checkselfcast", true)
    b:SetAttribute("checkfocuscast", true)
    if bar.n == 1 then
        -- la page change : le jeu recalcule l'emplacement de chaque bouton (aussi en combat)
        b:SetAttribute("_childupdate-page", [[
            local page = tonumber(message) or 1
            self:SetAttribute("action", (page - 1) * 12 + self:GetAttribute("index"))
        ]])
    end
    b:HookScript("OnAttributeChanged", function(self, attr) if attr == "action" then safe("barres", Update, self) end end)
    -- glisser un sort hors du bouton (verrouillées : Maj enfoncée), en déposer un dessus
    b:SetScript("OnDragStart", function(self)
        if Busy() then return end
        if DB.actionbars.locked and not unlocked and not (IsShiftKeyDown and IsShiftKeyDown()) then return end
        if PickupAction then PickupAction(Slot(self)) end
        safe("barres", Update, self)
    end)
    b:SetScript("OnReceiveDrag", function(self)
        if Busy() then return end
        if PlaceAction then PlaceAction(Slot(self)) end
        safe("barres", Update, self)
    end)
    b:SetScript("OnEnter", function(self)
        hoverBtn = self
        if GameTooltip.SetAction and HasAction and HasAction(Slot(self)) then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            pcall(GameTooltip.SetAction, GameTooltip, Slot(self))
            GameTooltip:Show()
        elseif CQ.bindMode then
            Tip(self, string.format(T("Barre %d, bouton %d", "Bar %d, button %d"), self.cqBar, self.cqIndex), 1, 0.82, 0)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self) if hoverBtn == self then hoverBtn = nil end TipHide() end)
    return b
end

local function NewBar(n)
    local header = CreateFrame("Frame", "ChillQuestBar" .. n, UIParent, "SecureHandlerStateTemplate")
    header:SetSize(SIZE, SIZE)
    header:SetMovable(true)
    header:SetClampedToScreen(true)
    header:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 40 + (n - 1) * 44)
    local bar = { n = n, header = header, buttons = {} }
    for i = 1, 12 do bar.buttons[i] = NewButton(bar, i) end
    if n == 1 then
        header:SetAttribute("_onstate-page", [[
            self:SetAttribute("page", newstate)
            control:ChildUpdate("page", newstate)
        ]])
        RegisterStateDriver(header, "page", PAGING)
    end
    -- cadre vert « Barre N » quand les barres sont déverrouillées : on le glisse pour placer la barre
    local mover = CreateFrame("Frame", nil, header)
    mover:SetAllPoints()
    mover:SetFrameLevel(header:GetFrameLevel() + 30)
    mover:EnableMouse(true)
    mover:RegisterForDrag("LeftButton")
    mover.bg = mover:CreateTexture(nil, "OVERLAY")
    mover.bg:SetAllPoints()
    mover.bg:SetColorTexture(0.1, 0.8, 0.2, 0.35)
    mover.label = mover:CreateFontString(nil, "OVERLAY")
    mover.label:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    mover.label:SetPoint("CENTER")
    mover.label:SetText(string.format(T("Barre %d", "Bar %d"), n))
    mover:SetScript("OnDragStart", function() if not Busy() then header:StartMoving() end end)
    mover:SetScript("OnDragStop", function()
        header:StopMovingOrSizing()
        local p, _, rp, x, y = header:GetPoint(1)
        local d = BarDB(n)
        d.point, d.rel, d.x, d.y = p, rp, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5)
    end)
    mover:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then CQ.SelectBar(n) end               -- clic droit : régler cette barre
    end)
    mover:SetScript("OnEnter", function(self)
        Tip(self, string.format(T("Barre %d", "Bar %d"), n), 1, 0.82, 0)
        GameTooltip:AddLine(T("Glisser : déplacer. Clic droit : la régler dans les options.",
            "Drag: move. Right-click: set it up in the options."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    mover:SetScript("OnLeave", TipHide)
    mover:Hide()
    bar.mover = mover
    -- transparence : au survol, en combat (marche aussi en combat : ce n'est que l'opacité) ; « toujours » :
    -- pas de travail à chaque image
    local acc = 0
    bar.fade = function(self, dt)
        acc = acc + dt
        if acc < 0.1 then return end
        acc = 0
        local d = BarDB(n)
        local show = d.mode == "always" or unlocked or CQ.bindMode
        if not show and (d.mode == "hover" or d.mode == "hovercombat") then show = self:IsMouseOver() end
        if not show and (d.mode == "combat" or d.mode == "hovercombat") then
            show = (Busy() or (UnitAffectingCombat and UnitAffectingCombat("player"))) and true or false
        end
        self:SetAlpha(show and (d.alpha or 1) or 0)
    end
    return bar
end

------------------------------------------------------------------ formes des cases
-- carré (le jeu), rond, losange, rectangle : un masque sur l'icône et ses lueurs ; le cadre carré du jeu
-- est caché pour les formes autres que le carré. La zone cliquable reste le rectangle du bouton.
local SHAPES = { "square", "round", "diamond", "rect" }
local SHAPE_NAMES = {
    square = { "carré", "square" }, round = { "rond", "round" },
    diamond = { "losange", "diamond" }, rect = { "rectangle", "rectangle" },
}
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local WHITE = "Interface\\Buttons\\WHITE8X8"

local function ShapeSize(shape)
    if shape == "rect" then return math.floor(SIZE * 1.5), math.floor(SIZE * 0.75) end
    return SIZE, SIZE
end

local function Masked(b)
    local list = { b.icon }
    for _, get in ipairs({ "GetHighlightTexture", "GetPushedTexture", "GetCheckedTexture" }) do
        if b[get] then local ok, t = pcall(b[get], b) if ok and t then list[#list + 1] = t end end
    end
    return list
end

local function ApplyShape(b, shape)
    if b.cqShape == shape then return end
    local w, h = ShapeSize(shape)
    b:SetSize(w, h)
    if not b.cqMask and b.CreateMaskTexture then
        local ok, m = pcall(b.CreateMaskTexture, b)
        if ok and m then b.cqMask = m end
    end
    local mask = b.cqMask
    for _, tex in ipairs(Masked(b)) do
        if mask and tex.RemoveMaskTexture then pcall(tex.RemoveMaskTexture, tex, mask) end
    end
    if b.icon then
        if shape == "rect" then b.icon:SetTexCoord(0.08, 0.92, 0.29, 0.71) else b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    end
    if mask and (shape == "round" or shape == "diamond") then
        mask:ClearAllPoints()
        if shape == "round" then
            pcall(mask.SetTexture, mask, CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(b)
            pcall(mask.SetRotation, mask, 0)
        else
            -- un carré tourné de 45° : côté = taille / racine de 2, pour que ses pointes touchent les bords
            pcall(mask.SetTexture, mask, WHITE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetSize(SIZE * 0.7071, SIZE * 0.7071)
            mask:SetPoint("CENTER", b, "CENTER")
            pcall(mask.SetRotation, mask, math.pi / 4)
        end
        for _, tex in ipairs(Masked(b)) do
            if tex.AddMaskTexture then pcall(tex.AddMaskTexture, tex, mask) end
        end
    end
    local normal = b.GetNormalTexture and b:GetNormalTexture()
    if normal then normal:SetAlpha((shape == "square" or shape == "rect") and 1 or 0) end
    local cd = b.cooldown
    if cd then
        cd:ClearAllPoints()
        if shape == "diamond" then
            cd:SetSize(SIZE * 0.6, SIZE * 0.6)              -- le cadran reste dans le losange
            cd:SetPoint("CENTER", b, "CENTER")
        else
            cd:SetAllPoints(b)
        end
        if cd.SetSwipeTexture then pcall(cd.SetSwipeTexture, cd, shape == "round" and CIRCLE or WHITE) end
        if cd.SetUseCircularEdge then pcall(cd.SetUseCircularEdge, cd, shape == "round") end
    end
    b.cqShape = shape
end

-- place, taille et boutons d'une barre (hors combat)
local function LayoutBar(bar)
    local d = BarDB(bar.n)
    local header = bar.header
    local count = math.max(1, math.min(12, d.buttons or 12))
    local cols = math.max(1, math.min(count, d.columns or 12))
    local gap = d.spacing or 4
    local shape = SHAPE_NAMES[d.shape or "square"] and (d.shape or "square") or "square"
    local w, h = ShapeSize(shape)
    local stepX, stepY = w + gap, h + gap
    -- demandé le 23/12 : en arc de cercle (un demi-cercle, ouvert vers le bas) ou en cercle, en plus de la
    -- ligne, de la colonne et de la grille. Le rayon grandit avec le nombre de boutons et l'espacement.
    local layout = d.layout or "grid"
    local radius
    if layout == "circle" then radius = math.max(w, stepX * count / (2 * math.pi))
    elseif layout == "arc" then radius = math.max(w, stepX * math.max(1, count - 1) / math.pi) end
    for i, b in ipairs(bar.buttons) do
        ApplyShape(b, shape)
        b:ClearAllPoints()
        if layout == "circle" then                       -- en partant du haut, dans le sens des aiguilles
            local a = math.pi / 2 - 2 * math.pi * (i - 1) / count
            b:SetPoint("CENTER", header, "CENTER", radius * math.cos(a), radius * math.sin(a))
        elseif layout == "arc" then                      -- de gauche à droite, en passant par le haut
            local a = count > 1 and (math.pi - math.pi * (i - 1) / (count - 1)) or math.pi / 2
            b:SetPoint("CENTER", header, "BOTTOM", radius * math.cos(a), h / 2 + radius * math.sin(a))
        else
            local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
            b:SetPoint("TOPLEFT", header, "TOPLEFT", col * stepX, -row * stepY)
        end
        b:SetShown(i <= count)
    end
    if layout == "circle" then
        header:SetSize(2 * radius + w, 2 * radius + h)
    elseif layout == "arc" then
        header:SetSize(2 * radius + w, radius + h)
    else
        local rows = math.ceil(count / cols)
        header:SetSize(cols * stepX - gap, rows * stepY - gap)
    end
    header:SetScale(d.scale or 1)
    if (d.mode or "always") == "always" then
        header:SetScript("OnUpdate", nil)
        header:SetAlpha(d.alpha or 1)
    else
        header:SetScript("OnUpdate", bar.fade)
    end
    if d.point then
        header:ClearAllPoints()
        header:SetPoint(d.point, UIParent, d.rel or d.point, d.x or 0, d.y or 0)
    end
    header:SetShown(Active() and d.shown and true or false)
end

------------------------------------------------------------------ barres du jeu cachées
local hider = CreateFrame("Frame")
hider:Hide()
local BLIZZ = { "MainActionBar", "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight",
                "MultiBarLeft", "MultiBarRight", "MainMenuBarArtFrame", "MainMenuBarArtFrameBackground" }
local blizzHidden = false
local function HideBlizzard()
    if blizzHidden or Busy() or not DB.actionbars.hideBlizzard then return end
    blizzHidden = true
    for _, name in ipairs(BLIZZ) do
        local f = _G[name]
        if f and f.SetParent then
            if f.HideBase then pcall(f.HideBase, f) else pcall(f.Hide, f) end
            pcall(f.SetParent, f, hider)
        end
    end
    -- les boutons du jeu ne réagissent plus (leurs touches vont aux barres ChillQuest)
    local prefixes = { "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton",
                       "MultiBarLeftButton", "MultiBarRightButton" }
    for _, p in ipairs(prefixes) do
        for i = 1, 12 do
            local b = _G[p .. i]
            if b then
                pcall(b.Hide, b)
                pcall(b.UnregisterAllEvents, b)
                pcall(b.SetAttribute, b, "statehidden", true)
            end
        end
    end
end

------------------------------------------------------------------ raccourcis
-- les touches des barres du jeu (Barre d'action 1, barres 2 à 5) vont aux boutons ChillQuest
local function ApplyBindings()
    if Busy() then CQ.barsPending = true return end
    ClearOverrideBindings(holder)
    if not Active() then return end
    for n = 1, #COMMAND do
        local d = BarDB(n)
        if d.shown then
            for i = 1, 12 do
                local keys = { GetBindingKey(COMMAND[n] .. i) }
                for _, key in ipairs(keys) do
                    SetOverrideBindingClick(holder, false, key, "ChillQuestBar" .. n .. "Button" .. i, "LeftButton")
                end
            end
        end
    end
end

-- mode « Assigner les touches » : survoler un bouton, appuyer sur une touche (Suppr : l'enlever, Échap : fini)
local binder = CreateFrame("Frame", "ChillQuestBarsBinder", UIParent)
binder:SetSize(520, 54)
binder:SetPoint("TOP", 0, -140)
binder:SetFrameStrata("DIALOG")
binder.bg = binder:CreateTexture(nil, "BACKGROUND")
binder.bg:SetAllPoints()
binder.bg:SetColorTexture(0, 0, 0, 0.85)
binder.text = binder:CreateFontString(nil, "OVERLAY")
binder.text:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
binder.text:SetPoint("CENTER")
binder.text:SetWidth(500)
binder:Hide()
if CQ.Skin then CQ.Skin(binder, true) end

local MODIFIERS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true, UNKNOWN = true }

local function SetBindMode(on)
    if on and Busy() then Print(T("Pas en combat.", "Not in combat.")) return end
    CQ.bindMode = on and true or false
    binder:SetShown(CQ.bindMode)
    binder:EnableKeyboard(CQ.bindMode)
    binder.text:SetText(T("Touches : survole un bouton et appuie sur une touche. Suppr : enlever. Échap : terminer.",
        "Keys: hover a button and press a key. Delete: remove. Esc: done."))
    UpdateAll()
end

local function BindKey(key)
    if key == "ESCAPE" then SetBindMode(false) return end
    if MODIFIERS[key] or not hoverBtn or Busy() then return end
    local cmd = Command(hoverBtn.cqBar, hoverBtn.cqIndex)
    if key == "DELETE" or key == "BACKSPACE" then
        for _, k in ipairs({ GetBindingKey(cmd) }) do SetBinding(k) end
    else
        local combo = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
            .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
        SetBinding(combo, cmd)
        Print(string.format(T("%s : barre %d, bouton %d.", "%s: bar %d, button %d."), combo, hoverBtn.cqBar, hoverBtn.cqIndex))
    end
    if SaveBindings and GetCurrentBindingSet then pcall(SaveBindings, GetCurrentBindingSet()) end
    ApplyBindings()
    UpdateAll()
end
binder:SetScript("OnKeyDown", function(self, key)
    if self.SetPropagateKeyboardInput then pcall(self.SetPropagateKeyboardInput, self, false) end
    safe("touches", BindKey, key)
end)

------------------------------------------------------------------ tout mettre en place
local built = false
local RangeTick
local function Setup()
    if Busy() then CQ.barsPending = true return end
    CQ.barsPending = false
    if not DB or Deferred() then return end
    if not Active() and not built then return end            -- jamais allumé : on ne crée rien
    if not built then
        for n = 1, NUM_BARS do bars[n] = NewBar(n) end
        built = true
    end
    for _, bar in ipairs(bars) do LayoutBar(bar) end
    if Active() then HideBlizzard() end
    holder:SetScript("OnUpdate", (Active() and DB.actionbars.colors) and RangeTick or nil)
    ApplyBindings()
    UpdateAll()
end

local function SetUnlocked(on)
    if on and Busy() then Print(T("Pas en combat.", "Not in combat.")) return end
    unlocked = on and true or false
    for _, bar in ipairs(bars) do bar.mover:SetShown(unlocked) end
    UpdateAll()
end

------------------------------------------------------------------ événements
local ev = CreateFrame("Frame")
for _, e in ipairs({ "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_UPDATE_COOLDOWN", "ACTIONBAR_UPDATE_USABLE",
    "ACTIONBAR_UPDATE_STATE", "SPELL_UPDATE_USABLE", "SPELL_UPDATE_COOLDOWN", "UPDATE_BINDINGS",
    "ACTIONBAR_SHOWGRID", "ACTIONBAR_HIDEGRID", "PLAYER_TARGET_CHANGED", "BAG_UPDATE_DELAYED",
    "START_AUTOREPEAT_SPELL", "STOP_AUTOREPEAT_SPELL", "PLAYER_REGEN_ENABLED", "UNIT_INVENTORY_CHANGED",
    "UPDATE_SHAPESHIFT_FORM", "UPDATE_BONUS_ACTIONBAR", "PLAYER_EQUIPMENT_CHANGED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", CQ.Auto(function(_, event, arg)
    if not built or not Active() then
        if event == "PLAYER_REGEN_ENABLED" and CQ.barsPending then safe("barres", Setup) end
        return
    end
    if event == "ACTIONBAR_SHOWGRID" then dragging = true
    elseif event == "ACTIONBAR_HIDEGRID" then dragging = false
    elseif event == "UPDATE_BINDINGS" then
        if Busy() then CQ.barsPending = true else ApplyBindings() end
    elseif event == "PLAYER_REGEN_ENABLED" and CQ.barsPending then
        safe("barres", Setup)
        return
    end
    if event == "ACTIONBAR_SLOT_CHANGED" and type(arg) == "number" and arg > 0 then
        ForEachButton(function(b) if Slot(b) == arg then safe("barres", Update, b) end end)
        return
    end
    UpdateAll()
end))

-- portée : vérifiée 5 fois par seconde sur les boutons visibles
local rangeAcc = 0
RangeTick = function(_, dt)
    rangeAcc = rangeAcc + dt
    if rangeAcc < 0.2 or not built or not Active() or not DB.actionbars.colors then return end
    rangeAcc = 0
    ForEachButton(function(b)
        local slot = Slot(b)
        if b:IsVisible() and slot and HasAction and HasAction(slot) then pcall(UpdateUsable, b, slot) end
    end)
end

On("PLAYER_LOGIN", function() C_Timer.After(0.5, function() safe("barres", Setup) end) end)

------------------------------------------------------------------ pour les options et la commande
local selected = 1
CQ.SelectBar = function(n)
    selected = n
    if CQ.OpenOptions then CQ.OpenOptions("barconf") end
end
CQ.BarsSelected = function() return selected end
CQ.BarsNext = function() selected = selected % NUM_BARS + 1 end
CQ.BarDB = BarDB
CQ.BarsModeName = function(mode) local m = MODE_NAMES[mode or "always"] return T(m[1], m[2]) end
CQ.BarsNextMode = function(d)
    for i, m in ipairs(MODES) do if m == (d.mode or "always") then d.mode = MODES[i % #MODES + 1] return end end
    d.mode = "always"
end
CQ.BarsShapeName = function(shape) local s = SHAPE_NAMES[shape or "square"] or SHAPE_NAMES.square return T(s[1], s[2]) end
local LAYOUTS = { "grid", "arc", "circle" }
local LAYOUT_NAMES = { grid = { "ligne / grille", "row / grid" }, arc = { "arc de cercle", "arc" }, circle = { "cercle", "circle" } }
CQ.BarsLayoutName = function(l) local s = LAYOUT_NAMES[l or "grid"] or LAYOUT_NAMES.grid return T(s[1], s[2]) end
CQ.BarsNextLayout = function(d)
    for i, l in ipairs(LAYOUTS) do if l == (d.layout or "grid") then d.layout = LAYOUTS[i % #LAYOUTS + 1] return end end
    d.layout = "grid"
end
CQ.BarsNextShape = function(d)
    for i, s in ipairs(SHAPES) do if s == (d.shape or "square") then d.shape = SHAPES[i % #SHAPES + 1] return end end
    d.shape = "square"
end
-- le réglage de la barre choisie recopié sur toutes les autres (sauf la place et « affichée »)
CQ.BarsCopyToAll = function(n)
    local src = BarDB(n)
    for m = 1, NUM_BARS do
        if m ~= n then
            local d = BarDB(m)
            for _, k in ipairs({ "buttons", "columns", "scale", "spacing", "alpha", "mode", "shape", "layout" }) do d[k] = src[k] end
        end
    end
end
-- Barres ChillQuest éteintes alors que celles du jeu sont cachées : le jeu ne sait les remettre qu'en
-- rechargeant l'interface. Retour d'un joueur (22/12) : « même en le décochant ça n'avait rien remis en
-- place » ; on propose donc tout de suite de recharger, en un clic.
if StaticPopupDialogs then
    StaticPopupDialogs.CHILLQUEST_RELOAD_BARS = {
        text = "ChillQuest", button1 = RELOADUI or "Reload", button2 = CANCEL or "Cancel",
        OnShow = function(self)
            local t = self.text or self.Text
            if t and t.SetText then
                t:SetText(T("Pour retrouver les barres d'action du jeu à leur place, il faut recharger l'interface. Recharger maintenant ?",
                    "To get the game's action bars back in place, the interface must be reloaded. Reload now?"))
            end
        end,
        OnAccept = function() if ReloadUI then ReloadUI() end end,
        timeout = 0, whileDead = true, hideOnEscape = true,
    }
end
CQ.UpdateBars = function()
    safe("barres", Setup)
    if blizzHidden and (not Active() or not DB.actionbars.hideBlizzard) then
        if StaticPopup_Show then StaticPopup_Show("CHILLQUEST_RELOAD_BARS") end
        Print(T("Barres ChillQuest éteintes : recharge l'interface (/reload) pour retrouver les barres du jeu.",
            "ChillQuest bars off: reload the interface (/reload) to get the game's bars back."))
    end
end
CQ.BarsUnlocked = function() return unlocked end
CQ.SetBarsUnlocked = SetUnlocked
CQ.SetBindMode = SetBindMode

-- /chill barres [on | off | deverrouiller | touches]
local function BarsCommand(arg)
    arg = arg or ""
    if Deferred() then
        Print(T("Bartender, Dominos ou ElvUI est chargé : ChillQuest lui laisse les barres.",
            "Bartender, Dominos or ElvUI is loaded: ChillQuest leaves the bars to it."))
        return
    end
    if arg == "on" or arg == "off" then
        DB.actionbars.on = (arg == "on")
        if not DB.actionbars.on and blizzHidden then
            Print(T("Barres ChillQuest éteintes : /reload pour retrouver les barres du jeu.",
                "ChillQuest bars off: /reload to get the game's bars back."))
        end
        Setup()
    elseif arg == "deverrouiller" or arg == "unlock" or arg == "placer" or arg == "move" then
        SetUnlocked(not unlocked)
    elseif arg == "touches" or arg == "keys" or arg == "bind" then
        SetBindMode(not CQ.bindMode)
    end
    Print(string.format(T("Barres d'action ChillQuest : %s.", "ChillQuest action bars: %s."),
        DB.actionbars.on and T("|cff55ff55oui|r", "|cff55ff55yes|r") or T("|cffff5555non|r", "|cffff5555no|r")))
    if arg == "" then
        Print(T("/chill barres on | off | deverrouiller (placer les barres) | touches (assigner les touches)",
            "/chill bars on | off | unlock (move the bars) | keys (assign keys)"))
    end
end
CQ.BarsCommand = BarsCommand

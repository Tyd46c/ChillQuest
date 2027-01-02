-- ChillQuest - flèche TomTom au sol, sous le personnage (/chill fleche), ou boussole fixe.
-- Un addon ne peut pas dessiner dans le monde en 3D, seulement sur l'écran. Mais le personnage est toujours
-- au milieu de l'écran : on dessine sous ses pieds un anneau « couché » (une ellipse : un cercle au sol vu
-- par la caméra) et, sur cet anneau, la flèche vue de dessus de TomTom, aplatie de la même façon, du côté
-- où il faut aller. L'ensemble suit le zoom de la caméra, et les clics passent au travers.
-- La cible, la direction et la distance viennent des fonctions publiques de TomTom : la flèche au sol
-- montre exactement ce que montrerait la flèche de TomTom, dont elle prend la place.
-- Le jeu ne dit pas où est le personnage à l'écran quand la caméra s'incline : l'anneau colle aux pieds
-- à l'angle habituel seulement. Deuxième mode, « fixe » : la même flèche en vraie boussole (un cercle) à une
-- place fixe de l'écran, au-dessus des barres d'action ; elle ne dépend ni du zoom ni de l'angle.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, SetL, Print, safe, On = CQ.T, CQ.SetL, CQ.Print, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local GROUND_K = 0.42             -- aplatissement : la caméra regarde le sol en biais
local GROUND_DOTS = 32
local GROUND_IMG = "Interface\\AddOns\\TomTom\\Images\\Modern\\ArrowNavTopDownColour"
local groundTarget, groundHooked, groundResolver, groundRingR, groundRingK, groundArrived
local groundTuning = false        -- panneau de réglage ouvert : la flèche se montre même sans destination
local groundDragging = false      -- la boussole est glissée à la souris : on ne la replace pas
local groundMouse = false         -- la boussole capte la souris (seulement pendant le réglage, en mode fixe)

local ground = CreateFrame("Frame", "ChillQuestGroundArrow", UIParent)
ground:SetSize(10, 10)
ground:SetFrameStrata("BACKGROUND")
ground:EnableMouse(false)
ground:SetMovable(true)
ground:SetClampedToScreen(true)
ground:RegisterForDrag("LeftButton")
ground:Hide()
ground.dots = {}
for i = 1, GROUND_DOTS do
    ground.dots[i] = ground:CreateTexture(nil, "BACKGROUND")
end
ground.arrow = ground:CreateTexture(nil, "ARTWORK")
ground.dist = ground:CreateFontString(nil, "OVERLAY")
ground.dist:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
-- (02/01) ombre portée : la même chose en noir, un peu décalée, dessous ; on la voit mieux sur sol clair
ground.dist:SetShadowOffset(2, -2)
ground.dist:SetShadowColor(0, 0, 0, 1)
ground.shade = ground:CreateTexture(nil, "ARTWORK", nil, -2)
ground.shade:SetVertexColor(0, 0, 0, 0.55)
ground.shades = {}
for i = 1, GROUND_DOTS do ground.shades[i] = ground:CreateTexture(nil, "BACKGROUND", nil, -8) end
-- demandé le 24/12 : les lettres N, O, S, E autour du cercle (elles tournent avec le personnage)
ground.letters = {}
for i, l in ipairs({ { "N", "N" }, { "O", "W" }, { "S", "S" }, { "E", "E" } }) do
    local fs = ground:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 1)
    if i == 1 then fs:SetTextColor(1, 0.35, 0.2) else fs:SetTextColor(1, 0.9, 0.6) end
    fs.l = l
    fs:Hide()
    ground.letters[i] = fs
end
-- (28/12) boussole réglable : entre-deux (NE, SO...), couleur, forme, taille des lettres, cercle, distance
for i, l in ipairs({ { "NO", "NW" }, { "SO", "SW" }, { "SE", "SE" }, { "NE", "NE" } }) do
    local fs = ground:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 1)
    fs.l = l
    fs:Hide()
    ground.letters[4 + i] = fs
end
local lettersF, lettersR, lettersK

-- premier choix de chaque liste = l'aspect d'origine
local CHOICES = {
    color = { { "or", "doré", "gold", 1, 0.82, 0.25 }, { "blanc", "blanc", "white", 1, 1, 1 },
              { "vert", "vert", "green", 0.35, 1, 0.45 }, { "bleu", "bleu", "blue", 0.35, 0.75, 1 },
              { "rouge", "rouge", "red", 1, 0.35, 0.3 }, { "violet", "violet", "purple", 0.8, 0.5, 1 },
              { "classe", "ta classe", "your class" } },
    shape = { { "rond", "ronde", "round" }, { "carre", "carrée", "square" }, { "losange", "losange", "diamond" },
              { "octogone", "octogone", "octagon" }, { "demi", "demi-cercle", "half circle" } },
    lsize = { { 12, "normales", "normal" }, { 15, "grandes", "large" }, { 18, "très grandes", "huge" },
              { 9, "petites", "small" } },
    dist = { { "m", "oui", "yes" }, { "temps", "avec le temps", "with time" }, { "non", "non", "no" } },
    arrow = { { "std", "d'origine", "original" }, { "mini", "minicarte", "minimap" }, { "chevron", "chevron", "chevron" } },
    asize = { { 1, "normale", "normal" }, { 1.4, "grande", "large" }, { 1.8, "très grande", "huge" }, { 0.7, "petite", "small" } },
}
local function Choice(kind)
    local v = DB and DB.arrowFeet and DB.arrowFeet[kind]
    for i, c in ipairs(CHOICES[kind]) do if c[1] == v then return c, i end end
    return CHOICES[kind][1], 1
end

local function Color()
    local c = Choice("color")
    if c[1] == "classe" then
        local _, class = UnitClass("player")
        local k = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if k then return k.r, k.g, k.b end
        return 1, 0.82, 0.25
    end
    return c[4], c[5], c[6]
end

-- flèche « chevron » : dessinée avec des points (aucune image à charger)
ground.chevron = {}
for i = 1, 11 do ground.chevron[i] = ground:CreateTexture(nil, "OVERLAY") ground.chevron[i]:Hide() end
local function HideChevron()
    for _, d in ipairs(ground.chevron) do d:Hide() end
end

-- distance du centre au bord de la forme dans la direction th (1 = le cercle)
local function Shape(th)
    local s = Choice("shape")[1]
    local x, y = math.abs(math.sin(th)), math.abs(math.cos(th))
    if s == "carre" then return 0.88 / math.max(x, y) end
    if s == "losange" then return 1.2 / (x + y) end
    if s == "octogone" then
        local part = math.pi / 4
        return math.cos(part / 2) / math.cos((th % part) - part / 2)
    end
    return 1
end

-- La flèche habituelle de TomTom ne disparaît pas vraiment : on la confie à un parent invisible. TomTom
-- continue ainsi tout son travail (arrivée, point suivant le plus proche...) sans qu'elle se voie ni
-- capte les clics. On la lui rend telle quelle quand la flèche au sol est coupée.
local tomtomHider = CreateFrame("Frame", nil, UIParent)
tomtomHider:SetAlpha(0)

local function SetTomTomArrowHidden(hide)
    local a = _G.TomTomCrazyArrow or _G.ChillQuestNavArrow   -- TomTom, ou la flèche de ChillQuest (Waypoints.lua)
    if not a then return end
    if hide then
        if a:GetParent() ~= tomtomHider then a:SetParent(tomtomHider) end
        a:EnableMouse(false)
    elseif a:GetParent() == tomtomHider then
        a:SetParent(UIParent)
        if CQ.TomTom and CQ.TomTom.ShowHideCrazyArrow then pcall(CQ.TomTom.ShowHideCrazyArrow, CQ.TomTom) end
    end
end

-- s'abonne aux changements de cible de la flèche TomTom (une seule fois)
local function GroundHook()
    if groundHooked or not (CQ.TomTom and CQ.TomTom.RegisterCallback) then return end
    groundHooked = true
    pcall(CQ.TomTom.RegisterCallback, "ChillQuest", "ArrowTargetChanged", function(_, uid) groundTarget = uid end)
    pcall(CQ.TomTom.RegisterCallback, "ChillQuest", "ArrowSettingsApplied", function()
        if DB and DB.arrowFeet and DB.arrowFeet.on then SetTomTomArrowHidden(true) end
    end)
    local p = CQ.TomTom.private                       -- cible déjà posée avant nous (points sauvegardés...)
    if p and p.GetCrazyArrowTarget then
        local ok, uid = pcall(p.GetCrazyArrowTarget)
        if ok and uid then groundTarget = uid end
    end
    if CQ.TomTom.GetSpriteRotateTexCoordsResolver then
        local ok, fn = pcall(CQ.TomTom.GetSpriteRotateTexCoordsResolver, CQ.TomTom, 2304, 3072, 256, 256, 9, 12)
        if ok and type(fn) == "function" then groundResolver = fn end
    end
    -- TomTom récent : sa flèche vue de dessus ; sinon, la flèche de la minicarte du jeu
    ground.arrow:SetTexture(groundResolver and GROUND_IMG or "Interface\\Minimap\\MinimapArrow")
end

-- distance sous la flèche : en mètres (convertis) en français, en yards (unité du jeu) en anglais
local function GroundDistText(yards)
    if CQ.Lang() == "en" then return string.format("%d yd", math.floor(yards + 0.5)) end
    local m = yards * 0.9144
    if m >= 1000 then return (string.format("%.1f km", m / 1000):gsub("%.", ",")) end
    return string.format("%d m", math.floor(m + 0.5))
end

-- facteur de taille selon le zoom de la caméra (1 = zoom du réglage) ; nil = vue à la première personne
local function GroundZoomFactor()
    local z = GetCameraZoom and tonumber(GetCameraZoom())
    if not z then return 1 end
    if z < 1 then return nil end
    local f = (DB.arrowFeet.zoom or z) / z
    if f < 0.45 then f = 0.45 elseif f > 2 then f = 2 end
    return f
end

-- distance d'arrivée réglée dans TomTom (lue sans créer de fonction à chaque image)
local function TomTomArrival()
    local db = CQ.TomTom.db
    local p = type(db) == "table" and db.profile
    local a = type(p) == "table" and p.arrow
    return type(a) == "table" and a.arrival or nil
end

-- ce qui est déjà à l'écran : à chaque image, on ne refait que ce qui a changé (rien quand on ne bouge pas)
local anchorFixed, anchorX, anchorY          -- ancrage du cadre
local arrowA, arrowR, arrowK                 -- angle et taille de la flèche
local distText, distY                        -- texte de distance et sa hauteur
local blinkPhase, blinkAt, blinkShine, blinkStyle = 0, nil, nil, nil      -- le clignotement de la flèche
local arrowW, arrowH                         -- sa taille normale (elle grossit un peu en approchant)
local groundF = 1                            -- zoom du dernier dessin (pour l'ancre)

local function ForgetDrawn()
    anchorFixed, anchorX, anchorY, arrowA, arrowR, arrowK, distText, distY = nil, nil, nil, nil, nil, nil, nil, nil
    lettersF = nil
    groundRingR = nil
end

local function UpdateGround()
    local af = DB and DB.arrowFeet
    if not (af and af.on and CQ.TomTom and CQ.TomTom.GetDistanceToWaypoint) then
        ground:Hide()
        return
    end
    local dist, dir
    local facing = GetPlayerFacing and GetPlayerFacing()
    if groundTarget and type(facing) == "number" then
        local okD, d = pcall(CQ.TomTom.GetDistanceToWaypoint, CQ.TomTom, groundTarget)
        local okA, a = pcall(CQ.TomTom.GetDirectionToWaypoint, CQ.TomTom, groundTarget)
        if okD and okA and type(d) == "number" and type(a) == "number" then dist, dir = d, a end
    end
    -- pendant le réglage, sans destination : la flèche se montre quand même, droit devant
    local demo = (not dist) and groundTuning
    if demo then dir, facing = 0, 0 end
    -- mode « fixe » (boussole) : un vrai cercle à une place fixe de l'écran, sans zoom ;
    -- mode « sol » : l'ellipse sous les pieds, qui suit le zoom de la caméra
    local fixed = af.mode == "fixe"
    local f = fixed and 1 or GroundZoomFactor()
    local K = fixed and 1 or GROUND_K
    -- pas de destination, autre continent, donjon (le jeu cache la position), vue à la première personne (sol)
    if not ((dist or demo) and f) then
        ground:Hide()
        return
    end
    -- la boussole ne capte la souris que pendant le réglage (pour la glisser) : sinon les clics passent au travers
    local wantMouse = (groundTuning and fixed) and true or false
    if wantMouse ~= groundMouse then
        groundMouse = wantMouse
        ground:EnableMouse(wantMouse)
    end
    local R = (fixed and (af.fsize or 34) or (af.size or 46)) * f
    if not groundDragging then                         -- pendant un glisser, c'est la souris qui place le cadre
        local ax, ay
        groundF = f
        if fixed then ax, ay = af.fx or 0, af.fy or 190 else ax, ay = (af.x or 0) * f, (af.y or -62) * f end
        local free = not (DB.clock and DB.clock.locked)          -- « Éléments verrouillés » : plus d'ancre
        if ground.grip and ground.grip:IsShown() ~= free then ground.grip:SetShown(free) end
        if anchorFixed ~= fixed or anchorX ~= ax or anchorY ~= ay then
            anchorFixed, anchorX, anchorY = fixed, ax, ay
            ground:ClearAllPoints()
            ground:SetPoint("CENTER", UIParent, fixed and "BOTTOM" or "CENTER", ax, ay)
        end
    end

    local arrival = 10
    local okP, prof = pcall(TomTomArrival)
    if okP and type(prof) == "number" then arrival = prof end
    local arrived = (not demo) and dist <= arrival

    -- l'anneau : ne bouge qu'avec le zoom (ou le mode) ; au sol, points du fond plus petits et plus pâles
    -- (profondeur) ; vert et pulsant à l'arrivée
    if groundRingR ~= R or groundRingK ~= K or arrived or groundArrived ~= arrived then
        local pulse = arrived and (0.55 + 0.45 * math.sin(GetTime() * 6)) or 1
        local moved = groundRingR ~= R or groundRingK ~= K
        local cr, cg, cb = Color()
        local show = af.ring ~= false
        local half = Choice("shape")[1] == "demi"
        if moved then
            local plain = Choice("color")[1] == "or"
            if ground.arrow.SetDesaturated then ground.arrow:SetDesaturated(not plain) end
            if plain then ground.arrow:SetVertexColor(1, 1, 1) else ground.arrow:SetVertexColor(cr, cg, cb) end
            ground.dist:SetTextColor(1, 1, 1)
            if not plain then ground.dist:SetTextColor(cr, cg, cb) end
        end
        for i, t in ipairs(ground.dots) do
            local th = (i - 1) / GROUND_DOTS * 2 * math.pi
            t:SetShown(show and not (half and math.cos(th) < -0.1))
            ground.shades[i]:SetShown(show and not (half and math.cos(th) < -0.1))
            local back = fixed and 0 or (math.cos(th) + 1) / 2   -- 1 = fond de l'anneau (loin), 0 = devant
            if moved then
                local s = (2.8 - back) * f
                if fixed then t:SetSize(s * 1.2, s * 1.2) else t:SetSize(s * 1.5, s) end
                t:ClearAllPoints()
                local m = Shape(th)
                t:SetPoint("CENTER", ground, "CENTER", R * m * math.sin(th), R * m * K * math.cos(th))
                local sh = ground.shades[i]
                sh:SetSize(fixed and s * 1.2 or s * 1.5, fixed and s * 1.2 or s)
                sh:SetColorTexture(0, 0, 0, 0.6)
                sh:ClearAllPoints()
                sh:SetPoint("CENTER", t, "CENTER", 1.5, -1.5)
            end
            if arrived then
                t:SetColorTexture(0.35, 1, 0.35, (0.95 - 0.4 * back) * pulse)
            else
                t:SetColorTexture(cr, cg, cb, fixed and 0.8 or (0.65 - 0.35 * back))
            end
        end
        if moved then ground:SetSize(2 * R + 16, 2 * R * K + 16) end     -- zone saisissable pour glisser la boussole
        groundRingR, groundRingK, groundArrived = R, K, arrived
    end

    -- les lettres : nord = direction 0 du jeu, ouest = +90° (le jeu compte vers la gauche)
    if DB and DB.hud and DB.hud.groundLetters ~= false and type(facing) == "number" then
        if facing ~= lettersF or R ~= lettersR or K ~= lettersK then
            lettersF, lettersR, lettersK = facing, R, K
            local which = af.letters or "4"
            local size = Choice("lsize")[1]
            local cr, cg, cb = Color()
            for i, fs in ipairs(ground.letters) do
                local a = (i <= 4 and (i - 1) * math.pi / 2 or (i - 5) * math.pi / 2 + math.pi / 4) - facing
                local m = Shape(a)
                fs:SetFont(STANDARD_TEXT_FONT, i <= 4 and size or size - 3, "OUTLINE")
                if i == 1 then fs:SetTextColor(1, 0.35, 0.2)
                elseif Choice("color")[1] == "or" then fs:SetTextColor(1, 0.9, 0.6)
                else fs:SetTextColor(cr, cg, cb) end
                fs:SetText(T(fs.l[1], fs.l[2]))
                fs:ClearAllPoints()
                fs:SetPoint("CENTER", ground, "CENTER", -(R * m + size - 1) * math.sin(a), (R * m * K + size - 3) * math.cos(a))
                fs:SetShown(i == 1 or (which == "4" and i <= 4) or which == "8")
            end
        end
    elseif lettersF ~= false then
        lettersF = false
        for _, fs in ipairs(ground.letters) do fs:Hide() end
    end

    local txt
    if arrived then
        ground.arrow:Hide()
        ground.shade:Hide()
        HideChevron()
        arrowA = nil
        txt = "|cff55ff55" .. T("Arrivé !", "Arrived!") .. "|r"
    else
        -- angle par rapport à là où regarde le personnage : 0 = devant (haut de l'ellipse), + = à gauche
        local a = dir - facing
        if a ~= arrowA or R ~= arrowR or K ~= arrowK then
            arrowA, arrowR, arrowK = a, R, K
            local W = R * Choice("asize")[1]
            local style = Choice("arrow")[1]
            ground.arrow:SetAlpha(style == "chevron" and 0 or 1)
            HideChevron()
            local m = Shape(a)
            ground.arrow:ClearAllPoints()
            ground.arrow:SetPoint("CENTER", ground, "CENTER", -R * m * math.sin(a), R * m * K * math.cos(a))
            if style == "chevron" then
                ground.arrow:SetSize(W, W)
                local cr, cg, cb = Color()
                local ca, sa, dot = math.cos(a), math.sin(a), math.max(2.5, W * 0.11)
                for i, d in ipairs(ground.chevron) do
                    local n = i - 6                                  -- 0 : la pointe ; de chaque côté, les branches
                    local x, y = n * W * 0.075, W * 0.32 - math.abs(n) * W * 0.13
                    d:SetColorTexture(cr, cg, cb, 1)
                    d:SetSize(dot, dot)
                    d:ClearAllPoints()
                    d:SetPoint("CENTER", ground.arrow, "CENTER", x * ca - y * sa, (x * sa + y * ca) * K)
                    d:Show()
                end
            elseif style == "std" and groundResolver then
                ground.arrow:SetTexture(GROUND_IMG)
                ground.arrow:SetRotation(0)
                ground.arrow:SetSize(W, W * K)          -- flèche vue de dessus, aplatie comme le sol (boussole : pas aplatie)
                ground.arrow:SetTexCoord(groundResolver(a))
                ground.shade:SetTexture(GROUND_IMG)
                ground.shade:SetRotation(0)
                ground.shade:SetSize(W, W * K)
                ground.shade:SetTexCoord(groundResolver(a))
                arrowW, arrowH = W, W * K
            else
                ground.arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
                ground.arrow:SetTexCoord(0, 1, 0, 1)
                ground.arrow:SetSize(W * 0.6, W * 0.6)
                ground.arrow:SetRotation(a)
                ground.shade:SetTexture("Interface\\Minimap\\MinimapArrow")
                ground.shade:SetTexCoord(0, 1, 0, 1)
                ground.shade:SetSize(W * 0.6, W * 0.6)
                ground.shade:SetRotation(a)
                arrowW, arrowH = W * 0.6, W * 0.6
            end
            if style == "chevron" then arrowW, arrowH = nil, nil end
            blinkShine = nil                 -- taille remise : le clignotement la reprend
            ground.shade:ClearAllPoints()
            ground.shade:SetPoint("CENTER", ground.arrow, "CENTER", 3, -3)
        end
        if not ground.arrow:IsShown() then ground.arrow:Show() end
        local cast = Choice("arrow")[1] ~= "chevron"
        if ground.shade:IsShown() ~= cast then ground.shade:SetShown(cast) end
        local how = Choice("dist")[1]
        if demo then txt = "|cffffd100" .. T("Réglage", "Tuning") .. "|r"
        elseif how == "non" then txt = ""
        else
            txt = GroundDistText(dist)
            local speed = how == "temps" and GetUnitSpeed and GetUnitSpeed("player")
            if CQ.Plain(speed) and type(speed) == "number" and speed > 1 then
                local s = math.floor(dist / speed + 0.5)
                txt = txt .. " - " .. (s < 60 and (s .. " s") or string.format("%d min %02d", math.floor(s / 60), s % 60))
            end
        end
    end
    -- clignotement selon la distance (02/01) : à moins de 500 m, de plus en plus vite (1 à 4 fois par seconde)
    local shine, grow = 1, 1
    if not (arrived or demo) and af.blink ~= false then
        local near = 1 - dist * 0.9144 / 500
        if near > 0 then
            local now = GetTime()
            blinkPhase = (blinkPhase + math.min(0.2, now - (blinkAt or now)) * (1 + 3 * near)) % 1
            blinkAt = now
            local wave = math.cos(blinkPhase * 2 * math.pi)
            shine = 0.775 + 0.225 * wave                 -- doux : jamais sous la moitié
            grow = 1 + 0.2 * near + 0.06 * near * wave   -- un quart de plus au maximum
        end
    end
    if shine ~= blinkShine or Choice("arrow")[1] ~= blinkStyle then
        blinkShine, blinkStyle = shine, Choice("arrow")[1]
        ground.arrow:SetAlpha(blinkStyle == "chevron" and 0 or shine)
        ground.shade:SetAlpha(shine)
        for _, d in ipairs(ground.chevron) do d:SetAlpha(shine) end
        if arrowW then
            ground.arrow:SetSize(arrowW * grow, arrowH * grow)
            ground.shade:SetSize(arrowW * grow, arrowH * grow)
        end
    end
    if txt ~= distText then
        distText = txt
        ground.dist:SetText(txt)
    end
    -- (capture du 28/12) la distance passait sur le « S » : avec les lettres, elle se place sous elles
    local deep = R * K * (Choice("shape")[1] == "losange" and 1.2 or 1)
    local low = deep + (lettersF and Choice("lsize")[1] + 6 or 4)
    if distY ~= low then
        distY = low
        ground.dist:ClearAllPoints()
        ground.dist:SetPoint("TOP", ground, "CENTER", 0, -distY)
    end
    if not ground:IsShown() then ground:Show() end
end

-- boussole, pendant le réglage : on la glisse à la souris ; sa place est gardée depuis le bas de l'écran
ground:SetScript("OnDragStart", function(self)
    groundDragging = true
    anchorFixed = nil                  -- le jeu déplace le cadre : il faudra le réancrer ensuite
    self:StartMoving()
end)
local function DropGround()
    ground:StopMovingOrSizing()
    groundDragging = false
    anchorFixed = nil
    local cx, cy = ground:GetCenter()
    local ux, uy = UIParent:GetCenter()
    local af = DB and DB.arrowFeet
    if cx and cy and ux and uy and af then
        if af.mode == "fixe" then
            af.fx, af.fy = math.floor(cx - ux + 0.5), math.floor(cy + 0.5)
        else                                    -- au sol : l'écart au centre, au zoom de référence
            af.x, af.y = math.floor((cx - ux) / groundF + 0.5), math.floor((cy - uy) / groundF + 0.5)
        end
    end
    safe("fleche au sol", UpdateGround)
end
ground:SetScript("OnDragStop", DropGround)

-- (02/01) une petite ancre discrète au coin, comme les autres cadres : on la tient, on déplace, on lâche
local grip = CreateFrame("Button", nil, ground)
ground.grip = grip
grip:SetSize(14, 14)
grip:SetPoint("CENTER", ground, "TOPRIGHT", 0, 0)
grip.dot = grip:CreateTexture(nil, "OVERLAY")
grip.dot:SetAllPoints()
grip.dot:SetTexture("Interface\\CURSOR\\UI-Cursor-Move")
grip:SetAlpha(0.35)
grip:SetScript("OnMouseDown", function(_, button)
    local af = DB and DB.arrowFeet
    if not af then return end
    if button == "RightButton" then                       -- place d'origine
        if af.mode == "fixe" then af.fx, af.fy = nil, nil else af.x, af.y = nil, nil end
        anchorFixed = nil
        safe("fleche au sol", UpdateGround)
        return
    end
    groundDragging = true
    anchorFixed = nil
    ground:StartMoving()
end)
grip:SetScript("OnMouseUp", function(_, button)
    if button ~= "RightButton" and groundDragging then DropGround() end
end)
grip:SetScript("OnHide", function() if groundDragging then DropGround() end end)
grip:SetScript("OnEnter", function(self)
    self:SetAlpha(1)
    CQ.Tip(self, T("Maintiens le clic pour déplacer", "Hold the click to move"), 1, 0.82, 0)
    GameTooltip:AddLine(T("Clic droit : place d'origine", "Right-click: original place"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
grip:SetScript("OnLeave", function(self) self:SetAlpha(0.35) GameTooltip:Hide() end)

-- le moteur de la flèche : ~33 fois par seconde, seulement quand la flèche est allumée (caché sinon :
-- le jeu n'appelle pas OnUpdate d'un cadre caché, la flèche éteinte ne coûte donc rien)
local groundAcc = 0
local groundDriver = CreateFrame("Frame")
groundDriver:Hide()
groundDriver:SetScript("OnUpdate", function(_, el)
    groundAcc = groundAcc + el
    if groundAcc < 0.03 then return end
    groundAcc = 0
    safe("fleche au sol", UpdateGround)
end)

-- met en place (ou retire) la flèche au sol selon le réglage
local function ApplyCore()
    if not DB then return end
    GroundHook()
    local on = DB.arrowFeet.on and CQ.TomTom ~= nil and CQ.TomTom.GetDistanceToWaypoint ~= nil
    if on and not DB.arrowFeet.zoom and GetCameraZoom then
        local z = tonumber(GetCameraZoom())
        if z and z >= 1 then DB.arrowFeet.zoom = z end   -- le zoom du moment sert de référence
    end
    SetTomTomArrowHidden(DB.arrowFeet.on)
    groundDriver:SetShown(on and true or false)
    ForgetDrawn()
    UpdateGround()
end

------------------------------------------------------------------ réglage par boutons
-- Un petit panneau à côté de la flèche. Au sol : chaque clic prend le zoom du moment comme référence (on
-- règle à son zoom habituel). Boussole fixe : hauteur et taille ne dépendent pas du zoom ; on peut aussi
-- la glisser à la souris.
local STEP = 4                    -- pas des boutons (pixels)
local STEP_FIXED_Y = 12           -- boussole : pas plus grand pour la monter / descendre (elle part du bas)

-- vy, vs : -1, 0 ou 1 (hauteur, taille) ; reset : valeurs par défaut du mode en cours
local function TuneGround(vy, vs, reset)
    local af = DB.arrowFeet
    local d = CQ.defaults.arrowFeet
    if af.mode == "fixe" then
        if reset then
            af.fx, af.fy, af.fsize = d.fx, d.fy, d.fsize
        else
            af.fy = math.max(0, math.min(2000, (af.fy or d.fy) + vy * STEP_FIXED_Y))
            af.fsize = math.max(16, math.min(90, (af.fsize or d.fsize) + vs * STEP))
        end
    else
        local f = af.on and GroundZoomFactor() or 1
        if reset then
            af.y, af.size, af.x = d.y, d.size, nil
        else
            af.x = af.x and math.floor(af.x * f + 0.5)       -- le zoom de référence change : la largeur aussi
            af.y = math.floor((af.y or -62) * f + 0.5) + vy * STEP
            af.size = math.max(20, math.min(120, math.floor((af.size or 46) * f + 0.5) + vs * STEP))
        end
        local z = GetCameraZoom and tonumber(GetCameraZoom())
        if z and z >= 1 then af.zoom = z end
    end
    af.on = true
    ApplyCore()
end

local tune = CreateFrame("Frame", "ChillQuestGroundTune", UIParent)
tune:SetSize(190, 348)
tune:SetPoint("CENTER", UIParent, "CENTER", 210, -40)      -- à droite du personnage
tune:SetFrameStrata("HIGH")
tune:SetClampedToScreen(true)
tune:SetMovable(true)
tune:EnableMouse(true)
tune:RegisterForDrag("LeftButton")
tune:SetScript("OnDragStart", function(self) self:StartMoving() end)
tune:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
tune:SetScript("OnHide", function()
    groundTuning = false
    if groundDragging then ground:StopMovingOrSizing() groundDragging = false end
end)
tune.bg = tune:CreateTexture(nil, "BACKGROUND")
tune.bg:SetAllPoints()
tune.bg:SetColorTexture(0, 0, 0, 0.85)
tune.title = tune:CreateFontString(nil, "OVERLAY")
tune.title:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
tune.title:SetPoint("TOP", 0, -6)
tune.title:SetTextColor(1, 0.82, 0)
tune.hint = tune:CreateFontString(nil, "OVERLAY")
tune.hint:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
tune.hint:SetPoint("TOP", 0, -21)
tune.hint:SetWidth(176)                                     -- le texte passe à la ligne dans le panneau
tune.hint:SetJustifyH("CENTER")
tune.hint:SetTextColor(0.75, 0.75, 0.75)
tune:Hide()
table.insert(UISpecialFrames, "ChillQuestGroundTune")      -- Échap ferme le panneau
CQ.Skin(tune, true, true)

local function TuneButton(fr, en, x, y, r, g, b, fn)
    local btn = CreateFrame("Button", nil, tune)
    btn:SetSize(84, 20)
    btn:SetPoint("TOPLEFT", x, y)
    btn.bg = btn:CreateTexture(nil, "BACKGROUND")
    btn.bg:SetAllPoints()
    btn.bg:SetColorTexture(r, g, b, 0.9)
    btn.txt = btn:CreateFontString(nil, "OVERLAY")
    btn.txt:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    btn.txt:SetPoint("CENTER")
    SetL(btn.txt, fr, en)
    btn:SetScript("OnClick", function() safe("reglage fleche", fn) end)
    return btn
end

-- le mode en cours (sol / boussole) : titre, conseil, et celui des deux boutons de mode qui est actif
local function RefreshTune()
    local fixed = DB and DB.arrowFeet and DB.arrowFeet.mode == "fixe"
    tune.title:SetText(fixed and T("Boussole fixe", "Fixed compass") or T("Flèche au sol", "Ground arrow"))
    tune.hint:SetText(fixed and T("Glisse la boussole au-dessus de tes barres d'action", "Drag the compass above your action bars")
                             or T("Cale l'anneau sur tes pieds, à ton zoom habituel", "Fit the ring around your feet, at your usual zoom"))
    -- le mode actif en vert
    tune.btnSol.bg:SetColorTexture(fixed and 0.2 or 0.18, fixed and 0.2 or 0.49, fixed and 0.24 or 0.29, 0.9)
    tune.btnFixe.bg:SetColorTexture(fixed and 0.18 or 0.2, fixed and 0.49 or 0.2, fixed and 0.29 or 0.24, 0.9)
end

local function SetGroundMode(mode)
    local af = DB.arrowFeet
    af.mode, af.on = mode, true
    ApplyCore()
    RefreshTune()
end

tune.btnSol = TuneButton("Au sol", "Ground", 8, -50, 0.2, 0.2, 0.24, function() SetGroundMode("sol") end)
tune.btnFixe = TuneButton("Boussole", "Compass", 98, -50, 0.2, 0.2, 0.24, function() SetGroundMode("fixe") end)
TuneButton("Monter", "Up", 8, -76, 0.2, 0.2, 0.24, function() TuneGround(1, 0) end)
TuneButton("Descendre", "Down", 98, -76, 0.2, 0.2, 0.24, function() TuneGround(-1, 0) end)
TuneButton("Plus grand", "Bigger", 8, -100, 0.2, 0.2, 0.24, function() TuneGround(0, 1) end)
TuneButton("Plus petit", "Smaller", 98, -100, 0.2, 0.2, 0.24, function() TuneGround(0, -1) end)
local LETTERS = { { "4", "N O S E", "N W S E" }, { "8", "8 directions", "8 directions" }, { "n", "le nord seul", "north only" },
                  { "0", "aucune", "none" } }
local function LettersNow()
    if DB and DB.hud and DB.hud.groundLetters == false then return 4 end
    local v = DB and DB.arrowFeet and DB.arrowFeet.letters
    return v == "8" and 2 or v == "n" and 3 or 1
end

local styles = {}
local function PaintStyles()
    for _, b in ipairs(styles) do b.txt:SetText(b.label()) end
end
local function StyleButton(key, y, label, change)
    local b = CreateFrame("Button", "ChillQuestTune_" .. key, tune)
    b:SetSize(174, 20)
    b:SetPoint("TOPLEFT", 8, y)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(0.16, 0.22, 0.3, 0.95)
    b.txt = b:CreateFontString(nil, "OVERLAY")
    b.txt:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    b.txt:SetPoint("CENTER")
    b.label = label
    b:SetScript("OnClick", function()
        safe("reglage fleche", function()
            change()
            ForgetDrawn()
            UpdateGround()
            PaintStyles()
        end)
    end)
    styles[#styles + 1] = b
end
local function Next(kind)
    local _, i = Choice(kind)
    DB.arrowFeet[kind] = CHOICES[kind][i % #CHOICES[kind] + 1][1]
end
local function Label(fr, en, kind)
    return function()
        local c = Choice(kind)
        return T(fr, en) .. " : " .. T(c[2], c[3])
    end
end
StyleButton("color", -130, Label("Couleur", "Color", "color"), function() Next("color") end)
StyleButton("shape", -154, Label("Forme", "Shape", "shape"), function() Next("shape") end)
StyleButton("letters", -178, function()
    local c = LETTERS[LettersNow()]
    return T("Lettres", "Letters") .. " : " .. T(c[2], c[3])
end, function()
    local c = LETTERS[LettersNow() % #LETTERS + 1]
    DB.hud.groundLetters = c[1] ~= "0"
    DB.arrowFeet.letters = c[1] ~= "0" and c[1] or nil
end)
StyleButton("lsize", -202, Label("Taille des lettres", "Letter size", "lsize"), function() Next("lsize") end)
StyleButton("ring", -226, function()
    return T("Cercle", "Circle") .. " : " .. ((DB and DB.arrowFeet.ring == false) and T("non", "no") or T("oui", "yes"))
end, function() DB.arrowFeet.ring = DB.arrowFeet.ring == false end)
StyleButton("dist", -250, Label("Distance", "Distance", "dist"), function() Next("dist") end)
StyleButton("arrow", -274, Label("Flèche", "Arrow", "arrow"), function() Next("arrow") end)
StyleButton("asize", -298, Label("Taille de la flèche", "Arrow size", "asize"), function() Next("asize") end)

TuneButton("Par défaut", "Default", 8, -322, 0.27, 0.27, 0.3, function()
    local af = DB.arrowFeet
    af.color, af.shape, af.letters, af.lsize, af.ring, af.dist, af.arrow, af.asize = nil, nil, nil, nil, nil, nil, nil, nil
    DB.hud.groundLetters = true
    TuneGround(0, 0, true)
    PaintStyles()
end)
TuneButton("OK", "OK", 98, -322, 0.18, 0.49, 0.29, function() tune:Hide() end)
RefreshTune()

local function OpenTune()
    DB.arrowFeet.tuned = true
    groundTuning = true
    ForgetDrawn()
    RefreshTune()
    PaintStyles()
    tune:Show()
    UpdateGround()
end

-- mots de /chill fleche (sans accents, en minuscules), en français et en anglais
local ARG_TUNE = { regler = true, reglage = true, reglages = true, tune = true, settings = true, setup = true }
local ARG_FIXED = { fixe = true, boussole = true, fixed = true, compass = true }
local ARG_GROUND = { sol = true, ground = true, feet = true }
local ARG_MOVE = { haut = { 1, 0 }, up = { 1, 0 }, bas = { -1, 0 }, down = { -1, 0 },
                   plus = { 0, 1 }, bigger = { 0, 1 }, larger = { 0, 1 }, moins = { 0, -1 }, smaller = { 0, -1 } }

-- tout ce que font /chill fleche et les boutons des options
local function GroundCommand(arg)
    if not (CQ.TomTom and CQ.TomTom.GetDirectionToWaypoint and CQ.TomTom.RegisterCallback) then
        Print(T("La flèche au sol a besoin de TomTom (version récente).", "The ground arrow needs TomTom (recent version)."))
        return
    end
    local af = DB.arrowFeet
    local move = ARG_MOVE[arg]
    if move then
        TuneGround(move[1], move[2])
        return
    end
    if ARG_TUNE[arg] then
        if not af.on then af.on = true ApplyCore() end
        OpenTune()
        return
    end
    if ARG_FIXED[arg] or ARG_GROUND[arg] then          -- change de mode (et allume la flèche)
        SetGroundMode(ARG_GROUND[arg] and "sol" or "fixe")
        if af.mode == "fixe" then
            Print(T("Boussole fixe : la même flèche, en bas de l'écran, quel que soit l'angle de la caméra.",
                    "Fixed compass: the same arrow, at the bottom of the screen, whatever the camera angle.")
                .. "  " .. CQ.Link("Régler", "Adjust", "arrowtune", function() GroundCommand("regler") end)
                .. " " .. CQ.Link("Au sol", "On the ground", "arrowground", function() GroundCommand("sol") end))
        else
            Print(T("Flèche au sol sous ton personnage.", "Ground arrow under your character.")
                .. "  " .. CQ.Link("Boussole en bas de l'écran", "Compass at the bottom of the screen", "arrowfixed",
                    function() GroundCommand("fixe") end))
        end
        if not af.tuned then OpenTune() end              -- première fois : on ouvre le réglage
        return
    end
    af.on = not af.on
    ApplyCore()
    if af.on then
        local what = af.mode == "fixe" and T("Boussole fixe en bas de l'écran", "Fixed compass at the bottom of the screen")
            or T("Flèche au sol sous ton personnage", "Ground arrow under your character")
        Print(what .. T(" (la flèche habituelle de TomTom est masquée).", " (TomTom's usual arrow is hidden).")
            .. "  " .. CQ.Link("Régler", "Adjust", "arrowtune", function() GroundCommand("regler") end))
        if not af.tuned then OpenTune() end              -- première fois : on ouvre le réglage
    else
        tune:Hide()
        Print(T("Flèche coupée : la flèche de TomTom est revenue à sa place.", "Arrow off: TomTom's arrow is back in its place."))
    end
end

-- au chargement : applique le réglage ; flèche active mais jamais réglée (ancien réglage converti) ->
-- on propose le panneau de réglage, une seule fois
local function ApplyGroundArrow()
    ApplyCore()
    if DB and DB.arrowFeet.on and not DB.arrowFeet.tuned and CQ.TomTom and CQ.TomTom.RegisterCallback then OpenTune() end
end

On("PLAYER_LOGIN", function()
    C_Timer.After(1, function() safe("fleche", ApplyGroundArrow) end)
end)

CQ.OnLanguage(function()
    RefreshTune()
    if DB then PaintStyles() end
    distText = nil                     -- « Arrivé ! » / « Réglage » : réécrits à la prochaine image
end)
CQ.GroundCommand = GroundCommand

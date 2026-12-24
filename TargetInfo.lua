-- ChillQuest - plus d'informations dans et autour du cadre de la cible (demandé le 22/12 : « dans et
-- autour du cadre ennemi il devrait y avoir beaucoup plus d'informations », puis « tout ») :
--   * au-dessus : sa barre d'incantation (rouge = tu peux l'interrompre, grise = non) ;
--   * ce qu'elle t'apporte pour tes quêtes (« Quête : Loup tué 3/8 ») ;
--   * une ligne : ce qu'elle est (bête, humanoïde... ; un joueur : classe en couleur, guilde, JcJ),
--     « déjà prise » si un autre l'a touchée, « dangereuse » si elle a 3 niveaux de plus que toi ;
--     à droite, la distance (« Au contact », « Distance de sort »...) et ta menace en groupe ;
--   * sur le portrait : sa marque (crâne, croix...) ;
--   * à droite du cadre : tes points de combo (voleur, druide).
-- Tout est protégé : sur Forever, certaines valeurs sont « secrètes » ; ce qui ne se lit pas ne s'affiche pas.
local ADDON, CQ = ...
local T, safe = CQ.T, CQ.safe
local Plain = CQ.Plain
local DB
CQ.UseDB(function(db) DB = db end)

local target = ChillQuestTargetFrame
if not target then return end

local function Try(f, ...)
    if type(f) ~= "function" then return nil end
    local r = { pcall(f, ...) }
    if not r[1] then return nil end
    for i = 2, #r do if not Plain(r[i]) then r[i] = nil end end
    return unpack(r, 2, table.maxn(r))
end
local function Hex(r, g, b) return string.format("|cff%02x%02x%02x", r * 255, g * 255, b * 255) end

-- un cadre à part (pas un enfant du portrait, qui est un cadre sécurisé) : il suit le portrait
local box = CreateFrame("Frame", "ChillQuestTargetInfo", UIParent)
box:SetAllPoints(target)
box:SetFrameStrata("LOW")
box:SetFrameLevel(target:GetFrameLevel() + 8)

local function Text(size)
    local fs = box:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    return fs
end
box.kind = Text(11)                       -- « Bête · Déjà prise »
box.kind:SetPoint("BOTTOMLEFT", target, "TOPLEFT", 2, 3)
box.kind:SetJustifyH("LEFT")
box.where = Text(11)                      -- « Proche · Menace 85 % »
box.where:SetPoint("BOTTOMRIGHT", target, "TOPRIGHT", -2, 3)
box.where:SetJustifyH("RIGHT")
box.quest = Text(11)                      -- « Quête : Loup tué 3/8 »
box.quest:SetPoint("BOTTOMLEFT", box.kind, "TOPLEFT", 0, 3)
box.quest:SetTextColor(1, 0.82, 0)

-- la barre d'incantation
local cast = CreateFrame("StatusBar", "ChillQuestTargetCast", box)
cast:SetHeight(22)                        -- demandé le 22/12 : plus grande, bien en vue
cast:SetPoint("BOTTOMLEFT", target, "TOPLEFT", 26, 36)
cast:SetPoint("BOTTOMRIGHT", target, "TOPRIGHT", 0, 36)
cast:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
cast.bg = cast:CreateTexture(nil, "BACKGROUND")
cast.bg:SetAllPoints()
cast.bg:SetColorTexture(0, 0, 0, 0.6)
cast.icon = cast:CreateTexture(nil, "ARTWORK")
cast.icon:SetSize(22, 22)
cast.icon:SetPoint("RIGHT", cast, "LEFT", -2, 0)
cast.text = cast:CreateFontString(nil, "OVERLAY")
cast.text:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
cast.text:SetPoint("LEFT", 4, 0)
cast.time = cast:CreateFontString(nil, "OVERLAY")
cast.time:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
cast.time:SetPoint("RIGHT", -4, 0)
cast:Hide()
if CQ.StyleBar then                          -- allure commune (24/12)
    CQ.StyleBar(cast)
    cast.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if CQ.Edge then local ib = CreateFrame("Frame", nil, cast) ib:SetAllPoints(cast.icon) CQ.Edge(ib, 0.55, 0.5, 0.42, 0.95, 10, 3) end
end
box.cast = cast

-- bord rouge qui clignote : elle lance un sort que tu peux interrompre (demandé le 22/12)
box.flash = {}
for i, pt in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
    local e = box:CreateTexture(nil, "OVERLAY")
    e:SetColorTexture(1, 0.1, 0.05, 1)
    e:SetPoint(pt[1], target, pt[1]) e:SetPoint(pt[2], target, pt[2])
    if i <= 2 then e:SetHeight(3) else e:SetWidth(3) end
    e:Hide()
    box.flash[i] = e
end
local function Flash(alpha)
    for _, e in ipairs(box.flash) do
        if alpha then e:SetAlpha(alpha) e:Show() else e:Hide() end
    end
end

-- fond du cadre teinté selon le danger (demandé le 22/12) : vert facile, orange à ton niveau, rouge dangereuse
local function Danger()
    if not Try(UnitCanAttack, "player", "target") then return nil end
    local lvl, me = Try(UnitLevel, "target"), Try(UnitLevel, "player")
    if type(lvl) ~= "number" or type(me) ~= "number" then return nil end
    if lvl < 0 or lvl - me >= 3 then return 0.45, 0.04, 0.04 end
    if lvl - me >= -2 then return 0.4, 0.22, 0.02 end
    return 0.05, 0.3, 0.07
end
local function Tint()
    local r, g, b = Danger()
    if r then target.bg:SetColorTexture(r, g, b, 0.7) else target.bg:SetColorTexture(0, 0, 0, 0.55) end
end
box.Danger = Danger

-- la marque, sur le portrait
box.mark = box:CreateTexture(nil, "OVERLAY")
box.mark:SetSize(22, 22)
box.mark:SetPoint("CENTER", target, "TOPLEFT", 8, -6)
box.mark:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
box.mark:Hide()

-- les points de combo, en colonne à droite du cadre
box.pips = {}
for i = 1, 5 do
    local p = box:CreateTexture(nil, "OVERLAY")
    p:SetSize(9, 9)
    p:SetPoint("TOPLEFT", target, "TOPRIGHT", 3, -3 - (i - 1) * 11)
    p:SetTexture("Interface\\COMMON\\Indicator-Gray")
    p:Hide()
    box.pips[i] = p
end

------------------------------------------------------------------ debuffs à refaire
-- Tes idées du 22/12 (« voir pour des notifications de debuff », « un signal quand il y a un debuff à faire ») :
-- en combat, ChillQuest retient les debuffs que TU as posés sur cette cible (Corruption, Fracasser armure...).
-- Quand l'un d'eux disparaît, ou qu'il lui reste moins de 3 s (si le jeu donne la durée), son icône clignote
-- à gauche du cadre, sous « À refaire », avec un petit son la première fois. Tout s'oublie en fin de combat.
local REFRESH = 3
local known = {}                       -- [cible] = { [nom] = icône } : tes debuffs vus sur elle pendant ce combat
local warned = {}                      -- [cible .. nom] = true : son déjà joué
box.redo = {}
for i = 1, 4 do
    local b = box:CreateTexture(nil, "OVERLAY")
    b:SetSize(28, 28)
    b:SetPoint("TOPRIGHT", target, "TOPLEFT", -4 - (i - 1) * 31, -14)
    b:Hide()
    box.redo[i] = b
end
box.redoLabel = Text(11)
box.redoLabel:SetPoint("BOTTOMRIGHT", box.redo[1], "TOPRIGHT", 0, 2)
box.redoLabel:SetTextColor(1, 0.3, 0.2)

local function TargetKey()
    local g = Try(UnitGUID, "target")
    return type(g) == "string" and g or "target"
end

local function MissingDebuffs()
    if not (DB.frames.debuffs ~= false and CQ.GetUnitAura) then return {} end
    if not (Try(UnitAffectingCombat, "player") and Try(UnitCanAttack, "player", "target")) then return {} end
    if Try(UnitIsDeadOrGhost, "target") then return {} end
    local key = TargetKey()
    known[key] = known[key] or {}
    local now, cur, out = GetTime(), {}, {}
    for i = 1, 40 do
        local d = CQ.GetUnitAura("target", i, "HARMFUL|PLAYER")
        if not d then break end
        local name = Plain(d.name) and d.name
        if type(name) == "string" then
            local left
            if Plain(d.expirationTime) and Plain(d.duration) and type(d.expirationTime) == "number"
               and type(d.duration) == "number" and d.duration > 0 and d.expirationTime > 0 then
                left = d.expirationTime - now
            end
            cur[name] = left or true
            known[key][name] = Plain(d.icon) and d.icon or known[key][name] or "Interface\\Icons\\INV_Misc_QuestionMark"
        end
    end
    for name, icon in pairs(known[key]) do
        local c = cur[name]
        if c == nil or (type(c) == "number" and c < REFRESH) then
            out[#out + 1] = { name = name, icon = icon }
            if not warned[key .. name] then
                warned[key .. name] = true
                if DB and DB.sound ~= false and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING) end
            end
        else
            warned[key .. name] = nil
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end
box.MissingDebuffs = MissingDebuffs
CQ.On("PLAYER_REGEN_ENABLED", function() known, warned = {}, {} end)

local function ShowRedo(list)
    for i, b in ipairs(box.redo) do
        local e = list[i]
        if e then b:SetTexture(e.icon) b:Show() else b:Hide() end
    end
    box.redoLabel:SetText(#list > 0 and T("À refaire", "Reapply") or "")
    box.redoCount = #list
end

------------------------------------------------------------------ buffs à lui retirer
-- Demandé le 23/12 : les buffs de la cible ennemie que TA classe peut lui retirer (Dissipation de la magie,
-- Purge, Dévorer la magie du chasseur corrompu, Tir tranquillisant sur un enrager) : à droite du cadre, ils
-- clignotent sous « À lui retirer ! », avec un son la première fois.
local STRIP = { PRIEST = { Magic = true }, SHAMAN = { Magic = true }, WARLOCK = { Magic = true },
                HUNTER = { Enrage = true, [""] = true } }
local stripHeard = {}
box.strip = {}
for i = 1, 4 do
    local b = box:CreateTexture(nil, "OVERLAY")
    b:SetSize(26, 26)
    b:SetPoint("TOPLEFT", target, "TOPRIGHT", 16 + (i - 1) * 29, -14)
    b:Hide()
    box.strip[i] = b
end
box.stripLabel = Text(11)
box.stripLabel:SetPoint("BOTTOMLEFT", box.strip[1], "TOPLEFT", 0, 2)
box.stripLabel:SetTextColor(0.4, 0.8, 1)

local function Strippable()
    local out = {}
    if not (DB.frames.strip ~= false and CQ.GetUnitAura) then return out end
    if not Try(UnitCanAttack, "player", "target") then return out end
    local _, class = Try(UnitClass, "player")
    local can = STRIP[class or ""]
    if not can then return out end
    for i = 1, 40 do
        local d = CQ.GetUnitAura("target", i, "HELPFUL")
        if not d then break end
        local kind = Plain(d.dispelName) and d.dispelName
        if kind ~= nil and can[kind] and #out < 4 then
            out[#out + 1] = { name = Plain(d.name) and d.name or "?", icon = Plain(d.icon) and d.icon }
        end
    end
    return out
end
box.Strippable = Strippable

local function ShowStrip(list)
    local key, seen = TargetKey(), {}
    for i, b in ipairs(box.strip) do
        local e = list[i]
        if e then
            b:SetTexture(e.icon or "Interface\\Icons\\INV_Misc_QuestionMark") b:Show()
            seen[key .. e.name] = true
            if not stripHeard[key .. e.name] then
                stripHeard[key .. e.name] = true
                if DB and DB.sound ~= false and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING) end
            end
        else
            b:Hide()
        end
    end
    for k in pairs(stripHeard) do if not seen[k] then stripHeard[k] = nil end end
    box.stripLabel:SetText(#list > 0 and T("À lui retirer !", "Strip it!") or "")
    box.stripCount = #list
end

------------------------------------------------------------------ ce qu'on lit
local function CastInfo()
    local name, _, icon, startMS, endMS, _, _, noInterrupt = Try(UnitCastingInfo, "target")
    local channel = false
    if not name then
        name, _, icon, startMS, endMS, _, noInterrupt = Try(UnitChannelInfo, "target")
        channel = name ~= nil
    end
    if not (name and type(startMS) == "number" and type(endMS) == "number" and endMS > startMS) then return nil end
    return { name = name, icon = icon, s = startMS / 1000, e = endMS / 1000, channel = channel, free = noInterrupt ~= true }
end

local function KindLine()
    local parts = {}
    local isPlayer = Try(UnitIsPlayer, "target")
    if isPlayer then
        local classLoc, class = Try(UnitClass, "target")
        local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if classLoc then parts[#parts + 1] = (c and c.r and Hex(c.r, c.g, c.b) or "") .. classLoc .. "|r" end
        local guild = Try(GetGuildInfo, "target")
        if type(guild) == "string" and guild ~= "" then parts[#parts + 1] = "|cff40ff40<" .. guild .. ">|r" end
        if Try(UnitIsPVP, "target") then parts[#parts + 1] = "|cffff6060" .. T("JcJ", "PvP") .. "|r" end
    else
        local kind = Try(UnitCreatureType, "target")
        if type(kind) == "string" and kind ~= "" then parts[#parts + 1] = "|cffcccccc" .. kind .. "|r" end
        if Try(UnitIsTapDenied, "target") then parts[#parts + 1] = "|cff999999" .. T("déjà prise", "already tapped") .. "|r" end
    end
    local lvl, me = Try(UnitLevel, "target"), Try(UnitLevel, "player")
    if type(lvl) == "number" and type(me) == "number" and Try(UnitCanAttack, "player", "target") then
        if lvl < 0 or lvl - me >= 3 then parts[#parts + 1] = "|cffff3030" .. T("dangereuse", "dangerous") .. "|r" end
    end
    return table.concat(parts, " · ")
end

local function WhereLine()
    local parts = {}
    if Try(UnitCanAttack, "player", "target") and CQ.UnitRangeWord then
        local word, r, g, b = CQ.UnitRangeWord("target")
        if word then parts[#parts + 1] = Hex(r, g, b) .. word .. "|r" end
    end
    local inGroup = IsInGroup and IsInGroup()
    if inGroup and UnitDetailedThreatSituation then
        local tanking, status, pct = Try(UnitDetailedThreatSituation, "player", "target")
        if type(pct) == "number" and pct > 0 then
            local col = ({ [0] = "|cffffffff", [1] = "|cffffff40", [2] = "|cffff9020", [3] = "|cffff3030" })[status or 0] or "|cffffffff"
            local txt = string.format(T("Menace %d %%", "Threat %d %%"), math.floor(pct + 0.5))
            if tanking then txt = txt .. T(" (toi)", " (you)")
            elseif pct >= 90 then txt = txt .. " |cffff3030" .. T("Attention, aggro !", "Careful, aggro!") .. "|r" end
            parts[#parts + 1] = col .. txt .. "|r"
        end
    end
    return table.concat(parts, " · ")
end

local function ComboFor()
    local _, class = Try(UnitClass, "player")
    return class == "ROGUE" or class == "DRUID"
end

------------------------------------------------------------------ mise à jour
local function On() return DB ~= nil and DB.frames.on and DB.frames.info ~= false end
local function Clear()
    box.kind:SetText("") box.where:SetText("") box.quest:SetText("")
    cast:Hide() box.mark:Hide() Flash(nil) ShowRedo({}) box.strip[1]:Hide() box.strip[2]:Hide() box.strip[3]:Hide() box.strip[4]:Hide() box.stripLabel:SetText("") box.stripCount = 0
    target.bg:SetColorTexture(0, 0, 0, 0.55)
    for _, p in ipairs(box.pips) do p:Hide() end
end

local current                               -- l'incantation en cours (nil : aucune)
local Tick
local function UpdateSlow()
    -- sans cible (ou éteint), rien ne tourne : pas de travail à vide
    if not (On() and target:IsShown() and UnitExists("target")) then Clear() current = nil box:SetScript("OnUpdate", nil) return end
    box:SetScript("OnUpdate", Tick)
    Tint()
    ShowRedo(MissingDebuffs())
    ShowStrip(Strippable())
    box.kind:SetText(KindLine())
    box.where:SetText(WhereLine())
    local q = CQ.UnitQuestLabel and CQ.UnitQuestLabel("target")
    box.quest:SetText(q and (T("Quête : ", "Quest: ") .. q) or "")
    local idx = Try(GetRaidTargetIndex, "target")
    if type(idx) == "number" and idx > 0 and SetRaidTargetIconTexture then
        SetRaidTargetIconTexture(box.mark, idx)
        box.mark:Show()
    else
        box.mark:Hide()
    end
    local n = ComboFor() and CQ.ComboPoints and CQ.ComboPoints() or 0
    for i, p in ipairs(box.pips) do
        p:SetShown(n > 0)
        p:SetTexture(i <= n and "Interface\\COMMON\\Indicator-Yellow" or "Interface\\COMMON\\Indicator-Gray")
    end
    current = CastInfo()
    if current then
        cast:SetMinMaxValues(current.s, current.e)
        cast.icon:SetTexture(current.icon)
        cast.text:SetText(current.name)
        if current.free then cast:SetStatusBarColor(0.9, 0.2, 0.1) else cast:SetStatusBarColor(0.5, 0.5, 0.5) end
        cast:Show()
        if not current.free then Flash(nil) end
    else
        cast:Hide() Flash(nil)
    end
end
CQ.TargetInfoUpdate = function() safe("cible", UpdateSlow) end

local acc = 0
Tick = function(_, dt)
    acc = acc + (dt or 0)
    if current then                                       -- la barre avance à chaque image
        local now = GetTime()
        if now >= current.e then current = nil cast:Hide() Flash(nil)
        else
            if current.free then Flash(0.35 + 0.65 * math.abs(math.sin(now * 6))) end
            cast:SetValue(current.channel and (current.e - (now - current.s)) or now)
            cast.time:SetFormattedText("%.1f", current.e - now)
        end
    end
    if (box.redoCount or 0) > 0 then                    -- les debuffs à refaire clignotent
        local a = 0.35 + 0.65 * math.abs(math.sin(GetTime() * 5))
        for _, b in ipairs(box.redo) do b:SetAlpha(a) end
    end
    if (box.stripCount or 0) > 0 then
        local a = 0.35 + 0.65 * math.abs(math.sin(GetTime() * 5))
        for _, b in ipairs(box.strip) do b:SetAlpha(a) end
    end
    if acc >= 0.25 then acc = 0 safe("cible", UpdateSlow) end
end
for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_STOP",
                     "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_CHANNEL_STOP", "RAID_TARGET_UPDATE" }) do
    CQ.On(e, function(unit)
        if e ~= "PLAYER_TARGET_CHANGED" and e ~= "RAID_TARGET_UPDATE" and unit ~= "target" then return end
        safe("cible", UpdateSlow)
    end)
end

------------------------------------------------------------------ les debuffs des ennemis sur toi
-- Demandé le 23/12 (« et les debuffs ennemis ? ») : au-dessus de ton portrait, les debuffs que les ennemis
-- t'ont mis (bord à la couleur du type : magie bleu, malédiction violet, maladie marron, poison vert).
-- Ceux que TA classe peut enlever clignotent, sous « Tu peux l'enlever ! », avec un son la première fois.
local me = ChillQuestPlayerFrame
local CURE = {                          -- ce que chaque classe peut enlever (Classic)
    MAGE = { Curse = true }, DRUID = { Curse = true, Poison = true }, PALADIN = { Magic = true, Poison = true, Disease = true },
    PRIEST = { Magic = true, Disease = true }, SHAMAN = { Poison = true, Disease = true },
}
local TYPE_COLOR = { Magic = { 0.2, 0.6, 1 }, Curse = { 0.6, 0, 1 }, Disease = { 0.6, 0.4, 0 }, Poison = { 0, 0.6, 0 } }
local mine = CreateFrame("Frame", "ChillQuestMyDebuffs", UIParent)
mine:SetSize(6 * 32, 30)
if me then mine:SetPoint("BOTTOMLEFT", me, "TOPLEFT", 0, 22) end
mine:SetFrameStrata("LOW")
mine.icons = {}
for i = 1, 6 do
    local b = CreateFrame("Frame", nil, mine)
    b:SetSize(28, 28)
    b:SetPoint("LEFT", (i - 1) * 32, 0)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetPoint("TOPLEFT", -2, 2) b.border:SetPoint("BOTTOMRIGHT", 2, -2)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b:Hide()
    mine.icons[i] = b
end
mine.label = mine:CreateFontString(nil, "OVERLAY")
mine.label:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
mine.label:SetPoint("BOTTOMLEFT", mine, "TOPLEFT", 0, 2)
mine.label:SetTextColor(0.4, 1, 0.4)
local heard = {}                       -- [nom] = true : son déjà joué pour ce debuff

local function MyDebuffs()
    local list = {}
    if not (DB and DB.frames.on and DB.frames.myDebuffs ~= false and CQ.GetUnitAura) then return list end
    local _, class = Try(UnitClass, "player")
    local cure = CURE[class or ""] or {}
    for i = 1, 40 do
        local d = CQ.GetUnitAura("player", i, "HARMFUL")
        if not d then break end
        local name, kind = Plain(d.name) and d.name, Plain(d.dispelName) and d.dispelName
        if #list < 6 then
            list[#list + 1] = { name = name, icon = Plain(d.icon) and d.icon, kind = kind, cure = kind ~= nil and cure[kind] == true }
        end
    end
    table.sort(list, function(a, b) return (a.cure and 1 or 0) > (b.cure and 1 or 0) end)
    return list
end
mine.Scan = MyDebuffs

local function Pulse()
    local a = 0.35 + 0.65 * math.abs(math.sin(GetTime() * 5))
    for _, b in ipairs(mine.icons) do if b.cure then b:SetAlpha(a) end end
end
local function UpdateMine()
    local list = MyDebuffs()
    local any, seen = false, {}
    for i, b in ipairs(mine.icons) do
        local e = list[i]
        if e then
            b.icon:SetTexture(e.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            local c = TYPE_COLOR[e.kind or ""] or { 0.8, 0, 0 }
            b.border:SetColorTexture(c[1], c[2], c[3], 1)
            b.cure = e.cure
            b:SetAlpha(1)
            b:Show()
            if e.cure then
                any = true
                if e.name then
                    seen[e.name] = true
                    if not heard[e.name] then
                        heard[e.name] = true
                        if DB and DB.sound ~= false and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING) end
                    end
                end
            end
        else
            b.cure = nil
            b:Hide()
        end
    end
    for n in pairs(heard) do if not seen[n] then heard[n] = nil end end
    mine.label:SetText(any and T("Tu peux l'enlever !", "You can remove it!") or "")
    mine:SetScript("OnUpdate", any and Pulse or nil)      -- ne tourne que s'il y a quelque chose à enlever
end
CQ.MyDebuffsUpdate = function() safe("debuffs sur toi", UpdateMine) end
CQ.On("UNIT_AURA", function(unit) if unit == "player" then safe("debuffs sur toi", UpdateMine) end end)
CQ.On("PLAYER_ENTERING_WORLD", function() safe("debuffs sur toi", UpdateMine) end)

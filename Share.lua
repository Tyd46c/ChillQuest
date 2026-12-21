-- ChillQuest - partager ses réglages (suggestion du 20/12) : un code à copier-coller, pour qu'un ami (ou ton
-- autre compte) retrouve exactement ta configuration.
--   * le code ne contient que les réglages qui diffèrent de ceux de départ : il reste court ;
--   * rien de personnel : ni positions à l'écran, ni inventaires, ni liste de courses, ni erreurs ;
--   * à l'import, seuls les réglages que ChillQuest connaît et du bon type sont pris (un code abîmé ou
--     trafiqué ne peut rien écrire d'autre) ; puis un /reload.
--   /chill partager  (exporter)   /chill importer  (coller un code)
local ADDON, CQ = ...
local T, SetL, Print, safe = CQ.T, CQ.SetL, CQ.Print, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local PREFIX = "CQ1!"
local SKIP = { shop = true, usedin = true, alts = true, bugs = true, pos = true, ah = true }

local function Esc(s) return (s:gsub("[%%;=!]", function(c) return string.format("%%%02X", c:byte()) end)) end
local function Unesc(s) return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end

local function Encode(v)
    if v == true then return "t" elseif v == false then return "f"
    elseif type(v) == "number" then return "n" .. tostring(v)
    elseif type(v) == "string" then return "s" .. Esc(v) end
end

-- les réglages changés : « clock.gph=f;plates.classIcon=f »
local function Export()
    local parts = {}
    local function walk(def, cur, path)
        for k, dv in pairs(def) do
            if type(k) == "string" and not (path == "" and SKIP[k]) then
                local cv = nil
                if type(cur) == "table" then cv = cur[k] end
                local p = path == "" and k or (path .. "." .. k)
                if type(dv) == "table" then
                    walk(dv, cv, p)
                elseif cv ~= nil and cv ~= dv and type(cv) == type(dv) and Encode(cv) then
                    parts[#parts + 1] = p .. "=" .. Encode(cv)
                end
            end
        end
    end
    walk(CQ.defaults, DB, "")
    table.sort(parts)
    return PREFIX .. table.concat(parts, ";"), #parts
end
CQ.ExportSettings = Export

-- applique un code ; rend le nombre de réglages pris, ou nil + la raison
local function Import(code)
    code = (code or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if code:sub(1, #PREFIX) ~= PREFIX then return nil, T("ce n'est pas un code ChillQuest", "this isn't a ChillQuest code") end
    local n = 0
    for item in code:sub(#PREFIX + 1):gmatch("[^;]+") do
        local path, raw = item:match("^([%w_%.]+)=(.+)$")
        if path then
            local def, cur, ok = CQ.defaults, DB, true
            local keys = {}
            for k in path:gmatch("[^%.]+") do keys[#keys + 1] = k end
            if SKIP[keys[1]] then ok = false end
            for i = 1, #keys - 1 do
                if not ok then break end
                def = type(def) == "table" and def[keys[i]] or nil
                if type(def) ~= "table" then ok = false break end
                if type(cur[keys[i]]) ~= "table" then cur[keys[i]] = {} end
                cur = cur[keys[i]]
            end
            local last = keys[#keys]
            local dv = nil
            if ok and type(def) == "table" then dv = def[last] end
            if ok and dv ~= nil and type(dv) ~= "table" then
                local tag, body = raw:sub(1, 1), raw:sub(2)
                local v
                if tag == "t" then v = true elseif tag == "f" then v = false
                elseif tag == "n" then v = tonumber(body)
                elseif tag == "s" then v = Unesc(body) end
                if v ~= nil and type(v) == type(dv) then
                    cur[last] = v
                    n = n + 1
                end
            end
        end
    end
    return n
end
CQ.ImportSettings = Import

local function AskReload()
    StaticPopupDialogs.CHILLQUEST_RELOAD = StaticPopupDialogs.CHILLQUEST_RELOAD or {
        button1 = YES or "Oui", button2 = NO or "Non", OnAccept = function() ReloadUI() end,
        timeout = 0, whileDead = true, hideOnEscape = true,
    }
    StaticPopupDialogs.CHILLQUEST_RELOAD.text = T("ChillQuest : recharger l'interface maintenant pour appliquer ce choix ?",
        "ChillQuest: reload the interface now to apply this choice?")
    if StaticPopup_Show then StaticPopup_Show("CHILLQUEST_RELOAD") end
end

local function ShowExport()
    local code, n = Export()
    if n == 0 then
        Print(T("Tes réglages sont ceux de départ : rien à partager.", "Your settings are the default ones: nothing to share."))
        return
    end
    CQ.ShowText(code, "Ctrl+C pour copier tes réglages, à coller avec /chill importer (Échap = fermer)",
        "Ctrl+C to copy your settings, to paste with /chill import (Esc = close)")
end
CQ.ShowExportSettings = function() safe("partage", ShowExport) end

------------------------------------------------------------------ fenêtre pour coller un code
local box
local function ShowImport()
    if not box then
        box = CreateFrame("Frame", "ChillQuestImportSettings", UIParent)
        box:SetSize(460, 130)
        box:SetPoint("CENTER", 0, 120)
        box:SetFrameStrata("DIALOG")
        box:EnableMouse(true)
        box.bg = box:CreateTexture(nil, "BACKGROUND")
        box.bg:SetAllPoints()
        box.bg:SetColorTexture(0.05, 0.05, 0.07, 0.95)
        CQ.Skin(box, false, true)
        local title = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 14, -12)
        SetL(title, "Importer des réglages : colle le code ici (Ctrl+V)", "Import settings: paste the code here (Ctrl+V)")
        local bg = box:CreateTexture(nil, "ARTWORK")
        bg:SetPoint("TOPLEFT", 12, -36)
        bg:SetPoint("TOPRIGHT", -12, -36)
        bg:SetHeight(24)
        bg:SetColorTexture(0.15, 0.15, 0.18, 1)
        box.edit = CreateFrame("EditBox", nil, box)
        box.edit:SetAutoFocus(false)
        box.edit:SetFont(STANDARD_TEXT_FONT, 12, "")
        box.edit:SetPoint("TOPLEFT", bg, "TOPLEFT", 6, -3)
        box.edit:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", -6, 3)
        box.status = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        box.status:SetPoint("TOPLEFT", bg, "BOTTOMLEFT", 0, -6)
        box.status:SetTextColor(1, 0.33, 0.33)
        local function Go()
            local n, why = Import(box.edit:GetText())
            if not n then box.status:SetText(T("Import impossible : ", "Can't import: ") .. why) return end
            box.edit:SetText("")
            box:Hide()
            Print(string.format(T("%d réglage(s) importé(s).", "%d setting(s) imported."), n))
            AskReload()
        end
        box.ok = CQ.MakeButton(box, "Importer", "Import", 110, 0.18, 0.49, 0.29)
        box.ok:SetPoint("BOTTOMRIGHT", -12, 12)
        box.ok:SetScript("OnClick", Go)
        box.cancel = CQ.MakeButton(box, "Annuler", "Cancel", 90, 0.27, 0.27, 0.3)
        box.cancel:SetPoint("RIGHT", box.ok, "LEFT", -8, 0)
        box.cancel:SetScript("OnClick", function() box:Hide() end)
        box.edit:SetScript("OnEnterPressed", Go)
        box.edit:SetScript("OnEscapePressed", function() box:Hide() end)
        box.edit:SetScript("OnTextChanged", function() box.status:SetText("") end)
    end
    box.status:SetText("")
    box:Show()
    box.edit:SetFocus()
end
CQ.ShowImportSettings = function() safe("partage", ShowImport) end

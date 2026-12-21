-- ChillQuest - petits conforts (idées du 21/12, comme Leatrix Plus et AdvancedInterfaceOptions) :
--   * refuser les duels tout seul (un message dit qui t'a défié) ;
--   * caméra plus loin : la molette recule plus loin que ce que le jeu permet d'habitude.
-- Les deux sont éteints au départ. Éteindre la caméra remet le réglage d'avant.
local ADDON, CQ = ...
local T, safe, On, Print = CQ.T, CQ.safe, CQ.On, CQ.Print
local DB
CQ.UseDB(function(db) DB = db end)

local CAM, FAR = "cameraDistanceMaxZoomFactor", "2.6"

------------------------------------------------------------------ duels
On("DUEL_REQUESTED", function(who)
    if not (DB and DB.comfort and DB.comfort.noDuel) then return end
    if CancelDuel then pcall(CancelDuel) end
    if StaticPopup_Hide then pcall(StaticPopup_Hide, "DUEL_REQUESTED") end
    Print(string.format(T("Duel de %s refusé (options, page Interface).", "Duel from %s declined (options, Interface page)."),
        tostring(who or "?")))
end)

------------------------------------------------------------------ caméra
local function ApplyCamera()
    if not (DB and GetCVar and SetCVar) then return end
    local c = DB.comfort
    if c.farCamera then
        local cur = GetCVar(CAM)
        if cur ~= FAR then
            if not c.camOld then c.camOld = cur end
            pcall(SetCVar, CAM, FAR)
        end
    elseif c.camOld then
        pcall(SetCVar, CAM, c.camOld)
        c.camOld = nil
    end
end
CQ.ApplyCamera = function() safe("caméra", ApplyCamera) end
On("PLAYER_LOGIN", CQ.ApplyCamera)

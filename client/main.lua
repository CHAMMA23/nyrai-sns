local sharedConfig = require 'config.shared'
local clientConfig = require 'config.client'

local core = exports.core
local ui = exports.ui

local inSns = false
local menuKeybind

---@param modelName string
---@return { vehicleType: string, vehicleClass: integer }|false result
---@return string? error
local function getSpawnableVehicleInfo(modelName)
    if type(modelName) ~= 'string' then
        return false, 'Invalid vehicle model'
    end

    local normalizedModel = string.lower(modelName)

    if not IsModelInCdimage(normalizedModel) or not IsModelValid(normalizedModel) then
        return false, 'Invalid vehicle model'
    end

    if sharedConfig.blockedVehicleModels[normalizedModel] then
        return false, 'That vehicle is not allowed'
    end

    local modelHash = joaat(normalizedModel)

    if
        IsThisModelAHeli(modelHash)
        or IsThisModelAPlane(modelHash)
        or IsThisModelABoat(modelHash)
        or IsThisModelAJetski(modelHash)
        or IsThisModelATrain(modelHash)
    then
        return false, 'You can only spawn cars and bikes'
    end

    modelHash = lib.requestModel(normalizedModel)
    local entity = CreateVehicle(modelHash, 0.0, 0.0, -200.0, 0.0, false, false)

    FreezeEntityPosition(entity, true)
    SetEntityInvincible(entity, true)
    SetEntityVisible(entity, false, false)
    SetEntityCompletelyDisableCollision(entity, false, false)
    SetModelAsNoLongerNeeded(modelHash)

    local vehicleType = GetVehicleType(entity)
    local vehicleClass = GetVehicleClass(entity)
    local hasWeapons = DoesVehicleHaveWeapons(entity)
    local hasRocketBoost = GetHasRocketBoost(entity)
    local canJump = GetCanVehicleJump(entity)

    SetEntityAsMissionEntity(entity, false, true)
    DeleteEntity(entity)

    if type(vehicleType) ~= 'string' or vehicleType == '' then
        return false, 'Invalid vehicle model'
    end

    if not sharedConfig.allowedVehicleTypes[vehicleType] then
        return false, 'You can only spawn cars and bikes'
    end

    if sharedConfig.blockedVehicleClasses[vehicleClass] then
        return false, 'That vehicle type is not allowed'
    end

    if hasWeapons or hasRocketBoost or canJump then
        return false, 'That vehicle is not allowed'
    end

    return {
        vehicleType = vehicleType,
        vehicleClass = vehicleClass,
    }
end

lib.callback.register('sns:client:getSpawnableVehicleInfo', getSpawnableVehicleInfo)

---@param enabled boolean
local function setMenuKeybindEnabled(enabled)
    if not menuKeybind then
        return
    end

    menuKeybind:disable(not enabled)
end

local function closeSnsMenu()
    ui:setSnsMenuVisible(false)
end

---@param coords vector4
local function teleportToSns(coords)
    core:TeleportToCoords(coords, true)
end

---@return boolean success
local function enter()
    if inSns then
        ui:notify({ type = 'error', text = 'You are already in Shooting & Scenes' })
        return false
    end

    local success, err = lib.callback.await('sns:server:enter', false)
    if not success then
        ui:notify({ type = 'error', text = err or 'Failed to enter Shooting & Scenes' })
        return false
    end

    return true
end

exports('enter', enter)

---@return boolean
local function leave()
    if not inSns then
        return false
    end

    return lib.callback.await('sns:server:leave', false) == true
end

exports('leave', leave)

exports('isInSns', function()
    return inSns
end)

---@param coords vector4
RegisterNetEvent('sns:client:entered', function(coords)
    inSns = true
    TriggerEvent('ranked:setInBackground', true)
    setMenuKeybindEnabled(true)
    teleportToSns(coords or sharedConfig.spawnCoords)
    ui:setVitalsVisible(true)
    ui:setWatermarkMicVisible(true)
    exports.gamechat:toggleChatVisibility()
    exports.gamechat:setChatInputDisabled(false)
    ui:applySnsCombatSettings()
    SetAimCooldown(300)
    ui:notify({
        type = 'success',
        text = ('Entered Shooting & Scenes — press %s for the menu'):format(clientConfig.menuKey or 'F3'),
    })
end)

---@param returnToSpawn boolean
RegisterNetEvent('sns:client:left', function(returnToSpawn)
    inSns = false
    closeSnsMenu()
    setMenuKeybindEnabled(false)
    ui:clearSnsCombatSettings()
    SetAimCooldown(0)

    if returnToSpawn then
        FreezeEntityPosition(cache.ped, false)
        TriggerEvent('core:client:teleportToSpawn')
    end
end)

---@param netId integer
RegisterNetEvent('sns:client:enterVehicle', function(netId)
    if type(netId) ~= 'number' then
        return
    end

    CreateThread(function()
        local success = lib.waitFor(function()
            if NetworkDoesNetworkIdExist(netId) and NetworkDoesEntityExistWithNetworkId(netId) then
                return true
            end
        end, 'sns vehicle', 5000)

        if not success then
            return
        end

        local vehicle = NetworkGetEntityFromNetworkId(netId)
        if vehicle == 0 or not DoesEntityExist(vehicle) then
            return
        end

        SetVehicleOnGroundProperly(vehicle)
        SetVehicleDoorsLocked(vehicle, 1)
        SetVehicleEngineOn(vehicle, true, true, false)
        SetVehRadioStation(vehicle, 'OFF')
        SetVehicleNeedsToBeHotwired(vehicle, false)

        for _ = 1, 25 do
            if cache.vehicle == vehicle then
                break
            end

            SetPedIntoVehicle(cache.ped, vehicle, -1)
            Wait(50)
        end
    end)
end)

menuKeybind = lib.addKeybind({
    name = 'sns_menu',
    description = 'Shooting & Scenes Menu',
    defaultKey = clientConfig.menuKey or 'F3',
    onPressed = function()
        if not inSns then
            return
        end

        ui:setSnsMenuVisible(true)
    end,
})

setMenuKeybindEnabled(false)

RegisterNetEvent('sns:client:setSettings', function(settings)
    ui:setSnsMenuSettings(settings)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= cache.resource then
        return
    end

    if inSns then
        closeSnsMenu()
        inSns = false
        SetAimCooldown(0)
    end
end)

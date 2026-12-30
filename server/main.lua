-- NYRA-I Shooting & Scenes: a shared free-roam instance with allowed weapons and cars.
local core = exports.core
local Guard = require '@core.modules.guard'
local config = require 'config.shared'

local SNS_BUCKET = 4000
local ACTIVITY = 'sns'

local members = {}   -- [src] = true
local vehicles = {}  -- [src] = entity
local lastCar = {}   -- [src] = GetGameTimer()

local allowed = {}
for _, name in ipairs(config.allowedWeapons) do allowed[name:upper()] = true end

local function removeVehicle(src)
    local vehicle = vehicles[src]
    if vehicle and DoesEntityExist(vehicle) then DeleteEntity(vehicle) end
    vehicles[src] = nil
end

local function notify(src, kind, text)
    TriggerClientEvent('uis:notify', src, { type = kind, text = text })
end

local function enter(src)
    if members[src] then return false, 'You are already in Shooting & Scenes' end
    local player = core:GetPlayer(src)
    if not player then return false, 'Player not loaded' end
    local activity = Guard.activity(src)
    if activity == 'ranked' then
        pcall(function() exports.ranked:LeaveParty(src) end)
        activity = Guard.activity(src)
    end
    if activity then return false, 'Leave your current activity first (/leave)' end
    if Player(src).state.isDead then return false, 'You cannot do that while dead' end

    members[src] = true
    core:SetPlayerRoutingBucket(src, SNS_BUCKET)
    local state = Player(src).state
    state:set('activityOwner', ACTIVITY, true)
    state:set('inSafezone', false, true)
    state:set('pvpAllowed', true, true)
    core:RemoveAllWeapons(src)
    TriggerClientEvent('sns:client:entered', src, config.spawnCoords)
    return true
end

--- Leaves SNS. Used by the menu and by core's /leave (which handles the teleport itself).
local function leave(src, fromCore)
    if not members[src] then return false end
    members[src], lastCar[src] = nil, nil
    removeVehicle(src)
    if GetPlayerPing(src) <= 0 then return true end
    core:RemoveAllWeapons(src)
    TriggerClientEvent('core:onRemoveAllWeapons', src)
    if Player(src).state.activityOwner == ACTIVITY then
        local state = Player(src).state
        state:set('activityOwner', nil, true)
        state:set('inSafezone', true, true)
        state:set('pvpAllowed', false, true)
    end
    if not fromCore then core:SetPlayerRoutingBucket(src, 0) end
    TriggerClientEvent('sns:client:left', src, not fromCore)
    return true
end

lib.callback.register('sns:server:enter', function(source)
    if not Guard.rateLimit(source, 'snsEnter', 2, 5000) then return false, 'Please wait a moment' end
    return enter(source)
end)

lib.callback.register('sns:server:leave', function(source)
    return leave(source, false)
end)

exports('enter', enter)
exports('leave', function(src) return leave(src, true) end)
exports('IsInSns', function(src) return members[src] == true end)
exports('GetMembers', function()
    local list = {}
    for src in pairs(members) do list[#list + 1] = src end
    return list
end)

---------------------------------------------------------------------------
-- Weapons
---------------------------------------------------------------------------

local function weaponArg(arg)
    if type(arg) ~= 'string' then return nil end
    local name = arg:upper()
    if not name:find('^WEAPON_') then name = 'WEAPON_' .. name end
    return allowed[name] and name or nil
end

RegisterCommand('gun', function(source, args)
    if source == 0 or not members[source] then return end
    if not Guard.rateLimit(source, 'snsGun', 3, 3000) then return end
    local weapon = weaponArg(args[1])
    if not weapon then
        return notify(source, 'error', 'Unknown or disallowed weapon. Example: /gun deagle')
    end
    core:RemoveAllWeapons(source)
    core:GiveWeapon(source, weapon, 250)
    notify(source, 'success', ('Equipped %s'):format(weapon:gsub('^WEAPON_', '')))
end, false)

---------------------------------------------------------------------------
-- Vehicles
---------------------------------------------------------------------------

RegisterCommand('car', function(source, args)
    if source == 0 or not members[source] then return end
    local now = GetGameTimer()
    if lastCar[source] and now - lastCar[source] < (config.carCooldownMs or 5000) then
        return notify(source, 'error', 'Please wait before spawning another car')
    end
    local model = type(args[1]) == 'string' and args[1]:lower() or ''
    if not model:match('^[%w_]+$') or #model > 32 then return notify(source, 'error', 'Usage: /car <model>') end
    if config.blockedVehicleModels[model] then return notify(source, 'error', 'That vehicle is not allowed') end
    lastCar[source] = now

    -- The client validates the model against the game files (type, class, weapons).
    local info, err = lib.callback.await('sns:client:getSpawnableVehicleInfo', source, model)
    if not info then return notify(source, 'error', err or 'Invalid vehicle model') end
    if type(info) ~= 'table' or not config.allowedVehicleTypes[info.vehicleType] or config.blockedVehicleClasses[tonumber(info.vehicleClass) or -1] then
        return notify(source, 'error', 'That vehicle is not allowed')
    end
    if not members[source] then return end

    removeVehicle(source)
    local ped = GetPlayerPed(source)
    local coords, heading = GetEntityCoords(ped), GetEntityHeading(ped)
    local vehicle = CreateVehicleServerSetter(joaat(model), info.vehicleType, coords.x, coords.y, coords.z + 0.5, heading)
    local timeout = GetGameTimer() + 3000
    while not DoesEntityExist(vehicle) and GetGameTimer() < timeout do Wait(0) end
    if not DoesEntityExist(vehicle) then return notify(source, 'error', 'The vehicle could not be created') end
    SetEntityRoutingBucket(vehicle, SNS_BUCKET)
    vehicles[source] = vehicle
    TriggerClientEvent('sns:client:enterVehicle', source, NetworkGetNetworkIdFromEntity(vehicle))
end, false)

RegisterCommand('dv', function(source)
    if source == 0 or not members[source] then return end
    removeVehicle(source)
end, false)

---------------------------------------------------------------------------
-- Feed (posts)
---------------------------------------------------------------------------

lib.callback.register('sns:server:getPosts', function(source)
    if not Guard.rateLimit(source, 'snsPosts', 5, 5000) then return {} end
    return MySQL.query.await('SELECT id, author_name, avatar, content, likes, created_at FROM sns_posts ORDER BY id DESC LIMIT 50') or {}
end)

lib.callback.register('sns:server:createPost', function(source, content)
    if not Guard.rateLimit(source, 'snsCreatePost', 1, 30000) then return false end
    local player = core:GetPlayer(source)
    content = Guard.text(content, 1, 500)
    if not player or not content then return false end
    if GetResourceState('profanity') == 'started' then
        local ok, clean = pcall(function() return exports.profanity:IsClean(content) end)
        if ok and clean == false then return false end
    end
    local id = MySQL.insert.await('INSERT INTO sns_posts (identifier, author_name, avatar, content) VALUES (?, ?, ?, ?)', {
        player.identifier, player.username, core:GetAvatar(player) or '', content,
    })
    return id ~= nil
end)

local liked = {} -- [identifier] = { [postId] = true }, per session
lib.callback.register('sns:server:likePost', function(source, postId)
    if not Guard.rateLimit(source, 'snsLike', 10, 10000) then return false end
    local player = core:GetPlayer(source)
    postId = Guard.toInt(postId, 1, 2147483647)
    if not player or not postId then return false end
    liked[player.identifier] = liked[player.identifier] or {}
    if liked[player.identifier][postId] then return false end
    liked[player.identifier][postId] = true
    MySQL.update('UPDATE sns_posts SET likes = likes + 1 WHERE id = ?', { postId })
    return true
end)

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

AddEventHandler('playerDropped', function()
    local src = source
    removeVehicle(src)
    members[src], lastCar[src] = nil, nil
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for src in pairs(vehicles) do removeVehicle(src) end
    for src in pairs(members) do
        if GetPlayerPing(src) > 0 then
            core:SetPlayerRoutingBucket(src, 0)
            Player(src).state:set('activityOwner', nil, true)
            TriggerClientEvent('core:client:teleportToSpawn', src)
        end
    end
end)

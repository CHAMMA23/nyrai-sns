local ui, gamechat = exports.ui, exports.gamechat

local function restoreHud()
    ui:setVitalsVisible(true)
    ui:setWatermarkMicVisible(true)
    gamechat:toggleChatVisibility()
    gamechat:setChatInputDisabled(false)
    SetPlayerControl(cache.playerId, true, 0)
end

RegisterNetEvent('sns:client:entered', function()
    -- A shop test leaves the ranked party parked, with its camera and menus
    -- released. Ranked otherwise keeps the gameplay HUD/chat hidden.
    TriggerEvent('ranked:setInBackground', true)
    exports.shop:forceStopPreview(true)
    ui:closeRankedMenu()
    ui:closeMenu()
    ClearFocus()
    restoreHud()
end)

RegisterNetEvent('sns:client:left', restoreHud)
AddEventHandler('onResourceStop', function(resource)
    if resource == cache.resource and exports.sns:isInSns() then
        restoreHud()
    end
end)

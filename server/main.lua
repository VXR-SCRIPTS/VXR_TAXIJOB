RegisterNetEvent('simple_taxi:payFare', function(amount)
    local src = source
    if amount <= 0 or amount > 1000 then return end -- Basic security check

    -- ESX integration check
    if GetResourceState('es_extended') == 'started' then
        local ESX = exports['es_extended']:getSharedObject()
        local xPlayer = ESX.GetPlayerFromId(src)
        if xPlayer then
            xPlayer.addMoney(amount)
            TriggerClientEvent('ox_lib:notify', src, {
                title = 'Payment Received',
                description = ('You earned $%s for the fare!'):format(amount),
                type = 'success'
            })
        end
    -- QBCore integration check
    elseif GetResourceState('qb-core') == 'started' then
        local QBCore = exports['qb-core']:GetCoreObject()
        local Player = QBCore.Functions.GetPlayer(src)
        if Player then
            Player.Functions.AddMoney('cash', amount)
            TriggerClientEvent('ox_lib:notify', src, {
                title = 'Payment Received',
                description = ('You earned $%s for the fare!'):format(amount),
                type = 'success'
            })
        end
    else
        -- Standalone notification fallback
        TriggerClientEvent('ox_lib:notify', src, {
            title = 'Payment Received',
            description = ('Fare complete! Earned $%s'):format(amount),
            type = 'success'
        })
    end
end)
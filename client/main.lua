local TAXI_COORDS = vec4(108.949448, -621.903320, 44.208740, 70.866142) -- Dispatcher NPC Coords
local SPAWN_COORDS = vec4(72.105500, -620.254944, 44.208740, 164.409454) -- Vehicle Spawn Coords
local PED_MODEL = `a_m_y_stbla_02` -- Taxi dispatcher ped model
local VEHICLE_MODEL = `taxi` -- Default taxi vehicle model

local npcPed = nil
local taxiVehicle = nil
local onDuty = false
local currentCustomer = nil
local currentBlip = nil
local jobState = nil -- 'pickup' or 'dropoff'

-- Random pickup & dropoff locations
local jobLocations = {
    vec3(293.08, -581.85, 43.19),
    vec3(-211.56, -1324.63, 30.89),
    vec3(-1037.44, -2737.82, 20.16),
    vec3(1172.52, -325.26, 69.08),
    vec3(425.13, -979.56, 30.71),
    vec3(-708.18, -914.22, 19.21),
    vec3(-1222.12, -908.21, 12.33),
    vec3(1155.81, -1520.12, 34.84)
}

-- Spawn Dispatcher NPC Ped and setup ox_target
CreateThread(function()
    lib.requestModel(PED_MODEL, 5000)
    
    npcPed = CreatePed(4, PED_MODEL, TAXI_COORDS.x, TAXI_COORDS.y, TAXI_COORDS.z - 1.0, TAXI_COORDS.w, false, true)
    
    SetEntityAsMissionEntity(npcPed, true, true)
    SetBlockingOfNonTemporaryEvents(npcPed, true)
    FreezeEntityPosition(npcPed, true)
    SetEntityInvincible(npcPed, true)

    -- Register ox_target on NPC
    exports.ox_target:addLocalEntity(npcPed, {
        {
            name = 'taxi_dispatcher',
            icon = 'fa-solid fa-taxi',
            label = 'Talk to Taxi Dispatcher',
            distance = 2.5,
            onSelect = function()
                OpenTaxiMenu()
            end
        }
    })
end)

-- Main Context Menu (ox_lib)
function OpenTaxiMenu()
    local options = {}

    if not onDuty then
        table.insert(options, {
            title = 'Start Taxi Duty',
            description = 'Clock in and get assigned taxi customers',
            icon = 'fa-solid fa-briefcase',
            onSelect = function()
                StartTaxiDuty()
            end
        })
    else
        table.insert(options, {
            title = 'Stop Taxi Duty',
            description = 'Clock out and finish work',
            icon = 'fa-solid fa-circle-xmark',
            onSelect = function()
                StopTaxiDuty()
            end
        })
    end

    if not taxiVehicle or not DoesEntityExist(taxiVehicle) then
        table.insert(options, {
            title = 'Spawn Taxi Vehicle',
            description = 'Request a company taxi car',
            icon = 'fa-solid fa-car',
            onSelect = function()
                SpawnTaxiVehicle()
            end
        })
    else
        table.insert(options, {
            title = 'Return Taxi Vehicle',
            description = 'Return your taxi to the HQ',
            icon = 'fa-solid fa-warehouse',
            onSelect = function()
                ReturnTaxiVehicle()
            end
        })
    end

    lib.registerContext({
        id = 'taxi_dispatcher_menu',
        title = 'Downtown Cab Co.',
        options = options
    })

    lib.showContext('taxi_dispatcher_menu')
end

-- Vehicle Spawning
function SpawnTaxiVehicle()
    if taxiVehicle and DoesEntityExist(taxiVehicle) then
        lib.notify({ title = 'Taxi HQ', description = 'You already have an active taxi vehicle!', type = 'error' })
        return
    end

    if not lib.requestModel(VEHICLE_MODEL, 5000) then
        lib.notify({ title = 'Taxi HQ', description = 'Failed to load taxi vehicle model!', type = 'error' })
        return
    end

    taxiVehicle = CreateVehicle(VEHICLE_MODEL, SPAWN_COORDS.x, SPAWN_COORDS.y, SPAWN_COORDS.z, SPAWN_COORDS.w, true, false)
    
    if DoesEntityExist(taxiVehicle) then
        SetEntityAsMissionEntity(taxiVehicle, true, true)
        SetVehicleOnGroundProperly(taxiVehicle)
        
        local ped = PlayerPedId()
        TaskWarpPedIntoVehicle(ped, taxiVehicle, -1)
        SetVehicleNumberPlateText(taxiVehicle, "TAXI"..math.random(100, 999))

        lib.notify({ title = 'Taxi HQ', description = 'Your taxi vehicle is ready!', type = 'success' })
    else
        lib.notify({ title = 'Taxi HQ', description = 'Could not spawn the vehicle.', type = 'error' })
    end
end

function ReturnTaxiVehicle()
    if not taxiVehicle or not DoesEntityExist(taxiVehicle) then 
        lib.notify({ title = 'Taxi HQ', description = 'No active vehicle found.', type = 'error' })
        return 
    end
    
    local ped = PlayerPedId()
    if IsPedInVehicle(ped, taxiVehicle, false) then
        TaskLeaveVehicle(ped, taxiVehicle, 0)
        Wait(1500)
    end

    DeleteVehicle(taxiVehicle)
    taxiVehicle = nil
    lib.notify({ title = 'Taxi HQ', description = 'Taxi vehicle returned successfully.', type = 'info' })
end

-- Duty Loop Logic
function StartTaxiDuty()
    if onDuty then return end
    onDuty = true
    lib.notify({ title = 'Taxi Duty', description = 'You are now on duty! Wait for dispatch.', type = 'success' })
    AssignNextCustomer()
end

function StopTaxiDuty()
    onDuty = false
    jobState = nil
    
    lib.hideTextUI()

    if currentBlip and DoesBlipExist(currentBlip) then
        RemoveBlip(currentBlip)
    end

    if currentCustomer and DoesEntityExist(currentCustomer) then
        DeletePed(currentCustomer)
    end

    lib.notify({ title = 'Taxi Duty', description = 'You are now off duty.', type = 'info' })
end

function AssignNextCustomer()
    if not onDuty then return end

    local pickupCoords = jobLocations[math.random(#jobLocations)]
    jobState = 'pickup'

    -- Set Blip
    if currentBlip and DoesBlipExist(currentBlip) then RemoveBlip(currentBlip) end
    currentBlip = AddBlipForCoord(pickupCoords.x, pickupCoords.y, pickupCoords.z)
    SetBlipSprite(currentBlip, 280)
    SetBlipColour(currentBlip, 5)
    SetBlipRoute(currentBlip, true)

    -- Spawn Customer Ped standing at the location
    local pedModels = { `a_m_y_skater_01`, `a_m_m_business_01`, `a_f_m_tourist_01` }
    local selectedModel = pedModels[math.random(#pedModels)]
    
    if not lib.requestModel(selectedModel, 5000) then return end

    currentCustomer = CreatePed(4, selectedModel, pickupCoords.x, pickupCoords.y, pickupCoords.z, 0.0, true, false)
    SetEntityAsMissionEntity(currentCustomer, true, true)
    SetBlockingOfNonTemporaryEvents(currentCustomer, true)
    FreezeEntityPosition(currentCustomer, false)
    
    -- Animation while waiting
    TaskStartScenarioInPlace(currentCustomer, "WORLD_HUMAN_STAND_MOBILE", 0, true)
    
    lib.notify({ title = 'Dispatch', description = 'New customer waiting at designated location! Check GPS.', type = 'info' })

    -- Loop to check distance and wait for 'E' press
    CreateThread(function()
        local textUIShown = false

        while onDuty and jobState == 'pickup' do
            local playerPed = PlayerPedId()
            local playerCoords = GetEntityCoords(playerPed)
            local customerCoords = GetEntityCoords(currentCustomer)
            local dist = #(playerCoords - customerCoords)

            -- Check if player is inside vehicle and close to customer
            if dist < 8.0 and IsPedInAnyVehicle(playerPed, false) then
                if not textUIShown then
                    lib.showTextUI('[E] Pick up customer', {
                        position = "left-center",
                        icon = 'taxi',
                        style = {
                            borderRadius = 5,
                            backgroundColor = '#1E1E2E',
                            color = '#FFFFFF'
                        }
                    })
                    textUIShown = true
                end

                -- Press [E] to signal customer to enter
                if IsControlJustPressed(0, 38) then -- 38 = 'E'
                    lib.hideTextUI()
                    textUIShown = false
                    jobState = 'entering'

                    ClearPedTasks(currentCustomer)
                    lib.notify({ title = 'Taxi', description = 'Customer is entering your vehicle...', type = 'info' })

                    local veh = GetVehiclePedIsIn(playerPed, false)
                    TaskEnterVehicle(currentCustomer, veh, -1, 2, 1.5, 1, 0)

                    -- Wait until customer gets inside
                    while not IsPedInVehicle(currentCustomer, veh, false) do
                        Wait(500)
                    end

                    StartDropoff()
                    break
                end
            else
                if textUIShown then
                    lib.hideTextUI()
                    textUIShown = false
                end
            end

            Wait(0)
        end
    end)
end

function StartDropoff()
    local dropoffCoords = jobLocations[math.random(#jobLocations)]
    jobState = 'dropoff'

    if currentBlip and DoesBlipExist(currentBlip) then RemoveBlip(currentBlip) end
    currentBlip = AddBlipForCoord(dropoffCoords.x, dropoffCoords.y, dropoffCoords.z)
    SetBlipSprite(currentBlip, 280)
    SetBlipColour(currentBlip, 2)
    SetBlipRoute(currentBlip, true)

    lib.notify({ title = 'Dispatch', description = 'Drive the customer to the marked destination.', type = 'info' })

    CreateThread(function()
        while onDuty and jobState == 'dropoff' do
            Wait(1000)
            local playerCoords = GetEntityCoords(PlayerPedId())
            local dist = #(playerCoords - dropoffCoords)

            if dist < 10.0 then
                local veh = GetVehiclePedIsIn(PlayerPedId(), false)
                TaskLeaveVehicle(currentCustomer, veh, 0)
                TaskWanderStandard(currentCustomer, 10.0, 10)

                -- Calculate and payout reward
                local fare = math.random(150, 350)
                TriggerServerEvent('simple_taxi:payFare', fare)

                if currentBlip and DoesBlipExist(currentBlip) then RemoveBlip(currentBlip) end
                
                Wait(3000)
                if DoesEntityExist(currentCustomer) then
                    DeletePed(currentCustomer)
                end

                if onDuty then
                    lib.notify({ title = 'Taxi', description = 'Fare completed! Preparing next call...', type = 'success' })
                    Wait(5000)
                    AssignNextCustomer()
                end
                break
            end
        end
    end)
end
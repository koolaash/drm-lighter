local usingLighter = false
local activeFires = {}
local fuelTrails = {} -- Tracks active fuel being poured

-- Animation dictionary and names
local lighterDict = "amb@world_human_aa_smoke@male@idle_a"
local lighterAnim = "idle_c"

-- Check if vehicle is leaking fuel natively
local function IsVehicleLeakingFuel(vehicle)
    if not DoesEntityExist(vehicle) then return false end
    local tankHealth = GetVehiclePetrolTankHealth(vehicle)
    if tankHealth < 700 and tankHealth > -999 then
        return true
    end
    return false
end

-- Get nearby leaking vehicles
local function GetNearbyLeakingVehicles(coords, radius)
    local vehicles = GetGamePool('CVehicle')
    local leakingVehicles = {}
    
    for _, vehicle in pairs(vehicles) do
        if DoesEntityExist(vehicle) then
            local vehCoords = GetEntityCoords(vehicle)
            local distance = #(coords - vehCoords)
            
            if distance <= radius and IsVehicleLeakingFuel(vehicle) then
                table.insert(leakingVehicles, {
                    vehicle = vehicle,
                    coords = vehCoords,
                    distance = distance
                })
            end
        end
    end
    
    return leakingVehicles
end

-- Monitor all nearby players for jerry can usage
CreateThread(function()
    while true do
        Wait(100) -- Check 10 times per second
        
        local myPed = PlayerPedId()
        local myCoords = GetEntityCoords(myPed)
        
        -- Get all players
        local players = GetActivePlayers()
        
        for _, player in ipairs(players) do
            local ped = GetPlayerPed(player)
            
            if DoesEntityExist(ped) and not IsPedDeadOrDying(ped) then
                local pedCoords = GetEntityCoords(ped)
                local distance = #(myCoords - pedCoords)
                
                -- Only check nearby players (within 50m)
                if distance < 50.0 then
                    local weapon = GetSelectedPedWeapon(ped)
                    
                    -- Check if holding jerry can (WEAPON_PETROLCAN)
                    if weapon == 0x34A67B97 then -- WEAPON_PETROLCAN hash
                        -- Check if actively firing (pouring fuel)
                        if IsPedShooting(ped) then
                            local _, groundZ = GetGroundZFor_3dCoord(pedCoords.x, pedCoords.y, pedCoords.z, false)
                            local spillCoords = vector3(pedCoords.x, pedCoords.y, groundZ)
                            
                            -- Add to fuel trails with timestamp
                            local trailId = #fuelTrails + 1
                            fuelTrails[trailId] = {
                                coords = spillCoords,
                                time = GetGameTimer()
                            }
                        end
                    end
                end
            end
        end
        
        -- Clean up old fuel trails (older than 10 minutes)
        local currentTime = GetGameTimer()
        for id, trail in pairs(fuelTrails) do
            if currentTime - trail.time > 600000 then -- 10 minutes
                fuelTrails[id] = nil
            end
        end
    end
end)

-- Continuous fire protection for ALL players
CreateThread(function()
    while true do
        Wait(100) -- Check every 100ms for immediate response
        
        local players = GetActivePlayers()
        
        for _, player in ipairs(players) do
            local ped = GetPlayerPed(player)
            
            if DoesEntityExist(ped) and IsEntityOnFire(ped) then
                StopEntityFire(ped)
            end
        end
    end
end)

-- Check for nearby fuel sources and return ALL nearby fuel trails
local function GetNearbyFuelTrails(playerCoords, radius)
    local nearbyTrails = {}
    
    for id, trail in pairs(fuelTrails) do
        local distance = #(playerCoords - trail.coords)
        if distance < radius then
            table.insert(nearbyTrails, {
                id = id,
                coords = trail.coords,
                distance = distance
            })
        end
    end
    
    return nearbyTrails
end

-- Check for nearby fuel sources
local function HasFuelNearby()
    local playerPed = PlayerPedId()
    local playerCoords = GetEntityCoords(playerPed)
    
    -- Priority 1: Check fuel trails (spilled from jerry cans)
    local nearbyTrails = GetNearbyFuelTrails(playerCoords, 3.0)
    if #nearbyTrails > 0 then
        -- Return the closest fuel trail
        local closest = nearbyTrails[1]
        for _, trail in pairs(nearbyTrails) do
            if trail.distance < closest.distance then
                closest = trail
            end
        end
        return true, closest.coords
    end
    
    -- Priority 2: Check for leaking vehicles
    local leakingVehicles = GetNearbyLeakingVehicles(playerCoords, 5.0)
    if #leakingVehicles > 0 then
        local closest = leakingVehicles[1]
        for _, veh in pairs(leakingVehicles) do
            if veh.distance < closest.distance then
                closest = veh
            end
        end
        
        local _, groundZ = GetGroundZFor_3dCoord(closest.coords.x, closest.coords.y, closest.coords.z, false)
        return true, vector3(closest.coords.x, closest.coords.y, groundZ)
    end
    
    return false, nil
end

-- Start fire at location
RegisterNetEvent('lighter:client:startFire', function(coords)
    local playerPed = PlayerPedId()
    local playerCoords = GetEntityCoords(playerPed)
    local playerHeading = GetEntityHeading(playerPed)
    
    -- Calculate position in front of player (0.5 meters forward)
    local forwardX = playerCoords.x + math.sin(math.rad(playerHeading)) * 0.5
    local forwardY = playerCoords.y + math.cos(math.rad(playerHeading)) * 0.5
    
    -- Get ground Z coordinate
    local _, groundZ = GetGroundZFor_3dCoord(forwardX, forwardY, playerCoords.z, false)
    local ignitionPoint = vector3(forwardX, forwardY, groundZ)
    
    -- Remove ALL fuel trails within 20 meters of ignition point
    local removedTrails = 0
    for id, trail in pairs(fuelTrails) do
        local distance = #(ignitionPoint - trail.coords)
        if distance < 20.0 then
            fuelTrails[id] = nil
            removedTrails = removedTrails + 1
        end
    end
    
    if removedTrails > 0 then
        -- print(string.format("Consumed %d fuel trails within 20m radius", removedTrails))
    end
    
    -- Create smaller, less powerful fire
    local currentFires = {}
    for i = 1, 3 do
        local offset = vector3(
            ignitionPoint.x + (math.random() * 0.6 - 0.5),
            ignitionPoint.y + (math.random() * 0.6 - 0.5),
            ignitionPoint.z
        )
        local fireHandle = StartScriptFire(offset.x, offset.y, offset.z, 8, true)
        table.insert(activeFires, fireHandle)
        table.insert(currentFires, fireHandle)
    end
    
    -- Smaller ignition explosion
    AddExplosion(ignitionPoint.x, ignitionPoint.y, ignitionPoint.z, 12, 0.1, true, false, 0.1)
    
    -- Extinguish fires after 3 seconds
    SetTimeout(3000, function()
        for _, fire in pairs(currentFires) do
            if DoesEntityExist(fire) then
                RemoveScriptFire(fire)
            end
        end
        
        -- Remove from active fires list
        for i = #activeFires, 1, -1 do
            for _, currentFire in pairs(currentFires) do
                if activeFires[i] == currentFire then
                    table.remove(activeFires, i)
                    break
                end
            end
        end
        
        -- print("Fire extinguished after 3 seconds")
    end)
end)

-- Use lighter
RegisterNetEvent('lighter:client:useLighter', function()
    if usingLighter then
        lib.notify({
            type = 'error',
            description = 'You are already using the lighter'
        })
        return
    end
    
    local playerPed = PlayerPedId()
    usingLighter = true
    
    -- Load and play animation
    lib.requestAnimDict(lighterDict, 5000)
    TaskPlayAnim(playerPed, lighterDict, lighterAnim, 8.0, 8.0, -1, 49, 0, false, false, false)
    
    -- Progress bar
    if lib.progressBar({
        duration = 3000,
        label = 'Flicking lighter...',
        useWhileDead = false,
        canCancel = true,
        disable = {
            move = true,
            car = true,
            combat = true
        },
    }) then
        ClearPedTasks(playerPed)
        
        -- Check for fuel
        local hasFuel, fuelCoords = HasFuelNearby()
        
        if hasFuel then
            lib.notify({
                type = 'success',
                description = 'Fire ignited!'
            })
            TriggerServerEvent('lighter:server:startFire', fuelCoords)
        else
            lib.notify({
                type = 'inform',
                description = 'No fuel nearby to ignite'
            })
        end
    else
        ClearPedTasks(playerPed)
        lib.notify({
            type = 'error',
            description = 'Cancelled'
        })
    end
    
    usingLighter = false
end)

-- Debug command
RegisterCommand('testfuel', function()
    local hasFuel, coords = HasFuelNearby()
    
    if hasFuel then
        -- print("Fuel detected at: " .. tostring(coords))
        lib.notify({
            type = 'success',
            description = 'Fuel detected!'
        })
        
        local playerCoords = GetEntityCoords(PlayerPedId())
        local nearbyTrails = GetNearbyFuelTrails(playerCoords, 20.0)
        -- print(string.format("Total fuel trails within 20m: %d", #nearbyTrails))
    else
        -- print("No fuel detected")
        lib.notify({
            type = 'error',
            description = 'No fuel nearby'
        })
    end
end, false)

-- Visual debug markers (optional - comment out in production)
--[[
CreateThread(function()
    while true do
        Wait(0)
        
        -- Draw markers at fuel trails (orange)
        for _, trail in pairs(fuelTrails) do
            DrawMarker(28, trail.coords.x, trail.coords.y, trail.coords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.5, 1.5, 0.1, 255, 150, 0, 150, false, true, 2, false, nil, nil, false)
        end
    end
end)
]]

-- Clean up on resource stop
AddEventHandler('onResourceStop', function(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end
    
    for _, fire in pairs(activeFires) do
        if DoesEntityExist(fire) then
            RemoveScriptFire(fire)
        end
    end
end)

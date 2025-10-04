-- Register lighter as usable item
exports.qbx_core:CreateUseableItem('lighter', function(source, item)
    TriggerClientEvent('lighter:client:useLighter', source)
end)

-- Handle fire ignition - now passes the exact coords from the player who lit it
RegisterNetEvent('lighter:server:startFire', function(coords)
    local src = source
    
    -- Trigger fire at the EXACT coordinates provided by the client who lit it
    TriggerClientEvent('lighter:client:startFire', -1, coords, src)
    
    print(string.format("Player %s started a fire at %s", GetPlayerName(src), tostring(coords)))
end)

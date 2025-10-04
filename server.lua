-- Register lighter as usable item
exports.qbx_core:CreateUseableItem('lighter', function(source, item)
    TriggerClientEvent('lighter:client:useLighter', source)
end)

-- Handle fire ignition
RegisterNetEvent('lighter:server:startFire', function(coords)
    local src = source
    TriggerClientEvent('lighter:client:startFire', -1, coords)
    print(string.format("Player %s started a fire at %s", GetPlayerName(src), tostring(coords)))
end)

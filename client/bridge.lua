Bridge = {}

local function started(res) return GetResourceState(res) == 'started' end

function Bridge.notify(msg, kind)
    if started('ox_lib') then
        TriggerEvent('ox_lib:notify', { description = msg, type = kind or 'inform' })
    elseif started('qb-core') or started('qbx_core') then
        TriggerEvent('QBCore:Notify', msg, kind == 'error' and 'error' or 'primary')
    elseif started('es_extended') then
        TriggerEvent('esx:showNotification', msg)
    else
        BeginTextCommandThefeedPost('STRING')
        AddTextComponentSubstringPlayerName(msg)
        EndTextCommandThefeedPostTicker(false, true)
    end
end

--- nil = we can't tell (no ox_inventory), so the binoculars stay up.
function Bridge.hasItem(name)
    if not started('ox_inventory') then return nil end
    local ok, count = pcall(function() return exports.ox_inventory:Search('count', name) end)
    if not ok then return nil end
    return (tonumber(count) or 0) > 0
end

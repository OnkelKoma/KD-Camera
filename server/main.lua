--[[ KD-Camera · server · photos are stored in your database and become ox_inventory items ]]

local P = Config.Photo
local function started(res) return GetResourceState(res) == 'started' end
local ox = function() return started('ox_inventory') and exports.ox_inventory or nil end

CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `kd_camera_photos` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `owner` VARCHAR(64) NOT NULL,
        `name` VARCHAR(64) NOT NULL,
        `street` VARCHAR(96) NULL,
        `w` SMALLINT UNSIGNED NOT NULL DEFAULT 0,
        `h` SMALLINT UNSIGNED NOT NULL DEFAULT 0,
        `data` MEDIUMTEXT NOT NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`), KEY `owner` (`owner`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]])
    if not started('ox_inventory') then print('^3[kd_camera] ox_inventory is not running. Photo items need ox_inventory.^7') end
end)

-- ─────────────────────────────────────────────────────────────
-- Helpers
-- ─────────────────────────────────────────────────────────────
local ESX, QB
local function charName(src)
    if started('es_extended') then
        local ok, n = pcall(function()
            ESX = ESX or exports.es_extended:getSharedObject()
            local x = ESX.GetPlayerFromId(src)
            return x and x.getName()
        end)
        if ok and n and n ~= '' then return n end
    end
    if started('qb-core') then
        local ok, n = pcall(function()
            QB = QB or exports['qb-core']:GetCoreObject()
            local p = QB.Functions.GetPlayer(src)
            local c = p and p.PlayerData.charinfo
            return c and (c.firstname .. ' ' .. c.lastname)
        end)
        if ok and n then return n end
    end
    return GetPlayerName(src) or 'Unknown'
end

local function identifier(src)
    return GetPlayerIdentifierByType(src, 'license') or GetPlayerIdentifierByType(src, 'license2') or ('src:' .. src)
end

local function clean(s, max)
    if type(s) ~= 'string' then return '' end
    s = (s:gsub('[%c<>]', ' '))
    s = (s:gsub('^%s+', ''):gsub('%s+$', ''))
    if utf8.len(s) and utf8.len(s) > max then s = s:sub(1, utf8.offset(s, max + 1) - 1) end
    return s
end

local function describe(meta)
    local base = L('photo_desc', meta.by or '?', os.date('%d/%m/%Y %H:%M', meta.taken or os.time()))
    if meta.street and meta.street ~= '' then base = base .. ' · ' .. meta.street end
    if meta.caption and meta.caption ~= '' then return '"' .. meta.caption .. '"  ' .. base end
    return base
end

local function photoSlot(src, slot)
    local inv = ox()
    if not inv or not slot then return nil end
    local item = inv:GetSlot(src, slot)
    if not item or item.name ~= Config.PhotoItem or type(item.metadata) ~= 'table' or not item.metadata.photo_id then return nil end
    return item
end

local function hasCamera(src, name)
    if not Config.Cameras[name] then return false end
    local inv = ox()
    if not inv then return true end
    return (inv:Search(src, 'count', name) or 0) > 0
end

-- ─────────────────────────────────────────────────────────────
-- Taking a photo
-- ─────────────────────────────────────────────────────────────
local lastShot = {}

RegisterNetEvent('kd_camera:save', function(d)
    local src = source
    local inv = ox()
    if not inv then return TriggerClientEvent('kd_camera:saved', src, false, 'no_inventory') end
    if type(d) ~= 'table' or not hasCamera(src, d.camera) then return TriggerClientEvent('kd_camera:saved', src, false, 'save_failed') end
    local now = GetGameTimer()
    if now - (lastShot[src] or 0) < P.cooldown * 1000 - 300 then return TriggerClientEvent('kd_camera:saved', src, false, 'too_fast') end
    lastShot[src] = now

    local prefix = 'data:image/jpeg;base64,'
    if type(d.data) ~= 'string' or d.data:sub(1, #prefix) ~= prefix or #d.data > P.maxBytes then return TriggerClientEvent('kd_camera:saved', src, false, 'save_failed') end
    if type(d.thumb) ~= 'string' or d.thumb:sub(1, #prefix) ~= prefix or #d.thumb > 40000 then return TriggerClientEvent('kd_camera:saved', src, false, 'save_failed') end
    local b64 = d.data:sub(#prefix + 1)
    if b64:find('[^%w%+/=]') or d.thumb:sub(#prefix + 1):find('[^%w%+/=]') then return TriggerClientEvent('kd_camera:saved', src, false, 'save_failed') end
    if not inv:CanCarryItem(src, Config.PhotoItem, 1) then return TriggerClientEvent('kd_camera:saved', src, false, 'inv_full') end

    local name = clean(charName(src), 48)
    local street = clean(d.street, 90)
    local id = MySQL.insert.await('INSERT INTO kd_camera_photos (owner, name, street, w, h, data) VALUES (?, ?, ?, ?, ?, ?)',
        { identifier(src), name, street, math.floor(tonumber(d.w) or 0), math.floor(tonumber(d.h) or 0), b64 })
    if not id then return TriggerClientEvent('kd_camera:saved', src, false, 'save_failed') end

    local meta = { photo_id = id, imageurl = d.thumb, by = name, taken = os.time(), street = street, caption = '', label = L('photo_label') }
    meta.description = describe(meta)
    local ok = inv:AddItem(src, Config.PhotoItem, 1, meta)
    if not ok then
        MySQL.update('DELETE FROM kd_camera_photos WHERE id = ?', { id })
        return TriggerClientEvent('kd_camera:saved', src, false, 'inv_full')
    end
    TriggerClientEvent('kd_camera:saved', src, true, nil, d.thumb)
    -- for other scripts (news, police evidence …)
    TriggerEvent('kd_camera:photoTaken', src, id, GetEntityCoords(GetPlayerPed(src)), d.camera)
end)

-- Flash: everyone close by sees the light
local lastFlash = {}
RegisterNetEvent('kd_camera:flash', function(pos)
    local src = source
    if type(pos) ~= 'vector3' then return end
    local now = GetGameTimer()
    if now - (lastFlash[src] or 0) < 500 then return end
    lastFlash[src] = now
    local me = GetEntityCoords(GetPlayerPed(src))
    if #(me - pos) > 5.0 then return end
    for _, p in ipairs(GetPlayers()) do
        p = tonumber(p)
        if p ~= src and #(GetEntityCoords(GetPlayerPed(p)) - pos) <= Config.Flash.syncRange then
            TriggerClientEvent('kd_camera:flash', p, src, pos)
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Looking at, writing on and showing photos
-- ─────────────────────────────────────────────────────────────
local function sendPhoto(target, item, slot, own, shownBy)
    local m = item.metadata
    local row = MySQL.single.await('SELECT data, w, h FROM kd_camera_photos WHERE id = ?', { m.photo_id })
    if not row then return TriggerClientEvent('kd_camera:notify', target, 'not_found', nil, 'error') end
    TriggerLatentClientEvent('kd_camera:photo', target, 250000, {
        id = m.photo_id, slot = own and slot or nil, own = own, shownBy = shownBy,
        data = 'data:image/jpeg;base64,' .. row.data, w = row.w, h = row.h,
        by = m.by, taken = os.date('%d/%m/%Y %H:%M', m.taken or os.time()), street = m.street, caption = m.caption or '',
    })
end

RegisterNetEvent('kd_camera:view', function(slot)
    local src = source
    local item = photoSlot(src, slot)
    if not item then return end
    sendPhoto(src, item, slot, true)
end)

RegisterNetEvent('kd_camera:caption', function(slot, text)
    local src = source
    local item = photoSlot(src, slot)
    if not item then return end
    local m = item.metadata
    m.caption = clean(text, 120)
    m.description = describe(m)
    ox():SetMetadata(src, slot, m)
end)

RegisterNetEvent('kd_camera:showTo', function(slot, target)
    local src = source
    target = tonumber(target)
    local item = photoSlot(src, slot)
    if not item or not target or not GetPlayerName(target) or target == src then return end
    local a, b = GetEntityCoords(GetPlayerPed(src)), GetEntityCoords(GetPlayerPed(target))
    if #(a - b) > Config.ShowRange + 2.0 then return TriggerClientEvent('kd_camera:notify', src, 'no_one_near', nil, 'error') end
    local who = charName(src)
    sendPhoto(target, item, nil, false, who)
    TriggerClientEvent('kd_camera:notify', src, 'shown_to', charName(target), 'success')
end)

AddEventHandler('playerDropped', function()
    lastShot[source] = nil
    lastFlash[source] = nil
end)

-- ESX / QBCore without ox_inventory: the cameras still work (photos need ox_inventory)
CreateThread(function()
    Wait(1000)
    if started('ox_inventory') then return end
    for name in pairs(Config.Cameras) do
        if started('es_extended') then
            pcall(function()
                ESX = ESX or exports.es_extended:getSharedObject()
                ESX.RegisterUsableItem(name, function(src) TriggerClientEvent('kd_camera:use', src, name) end)
            end)
        elseif started('qb-core') then
            pcall(function()
                QB = QB or exports['qb-core']:GetCoreObject()
                QB.Functions.CreateUseableItem(name, function(src) TriggerClientEvent('kd_camera:use', src, name) end)
            end)
        end
    end
end)

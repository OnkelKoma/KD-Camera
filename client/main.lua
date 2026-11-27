--[[ KD-Camera · client · Koma Development ]]

local BASE_FOV = 50.0
local holding = nil          -- camera item in hand
local viewing = false
local prop, lastWeapon = nil, nil
local flashMode = Config.Flash.default
local lastShot = 0
local shooting = false
local pending = nil          -- info about the shot waiting for the UI capture

local function clamp(v, a, b) if v < a then return a elseif v > b then return b end return v end

local function rotToDir(rot)
    local z, x = math.rad(rot.z), math.rad(rot.x)
    local c = math.abs(math.cos(x))
    return vector3(-math.sin(z) * c, math.cos(z) * c, math.sin(x))
end

local function blocked(ped)
    local b = Config.Block
    if b.dead and (IsEntityDead(ped) or IsPedFatallyInjured(ped)) then return true end
    if b.swimming and (IsPedSwimming(ped) or IsPedSwimmingUnderWater(ped)) then return true end
    if b.ragdoll and (IsPedRagdoll(ped) or IsPedFalling(ped) or IsPedClimbing(ped) or GetPedParachuteState(ped) > 0) then return true end
    if b.driver then
        local veh = GetVehiclePedIsIn(ped, false)
        if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then return true end
    end
    return false
end

local function load(request, loaded, asset)
    request(asset)
    local timeout = GetGameTimer() + 3000
    while not loaded(asset) do
        if GetGameTimer() > timeout then return false end
        Wait(0)
    end
    return true
end

local function streetName(c)
    local s = GetStreetNameFromHashKey(GetStreetNameAtCoord(c.x, c.y, c.z))
    local zone = GetLabelText(GetNameOfZone(c.x, c.y, c.z))
    if zone and zone ~= 'NULL' and zone ~= '' then return s ~= '' and (s .. ', ' .. zone) or zone end
    return s
end

local function swallowPause()
    for _ = 1, 15 do DisableControlAction(0, 200, true); DisableControlAction(0, 199, true); Wait(0) end
end

-- ─────────────────────────────────────────────────────────────
-- Holding the camera
-- ─────────────────────────────────────────────────────────────
local function playAnim(ped, cfg)
    TaskPlayAnim(ped, cfg.anim.dict, cfg.anim.name, 3.0, 3.0, -1, cfg.anim.flag, 0, false, false, false)
end

local function unequip(cfg)
    local ped = PlayerPedId()
    cfg = cfg or (holding and Config.Cameras[holding])
    if prop and DoesEntityExist(prop) then DetachEntity(prop, true, false); DeleteEntity(prop) end
    prop = nil
    if cfg then StopAnimTask(ped, cfg.anim.dict, cfg.anim.name, 2.0) end
    if lastWeapon then SetCurrentPedWeapon(ped, lastWeapon, true); lastWeapon = nil end
    holding = nil
    LocalPlayer.state:set('camera', false, true)
    SendNUIMessage({ a = 'hold', on = false })
end

local DISABLE = {
    1, 2, 14, 15, 16, 17, 21, 22, 23, 24, 25, 30, 31, 32, 33, 34, 35, 36, 37, 44, 45, 47, 58, 74, 75,
    140, 141, 142, 143, 177, 199, 200, 241, 242, 257, 263, 264, 81, 82, 83, 84, 85, 99, 100, 115, 116, 261, 262,
}

local function focusDistance(from, dir, ped)
    local to = from + dir * 300.0
    local ray = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, -1, ped, 7)
    local _, hit, coords = GetShapeTestResult(ray)
    if hit ~= 1 then return nil end
    return #(coords - from)
end

local function shouldFlash(cfg, ped)
    if not cfg.flash or flashMode == 'off' then return false end
    if flashMode == 'on' then return true end
    local h, a, b = GetClockHours(), Config.Flash.autoHours[1], Config.Flash.autoHours[2]
    return h >= a or h < b or GetInteriorFromEntity(ped) ~= 0
end

local function flashLight(pos, ms)
    local untilT = GetGameTimer() + ms
    CreateThread(function()
        while GetGameTimer() < untilT do
            DrawLightWithRangeAndShadow(pos.x, pos.y, pos.z, 255, 250, 240, Config.Flash.range, Config.Flash.intensity, 1.0)
            Wait(0)
        end
    end)
end

local function shoot(cfg, eye, dir, ped)
    local now = GetGameTimer()
    if shooting or now - lastShot < Config.Photo.cooldown * 1000 then return end
    shooting, lastShot = true, now
    local flash = shouldFlash(cfg, ped)
    local lightPos = eye + dir * 0.6
    if flash then
        flashLight(lightPos, 170)
        TriggerServerEvent('kd_camera:flash', lightPos)
        Wait(0); Wait(0)            -- let the light reach the frame before it's captured
    end
    pending = { camera = holding, street = streetName(GetEntityCoords(ped)) }
    SendNUIMessage({ a = 'capture', flash = flash })
    SetTimeout(4000, function() shooting = false end)
end

local function view(cfg)
    viewing = true
    local ped = PlayerPedId()
    local radarWasHidden = IsRadarHidden()
    local rot = GetGameplayCamRot(2)
    rot = vector3(clamp(rot.x, -Config.Controls.maxPitch, Config.Controls.maxPitch), 0.0, rot.z)
    local mag, target = cfg.zoom[1], cfg.zoom[1]
    local grid = false
    local nextFocus, nextSend, nextCheck = 0, 0, GetGameTimer() + 1500

    local cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    local head = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0)
    SetCamCoord(cam, head.x, head.y, head.z)
    SetCamRot(cam, rot.x, rot.y, rot.z, 2)
    SetCamFov(cam, BASE_FOV / mag)
    SendNUIMessage({ a = 'view', style = cfg.style, zoom = cfg.zoom, flash = cfg.flash and flashMode or false, photo = Config.Photo })
    Wait(120)
    RenderScriptCams(true, false, 0, true, false)
    DisplayRadar(false)

    while viewing and holding do
        local dt = GetFrameTime()
        ped = PlayerPedId()
        if blocked(ped) then break end
        for i = 1, #DISABLE do DisableControlAction(0, DISABLE[i], true) end
        DisablePlayerFiring(PlayerId(), true)
        HideHudAndRadarThisFrame()
        HideHelpTextThisFrame()

        if IsDisabledControlJustPressed(0, 25) or IsDisabledControlJustPressed(0, 200)
            or IsDisabledControlJustPressed(0, 199) or IsDisabledControlJustPressed(0, 177) then
            break
        end

        if IsDisabledControlJustPressed(0, 241) and target < cfg.zoom[2] then
            target = math.min(cfg.zoom[2], target * Config.Controls.zoomSpeed)
        elseif IsDisabledControlJustPressed(0, 242) and target > cfg.zoom[1] then
            target = math.max(cfg.zoom[1], target / Config.Controls.zoomSpeed)
        end
        mag = mag + (target - mag) * math.min(1.0, dt * Config.Controls.smoothing)
        local fov = BASE_FOV / mag

        if cfg.flash and IsDisabledControlJustPressed(0, 47) then
            flashMode = flashMode == 'auto' and 'on' or flashMode == 'on' and 'off' or 'auto'
            SendNUIMessage({ a = 'flash', mode = flashMode })
        end
        if IsDisabledControlJustPressed(0, 74) then
            grid = not grid
            SendNUIMessage({ a = 'grid', on = grid })
        end

        local mx, my = GetDisabledControlNormal(0, 1), GetDisabledControlNormal(0, 2)
        if not IsUsingKeyboard(0) then mx, my = mx * dt * 12.0, my * dt * 12.0 end
        local sens = Config.Controls.sensitivity * (fov / BASE_FOV) * 1.6
        rot = vector3(clamp(rot.x - my * sens, -Config.Controls.maxPitch, Config.Controls.maxPitch), 0.0, (rot.z - mx * sens) % 360.0)

        local dir = rotToDir(rot)
        local eye = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0) + dir * 0.35
        SetCamCoord(cam, eye.x, eye.y, eye.z)
        SetCamRot(cam, rot.x, rot.y, rot.z, 2)
        SetCamFov(cam, fov)
        if mag > 2.5 then OverrideLodscaleThisFrame(math.min(4.0, mag * 0.3)) end

        if not IsPedInAnyVehicle(ped, false) then
            SetEntityHeading(ped, rot.z)
            if not IsEntityPlayingAnim(ped, cfg.anim.dict, cfg.anim.name, 3) then playAnim(ped, cfg) end
        end

        if IsDisabledControlJustPressed(0, 24) then shoot(cfg, eye, dir, ped) end

        local now = GetGameTimer()
        if now >= nextFocus then
            nextFocus = now + 150
            local d = focusDistance(eye, dir, ped)
            SendNUIMessage({ a = 'focus', dist = d and math.floor(d * 10 + 0.5) / 10 or nil })
        end
        if now >= nextSend then
            nextSend = now + 33
            SendNUIMessage({ a = 'u', mag = math.floor(mag * 10 + 0.5) / 10, moving = math.abs(target - mag) > 0.05, hd = (360.0 - rot.z) % 360.0, pt = rot.x })
        end
        if now >= nextCheck then
            nextCheck = now + 1500
            if Bridge.hasItem(holding) == false then break end
        end
        Wait(0)
    end

    SendNUIMessage({ a = 'unview' })
    Wait(100)
    RenderScriptCams(false, false, 0, true, false)
    DestroyCam(cam, false)
    if not radarWasHidden then DisplayRadar(true) end
    viewing = false
    swallowPause()
end

local function holdLoop(name)
    local cfg = Config.Cameras[name]
    local nextCheck = GetGameTimer() + 1500
    while holding == name do
        local ped = PlayerPedId()
        if not cfg or blocked(ped) then break end
        DisableControlAction(0, 24, true); DisableControlAction(0, 25, true); DisableControlAction(0, 37, true)
        DisableControlAction(0, 140, true); DisableControlAction(0, 141, true); DisableControlAction(0, 142, true)
        DisablePlayerFiring(PlayerId(), true)
        if not IsEntityPlayingAnim(ped, cfg.anim.dict, cfg.anim.name, 3) then playAnim(ped, cfg) end

        if IsDisabledControlJustPressed(0, 25) then
            SendNUIMessage({ a = 'hold', on = false })
            view(cfg)
            if holding then SendNUIMessage({ a = 'hold', on = true }) end
        elseif IsControlJustPressed(0, 73) then
            break
        end
        if GetGameTimer() >= nextCheck then
            nextCheck = GetGameTimer() + 1500
            if Bridge.hasItem(holding) == false then break end
        end
        Wait(0)
    end
    unequip(cfg)
end

local function equip(name)
    local cfg = Config.Cameras[name]
    if not cfg then return end
    local ped = PlayerPedId()
    if blocked(ped) then return Bridge.notify(L('blocked'), 'error') end
    local w = GetSelectedPedWeapon(ped)
    if w ~= `WEAPON_UNARMED` then lastWeapon = w; SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true) end
    if load(RequestModel, HasModelLoaded, cfg.prop.model) then
        local c = GetEntityCoords(ped)
        prop = CreateObject(cfg.prop.model, c.x, c.y, c.z + 0.2, true, true, false)
        SetEntityCollision(prop, false, false)
        local o, r = cfg.prop.offset, cfg.prop.rot
        AttachEntityToEntity(prop, ped, GetPedBoneIndex(ped, cfg.prop.bone), o.x, o.y, o.z, r.x, r.y, r.z, true, true, false, true, 1, true)
        SetModelAsNoLongerNeeded(cfg.prop.model)
    end
    if load(RequestAnimDict, HasAnimDictLoaded, cfg.anim.dict) then playAnim(ped, cfg) end
    holding = name
    LocalPlayer.state:set('camera', name, true)
    SendNUIMessage({ a = 'hold', on = true, loc = LocaleTable(), style = cfg.style })
    CreateThread(function() holdLoop(name) end)
end

function Toggle(name)
    if holding then
        if viewing then viewing = false; return end
        holding = nil       -- holdLoop cleans up
        return
    end
    equip(name or 'camera')
end

-- ─────────────────────────────────────────────────────────────
-- Capture result from the UI → server
-- ─────────────────────────────────────────────────────────────
RegisterNUICallback('captured', function(d, cb)
    cb({})
    local p = pending
    pending = nil
    if not p or type(d) ~= 'table' or type(d.data) ~= 'string' then shooting = false; return end
    TriggerLatentServerEvent('kd_camera:save', 250000, {
        data = d.data, thumb = d.thumb, w = d.w, h = d.h, street = p.street, camera = p.camera,
    })
end)

RegisterNetEvent('kd_camera:saved', function(ok, key, thumb)
    shooting = false
    if ok then SendNUIMessage({ a = 'saved', thumb = thumb })
    else Bridge.notify(L(key or 'save_failed'), 'error') end
end)

-- Other players' flashes
RegisterNetEvent('kd_camera:flash', function(src, pos)
    if src == GetPlayerServerId(PlayerId()) or type(pos) ~= 'vector3' then return end
    if #(GetEntityCoords(PlayerPedId()) - pos) > Config.Flash.syncRange then return end
    flashLight(pos, 140)
end)

-- ─────────────────────────────────────────────────────────────
-- Photo viewer
-- ─────────────────────────────────────────────────────────────
local viewerOpen = false

RegisterNetEvent('kd_camera:photo', function(p)
    viewerOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({ a = 'photo', photo = p, loc = LocaleTable() })
end)

RegisterNUICallback('closePhoto', function(_, cb)
    cb({})
    viewerOpen = false
    SetNuiFocus(false, false)
end)

RegisterNUICallback('caption', function(d, cb)
    cb({})
    if type(d) == 'table' then TriggerServerEvent('kd_camera:caption', tonumber(d.slot), tostring(d.text or '')) end
end)

RegisterNUICallback('showNearest', function(d, cb)
    local me, myPed = PlayerId(), PlayerPedId()
    local mc = GetEntityCoords(myPed)
    local best, bestD = nil, Config.ShowRange
    for _, pl in ipairs(GetActivePlayers()) do
        if pl ~= me then
            local dist = #(GetEntityCoords(GetPlayerPed(pl)) - mc)
            if dist < bestD then best, bestD = pl, dist end
        end
    end
    if not best then
        Bridge.notify(L('no_one_near'), 'error')
        return cb({ ok = false })
    end
    TriggerServerEvent('kd_camera:showTo', tonumber(d and d.slot), GetPlayerServerId(best))
    cb({ ok = true })
end)

RegisterNetEvent('kd_camera:notify', function(key, arg, kind) Bridge.notify(L(key, arg), kind or 'inform') end)

-- ─────────────────────────────────────────────────────────────
-- Items & exports
-- ─────────────────────────────────────────────────────────────
-- ox_inventory: client = { export = 'kd_camera.useCamera' }
exports('useCamera', function(data) Toggle(type(data) == 'table' and data.name or data) end)
-- ox_inventory: client = { export = 'kd_camera.usePhoto' }
exports('usePhoto', function(data, slot)
    local s = type(slot) == 'table' and slot.slot or slot
    TriggerServerEvent('kd_camera:view', tonumber(s))
end)

exports('Toggle', Toggle)
exports('IsHolding', function() return holding ~= nil end)
exports('IsViewing', function() return viewing end)

RegisterNetEvent('kd_camera:use', function(name) Toggle(name) end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if viewing then RenderScriptCams(false, false, 0, true, false); DisplayRadar(true) end
    if viewerOpen then SetNuiFocus(false, false) end
    if holding or prop then unequip() end
end)

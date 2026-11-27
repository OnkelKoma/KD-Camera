Config = {}

Config.Locale = 'da'                 -- 'en' | 'da'

-- Every camera is its own item.
--   style  = viewfinder look: 'broadcast' (TV camera) | 'photo' (DSLR)
--   zoom   = { min, max } magnification
--   flash  = has a flash
--   anim / prop = how it's held (on the shoulder, in the hands …)
Config.Cameras = {
    camera = {                        -- the big white news camera
        style = 'broadcast',
        zoom = { 1.0, 20.0 },
        flash = true,
        prop = { model = `prop_v_cam_01`, bone = 28422, offset = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0) },
        anim = { dict = 'missfinale_c2mcs_1', name = 'fin_c2_mcs_1_camman', flag = 49 },
    },
    camera_dslr = {                   -- paparazzi camera
        style = 'photo',
        zoom = { 1.0, 10.0 },
        flash = true,
        prop = { model = `prop_pap_camera_01`, bone = 28422, offset = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0) },
        anim = { dict = 'amb@world_human_paparazzi@male@base', name = 'base', flag = 49 },
    },
}

Config.PhotoItem = 'photo'           -- the item every picture becomes

Config.Photo = {
    width     = 1280,                -- saved resolution (height follows the screen's aspect ratio)
    quality   = 0.85,                -- JPEG quality 0-1
    thumb     = 192,                 -- width of the inventory thumbnail
    maxBytes  = 900000,              -- largest photo the server accepts (base64)
    cooldown  = 1.2,                 -- seconds between shots
}

Config.Flash = {
    default   = 'auto',              -- 'auto' | 'on' | 'off'
    range     = 22.0,                -- how far the flash lights the scene
    intensity = 9.0,
    syncRange = 60.0,                -- other players within this range see the flash
    autoHours = { 20, 6 },           -- 'auto' fires between these hours (and indoors)
}

Config.Controls = {
    zoomSpeed   = 1.15,
    smoothing   = 9.0,
    sensitivity = 6.0,
    maxPitch    = 75.0,
}

-- Show a photo to the nearest player
Config.ShowRange = 3.0

Config.Block = {
    driver   = true,
    swimming = true,
    ragdoll  = true,
    dead     = true,
}

-- Add to ox_inventory/data/items.lua
-- Copy install/images/*.png to ox_inventory/web/images/

['camera'] = {
    label = 'Nyhedskamera',        -- 'News Camera'
    weight = 3500,
    stack = false,
    close = true,
    consume = 0,
    description = 'Det store hvide kamera. Højreklik for at kigge, venstreklik for at tage billeder.',
    client = { export = 'kd_camera.useCamera' },
},

['camera_dslr'] = {
    label = 'Spejlreflekskamera',  -- 'DSLR Camera'
    weight = 1200,
    stack = false,
    close = true,
    consume = 0,
    description = 'Med blitz og zoom. Billederne havner i dit inventar.',
    client = { export = 'kd_camera.useCamera' },
},

['photo'] = {
    label = 'Foto',                -- 'Photo'
    weight = 10,
    stack = false,
    close = true,
    consume = 0,
    client = { export = 'kd_camera.usePhoto' },
},

fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'kd_camera'
author 'Koma Development · komadev.dk'
description 'KD-Camera – real photos as inventory items: news camera + DSLR, zoom, flash and a photo viewer'
version '1.0.1'
distribution 'free' -- free (MIT, GitHub) | paid (Tebex) | koma-club (Koma Club only, never on GitHub)
repository 'https://github.com/OnkelKoma/KD-Camera'

shared_scripts {
    'config.lua',
    'shared/locale.lua',
    'locales/*.lua',
}

client_scripts {
    'client/bridge.lua',
    'client/main.lua',
    'client/version.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
    'server/version.lua',
}

ui_page 'web/index.html'

files {
    'web/index.html',
    'web/style.css',
    'web/app.js',
}

dependencies {
    'oxmysql',
}

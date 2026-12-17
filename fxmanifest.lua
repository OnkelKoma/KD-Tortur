fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'kd_tortur'
author 'Koma Development · komadev.dk'
description 'KD-Tortur - the "By the Book" torture chair from the mission, with trolley, tools, pulse and flatline (ESX / QBCore / Qbox)'
version '3.2.1'
distribution 'free' -- free (MIT, GitHub) | paid (Tebex) | koma-club (Koma Club only, never on GitHub)
repository 'https://github.com/OnkelKoma/KD-Tortur'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'locales/*.lua',
    'shared/locale.lua',
    'shared/shared.lua',
}

client_scripts {
    'client/util.lua',
    'client/layout.lua',
    'client/scene.lua',
    'client/stations.lua',
    'client/session.lua',
    'client/target.lua',
    'client/admin.lua',
    'client/tuner.lua',
    'client/main.lua',
    'client/version.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/bridge.lua',
    'server/main.lua',
    'server/version.lua',
}

dependencies {
    '/onesync',
    'ox_lib',
    'ox_target',
    'oxmysql',
}



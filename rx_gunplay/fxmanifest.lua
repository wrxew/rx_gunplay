fx_version 'cerulean'
game 'gta5'

author 'RX DEV'
description 'Sistema de gunplay, modos de disparo, recoil y habilidad'
version '1.0.0'

lua54 'yes'

shared_scripts {
    '@es_extended/imports.lua',
    'config.lua'
}

client_scripts {
    'client/wounds.lua',
    'client/dev.lua',
    'client/skills.lua',
    'client/movement.lua',
    'client/main.lua'
}

server_scripts {
    'server/wounds.lua',
    'server/dev.lua',
    'server/main.lua'
}

files {
    'assets/stress_vignette.png'
}

dependencies {
    'es_extended',
    'esx_multicharacter',
    'esx_menu_default',
    'ox_inventory'
}

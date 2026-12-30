fx_version 'cerulean'
game 'gta5'

name 'sns'
description 'NYRA-I sns'
version '1.0.0'

dependencies {
    'ox_lib',
    'core',
}

shared_scripts {
    '@ox_lib/init.lua',
    'shared/weapons.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}

client_scripts {
    '@core/client/init.lua',
    'client/main.lua',
    'client/integration.lua',
}

files {
    'config/**/*.lua',
    'shared/*.lua',
}

lua54 'yes'
use_experimental_fxv2_oal 'yes'

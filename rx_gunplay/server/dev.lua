local ESX = exports['es_extended']:getSharedObject()

local allowedWeapons = {
    WEAPON_PISTOL = true,
    WEAPON_COMBATPISTOL = true,
    WEAPON_SMG = true,
    WEAPON_CARBINERIFLE = true,
    WEAPON_PUMPSHOTGUN = true
}

ESX.RegisterCommand(
    'testheridas',
    'admin',
    function(xPlayer, args)
        local weaponName = tostring(args.weapon or 'WEAPON_COMBATPISTOL'):upper()

        if not allowedWeapons[weaponName] then
            weaponName = 'WEAPON_COMBATPISTOL'
            xPlayer.showNotification(
                'Arma no permitida para la prueba; se utilizara WEAPON_COMBATPISTOL.',
                'info'
            )
        end

        TriggerClientEvent('rx_gunplay:client:spawnTestAttacker', xPlayer.source, weaponName)
    end,
    false,
    {
        help = 'Genera un NPC hostil para probar el sistema de heridas.',
        validate = false,
        arguments = {
            {
                name = 'weapon',
                help = 'WEAPON_PISTOL, WEAPON_COMBATPISTOL, WEAPON_SMG, WEAPON_CARBINERIFLE o WEAPON_PUMPSHOTGUN',
                type = 'string'
            }
        }
    }
)

ESX.RegisterCommand(
    'limpiartestheridas',
    'admin',
    function(xPlayer)
        TriggerClientEvent('rx_gunplay:client:clearTestAttacker', xPlayer.source, true)
    end,
    false,
    {
        help = 'Elimina el NPC hostil de prueba.',
        validate = false
    }
)

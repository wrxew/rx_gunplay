local testAttacker = nil
local testRelationshipGroup = nil

local function notify(message)
    if ESX and ESX.ShowNotification then
        ESX.ShowNotification(message)
        return
    end

    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(message)
    EndTextCommandThefeedPostTicker(false, false)
end

local function deleteTestAttacker()
    if testAttacker and DoesEntityExist(testAttacker) then
        SetEntityAsMissionEntity(testAttacker, true, true)
        DeletePed(testAttacker)
    end

    testAttacker = nil
end

local function loadModel(modelHash, timeoutMs)
    RequestModel(modelHash)

    local deadline = GetGameTimer() + (timeoutMs or 5000)

    while not HasModelLoaded(modelHash) and GetGameTimer() < deadline do
        Wait(0)
    end

    return HasModelLoaded(modelHash)
end

local function getRelationshipGroup()
    if testRelationshipGroup then
        return testRelationshipGroup
    end

    AddRelationshipGroup('RX_GUNPLAY_TEST')
    testRelationshipGroup = joaat('RX_GUNPLAY_TEST')

    SetRelationshipBetweenGroups(5, testRelationshipGroup, joaat('PLAYER'))
    SetRelationshipBetweenGroups(5, joaat('PLAYER'), testRelationshipGroup)
    return testRelationshipGroup
end

RegisterNetEvent('rx_gunplay:client:spawnTestAttacker', function(weaponName)
    deleteTestAttacker()

    local playerPed = PlayerPedId()

    if IsEntityDead(playerPed) then
        notify('~r~No puedes iniciar la prueba mientras estas muerto.')
        return
    end

    local modelHash = joaat('s_m_y_blackops_01')
    local weaponHash = joaat(weaponName or 'WEAPON_COMBATPISTOL')

    if not IsWeaponValid(weaponHash) or GetWeaponDamageType(weaponHash) ~= 3 then
        weaponHash = joaat('WEAPON_COMBATPISTOL')
    end

    if not loadModel(modelHash, 5000) then
        notify('~r~No se pudo cargar el NPC de prueba.')
        return
    end

    local spawnCoords = GetOffsetFromEntityInWorldCoords(playerPed, 0.0, 12.0, 0.0)
    local foundGround, groundZ = GetGroundZFor_3dCoord(
        spawnCoords.x,
        spawnCoords.y,
        spawnCoords.z + 5.0,
        false
    )

    if foundGround then
        spawnCoords = vector3(spawnCoords.x, spawnCoords.y, groundZ)
    end

    local attacker = CreatePed(
        4,
        modelHash,
        spawnCoords.x,
        spawnCoords.y,
        spawnCoords.z,
        GetEntityHeading(playerPed) + 180.0,
        false,
        false
    )

    SetModelAsNoLongerNeeded(modelHash)

    if not attacker or attacker == 0 or not DoesEntityExist(attacker) then
        notify('~r~No se pudo crear el NPC de prueba.')
        return
    end

    testAttacker = attacker
    SetEntityAsMissionEntity(attacker, true, true)
    SetPedRelationshipGroupHash(attacker, getRelationshipGroup())
    SetPedAsEnemy(attacker, true)
    SetPedCanRagdoll(attacker, true)
    SetPedDropsWeaponsWhenDead(attacker, false)
    SetPedFleeAttributes(attacker, 0, false)
    SetPedCombatAttributes(attacker, 5, true)
    SetPedCombatAttributes(attacker, 46, true)
    SetPedCombatAbility(attacker, 2)
    SetPedCombatMovement(attacker, 2)
    SetPedCombatRange(attacker, 1)
    SetPedAccuracy(attacker, 28)
    SetPedShootRate(attacker, 220)
    SetEntityMaxHealth(attacker, 200)
    SetEntityHealth(attacker, 200)
    GiveWeaponToPed(attacker, weaponHash, 500, false, true)
    SetCurrentPedWeapon(attacker, weaponHash, true)
    TaskCombatPed(attacker, playerPed, 0, 16)

    notify(('~r~NPC hostil creado~s~ con %s. Usa /limpiartestheridas para retirarlo.'):format(
        weaponName or 'WEAPON_COMBATPISTOL'
    ))
end)

RegisterNetEvent('rx_gunplay:client:clearTestAttacker', function(showNotification)
    deleteTestAttacker()

    if showNotification ~= false then
        notify('~g~NPC de prueba eliminado.')
    end
end)

CreateThread(function()
    while true do
        if testAttacker and DoesEntityExist(testAttacker) then
            if IsEntityDead(testAttacker) then
                Wait(5000)
                deleteTestAttacker()
            else
                local playerPed = PlayerPedId()

                if not IsEntityDead(playerPed) and not IsPedInCombat(testAttacker, playerPed) then
                    TaskCombatPed(testAttacker, playerPed, 0, 16)
                end

                Wait(1000)
            end
        else
            testAttacker = nil
            Wait(1000)
        end
    end
end)

RegisterNetEvent('esx:onPlayerLogout', function()
    deleteTestAttacker()
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName == GetCurrentResourceName() then
        deleteTestAttacker()
    end
end)

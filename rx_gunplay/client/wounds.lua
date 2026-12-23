local woundState = {
    severity = {
        Legs = 0.0,
        Arms = 0.0,
        Chest = 0.0
    },
    boneZones = {},
    healingUntil = 0,
    nextHealingTickAt = 0,
    bleeding = false,
    nextBleedTickAt = 0,
    nextTrailAt = 0,
    lastTrailCoords = nil,
    lastDamageAt = 0,
    lastDamageBone = nil,
    movementApplied = false,
    movementPed = nil,
    clipsetLoaded = false,
    eventMessage = nil,
    eventExpiresAt = 0,
    bloodTrails = {},
    lastStateSnapshot = nil,
    wasDead = false
}

local function getConfig()
    return Config.Wounds or {}
end

local function movementHandlesWounds()
    local movement = Config.Movement

    if type(movement) ~= 'table' or movement.Enabled == false then
        return false
    end

    local woundMovement = movement.WoundMovement or {}
    return woundMovement.Enabled ~= false
end

local function clamp(value, minimum, maximum)
    if value < minimum then
        return minimum
    elseif value > maximum then
        return maximum
    end

    return value
end

local function rebuildBoneZones()
    woundState.boneZones = {}

    for zoneName, bones in pairs(getConfig().BoneZones or {}) do
        for i = 1, #bones do
            woundState.boneZones[tonumber(bones[i])] = zoneName
        end
    end
end

local function getHealthPercent(ped)
    local config = getConfig()
    local minimumAliveHealth = tonumber(config.MinimumAliveHealth) or 100
    local health = GetEntityHealth(ped)
    local maxHealth = GetEntityMaxHealth(ped)
    local usableHealth = maxHealth - minimumAliveHealth

    if usableHealth <= 0 then
        return clamp((health / math.max(1, maxHealth)) * 100.0, 0.0, 100.0)
    end

    return clamp(((health - minimumAliveHealth) / usableHealth) * 100.0, 0.0, 100.0)
end

local function showWoundEvent(message)
    local subtitle = getConfig().Subtitle or {}

    woundState.eventMessage = message
    woundState.eventExpiresAt = GetGameTimer() + (tonumber(subtitle.EventDurationMs) or 2200)
end

local function syncWoundState(force)
    if not LocalPlayer or not LocalPlayer.state then
        return
    end

    local now = GetGameTimer()
    local legs = math.floor(woundState.severity.Legs + 0.5)
    local arms = math.floor(woundState.severity.Arms + 0.5)
    local chest = math.floor(woundState.severity.Chest + 0.5)
    local healing = woundState.healingUntil > now
    local snapshot = ('%s:%s:%s:%s:%s'):format(
        legs,
        arms,
        chest,
        woundState.bleeding and 1 or 0,
        healing and 1 or 0
    )

    if not force and snapshot == woundState.lastStateSnapshot then
        return
    end

    woundState.lastStateSnapshot = snapshot
    LocalPlayer.state:set('rxGunplayWounds', {
        legs = legs,
        arms = arms,
        chest = chest,
        bleeding = woundState.bleeding,
        healing = healing
    }, true)
end

local function restoreMovement()
    if movementHandlesWounds() and not woundState.movementApplied then
        return
    end

    if woundState.movementApplied and woundState.movementPed and DoesEntityExist(woundState.movementPed) then
        ResetPedMovementClipset(woundState.movementPed, 0.25)
        SetPedMoveRateOverride(woundState.movementPed, 1.0)
    end

    woundState.movementApplied = false
    woundState.movementPed = nil
end

local function resetWounds()
    restoreMovement()

    woundState.severity.Legs = 0.0
    woundState.severity.Arms = 0.0
    woundState.severity.Chest = 0.0
    woundState.healingUntil = 0
    woundState.nextHealingTickAt = 0
    woundState.bleeding = false
    woundState.nextBleedTickAt = 0
    woundState.nextTrailAt = 0
    woundState.lastTrailCoords = nil
    woundState.lastDamageAt = 0
    woundState.lastDamageBone = nil
    woundState.eventMessage = nil
    woundState.eventExpiresAt = 0
    syncWoundState(false)
end

local function isHealing()
    return woundState.healingUntil > GetGameTimer()
end

local function getArmModifiers()
    local arms = getConfig().Arms or {}
    local factor = clamp(woundState.severity.Arms / 100.0, 0.0, 1.0)

    return 1.0 + (factor * (tonumber(arms.MaxRecoilIncrease) or 0.55)),
        factor * (tonumber(arms.MaxSpreadIncrease) or 1.10)
end

local function getSeverity(zoneName)
    return woundState.severity[zoneName] or 0.0
end

local function getSeverities()
    return {
        Legs = woundState.severity.Legs,
        Arms = woundState.severity.Arms,
        Chest = woundState.severity.Chest
    }
end

RXGunplayWounds = {
    GetArmModifiers = getArmModifiers,
    GetHealthPercent = getHealthPercent,
    GetSeverity = getSeverity,
    GetSeverities = getSeverities
}

local function applyZoneWound(ped, zoneName)
    local config = getConfig()
    local severityPerHit = config.SeverityPerHit or {}
    local amount = math.max(0.0, tonumber(severityPerHit[zoneName]) or 0.0)

    if amount <= 0.0 or woundState.severity[zoneName] == nil then
        return
    end

    woundState.severity[zoneName] = clamp(woundState.severity[zoneName] + amount, 0.0, 100.0)

    if zoneName == 'Legs' then
        showWoundEvent('HERIDA EN PIERNA | MOVILIDAD REDUCIDA')
    elseif zoneName == 'Arms' then
        showWoundEvent('HERIDA EN BRAZO | CONTROL REDUCIDO')
    elseif zoneName == 'Chest' then
        local chest = config.Chest or {}
        local extraDamage = math.max(0, math.floor(tonumber(chest.ExtraDamage) or 18))
        local health = GetEntityHealth(ped)

        if extraDamage > 0 and health > 0 then
            SetEntityHealth(ped, math.max(0, health - extraDamage))
        end

        showWoundEvent('HERIDA EN PECHO | DANO GRAVE')
    end

    syncWoundState(true)
end

local function processFirearmHit(ped)
    local hasBone, bone = GetPedLastDamageBone(ped)

    ClearPedLastDamageBone(ped)
    ClearEntityLastWeaponDamage(ped)

    if not hasBone then
        return
    end

    local now = GetGameTimer()
    local duplicateWindow = math.max(0, tonumber(getConfig().DuplicateHitWindowMs) or 35)

    if bone == woundState.lastDamageBone and now - woundState.lastDamageAt <= duplicateWindow then
        return
    end

    woundState.lastDamageAt = now
    woundState.lastDamageBone = bone

    local zoneName = woundState.boneZones[bone]

    if zoneName then
        applyZoneWound(ped, zoneName)
    end
end

local function getFirearmWeaponHash(args)
    if type(args) ~= 'table' then
        return nil
    end

    local candidates = {
        tonumber(args[7]),
        tonumber(args[5])
    }

    for i = 1, #candidates do
        local weaponHash = candidates[i]

        if weaponHash and weaponHash ~= 0 and GetWeaponDamageType(weaponHash) == 3 then
            return weaponHash
        end
    end

    return nil
end

local function startBandageTreatment()
    local config = getConfig()
    local bandage = config.Bandage or {}
    local now = GetGameTimer()
    local duration = math.max(1000, tonumber(bandage.DurationMs) or 30000)
    local maxStackedDuration = math.max(duration, tonumber(bandage.MaxStackedDurationMs) or 60000)
    local remaining = math.max(0, woundState.healingUntil - now)

    woundState.healingUntil = now + math.min(maxStackedDuration, remaining + duration)
    woundState.nextHealingTickAt = now
    showWoundEvent('VENDA APLICADA | RECUPERACION PROGRESIVA')
    syncWoundState(true)
end

local function updateHealing(ped, now)
    if not isHealing() or now < woundState.nextHealingTickAt then
        return
    end

    local config = getConfig()
    local bandage = config.Bandage or {}
    local tickMs = math.max(250, tonumber(bandage.TickMs) or 1000)
    local recovery = math.max(0.0, tonumber(bandage.SeverityRecoveryPerTick) or 3.0)
    local healthPerTick = math.max(0, math.floor(tonumber(bandage.HealthPerTick) or 1))

    woundState.nextHealingTickAt = now + tickMs

    for zoneName, severity in pairs(woundState.severity) do
        woundState.severity[zoneName] = math.max(0.0, severity - recovery)
    end

    if healthPerTick > 0 then
        local health = GetEntityHealth(ped)
        local maxHealth = GetEntityMaxHealth(ped)

        if health > 0 and health < maxHealth then
            SetEntityHealth(ped, math.min(maxHealth, health + healthPerTick))
        end
    end

    syncWoundState(false)
end

local function updateBleeding(ped, now)
    local config = getConfig()
    local bleeding = config.Bleeding or {}
    local threshold = clamp(tonumber(bleeding.HealthThresholdPercent) or 35.0, 1.0, 99.0)
    local shouldBleed = getHealthPercent(ped) < threshold and not IsEntityDead(ped)

    if shouldBleed and not woundState.bleeding then
        woundState.bleeding = true
        woundState.nextBleedTickAt = now + math.max(500, tonumber(bleeding.TickMs) or 4500)
        woundState.nextTrailAt = now
        woundState.lastTrailCoords = nil
        showWoundEvent('DESANGRADO | NECESITAS ATENCION')
        syncWoundState(true)
    elseif not shouldBleed and woundState.bleeding then
        woundState.bleeding = false
        woundState.nextBleedTickAt = 0
        woundState.nextTrailAt = 0
        woundState.lastTrailCoords = nil
        showWoundEvent('DESANGRADO ESTABILIZADO')
        syncWoundState(true)
    end

    if not woundState.bleeding then
        return
    end

    if now >= woundState.nextBleedTickAt then
        local damage = math.max(1, math.floor(tonumber(bleeding.Damage) or 2))

        if isHealing() then
            local multiplier = clamp(
                tonumber((config.Bandage or {}).BleedDamageMultiplier) or 0.25,
                0.0,
                1.0
            )
            damage = math.floor(damage * multiplier)
        end

        if damage > 0 then
            SetEntityHealth(ped, math.max(0, GetEntityHealth(ped) - damage))
        end

        woundState.nextBleedTickAt = now + math.max(500, tonumber(bleeding.TickMs) or 4500)
    end

    if now >= woundState.nextTrailAt and not IsPedInAnyVehicle(ped, false) then
        local coords = GetEntityCoords(ped)
        local minDistance = math.max(0.0, tonumber(bleeding.TrailMinDistance) or 0.65)
        local movedEnough = not woundState.lastTrailCoords
            or #(coords - woundState.lastTrailCoords) >= minDistance

        if movedEnough then
            woundState.lastTrailCoords = coords
            TriggerServerEvent('rx_gunplay:server:createBloodTrail', {
                x = coords.x,
                y = coords.y,
                z = coords.z
            })
        end

        woundState.nextTrailAt = now + math.max(500, tonumber(bleeding.TrailIntervalMs) or 2500)
    end
end

local function drawWoundSubtitle()
    local subtitle = getConfig().Subtitle or {}
    local now = GetGameTimer()
    local text
    local color = '~y~'

    if woundState.eventMessage and now < woundState.eventExpiresAt then
        text = woundState.eventMessage
    elseif woundState.bleeding then
        color = '~r~'
        text = 'DESANGRADO | VIDA EN RIESGO'
    elseif isHealing() then
        color = '~g~'
        text = 'TRATAMIENTO | RECUPERANDO'
    end

    if not text then
        return false
    end

    local x = tonumber(subtitle.X) or 0.975
    local y = tonumber(subtitle.Y) or 0.695

    SetTextFont(4)
    SetTextScale(0.0, tonumber(subtitle.Scale) or 0.35)
    SetTextColour(255, 255, 255, 225)
    SetTextDropshadow(1, 0, 0, 0, 180)
    SetTextOutline()
    SetTextRightJustify(true)
    SetTextWrap(0.0, x)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(('%s%s~s~'):format(color, text))
    EndTextCommandDisplayText(x, y)
    return true
end

local function removeOldestBloodTrail()
    local oldestId
    local oldestExpiry

    for trailId, trail in pairs(woundState.bloodTrails) do
        if not oldestExpiry or trail.expiresAt < oldestExpiry then
            oldestId = trailId
            oldestExpiry = trail.expiresAt
        end
    end

    if oldestId then
        local trail = woundState.bloodTrails[oldestId]

        if trail.handle then
            RemoveDecal(trail.handle)
        end

        woundState.bloodTrails[oldestId] = nil
    end
end

local function createBloodDecal(trail)
    local bleeding = getConfig().Bleeding or {}
    local foundGround, groundZ = GetGroundZFor_3dCoord(trail.x, trail.y, trail.z + 1.0, false)
    local z = trail.z

    if foundGround then
        z = groundZ + 0.02
    else
        z = z - 0.95
    end

    local handle = AddDecal(
        math.floor(tonumber(bleeding.DecalType) or 1010),
        trail.x,
        trail.y,
        z,
        0.0,
        0.0,
        -1.0,
        0.0,
        1.0,
        0.0,
        tonumber(bleeding.Width) or 0.34,
        tonumber(bleeding.Height) or 0.34,
        0.32,
        0.0,
        0.0,
        1.0,
        -1.0,
        false,
        false,
        false
    )

    if not handle or handle == 0 then
        return false
    end

    trail.handle = handle
    return true
end

local function addBloodTrail(data)
    if type(data) ~= 'table' or woundState.bloodTrails[data.id] then
        return
    end

    local x = tonumber(data.x)
    local y = tonumber(data.y)
    local z = tonumber(data.z)

    if not x or not y or not z then
        return
    end

    local bleeding = getConfig().Bleeding or {}
    local maxActive = math.max(10, math.floor(tonumber(bleeding.MaxActiveTrails) or 120))
    local count = 0

    for _ in pairs(woundState.bloodTrails) do
        count = count + 1
    end

    if count >= maxActive then
        removeOldestBloodTrail()
    end

    local remainingMs = math.max(1000, tonumber(data.remainingMs) or 180000)
    local trail = {
        x = x,
        y = y,
        z = z,
        handle = nil,
        expiresAt = GetGameTimer() + remainingMs
    }

    woundState.bloodTrails[data.id] = trail

    local ped = PlayerPedId()
    local streamDistance = math.max(25.0, tonumber(bleeding.StreamDistance) or 180.0)

    if #(GetEntityCoords(ped) - vector3(x, y, z)) <= streamDistance then
        createBloodDecal(trail)
    end
end

rebuildBoneZones()

AddEventHandler('gameEventTriggered', function(eventName, args)
    if not getConfig().Enabled or eventName ~= 'CEventNetworkEntityDamage' then
        return
    end

    local ped = PlayerPedId()

    if args[1] ~= ped or IsEntityDead(ped) then
        return
    end

    if not getFirearmWeaponHash(args) then
        return
    end

    CreateThread(function()
        Wait(0)

        if ped == PlayerPedId() and DoesEntityExist(ped) and not IsEntityDead(ped) then
            processFirearmHit(ped)
        end
    end)
end)

AddEventHandler('ox_inventory:usedItem', function(itemName)
    local config = getConfig()
    local bandage = config.Bandage or {}

    if config.Enabled and itemName == (bandage.Item or 'bandage') then
        startBandageTreatment()
    end
end)

RegisterNetEvent('rx_gunplay:client:addBloodTrail', addBloodTrail)

RegisterNetEvent('rx_gunplay:client:syncBloodTrails', function(trails)
    if type(trails) ~= 'table' then
        return
    end

    for i = 1, #trails do
        addBloodTrail(trails[i])
    end
end)

RegisterNetEvent('esx:playerLoaded', function()
    resetWounds()
    TriggerServerEvent('rx_gunplay:server:requestBloodTrails')
end)

RegisterNetEvent('esx:onPlayerLogout', resetWounds)
AddEventHandler('playerSpawned', resetWounds)

CreateThread(function()
    Wait(2500)
    TriggerServerEvent('rx_gunplay:server:requestBloodTrails')
end)

CreateThread(function()
    local lastPed = 0

    while true do
        if getConfig().DisableVanillaHealthRegeneration ~= false then
            local playerId = PlayerId()
            local ped = PlayerPedId()

            SetPlayerHealthRechargeMultiplier(playerId, 0.0)
            SetPlayerHealthRechargeLimit(playerId, 0.0)

            if ped ~= lastPed then
                lastPed = ped
                Wait(0)
                SetPlayerHealthRechargeMultiplier(playerId, 0.0)
                SetPlayerHealthRechargeLimit(playerId, 0.0)
            end

            Wait(250)
        else
            lastPed = PlayerPedId()
            Wait(5000)
        end
    end
end)

CreateThread(function()
    while true do
        local config = getConfig()
        local sleep = 1000

        if config.Enabled then
            local ped = PlayerPedId()
            local dead = IsEntityDead(ped)

            if dead then
                if not woundState.wasDead then
                    woundState.wasDead = true
                    resetWounds()
                end
            else
                woundState.wasDead = false
                local now = GetGameTimer()

                updateHealing(ped, now)
                updateBleeding(ped, now)
                syncWoundState(false)
                sleep = (woundState.bleeding or isHealing()) and 100 or 250
            end
        else
            resetWounds()
        end

        Wait(sleep)
    end
end)

CreateThread(function()
    while true do
        local config = getConfig()
        local legSeverity = woundState.severity.Legs

        if movementHandlesWounds() then
            restoreMovement()
            Wait(1000)
        elseif config.Enabled and legSeverity > 0.0 then
            local ped = PlayerPedId()
            local legs = config.Legs or {}
            local clipset = legs.Clipset or 'move_m@injured'

            if not woundState.clipsetLoaded then
                RequestAnimSet(clipset)
                woundState.clipsetLoaded = HasAnimSetLoaded(clipset)
            end

            if woundState.clipsetLoaded and not IsEntityDead(ped) then
                if not woundState.movementApplied or woundState.movementPed ~= ped then
                    restoreMovement()
                    SetPedMovementClipset(ped, clipset, 0.25)
                    woundState.movementApplied = true
                    woundState.movementPed = ped
                end

                local factor = clamp(legSeverity / 100.0, 0.0, 1.0)
                local maxRate = clamp(tonumber(legs.MaxMoveRate) or 0.94, 0.1, 1.0)
                local minRate = clamp(tonumber(legs.MinMoveRate) or 0.68, 0.1, maxRate)
                SetPedMoveRateOverride(ped, maxRate - ((maxRate - minRate) * factor))
                Wait(0)
            else
                Wait(100)
            end
        else
            restoreMovement()
            Wait(500)
        end
    end
end)

CreateThread(function()
    while true do
        local now = GetGameTimer()
        local pedCoords = GetEntityCoords(PlayerPedId())
        local bleeding = getConfig().Bleeding or {}
        local streamDistance = math.max(25.0, tonumber(bleeding.StreamDistance) or 180.0)

        for trailId, trail in pairs(woundState.bloodTrails) do
            if now >= trail.expiresAt then
                if trail.handle then
                    RemoveDecal(trail.handle)
                end

                woundState.bloodTrails[trailId] = nil
            else
                if trail.handle and not IsDecalAlive(trail.handle) then
                    trail.handle = nil
                end

                if not trail.handle
                    and #(pedCoords - vector3(trail.x, trail.y, trail.z)) <= streamDistance
                then
                    createBloodDecal(trail)
                end
            end
        end

        Wait(1000)
    end
end)

CreateThread(function()
    while true do
        if getConfig().Enabled and drawWoundSubtitle() then
            Wait(0)
        else
            Wait(200)
        end
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then
        return
    end

    restoreMovement()

    for trailId, trail in pairs(woundState.bloodTrails) do
        if trail.handle then
            RemoveDecal(trail.handle)
        end

        woundState.bloodTrails[trailId] = nil
    end
end)

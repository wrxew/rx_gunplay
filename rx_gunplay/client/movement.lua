local movementState = {
    crouched = false,
    prone = false,
    postureBusyUntil = 0,
    lastCrouchAt = 0,
    lastProneAt = 0,
    movementClipset = nil,
    strafeClipset = nil,
    proneDict = nil,
    proneAnim = nil,
    leanLeftHeld = false,
    leanRightHeld = false,
    leanToggle = 0,
    leanOffset = 0.0,
    weight = 0.0,
    maxWeight = 0.0,
    weightPercent = 0.0,
    lastWeightNotifyAt = 0,
    nextFallCheckAt = 0,
    moveRate = 1.0,
    sprintMultiplier = 1.0,
    severeLegNotified = false,
    overrideApplied = false
}

local loadedAnimSets = {}
local loadedAnimDicts = {}

local function getConfig()
    return Config.Movement or {}
end

local function isEnabled()
    return getConfig().Enabled ~= false
end

local function clamp(value, minValue, maxValue)
    if value < minValue then
        return minValue
    elseif value > maxValue then
        return maxValue
    end

    return value
end

local function notify(message)
    if not message or message == '' then
        return
    end

    if ESX and ESX.ShowNotification then
        ESX.ShowNotification(message)
        return
    end

    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(message)
    EndTextCommandThefeedPostTicker(false, false)
end

local function getMessage(name, fallback)
    local messages = getConfig().Messages or {}
    return messages[name] or fallback
end

local function requestAnimSetOnce(name)
    if not name or name == '' then
        return false
    end

    if loadedAnimSets[name] then
        return true
    end

    RequestAnimSet(name)

    local timeout = GetGameTimer() + 600

    while not HasAnimSetLoaded(name) and GetGameTimer() < timeout do
        Wait(0)
    end

    loadedAnimSets[name] = HasAnimSetLoaded(name)
    return loadedAnimSets[name]
end

local function requestAnimDictOnce(name)
    if not name or name == '' then
        return false
    end

    if loadedAnimDicts[name] then
        return true
    end

    RequestAnimDict(name)

    local timeout = GetGameTimer() + 600

    while not HasAnimDictLoaded(name) and GetGameTimer() < timeout do
        Wait(0)
    end

    loadedAnimDicts[name] = HasAnimDictLoaded(name)
    return loadedAnimDicts[name]
end

local function resetClipsets(ped)
    if movementState.movementClipset then
        ResetPedMovementClipset(ped, 0.25)
        movementState.movementClipset = nil
    end

    if movementState.strafeClipset and type(ResetPedStrafeClipset) == 'function' then
        ResetPedStrafeClipset(ped)
        movementState.strafeClipset = nil
    end
end

local function applyClipsets(ped, movementClipset, strafeClipset)
    if movementClipset ~= movementState.movementClipset then
        if movementClipset and requestAnimSetOnce(movementClipset) then
            SetPedMovementClipset(ped, movementClipset, 0.25)
            movementState.movementClipset = movementClipset
        else
            if movementState.movementClipset then
                ResetPedMovementClipset(ped, 0.25)
            end

            movementState.movementClipset = nil
        end
    end

    if strafeClipset ~= movementState.strafeClipset then
        if strafeClipset and type(SetPedStrafeClipset) == 'function' and requestAnimSetOnce(strafeClipset) then
            SetPedStrafeClipset(ped, strafeClipset)
            movementState.strafeClipset = strafeClipset
        else
            if movementState.strafeClipset and type(ResetPedStrafeClipset) == 'function' then
                ResetPedStrafeClipset(ped)
            end

            movementState.strafeClipset = nil
        end
    end
end

local function clearProneAnimation(ped)
    if movementState.proneDict and movementState.proneAnim then
        StopAnimTask(ped, movementState.proneDict, movementState.proneAnim, 0.25)
    end

    movementState.proneDict = nil
    movementState.proneAnim = nil
end

local function cleanupMovement(ped)
    resetClipsets(ped)
    clearProneAnimation(ped)

    if movementState.overrideApplied then
        SetPedMoveRateOverride(ped, 1.0)
        SetRunSprintMultiplierForPlayer(PlayerId(), 1.0)
        movementState.overrideApplied = false
    end

    if math.abs(movementState.leanOffset) > 0.001 then
        SetGameplayCamRelativeHeading(GetGameplayCamRelativeHeading() - movementState.leanOffset)
    end

    movementState.crouched = false
    movementState.prone = false
    movementState.leanLeftHeld = false
    movementState.leanRightHeld = false
    movementState.leanToggle = 0
    movementState.leanOffset = 0.0
    movementState.moveRate = 1.0
    movementState.sprintMultiplier = 1.0
    movementState.severeLegNotified = false
end

local function isPedBusyForPosture(ped, postureConfig)
    if IsEntityDead(ped) or IsPedRagdoll(ped) then
        return true
    end

    if postureConfig.BlockInVehicle ~= false and IsPedInAnyVehicle(ped, false) then
        return true
    end

    if postureConfig.BlockWhileSwimming ~= false and (IsPedSwimming(ped) or IsPedSwimmingUnderWater(ped)) then
        return true
    end

    if postureConfig.BlockWhileFalling ~= false and (IsPedFalling(ped) or IsPedInParachuteFreeFall(ped)) then
        return true
    end

    return false
end

local function canChangePosture(ped, postureConfig, lastChangeAt, antiSpamMs)
    local now = GetGameTimer()

    if now < movementState.postureBusyUntil then
        notify(getMessage('Spam', '~y~No puedes cambiar de postura tan rapido.'))
        return false
    end

    if now - lastChangeAt < antiSpamMs then
        notify(getMessage('Spam', '~y~No puedes cambiar de postura tan rapido.'))
        return false
    end

    if isPedBusyForPosture(ped, postureConfig) then
        notify(getMessage('Blocked', '~y~No puedes usar esa postura ahora.'))
        return false
    end

    return true
end

local function setCrouched(enabled, silent)
    local config = getConfig()
    local crouch = config.Crouch or {}

    if not isEnabled() or crouch.Enabled == false then
        return
    end

    local ped = PlayerPedId()
    local antiSpamMs = math.max(0, math.floor(tonumber(crouch.AntiSpamMs) or 900))

    if enabled == movementState.crouched then
        return
    end

    if not silent and not canChangePosture(ped, crouch, movementState.lastCrouchAt, antiSpamMs) then
        return
    end

    if enabled and movementState.prone then
        notify(getMessage('Blocked', '~y~No puedes usar esa postura ahora.'))
        return
    end

    local now = GetGameTimer()

    movementState.crouched = enabled
    movementState.lastCrouchAt = now
    movementState.postureBusyUntil = now + math.max(0, math.floor(tonumber(crouch.TransitionMs) or 450))
end

local function setProne(enabled, silent)
    local config = getConfig()
    local prone = config.Prone or {}

    if not isEnabled() or prone.Enabled == false then
        return
    end

    local ped = PlayerPedId()
    local antiSpamMs = math.max(0, math.floor(tonumber(prone.AntiSpamMs) or 1500))

    if enabled == movementState.prone then
        return
    end

    if not silent and not canChangePosture(ped, prone, movementState.lastProneAt, antiSpamMs) then
        return
    end

    local now = GetGameTimer()

    movementState.prone = enabled
    movementState.crouched = false
    movementState.lastProneAt = now
    movementState.postureBusyUntil = now + math.max(
        0,
        math.floor(tonumber(enabled and prone.EnterMs or prone.ExitMs) or (enabled and 900 or 1000))
    )

    if not enabled then
        clearProneAnimation(ped)
    end
end

local function getWoundSeverity(zoneName)
    if RXGunplayWounds and RXGunplayWounds.GetSeverity then
        return tonumber(RXGunplayWounds.GetSeverity(zoneName)) or 0.0
    end

    local state = LocalPlayer and LocalPlayer.state and LocalPlayer.state.rxGunplayWounds

    if type(state) == 'table' then
        return tonumber(state[string.lower(zoneName)]) or 0.0
    end

    return 0.0
end

local function getInventoryMaxWeight()
    local weight = getConfig().Weight or {}
    local fallback = math.max(1.0, tonumber(weight.DefaultMaxWeight) or 30000.0)
    local ok, convarWeight = pcall(function()
        return GetConvarInt('inventory:weight', math.floor(fallback))
    end)

    if ok and tonumber(convarWeight) and tonumber(convarWeight) > 0 then
        return tonumber(convarWeight)
    end

    return fallback
end

local function updateWeight(weight, maxWeight)
    local currentWeight = tonumber(weight)

    if not currentWeight then
        return
    end

    movementState.weight = math.max(0.0, currentWeight)
    movementState.maxWeight = math.max(1.0, tonumber(maxWeight) or getInventoryMaxWeight())
    movementState.weightPercent = clamp((movementState.weight / movementState.maxWeight) * 100.0, 0.0, 150.0)
end

local function extractWeight(value)
    if type(value) == 'number' then
        return value
    end

    if type(value) == 'table' then
        return tonumber(value.weight)
            or tonumber(value.player)
            or tonumber(value.left)
            or tonumber(value.current)
    end

    return nil
end

local function getWeightEffect()
    local weight = getConfig().Weight or {}

    if weight.Enabled == false then
        return 1.0, 1.0, false
    end

    local levels = weight.Levels or {}
    local selected = levels[#levels]

    for i = 1, #levels do
        if movementState.weightPercent <= (tonumber(levels[i].Percent) or 100.0) then
            selected = levels[i]
            break
        end
    end

    if type(selected) ~= 'table' then
        return 1.0, 1.0, false
    end

    local notifyAt = tonumber(weight.NotifyAtPercent) or 85.0
    local notifyCooldown = math.max(1000, tonumber(weight.NotifyCooldownMs) or 15000)
    local now = GetGameTimer()

    if movementState.weightPercent >= notifyAt and now - movementState.lastWeightNotifyAt >= notifyCooldown then
        movementState.lastWeightNotifyAt = now
        notify(getMessage('HeavyWeight', '~o~Estas cargando demasiado peso. Tu movimiento se ha reducido.'))
    end

    return clamp(tonumber(selected.MoveRate) or 1.0, 0.1, 1.0),
        clamp(tonumber(selected.SprintMultiplier) or 1.0, 0.1, 1.0),
        selected.DisableJump == true
end

local function getWoundMovementEffect(ped)
    local woundMovement = getConfig().WoundMovement or {}

    if woundMovement.Enabled == false then
        return 1.0, 1.0, false, false, nil, 0.0, 0
    end

    local legsConfig = woundMovement.Legs or {}
    local chestConfig = woundMovement.Chest or {}
    local legSeverity = clamp(getWoundSeverity('Legs'), 0.0, 100.0)
    local chestSeverity = clamp(getWoundSeverity('Chest'), 0.0, 100.0)
    local moveRate = 1.0
    local sprintMultiplier = 1.0
    local disableSprint = false
    local disableJump = false
    local clipset = nil
    local fallChance = 0.0
    local fallCooldown = 0

    if legSeverity >= (tonumber(legsConfig.LightSeverity) or 25.0) then
        moveRate = math.min(moveRate, tonumber(legsConfig.LightMoveRate) or 0.90)
    end

    if legSeverity >= (tonumber(legsConfig.MediumSeverity) or 55.0) then
        moveRate = math.min(moveRate, tonumber(legsConfig.MediumMoveRate) or 0.72)
    end

    if legSeverity >= (tonumber(legsConfig.SevereSeverity) or 80.0) then
        moveRate = math.min(moveRate, tonumber(legsConfig.SevereMoveRate) or 0.55)
        fallChance = clamp(tonumber(legsConfig.FallChanceAtSevere) or 0.12, 0.0, 1.0)
        fallCooldown = math.max(500, tonumber(legsConfig.FallCooldownMs) or 1800)
    end

    if legSeverity >= (tonumber(legsConfig.DisableSprintAt) or 55.0) then
        disableSprint = true

        if not movementState.severeLegNotified and legSeverity >= (tonumber(legsConfig.SevereSeverity) or 80.0) then
            movementState.severeLegNotified = true
            notify(getMessage('LegSevere', '~r~Herida grave en pierna. No puedes correr correctamente.'))
        end
    else
        movementState.severeLegNotified = false
    end

    if legSeverity >= (tonumber(legsConfig.DisableJumpAt) or 45.0) then
        disableJump = true
    end

    if legSeverity >= (tonumber(legsConfig.ForceInjuredClipsetAt) or 35.0) then
        local woundsConfig = Config.Wounds or {}
        clipset = legsConfig.Clipset or (woundsConfig.Legs or {}).Clipset or 'move_m@injured'
    end

    if chestSeverity > 0.0 then
        local factor = clamp(chestSeverity / 100.0, 0.0, 1.0)
        local chestMoveRate = 1.0 - ((1.0 - (tonumber(chestConfig.MoveRateAtSevere) or 0.82)) * factor)
        moveRate = math.min(moveRate, chestMoveRate)

        if chestConfig.ReduceStamina ~= false then
            local chestSprint = 1.0 - ((1.0 - (tonumber(chestConfig.SprintMultiplierAtSevere) or 0.70)) * factor)
            sprintMultiplier = math.min(sprintMultiplier, chestSprint)
        end
    end

    if fallChance > 0.0 and not IsPedRagdoll(ped) and GetGameTimer() >= movementState.nextFallCheckAt then
        movementState.nextFallCheckAt = GetGameTimer() + fallCooldown

        if GetEntitySpeed(ped) > 2.4 and math.random() < fallChance then
            SetPedToRagdoll(ped, 950, 1400, 0, true, true, false)
        end
    end

    return clamp(moveRate, 0.1, 1.0),
        clamp(sprintMultiplier, 0.1, 1.0),
        disableSprint,
        disableJump,
        clipset,
        legSeverity,
        chestSeverity
end

local function getLeanDirection(ped)
    local lean = getConfig().Lean or {}

    if lean.Enabled == false then
        return 0
    end

    if lean.BlockWhileProne ~= false and movementState.prone then
        return 0
    end

    if lean.BlockInVehicle ~= false and IsPedInAnyVehicle(ped, false) then
        return 0
    end

    if lean.BlockWhileSwimming ~= false and (IsPedSwimming(ped) or IsPedSwimmingUnderWater(ped)) then
        return 0
    end

    if lean.BlockWhileFalling ~= false and (IsPedFalling(ped) or IsPedInParachuteFreeFall(ped)) then
        return 0
    end

    if lean.OnlyWithWeapon and not IsPedArmed(ped, 4) then
        return 0
    end

    if movementState.leanLeftHeld and not movementState.leanRightHeld then
        return -1
    elseif movementState.leanRightHeld and not movementState.leanLeftHeld then
        return 1
    end

    return movementState.leanToggle
end

local function updateLean(ped, dt)
    local lean = getConfig().Lean or {}
    local direction = getLeanDirection(ped)
    local maxAngle = clamp(tonumber(lean.MaxLeanAngle) or 12.0, 0.0, 25.0)
    local target = direction * maxAngle
    local transitionMs = math.max(50.0, tonumber(lean.TransitionMs) or 250.0)
    local maxDelta = (maxAngle / (transitionMs / 1000.0)) * dt
    local delta = clamp(target - movementState.leanOffset, -maxDelta, maxDelta)

    if math.abs(delta) > 0.001 then
        SetGameplayCamRelativeHeading(GetGameplayCamRelativeHeading() + delta)
        movementState.leanOffset = movementState.leanOffset + delta
    end
end

local function updateProneAnimation(ped)
    local prone = getConfig().Prone or {}
    local dict = prone.IdleDict or 'missfbi3_sniping'
    local anim = prone.IdleAnim or 'prone_dave'

    if IsControlPressed(0, 32) or IsDisabledControlPressed(0, 32) then
        dict = prone.CrawlDict or 'move_crawl'
        anim = prone.ForwardAnim or 'onfront_fwd'
    elseif IsControlPressed(0, 33) or IsDisabledControlPressed(0, 33) then
        dict = prone.CrawlDict or 'move_crawl'
        anim = prone.BackwardAnim or 'onfront_bwd'
    end

    if movementState.proneDict == dict
        and movementState.proneAnim == anim
        and IsEntityPlayingAnim(ped, dict, anim, 3)
    then
        return
    end

    if requestAnimDictOnce(dict) then
        TaskPlayAnim(ped, dict, anim, 8.0, -8.0, -1, 2, 0.0, false, false, false)
        movementState.proneDict = dict
        movementState.proneAnim = anim
    end
end

local function disableMovementControls(flags)
    if flags.disableSprint then
        DisableControlAction(0, 21, true)
    end

    if flags.disableJump then
        DisableControlAction(0, 22, true)
    end

    if flags.disableDuck then
        DisableControlAction(0, 36, true)
    end

    if flags.disableRoll then
        DisableControlAction(0, 44, true)
    end

    if flags.disableMelee then
        DisableControlAction(0, 140, true)
        DisableControlAction(0, 141, true)
        DisableControlAction(0, 142, true)
        DisableControlAction(0, 143, true)
        DisableControlAction(0, 263, true)
        DisableControlAction(0, 264, true)
    end

    if flags.disableFire then
        DisablePlayerFiring(PlayerId(), true)
        DisableControlAction(0, 24, true)
        DisableControlAction(0, 257, true)
    end
end

local function updateMovementFrame(ped, dt)
    local config = getConfig()
    local crouch = config.Crouch or {}
    local prone = config.Prone or {}
    local moveRate = 1.0
    local sprintMultiplier = 1.0
    local flags = {
        disableSprint = false,
        disableJump = false,
        disableDuck = movementState.crouched or movementState.prone,
        disableMelee = false,
        disableRoll = false,
        disableFire = false
    }
    local movementClipset = nil
    local strafeClipset = nil

    if movementState.crouched and isPedBusyForPosture(ped, crouch) then
        setCrouched(false, true)
    end

    if movementState.prone and isPedBusyForPosture(ped, prone) then
        setProne(false, true)
    end

    if movementState.crouched then
        moveRate = math.min(moveRate, tonumber(crouch.MoveRate) or 0.55)
        movementClipset = crouch.Clipset or 'move_ped_crouched'
        strafeClipset = crouch.StrafeClipset or 'move_ped_crouched_strafing'
        flags.disableSprint = flags.disableSprint or crouch.DisableSprint ~= false
        flags.disableJump = flags.disableJump or crouch.DisableJump ~= false
    end

    if movementState.prone then
        moveRate = math.min(moveRate, tonumber(prone.MoveRate) or 0.28)
        flags.disableSprint = flags.disableSprint or prone.DisableSprint ~= false
        flags.disableJump = flags.disableJump or prone.DisableJump ~= false
        flags.disableMelee = flags.disableMelee or prone.DisableMelee ~= false
        flags.disableRoll = flags.disableRoll or prone.DisableRoll ~= false
        flags.disableFire = flags.disableFire or prone.AllowFire == false
        updateProneAnimation(ped)
    else
        clearProneAnimation(ped)
    end

    local woundRate, woundSprint, woundDisableSprint, woundDisableJump, woundClipset = getWoundMovementEffect(ped)
    moveRate = math.min(moveRate, woundRate)
    sprintMultiplier = math.min(sprintMultiplier, woundSprint)
    flags.disableSprint = flags.disableSprint or woundDisableSprint
    flags.disableJump = flags.disableJump or woundDisableJump

    if not movementState.crouched and not movementState.prone then
        movementClipset = woundClipset
    end

    local weightRate, weightSprint, weightDisableJump = getWeightEffect()
    moveRate = math.min(moveRate, weightRate)
    sprintMultiplier = math.min(sprintMultiplier, weightSprint)
    flags.disableJump = flags.disableJump or weightDisableJump

    local leanDirection = getLeanDirection(ped)

    if leanDirection ~= 0 then
        local lean = config.Lean or {}
        flags.disableSprint = flags.disableSprint or lean.DisableSprint ~= false
        flags.disableJump = flags.disableJump or lean.DisableJump ~= false
    end

    local hasMovementEffect = movementState.crouched
        or movementState.prone
        or movementClipset ~= nil
        or strafeClipset ~= nil
        or moveRate < 0.999
        or sprintMultiplier < 0.999
        or flags.disableSprint
        or flags.disableJump
        or flags.disableDuck
        or flags.disableMelee
        or flags.disableRoll
        or flags.disableFire
        or leanDirection ~= 0
        or math.abs(movementState.leanOffset) > 0.001

    if not hasMovementEffect then
        resetClipsets(ped)
        clearProneAnimation(ped)

        if movementState.overrideApplied then
            SetPedMoveRateOverride(ped, 1.0)
            SetRunSprintMultiplierForPlayer(PlayerId(), 1.0)
            movementState.overrideApplied = false
        end

        movementState.moveRate = 1.0
        movementState.sprintMultiplier = 1.0
        return false
    end

    applyClipsets(ped, movementClipset, strafeClipset)
    updateLean(ped, dt)
    disableMovementControls(flags)

    movementState.moveRate = clamp(moveRate, 0.1, 1.0)
    movementState.sprintMultiplier = clamp(sprintMultiplier, 0.1, 1.0)

    if movementState.moveRate < 0.999 or movementState.sprintMultiplier < 0.999 then
        SetPedMoveRateOverride(ped, movementState.moveRate)
        SetRunSprintMultiplierForPlayer(PlayerId(), movementState.sprintMultiplier)
        movementState.overrideApplied = true
    elseif movementState.overrideApplied then
        SetPedMoveRateOverride(ped, 1.0)
        SetRunSprintMultiplierForPlayer(PlayerId(), 1.0)
        movementState.overrideApplied = false
    end

    return true
end

local function getRecoilMultiplier()
    if not isEnabled() then
        return 1.0
    end

    local config = getConfig()
    local multiplier = 1.0

    if movementState.prone then
        multiplier = multiplier * (tonumber((config.Prone or {}).RecoilMultiplier) or 0.65)
    elseif movementState.crouched then
        multiplier = multiplier * (tonumber((config.Crouch or {}).RecoilMultiplier) or 0.85)
    end

    if getLeanDirection(PlayerPedId()) ~= 0 or math.abs(movementState.leanOffset) > 0.5 then
        multiplier = multiplier * (tonumber((config.Lean or {}).RecoilMultiplier) or 0.92)
    end

    return clamp(multiplier, 0.1, 2.0)
end

RXGunplayMovement = {
    IsEnabled = isEnabled,
    IsControllingMovement = isEnabled,
    IsCrouched = function()
        return movementState.crouched
    end,
    IsProne = function()
        return movementState.prone
    end,
    GetRecoilMultiplier = getRecoilMultiplier,
    GetMoveRate = function()
        return movementState.moveRate
    end,
    GetWeightPercent = function()
        return movementState.weightPercent
    end
}

exports('GetRecoilMultiplier', getRecoilMultiplier)
exports('IsCrouched', function()
    return movementState.crouched
end)
exports('IsProne', function()
    return movementState.prone
end)
exports('GetWeightPercent', function()
    return movementState.weightPercent
end)

CreateThread(function()
    while true do
        local sleep = 500
        local ped = PlayerPedId()

        if isEnabled() and DoesEntityExist(ped) and not IsEntityDead(ped) then
            sleep = updateMovementFrame(ped, GetFrameTime()) and 0 or 250
        else
            cleanupMovement(ped)
        end

        Wait(sleep)
    end
end)

RegisterNetEvent('ox_inventory:setPlayerInventory', function(_currentDrops, _inventory, weight, player)
    local maxWeight = type(player) == 'table' and tonumber(player.maxWeight) or nil
    updateWeight(weight, maxWeight)
end)

RegisterNetEvent('ox_inventory:updateSlots', function(_items, weight)
    updateWeight(extractWeight(weight))
end)

RegisterCommand((getConfig().Crouch or {}).Command or 'crouch', function()
    local crouch = getConfig().Crouch or {}

    if isEnabled() and crouch.Enabled ~= false then
        setCrouched(not movementState.crouched, false)
    end
end, false)

RegisterKeyMapping(
    (getConfig().Crouch or {}).Command or 'crouch',
    'Agacharse tactico',
    'keyboard',
    (getConfig().Crouch or {}).DefaultKey or 'LCONTROL'
)

RegisterCommand((getConfig().Prone or {}).Command or 'prone', function()
    local prone = getConfig().Prone or {}

    if isEnabled() and prone.Enabled ~= false then
        setProne(not movementState.prone, false)
    end
end, false)

RegisterKeyMapping(
    (getConfig().Prone or {}).Command or 'prone',
    'Cuerpo a tierra',
    'keyboard',
    (getConfig().Prone or {}).DefaultKey or 'Z'
)

CreateThread(function()
    Wait(500)

    local lean = getConfig().Lean or {}

    if not isEnabled() or lean.Enabled == false then
        return
    end

    local leftCommand = lean.LeftCommand or 'leanleft'
    local rightCommand = lean.RightCommand or 'leanright'

    RegisterCommand('+' .. leftCommand, function()
        movementState.leanLeftHeld = true
        movementState.leanToggle = 0
    end, false)

    RegisterCommand('-' .. leftCommand, function()
        movementState.leanLeftHeld = false
    end, false)

    RegisterCommand('+' .. rightCommand, function()
        movementState.leanRightHeld = true
        movementState.leanToggle = 0
    end, false)

    RegisterCommand('-' .. rightCommand, function()
        movementState.leanRightHeld = false
    end, false)

    RegisterCommand(leftCommand, function()
        movementState.leanToggle = movementState.leanToggle == -1 and 0 or -1
        movementState.leanLeftHeld = false
        movementState.leanRightHeld = false
    end, false)

    RegisterCommand(rightCommand, function()
        movementState.leanToggle = movementState.leanToggle == 1 and 0 or 1
        movementState.leanLeftHeld = false
        movementState.leanRightHeld = false
    end, false)

    RegisterKeyMapping('+' .. leftCommand, 'Inclinarse izquierda', 'keyboard', lean.DefaultLeftKey or 'Q')
    RegisterKeyMapping('+' .. rightCommand, 'Inclinarse derecha', 'keyboard', lean.DefaultRightKey or 'E')
end)

AddEventHandler('esx:onPlayerLogout', function()
    cleanupMovement(PlayerPedId())
end)

AddEventHandler('playerSpawned', function()
    cleanupMovement(PlayerPedId())
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName == GetCurrentResourceName() then
        cleanupMovement(PlayerPedId())
    end
end)

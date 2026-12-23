local currentModeIndex = 1
local semiLocked = false
local lastWeapon = nil
local fireModeSubtitle = {
    message = nil,
    expiresAt = 0
}
local recoilState = {
    pitchVelocity = 0.0,
    yawVelocity = 0.0,
    pitchDebt = 0.0,
    yawDebt = 0.0,
    burstShots = 0,
    yawDirection = 1,
    lastShotAt = 0,
    pitchDirection = 1.0,
    driveBy = false
}
local reloadState = {
    active = false,
    weaponHash = nil,
    categoryName = nil,
    finishAt = 0
}
local stressState = {
    value = 0.0,
    pendingShots = {
        AUTO = 0,
        SEMI = 0
    },
    lastShotAt = 0,
    lastUpdateAt = 0,
    nextShotFailureRollAt = 0,
    shotFailureUntil = 0,
    reloadChecked = false,
    reloadBlockedUntil = 0,
    eventMessage = nil,
    eventExpiresAt = 0,
    severeInjuryActive = false
}
local stressVisualTexture = {
    dictionary = 'rx_gunplay_stress',
    name = 'vignette',
    ready = false,
    failed = false
}
local combatDamageState = {
    ped = 0,
    health = 0,
    armour = 0,
    lastEventAt = 0
}
local oxWeaponState = {
    equipped = false,
    hash = nil
}
local weaponHashCache = {}
local weaponProfileCache = {}
local clamp

local function getFireModeConfig()
    return Config.FireModes or {}
end

local function getRecoilConfig()
    return Config.Recoil or {}
end

local function getHabilityConfig()
    return Config.Hability or {}
end

local function getStressConfig()
    return Config.Stress or {}
end

local function getModes()
    local modes = getFireModeConfig().Modes

    if type(modes) ~= 'table' or #modes == 0 then
        return {
            { Name = 'AUTO', Label = 'AUTO' },
            { Name = 'SEMI', Label = 'SEMI' },
            { Name = 'SAFE', Label = 'SAFE' }
        }
    end

    return modes
end

local function getCurrentMode()
    local modes = getModes()

    if currentModeIndex > #modes then
        currentModeIndex = 1
    end

    return modes[currentModeIndex]
end

local function getCurrentModeName()
    local mode = getCurrentMode()
    return mode.Name or 'AUTO'
end

local function notify(message, duration)
    if ESX and ESX.ShowNotification then
        ESX.ShowNotification(message)
        return
    end

    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(message)
    EndTextCommandThefeedPostTicker(false, false)
end

local function showFireModeSubtitle(message)
    local subtitle = getFireModeConfig().Subtitle or {}

    fireModeSubtitle.message = message
    fireModeSubtitle.expiresAt = GetGameTimer() + (tonumber(subtitle.DurationMs) or 1800)
end

local function drawFireModeSubtitle(message)
    local subtitle = getFireModeConfig().Subtitle or {}
    local x = tonumber(subtitle.X) or 0.975
    local y = tonumber(subtitle.Y) or 0.48

    SetTextFont(4)
    SetTextScale(0.0, tonumber(subtitle.Scale) or 0.38)
    SetTextColour(255, 255, 255, 235)
    SetTextDropshadow(1, 0, 0, 0, 180)
    SetTextOutline()
    SetTextRightJustify(true)
    SetTextWrap(0.0, x)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(message)
    EndTextCommandDisplayText(x, y)
end

local function drawStressSubtitle()
    local config = getStressConfig()
    local subtitle = config.Subtitle or {}
    local maxStress = math.max(1.0, tonumber(config.MaxStress) or 100.0)
    local stressPercent = math.min(maxStress, math.max(0.0, stressState.value)) / maxStress * 100.0
    local stressText = ('%.2f'):format(stressPercent)
    local x = tonumber(subtitle.X) or 0.975
    local y = tonumber(subtitle.Y) or 0.525
    local color = '~g~'
    local level = 'BAJO'

    if stressPercent >= 75 then
        color = '~r~'
        level = 'CRITICO'
    elseif stressPercent >= 50 then
        color = '~o~'
        level = 'ALTO'
    elseif stressPercent >= 25 then
        color = '~y~'
        level = 'MODERADO'
    end

    local detail = level

    if stressState.eventMessage and GetGameTimer() < stressState.eventExpiresAt then
        detail = stressState.eventMessage
    end

    SetTextFont(4)
    SetTextScale(0.0, tonumber(subtitle.Scale) or 0.34)
    SetTextColour(255, 255, 255, 225)
    SetTextDropshadow(1, 0, 0, 0, 180)
    SetTextOutline()
    SetTextRightJustify(true)
    SetTextWrap(0.0, x)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(('%sESTRES: %s%%~s~ | %s'):format(color, stressText, detail))
    EndTextCommandDisplayText(x, y)
end

local function drawStressVisualEffects()
    local config = getStressConfig()
    local visual = config.VisualEffects or {}

    if visual.Enabled == false or not stressVisualTexture.ready then
        return
    end

    local maxStress = math.max(1.0, tonumber(config.MaxStress) or 100.0)
    local threshold = clamp(tonumber(visual.Threshold) or 20.0, 0.0, maxStress - 1.0)

    if stressState.value <= threshold then
        return
    end

    local factor = clamp((stressState.value - threshold) / (maxStress - threshold), 0.0, 1.0)
    local criticalThreshold = clamp(tonumber(visual.CriticalThreshold) or 70.0, threshold, maxStress)
    local pulse = 0.0

    if stressState.value >= criticalThreshold then
        local pulseSpeed = math.max(0.1, tonumber(visual.PulseSpeed) or 1.6)
        pulse = ((math.sin((GetGameTimer() / 1000.0) * pulseSpeed * math.pi * 2.0) + 1.0) * 0.5)
            * (tonumber(visual.PulseAlpha) or 12)
    end

    local alpha = math.floor(clamp((tonumber(visual.MaxAlpha) or 210) * factor + pulse, 0.0, 255.0))

    DrawSprite(
        stressVisualTexture.dictionary,
        stressVisualTexture.name,
        0.5,
        0.5,
        1.0,
        1.0,
        0.0,
        255,
        255,
        255,
        alpha
    )
end

local function hashWeapon(weapon)
    if type(weapon) == 'number' then
        return weapon
    end

    local weaponName = tostring(weapon)

    if not weaponHashCache[weaponName] then
        weaponHashCache[weaponName] = joaat(weaponName)
    end

    return weaponHashCache[weaponName]
end

local function mergeProfile(base, override)
    local profile = {}

    for key, value in pairs(base or {}) do
        profile[key] = value
    end

    for key, value in pairs(override or {}) do
        if key ~= 'Weapons' then
            profile[key] = value
        end
    end

    return profile
end

local function isWeaponWhitelisted(weaponHash)
    local weapons = getFireModeConfig().Weapons or {}

    if #weapons == 0 then
        return false
    end

    for i = 1, #weapons do
        if weaponHash == hashWeapon(weapons[i]) then
            return true
        end
    end

    return false
end

local function canUseFireMode(ped, weaponHash)
    local config = getFireModeConfig()

    if not config.Enabled or not weaponHash or weaponHash == joaat('WEAPON_UNARMED') then
        return false
    end

    if config.ApplyToAllFirearms ~= false and IsPedArmed(ped, 4) then
        return true
    end

    return isWeaponWhitelisted(weaponHash)
end

local function getRecoilProfile(weaponHash)
    local cached = weaponProfileCache[weaponHash]

    if cached then
        return cached.profile, cached.categoryName
    end

    local config = getRecoilConfig()
    local profile = config.Default or {}
    local groups = config.Groups or {}
    local weapons = config.Weapons or {}
    local categoryName = 'Default'

    for groupName, group in pairs(groups) do
        local groupWeapons = group.Weapons or {}
        local matched = false

        for i = 1, #groupWeapons do
            if weaponHash == hashWeapon(groupWeapons[i]) then
                profile = mergeProfile(profile, group)
                categoryName = groupName
                matched = true
                break
            end
        end

        if matched then
            break
        end
    end

    for weaponName, weaponProfile in pairs(weapons) do
        if weaponHash == hashWeapon(weaponName) then
            profile = mergeProfile(profile, weaponProfile)
            categoryName = weaponProfile.Category or categoryName
            break
        end
    end

    weaponProfileCache[weaponHash] = {
        profile = profile,
        categoryName = categoryName
    }

    return profile, categoryName
end

local function canUseRecoil(ped, weaponHash)
    local config = getRecoilConfig()

    if not config.Enabled or not weaponHash or weaponHash == joaat('WEAPON_UNARMED') then
        return false
    end

    if not IsPedArmed(ped, 4) then
        return false
    end

    if config.ApplyOnlyToFireModeWeapons == false then
        return true
    end

    return canUseFireMode(ped, weaponHash)
end

local function isAttackPressed()
    return IsControlPressed(0, 24)
        or IsControlPressed(0, 257)
        or IsDisabledControlPressed(0, 24)
        or IsDisabledControlPressed(0, 257)
end

local function blockFiring()
    DisablePlayerFiring(PlayerId(), true)
    DisableControlAction(0, 24, true)
    DisableControlAction(0, 257, true)
    DisableControlAction(0, 69, true)
    DisableControlAction(0, 70, true)
    DisableControlAction(0, 92, true)
    DisableControlAction(0, 114, true)
    DisableControlAction(0, 331, true)
end

local function resetRecoil()
    recoilState.pitchVelocity = 0.0
    recoilState.yawVelocity = 0.0
    recoilState.pitchDebt = 0.0
    recoilState.yawDebt = 0.0
    recoilState.burstShots = 0
    recoilState.lastShotAt = 0
    recoilState.pitchDirection = 1.0
    recoilState.driveBy = false
end

clamp = function(value, minValue, maxValue)
    if value < minValue then
        return minValue
    elseif value > maxValue then
        return maxValue
    end

    return value
end

local function approachZero(value, amount)
    if value > 0.0 then
        return math.max(0.0, value - amount)
    elseif value < 0.0 then
        return math.min(0.0, value + amount)
    end

    return 0.0
end

local function getStressEffectFactor()
    local config = getStressConfig()
    local maxStress = math.max(1.0, tonumber(config.MaxStress) or 100.0)
    local threshold = clamp(tonumber(config.EffectThreshold) or 35.0, 0.0, maxStress - 1.0)

    if stressState.value <= threshold then
        return 0.0
    end

    return clamp((stressState.value - threshold) / (maxStress - threshold), 0.0, 1.0)
end

local function normalizeProbability(value, fallback)
    local probability = tonumber(value)

    if probability == nil then
        probability = fallback
    end

    if probability > 1.0 then
        probability = probability / 100.0
    end

    return clamp(probability, 0.0, 1.0)
end

local function showStressEvent(message)
    local subtitle = getStressConfig().Subtitle or {}

    stressState.eventMessage = message
    stressState.eventExpiresAt = GetGameTimer() + (tonumber(subtitle.EventDurationMs) or 1200)
end

local function addCombatStress(amount, message)
    local config = getStressConfig()

    if not config.Enabled then
        return
    end

    local skillMultiplier = 1.0

    if RXGunplaySkills and RXGunplaySkills.GetStressGainMultiplier then
        skillMultiplier = RXGunplaySkills.GetStressGainMultiplier()
    end

    local gained = math.max(0.0, tonumber(amount) or 0.0) * skillMultiplier

    if gained <= 0.0 then
        return
    end

    local now = GetGameTimer()
    local maxStress = math.max(1.0, tonumber(config.MaxStress) or 100.0)

    stressState.value = clamp(stressState.value + gained, 0.0, maxStress)
    stressState.lastShotAt = now
    stressState.lastUpdateAt = now

    if message then
        showStressEvent(message)
    end
end

local function resetStressState()
    stressState.value = 0.0
    stressState.pendingShots.AUTO = 0
    stressState.pendingShots.SEMI = 0
    stressState.lastShotAt = 0
    stressState.lastUpdateAt = GetGameTimer()
    stressState.nextShotFailureRollAt = 0
    stressState.shotFailureUntil = 0
    stressState.reloadChecked = false
    stressState.reloadBlockedUntil = 0
    stressState.eventMessage = nil
    stressState.eventExpiresAt = 0
    stressState.severeInjuryActive = false
end

local function setOxCurrentWeapon(weapon)
    local weaponHash = type(weapon) == 'table' and tonumber(weapon.hash) or nil

    oxWeaponState.hash = weaponHash
    oxWeaponState.equipped = weaponHash ~= nil and weaponHash ~= joaat('WEAPON_UNARMED')
end

AddEventHandler('ox_inventory:currentWeapon', function(weapon)
    setOxCurrentWeapon(weapon)
end)

local function registerStressShot()
    local config = getStressConfig()

    if not config.Enabled then
        return
    end

    local shotsPerIncrease = math.max(1, math.floor(tonumber(config.ShotsPerStressIncrease) or 25))
    local modeName = getCurrentModeName()
    local counterName = modeName == 'SEMI' and 'SEMI' or 'AUTO'
    local modeMultipliers = config.ModeMultipliers or {}
    local modeMultiplier = math.max(0.0, tonumber(modeMultipliers[counterName]) or (counterName == 'SEMI' and 0.5 or 1.0))
    local baseIncrease = math.max(0.0, tonumber(config.StressIncreasePerBatch) or 0.75)
    local maxStress = math.max(1.0, tonumber(config.MaxStress) or 100.0)
    local now = GetGameTimer()

    stressState.pendingShots[counterName] = (stressState.pendingShots[counterName] or 0) + 1

    if stressState.pendingShots[counterName] >= shotsPerIncrease then
        local completedBatches = math.floor(stressState.pendingShots[counterName] / shotsPerIncrease)
        local skillMultiplier = 1.0

        if RXGunplaySkills and RXGunplaySkills.GetStressGainMultiplier then
            skillMultiplier = RXGunplaySkills.GetStressGainMultiplier()
        end

        local amount = completedBatches * baseIncrease * modeMultiplier * skillMultiplier

        stressState.pendingShots[counterName] = stressState.pendingShots[counterName] % shotsPerIncrease
        stressState.value = clamp(stressState.value + amount, 0.0, maxStress)
    end

    stressState.lastShotAt = now
    stressState.lastUpdateAt = now
end

local function shouldFailStressShot()
    local config = getStressConfig()
    local chance = normalizeProbability(config.ShotFailureMaxChance, 0.14) * getStressEffectFactor()

    return chance > 0.0 and math.random() < chance
end

local function shouldFailStressReload()
    local config = getStressConfig()
    local chance = normalizeProbability(config.ReloadFailureMaxChance, 0.30) * getStressEffectFactor()

    return chance > 0.0 and math.random() < chance
end

local function getSevereInjuryStressFloor(ped)
    local config = getStressConfig()
    local severeInjury = config.SevereInjury or {}

    if severeInjury.Enabled == false or IsEntityDead(ped) then
        return 0.0
    end

    local healthPercent

    if RXGunplayWounds and RXGunplayWounds.GetHealthPercent then
        healthPercent = RXGunplayWounds.GetHealthPercent(ped)
    else
        local minimumAliveHealth = tonumber((Config.Wounds or {}).MinimumAliveHealth) or 100
        local health = GetEntityHealth(ped)
        local maxHealth = GetEntityMaxHealth(ped)
        local usableHealth = maxHealth - minimumAliveHealth

        if usableHealth > 0 then
            healthPercent = ((health - minimumAliveHealth) / usableHealth) * 100.0
        else
            healthPercent = (health / math.max(1, maxHealth)) * 100.0
        end
    end

    healthPercent = clamp(tonumber(healthPercent) or 100.0, 0.0, 100.0)

    local threshold = clamp(
        tonumber(severeInjury.HealthThresholdPercent) or 40.0,
        1.0,
        100.0
    )

    if healthPercent >= threshold then
        return 0.0
    end

    local minimumStressPercent = clamp(
        tonumber(severeInjury.MinimumStressPercent) or 50.0,
        0.0,
        100.0
    )
    local maximumStressPercent = clamp(
        tonumber(severeInjury.MaximumStressPercent) or 100.0,
        minimumStressPercent,
        100.0
    )
    local injuryFactor = clamp((threshold - healthPercent) / threshold, 0.0, 1.0)
    local stressPercent = minimumStressPercent
        + ((maximumStressPercent - minimumStressPercent) * injuryFactor)
    local maxStress = math.max(1.0, tonumber(config.MaxStress) or 100.0)

    return maxStress * (stressPercent / 100.0)
end

local function updateStressRecovery(ped)
    local config = getStressConfig()
    local now = GetGameTimer()

    if stressState.lastUpdateAt <= 0 then
        stressState.lastUpdateAt = now
    end

    local dt = math.max(0.0, (now - stressState.lastUpdateAt) / 1000.0)
    stressState.lastUpdateAt = now

    local recoveryDelay = tonumber(config.RecoveryDelayMs) or 7000
    local canRecover = now - stressState.lastShotAt >= recoveryDelay
    local severeInjuryFloor = getSevereInjuryStressFloor(ped)

    if severeInjuryFloor > 0.0 then
        if not stressState.severeInjuryActive then
            stressState.severeInjuryActive = true
            showStressEvent('HERIDA GRAVE | ESTRES ELEVADO')
        end

        stressState.value = math.max(stressState.value, severeInjuryFloor)
    else
        stressState.severeInjuryActive = false
    end

    if stressState.value <= severeInjuryFloor then
        stressState.value = severeInjuryFloor

        if severeInjuryFloor <= 0.0 and canRecover then
            stressState.pendingShots.AUTO = 0
            stressState.pendingShots.SEMI = 0
        end

        return
    end

    if not canRecover then
        return
    end

    local recovery = math.max(0.0, tonumber(config.RecoveryPerSecond) or 8.0)

    if oxWeaponState.equipped then
        local equippedMultiplier = clamp(
            tonumber(config.EquippedWeaponRecoveryMultiplier) or 0.30,
            0.0,
            1.0
        )
        recovery = recovery * equippedMultiplier
    end

    stressState.value = math.max(
        severeInjuryFloor,
        stressState.value - (recovery * dt)
    )

    if stressState.value <= 0.0 and severeInjuryFloor <= 0.0 then
        stressState.pendingShots.AUTO = 0
        stressState.pendingShots.SEMI = 0
    end
end

local function getRecoilMultiplier(ped)
    local config = getRecoilConfig()
    local multipliers = config.Multipliers or {}
    local multiplier = 1.0

    if IsPlayerFreeAiming(PlayerId()) or IsControlPressed(0, 25) or IsDisabledControlPressed(0, 25) then
        multiplier = multiplier * (multipliers.Aiming or 0.72)
    else
        multiplier = multiplier * (multipliers.HipFire or 1.18)
    end

    if GetFollowPedCamViewMode() == 4 then
        multiplier = multiplier * (multipliers.FirstPerson or 0.9)
    end

    if RXGunplayMovement
        and RXGunplayMovement.IsEnabled
        and RXGunplayMovement.IsEnabled()
        and RXGunplayMovement.GetRecoilMultiplier
    then
        multiplier = multiplier * RXGunplayMovement.GetRecoilMultiplier()
    elseif IsPedDucking(ped) then
        multiplier = multiplier * (multipliers.Crouched or 0.82)
    end

    if IsPedInAnyVehicle(ped, false) then
        multiplier = multiplier * (multipliers.InVehicle or 1.22)
    elseif GetEntitySpeed(ped) > 1.4 then
        multiplier = multiplier * (multipliers.Moving or 1.12)
    end

    return multiplier
end

--[=[
Legacy category skill protocol kept inert during the global skill migration.
It can be removed physically after existing servers have completed the rollout.
local function getHabilityProgress(shots)
    local config = getHabilityConfig()
    local shotsForMaxSkill = math.max(1, tonumber(config.ShotsForMaxSkill) or tonumber(config.MaxStoredShots) or 2500)

    return clamp((tonumber(shots) or 0) / shotsForMaxSkill, 0.0, 1.0)
end

local function calculateHabilityRecoilMultiplier(shots)
    local config = getHabilityConfig()
    local recoil = config.Recoil or {}

    if not config.Enabled or recoil.Enabled == false then
        return 1.0
    end

    local maxReduction = clamp(tonumber(recoil.MaxReduction) or 0.32, 0.0, 0.85)

    return 1.0 - (maxReduction * getHabilityProgress(shots))
end

local function getHabilityReloadBonus(shots)
    local config = getHabilityConfig()
    local reload = config.Reload or {}

    if not config.Enabled or reload.Enabled == false then
        return 0.0
    end

    local maxSpeedBonus = clamp(tonumber(reload.MaxSpeedBonus) or 0.25, 0.0, 0.6)

    return maxSpeedBonus * getHabilityProgress(shots)
end

local function getHabilityPercent(shots)
    return math.floor(getHabilityProgress(shots) * 100.0)
end

local function ensureHabilityCategory(categoryName)
    categoryName = categoryName or 'Default'

    if not habilityState.categories[categoryName] then
        habilityState.categories[categoryName] = {
            shots = 0,
            lastNotifiedPercent = 0
        }
    end

    return habilityState.categories[categoryName]
end

local function applyHabilityState(data)
    data = data or {}
    local categories = data.categories or {}
    local legacyShots = tonumber(data.shots)
    local maxStoredShots = tonumber(getHabilityConfig().MaxStoredShots) or 2500

    for _, categoryConfig in ipairs(getHabilityCategories()) do
        local categoryName = categoryConfig.Name
        local categoryData = categories[categoryName]
        local confirmedShots = legacyShots
            or tonumber(type(categoryData) == 'table' and categoryData.shots or categoryData)
            or 0
        local pendingShots = tonumber(habilityState.pendingShots[categoryName]) or 0
        local category = ensureHabilityCategory(categoryName)
        local displayedShots = math.min(maxStoredShots, confirmedShots + pendingShots)

        category.shots = displayedShots
        category.lastNotifiedPercent = math.max(
            tonumber(category.lastNotifiedPercent) or 0,
            getHabilityPercent(displayedShots)
        )
    end
end

local function finishHabilityStateWaiters(success)
    local waiters = habilitySync.stateWaiters
    habilitySync.stateWaiters = {}

    for i = 1, #waiters do
        pcall(waiters[i], success)
    end
end

local function applyHabilitySession(data)
    if type(data) ~= 'table' or not data.token then
        return false
    end

    local tokenChanged = habilitySync.token ~= data.token
    local incomingSequence = math.max(0, math.floor(tonumber(data.lastSequence) or 0))
    local incomingRevision = math.max(0, math.floor(tonumber(data.revision) or 0))

    if tokenChanged then
        habilitySync.outbox = nil
        habilitySync.lastSequence = 0
        habilitySync.revision = 0
    elseif incomingSequence < habilitySync.lastSequence or incomingRevision < habilitySync.revision then
        return true
    end

    habilitySync.token = data.token
    habilitySync.lastSequence = incomingSequence
    habilitySync.revision = incomingRevision
    habilitySync.nextSequence = math.max(1, incomingSequence + 1)
    habilitySync.ready = true
    applyHabilityState(data)
    return true
end

local function requestHabilityState(callback)
    local config = getHabilityConfig()
    local now = GetGameTimer()

    if callback then
        habilitySync.stateWaiters[#habilitySync.stateWaiters + 1] = callback
    end

    if not config.Enabled then
        finishHabilityStateWaiters(false)
        return
    end

    if habilitySync.stateRequestInFlight then
        return
    end

    local retryMs = math.max(1000, tonumber(config.SyncRetryMs) or 8000)

    if not callback
        and habilitySync.stateRequestAt > 0
        and now - habilitySync.stateRequestAt < retryMs
    then
        return
    end

    habilitySync.stateRequestInFlight = true
    habilitySync.stateRequestAt = now
    habilitySync.stateRequestId = habilitySync.stateRequestId + 1

    TriggerServerEvent('rx_gunplay:server:requestHabilityState', habilitySync.stateRequestId)
end

local function subtractAcknowledgedShots(updates)
    for categoryName, amount in pairs(updates or {}) do
        local pending = math.max(0, (tonumber(habilityState.pendingShots[categoryName]) or 0) - amount)

        if pending > 0 then
            habilityState.pendingShots[categoryName] = pending
        else
            habilityState.pendingShots[categoryName] = nil
        end

        habilityState.pendingTotal = math.max(0, habilityState.pendingTotal - amount)
    end
end

local function createHabilityBatch()
    local config = getHabilityConfig()
    local maxBatch = math.max(1, math.floor(tonumber(config.MaxBatchShots) or 120))
    local maxCategoryBatch = math.max(1, math.floor(tonumber(config.MaxCategoryBatchShots) or maxBatch))
    local updates = {}
    local total = 0

    for _, categoryConfig in ipairs(getHabilityCategories()) do
        local categoryName = categoryConfig.Name
        local pending = math.floor(tonumber(habilityState.pendingShots[categoryName]) or 0)
        local amount = math.min(pending, maxCategoryBatch, maxBatch - total)

        if amount > 0 then
            updates[categoryName] = amount
            total = total + amount
        end

        if total >= maxBatch then
            break
        end
    end

    return total > 0 and updates or nil
end

local sendHabilityOutbox

local function handleHabilitySyncAck(data)
    local currentOutbox = habilitySync.outbox

    if type(data) ~= 'table'
        or not currentOutbox
        or data.requestToken ~= habilitySync.token
        or math.floor(tonumber(data.requestSequence) or 0) ~= currentOutbox.sequence
    then
        return
    end

    local status = data.status or 'unavailable'

    if status == 'accepted' or status == 'duplicate' then
        subtractAcknowledgedShots(currentOutbox.updates)
        habilitySync.outbox = nil
        habilityState.lastFlushAt = GetGameTimer()
        applyHabilitySession(data)
    elseif status == 'resync' then
        habilitySync.outbox = nil
        applyHabilitySession(data)
    elseif status == 'throttled' then
        currentOutbox.sentAt = 0
        currentOutbox.retryAt = GetGameTimer()
            + math.max(1000, math.floor(tonumber(data.retryAfterMs) or 1000))
    elseif status == 'rejected' then
        print('[rx_gunplay] El servidor rechazo un lote de habilidad; se conservara para reintento.')
        currentOutbox.sentAt = GetGameTimer()
    else
        habilitySync.ready = false
        habilitySync.outbox = nil
        requestHabilityState()
    end
end

sendHabilityOutbox = function()
    local outbox = habilitySync.outbox

    if not outbox or not habilitySync.ready or not habilitySync.token then
        return
    end

    local now = GetGameTimer()
    local retryMs = tonumber(getHabilityConfig().SyncRetryMs) or 8000

    if (outbox.retryAt or 0) > now then
        return
    end

    if outbox.sentAt > 0 and now - outbox.sentAt < math.max(2000, retryMs) then
        return
    end

    outbox.sentAt = now
    outbox.retryAt = 0

    TriggerServerEvent('rx_gunplay:server:syncHabilityShots', {
        token = habilitySync.token,
        sequence = outbox.sequence,
        updates = outbox.updates
    })
end

local function flushHabilityShots(force)
    local config = getHabilityConfig()

    if not config.Enabled or habilityState.pendingTotal <= 0 then
        return
    end

    if not habilitySync.ready then
        requestHabilityState()
        return
    end

    if habilitySync.outbox then
        sendHabilityOutbox()
        return
    end

    local now = GetGameTimer()
    local batch = math.max(1, tonumber(config.ClientShotBatch) or 12)
    local flushMs = tonumber(config.ClientShotFlushMs) or 8000

    if flushMs <= 0 then
        flushMs = 8000
    end

    if not force and habilityState.pendingTotal < batch and now - habilityState.lastFlushAt < flushMs then
        return
    end

    local updates = createHabilityBatch()

    if not updates then
        return
    end

    habilitySync.outbox = {
        sequence = habilitySync.nextSequence,
        updates = updates,
        sentAt = 0,
        retryAt = 0
    }

    sendHabilityOutbox()
end

local function flushHabilityBeforeSessionEnd(timeoutMs)
    local deadline = GetGameTimer() + math.max(250, tonumber(timeoutMs) or 2000)

    repeat
        flushHabilityShots(true)

        if habilityState.pendingTotal <= 0 then
            return true
        end

        Wait(50)
    until GetGameTimer() >= deadline

    return habilityState.pendingTotal <= 0
end

local function registerHabilityShot(categoryName)
    local config = getHabilityConfig()

    if not config.Enabled then
        return
    end

    local maxStoredShots = tonumber(config.MaxStoredShots) or 2500
    local category = ensureHabilityCategory(categoryName)
    local previousPercent = getHabilityPercent(category.shots)
    category.shots = math.min(maxStoredShots, category.shots + 1)
    habilityState.pendingShots[categoryName] = (habilityState.pendingShots[categoryName] or 0) + 1
    habilityState.pendingTotal = habilityState.pendingTotal + 1

    local currentPercent = getHabilityPercent(category.shots)
    local notifyEvery = math.max(1, tonumber(config.NotifyEveryPercent) or 5)
    local notifyPercent = currentPercent - (currentPercent % notifyEvery)

    if currentPercent > previousPercent and notifyPercent > category.lastNotifiedPercent and notifyPercent > 0 then
        category.lastNotifiedPercent = notifyPercent
        notify((config.ImprovementMessage or 'Habilidad con ~b~%s~s~ mejorada: ~g~%s%%'):format(
            getCategoryLabel(categoryName),
            notifyPercent
        ), 3000)
    end

    flushHabilityShots(false)
end

local function resetHabilityProgress()
    habilityState.categories = {}
    habilityState.pendingShots = {}
    habilityState.pendingTotal = 0
    habilityState.lastFlushAt = GetGameTimer()
end

local function resetHabilitySynchronization(clearProgress)
    habilityMenuRequestPending = false
    finishHabilityStateWaiters(false)

    habilitySync.ready = false
    habilitySync.token = nil
    habilitySync.nextSequence = 1
    habilitySync.lastSequence = 0
    habilitySync.revision = 0
    habilitySync.outbox = nil
    habilitySync.stateRequestInFlight = false
    habilitySync.stateRequestAt = 0
    habilitySync.stateRequestId = habilitySync.stateRequestId + 1

    if clearProgress then
        resetHabilityProgress()
    end
end

local openHabilityStatsMenu

RegisterNetEvent('rx_gunplay:client:habilityState', function(requestId, data)
    requestId = math.floor(tonumber(requestId) or 0)

    if requestId ~= habilitySync.stateRequestId or not habilitySync.stateRequestInFlight then
        return
    end

    habilitySync.stateRequestInFlight = false
    finishHabilityStateWaiters(applyHabilitySession(data))
end)

RegisterNetEvent('rx_gunplay:client:habilitySyncAck', handleHabilitySyncAck)

local function getHabilityStats(categoryConfig)
    local config = getHabilityConfig()
    local maxStoredShots = tonumber(config.MaxStoredShots) or 2500
    local recoil = config.Recoil or {}
    local maxRecoilReduction = clamp(tonumber(recoil.MaxReduction) or 0.30, 0.0, 0.85)
    local category = ensureHabilityCategory(categoryConfig.Name)
    local progress = getHabilityProgress(category.shots)

    return {
        label = categoryConfig.Label or categoryConfig.Name,
        shots = category.shots,
        maxShots = maxStoredShots,
        skillPercent = math.floor(progress * 100.0),
        recoilReduction = math.floor((maxRecoilReduction * progress * 100.0) + 0.5),
        reloadBonus = math.floor((getHabilityReloadBonus(category.shots) * 100.0) + 0.5)
    }
end

local function openHabilityDetailMenu(categoryConfig)
    local config = getHabilityConfig()
    local menuConfig = config.Menu or {}
    local stats = getHabilityStats(categoryConfig)
    local elements = {
        { label = ('Nivel de habilidad: %s%%'):format(stats.skillPercent), value = 'info' },
        { label = ('Disparos realizados: %s / %s'):format(stats.shots, stats.maxShots), value = 'info' },
        { label = ('Reduccion de retroceso visible: %s%%'):format(stats.recoilReduction), value = 'info' },
        { label = ('Velocidad adicional de recarga: %s%%'):format(stats.reloadBonus), value = 'info' },
        { label = 'Volver', value = 'back' }
    }

    ESX.UI.Menu.Open('default', GetCurrentResourceName(), 'gunhab_detail', {
        title = stats.label,
        align = menuConfig.Align or 'center-right',
        elements = elements
    }, function(data, menu)
        if data.current.value == 'back' then
            menu.close()
            openHabilityStatsMenu(true)
        end
    end, function(data, menu)
        menu.close()
        openHabilityStatsMenu(true)
    end)
end

openHabilityStatsMenu = function(skipSynchronization)
    local config = getHabilityConfig()
    local menuConfig = config.Menu or {}
    local elements = {}

    if not ESX or not ESX.UI or not ESX.UI.Menu then
        notify('~r~El menu ESX no esta disponible.')
        return
    end

    if skipSynchronization ~= true then
        if habilityMenuRequestPending then
            return
        end

        habilityMenuRequestPending = true
        flushHabilityShots(true)
        requestHabilityState(function()
            if not habilityMenuRequestPending then
                return
            end

            habilityMenuRequestPending = false
            openHabilityStatsMenu(true)
        end)
        return
    end

    habilityMenuRequestPending = false
    ESX.UI.Menu.Close('default', GetCurrentResourceName(), 'gunhab_main')
    ESX.UI.Menu.Close('default', GetCurrentResourceName(), 'gunhab_detail')

    for _, categoryConfig in ipairs(getHabilityCategories()) do
        local stats = getHabilityStats(categoryConfig)

        elements[#elements + 1] = {
            label = ('%s - Nivel %s%%'):format(stats.label, stats.skillPercent),
            value = categoryConfig.Name,
            category = categoryConfig
        }
    end

    ESX.UI.Menu.Open('default', GetCurrentResourceName(), 'gunhab_main', {
        title = menuConfig.Title or 'Habilidades de armas',
        align = menuConfig.Align or 'center-right',
        elements = elements
    }, function(data, menu)
        local categoryConfig = data.current.category

        if categoryConfig then
            menu.close()
            openHabilityDetailMenu(categoryConfig)
        end
    end, function(data, menu)
        menu.close()
    end)
end
--]=]

local function resetReloadState()
    reloadState.active = false
    reloadState.weaponHash = nil
    reloadState.categoryName = nil
    reloadState.finishAt = 0
end

local function getWeaponClipAmmo(ped, weaponHash)
    local success, ammo = GetAmmoInClip(ped, weaponHash)

    if type(success) == 'number' and ammo == nil then
        return true, success
    end

    return success == true, tonumber(ammo)
end

local function beginSkilledReload(ped, weaponHash)
    local config = getHabilityConfig()
    local reload = config.Reload or {}
    local _, categoryName = getRecoilProfile(weaponHash)
    local speedBonus = 0.0

    if RXGunplaySkills and RXGunplaySkills.GetReloadBonus then
        speedBonus = RXGunplaySkills.GetReloadBonus()
    end

    if not config.Enabled or reload.Enabled == false or speedBonus <= 0.0 then
        return
    end

    local hasClip, clipAmmo = getWeaponClipAmmo(ped, weaponHash)
    local maxClip = GetMaxAmmoInClip(ped, weaponHash, true)
    local totalAmmo = GetAmmoInPedWeapon(ped, weaponHash)

    if not hasClip or not clipAmmo or not maxClip or maxClip <= 0 then
        return
    end

    if clipAmmo >= math.min(maxClip, totalAmmo) then
        return
    end

    local durations = reload.BaseDurationMs or {}
    local baseDuration = tonumber(durations[categoryName]) or tonumber(durations.Default) or 2400

    reloadState.active = true
    reloadState.weaponHash = weaponHash
    reloadState.categoryName = categoryName
    reloadState.finishAt = GetGameTimer() + math.floor(baseDuration * (1.0 - speedBonus))
end

local function completeSkilledReload(ped)
    local weaponHash = reloadState.weaponHash

    if not weaponHash or GetSelectedPedWeapon(ped) ~= weaponHash then
        resetReloadState()
        return
    end

    local hasClip, clipAmmo = getWeaponClipAmmo(ped, weaponHash)
    local maxClip = GetMaxAmmoInClip(ped, weaponHash, true)
    local totalAmmo = GetAmmoInPedWeapon(ped, weaponHash)
    local targetClip = math.min(maxClip or 0, totalAmmo or 0)

    if hasClip and clipAmmo and targetClip > clipAmmo then
        ClearPedSecondaryTask(ped)
        SetAmmoInClip(ped, weaponHash, targetClip)
    end

    resetReloadState()
end

local function applyShotRecoil(ped, weaponHash)
    local config = getRecoilConfig()
    local profile = getRecoilProfile(weaponHash)
    local driveByConfig = config.DriveBy or {}
    local driveBy = driveByConfig.Enabled ~= false and IsPedInAnyVehicle(ped, false)
    local now = GetGameTimer()
    local modeName = getCurrentModeName()

    if recoilState.driveBy ~= driveBy then
        recoilState.pitchVelocity = 0.0
        recoilState.yawVelocity = 0.0
        recoilState.pitchDebt = 0.0
        recoilState.yawDebt = 0.0
        recoilState.burstShots = 0
    end

    recoilState.driveBy = driveBy
    recoilState.pitchDirection = driveBy
        and clamp(tonumber(driveByConfig.PitchDirection) or -1.0, -1.0, 1.0)
        or 1.0

    if now - recoilState.lastShotAt > (config.BurstResetMs or 280) then
        recoilState.burstShots = 0
        recoilState.yawDirection = math.random(0, 1) == 0 and -1 or 1
    end

    recoilState.burstShots = recoilState.burstShots + 1
    recoilState.lastShotAt = now

    local burstMultiplier = profile.FirstShotMultiplier or 1.0

    if recoilState.burstShots > 1 then
        local growth = modeName == 'AUTO' and (config.AutoBurstGrowth or 0.12) or ((config.AutoBurstGrowth or 0.12) * 0.45)
        burstMultiplier = burstMultiplier + ((recoilState.burstShots - 1) * growth)
    end

    burstMultiplier = math.min(burstMultiplier, config.MaxBurstMultiplier or profile.MaxBurstMultiplier or 2.15)

    local playerMultiplier = getRecoilMultiplier(ped)
    local modeMultiplier = modeName == 'SEMI' and (config.SemiRecoilMultiplier or 0.68) or 1.0
    local recoilSkillMultiplier = 1.0
    local handlingMultiplier = 1.0

    if RXGunplaySkills then
        if RXGunplaySkills.GetRecoilMultiplier then
            recoilSkillMultiplier = RXGunplaySkills.GetRecoilMultiplier()
        end

        if RXGunplaySkills.GetHandlingMultiplier then
            handlingMultiplier = RXGunplaySkills.GetHandlingMultiplier()
        end
    end

    burstMultiplier = 1.0 + ((burstMultiplier - 1.0) * handlingMultiplier)

    local woundRecoilMultiplier = 1.0
    local woundSpreadMultiplier = 0.0

    if RXGunplayWounds and RXGunplayWounds.GetArmModifiers then
        woundRecoilMultiplier, woundSpreadMultiplier = RXGunplayWounds.GetArmModifiers()
    end

    local verticalImpulse = (profile.VerticalImpulse or 0.42)
        * burstMultiplier
        * playerMultiplier
        * modeMultiplier
        * recoilSkillMultiplier
        * woundRecoilMultiplier
    local horizontalImpulse = (profile.HorizontalImpulse or 0.18)
        * burstMultiplier
        * playerMultiplier
        * modeMultiplier
        * recoilSkillMultiplier
        * handlingMultiplier
        * woundRecoilMultiplier

    if driveBy then
        verticalImpulse = verticalImpulse
            * math.max(0.0, tonumber(driveByConfig.VerticalMultiplier) or 0.75)
        horizontalImpulse = horizontalImpulse
            * math.max(0.0, tonumber(driveByConfig.HorizontalMultiplier) or 0.90)
    end

    local horizontalBias = profile.HorizontalBias or 0.0
    local yawNoise = ((math.random() * 2.0) - 1.0) * horizontalImpulse
    local woundSpread = (profile.HorizontalImpulse or 0.18)
        * woundSpreadMultiplier
        * playerMultiplier
        * modeMultiplier
    local yawKick = horizontalBias + yawNoise + (((math.random() * 2.0) - 1.0) * woundSpread)

    if woundSpread > 0.0 then
        verticalImpulse = math.max(
            0.0,
            verticalImpulse + (((math.random() * 2.0) - 1.0) * woundSpread * 0.45)
        )
    end

    if config.AlternatingYaw ~= false then
        yawKick = yawKick + (recoilState.yawDirection * horizontalImpulse * 0.55)
        recoilState.yawDirection = -recoilState.yawDirection
    end

    local kickVelocity = profile.KickVelocity or 18.0

    if driveBy then
        kickVelocity = kickVelocity
            * math.max(0.0, tonumber(driveByConfig.KickVelocityMultiplier) or 0.80)
    end

    recoilState.pitchVelocity = recoilState.pitchVelocity + (verticalImpulse * kickVelocity)
    recoilState.yawVelocity = recoilState.yawVelocity + (yawKick * kickVelocity)

    if (config.CameraShake or 0.0) > 0.0 then
        local shakeMultiplier = driveBy
            and math.max(0.0, tonumber(driveByConfig.CameraShakeMultiplier) or 0.65)
            or 1.0

        ShakeGameplayCam(
            'SMALL_EXPLOSION_SHAKE',
            (config.CameraShake or 0.035)
                * playerMultiplier
                * recoilSkillMultiplier
                * handlingMultiplier
                * shakeMultiplier
        )
    end

end

local function updateRecoil(ped, dt)
    local config = getRecoilConfig()
    local driveByConfig = config.DriveBy or {}
    local driveBy = driveByConfig.Enabled ~= false and IsPedInAnyVehicle(ped, false)

    if recoilState.driveBy ~= driveBy then
        resetRecoil()
        recoilState.driveBy = driveBy
        recoilState.pitchDirection = driveBy
            and clamp(tonumber(driveByConfig.PitchDirection) or -1.0, -1.0, 1.0)
            or 1.0
        return
    end

    local profile = getRecoilProfile(GetSelectedPedWeapon(ped))
    local damping = profile.VelocityDamping or 12.0
    local velocityFactor = math.max(0.0, 1.0 - (damping * dt))
    local pitchMove = recoilState.pitchVelocity * dt
    local yawMove = recoilState.yawVelocity * dt

    recoilState.pitchVelocity = recoilState.pitchVelocity * velocityFactor
    recoilState.yawVelocity = recoilState.yawVelocity * velocityFactor

    if math.abs(pitchMove) > 0.0001 then
        local maxPitchDebt = profile.MaxPitchDebt or 7.5

        if recoilState.driveBy then
            maxPitchDebt = math.min(
                maxPitchDebt,
                math.max(0.1, tonumber(driveByConfig.MaxPitchDebt) or 2.75)
            )
        end

        local allowedPitch = clamp(recoilState.pitchDebt + pitchMove, -maxPitchDebt, maxPitchDebt) - recoilState.pitchDebt

        SetGameplayCamRelativePitch(
            GetGameplayCamRelativePitch() + (allowedPitch * recoilState.pitchDirection),
            1.0
        )
        recoilState.pitchDebt = recoilState.pitchDebt + allowedPitch
    end

    if math.abs(yawMove) > 0.0001 then
        local maxYawDebt = profile.MaxYawDebt or 3.5

        if recoilState.driveBy then
            maxYawDebt = math.min(
                maxYawDebt,
                math.max(0.1, tonumber(driveByConfig.MaxYawDebt) or 2.0)
            )
        end

        local allowedYaw = clamp(recoilState.yawDebt + yawMove, -maxYawDebt, maxYawDebt) - recoilState.yawDebt

        SetGameplayCamRelativeHeading(GetGameplayCamRelativeHeading() + allowedYaw)
        recoilState.yawDebt = recoilState.yawDebt + allowedYaw
    end

    local now = GetGameTimer()

    if now - recoilState.lastShotAt > (config.RecoveryDelayMs or 70) then
        local returnSpeed = profile.ReturnSpeed or 9.5

        if getCurrentModeName() == 'SEMI' then
            returnSpeed = returnSpeed * (config.SemiRecoveryMultiplier or 1.35)
        end

        if recoilState.driveBy then
            returnSpeed = returnSpeed
                * math.max(0.0, tonumber(driveByConfig.ReturnSpeedMultiplier) or 1.20)
        end

        local pitchReturn = math.min(math.abs(recoilState.pitchDebt), returnSpeed * dt)
        local yawReturn = math.min(math.abs(recoilState.yawDebt), returnSpeed * 0.55 * dt)
        local pitchSign = recoilState.pitchDebt >= 0.0 and 1.0 or -1.0
        local yawSign = recoilState.yawDebt >= 0.0 and 1.0 or -1.0

        if pitchReturn > 0.0001 then
            SetGameplayCamRelativePitch(
                GetGameplayCamRelativePitch()
                    - (pitchReturn * pitchSign * recoilState.pitchDirection),
                1.0
            )
            recoilState.pitchDebt = approachZero(recoilState.pitchDebt, pitchReturn)
        end

        if yawReturn > 0.0001 then
            SetGameplayCamRelativeHeading(GetGameplayCamRelativeHeading() - (yawReturn * yawSign))
            recoilState.yawDebt = approachZero(recoilState.yawDebt, yawReturn)
        end
    end
end

local function cycleFireMode()
    local config = getFireModeConfig()

    if not config.Enabled then
        return
    end

    local ped = PlayerPedId()
    local weaponHash = GetSelectedPedWeapon(ped)
    local messages = config.Messages or {}

    if not IsPedArmed(ped, 4) or weaponHash == joaat('WEAPON_UNARMED') then
        notify(messages.NoWeapon or '~y~Equipa un arma de fuego para cambiar el modo.')
        return
    end

    if not canUseFireMode(ped, weaponHash) then
        notify(messages.Unsupported or '~y~Esta arma no tiene selector de disparo.')
        return
    end

    local modes = getModes()
    currentModeIndex = currentModeIndex + 1

    if currentModeIndex > #modes then
        currentModeIndex = 1
    end

    semiLocked = false

    local mode = getCurrentMode()
    showFireModeSubtitle((messages.Changed or 'Modo de disparo: ~b~%s'):format(mode.Label or mode.Name or 'AUTO'))
end

CreateThread(function()
    local config = getFireModeConfig()

    if not config.Enabled then
        return
    end

    RegisterCommand(config.Command or 'firemode', cycleFireMode, false)
    RegisterKeyMapping(config.Command or 'firemode', 'Cambiar modo de disparo', 'keyboard', config.DefaultKey or 'J')
end)

CreateThread(function()
    local visual = getStressConfig().VisualEffects or {}

    if visual.Enabled == false then
        return
    end

    local txd = CreateRuntimeTxd(stressVisualTexture.dictionary)
    local texture = CreateRuntimeTextureFromImage(
        txd,
        stressVisualTexture.name,
        visual.Texture or 'assets/stress_vignette.png'
    )

    stressVisualTexture.ready = texture ~= nil and texture ~= 0
    stressVisualTexture.failed = not stressVisualTexture.ready

    if stressVisualTexture.failed then
        print('[rx_gunplay] No se pudo cargar la textura visual de estres.')
    end
end)

CreateThread(function()
    while true do
        local drewSubtitle = false

        if fireModeSubtitle.message and GetGameTimer() < fireModeSubtitle.expiresAt then
            drawFireModeSubtitle(fireModeSubtitle.message)
            drewSubtitle = true
        else
            fireModeSubtitle.message = nil
        end

        local stressConfig = getStressConfig()
        local stressSubtitle = stressConfig.Subtitle or {}
        local visual = stressConfig.VisualEffects or {}
        local visualThreshold = tonumber(visual.Threshold) or 20.0

        if stressConfig.Enabled and stressState.value >= (tonumber(stressSubtitle.MinVisibleStress) or 1.0) then
            drawStressSubtitle()
            drewSubtitle = true
        end

        if stressConfig.Enabled and visual.Enabled ~= false and stressState.value > visualThreshold then
            drawStressVisualEffects()
            drewSubtitle = true
        end

        if drewSubtitle then
            Wait(0)
        else
            Wait(200)
        end
    end
end)

CreateThread(function()
    while true do
        local config = getStressConfig()
        local sleep = 500

        if config.Enabled then
            local now = GetGameTimer()
            local ped = PlayerPedId()

            if IsEntityDead(ped) then
                resetStressState()
            end

            updateStressRecovery(ped)

            if stressState.value > 0.0 then
                sleep = 50
            end

            if now < stressState.reloadBlockedUntil then
                DisableControlAction(0, 45, true)
                sleep = 0
            end

            if getStressEffectFactor() > 0.0
                and IsPedArmed(ped, 4)
                and not IsEntityDead(ped)
                and getCurrentModeName() ~= 'SAFE'
            then
                sleep = 0

                if now < stressState.shotFailureUntil then
                    blockFiring()
                elseif isAttackPressed() and now >= stressState.nextShotFailureRollAt then
                    stressState.nextShotFailureRollAt = now + (tonumber(config.ShotFailureRollMs) or 120)

                    if shouldFailStressShot() then
                        stressState.shotFailureUntil = now + (tonumber(config.ShotFailureDurationMs) or 140)
                        showStressEvent('TIRO FALLIDO')
                        blockFiring()
                    end
                elseif not isAttackPressed() then
                    stressState.nextShotFailureRollAt = now
                end
            end
        else
            resetStressState()
        end

        Wait(sleep)
    end
end)

RegisterNetEvent('esx:playerLoaded', function()
    resetStressState()
    setOxCurrentWeapon(nil)
    combatDamageState.ped = 0
    combatDamageState.health = 0
    combatDamageState.armour = 0
    combatDamageState.lastEventAt = 0
end)

RegisterNetEvent('esx:onPlayerLogout', function()
    resetRecoil()
    resetReloadState()
    resetStressState()
    setOxCurrentWeapon(nil)
    combatDamageState.ped = 0
    combatDamageState.health = 0
    combatDamageState.armour = 0
    combatDamageState.lastEventAt = 0
end)

RegisterNetEvent('rx_gunplay:client:addCombatStress', function(amount, message)
    addCombatStress(amount, message)
end)

CreateThread(function()
    Wait(1500)

    local success, currentWeapon = pcall(function()
        return exports.ox_inventory:getCurrentWeapon()
    end)

    if success then
        setOxCurrentWeapon(currentWeapon)
    end
end)

CreateThread(function()
    while true do
        local sleep = 250
        local config = getFireModeConfig()

        if config.Enabled then
            local ped = PlayerPedId()
            local weaponHash = GetSelectedPedWeapon(ped)

            if weaponHash ~= lastWeapon then
                semiLocked = false
                resetRecoil()
                lastWeapon = weaponHash
            end

            if canUseFireMode(ped, weaponHash) then
                sleep = 0

                local mode = getCurrentMode()
                local modeName = mode.Name or 'AUTO'

                if modeName == 'SAFE' then
                    blockFiring()
                    semiLocked = isAttackPressed()
                elseif modeName == 'SEMI' then
                    if semiLocked then
                        blockFiring()

                        if not isAttackPressed() then
                            semiLocked = false
                        end
                    elseif IsPedShooting(ped) then
                        semiLocked = true
                    end
                else
                    semiLocked = false
                end
            else
                semiLocked = false
            end
        end

        Wait(sleep)
    end
end)

CreateThread(function()
    while true do
        local ped = PlayerPedId()
        local health = GetEntityHealth(ped)
        local armour = GetPedArmour(ped)

        if ped ~= combatDamageState.ped then
            combatDamageState.ped = ped
            combatDamageState.health = health
            combatDamageState.armour = armour
            combatDamageState.lastEventAt = 0
        elseif not IsEntityDead(ped)
            and (health < combatDamageState.health or armour < combatDamageState.armour)
        then
            local now = GetGameTimer()
            local combatStress = getHabilityConfig().CombatStress or {}
            local cooldown = math.max(0, tonumber(combatStress.DamageEventCooldownMs) or 200)

            if now - combatDamageState.lastEventAt >= cooldown then
                local healthDamage = math.max(0, combatDamageState.health - health)
                local armourDamage = math.max(0, combatDamageState.armour - armour)
                local damage = healthDamage + armourDamage
                local amount = (tonumber(combatStress.DamageBaseAmount) or 5.0)
                    + (damage * (tonumber(combatStress.DamagePerHealthPoint) or 0.45))

                combatDamageState.lastEventAt = now
                addCombatStress(amount, 'DANO RECIBIDO')

                if RXGunplaySkills and RXGunplaySkills.ReportAction then
                    RXGunplaySkills.ReportAction('damage', 1)
                end
            end

            combatDamageState.health = health
            combatDamageState.armour = armour
        else
            combatDamageState.health = health
            combatDamageState.armour = armour
        end

        Wait(100)
    end
end)

CreateThread(function()
    while true do
        local habilityConfig = getHabilityConfig()
        local reload = habilityConfig.Reload or {}
        local stressConfig = getStressConfig()
        local sleep = 250

        if (habilityConfig.Enabled and reload.Enabled ~= false) or stressConfig.Enabled then
            local ped = PlayerPedId()
            local weaponHash = GetSelectedPedWeapon(ped)

            if IsPedArmed(ped, 4) and not IsEntityDead(ped) then
                sleep = 25
                local now = GetGameTimer()
                local isReloading = IsPedReloading(ped)

                if now < stressState.reloadBlockedUntil then
                    DisableControlAction(0, 45, true)

                    if isReloading then
                        ClearPedSecondaryTask(ped)
                    end
                elseif isReloading then
                    if not stressState.reloadChecked then
                        stressState.reloadChecked = true

                        if RXGunplaySkills and RXGunplaySkills.ReportAction then
                            RXGunplaySkills.ReportAction('reload', 1)
                        end

                        if stressConfig.Enabled and shouldFailStressReload() then
                            stressState.reloadBlockedUntil = now + (tonumber(stressConfig.ReloadBlockMs) or 900)
                            showStressEvent('RECARGA FALLIDA')
                            ClearPedSecondaryTask(ped)
                            resetReloadState()
                        elseif habilityConfig.Enabled and reload.Enabled ~= false then
                            beginSkilledReload(ped, weaponHash)
                        end
                    elseif reloadState.active then
                        if weaponHash ~= reloadState.weaponHash then
                            resetReloadState()
                        elseif now >= reloadState.finishAt then
                            completeSkilledReload(ped)
                        end
                    end
                else
                    stressState.reloadChecked = false

                    if reloadState.active then
                        resetReloadState()
                    end
                end
            else
                stressState.reloadChecked = false
                resetReloadState()
            end
        else
            stressState.reloadChecked = false
            resetReloadState()
            sleep = 1000
        end

        Wait(sleep)
    end
end)

CreateThread(function()
    while true do
        local recoilConfig = getRecoilConfig()
        local stressConfig = getStressConfig()
        local habilityConfig = getHabilityConfig()
        local sleep = 250
        local ped = PlayerPedId()
        local weaponHash = GetSelectedPedWeapon(ped)
        local armed = IsPedArmed(ped, 4) and weaponHash ~= joaat('WEAPON_UNARMED')
        local modeAllowsFiring = getCurrentModeName() ~= 'SAFE'
        local tracksShots = stressConfig.Enabled or habilityConfig.Enabled

        if armed and (recoilConfig.Enabled or tracksShots) then
            sleep = recoilConfig.TickMs or 0
            local isShooting = IsPedShooting(ped)

            if isShooting and modeAllowsFiring then
                registerStressShot()

                if RXGunplaySkills and RXGunplaySkills.ReportShot then
                    RXGunplaySkills.ReportShot()
                end
            end

            if recoilConfig.Enabled and canUseRecoil(ped, weaponHash) and modeAllowsFiring then
                if isShooting then
                    applyShotRecoil(ped, weaponHash)
                end

                updateRecoil(ped, GetFrameTime())
            elseif math.abs(recoilState.pitchDebt) > 0.001 or math.abs(recoilState.yawDebt) > 0.001 then
                updateRecoil(ped, GetFrameTime())
            else
                resetRecoil()
            end
        else
            resetRecoil()
        end

        Wait(sleep)
    end
end)

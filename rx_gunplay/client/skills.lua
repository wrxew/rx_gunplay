local skillState = {
    ready = false,
    identifier = nil,
    revision = 0,
    playtimeSeconds = 0,
    skills = {
        recoil = 0.0,
        reload = 0.0,
        handling = 0.0,
        stress = 0.0
    },
    requestId = 0,
    requestInFlight = false,
    requestAt = 0,
    pendingMenu = false,
    pendingShots = 0,
    lastShotFlushAt = 0
}

local skillDefinitions = {
    {
        key = 'recoil',
        label = 'Control de retroceso',
        description = 'Reduce el retroceso vertical y horizontal.'
    },
    {
        key = 'reload',
        label = 'Velocidad de recarga',
        description = 'Reduce el tiempo necesario para recargar.'
    },
    {
        key = 'handling',
        label = 'Manejo general',
        description = 'Mejora la estabilidad y el control lateral.'
    },
    {
        key = 'stress',
        label = 'Control del estres',
        description = 'Reduce el estres recibido durante el combate.'
    }
}

local function getConfig()
    return Config.Hability or {}
end

local function clamp(value, minimum, maximum)
    value = tonumber(value) or minimum

    if value < minimum then
        return minimum
    elseif value > maximum then
        return maximum
    end

    return value
end

local function notify(message)
    if ESX and ESX.ShowNotification then
        ESX.ShowNotification(message)
        return
    end

    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(message)
    EndTextCommandThefeedPostTicker(false, false)
end

local function getSkill(skillName)
    return clamp(skillState.skills[skillName], 0.0, tonumber(getConfig().MaxSkill) or 100.0)
end

local function getProgress(skillName)
    local maxSkill = math.max(1.0, tonumber(getConfig().MaxSkill) or 100.0)
    return clamp(getSkill(skillName) / maxSkill, 0.0, 1.0)
end

local function resetLocalState(clearPendingShots)
    skillState.ready = false
    skillState.identifier = nil
    skillState.revision = 0
    skillState.playtimeSeconds = 0
    skillState.requestId = skillState.requestId + 1
    skillState.requestInFlight = false
    skillState.pendingMenu = false

    for i = 1, #skillDefinitions do
        skillState.skills[skillDefinitions[i].key] = 0.0
    end

    if clearPendingShots then
        skillState.pendingShots = 0
        skillState.lastShotFlushAt = GetGameTimer()
    end
end

local function requestState()
    if not getConfig().Enabled or skillState.requestInFlight then
        return
    end

    skillState.requestId = skillState.requestId + 1
    skillState.requestInFlight = true
    skillState.requestAt = GetGameTimer()
    TriggerServerEvent('rx_gunplay:server:requestSkillState', skillState.requestId)
end

local function reportAction(actionName, amount)
    if getConfig().Enabled then
        TriggerServerEvent(
            'rx_gunplay:server:reportSkillActivity',
            actionName,
            math.max(1, math.floor(tonumber(amount) or 1))
        )
    end
end

local function flushShots()
    if skillState.pendingShots <= 0 then
        return
    end

    local amount = skillState.pendingShots
    skillState.pendingShots = 0
    skillState.lastShotFlushAt = GetGameTimer()
    reportAction('shot', amount)
end

local function getEffectText(skillName)
    local config = getConfig()
    local progress = getProgress(skillName)

    if skillName == 'recoil' then
        local reduction = clamp(tonumber((config.Recoil or {}).MaxReduction) or 0.35, 0.0, 0.75)
        return ('Reduccion actual de recoil: %s%%'):format(math.floor(reduction * progress * 100.0 + 0.5))
    elseif skillName == 'reload' then
        local bonus = clamp(tonumber((config.Reload or {}).MaxSpeedBonus) or 0.25, 0.0, 0.60)
        return ('Velocidad adicional de recarga: %s%%'):format(math.floor(bonus * progress * 100.0 + 0.5))
    elseif skillName == 'handling' then
        local reduction = clamp(tonumber((config.Handling or {}).MaxInstabilityReduction) or 0.25, 0.0, 0.65)
        return ('Reduccion de inestabilidad: %s%%'):format(math.floor(reduction * progress * 100.0 + 0.5))
    end

    local reduction = clamp(tonumber((config.StressControl or {}).MaxGainReduction) or 0.45, 0.0, 0.80)
    return ('Reduccion de estres recibido: %s%%'):format(math.floor(reduction * progress * 100.0 + 0.5))
end

local openSkillsMenu

local function openSkillDetail(definition)
    local menuConfig = getConfig().Menu or {}
    local value = getSkill(definition.key)
    local elements = {
        {
            label = ('Nivel actual: %.2f / %.0f'):format(value, tonumber(getConfig().MaxSkill) or 100.0),
            value = 'info'
        },
        {
            label = definition.description,
            value = 'info'
        },
        {
            label = getEffectText(definition.key),
            value = 'info'
        },
        {
            label = 'Volver',
            value = 'back'
        }
    }

    ESX.UI.Menu.Open('default', GetCurrentResourceName(), 'gunhab_detail', {
        title = definition.label,
        align = menuConfig.Align or 'center-right',
        elements = elements
    }, function(data, menu)
        if data.current.value == 'back' then
            menu.close()
            openSkillsMenu()
        end
    end, function(_, menu)
        menu.close()
        openSkillsMenu()
    end)
end

openSkillsMenu = function()
    if not ESX or not ESX.UI or not ESX.UI.Menu then
        notify('~r~El menu ESX no esta disponible.')
        return
    end

    if not skillState.ready then
        skillState.pendingMenu = true
        requestState()
        return
    end

    local config = getConfig()
    local menuConfig = config.Menu or {}
    local elements = {}

    ESX.UI.Menu.Close('default', GetCurrentResourceName(), 'gunhab_main')
    ESX.UI.Menu.Close('default', GetCurrentResourceName(), 'gunhab_detail')

    for i = 1, #skillDefinitions do
        local definition = skillDefinitions[i]

        elements[#elements + 1] = {
            label = ('%s - %.2f%%'):format(definition.label, getProgress(definition.key) * 100.0),
            value = definition.key,
            definition = definition
        }
    end

    local character = skillState.identifier and skillState.identifier:match('^(char%d+)') or 'personaje'

    ESX.UI.Menu.Open('default', GetCurrentResourceName(), 'gunhab_main', {
        title = ('%s - %s'):format(menuConfig.Title or 'Habilidades de armas', character),
        align = menuConfig.Align or 'center-right',
        elements = elements
    }, function(data, menu)
        if data.current.definition then
            menu.close()
            openSkillDetail(data.current.definition)
        end
    end, function(_, menu)
        menu.close()
    end)
end

RXGunplaySkills = {
    GetValue = getSkill,
    GetProgress = getProgress,
    GetRecoilMultiplier = function()
        local config = getConfig()
        local recoil = config.Recoil or {}

        if not config.Enabled or recoil.Enabled == false then
            return 1.0
        end

        local reduction = clamp(tonumber(recoil.MaxReduction) or 0.35, 0.0, 0.75)
        return 1.0 - (reduction * getProgress('recoil'))
    end,
    GetReloadBonus = function()
        local config = getConfig()
        local reload = config.Reload or {}

        if not config.Enabled or reload.Enabled == false then
            return 0.0
        end

        local bonus = clamp(tonumber(reload.MaxSpeedBonus) or 0.25, 0.0, 0.60)
        return bonus * getProgress('reload')
    end,
    GetHandlingMultiplier = function()
        local config = getConfig()
        local handling = config.Handling or {}

        if not config.Enabled or handling.Enabled == false then
            return 1.0
        end

        local reduction = clamp(
            tonumber(handling.MaxInstabilityReduction) or 0.25,
            0.0,
            0.65
        )
        return 1.0 - (reduction * getProgress('handling'))
    end,
    GetStressGainMultiplier = function()
        local config = getConfig()
        local stressControl = config.StressControl or {}

        if not config.Enabled or stressControl.Enabled == false then
            return 1.0
        end

        local reduction = clamp(
            tonumber(stressControl.MaxGainReduction) or 0.45,
            0.0,
            0.80
        )
        return 1.0 - (reduction * getProgress('stress'))
    end,
    ReportAction = reportAction,
    ReportShot = function()
        skillState.pendingShots = skillState.pendingShots + 1

        local batch = math.max(1, math.floor(tonumber(getConfig().ClientShotBatch) or 12))

        if skillState.pendingShots >= batch then
            flushShots()
        end
    end,
    OpenMenu = openSkillsMenu
}

RegisterNetEvent('rx_gunplay:client:skillState', function(requestId, data)
    if type(data) ~= 'table' or type(data.skills) ~= 'table' then
        return
    end

    requestId = math.floor(tonumber(requestId) or 0)

    if requestId > 0 and requestId ~= skillState.requestId then
        return
    end

    local incomingRevision = math.max(0, math.floor(tonumber(data.revision) or 0))

    if data.identifier == skillState.identifier and incomingRevision < skillState.revision then
        return
    end

    skillState.ready = data.status ~= 'unavailable'
    skillState.identifier = data.identifier
    skillState.revision = incomingRevision
    skillState.playtimeSeconds = math.max(0, math.floor(tonumber(data.playtimeSeconds) or 0))

    for i = 1, #skillDefinitions do
        local skillName = skillDefinitions[i].key
        skillState.skills[skillName] = clamp(
            data.skills[skillName],
            0.0,
            tonumber(getConfig().MaxSkill) or 100.0
        )
    end

    skillState.requestInFlight = false

    if skillState.pendingMenu and skillState.ready then
        skillState.pendingMenu = false
        openSkillsMenu()
    end
end)

RegisterNetEvent('esx:playerLoaded', function()
    resetLocalState(true)
    Wait(1200)
    requestState()
end)

RegisterNetEvent('esx:onPlayerLogout', function()
    flushShots()
    resetLocalState(true)
end)

CreateThread(function()
    Wait(2500)
    requestState()

    while true do
        local config = getConfig()
        local now = GetGameTimer()
        local requestTimeout = math.max(3000, tonumber(config.SyncRequestTimeoutMs) or 10000)

        if skillState.requestInFlight and now - skillState.requestAt >= requestTimeout then
            skillState.requestInFlight = false
        end

        if now - skillState.lastShotFlushAt >= math.max(2000, tonumber(config.ClientShotFlushMs) or 8000) then
            flushShots()
        end

        if not skillState.ready then
            requestState()
        end

        Wait(math.max(1000, tonumber(config.ClientSyncTickMs) or 5000))
    end
end)

CreateThread(function()
    local config = getConfig()

    if config.Enabled then
        RegisterCommand(config.Command or 'gunhab', openSkillsMenu, false)
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName == GetCurrentResourceName() then
        flushShots()
    end
end)

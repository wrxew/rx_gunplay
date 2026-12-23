local ESX = exports['es_extended']:getSharedObject()

local resourceName = GetCurrentResourceName()
local records = {}
local sessions = {}
local deathReports = {}
local actionLimits = {}
local storageReady = false
local storageDirty = false
local lastStoredJson = nil
local storageSchemaVersion = math.max(
    1,
    math.floor(tonumber((Config.Hability or {}).StorageSchemaVersion) or 2)
)
local skillPrecisionMultiplier = 10000

local skillKeys = {
    'recoil',
    'reload',
    'handling',
    'stress'
}

local function getConfig()
    return Config.Hability or {}
end

local function getStoragePath(configKey, fallback)
    local path = tostring(getConfig()[configKey] or fallback)

    if path == ''
        or path:find('..', 1, true)
        or not path:match('^[%w%._/%-]+$')
    then
        return fallback
    end

    return path
end

local function getStorageFile()
    return getStoragePath('File', 'data/hability.json')
end

local function getBackupFile()
    return getStoragePath('BackupFile', 'data/hability.backup.json')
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

local function roundSkill(value)
    return math.floor((value * skillPrecisionMultiplier) + 0.5) / skillPrecisionMultiplier
end

local function isCharacterIdentifier(identifier)
    return type(identifier) == 'string'
        and identifier:match('^char%d+:[^:]+$') ~= nil
end

local function getCharacterIdentifier(source, expectedPlayer)
    local xPlayer = expectedPlayer or ESX.GetPlayerFromId(source)
    local identifier = xPlayer and xPlayer.identifier

    if isCharacterIdentifier(identifier) then
        return identifier, xPlayer
    end

    return nil, xPlayer
end

local function createDefaultSkills()
    return {
        recoil = 0.0,
        reload = 0.0,
        handling = 0.0,
        stress = 0.0
    }
end

local function createDefaultRecord()
    local now = os.time()

    return {
        skills = createDefaultSkills(),
        playtimeSeconds = 0,
        revision = 0,
        createdAt = now,
        updatedAt = now
    }
end

local function normalizeRecord(record)
    local maxSkill = math.max(1.0, tonumber(getConfig().MaxSkill) or 100.0)
    local sourceSkills = type(record) == 'table' and record.skills or nil
    local normalized = createDefaultRecord()

    if type(sourceSkills) ~= 'table' then
        return normalized
    end

    for _, skillName in ipairs(skillKeys) do
        normalized.skills[skillName] = roundSkill(
            clamp(sourceSkills[skillName], 0.0, maxSkill)
        )
    end

    if type(record) == 'table' then
        normalized.playtimeSeconds = math.max(
            0,
            math.floor(tonumber(record.playtimeSeconds) or 0)
        )
        normalized.revision = math.max(0, math.floor(tonumber(record.revision) or 0))
        normalized.createdAt = math.max(0, math.floor(tonumber(record.createdAt) or os.time()))
        normalized.updatedAt = math.max(0, math.floor(tonumber(record.updatedAt) or os.time()))
    end

    return normalized
end

local function decodeStorage(raw)
    if type(raw) ~= 'string' or raw == '' then
        return {}, true
    end

    local success, decoded = pcall(json.decode, raw)

    if not success or type(decoded) ~= 'table' then
        return nil, false
    end

    local decodedRecords = {}

    if type(decoded.characters) == 'table' then
        for key, character in pairs(decoded.characters) do
            local identifier = type(character) == 'table'
                and (character.identifier or key)
                or nil

            if isCharacterIdentifier(identifier) then
                local progress = type(character.progress) == 'table' and character.progress or {}
                local timestamps = type(character.timestamps) == 'table' and character.timestamps or {}

                decodedRecords[identifier] = normalizeRecord({
                    skills = character.skills,
                    playtimeSeconds = progress.playtimeSeconds,
                    revision = progress.revision,
                    createdAt = timestamps.createdAt,
                    updatedAt = timestamps.updatedAt
                })
            end
        end

        return decodedRecords, tonumber(decoded.schemaVersion) ~= storageSchemaVersion
    end

    for identifier, record in pairs(decoded) do
        if isCharacterIdentifier(identifier) and type(record) == 'table' then
            decodedRecords[identifier] = normalizeRecord(record)
        end
    end

    return decodedRecords, true
end

local function buildStorageDocument()
    local identifiers = {}

    for identifier in pairs(records) do
        if isCharacterIdentifier(identifier) then
            identifiers[#identifiers + 1] = identifier
        end
    end

    table.sort(identifiers)

    local characters = {}

    for i = 1, #identifiers do
        local identifier = identifiers[i]
        local record = normalizeRecord(records[identifier])

        records[identifier] = record
        characters[i] = {
            identifier = identifier,
            slot = tonumber(identifier:match('^char(%d+):')),
            skills = {
                recoil = record.skills.recoil,
                reload = record.skills.reload,
                handling = record.skills.handling,
                stress = record.skills.stress
            },
            progress = {
                playtimeSeconds = record.playtimeSeconds,
                revision = record.revision
            },
            timestamps = {
                createdAt = record.createdAt,
                updatedAt = record.updatedAt
            }
        }
    end

    return {
        schemaVersion = storageSchemaVersion,
        metadata = {
            resource = resourceName,
            updatedAt = os.time(),
            characterCount = #characters
        },
        characters = characters
    }
end

local function writeResourceFile(path, contents)
    local success, result = pcall(SaveResourceFile, resourceName, path, contents, -1)
    return success and result ~= false
end

local function saveStorage(force)
    if not storageReady or (not storageDirty and not force) then
        return true
    end

    local success, encoded = pcall(json.encode, buildStorageDocument(), { indent = true })

    if not success or type(encoded) ~= 'string' then
        print(('[rx_gunplay] No se pudo codificar %s.'):format(getStorageFile()))
        return false
    end

    if lastStoredJson and lastStoredJson ~= encoded then
        writeResourceFile(getBackupFile(), lastStoredJson)
    end

    if not writeResourceFile(getStorageFile(), encoded) then
        print(('[rx_gunplay] No se pudo guardar %s.'):format(getStorageFile()))
        return false
    end

    lastStoredJson = encoded
    storageDirty = false
    return true
end

local function loadStorage()
    local primaryRaw = LoadResourceFile(resourceName, getStorageFile())
    local loadedRecords, needsMigration = decodeStorage(primaryRaw)

    if loadedRecords then
        records = loadedRecords
        lastStoredJson = primaryRaw
        storageReady = true

        if needsMigration then
            storageDirty = true
            saveStorage(true)
            print(('[rx_gunplay] %s fue migrado al esquema v%s.')
                :format(getStorageFile(), storageSchemaVersion))
        end

        return
    end

    local backupRaw = LoadResourceFile(resourceName, getBackupFile())
    loadedRecords = decodeStorage(backupRaw)

    if loadedRecords then
        records = loadedRecords
        lastStoredJson = backupRaw
        storageReady = true
        storageDirty = true
        saveStorage(true)
        print(('[rx_gunplay] %s se recupero desde su respaldo.'):format(getStorageFile()))
        return
    end

    if type(primaryRaw) == 'string' and primaryRaw ~= '' then
        local corruptFile = ('data/hability.corrupt.%s.json'):format(os.time())
        writeResourceFile(corruptFile, primaryRaw)
        print(('[rx_gunplay] JSON invalido respaldado en %s.'):format(corruptFile))
    end

    records = {}
    storageReady = true
    storageDirty = true
    saveStorage(true)
end

local function ensureCharacterRecord(identifier, reset)
    if not storageReady or not isCharacterIdentifier(identifier) then
        return nil
    end

    local existing = records[identifier]

    if reset or type(existing) ~= 'table' then
        records[identifier] = createDefaultRecord()
        storageDirty = true
        return records[identifier]
    end

    local canonical = normalizeRecord(existing)
    records[identifier] = canonical

    if type(existing.skills) ~= 'table'
        or existing.playtimeSeconds == nil
        or existing.revision == nil
    then
        storageDirty = true
    end

    return canonical
end

local function deleteCharacterRecord(identifier)
    if not storageReady or not isCharacterIdentifier(identifier) then
        return false
    end

    if records[identifier] ~= nil then
        records[identifier] = nil
        storageDirty = true
    end

    return true
end

local function saveSession(session)
    if not storageReady or not session or not session.dirty then
        return true
    end

    records[session.identifier] = {
        skills = {
            recoil = roundSkill(session.skills.recoil),
            reload = roundSkill(session.skills.reload),
            handling = roundSkill(session.skills.handling),
            stress = roundSkill(session.skills.stress)
        },
        playtimeSeconds = session.playtimeSeconds,
        revision = session.revision,
        createdAt = session.createdAt,
        updatedAt = os.time()
    }
    session.dirty = false
    storageDirty = true
    return true
end

local function createSession(source, xPlayer)
    local identifier = getCharacterIdentifier(source, xPlayer)

    if not identifier then
        sessions[source] = nil
        return nil
    end

    local record = ensureCharacterRecord(identifier, false)

    if not record or getCharacterIdentifier(source) ~= identifier then
        return nil
    end

    local session = {
        identifier = identifier,
        skills = {
            recoil = record.skills.recoil,
            reload = record.skills.reload,
            handling = record.skills.handling,
            stress = record.skills.stress
        },
        playtimeSeconds = record.playtimeSeconds,
        revision = record.revision,
        createdAt = record.createdAt,
        lastProgressAt = os.time(),
        dirty = false
    }

    sessions[source] = session
    actionLimits[source] = nil
    return session
end

local function getSession(source)
    local session = sessions[source]
    local identifier, xPlayer = getCharacterIdentifier(source)

    if not identifier then
        sessions[source] = nil
        return nil
    end

    if not session or session.identifier ~= identifier then
        return createSession(source, xPlayer)
    end

    return session
end

local function buildState(session, status)
    if not session then
        return {
            status = status or 'unavailable',
            skills = createDefaultSkills()
        }
    end

    return {
        status = status or 'ready',
        identifier = session.identifier,
        revision = session.revision,
        playtimeSeconds = session.playtimeSeconds,
        skills = {
            recoil = session.skills.recoil,
            reload = session.skills.reload,
            handling = session.skills.handling,
            stress = session.skills.stress
        }
    }
end

local function pushState(source, session, status, requestId)
    TriggerClientEvent(
        'rx_gunplay:client:skillState',
        source,
        requestId or 0,
        buildState(session, status)
    )
end

local function applySkillGains(session, gains)
    if not session or type(gains) ~= 'table' then
        return false
    end

    local maxSkill = math.max(1.0, tonumber(getConfig().MaxSkill) or 100.0)
    local changed = false

    for _, skillName in ipairs(skillKeys) do
        local gain = math.max(0.0, tonumber(gains[skillName]) or 0.0)

        if gain > 0.0 then
            local previous = session.skills[skillName]
            local current = clamp(previous + gain, 0.0, maxSkill)

            if current ~= previous then
                session.skills[skillName] = current
                changed = true
            end
        end
    end

    if changed then
        session.revision = session.revision + 1
        session.dirty = true
    end

    return changed
end

local function applyTimedProgress(session, elapsedSeconds)
    local config = getConfig()

    if not config.Enabled then
        return false
    end

    local rates = config.TimeProgressPerMinute or {}
    local seconds = math.max(0, math.floor(tonumber(elapsedSeconds) or 0))

    if seconds <= 0 then
        return false
    end

    local minutes = seconds / 60.0

    session.playtimeSeconds = session.playtimeSeconds + seconds
    session.dirty = true

    return applySkillGains(session, {
        recoil = (tonumber(rates.Recoil) or 0.02) * minutes,
        reload = (tonumber(rates.Reload) or 0.018) * minutes,
        handling = (tonumber(rates.Handling) or 0.02) * minutes,
        stress = (tonumber(rates.Stress) or 0.015) * minutes
    })
end

local function reserveAction(source, actionName, amount)
    local limits = getConfig().ActionLimitsPerMinute or {}
    local limit = math.max(0, math.floor(tonumber(limits[actionName]) or 0))

    if limit <= 0 then
        return false
    end

    local now = os.time()
    local state = actionLimits[source]

    if not state or now - state.startedAt >= 60 then
        state = {
            startedAt = now,
            counts = {}
        }
        actionLimits[source] = state
    end

    local used = tonumber(state.counts[actionName]) or 0
    local accepted = math.min(math.max(0, amount), math.max(0, limit - used))

    if accepted <= 0 then
        return false
    end

    state.counts[actionName] = used + accepted
    return accepted
end

local function getActionGains(actionName, amount)
    local action = (getConfig().ActionGains or {})[actionName]

    if type(action) ~= 'table' then
        return nil
    end

    return {
        recoil = (tonumber(action.Recoil) or 0.0) * amount,
        reload = (tonumber(action.Reload) or 0.0) * amount,
        handling = (tonumber(action.Handling) or 0.0) * amount,
        stress = (tonumber(action.Stress) or 0.0) * amount
    }
end

local function resetSkillsForSource(targetSource)
    local session = getSession(targetSource)

    if not session then
        return false
    end

    session.skills = createDefaultSkills()
    session.playtimeSeconds = 0
    session.revision = session.revision + 1
    session.createdAt = os.time()
    session.dirty = true
    saveSession(session)
    saveStorage(true)
    pushState(targetSource, session, 'reset')
    return true
end

local function maximizeSkillsForSource(targetSource)
    local session = getSession(targetSource)

    if not session then
        return false
    end

    local maxSkill = math.max(1.0, tonumber(getConfig().MaxSkill) or 100.0)

    session.skills = {
        recoil = maxSkill,
        reload = maxSkill,
        handling = maxSkill,
        stress = maxSkill
    }
    session.revision = session.revision + 1
    session.dirty = true

    saveSession(session)
    saveStorage(true)
    pushState(targetSource, session, 'maxed')
    return true
end

local function closeSession(source, persistNow)
    local session = sessions[source]

    if session then
        local now = os.time()
        local elapsed = math.max(0, now - session.lastProgressAt)

        session.lastProgressAt = now
        applyTimedProgress(session, elapsed)
        saveSession(session)
    end

    sessions[source] = nil
    actionLimits[source] = nil
    deathReports[source] = nil

    if persistNow then
        saveStorage(true)
    end
end

loadStorage()

RegisterNetEvent('esx_multicharacter:DeleteCharacter', function(charId)
    local source = source
    local numericCharId = tonumber(charId)

    if ESX.GetPlayerFromId(source)
        or not numericCharId
        or numericCharId % 1 ~= 0
        or numericCharId < 1
        or numericCharId > 99
    then
        return
    end

    local baseIdentifier = ESX.GetIdentifier(source)

    if type(baseIdentifier) ~= 'string' or baseIdentifier == '' then
        return
    end

    local identifier = ('char%d:%s'):format(numericCharId, baseIdentifier)

    if deleteCharacterRecord(identifier) then
        saveStorage(true)
    end
end)

RegisterNetEvent('rx_gunplay:server:requestSkillState', function(requestId)
    local source = source
    requestId = math.max(0, math.floor(tonumber(requestId) or 0))

    local session = storageReady and getSession(source) or nil
    pushState(source, session, session and 'ready' or 'unavailable', requestId)
end)

RegisterNetEvent('rx_gunplay:server:reportSkillActivity', function(actionName, requestedAmount)
    local source = source

    if not getConfig().Enabled or type(actionName) ~= 'string' then
        return
    end

    local session = getSession(source)

    if not session then
        return
    end

    local amount = math.max(1, math.floor(tonumber(requestedAmount) or 1))
    local accepted = reserveAction(source, actionName, amount)

    if accepted and applySkillGains(session, getActionGains(actionName, accepted)) then
        pushState(source, session, 'updated')
    end
end)

RegisterNetEvent('esx:onPlayerDeath', function(data)
    local victimSource = source

    if type(data) ~= 'table' or data.killedByPlayer ~= true then
        return
    end

    local killerSource = math.floor(tonumber(data.killerServerId) or 0)

    if killerSource <= 0
        or killerSource == victimSource
        or not ESX.GetPlayerFromId(killerSource)
    then
        return
    end

    local now = os.time()

    if now - (deathReports[victimSource] or 0) < 10 then
        return
    end

    local victimPed = GetPlayerPed(victimSource)
    local killerPed = GetPlayerPed(killerSource)

    if victimPed <= 0 or killerPed <= 0 or GetEntityHealth(victimPed) > 0 then
        return
    end

    local actualDistance = #(GetEntityCoords(victimPed) - GetEntityCoords(killerPed))
    local reportedDistance = tonumber(data.distance)

    if reportedDistance and math.abs(actualDistance - reportedDistance) > 30.0 then
        return
    end

    deathReports[victimSource] = now

    local session = getSession(killerSource)
    local accepted = reserveAction(killerSource, 'kill', 1)

    if session and accepted and applySkillGains(session, getActionGains('kill', accepted)) then
        pushState(killerSource, session, 'updated')
    end

    local combatStress = getConfig().CombatStress or {}

    TriggerClientEvent(
        'rx_gunplay:client:addCombatStress',
        killerSource,
        tonumber(combatStress.KillAmount) or 24.0,
        'BAJA CONFIRMADA'
    )
end)

ESX.RegisterCommand(
    getConfig().AdminResetCommand or 'resgunhab',
    'admin',
    function(xPlayer, args, showError)
        local targetPlayer = args.playerId

        if not targetPlayer or not targetPlayer.source then
            return showError('El jugador indicado no esta conectado.')
        end

        if not resetSkillsForSource(targetPlayer.source) then
            return showError('El jugador no tiene un personaje charN activo.')
        end

        xPlayer.showNotification('Habilidades del personaje reiniciadas.', 'success')
        targetPlayer.showNotification('Un administrador reinicio las habilidades de tu personaje.', 'info')
    end,
    false,
    {
        help = 'Reinicia las habilidades del personaje activo.',
        validate = true,
        arguments = {
            {
                name = 'playerId',
                help = 'ID del jugador conectado',
                type = 'player'
            }
        }
    }
)

ESX.RegisterCommand(
    getConfig().AdminMaxCommand or 'habmax',
    'admin',
    function(xPlayer, _, showError)
        if not maximizeSkillsForSource(xPlayer.source) then
            return showError('No tienes un personaje charN activo.')
        end

        xPlayer.showNotification(
            'Habilidades del personaje establecidas al maximo.',
            'success'
        )
    end,
    false,
    {
        help = 'Establece al maximo las habilidades de tu personaje activo.',
        validate = true,
        arguments = {}
    }
)

AddEventHandler('esx:playerLoaded', function(playerId, xPlayer, isNew)
    local identifier = getCharacterIdentifier(playerId, xPlayer)

    if not identifier then
        return
    end

    closeSession(playerId, false)

    if isNew == true then
        ensureCharacterRecord(identifier, true)
        saveStorage(true)
    else
        ensureCharacterRecord(identifier, false)
    end

    local session = createSession(playerId, xPlayer)

    if session then
        pushState(playerId, session, 'ready')
    end
end)

AddEventHandler('esx:playerLogout', function(playerId)
    closeSession(playerId, true)
end)

AddEventHandler('playerDropped', function()
    closeSession(source, true)
end)

CreateThread(function()
    Wait(0)

    for _, playerId in pairs(ESX.GetPlayers()) do
        local session = getSession(playerId)

        if session then
            pushState(playerId, session, 'ready')
        end
    end

    while true do
        local intervalMs = math.max(10000, tonumber(getConfig().ProgressIntervalMs) or 60000)

        Wait(intervalMs)

        local now = os.time()

        for source, session in pairs(sessions) do
            local identifier = getCharacterIdentifier(source)

            if identifier == session.identifier then
                local elapsed = math.max(0, now - session.lastProgressAt)
                session.lastProgressAt = now

                if elapsed > 0 then
                    applyTimedProgress(session, elapsed)
                    saveSession(session)
                    pushState(source, session, 'progress')
                end
            else
                saveSession(session)
                sessions[source] = nil
                actionLimits[source] = nil
                deathReports[source] = nil
            end
        end

        saveStorage(false)
    end
end)

AddEventHandler('onResourceStop', function(stoppedResource)
    if stoppedResource ~= resourceName then
        return
    end

    local now = os.time()

    for _, session in pairs(sessions) do
        local elapsed = math.max(0, now - session.lastProgressAt)
        session.lastProgressAt = now
        applyTimedProgress(session, elapsed)
        saveSession(session)
    end

    saveStorage(true)
end)

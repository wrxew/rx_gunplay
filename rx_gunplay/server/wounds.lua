local bloodTrails = {}
local playerTrailRate = {}
local nextBloodTrailId = 0

local function getConfig()
    return Config.Wounds or {}
end

local function isFiniteNumber(value)
    return type(value) == 'number'
        and value == value
        and value ~= math.huge
        and value ~= -math.huge
end

local function getHealthPercent(ped)
    local config = getConfig()
    local minimumAliveHealth = tonumber(config.MinimumAliveHealth) or 100
    local healthOk, health = pcall(GetEntityHealth, ped)

    if not healthOk or type(health) ~= 'number' then
        return nil
    end

    local maxHealth = 200

    if type(GetEntityMaxHealth) == 'function' then
        local maxHealthOk, entityMaxHealth = pcall(GetEntityMaxHealth, ped)

        if maxHealthOk and type(entityMaxHealth) == 'number' and entityMaxHealth > 0 then
            maxHealth = entityMaxHealth
        end
    end

    local usableHealth = maxHealth - minimumAliveHealth

    if usableHealth <= 0 then
        return (health / math.max(1, maxHealth)) * 100.0
    end

    return ((health - minimumAliveHealth) / usableHealth) * 100.0
end

local function buildActiveTrails()
    local now = GetGameTimer()
    local active = {}

    for trailId, trail in pairs(bloodTrails) do
        local remainingMs = trail.expiresAt - now

        if remainingMs > 0 then
            active[#active + 1] = {
                id = trailId,
                x = trail.x,
                y = trail.y,
                z = trail.z,
                remainingMs = remainingMs
            }
        else
            bloodTrails[trailId] = nil
        end
    end

    return active
end

local function enforceTrailLimit(maxActive)
    local count = 0
    local oldestId
    local oldestExpiry

    for trailId, trail in pairs(bloodTrails) do
        count = count + 1

        if not oldestExpiry or trail.expiresAt < oldestExpiry then
            oldestId = trailId
            oldestExpiry = trail.expiresAt
        end
    end

    if count >= maxActive and oldestId then
        bloodTrails[oldestId] = nil
    end
end

RegisterNetEvent('rx_gunplay:server:createBloodTrail', function(payload)
    local source = source
    local config = getConfig()
    local bleeding = config.Bleeding or {}

    if not config.Enabled or type(payload) ~= 'table' then
        return
    end

    local x = tonumber(payload.x)
    local y = tonumber(payload.y)
    local z = tonumber(payload.z)

    if not isFiniteNumber(x) or not isFiniteNumber(y) or not isFiniteNumber(z) then
        return
    end

    local now = GetGameTimer()
    local minInterval = math.max(500, tonumber(bleeding.ServerMinTrailIntervalMs) or 1200)

    if now - (playerTrailRate[source] or 0) < minInterval then
        return
    end

    local ped = GetPlayerPed(source)

    if not ped or ped <= 0 or not DoesEntityExist(ped) then
        return
    end

    local threshold = math.max(1.0, math.min(99.0, tonumber(bleeding.HealthThresholdPercent) or 35.0))
    local healthPercent = getHealthPercent(ped)

    if not healthPercent or healthPercent <= 0.0 or healthPercent >= threshold + 5.0 then
        return
    end

    local playerCoords = GetEntityCoords(ped)
    local trailCoords = vector3(x, y, z)
    local maxDistance = math.max(1.0, tonumber(bleeding.MaxServerDistance) or 5.0)

    if #(playerCoords - trailCoords) > maxDistance then
        return
    end

    playerTrailRate[source] = now
    nextBloodTrailId = nextBloodTrailId + 1

    enforceTrailLimit(math.max(10, math.floor(tonumber(bleeding.MaxActiveTrails) or 120)))

    local trailId = ('%s:%s:%s'):format(source, now, nextBloodTrailId)
    local lifetimeMs = math.max(5000, tonumber(bleeding.TrailLifetimeMs) or 180000)
    local trail = {
        x = x,
        y = y,
        z = z,
        expiresAt = now + lifetimeMs
    }

    bloodTrails[trailId] = trail

    TriggerClientEvent('rx_gunplay:client:addBloodTrail', -1, {
        id = trailId,
        x = trail.x,
        y = trail.y,
        z = trail.z,
        remainingMs = lifetimeMs
    })
end)

RegisterNetEvent('rx_gunplay:server:requestBloodTrails', function()
    if getConfig().Enabled then
        TriggerClientEvent('rx_gunplay:client:syncBloodTrails', source, buildActiveTrails())
    end
end)

AddEventHandler('playerDropped', function()
    playerTrailRate[source] = nil
end)

CreateThread(function()
    while true do
        Wait(30000)
        buildActiveTrails()
    end
end)

--[[ KD Tortur - version checker. Koma Development | komadev.dk
     Hardcoded on purpose (not in config). Notices: server console + admins' F8 console. ]]
local URL = 'https://raw.githubusercontent.com/OnkelKoma/KD-Tortur/main/version.json'
local ENABLED = true
local REMINDER_HOURS = 6

local RES = GetCurrentResourceName()
local current = GetResourceMetadata(RES, 'version', 0) or '0.0.0'
local latest, warned = nil, false

local function parse(v)
    local out = {}
    for n in tostring(v or ''):gmatch('%d+') do out[#out + 1] = tonumber(n) end
    return out
end
local function newer(a, b)
    local x, y = parse(a), parse(b)
    for i = 1, math.max(#x, #y) do
        local p, q = x[i] or 0, y[i] or 0
        if p ~= q then return p > q end
    end
    return false
end

local function isAdmin(src)
    return IsPlayerAceAllowed(src, 'command') or IsPlayerAceAllowed(src, 'kd_tortur.admin')
end

local function notifyAdmin(src)
    if not latest or not isAdmin(src) then return end
    TriggerClientEvent('kd_tortur:client:version', src, { current = current, latest = latest.version, changelog = latest.changelog })
end

local function check()
    PerformHttpRequest(URL, function(status, body)
        if status ~= 200 or type(body) ~= 'string' then
            if not warned then
                warned = true
                print(('^3[kd_tortur] Could not check for updates (HTTP %s). The script works normally.^7'):format(tostring(status)))
            end
            return
        end
        local ok, data = pcall(json.decode, body)
        if not ok or type(data) ~= 'table' or not data.version then return end
        if newer(data.version, current) then
            local isNew = not latest or latest.version ~= tostring(data.version)
            latest = { version = tostring(data.version), changelog = type(data.changelog) == 'table' and data.changelog or {} }
            print(('^3[kd_tortur] New version available: ^2%s^3 (you run ^1%s^3) - komadev.dk^7'):format(latest.version, current))
            if isNew then for _, id in ipairs(GetPlayers()) do notifyAdmin(tonumber(id)) end end
        else
            latest = nil
        end
    end, 'GET', '', { ['User-Agent'] = 'kd_tortur-versioncheck' })
end

AddEventHandler('playerJoining', function()
    local src = source
    if latest then SetTimeout(20000, function() if GetPlayerName(src) then notifyAdmin(src) end end) end
end)

CreateThread(function()
    Wait(3000)
    print(('^2[kd_tortur]^7 v%s - Koma Development - komadev.dk - discord.gg/komadev'):format(current))
    if not ENABLED then return end
    check()
    while true do
        Wait(REMINDER_HOURS * 3600000)
        check()
    end
end)

exports('GetVersion', function() return current, latest and latest.version or nil end)

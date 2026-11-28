--[[
    Framework bridge (open file): ESX (es_extended), QBCore (qb-core), Qbox (qbx_core).
    The rest of the script only talks to the functions here.
]]

Bridge = {}

local function started(res) return GetResourceState(res) == 'started' end

local FW, ESX, QBCore

local function detect()
    if Config.Framework ~= 'auto' then return Config.Framework end
    if started('qbx_core') then return 'qbx' end
    if started('qb-core') then return 'qb' end
    if started('es_extended') then return 'esx' end
end

function Bridge.init()
    local timeout = GetGameTimer() + 15000
    repeat
        FW = detect()
        if not FW then Wait(250) end
    until FW or GetGameTimer() > timeout
    if FW == 'esx' then
        ESX = exports.es_extended:getSharedObject()
    elseif FW == 'qb' then
        QBCore = exports['qb-core']:GetCoreObject()
    end
    return FW ~= nil
end

function Bridge.name() return FW or 'none' end

local function qbPlayer(src)
    if FW == 'qbx' then return exports.qbx_core:GetPlayer(src) end
    return QBCore and QBCore.Functions.GetPlayer(src)
end

-- { identifier, name, job, grade, group } or nil while the character isn't loaded
function Bridge.player(src)
    if FW == 'esx' then
        local x = ESX and ESX.GetPlayerFromId(src)
        if not x then return nil end
        local job = x.job or {}
        return {
            identifier = x.identifier,
            name = x.getName and x.getName() or nil,
            job = job.name, grade = tonumber(job.grade) or 0,
            group = x.getGroup and x.getGroup() or nil,
        }
    elseif FW == 'qb' or FW == 'qbx' then
        local p = qbPlayer(src)
        local d = p and p.PlayerData
        if not d then return nil end
        local job = d.job or {}
        local grade = type(job.grade) == 'table' and job.grade.level or job.grade
        local ci = d.charinfo or {}
        return {
            identifier = d.citizenid,
            name = ci.firstname and (ci.firstname .. ' ' .. (ci.lastname or '')) or nil,
            job = job.name, grade = tonumber(grade) or 0,
            handcuffed = d.metadata and d.metadata.ishandcuffed == true,
        }
    end
end

function Bridge.isAdmin(src)
    if FW == 'esx' then
        local p = Bridge.player(src)
        return p ~= nil and Config.AdminGroups[p.group or ''] == true
    elseif FW == 'qb' then
        for group in pairs(Config.AdminGroups) do
            if QBCore.Functions.HasPermission(src, group) then return true end
        end
    end
    -- Qbox (and QB) admins are aces: add_ace group.admin admin allow
    for group in pairs(Config.AdminGroups) do
        if IsPlayerAceAllowed(src, group) then return true end
    end
    return false
end

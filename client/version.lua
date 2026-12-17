-- Update notice in the F8 console for admins (sent by server/version.lua)
RegisterNetEvent('kd_tortur:client:version', function(v)
    if type(v) ~= 'table' then return end
    print(('^2[KD Tortur]^7 New version ^2%s^7 is out (server runs ^1%s^7) - komadev.dk'):format(tostring(v.latest), tostring(v.current)))
    for i, line in ipairs(v.changelog or {}) do
        if i > 6 then break end
        print('^7  - ' .. tostring(line))
    end
end)

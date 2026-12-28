local http = require("http")
local has_cache, cache = pcall(require, "vfox.cache")

-- mise and older vfox releases can use the same lists without a disk cache.
return function(name)
    local store
    if has_cache and RUNTIME.pluginDirPath then
        store = cache.new(RUNTIME.pluginDirPath .. "/.mongo-versions.cache")
    end
    local body = store and store.get(name)
    if not body then
        local url = "https://fastly.jsdelivr.net/gh/yeshan333/vfox-mongo@main/assets/" .. name .. "_versions.txt"
        local resp, err = http.get({ url = url })
        if err or not resp then
            return nil, "Failed to fetch " .. name .. " versions: " .. tostring(err)
        end
        if resp.status_code ~= 200 then
            return nil, "Failed to fetch " .. name .. " versions: HTTP " .. resp.status_code
        end
        body = resp.body
        if not body:match("%d+%.%d+%.%d+") then
            return nil, "Empty or invalid " .. name .. " version list"
        end
        if store then
            store.set(name, body, 3600)
        end
    end
    local versions = {}
    for version in body:gmatch("[^\r\n]+") do
        table.insert(versions, version)
    end
    return versions
end

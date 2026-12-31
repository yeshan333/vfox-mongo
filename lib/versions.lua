local http = require("http")
local has_cache, cache = pcall(require, "vfox.cache")
local files = {
    linux = "assets/linux_versions.txt",
    darwin = "assets/darwin_versions.txt",
    windows = "assets/windows_versions.txt",
    production = "lib/mongo_production_versions.txt",
    mongosh = "assets/mongosh_versions.txt",
    mongosh_checksums = "lib/mongosh_checksums.txt",
}

local function matching_entries(body, parse)
    local entries = {}
    if type(body) == "string" then
        for line in body:gmatch("[^\r\n]+") do
            local entry = parse(line)
            if entry then
                table.insert(entries, entry)
            end
        end
    end
    return entries
end

local function bundled_entries(filename, parse)
    local file = RUNTIME.pluginDirPath and io.open(RUNTIME.pluginDirPath .. "/" .. filename, "r")
    if not file then
        return nil
    end
    local contents = file:read("*a")
    file:close()
    local entries = matching_entries(contents, parse)
    return #entries > 0 and entries or nil
end

-- mise and older vfox releases can use the same lists without a disk cache.
return function(name, parse)
    local filename = assert(files[name], "Unsupported MongoDB list")
    -- A refresh can add new releases, but must not replace a bundled digest.
    if name == "mongosh_checksums" then
        local pinned = bundled_entries(filename, parse)
        if pinned then
            return pinned
        end
    end
    local store
    if has_cache and RUNTIME.pluginDirPath then
        store = cache.new(RUNTIME.pluginDirPath .. "/.mongo-versions.cache")
    end
    local cached = store and store.get(name)
    local body = cached
    local failure
    if not body then
        local url = "https://fastly.jsdelivr.net/gh/yeshan333/vfox-mongo@main/" .. filename
        local resp, err = http.get({ url = url })
        if err or not resp then
            failure = "Failed to fetch " .. filename .. ": " .. tostring(err)
        elseif resp.status_code ~= 200 then
            failure = "Failed to fetch " .. filename .. ": HTTP " .. resp.status_code
        else
            body = resp.body
        end
    end
    -- Always validate cached data too. Different installs may need different rows.
    local entries = matching_entries(body, parse)
    if #entries == 0 then
        -- Prefer weekly updates, but only use confirmed releases if the CDN lacks the list.
        local fallback = name == "production" and bundled_entries(filename, parse)
        if fallback then
            return fallback
        end
        return nil, failure or "No matching entries in " .. filename
    end
    if store and not cached then
        store.set(name, body, 3600)
    end
    return entries
end

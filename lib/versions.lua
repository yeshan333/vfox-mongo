local http = require("http")
local has_cache, cache = pcall(require, "vfox.cache")
local files = {
    linux = "assets/linux_versions.txt",
    darwin = "assets/darwin_versions.txt",
    windows = "assets/windows_versions.txt",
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

-- mise and older vfox releases can use the same lists without a disk cache.
return function(name, parse)
    local filename = assert(files[name], "Unsupported MongoDB list")
    -- A refresh can add new releases, but must not replace a bundled digest.
    if name == "mongosh_checksums" and RUNTIME.pluginDirPath then
        local file = io.open(RUNTIME.pluginDirPath .. "/" .. filename, "r")
        if file then
            local contents = file:read("*a")
            file:close()
            local pinned = matching_entries(contents, parse)
            if #pinned > 0 then
                return pinned
            end
        end
    end
    local store
    if has_cache and RUNTIME.pluginDirPath then
        store = cache.new(RUNTIME.pluginDirPath .. "/.mongo-versions.cache")
    end
    local cached = store and store.get(name)
    local body = cached
    if not body then
        local url = "https://fastly.jsdelivr.net/gh/yeshan333/vfox-mongo@main/" .. filename
        local resp, err = http.get({ url = url })
        if err or not resp then
            return nil, "Failed to fetch " .. filename .. ": " .. tostring(err)
        end
        if resp.status_code ~= 200 then
            return nil, "Failed to fetch " .. filename .. ": HTTP " .. resp.status_code
        end
        body = resp.body
    end
    -- Always validate cached data too. Different installs may need different rows.
    local entries = matching_entries(body, parse)
    if #entries == 0 then
        return nil, "No matching entries in " .. filename
    end
    if store and not cached then
        store.set(name, body, 3600)
    end
    return entries
end

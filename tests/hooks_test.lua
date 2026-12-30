local digest = string.rep("AB", 32)
local filename = "mongodb-macos-arm64-8.0.6.tgz"
local url = "https://fastdl.mongodb.org/osx/" .. filename
local checksum = digest .. "  " .. filename .. "\n"
local status = 200
local requests = 0

-- Never read or populate the developer's on-disk cache with test fixtures.
local entries = {}
package.loaded["vfox.cache"] = {
    new = function()
        return {
            get = function(key)
                return entries[key]
            end,
            set = function(key, value)
                entries[key] = value
            end,
        }
    end,
}

local plugin = require("vfox.test").load({
    os = "darwin",
    arch = "arm64",
    env = { MONGOSH_VERSION = false },
    http = function(request)
        if request.url == url .. ".sha256" then
            return { status_code = status, body = checksum }
        end
        if request.url:match("/mongosh_versions%.txt$") then
            return { status_code = 503, body = "" }
        end
        assert(request.url:match("/darwin_versions%.txt$"))
        requests = requests + 1
        return {
            status_code = 200,
            body = "macos-x86_64-8.0.6\r\nmacos-arm64-8.0.6\r\nmacos-arm64-7.3.4\n"
                .. "archives/macos-arm64-7.1.0\nwindows-x86_64-7.1.1\nmacos-arm64-7.1.2-preview\n",
        }
    end,
})

local valid, message = pcall(function()
    plugin:PreInstall({ version = "8.0.6.1" })
end)
assert(not valid and tostring(message):find("Invalid MongoDB version", 1, true) and requests == 0)

local versions = plugin:Available({})
assert(#versions == 2 and versions[1].version == "8.0.6" and versions[2].version == "7.3.4")
local archive = plugin:PreInstall({ version = "8.0.6" })
assert(archive.url == url and archive.sha256 == digest:lower())
assert(requests == 1)

checksum = digest .. "  other.tgz"
local ok, err = pcall(function()
    plugin:PreInstall({ version = "8.0.6" })
end)
assert(not ok and tostring(err):find("Invalid MongoDB SHA256", 1, true))
status = 503
ok, err = pcall(function()
    plugin:PreInstall({ version = "8.0.6" })
end)
assert(not ok and tostring(err):find("Failed to fetch MongoDB SHA256", 1, true))

-- A failed shell lookup must leave the server usable.
plugin:PostInstall({
    rootPath = "fixture",
    sdkInfo = { mongo = { name = "mongo", version = "8.0.6", path = "fixture" } },
})
local env = plugin:EnvKeys({ path = "fixture" })
assert(env[1].key == "PATH" and env[1].value == "fixture/bin")

local digest = string.rep("AB", 32)
local filename = "mongodb-macos-arm64-8.0.6.tgz"
local url = "https://fastdl.mongodb.org/osx/" .. filename
local alpha = "mongodb-macos-arm64-9.1.0-alpha1.tgz"
local alpha_url = "https://fastdl.mongodb.org/osx/" .. alpha
local development = "mongodb-macos-arm64-8.1.3.tgz"
local development_url = "https://fastdl.mongodb.org/osx/" .. development
local checksum = digest .. "  " .. filename .. "\n"
local status = 200
local requests = 0
local production = "9.0.9\n8.0.12\n8.0.6\r\n"
local feed = "macos-arm64-9.1.0-alpha1\nmacos-x86_64-9.1.0-alpha1\nmacos-arm64-9.0.9\n"
    .. "macos-arm64-9.0.0-rc1\nmacos-arm64-8.1.3\nmacos-x86_64-8.0.6\r\nmacos-arm64-8.0.6\r\n"
    .. "archives/macos-arm64-7.1.0\nwindows-x86_64-7.1.1\nmacos-arm64-7.1.2-preview\n"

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
        if request.url == alpha_url .. ".sha256" then
            return { status_code = 200, body = digest .. "  " .. alpha .. "\n" }
        end
        if request.url == development_url .. ".sha256" then
            return { status_code = 200, body = digest .. "  " .. development .. "\n" }
        end
        if request.url:match("/mongo_production_versions%.txt$") then
            return { status_code = production and 200 or 404, body = production or "" }
        end
        if request.url:match("/mongosh_versions%.txt$") then
            return { status_code = 503, body = "" }
        end
        assert(request.url:match("/darwin_versions%.txt$"))
        requests = requests + 1
        return { status_code = 200, body = feed }
    end,
})

local valid, message = pcall(function()
    plugin:PreInstall({ version = "8.0.6.1" })
end)
assert(not valid and tostring(message):find("Invalid MongoDB version", 1, true) and requests == 0)

local versions = plugin:Available({})
assert(versions[1].version == "9.0.9", "vfox uses the first entry for @latest")
assert(versions[2].version == "8.0.6" and versions[3].version == "9.1.0-alpha1")
assert(#versions == 5 and versions[4].version == "9.0.0-rc1" and versions[5].version == "8.1.3")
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

-- MongoDB published 8.1.3 as a development release without a suffix.
entries = {}
feed = "macos-arm64-8.1.3\nmacos-arm64-8.0.12\n"
assert(plugin:Available({})[1].version == "8.0.12")
assert(plugin:PreInstall({ version = "8.1.3" }).url == development_url)

-- A weekly update can add a release after the plugin ships. Without that list,
-- a new numeric build is not eligible until its production status is known.
entries = {}
feed = "macos-arm64-99.0.1\n" .. feed
production = "99.0.1\n8.0.12\n"
assert(plugin:Available({})[1].version == "99.0.1")
entries = {}
production = nil
assert(plugin:Available({})[1].version == "8.0.12")

-- Even a truncated feed must not turn an explicit-only preview into @latest.
entries = {}
feed = "macos-arm64-9.1.0-alpha1\nmacos-arm64-8.1.3\n"
assert(#plugin:Available({}) == 0)
assert(plugin:PreInstall({ version = "9.1.0-alpha1" }).url == alpha_url)

-- A failed shell lookup must leave the server usable.
plugin:PostInstall({
    rootPath = "fixture",
    sdkInfo = { mongo = { name = "mongo", version = "8.0.6", path = "fixture" } },
})
local env = plugin:EnvKeys({ path = "fixture" })
assert(env[1].key == "PATH" and env[1].value == "fixture/bin")

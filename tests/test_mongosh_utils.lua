--[[
  Unit tests for lib/mongosh_utils.lua

  Run with:  lua tests/test_mongosh_utils.lua
  (requires Lua 5.3 or later; no network access needed)
--]]

-- Minimal vfox runtime stub
RUNTIME = { osType = "linux", archType = "amd64" }

-- Stub the http module with a controllable get function
local http_stub = {}
http_stub.response = { status_code = 200, body = "2.8.3\n2.8.2\n2.7.0\n" }
http_stub.err = nil
http_stub.get = function(_)
    return http_stub.response, http_stub.err
end
package.loaded["http"] = http_stub

-- Point require() at the lib directory
package.path = "./lib/?.lua;" .. package.path

local mongosh_utils = require("mongosh_utils")

-- helpers
local pass_count = 0
local fail_count = 0

local function assert_eq(label, got, expected)
    if got == expected then
        pass_count = pass_count + 1
    else
        fail_count = fail_count + 1
        print("FAIL  " .. label)
        print("      expected: " .. tostring(expected))
        print("      got:      " .. tostring(got))
    end
end

-- normalize_arch
RUNTIME.archType = "amd64"
assert_eq("amd64 -> x64", mongosh_utils.normalize_arch(), "x64")

RUNTIME.archType = "arm64"
assert_eq("arm64 -> arm64", mongosh_utils.normalize_arch(), "arm64")

RUNTIME.archType = "x86_64"
assert_eq("x86_64 -> x86_64", mongosh_utils.normalize_arch(), "x86_64")

-- get_platform_info
RUNTIME.osType = "darwin"
RUNTIME.archType = "arm64"
local plat, arch, ext = mongosh_utils.get_platform_info()
assert_eq("darwin platform", plat, "darwin")
assert_eq("darwin arch arm64", arch, "arm64")
assert_eq("darwin ext", ext, "zip")

RUNTIME.osType = "darwin"
RUNTIME.archType = "amd64"
plat, arch, ext = mongosh_utils.get_platform_info()
assert_eq("darwin amd64 arch", arch, "x64")

RUNTIME.osType = "linux"
RUNTIME.archType = "amd64"
plat, arch, ext = mongosh_utils.get_platform_info()
assert_eq("linux platform", plat, "linux")
assert_eq("linux arch amd64", arch, "x64")
assert_eq("linux ext", ext, "tgz")

RUNTIME.osType = "linux"
RUNTIME.archType = "arm64"
plat, arch, ext = mongosh_utils.get_platform_info()
assert_eq("linux arm64 arch", arch, "arm64")

RUNTIME.osType = "windows"
RUNTIME.archType = "amd64"
plat, arch, ext = mongosh_utils.get_platform_info()
assert_eq("windows platform", plat, "win32")
assert_eq("windows arch", arch, "x64")
assert_eq("windows ext", ext, "zip")

-- get_download_url
RUNTIME.osType = "darwin"
RUNTIME.archType = "arm64"
local url, filename, fext = mongosh_utils.get_download_url("2.8.3")
assert_eq(
    "darwin arm64 url",
    url,
    "https://github.com/mongodb-js/mongosh/releases/download/v2.8.3/mongosh-2.8.3-darwin-arm64.zip"
)
assert_eq("darwin arm64 filename", filename, "mongosh-2.8.3-darwin-arm64.zip")
assert_eq("darwin arm64 ext", fext, "zip")

RUNTIME.osType = "linux"
RUNTIME.archType = "amd64"
url, filename, fext = mongosh_utils.get_download_url("2.8.3")
assert_eq(
    "linux x64 url",
    url,
    "https://github.com/mongodb-js/mongosh/releases/download/v2.8.3/mongosh-2.8.3-linux-x64.tgz"
)
assert_eq("linux x64 filename", filename, "mongosh-2.8.3-linux-x64.tgz")

RUNTIME.osType = "windows"
RUNTIME.archType = "amd64"
url, filename, fext = mongosh_utils.get_download_url("2.8.3")
assert_eq(
    "windows url",
    url,
    "https://github.com/mongodb-js/mongosh/releases/download/v2.8.3/mongosh-2.8.3-win32-x64.zip"
)
assert_eq("windows filename", filename, "mongosh-2.8.3-win32-x64.zip")

-- get_versions_from_remote (success)
http_stub.response = { status_code = 200, body = "2.8.3\n2.8.2\n2.7.0\n" }
http_stub.err = nil
local versions, err = mongosh_utils.get_versions_from_remote()
assert_eq("versions_from_remote no error", err, nil)
assert_eq("versions_from_remote count", #versions, 3)
assert_eq("versions_from_remote first", versions[1], "2.8.3")
assert_eq("versions_from_remote last", versions[3], "2.7.0")

-- get_latest_version (success)
local latest, lerr = mongosh_utils.get_latest_version()
assert_eq("get_latest_version no error", lerr, nil)
assert_eq("get_latest_version value", latest, "2.8.3")

-- get_versions_from_remote (http error)
http_stub.response = nil
http_stub.err = "connection refused"
versions, err = mongosh_utils.get_versions_from_remote()
assert_eq("versions_from_remote http err returns nil", versions, nil)
assert_eq("versions_from_remote http err msg", err ~= nil, true)

-- get_versions_from_remote (non-200 status)
http_stub.response = { status_code = 403, body = "" }
http_stub.err = nil
versions, err = mongosh_utils.get_versions_from_remote()
assert_eq("versions_from_remote 403 returns nil", versions, nil)
assert_eq("versions_from_remote 403 err msg", err ~= nil, true)

-- get_versions_from_remote (empty body)
http_stub.response = { status_code = 200, body = "" }
http_stub.err = nil
versions, err = mongosh_utils.get_versions_from_remote()
assert_eq("versions_from_remote empty returns nil", versions, nil)
assert_eq("versions_from_remote empty err msg", err ~= nil, true)

http_stub.response.body = "mongosh-2.8.3\n2.8.3.1\n2.8.3-rc1\n"
assert_eq("only stable shell versions", mongosh_utils.get_latest_version(), nil)
assert_eq("invalid pinned version", pcall(mongosh_utils.get_download_url, "2.8.3.1"), false)

-- Exercise both native layouts and the curl/tar fallback without doing any real I/O.
local digest = string.rep("AB", 32)
local other = string.rep("CD", 32)
local others = other .. "  mongosh-2.8.2-linux-x64.tgz\n" .. other .. "  mongosh-2.8.3-linux-arm64.tgz\n"
local tools = { linux = "sha256sum", darwin = "shasum -a 256", windows = "certutil.exe -hashfile" }
local function check_install(runtime, platform, asset)
    RUNTIME.osType = platform
    local archive = "fixture/bin/.mongosh." .. (platform == "linux" and "tar.gz" or "zip")
    local calls
    local function record(event)
        table.insert(calls, event)
    end
    os.getenv = function(key)
        return key == "MONGOSH_VERSION" and "v2.8.3" or nil
    end
    os.remove = function(path)
        assert(path == archive)
        record("clean")
    end
    local fs = {
        move = function()
            record("move")
        end,
        remove = function()
            record("unstage")
        end,
    }
    package.loaded["fs"], package.loaded["file"] = fs, fs
    local archiver = {
        decompress = function(path)
            assert(path == archive)
            record("extract")
        end,
    }
    package.loaded["vfox.archiver"] = runtime == "vfox" and archiver or nil
    package.loaded["archiver"] = archiver
    local function download(request, path)
        assert(path == archive and request.url:find("/v2.8.3/" .. asset, 1, true))
        record("download")
    end
    http_stub.download_file = runtime ~= "legacy" and download or nil
    os.execute = function(cmd)
        assert(runtime == "legacy" and cmd:find(archive, 1, true))
        if cmd:match("^curl ") then
            assert(cmd:find("/v2.8.3/" .. asset, 1, true) and not cmd:find("tar -xf", 1, true))
            record("download")
        else
            assert(cmd:match("^tar "))
            record("extract")
        end
        return 0
    end

    local function attempt(body, actual, status, bundled)
        calls = {}
        RUNTIME.pluginDirPath = "fixture/plugin"
        io.open = function(path)
            if bundled and path == "fixture/plugin/lib/mongosh_checksums.txt" then
                return {
                    read = function()
                        return bundled
                    end,
                    close = function() end,
                }
            end
        end
        http_stub.get = function(request)
            assert(request.url == "https://fastly.jsdelivr.net/gh/yeshan333/vfox-mongo@main/lib/mongosh_checksums.txt")
            assert(body, "A bundled checksum must not require a network lookup")
            return { status_code = 200, body = body }
        end
        io.popen = function(cmd)
            assert(cmd:find(tools[platform], 1, true) == 1 and cmd:find(archive, 1, true))
            record("hash")
            if not actual then
                return nil
            end
            return {
                read = function()
                    return platform == "windows" and "SHA256:\r\n" .. actual .. "\r\nOK\r\n" or actual .. "  -\n"
                end,
                close = function()
                    return status
                end,
            }
        end
        local ok = pcall(mongosh_utils.install_to, "fixture/bin")
        return (ok and "ok " or "failed ") .. table.concat(calls, " ")
    end

    local row = digest .. "  " .. asset .. "\r\n"
    local moved = runtime == "legacy" and "" or " move"
    local success = "ok download hash extract" .. moved .. " clean unstage"
    local blocked = "failed download hash clean unstage"
    assert_eq(runtime .. " bundled digest", attempt(nil, digest, 0, row), success)
    assert_eq(runtime .. " new release", attempt(row, digest, 0, others), success)
    assert_eq(runtime .. " local digest takes precedence", attempt(row, digest, 0, other .. "  " .. asset), blocked)
    assert_eq(runtime .. " matching archive", attempt(others .. row, digest:lower(), 0), success)
    assert_eq(runtime .. " corrupt archive", attempt(row, string.rep("0", 64), true), blocked)
    assert_eq(runtime .. " missing hash tool", attempt(row), blocked)
    assert_eq(runtime .. " failed hash tool", attempt(row, digest, 1), blocked)
    assert_eq(runtime .. " wrong archive", attempt(others), "failed clean unstage")
    assert_eq(runtime .. " invalid digest", attempt(row:sub(2)), "failed clean unstage")
    assert_eq(runtime .. " duplicate digest", attempt(row .. row), "failed clean unstage")
end

check_install("vfox", "windows", "mongosh-2.8.3-win32-x64.zip")
check_install("mise", "linux", "mongosh-2.8.3-linux-x64.tgz")
check_install("legacy", "darwin", "mongosh-2.8.3-darwin-x64.zip")

-- summary
print(string.format("\n%d passed, %d failed", pass_count, fail_count))
if fail_count > 0 then
    os.exit(1)
end

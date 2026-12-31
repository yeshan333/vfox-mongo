local versions = require("versions")

local mongo_utils = {}

local linux_arches =
    { x86_64 = true, aarch64 = true, arm64 = true, ppc64le = true, s390x = true, i386 = true, i686 = true }
local distros = { ubuntu = true, debian = true, rhel = true, suse = true, amazon = true }
-- Historical targets still present in the server list.
local legacy_targets = {
    amazon = true,
    amzn64 = true,
    sunos5 = true,
    ["ubuntu1410-clang"] = true,
    linux_i686 = true,
    linux_x86_64 = true,
    windows_i686 = true,
    windows_x86_64 = true,
    ["windows_x86_64-2008plus"] = true,
    ["windows_x86_64-2008plus-ssl"] = true,
    ["windows_x86_64-2012plus"] = true,
}

local function build_platform(build)
    local base = build:gsub("%-enterprise$", "")
    if base == "windows-x86_64" then
        return "windows"
    elseif base == "macos-arm64" or base == "macos-x86_64" or base == "osx-x86_64" or build == "osx-ssl-x86_64" then
        return "darwin"
    end
    local arch, target = build:match("^([a-z0-9_]+)%-(.+)$")
    if not linux_arches[arch] then
        return nil
    end
    target = target:match("^enterprise%-(.+)$") or target:match("^subscription%-(.+)$") or target
    if distros[target:match("^([a-z]+)%d+$")] or legacy_targets[target] then
        return "linux"
    end
end

function mongo_utils.is_valid_version(version)
    if type(version) ~= "string" then
        return false
    end
    return version:match("^%d+%.%d+%.%d+$") ~= nil
        or version:match("^%d+%.%d+%.%d+%-rc%d+$") ~= nil
        or version:match("^%d+%.%d+%.%d+%-alpha%d+$") ~= nil
end

-- Extract the version number from a full platform-specific version string.
-- e.g., "x86_64-ubuntu2404-8.3.2"        -> "8.3.2"
-- e.g., "macos-arm64-8.3.0-rc5"           -> "8.3.0-rc5"
-- e.g., "windows-x86_64-enterprise-8.2.1" -> "8.2.1"
function mongo_utils.extract_version_number(version_str, os_type)
    local build, version = version_str:match("^([a-z0-9_%-]+)%-(%d+%..+)$")
    if not mongo_utils.is_valid_version(version) then
        return nil
    end
    local platform = build_platform(build)
    if platform and (not os_type or platform == os_type) then
        return version
    end
end

local function server_versions(numbers_only)
    local list, err = versions(RUNTIME.osType, function(line)
        local version = mongo_utils.extract_version_number(line, RUNTIME.osType)
        if version then
            return numbers_only and version or line
        end
    end)
    assert(list, err)
    return list
end

-- Fetch all raw platform-specific version strings for the current OS.
function mongo_utils.get_all_versions_raw()
    return server_versions(false)
end

-- vfox installs the first result for @latest. MongoDB's production_release flag
-- distinguishes production from development versions even when both are X.Y.Z.
function mongo_utils.get_mongo_release_versions()
    local releases, err = versions("production", function(line)
        return line:match("^%d+%.%d+%.%d+$")
    end)
    assert(releases, err)
    local production = {}
    for _, version in ipairs(releases) do
        production[version] = true
    end

    local seen = {}
    local result, prereleases = {}, {}
    for _, ver in ipairs(server_versions(true)) do
        if not seen[ver] then
            seen[ver] = true
            local group = production[ver] and result or prereleases
            table.insert(group, { version = ver })
        end
    end
    if #result > 0 then
        for _, release in ipairs(prereleases) do
            table.insert(result, release)
        end
    end
    return result
end

-- Map RUNTIME.archType to the architecture name used in MongoDB version strings.
-- Linux:  amd64 -> x86_64, arm64 -> aarch64
-- macOS:  amd64 -> x86_64, arm64 -> arm64
function mongo_utils.normalize_arch()
    local arch = RUNTIME.archType
    if arch == "amd64" then
        return "x86_64"
    elseif arch == "arm64" and RUNTIME.osType == "linux" then
        return "aarch64"
    end
    return arch
end

-- Parse /etc/os-release and return the MongoDB distribution target string.
-- e.g., Ubuntu 22.04 -> "ubuntu2204", Debian 12 -> "debian12", RHEL 8 -> "rhel8"
function mongo_utils.detect_linux_target()
    local f = io.open("/etc/os-release", "r")
    if f == nil then
        return nil
    end
    local content = f:read("*all")
    f:close()

    local id = string.match(content, "\nID=([^\n]+)") or string.match(content, "^ID=([^\n]+)")
    if id then
        id = string.lower(string.gsub(id, '"', ""))
    end

    local version_id = string.match(content, 'VERSION_ID="?([^"\n]+)"?')
    if version_id then
        version_id = string.gsub(version_id, '"', "")
    end

    if id == nil then
        return nil
    end

    if id == "ubuntu" and version_id then
        local major, minor = string.match(version_id, "(%d+)%.(%d+)")
        if major and minor then
            return "ubuntu" .. major .. minor
        end
    elseif id == "debian" and version_id then
        local major = string.match(version_id, "(%d+)")
        if major then
            return "debian" .. major
        end
    elseif (id == "rhel" or id == "centos" or id == "rocky" or id == "almalinux") and version_id then
        local major = string.match(version_id, "(%d+)")
        if major then
            return "rhel" .. major
        end
    elseif (id == "sles" or id == "opensuse-leap") and version_id then
        local major = string.match(version_id, "(%d+)")
        if major then
            return "suse" .. major
        end
    elseif id == "amzn" and version_id then
        return "amazon" .. version_id
    end

    return nil
end

-- Find the best-matching community-edition platform version string for a given
-- version number and the current OS/arch.  Falls back through common distros
-- when the exact detected distro is not found.
-- Returns the full version string (e.g. "x86_64-ubuntu2204-8.3.2") or nil.
function mongo_utils.find_matching_version(version_number, all_versions)
    if not mongo_utils.is_valid_version(version_number) then
        return nil
    end
    local arch = mongo_utils.normalize_arch()
    local builds = {}
    if RUNTIME.osType == "darwin" then
        builds = { "macos-" .. arch, "osx-ssl-" .. arch, "osx-" .. arch }
    elseif RUNTIME.osType == "windows" then
        builds = { "windows-" .. arch }
    elseif RUNTIME.osType == "linux" then
        local targets = { "ubuntu2204", "ubuntu2004", "rhel8", "debian12", "amazon2023" }
        local linux_target = mongo_utils.detect_linux_target()
        if linux_target then
            table.insert(targets, 1, linux_target)
        end
        for _, target in ipairs(targets) do
            table.insert(builds, arch .. "-" .. target)
        end
    end

    -- Compare complete community build names literally, including legacy macOS names.
    for _, build in ipairs(builds) do
        if build_platform(build) == RUNTIME.osType then
            local target = build .. "-" .. version_number
            for _, v in ipairs(all_versions) do
                if v == target then
                    return v
                end
            end
        end
    end

    return nil
end

return mongo_utils

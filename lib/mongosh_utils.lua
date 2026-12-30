local http = require("http")
local versions = require("versions")
local mongosh_utils = {}

local function stable_version(version)
    return type(version) == "string" and version:match("^%d+%.%d+%.%d+$")
end

function mongosh_utils.get_versions_from_remote()
    return versions("mongosh", stable_version)
end

function mongosh_utils.get_latest_version()
    local list, err = mongosh_utils.get_versions_from_remote()
    if err then
        return nil, err
    end
    return list[1]
end

function mongosh_utils.normalize_arch()
    return RUNTIME.archType == "amd64" and "x64" or RUNTIME.archType
end

function mongosh_utils.get_platform_info()
    local arch = mongosh_utils.normalize_arch()
    if arch == "x86_64" then
        arch = "x64"
    end
    local common = arch == "x64" or arch == "arm64"
    if RUNTIME.osType == "darwin" and common then
        return "darwin", arch, "zip"
    elseif RUNTIME.osType == "windows" and arch == "x64" then
        return "win32", arch, "zip"
    elseif RUNTIME.osType == "linux" and (common or arch == "ppc64le" or arch == "s390x") then
        return "linux", arch, "tgz"
    end
    error("Unsupported mongosh platform")
end

function mongosh_utils.get_download_url(version)
    assert(stable_version(version), "Invalid mongosh version")
    local platform, arch, ext = mongosh_utils.get_platform_info()
    local filename = "mongosh-" .. version .. "-" .. platform .. "-" .. arch .. "." .. ext
    return "https://github.com/mongodb-js/mongosh/releases/download/v" .. version .. "/" .. filename, filename, ext
end

local function expected_sha256(filename)
    local sums, err = versions("mongosh_checksums", function(line)
        local digest, name = line:match("^(%S+)%s+%*?(%S+)$")
        if name == filename then
            assert(#digest == 64 and digest:match("^%x+$"), "Invalid SHA256 for " .. filename)
            return digest:lower()
        end
    end)
    if not sums then
        error("Missing SHA256 for " .. filename .. ": " .. err)
    end
    assert(#sums == 1, "Duplicate SHA256 for " .. filename)
    return sums[1]
end

local function quote(path)
    if RUNTIME.osType == "windows" then
        -- cmd.exe can expand variables even inside double quotes.
        assert(not path:find('[%c"%%!]'), "Unsupported Windows path")
        return '"' .. path .. '"'
    end
    return "'" .. path:gsub("'", "'\\''") .. "'"
end

local function verify_archive(archive, expected)
    local command
    if RUNTIME.osType == "windows" then
        command = "certutil.exe -hashfile " .. quote(archive) .. " SHA256"
    else
        local tool = RUNTIME.osType == "darwin" and "shasum -a 256" or "sha256sum"
        command = tool .. " < " .. quote(archive)
    end
    local pipe = assert(io.popen and io.popen(command, "r"), "Cannot run mongosh SHA256 tool")
    local output = pipe:read("*a")
    local result = pipe:close()
    assert((result == true or result == 0) and output, "Failed to compute mongosh SHA256")
    local actual
    if RUNTIME.osType == "windows" then
        -- certutil prints localized messages around a single line of hex bytes.
        actual = output:match("[\r\n]([%x ]+)[\r\n]")
        actual = actual and actual:gsub(" ", "")
    else
        actual = output:match("^(%x+)%s+%-%s*$")
    end
    assert(actual and actual:lower() == expected, "mongosh SHA256 mismatch")
end

local function run(command, message)
    local result = os.execute(command)
    assert(result == true or result == 0, message)
end

function mongosh_utils.install_to(bin)
    local version = os.getenv("MONGOSH_VERSION")
    if version and version ~= "" then
        version = version:gsub("^v", "")
    else
        version = assert(mongosh_utils.get_latest_version())
    end
    local url, filename, ext = mongosh_utils.get_download_url(version)
    local directory = filename:match("^(.+)%.[^.]+$")
    -- mise recognizes .tar.gz but not .tgz. Stage inside this SDK, not a shared temp directory.
    local archive = bin .. "/.mongosh." .. (ext == "tgz" and "tar.gz" or ext)
    local staging = bin .. "/.mongosh-stage"
    local vfox, archiver = pcall(require, "vfox.archiver")
    if not vfox then
        local available, module = pcall(require, "archiver")
        archiver = available and module
    end
    local has_fs, fs = pcall(require, vfox and "fs" or "file")

    local ok, failure = pcall(function()
        local expected = expected_sha256(filename)
        local native = archiver and archiver.decompress and http.download_file and has_fs and fs.move and fs.remove
        if native then
            local err = http.download_file({ url = url }, archive)
            assert(not err, err)
        else
            -- Older runtimes lack the native downloader or filesystem operations.
            run("curl -fsSL -o " .. quote(archive) .. " " .. quote(url), "Failed to download mongosh")
        end

        verify_archive(archive, expected)
        if not native then
            run(
                "tar -xf "
                    .. quote(archive)
                    .. " -C "
                    .. quote(bin)
                    .. " --strip-components=2 "
                    .. quote(directory .. "/bin"),
                "Failed to extract mongosh"
            )
            return
        end
        local err = archiver.decompress(archive, staging)
        assert(not err, err)
        -- vfox strips the archive's top directory; mise keeps it.
        local source = (vfox and staging or staging .. "/" .. directory) .. "/bin/"
        local exe = RUNTIME.osType == "windows" and "mongosh.exe" or "mongosh"
        fs.move(source .. exe, bin .. "/" .. exe)
        local suffix = ({ windows = "dll", darwin = "dylib", linux = "so" })[RUNTIME.osType]
        local lib = "mongosh_crypt_v1." .. suffix
        local file = io.open(source .. lib, "rb")
        if file then
            file:close()
            fs.move(source .. lib, bin .. "/" .. lib)
        end
    end)
    os.remove(archive)
    if has_fs and fs.remove then
        pcall(fs.remove, staging, { recursive = true })
    end
    assert(ok, failure)
    print("[mongosh] Successfully installed mongosh " .. version)
end

return mongosh_utils

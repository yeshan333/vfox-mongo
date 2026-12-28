local http = require("http")
local versions = require("versions")
local mongosh_utils = {}

function mongosh_utils.get_versions_from_remote()
    return versions("mongosh")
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
    if RUNTIME.osType == "darwin" then
        return "darwin", arch, "zip"
    elseif RUNTIME.osType == "windows" then
        return "win32", "x64", "zip"
    end
    return "linux", arch, "tgz"
end

function mongosh_utils.get_download_url(version)
    local platform, arch, ext = mongosh_utils.get_platform_info()
    local filename = "mongosh-" .. version .. "-" .. platform .. "-" .. arch .. "." .. ext
    return "https://github.com/mongodb-js/mongosh/releases/download/v" .. version .. "/" .. filename, filename, ext
end

function mongosh_utils.install_to(bin)
    local version = os.getenv("MONGOSH_VERSION")
    if version and version ~= "" then
        version = version:gsub("^v", "")
    else
        version = assert(mongosh_utils.get_latest_version())
    end
    assert(version:match("^%d+%.%d+%.%d+[%w.-]*$"), "Invalid mongosh version")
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
        if not archiver or not http.download_file or not has_fs or not fs.move or not fs.remove then
            -- Older runtimes lack the native downloader or filesystem operations.
            local function quote(path)
                if RUNTIME.osType == "windows" then
                    return '"' .. path .. '"'
                end
                return "'" .. path:gsub("'", "'\\''") .. "'"
            end
            local cmd = "curl -fsSL -o "
                .. quote(archive)
                .. " "
                .. quote(url)
                .. " && tar -xf "
                .. quote(archive)
                .. " -C "
                .. quote(bin)
                .. " --strip-components=2 "
                .. quote(directory .. "/bin")
            local result = os.execute(cmd)
            assert(result == true or result == 0, "Failed to download or extract mongosh")
            return
        end
        local err = http.download_file({ url = url }, archive)
        assert(not err, err)
        err = archiver.decompress(archive, staging)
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

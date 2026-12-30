local mongo_utils = require("mongo_utils")
local http = require("http")

--- Returns some pre-installed information, such as version number, download address, local files, etc.
--- If checksum is provided, vfox will automatically check it for you.
--- @param ctx table
--- @field ctx.version string User-input version
--- @return table Version information
function PLUGIN:PreInstall(ctx)
    local version_number = ctx.version
    assert(mongo_utils.is_valid_version(version_number), "Invalid MongoDB version")

    -- Fetch the full platform-specific version list and find the best match
    -- for the current OS and architecture.
    local all_versions = mongo_utils.get_all_versions_raw()
    local mongo_version = mongo_utils.find_matching_version(version_number, all_versions)
    if mongo_version == nil then
        error(
            "No matching MongoDB package found for version "
                .. version_number
                .. " on "
                .. RUNTIME.osType
                .. "/"
                .. RUNTIME.archType
                .. ". Please check that the version exists."
        )
    end

    local download_url
    if RUNTIME.osType == "linux" then
        download_url = "https://fastdl.mongodb.org/linux/mongodb-linux-" .. mongo_version .. ".tgz"
    elseif RUNTIME.osType == "windows" then
        download_url = "https://fastdl.mongodb.org/windows/mongodb-" .. mongo_version .. ".zip"
    else
        download_url = "https://fastdl.mongodb.org/osx/mongodb-" .. mongo_version .. ".tgz"
    end
    print("mongo download url: " .. download_url)

    local resp, err = http.get({ url = download_url .. ".sha256" })
    if err or not resp or resp.status_code ~= 200 then
        error("Failed to fetch MongoDB SHA256: " .. tostring(err or (resp and resp.status_code)))
    end
    local digest, filename = resp.body:match("^(%x+)%s+%*?(%S+)%s*$")
    if not digest or #digest ~= 64 or filename ~= download_url:match("[^/]+$") then
        error("Invalid MongoDB SHA256 for " .. download_url)
    end

    return {
        version = version_number,
        url = download_url,
        sha256 = digest:lower(),
    }
end

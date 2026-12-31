# vfox-mongo plugin

<div align="center">

[![E2E tests](https://github.com/yeshan333/vfox-mongo/actions/workflows/e2e_test.yaml/badge.svg)](https://github.com/yeshan333/vfox-mongo/actions/workflows/e2e_test.yaml)

</div>

Install and switch between [MongoDB Community Server](https://www.mongodb.com/try/download/community-edition/releases/archive) versions on Linux, macOS and Windows with [vfox](https://vfox.dev/) or [mise](https://mise.jdx.dev/).

MongoDB 6.0 removed the legacy `mongo` shell. This plugin tries to install the latest stable [mongosh](https://github.com/mongodb-js/mongosh) alongside the server by default. To pin the shell independently, set `MONGOSH_VERSION` to `X.Y.Z` or `vX.Y.Z`:

```shell
MONGOSH_VERSION=2.8.3 vfox install mongo@8.0.6
```

## How it works

<div align="center">

![Weekly version sync and local installation: match a build, verify and install mongod, then add the optional mongosh shell.](docs/version-flow.svg)

</div>

GitHub Actions refreshes the [server lists on Tuesdays](.github/workflows/update_mongo_versions.yaml) and the [shell versions and checksums on Thursdays](.github/workflows/update_mongosh_versions.yaml). The shell sync adds SHA-256 digests from the official `mongodb-js/mongosh` GitHub release assets to [`lib/mongosh_checksums.txt`](lib/mongosh_checksums.txt). It stops for review if the digest of a known archive changes.

The plugin uses the bundled digest when available. It reads version lists and looks up missing digests through jsDelivr without calling the GitHub API at install time. With `vfox.cache`, it reuses each remote list for one hour. Mise reads the lists directly.

1. `PreInstall` matches the exact server version (`X.Y.Z`, `X.Y.Z-rcN` or `X.Y.Z-alphaN`) to a Community build for your platform and reads its `.sha256` file from MongoDB. A missing, malformed or mismatched checksum stops installation.
2. After the runtime verifies and installs `mongod`, `PostInstall` looks up the exact `mongosh` archive for the shell version, OS and architecture. Before extracting it, the plugin checks the downloaded file with `sha256sum` on Linux, `shasum -a 256` on macOS or `certutil.exe` on Windows. This also applies to older runtimes that download with `curl`.

Some older versions in [`mongosh_versions.txt`](assets/mongosh_versions.txt) have no published digest. If the digest or verification tool is unavailable, or verification fails, the plugin warns you, removes the temporary download and leaves `mongod` installed. It never extracts an unverified shell.

## Usage

### Install with vfox

```shell
# install plugin
vfox add --source https://github.com/yeshan333/vfox-mongo/archive/refs/heads/main.zip mongo

# search available versions
vfox search mongo

# install a specific version (platform is auto-detected)
vfox install mongo@8.0.6

# activate
vfox use -g mongo@8.0.6
```

`vfox install mongo@latest` selects the newest server version in your platform's list that MongoDB marks as a production release. The weekly sync records `production_release: true` from MongoDB's [release feed](https://downloads.mongodb.org/full.json) in a [small list](lib/mongo_production_versions.txt). If the CDN cannot serve that list, the plugin uses the copy bundled with it.

Some development releases have no suffix. To install one, an alpha or a release candidate, specify its full version, for example `vfox install mongo@8.1.3` or `vfox install mongo@9.1.0-alpha1`.

### Install with mise

The vfox-mongo plugin can also be used through [mise](https://mise.jdx.dev/), which supports vfox plugins.

```shell
# install the plugin
mise plugin install mongo https://github.com/yeshan333/vfox-mongo/archive/refs/heads/main.zip

# search available versions
mise ls-remote mongo

# install and activate
mise use -g mongo@8.0.6

# run mongod
mongod --help
```

You can browse the maintained version lists under the [`assets/` directory](https://github.com/yeshan333/vfox-mongo/tree/main/assets) or via jsdelivr ([mongo](https://fastly.jsdelivr.net/gh/yeshan333/vfox-mongo@main/assets/) · [mongosh](https://fastly.jsdelivr.net/gh/yeshan333/vfox-mongo@main/assets/mongosh_versions.txt)).


## Development and releases

Run the offline checks from the repository root with Python 3.10, Lua 5.4, vfox 1.1.1 and StyLua 2.5.2:

```shell
python3 -m unittest discover -s tests
lua tests/test_mongo_utils.lua
lua tests/test_mongosh_utils.lua
vfox plugin test .
stylua --check .
```

CI also installs the checked-out plugin with vfox on Linux, macOS and Windows and with mise on Linux. To try the local checkout in mise, run `mise plugins link mongo "$PWD"` before installing a version.

Pull requests run the [shared plugin checks](https://github.com/version-fox/plugin-manifest-action) and never publish a release. To release from `main`, select **Actions → Plugin → Run workflow** and enter a stable version without `v`. The workflow updates `metadata.lua`, tags the commit and publishes the plugin and manifest. Alternatively, push a `vX.Y.Z` tag when `metadata.lua` already declares the matching version.

## Documentation website

[中文](https://shansan.top/vfox-mongo/) · [English](https://shansan.top/vfox-mongo/en/)

[观看 46 秒演示](https://shansan.top/vfox-mongo/#tour) · [Watch the 46-second walkthrough](https://shansan.top/vfox-mongo/en/#tour)

Follow a macOS install of MongoDB 8.0.6 with mongosh 2.8.3. The examples check both versions and run a BSON expression without starting a database.

The bilingual site is maintained under `website/`. See [website/README.md](website/README.md) for local build and deployment instructions.

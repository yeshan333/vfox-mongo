# vfox-mongo plugin

<div align="center">

[![E2E tests](https://github.com/yeshan333/vfox-mongo/actions/workflows/e2e_test.yaml/badge.svg)](https://github.com/yeshan333/vfox-mongo/actions/workflows/e2e_test.yaml)

</div>

mongo [vfox](https://github.com/version-fox) plugin. Use the vfox to manage multiple mongo server versions in Linux/Darwin/Windows. vfox-mongo plugin would download and install the mongo server version from : [https://www.mongodb.com/download-center/community/releases/archive].

**mongosh auto-install**: Since MongoDB 6.0+, the legacy `mongo` shell is no longer bundled in the server tarball. This plugin automatically installs the latest [mongosh](https://github.com/mongodb-js/mongosh) alongside the server. The mongosh version list is maintained in-repo ([`mongosh_versions.txt`](assets/mongosh_versions.txt)) and resolved at install time via the [jsdelivr CDN](https://fastly.jsdelivr.net/gh/yeshan333/vfox-mongo@main/assets/mongosh_versions.txt) — no live GitHub API call is made, avoiding rate-limit failures in CI environments.

To install a specific mongosh version, set the `MONGOSH_VERSION` environment variable:

```shell
MONGOSH_VERSION=2.8.3 vfox install mongo@8.0.6
```

## How it works

Both `mongod` and `mongosh` versions are maintained in this repo by scheduled GitHub Actions that scrape upstream metadata weekly and commit version lists under `assets/`. At install time the plugin resolves versions via the [jsdelivr CDN](https://fastly.jsdelivr.net/gh/yeshan333/vfox-mongo@main/assets/) — no live calls to GitHub API or MongoDB CDN are needed for version lookup, which avoids rate-limit failures in CI and keeps installs fast.

When `vfox.cache` is available, the plugin caches each list for one hour. Other runtimes, including mise, fetch the lists directly. After selecting the server archive, the plugin reads its `.sha256` file from MongoDB and passes the digest to the runtime. Installation stops if the checksum is unavailable, malformed or names a different archive.

The server checksum does not cover the optional `mongosh` download. The plugin uses the runtime's downloader and extractor when available, falling back to `curl` and `tar` on older runtimes. If the shell installation fails, the plugin prints a warning and keeps the server installed.

<div align="center">

![Version resolution flow](docs/version-flow.svg)

</div>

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

Run the offline checks from the repository root with Lua 5.4, vfox 1.1.1 and StyLua 2.5.2:

```shell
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

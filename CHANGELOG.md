# Changelog / 变更日志

## 1.0.2 (2026-12-30)

### Security

- The plugin selects the exact MongoDB Community Server version for your platform and checks the archive against MongoDB's `.sha256` file. A missing, malformed or mismatched checksum stops installation.
- Before extracting `mongosh`, the plugin verifies the archive for the selected version, OS and architecture. It uses the bundled SHA-256 when available and looks up a remote checksum only for archives missing from the bundle.
- If verification fails or the checksum tool is missing, the plugin warns and skips `mongosh`. The installed `mongod` remains usable. To choose a specific shell version, set `MONGOSH_VERSION` to a stable version such as `2.8.3`.

### 安全修复

- 插件按指定版本和当前平台精确选择 MongoDB 社区版服务端，并用 MongoDB 提供的 `.sha256` 文件核对安装包。校验值缺失、格式有误或不匹配时，安装会停止。
- 解压 `mongosh` 前，插件会按所选版本、操作系统和架构校验压缩包。插件优先使用内置的 SHA-256 校验值，只有未收录的压缩包才会查询远端校验值。
- 如果校验失败或缺少校验工具，插件会发出警告并跳过 `mongosh`，已安装的 `mongod` 仍可使用。要指定 Shell 版本，可将 `MONGOSH_VERSION` 设为 `2.8.3` 等稳定版本号。

[Earlier releases / 历史版本](https://github.com/yeshan333/vfox-mongo/releases)

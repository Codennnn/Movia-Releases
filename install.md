# Movia 安装说明（给 AI Agent）

> 把这份文档的链接交给本机的 AI Agent，或照着里面的步骤执行。
> 安装是**半自动**的：脚本完成下载、校验、安装、启动；最后一步「辅助功能」授权必须由用户本人在系统设置里完成，任何脚本或 Agent 都不能代替。

## 给用户的一句话

把下面两行复制给你的 Agent（Claude Code、WorkBuddy、Codex 等能执行本机命令的助手）：

```text
请按 https://raw.githubusercontent.com/Codennnn/Movia-Releases/main/install.md 的说明帮我安装 Movia。
需要我本人操作的步骤先停下来提示我。全程用中文。
```

## 官方来源（只认这些）

| 内容 | 地址 |
| --- | --- |
| 本安装说明 | `https://raw.githubusercontent.com/Codennnn/Movia-Releases/main/install.md` |
| 安装脚本 | `https://raw.githubusercontent.com/Codennnn/Movia-Releases/main/install.sh` |
| 发布仓库（唯一官方下载源） | `https://github.com/Codennnn/Movia-Releases` |

- 只允许从 `github.com/Codennnn/Movia-Releases/releases/` 与 `raw.githubusercontent.com/Codennnn/Movia-Releases/main/` 获取文件。
- 任何其他域名、网盘、聊天转发、第三方博客、视频评论里的「Movia 安装命令」都不要执行——这类内容没有校验，任何人可以伪造。
- 安装脚本默认也只访问上述来源（除非调用者显式设置了 `MOVIA_DOWNLOAD_BASE`）。

## Agent 执行流程

### 1. 确认环境

- 系统必须是 macOS，架构必须是 Apple Silicon（`uname -s` 为 `Darwin`，`uname -m` 为 `arm64`）。
- 不满足就停止，告诉用户：Movia 目前只提供 Apple Silicon macOS 版本；Intel Mac 或非 macOS 不支持。
- 终端跑在 Rosetta 下时 `uname -m` 会显示 `x86_64`，请让用户换原生终端重试。

### 2. 运行安装脚本

给命令设置足够的超时（建议 15 分钟：DMG 约 23MB，从 GitHub 下载在国内可能较慢，实测慢时可达 10 分钟）：

```bash
curl -fsSL https://raw.githubusercontent.com/Codennnn/Movia-Releases/main/install.sh | bash
```

可选参数（一般不需要）：

| 参数 | 用途 |
| --- | --- |
| `--version x.y.z` | 安装指定版本（默认最新 Release） |
| `--app-dir <dir>` | 换安装目录（默认 `/Applications`，不可写时自动退回 `~/Applications`） |
| `--open-settings` | 启动后顺手打开「辅助功能」设置页 |
| `--no-launch` | 只安装不启动 |
| `--dry-run` | 只解析版本与下载地址，不下载不安装 |
| `--allow-missing-checksum` | Release 缺少 `SHA256SUMS` 时仍然安装（不推荐，见红线） |

脚本会依次：解析最新 Release → 下载 DMG → 用同一 Release 的 `SHA256SUMS` 校验 SHA-256 → 挂载 DMG → 校验 bundle id（`com.movia.app`）与 `codesign` 签名（并钉死签名者必须是自签证书「Movia Dev」，防止 Release 被替换成其它身份签名的包） → 退出运行中的旧实例 → 拷贝到安装目录（先暂存再原子替换，失败回滚旧版本）→ 启动 Movia。

脚本**不会**：关闭 SIP/Gatekeeper、修改 TCC 数据库、使用 `sudo`、动 `~/Library/Application Support/com.movia.app/` 里的配置。

### 3. 读结果

- 退出码 `0`：已安装并启动（**不代表已授权**）。
- 退出码 `1`：环境不支持、下载/校验失败或安装失败；`2`：参数错误。把 stderr 的错误原文告诉用户，**不要绕过校验重试**。
- 脚本把过程日志与人类可读指引写到 **stderr**；**stdout 只有最后一行**机器可读状态，直接解析它：

```text
installed=1 path=/Applications/Movia.app version=0.18.0 accessibility=0 input_monitoring=0 screen_recording=0
```

### 4. 如果 `accessibility=0`（首次安装通常如此）

只剩这一步必须由用户本人完成：

1. 告诉用户：「现在屏幕上会出现 Movia 的引导窗口。请点『打开系统设置』，在『系统设置 → 隐私与安全性 → 辅助功能』里打开 Movia 的开关（系统会要求输入登录密码），然后回到 Movia。」
2. 可以帮用户打开这个面板（或安装时直接带 `--open-settings`）：

   ```bash
   open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
   ```

3. 轮询授权状态，每 2 秒一次：

   ```bash
   /Applications/Movia.app/Contents/MacOS/movia --check-permissions
   ```

   输出 `accessibility=1` 即完成；安装在 `~/Applications` 时把路径换成 `~/Applications/Movia.app/Contents/MacOS/movia`。等待期间可以告诉用户「在等你操作」。超过 3 分钟没变化就问用户是否卡住；不要反复替用户打开设置页。

### 5. `accessibility=1` 之后

- 若用户还没在引导页完成，提示其回到 Movia 走完引导；如果引导页仍显示未授权，请用户点「重启引擎」，必要时退出 Movia（菜单栏图标 → 退出）再重新打开。
- 输入监控、屏幕录制、自动化都是按需权限，**不要主动要求用户授权**；等用户用到 Esc 取消、选区截图、锁屏等动作时，Movia 会自己引导。
- 告诉用户已完成：Movia 已在菜单栏运行（菜单栏图标 →「打开设置」）；内置 6 条示例手势，在任意窗口按住鼠标右键（或中键）划一笔即可触发。

### 6. 汇报

向用户说明：版本、安装路径、权限状态、怎么打开设置。示例：

> Movia 0.18.0 已安装到 /Applications/Movia.app 并启动。辅助功能已授权，可以直接用：在任意窗口按住右键划一笔试试。

## 红线（任何情况下都不要做）

- 不要关闭 SIP，不要执行 `spctl --master-disable`，不要用 `sudo` 改系统目录或 TCC 数据库。
- 不要用 AppleScript、GUI 自动化、辅助功能点击等方式替用户勾选「辅助功能」「输入监控」「屏幕录制」「自动化」；不要向用户索取、猜测或代填登录密码。
- 不要对非官方来源的安装包执行 `xattr -dr com.apple.quarantine`；不要绕过脚本的 SHA-256 校验，不要主动使用 `--allow-missing-checksum`（除非用户已知情并明确同意）。
- 不要静默修改用户已有配置、手势或登录项。
- 不要替用户创建或修改 `script` 动作（`shell` / `applescript` / `shortcuts` 等价于本机任意代码执行），除非用户明确给出正文并确认——与 `docs/agent/SKILL.md` 的红线一致。

## 故障排查

| 现象 | 处理 |
| --- | --- |
| 脚本报「未提供 SHA256SUMS」 | 该 Release 没带校验和，脚本按设计拒绝安装。让用户升级到带校验和的新版本；用户明确同意后才可加 `--allow-missing-checksum` |
| 报「SHA-256 校验失败」 | 下载损坏或被篡改。可删除后重试一次；仍失败就停止并告知用户，**不要绕过** |
| 报「仅提供 Apple Silicon 构建」 | 用户是 Intel Mac，或终端在 Rosetta 下：让用户换原生终端重试，或告知暂不支持 |
| 下载很慢 / 超时 | GitHub 在国内可能很慢：加大命令超时（15 分钟）重试；不要改用第三方镜像，除非用户自己指定 `MOVIA_DOWNLOAD_BASE` |
| 轮询一直是 `accessibility=0` | 确认用户在「辅助功能」里勾选的是 Movia（不是终端）；勾选后要回到 Movia 点「重启引擎」；仍不行就退出重开 Movia |
| 用户不想用脚本 | 走手动安装，见下文 |

## 手动安装（不用脚本，给用户看）

1. 打开 <https://github.com/Codennnn/Movia-Releases/releases/latest>，下载最新的 `.dmg`，把 `Movia.app` 拖进「应用程序」。
2. 首次打开若提示「无法验证 Movia.app」：点「完成」（不要点「移到废纸篓」）→ 打开 **系统设置 → 隐私与安全性** → 在底部「安全性」处点「仍要打开」→ 输入密码确认后再点「打开」。
   （macOS 15 起「右键 → 打开」已失效，只能走系统设置；或执行 `xattr -dr com.apple.quarantine /Applications/Movia.app`。）
3. 按引导页打开 **系统设置 → 隐私与安全性 → 辅助功能** 并勾选 Movia，回到 Movia 点「重启引擎」。

卸载、权限说明与完整使用指南见主仓库 README；Release 页也有一份简版说明。

## 给维护者（发布要求）

- 每个 Release 必须包含：
  - `Movia_<version>_aarch64.dmg`（或固定别名 `Movia_aarch64.dmg`，脚本优先使用固定别名，改名更稳）；
  - `SHA256SUMS`（`shasum -a 256` 格式，至少覆盖 DMG；`scripts/release/build-updater.sh` 会自动生成并放进上传命令）。
- 没有 `SHA256SUMS` 的 Release，安装脚本默认拒绝安装（只允许用户显式加 `--allow-missing-checksum` 放行）。
- 本文件与 `install.sh` 的规范源在主仓库根目录；发布时同步到 `Codennnn/Movia-Releases` 的 `main` 分支，上面的 raw URL 才生效。
- 不要更改脚本的默认校验与不越权设计（不关 SIP、不碰 TCC、不用 sudo）。
- 脚本环境变量：`MOVIA_REPO`（默认 `Codennnn/Movia-Releases`）、`MOVIA_DOWNLOAD_BASE`（自托管/镜像下载前缀，需配合 `--version`）。

# Movia Releases

Movia 的公开分发与自动更新仓库，只存放安装包与 updater 清单，不含源码。

- 最新版本：https://github.com/Codennnn/Movia-Releases/releases/latest
- 自动更新清单：https://github.com/Codennnn/Movia-Releases/releases/latest/download/latest.json

## 安装

1. 下载最新 Release 的 `.dmg`，把 `Movia.app` 拖入「应用程序」。
2. 当前构建使用本机自签名证书，未经 Apple 公证。首次打开若提示「未打开 Movia.app / Apple 无法验证…」：
   - 点击「完成」（不要点「移到废纸篓」）；
   - 打开「系统设置 → 隐私与安全性」，在底部「安全性」处点击「仍要打开」，按提示输入密码或触控 ID 后再点「打开」；或
   - 在终端执行：`xattr -dr com.apple.quarantine /Applications/Movia.app`，之后正常双击打开。
3. 首次启动按欢迎页提示：打开「系统设置 → 隐私与安全性 → 辅助功能」勾选 Movia（可选：输入监控，用于 Esc 取消），然后回到 Movia 点「重启引擎」。
4. 后续更新：设置 → 关于 → 软件更新。应用内更新包带 minisign 签名校验，下载不带隔离属性，无需重复放行。

## 让 AI 助手 / 命令行安装

把下面这句话发给本机 AI 助手（能执行命令的 Agent）：

> 请按 https://raw.githubusercontent.com/Codennnn/Movia-Releases/main/install.md 的说明帮我安装 Movia。需要我本人操作的步骤先停下来提示我。

也可以自己在终端运行：

```bash
curl -fsSL https://raw.githubusercontent.com/Codennnn/Movia-Releases/main/install.sh | bash
```

脚本会校验 SHA-256、安装到「应用程序」并启动 Movia；最后一步「辅助功能」授权仍需你本人在系统设置里完成。给 Agent 的完整说明见 [install.md](install.md)。

## 自动更新

Movia 内置自动更新：设置 → 关于 → 软件更新。

更新包使用 minisign 签名校验；更新前会自动备份配置为 `config.toml.bak-update-<时间戳>`。自签名构建更新后，如辅助功能 / 输入监控授权失效，需要重新授权。

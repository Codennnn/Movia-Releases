# Movia Releases

Movia 的公开分发与自动更新仓库，只存放安装包与 updater 清单，不含源码。

- 最新版本：https://github.com/Codennnn/Movia-Releases/releases/latest
- 自动更新清单：https://github.com/Codennnn/Movia-Releases/releases/latest/download/latest.json

## 首次安装

下载最新 Release 的 `.dmg`，把 `Movia.app` 拖入「应用程序」。

当前构建使用本机自签名证书，未经 Apple 公证。首次打开若提示无法验证开发者：
- 右键 `Movia` → 打开；或
- 打开「系统设置 → 隐私与安全性」，点击「仍要打开」；或
- 终端执行：`xattr -dr com.apple.quarantine /Applications/Movia.app`

## 自动更新

Movia v2.18.0 起内置自动更新：设置 → 关于 → 软件更新。2.17.0 及更早版本需手动安装一次 v2.18.0，之后才能收到应用内更新。

更新包使用 minisign 签名校验；更新前会自动备份配置为 `config.toml.bak-update-<时间戳>`。自签名构建更新后，如辅助功能 / 输入监控授权失效，需要重新授权。

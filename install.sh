#!/bin/bash
# Movia 安装脚本（macOS / Apple Silicon）
#
# 用法:
#   curl -fsSL https://raw.githubusercontent.com/Codennnn/Movia-Releases/main/install.sh | bash
#   bash install.sh [选项]
#
# 选项:
#   --version <x.y.z|vX.Y.Z>  安装指定版本（默认最新 Release）
#   --app-dir <dir>           安装目录（默认 /Applications；不可写时退回 ~/Applications）
#   --no-launch               安装后不启动 Movia
#   --open-settings           启动后直接打开「辅助功能」设置页
#   --dry-run                 只解析版本与下载地址，不下载、不安装
#   --allow-missing-checksum  Release 缺少 SHA256SUMS 时仍然安装（不推荐）
#   -h, --help                显示帮助
#
# 环境变量:
#   MOVIA_REPO           GitHub 仓库，默认 Codennnn/Movia-Releases
#   MOVIA_DOWNLOAD_BASE  自托管/镜像下载前缀（设置后跳过 GitHub API，需配合 --version）
#
# 设计边界（不要改）:
#   - 只从官方 GitHub Releases 或显式指定的镜像下载；下载后必须通过 SHA256SUMS 校验（缺失默认拒绝）。
#   - 应用必须由自签证书「Movia Dev」签名（证书指纹钉死在下方 MOVIA_SIGNER_SHA1），
#     防止 Release 被替换成用其它身份重新签名的包；换证书时同步修改这里与 docs/updater-release.md §2。
#   - 不关闭 SIP / Gatekeeper，不修改 TCC 数据库，不需要 sudo。
#   - 辅助功能授权无法由脚本完成：安装后由用户在「系统设置 → 隐私与安全性 → 辅助功能」手动勾选。
#   - 退出码 0 只表示已安装并启动，不代表已获得辅助功能授权（看输出的 accessibility=）。
set -u

REPO="${MOVIA_REPO:-Codennnn/Movia-Releases}"
WEB_ROOT="https://github.com/$REPO"
API_ROOT="https://api.github.com/repos/$REPO"

# 签名者身份与证书 SHA-1（security find-certificate -c "Movia Dev" -p | openssl x509 -noout -fingerprint -sha1）。
MOVIA_SIGNING_IDENTITY="Movia Dev"
MOVIA_SIGNER_SHA1="A6810BCC29BFEDB2F65DEC08D3F95D87FD99E439"

TAG=""
VERSION=""
ASSET=""
ASSET_URL=""
SUMS_URL=""
SUMS_AVAILABLE=""
BASE=""
VERSION_ARG=""
APP_DIR=""
NO_LAUNCH=0
OPEN_SETTINGS=0
DRY_RUN=0
ALLOW_MISSING_CHECKSUM=0
DOWNLOAD_BASE="${MOVIA_DOWNLOAD_BASE:-}"

MOUNT=""
TMP=""

log() { printf 'movia-install: %s\n' "$*" >&2; }
die() { printf 'movia-install: 错误: %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "缺少系统命令: $1"; }

# 签名校验：封存完整（--deep --strict）且签名者就是钉死的「Movia Dev」证书。
# 只做 --verify 的话，任何有效签名（包括 ad-hoc）都能通过；SHA256SUMS 与 DMG 同源，只防损坏不防替换。
verify_signature() {
  codesign --verify --deep --strict "$1" >/dev/null 2>&1 || return 1
  codesign --verify --deep --strict \
    -R="certificate leaf = H\"$MOVIA_SIGNER_SHA1\"" "$1" >/dev/null 2>&1
}

usage() {
  cat <<'EOF'
Movia 安装脚本（macOS / Apple Silicon）

用法:
  curl -fsSL https://raw.githubusercontent.com/Codennnn/Movia-Releases/main/install.sh | bash
  bash install.sh [选项]

选项:
  --version <x.y.z|vX.Y.Z>  安装指定版本（默认最新 Release）
  --app-dir <dir>           安装目录（默认 /Applications；不可写时退回 ~/Applications）
  --no-launch               安装后不启动 Movia
  --open-settings           启动后直接打开「辅助功能」设置页
  --dry-run                 只解析版本与下载地址，不下载、不安装
  --allow-missing-checksum  Release 缺少 SHA256SUMS 时仍然安装（不推荐）
  -h, --help                显示帮助

环境变量:
  MOVIA_REPO           GitHub 仓库，默认 Codennnn/Movia-Releases
  MOVIA_DOWNLOAD_BASE  自托管/镜像下载前缀（设置后跳过 GitHub API，需配合 --version）

说明:
  - 只从官方 GitHub Releases（或显式指定的镜像）下载；默认必须通过 SHA256SUMS 校验。
  - 不关闭 SIP / Gatekeeper，不修改 TCC 数据库，不需要 sudo。
  - 辅助功能授权无法由脚本完成：安装后在「系统设置 → 隐私与安全性 → 辅助功能」手动勾选。
  - 最后一步需要用户本人操作，Agent 不要代替用户完成授权。
  - 退出码: 0 安装并启动成功（不代表已授权）；1 环境不支持/下载/校验/安装失败；2 参数错误。
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --version)
      [ "$#" -ge 2 ] || die "--version 缺少参数"
      VERSION_ARG="$2"
      shift
      ;;
    --app-dir)
      [ "$#" -ge 2 ] || die "--app-dir 缺少参数"
      APP_DIR="$2"
      shift
      ;;
    --no-launch) NO_LAUNCH=1 ;;
    --open-settings) OPEN_SETTINGS=1 ;;
    --dry-run) DRY_RUN=1 ;;
    --allow-missing-checksum) ALLOW_MISSING_CHECKSUM=1 ;;
    -h|--help) usage; exit 0 ;;
    *)
      printf 'movia-install: 未知参数 %s（--help 查看用法）\n' "$1" >&2
      exit 2
      ;;
  esac
  shift
done

# ---------- 环境检查 ----------

need uname
[ "$(uname -s)" = "Darwin" ] || die "仅支持 macOS（当前系统: $(uname -s)）"

if [ "$(uname -m)" != "arm64" ]; then
  if [ "$(sysctl -n sysctl.proc_translated 2>/dev/null || true)" = "1" ]; then
    die "当前终端运行在 Rosetta 转译下；请在原生 arm64 终端中重新运行（Movia 仅提供 Apple Silicon 构建）"
  fi
  die "Movia 目前只提供 Apple Silicon (arm64) 构建，当前架构: $(uname -m)"
fi

MACOS_VER="$(sw_vers -productVersion 2>/dev/null || echo unknown)"
MACOS_MAJOR="${MACOS_VER%%.*}"
case "$MACOS_MAJOR" in
  ''|*[!0-9]*) ;;
  *)
    if [ "$MACOS_MAJOR" -lt 13 ]; then
      log "提示: macOS $MACOS_VER 低于 13，Movia 未在该版本验证，继续安装"
    fi
    ;;
esac

need curl
need grep
need sed
need awk
need head
need tr

# ---------- 解析 Release 与资产 ----------

fetch_json() {
  curl -fsS --max-time 25 \
    -H 'Accept: application/vnd.github+json' \
    -H 'X-GitHub-Api-Version: 2022-11-28' \
    "$1" 2>/dev/null
}

head_ok() {
  curl -fsIL --max-time 20 -o /dev/null "$1" 2>/dev/null
}

find_asset_by_name() {
  # 依次尝试：固定别名 → 带版本号 × 当前架构 → 任意 Movia*.dmg
  local candidate=""
  for candidate in "Movia_aarch64.dmg" "Movia_${VERSION}_aarch64.dmg"; do
    if head_ok "$BASE/$candidate"; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

resolve_release() {
  local json="" names="" candidate=""

  if [ -n "$DOWNLOAD_BASE" ]; then
    [ -n "$VERSION_ARG" ] || die "设置 MOVIA_DOWNLOAD_BASE 时必须同时用 --version 指定版本"
    TAG="v${VERSION_ARG#v}"
    VERSION="${TAG#v}"
    BASE="${DOWNLOAD_BASE%/}"
    ASSET="$(find_asset_by_name || true)"
    [ -n "$ASSET" ] || die "镜像 $BASE 下找不到 Movia_aarch64.dmg 或 Movia_${VERSION}_aarch64.dmg"
    ASSET_URL="$BASE/$ASSET"
    SUMS_URL="$BASE/SHA256SUMS"
    if head_ok "$SUMS_URL"; then SUMS_AVAILABLE=1; else SUMS_AVAILABLE=0; fi
    return 0
  fi

  if [ -n "$VERSION_ARG" ]; then
    TAG="v${VERSION_ARG#v}"
    json="$(fetch_json "$API_ROOT/releases/tags/$TAG" || true)"
  else
    json="$(fetch_json "$API_ROOT/releases/latest" || true)"
  fi

  if [ -n "$json" ]; then
    if [ -z "$TAG" ]; then
      TAG="$(printf '%s\n' "$json" | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
    fi
    names="$(printf '%s\n' "$json" | grep -o '"name"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/^.*:[[:space:]]*"//; s/"$//')"
    ASSET="$(printf '%s\n' "$names" | awk '/^Movia_aarch64\.dmg$/ {print; exit}')"
    [ -n "$ASSET" ] || ASSET="$(printf '%s\n' "$names" | awk '/^Movia_.*_aarch64\.dmg$/ {print; exit}')"
    [ -n "$ASSET" ] || ASSET="$(printf '%s\n' "$names" | awk '/^Movia.*\.dmg$/ {print; exit}')"
    if printf '%s\n' "$names" | grep -qx 'SHA256SUMS'; then
      SUMS_AVAILABLE=1
    else
      SUMS_AVAILABLE=0
    fi
  fi

  if [ -z "$TAG" ]; then
    # GitHub API 不可用（限流/网络）时退回跳转解析标签
    TAG="$(curl -fsSLI --max-time 25 -o /dev/null -w '%{url_effective}' "$WEB_ROOT/releases/latest" 2>/dev/null | awk -F/ '{print $NF}')"
    case "$TAG" in
      v[0-9]*) ;;
      *) die "无法解析最新版本（GitHub API 与跳转均失败），请检查网络，或用 --version 指定版本" ;;
    esac
  fi
  VERSION="${TAG#v}"

  BASE="$WEB_ROOT/releases/download/$TAG"
  [ -n "$ASSET" ] || ASSET="$(find_asset_by_name || true)"
  [ -n "$ASSET" ] || die "Release $TAG 中找不到 macOS (aarch64) DMG 安装包（查看 $WEB_ROOT/releases/tag/${TAG}）"

  ASSET_URL="$BASE/$ASSET"
  SUMS_URL="$BASE/SHA256SUMS"
  if [ -z "$SUMS_AVAILABLE" ]; then
    if head_ok "$SUMS_URL"; then SUMS_AVAILABLE=1; else SUMS_AVAILABLE=0; fi
  fi
}

resolve_release

if [ "$DRY_RUN" = "1" ]; then
  printf 'release: %s\n' "$TAG"
  printf 'asset:   %s\n' "$ASSET"
  printf 'url:     %s\n' "$ASSET_URL"
  if [ "$SUMS_AVAILABLE" = "1" ]; then
    printf 'sha256:  SHA256SUMS 可用\n'
  else
    printf 'sha256:  缺少 SHA256SUMS（安装会被拒绝，除非加 --allow-missing-checksum）\n'
  fi
  exit 0
fi

if [ "$SUMS_AVAILABLE" != "1" ]; then
  if [ "$ALLOW_MISSING_CHECKSUM" = "1" ]; then
    log "警告: Release $TAG 未提供 SHA256SUMS，按 --allow-missing-checksum 跳过下载校验"
  else
    die "Release $TAG 未提供 SHA256SUMS，无法校验下载内容，已停止安装。请先发布带 SHA256SUMS 的版本；如确认来源可信，可加 --allow-missing-checksum（不推荐）"
  fi
fi

for c in hdiutil shasum ditto codesign xattr open mktemp find pgrep pkill; do
  need "$c"
done

# ---------- 下载与校验 ----------

TMP="$(mktemp -d "${TMPDIR:-/tmp}/movia-install.XXXXXX")" || die "无法创建临时目录"
cleanup() {
  if [ -n "$MOUNT" ] && [ -d "$MOUNT" ]; then
    hdiutil detach "$MOUNT" -quiet >/dev/null 2>&1 || hdiutil detach "$MOUNT" -force -quiet >/dev/null 2>&1 || true
  fi
  MOUNT=""
  if [ -n "$TMP" ] && [ -d "$TMP" ]; then
    rm -rf "$TMP"
  fi
  TMP=""
}
trap cleanup EXIT
trap 'exit 130' INT TERM

if [ "$SUMS_AVAILABLE" = "1" ]; then
  curl -fsSL --retry 3 --retry-delay 1 --connect-timeout 20 -o "$TMP/SHA256SUMS" "$SUMS_URL" \
    || die "下载 SHA256SUMS 失败: $SUMS_URL"
fi

log "下载 ${ASSET}（${TAG}）…"
if [ -t 2 ]; then CURL_PROGRESS="--progress-bar"; else CURL_PROGRESS="-sS"; fi
# shellcheck disable=SC2086
curl -fL --retry 3 --retry-delay 1 --connect-timeout 20 $CURL_PROGRESS -o "$TMP/$ASSET" "$ASSET_URL" \
  || die "下载失败: $ASSET_URL"

if [ "$SUMS_AVAILABLE" = "1" ]; then
  EXPECTED="$(awk -v f="$ASSET" '{n=$2; sub(/^\*/,"",n); if (n==f) {print $1; exit}}' "$TMP/SHA256SUMS")"
  [ -n "$EXPECTED" ] || die "SHA256SUMS 中没有 $ASSET 的记录，拒绝安装"
  ACTUAL="$(shasum -a 256 "$TMP/$ASSET" | awk '{print $1}')"
  EXPECTED_LC="$(printf '%s' "$EXPECTED" | tr 'A-F' 'a-f')"
  ACTUAL_LC="$(printf '%s' "$ACTUAL" | tr 'A-F' 'a-f')"
  if [ "$ACTUAL_LC" != "$EXPECTED_LC" ]; then
    die "SHA-256 校验失败：期望 ${EXPECTED_LC}，实际 ${ACTUAL_LC}。下载内容可能损坏或被篡改，已中止"
  fi
  log "SHA-256 校验通过（${ACTUAL_LC}）"
else
  log "警告: 未校验下载内容（Release 缺少 SHA256SUMS）"
fi

# ---------- 挂载并检查包内容 ----------

MOUNT="$TMP/mnt"
mkdir -p "$MOUNT" || die "无法创建挂载点"
hdiutil attach -nobrowse -noautoopen -readonly -quiet -mountpoint "$MOUNT" "$TMP/$ASSET" >/dev/null 2>&1 \
  || die "挂载 DMG 失败（文件可能损坏）: $ASSET"

SRC_APP=""
for candidate in "$MOUNT"/*.app; do
  if [ -d "$candidate" ]; then SRC_APP="$candidate"; break; fi
done
[ -n "$SRC_APP" ] || die "DMG 中没有找到 .app 安装包"

BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$SRC_APP/Contents/Info.plist" 2>/dev/null || true)"
[ "$BUNDLE_ID" = "com.movia.app" ] || die "应用标识异常（期望 com.movia.app，实际 ${BUNDLE_ID:-空}），拒绝安装"

EXEC_NAME="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$SRC_APP/Contents/Info.plist" 2>/dev/null || true)"
[ -n "$EXEC_NAME" ] || EXEC_NAME="movia"

verify_signature "$SRC_APP" \
  || die "应用签名校验失败：下载内容可能损坏、被改动，或不是由「$MOVIA_SIGNING_IDENTITY」签名的官方构建，拒绝安装"

# ---------- 选择安装目录 ----------

[ -n "$APP_DIR" ] || APP_DIR="/Applications"
if [ ! -d "$APP_DIR" ]; then
  if [ "$APP_DIR" = "/Applications" ]; then
    APP_DIR="$HOME/Applications"
  fi
  mkdir -p "$APP_DIR" 2>/dev/null || die "无法创建安装目录: $APP_DIR"
fi
if [ ! -w "$APP_DIR" ]; then
  if [ "$APP_DIR" = "/Applications" ]; then
    APP_DIR="$HOME/Applications"
    mkdir -p "$APP_DIR" 2>/dev/null || die "无法创建目录 ${APP_DIR}（且 /Applications 不可写）"
    log "/Applications 不可写，改装到 $APP_DIR"
  else
    die "安装目录不可写: $APP_DIR"
  fi
fi
APP_DEST="$APP_DIR/Movia.app"

stop_running() {
  local pat i
  if [ "$APP_DEST" = "/Applications/Movia.app" ]; then
    pat='Movia\.app/Contents/MacOS/'
  else
    pat="$APP_DEST/Contents/MacOS/"
  fi
  pgrep -f "$pat" >/dev/null 2>&1 || return 0
  log "退出运行中的 Movia …"
  pkill -f "$pat" 2>/dev/null || true
  i=0
  while [ "$i" -lt 40 ] && pgrep -f "$pat" >/dev/null 2>&1; do
    sleep 0.1
    i=$((i + 1))
  done
  if pgrep -f "$pat" >/dev/null 2>&1; then
    pkill -9 -f "$pat" 2>/dev/null || true
    sleep 0.3
  fi
  return 0
}

# ---------- 安装（暂存后原子替换，失败可回滚旧版本） ----------

stop_running

STAGE="$APP_DIR/.movia-install.$$"
rm -rf "$STAGE"
mkdir -p "$STAGE" || die "无法创建暂存目录: $STAGE"
if ! ditto "$SRC_APP" "$STAGE/Movia.app"; then
  rm -rf "$STAGE"
  die "拷贝应用失败"
fi

HAD_OLD=0
if [ -e "$APP_DEST" ]; then
  if ! mv "$APP_DEST" "$STAGE/Movia.old.app" 2>/dev/null; then
    rm -rf "$STAGE"
    die "无法移走旧版本（是否仍在运行？）: $APP_DEST"
  fi
  HAD_OLD=1
fi

if ! mv "$STAGE/Movia.app" "$APP_DEST" 2>/dev/null; then
  if [ "$HAD_OLD" = "1" ] && [ -e "$STAGE/Movia.old.app" ]; then
    mv "$STAGE/Movia.old.app" "$APP_DEST" 2>/dev/null || true
  fi
  rm -rf "$STAGE"
  die "替换安装失败，已尝试还原旧版本"
fi
rm -rf "$STAGE"

# curl 下载的文件不带隔离属性；这里防御性清理一次（不触碰 SIP / Gatekeeper 全局设置）
xattr -dr com.apple.quarantine "$APP_DEST" >/dev/null 2>&1 || true

verify_signature "$APP_DEST" \
  || log "警告: 安装后签名校验失败（应为「$MOVIA_SIGNING_IDENTITY」签名），应用可能无法正常启动: $APP_DEST"

hdiutil detach "$MOUNT" -quiet >/dev/null 2>&1 || hdiutil detach "$MOUNT" -force -quiet >/dev/null 2>&1 || true
MOUNT=""
rm -rf "$TMP"
TMP=""

# ---------- 启动与权限状态 ----------

if [ "$NO_LAUNCH" = "0" ]; then
  if open "$APP_DEST" >/dev/null 2>&1; then
    log "已启动 Movia"
    sleep 0.8
  else
    log "警告: 自动启动失败，可稍后手动打开 $APP_DEST"
  fi
fi

if [ "$OPEN_SETTINGS" = "1" ]; then
  open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility" >/dev/null 2>&1 || true
fi

PERM_ACCESSIBILITY="unknown"
PERM_INPUT="unknown"
PERM_SCREEN="unknown"
EXEC_PATH="$APP_DEST/Contents/MacOS/$EXEC_NAME"

if [ -x "$EXEC_PATH" ]; then
  PERM_OUT="$("$EXEC_PATH" --check-permissions 2>/dev/null || true)"
  perm_val() { printf '%s\n' "$PERM_OUT" | awk -F= -v k="$1" '$1==k {print $2; exit}'; }
  v="$(perm_val accessibility)"; [ -n "$v" ] && PERM_ACCESSIBILITY="$v"
  v="$(perm_val input_monitoring)"; [ -n "$v" ] && PERM_INPUT="$v"
  v="$(perm_val screen_recording)"; [ -n "$v" ] && PERM_SCREEN="$v"
fi

perm_label() {
  case "$1" in
    1) printf '已授权' ;;
    0) printf '未授权' ;;
    *) printf '未知' ;;
  esac
}

printf '\n' >&2
printf 'Movia 已安装到 %s（版本 %s）\n' "$APP_DEST" "$VERSION" >&2
printf '  辅助功能: %s（必须）  输入监控: %s（可选）  屏幕录制: %s（可选，用到截图时再授权）\n' \
  "$(perm_label "$PERM_ACCESSIBILITY")" "$(perm_label "$PERM_INPUT")" "$(perm_label "$PERM_SCREEN")" >&2

if [ "$PERM_ACCESSIBILITY" = "1" ]; then
  printf '辅助功能已授权，可以直接使用。若刚授权完仍不生效，请退出并重新打开 Movia。\n' >&2
else
  cat >&2 <<EOF

下一步只剩系统授权（必须由用户本人在系统设置中完成，任何脚本/Agent 都不能代替）：
  1. 在 Movia 引导窗口点「打开系统设置」；或手动执行：
     open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
  2. 在「系统设置 → 隐私与安全性 → 辅助功能」中打开 Movia 的开关（需要输入登录密码）。
  3. 回到 Movia，按引导页提示完成（如提示，点「重启引擎」）。

授权状态可用下面的命令轮询，输出 accessibility=1 即完成：
  "$EXEC_PATH" --check-permissions
EOF
fi

printf 'installed=1 path=%s version=%s accessibility=%s input_monitoring=%s screen_recording=%s\n' \
  "$APP_DEST" "$VERSION" "$PERM_ACCESSIBILITY" "$PERM_INPUT" "$PERM_SCREEN"
exit 0

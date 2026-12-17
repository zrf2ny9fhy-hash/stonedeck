#!/bin/bash
# 安装/更新到固定路径，避免每次从下载目录或不同副本启动导致权限归属混乱。
# 可选 --reset-screen-permission：仅首次从旧 ad-hoc 授权迁移时使用，会清除一次
# stonedeck 的 ScreenCapture 授权，然后重新打开 App。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RESET=0
if [ "${1:-}" = "--reset-screen-permission" ]; then
    RESET=1
    shift
fi

SOURCE="${1:-$ROOT/dist/stonedeck.app}"
DEST="${STONEDECK_APP_DEST:-/Applications/stonedeck.app}"

if [ ! -d "$SOURCE" ] && [ -f "$SOURCE" ] && [[ "$SOURCE" == *.zip ]]; then
    TEMP_DIR="$(mktemp -d /tmp/stonedeck-install.XXXXXX)"
    trap 'rm -rf "$TEMP_DIR"' EXIT
    ditto -x -k "$SOURCE" "$TEMP_DIR"
    SOURCE="$TEMP_DIR/stonedeck.app"
fi
if [ ! -d "$SOURCE" ]; then
    echo "找不到要安装的 App 或 zip：$SOURCE" >&2
    exit 1
fi

if [ ! -w "$(dirname "$DEST")" ]; then
    DEST="$HOME/Applications/stonedeck.app"
fi
case "$DEST" in
    /Applications/stonedeck.app|"$HOME"/Applications/stonedeck.app) ;;
    *)
        echo "拒绝安装到非预期路径：$DEST" >&2
        exit 1
        ;;
esac

if [ "$RESET" = "1" ]; then
    echo "==> 清除旧的 ScreenCapture 授权（仅做一次）"
    tccutil reset ScreenCapture app.emberstone.mac >/dev/null 2>&1 || true
fi

echo "==> 安装到固定路径 $DEST"
pkill -f "$DEST/Contents/MacOS/stonedeck" 2>/dev/null || true
mkdir -p "$(dirname "$DEST")"
rm -rf "$DEST"
ditto "$SOURCE" "$DEST"
xattr -dr com.apple.quarantine "$DEST" 2>/dev/null || true

echo "==> 签名身份"
codesign -dvv "$DEST" 2>&1 | grep -E 'Identifier=|TeamIdentifier=|Authority=' | head -8 || true
codesign -d -r- "$DEST" 2>&1 | grep designated || true

echo "==> 打开 App"
open -n "$DEST"
echo "完成。首次安装需在系统设置授予屏幕录制权限；之后只要使用同一签名的更新覆盖安装，授权会保留。"

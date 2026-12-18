#!/bin/bash
# 此脚本也作为安装包内的“安装或更新.command”运行。正式路径只有一个。
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
DEST=/Applications/stonedeck.app
EXE=Contents/MacOS/stonedeck
RESET=0
if [[ ${1:-} == --reset-screen-permission ]]; then RESET=1; shift; fi
DISTRIBUTED=0
if [[ $(basename "$0") == 安装或更新.command && $# == 0 ]]; then
    SOURCE="$HERE/stonedeck.app"
    DISTRIBUTED=1
elif [[ $# == 0 ]]; then
    VERSION=$(sed -n 's/^VERSION="\(.*\)"/\1/p' "$HERE/package_app.sh")
    SOURCE="$HERE/../dist/stonedeck-v$VERSION-macOS.zip"
else
    SOURCE="$1"
fi
fail() { echo "$*" >&2; exit 1; }
[[ ! -L "$DEST" && -w /Applications ]] || fail "无法写入固定安装位置，未创建其他副本"
WORK=$(mktemp -d /Applications/.stonedeck-update.XXXXXX)
STAGE="$WORK/stonedeck.app"
BACKUP="$WORK/old.bundle"
SWAPPED=0
cleanup() {
    local status=$?
    trap - EXIT
    if [[ $status -ne 0 ]]; then
        if [[ $SWAPPED == 1 && -d "$DEST" ]]; then
            pkill -f '^/Applications/stonedeck[.]app/Contents/MacOS/stonedeck( |$)' || true
            mv "$DEST" "$WORK/failed.bundle" || exit 1
        fi
        if [[ -d "$BACKUP" ]]; then
            [[ ! -e "$DEST" ]] || fail "原应用保留在 $BACKUP"
            mv "$BACKUP" "$DEST" || exit 1
            open "$DEST" || true
            echo "已恢复上一版本"
        fi
    fi
    rm -rf "$WORK"
    exit "$status"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
if [[ -f "$SOURCE" && "$SOURCE" == *.zip ]]; then
    ditto -x -k "$SOURCE" "$WORK/extract"
    SOURCE="$WORK/extract/stonedeck.app"
fi
[[ -d "$SOURCE" && ! -L "$SOURCE" ]] || fail "找不到 stonedeck 安装包"
ditto "$SOURCE" "$STAGE"
plist() { plutil -extract "$2" raw "$1/Contents/Info.plist"; }
verify_app() {
    [[ $(plist "$1" CFBundleIdentifier) == app.emberstone.mac &&
       $(plist "$1" CFBundleExecutable) == stonedeck &&
       $(plist "$1" CFBundleDisplayName) == stonedeck &&
       $(plist "$1" CFBundleName) == stonedeck ]] || fail "应用身份或名称不一致"
    codesign --verify --deep --strict "$1"
}
verify_app "$STAGE"
if [[ -e "$DEST" ]]; then
    verify_app "$DEST"
    REQUIREMENT=$(codesign -d -r- "$DEST" 2>&1 | sed -n 's/^designated => //p')
    [[ -n "$REQUIREMENT" ]] || fail "无法核对原应用签名"
    codesign --verify -R="$REQUIREMENT" "$STAGE"
    old=$(plist "$DEST" CFBundleShortVersionString)
    new=$(plist "$STAGE" CFBundleShortVersionString)
    [[ $(printf '%s\n' "$old" "$new" | sort -V | tail -1) == "$new" ]] || fail "已安装版本更新，取消降级"
fi
"$STAGE/$EXE" --rune-smoke
if [[ "$RESET" == 1 ]]; then tccutil reset ScreenCapture app.emberstone.mac; fi
pattern='^/Applications/stonedeck[.]app/Contents/MacOS/stonedeck( |$)'
if [[ -e "$DEST" ]]; then
    pkill -f "$pattern" || true
    for i in {1..40}; do pgrep -f "$pattern" >/dev/null || break; sleep 0.1; done
    if pgrep -f "$pattern" >/dev/null; then fail "旧程序仍在运行，保留原件"; fi
    mv "$DEST" "$BACKUP"
fi
mv "$STAGE" "$DEST"
SWAPPED=1
verify_app "$DEST"
open "$DEST"
sleep 5
[[ $(pgrep -f "$pattern" | wc -l | tr -d ' ') == 1 ]] || fail "启动检查未通过"
if [[ $DISTRIBUTED == 1 && ! "$SOURCE" -ef "$DEST" && -f "$SOURCE/$EXE" ]] && cmp -s "$SOURCE/$EXE" "$DEST/$EXE"; then
    /usr/bin/trash "$SOURCE" || echo "已安装，请移除解压目录里的副本"
fi
echo "已安装 $DEST"

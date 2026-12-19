#!/bin/zsh
# 构建 stonedeck.app（release）并打包为 zip。
# 用法：scripts/package_app.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

PRODUCT_NAME="stonedeck"
APP_NAME="stonedeck"
VERSION="2.2.14"
mkdir -p dist
BUILD_FLAGS=(--disable-sandbox)

echo "==> 编译 release"
swift build "${BUILD_FLAGS[@]}" -c release --product "$PRODUCT_NAME"
BIN_DIR="$(swift build "${BUILD_FLAGS[@]}" -c release --show-bin-path)"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "==> 渲染应用图标"
"$BIN_DIR/$PRODUCT_NAME" --render-icon "$WORK/icon_1024.png"
ICONSET="$WORK/AppIcon.iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" "$WORK/icon_1024.png" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  sips -z "$((size * 2))" "$((size * 2))" "$WORK/icon_1024.png" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$WORK/AppIcon.icns"

APP="$WORK/${APP_NAME}.app"
echo "==> 组装 ${APP_NAME}"

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/$PRODUCT_NAME" "$APP/Contents/MacOS/$APP_NAME"
cp "$WORK/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

RES_BUNDLE="$BIN_DIR/stonedeck_EmberstoneCore.bundle"
if [[ ! -d "$RES_BUNDLE" ]]; then
  RES_BUNDLE="$BIN_DIR/Emberstone_EmberstoneCore.bundle"
fi
if [[ ! -d "$RES_BUNDLE" ]]; then
  echo "找不到资源包：$BIN_DIR/stonedeck_EmberstoneCore.bundle" >&2
  exit 1
fi
# 资源包放进标准 Contents/Resources 位置（由 BundledResource 统一查找）。
cp -R "$RES_BUNDLE" "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>zh_CN</string>
	<key>CFBundleDisplayName</key>
	<string>stonedeck</string>
	<key>CFBundleExecutable</key>
	<string>${APP_NAME}</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	<key>CFBundleIdentifier</key>
	<string>app.emberstone.mac</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>${APP_NAME}</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>${VERSION}</string>
	<key>CFBundleVersion</key>
	<string>${VERSION}</string>
	<key>LSApplicationCategoryType</key>
	<string>public.app-category.utilities</string>
	<key>LSMinimumSystemVersion</key>
	<string>14.0</string>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSScreenCaptureUsageDescription</key>
	<string>stonedeck 只在套牌选择页识别当前选中的卡组，并在对局中识别鼠标悬停的手牌/场面卡牌；截图仅在内存中处理，不保存、不上传，也不采集麦克风或系统音频。</string>
	<key>NSPrincipalClass</key>
	<string>NSApplication</string>
	<key>NSHumanReadableCopyright</key>
	<string>stonedeck · 本地炉石记牌器</string>
</dict>
</plist>
PLIST
printf 'APPL????' > "$APP/Contents/PkgInfo"

# TCC 屏幕录制授权附着在代码签名身份上：固定使用同一张 Apple Development 证书，
# 避免 cdhash 变化导致 macOS 把更新后的 App 当作新 App。没有证书时默认拒绝 ad-hoc 构建。
SIGN_IDENTITY="${SIGN_IDENTITY:-}"
if [ -z "$SIGN_IDENTITY" ]; then
    PREFERRED_SIGN_SHA1="${STONEDECK_SIGN_SHA1:-F7B9BFAC3501A8DF1DD06219B3A92FCE99ECF128}"
    if security find-identity -v -p codesigning 2>/dev/null | grep -q "$PREFERRED_SIGN_SHA1"; then
        SIGN_IDENTITY="$PREFERRED_SIGN_SHA1"
    else
        SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk '/Apple Development/ { print $2; exit }')"
    fi
fi
if [ -n "$SIGN_IDENTITY" ]; then
    echo "==> 签名（${SIGN_IDENTITY}）"
    codesign --force --deep --sign "$SIGN_IDENTITY" --identifier app.emberstone.mac "$APP" >/dev/null
else
    if [ "${ALLOW_ADHOC:-0}" = "1" ]; then
        echo "==> 临时签名（ad-hoc；仅用于无证书环境，不能保持屏幕录制授权）"
        codesign --force --deep --sign - --identifier app.emberstone.mac "$APP" >/dev/null
    else
        echo "找不到 Apple Development 证书：为保证更新后屏幕录制授权不丢失，拒绝 ad-hoc 签名。设置 ALLOW_ADHOC=1 仅用于临时构建。" >&2
        exit 1
    fi
fi
codesign --verify --deep --strict "$APP" >/dev/null
REQUIREMENT="$(codesign -d -r- "$APP" 2>&1 | sed -n 's/^designated => //p')"
echo "签名校验通过"
echo "designated requirement: $REQUIREMENT"

echo "==> 验证应用包内的死亡骑士符文"
"$APP/Contents/MacOS/$PRODUCT_NAME" --rune-smoke
if [[ -n "${STONEDECK_PREVIEWS:-}" ]]; then
    "$APP/Contents/MacOS/$PRODUCT_NAME" --resize-smoke
    "$APP/Contents/MacOS/$PRODUCT_NAME" --demo-smoke 10
    "$APP/Contents/MacOS/$PRODUCT_NAME" --snapshot "$STONEDECK_PREVIEWS"
fi
echo "==> 压缩分发 zip"
mkdir "$WORK/release"
mv "$APP" "$WORK/release/"
cp scripts/install_local_app.sh "$WORK/release/安装或更新.command"
chmod +x "$WORK/release/安装或更新.command"
ZIP="dist/${APP_NAME}-v${VERSION}-macOS.zip"
ditto -c -k --norsrc "$WORK/release" "$WORK/release.zip"
unzip -tq "$WORK/release.zip"
mv -f "$WORK/release.zip" "$ZIP"
du -sh "$ZIP"

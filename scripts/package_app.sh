#!/bin/zsh
# 构建 stonedeck.app（release）并打包为 zip。
# 用法：scripts/package_app.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

PRODUCT_NAME="stonedeck"
APP_NAME="stonedeck"
VERSION="1.3.1"
APP="dist/${APP_NAME}.app"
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

echo "==> 组装 ${APP}"
rm -rf "$APP"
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
# 资源包放进标准 Contents/Resources 位置（Bundle.module 在 .app 内会按 bundleURL 找到它）。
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
	<string>stonedeck v1.3.1 · 本地炉石记牌器</string>
</dict>
</plist>
PLIST
printf 'APPL????' > "$APP/Contents/PkgInfo"

# 优先使用本机的 Apple Development 证书：同一签名重新打包后，macOS 屏幕录制授权
# 不会因为 cdhash 变化而失效。没有可用证书的环境再退回 ad-hoc。
SIGN_IDENTITY="${SIGN_IDENTITY:-}"
if [ -z "$SIGN_IDENTITY" ]; then
    # 同名证书可能有两份；用 SHA-1 指纹指定第一份，避免 codesign 报 ambiguous。
    SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk '/Apple Development/ { print $2; exit }')"
fi
if [ -n "$SIGN_IDENTITY" ]; then
    echo "==> 签名（$SIGN_IDENTITY）"
    codesign --force --deep --sign "$SIGN_IDENTITY" "$APP" >/dev/null
else
    echo "==> 临时签名（ad-hoc）"
    codesign --force --deep --sign - "$APP" >/dev/null
fi
codesign --verify --deep --strict "$APP" >/dev/null
echo "签名校验通过"

echo "==> 压缩分发 zip"
ditto -c -k --norsrc --keepParent "$APP" "dist/${APP_NAME}-v${VERSION}-macOS.zip"

echo "完成：$ROOT/$APP"
du -sh "$APP" "dist/${APP_NAME}-v${VERSION}-macOS.zip"

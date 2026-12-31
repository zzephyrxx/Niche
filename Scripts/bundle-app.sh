#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_CONFIG="${1:-release}"
APP_NAME="Niche"
APP_BUNDLE="$ROOT_DIR/build/${APP_NAME}.app"
VERSION="${NICHE_VERSION:-0.3.0}"
BUILD_NUMBER="${NICHE_BUILD_NUMBER:-1}"
SIGN_IDENTITY="${NICHE_SIGN_IDENTITY:-}"
RUN_TEST_APP=false

cd "$ROOT_DIR"
if [[ "$BUILD_CONFIG" == test ]]; then
    if pgrep -x -u "$(id -u)" Niche >/dev/null; then
        echo "Niche 正在运行，请先退出，避免两个实例同时管理菜单栏。" >&2
        exit 1
    fi
    RUN_TEST_APP=true
    BUILD_CONFIG=release
    if [[ -z "$SIGN_IDENTITY" ]]; then
        SIGN_IDENTITY="$(security find-identity -v -p codesigning | awk '/"Apple Development: / {print $2}')"
        if [[ -z "$SIGN_IDENTITY" || "$SIGN_IDENTITY" == *$'\n'* ]]; then
            echo "请用 NICHE_SIGN_IDENTITY 指定签名证书，或用 - 选择临时签名。" >&2
            exit 1
        fi
    fi
    swift test
fi
swift build -c "$BUILD_CONFIG" --product "$APP_NAME"

BIN_DIR="$(swift build -c "$BUILD_CONFIG" --show-bin-path)"
BIN_PATH="$BIN_DIR/${APP_NAME}"
if [[ ! -f "$BIN_PATH" ]]; then
    BIN_PATH="$ROOT_DIR/.build/${BUILD_CONFIG}/${APP_NAME}"
fi

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources/icons"
cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
if [[ -d "$ROOT_DIR/icons" ]]; then
    cp "$ROOT_DIR/icons/"*.svg "$APP_BUNDLE/Contents/Resources/icons/" 2>/dev/null || true
fi

# Generate crisp macOS AppIcon.icns directly from Niche-Peek.svg
if [[ -f "$ROOT_DIR/icons/Niche-Peek.svg" && -f "$ROOT_DIR/Scripts/generate-app-icon.swift" ]]; then
    swift "$ROOT_DIR/Scripts/generate-app-icon.swift" \
        "$ROOT_DIR/icons/Niche-Peek.svg" \
        "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
fi

cat > "$APP_BUNDLE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>zh-Hans</string>
        <string>en</string>
    </array>
    <key>CFBundleDisplayName</key>
    <string>Niche</string>
    <key>CFBundleExecutable</key>
    <string>Niche</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>dev.niche.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Niche</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSScreenCaptureUsageDescription</key>
    <string>Niche 可根据清透玻璃背后的亮度调整文字颜色，画面仅在本机处理，不保存、不上传。</string>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
</dict>
</plist>
PLIST

codesign --force --sign "${SIGN_IDENTITY:--}" "$APP_BUNDLE"
codesign --verify --strict "$APP_BUNDLE"
echo "Bundled: $APP_BUNDLE"
if [[ "$RUN_TEST_APP" == true ]]; then
    open "$APP_BUNDLE"
fi

#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Niche"
VERSION="${NICHE_VERSION:-0.1.0}"
ARCH="$(uname -m)"
DIST_DIR="$ROOT_DIR/dist"
DMG_NAME="${APP_NAME}-${VERSION}-macOS-${ARCH}.dmg"
FINAL_DMG="$DIST_DIR/$DMG_NAME"
SHA_FILE="${FINAL_DMG}.sha256"

cd "$ROOT_DIR"

APP_BUNDLE="$ROOT_DIR/build/${APP_NAME}.app"
if [[ "${1:-}" == --tested ]]; then
    echo "==> 1. Verifying the tested bundle without rebuilding or re-signing..."
    codesign --verify --deep --strict "$APP_BUNDLE"
    PLIST="$APP_BUNDLE/Contents/Info.plist"
    [[ "$(plutil -extract CFBundleIdentifier raw "$PLIST")" == dev.niche.app ]] &&
    [[ "$(plutil -extract CFBundleShortVersionString raw "$PLIST")" == "$VERSION" ]] || {
        echo "Error: Tested app identifier or version does not match." >&2
        exit 1
    }
elif [[ $# -eq 0 ]]; then
    echo "==> 1. Building fresh Release bundle (${APP_NAME}.app with Variant A AppIcon)..."
    NICHE_VERSION="$VERSION" "$ROOT_DIR/Scripts/bundle-app.sh" release
else
    echo "Usage: $0 [--tested]" >&2
    exit 1
fi

if [[ ! -d "$APP_BUNDLE" ]]; then
    echo "Error: $APP_BUNDLE not found" >&2
    exit 1
fi

echo "==> 2. Preparing DMG staging folder & Retina cover artwork..."
STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/niche-dmg-stage.XXXXXX")"
RW_DMG="$(mktemp -u "${TMPDIR:-/tmp}/niche-rw.XXXXXX.dmg")"
MOUNT_POINT=""

cleanup() {
    if [[ -n "$MOUNT_POINT" && -d "$MOUNT_POINT" ]]; then
        hdiutil detach "$MOUNT_POINT" -force >/dev/null 2>&1 || true
    fi
    rm -rf "$STAGING_DIR" "$RW_DMG"
}
trap cleanup EXIT

cp -R "$APP_BUNDLE" "$STAGING_DIR/${APP_NAME}.app"
ln -s /Applications "$STAGING_DIR/Applications"
mkdir -p "$STAGING_DIR/.background"

swift "$ROOT_DIR/Scripts/generate-dmg-cover.swift" \
    "$ROOT_DIR/icons/Niche-Peek.svg" \
    "$STAGING_DIR/.background/background.tiff"

# Hide .background directory on macOS Finder
chflags hidden "$STAGING_DIR/.background" 2>/dev/null || true
xattr -cr "$STAGING_DIR/${APP_NAME}.app" 2>/dev/null || true

mkdir -p "$DIST_DIR"
rm -f "$FINAL_DMG" "$SHA_FILE"

echo "==> 3. Creating writable DMG image..."
hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$STAGING_DIR" \
    -ov \
    -format UDRW \
    -fs HFS+ \
    "$RW_DMG" >/dev/null

echo "==> 4. Baking deterministic .DS_Store layout & custom Volume icon..."
ATTACH_OUT="$(hdiutil attach -readwrite -noverify -noautoopen "$RW_DMG")"
MOUNT_POINT="$(echo "$ATTACH_OUT" | awk -F'\t' '/\/Volumes\// {print $NF; exit}')"

if [[ -n "$MOUNT_POINT" && -d "$MOUNT_POINT" ]]; then
    # Set DMG volume icon to Niche AppIcon.icns
    if [[ -f "$APP_BUNDLE/Contents/Resources/AppIcon.icns" ]]; then
        cp "$APP_BUNDLE/Contents/Resources/AppIcon.icns" "$MOUNT_POINT/.VolumeIcon.icns"
        chflags hidden "$MOUNT_POINT/.VolumeIcon.icns" 2>/dev/null || true
        SetFile -c icnC "$MOUNT_POINT/.VolumeIcon.icns" 2>/dev/null || true
        SetFile -a C "$MOUNT_POINT" 2>/dev/null || true
    fi
    chflags hidden "$MOUNT_POINT/.background" 2>/dev/null || true

    # Write exact binary .DS_Store (window bounds, background TIFF alias, 96pt icons, exact coordinates)
    if command -v uv >/dev/null 2>&1; then
        uv run --with ds-store --with mac-alias \
            python3 "$ROOT_DIR/Scripts/write-dmg-dsstore.py" \
            "$MOUNT_POINT" ".background/background.tiff" "${APP_NAME}.app"
    elif python3 -c "import ds_store, mac_alias" 2>/dev/null; then
        python3 "$ROOT_DIR/Scripts/write-dmg-dsstore.py" \
            "$MOUNT_POINT" ".background/background.tiff" "${APP_NAME}.app"
    else
        echo "Warning: uv/ds_store not found; falling back to Finder AppleScript" >&2
        osascript >/dev/null 2>&1 <<APPLESCRIPT || true
tell application "Finder"
    tell disk "$APP_NAME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {340, 220, 1000, 648}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 96
        set background picture of viewOptions to file ".background:background.tiff"
        set position of item "${APP_NAME}.app" of container window to {188, 210}
        set position of item "Applications" of container window to {472, 210}
        close
    end tell
end tell
APPLESCRIPT
    fi

    # Prevent Spotlight / fsevents clutter inside mounted read-only DMG
    rm -rf "$MOUNT_POINT/.fseventsd" "$MOUNT_POINT/.Trashes" 2>/dev/null || true
    sync
    hdiutil detach "$MOUNT_POINT" -quiet
    MOUNT_POINT=""
fi

echo "==> 5. Compressing final read-only DMG (UDZO)..."
hdiutil convert "$RW_DMG" \
    -format UDZO \
    -imagekey zlib-level=9 \
    -o "$FINAL_DMG" >/dev/null

echo "==> 6. Verifying DMG & computing SHA-256..."
hdiutil verify "$FINAL_DMG" >/dev/null
(cd "$DIST_DIR" && shasum -a 256 "$DMG_NAME" > "$(basename "$SHA_FILE")")

echo ""
echo "✓ DMG Ready: $FINAL_DMG"
ls -lh "$FINAL_DMG"
cat "$SHA_FILE"

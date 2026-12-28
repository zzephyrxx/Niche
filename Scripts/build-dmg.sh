#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Niche"
VERSION="${NICHE_VERSION:-1.0.0}"
ARCH="$(uname -m)"
DIST_DIR="$ROOT_DIR/dist"
DMG_NAME="${APP_NAME}-${VERSION}-macOS-${ARCH}.dmg"
FINAL_DMG="$DIST_DIR/$DMG_NAME"
SHA_FILE="${FINAL_DMG}.sha256"

cd "$ROOT_DIR"

echo "==> 1. Building fresh Release bundle (${APP_NAME}.app)..."
NICHE_VERSION="$VERSION" "$ROOT_DIR/Scripts/bundle-app.sh" release

APP_BUNDLE="$ROOT_DIR/build/${APP_NAME}.app"
if [[ ! -d "$APP_BUNDLE" ]]; then
    echo "Error: $APP_BUNDLE not found" >&2
    exit 1
fi

echo "==> 2. Preparing DMG staging folder..."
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

# Clean extended attributes so Finder displays clean icons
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

# Mount writable DMG to set custom Volume icon & clean drag-to-Applications Finder layout
echo "==> 4. Styling DMG window layout..."
ATTACH_OUT="$(hdiutil attach -readwrite -noverify -noautoopen "$RW_DMG")"
MOUNT_POINT="$(echo "$ATTACH_OUT" | awk -F'\t' '/\/Volumes\// {print $NF; exit}')"

if [[ -n "$MOUNT_POINT" && -d "$MOUNT_POINT" ]]; then
    # Set DMG volume icon to Niche AppIcon.icns
    if [[ -f "$APP_BUNDLE/Contents/Resources/AppIcon.icns" ]]; then
        cp "$APP_BUNDLE/Contents/Resources/AppIcon.icns" "$MOUNT_POINT/.VolumeIcon.icns"
        SetFile -c icnC "$MOUNT_POINT/.VolumeIcon.icns" 2>/dev/null || true
        SetFile -a C "$MOUNT_POINT" 2>/dev/null || true
    fi

    # Best-effort Finder window geometry (skipped gracefully in headless sessions)
    osascript >/dev/null 2>&1 <<APPLESCRIPT || true
tell application "Finder"
    tell disk "$APP_NAME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {360, 220, 920, 560}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 96
        set position of item "${APP_NAME}.app" of container window to {165, 155}
        set position of item "Applications" of container window to {395, 155}
        close
        open
        update without registering applications
        delay 0.5
        close
    end tell
end tell
APPLESCRIPT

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

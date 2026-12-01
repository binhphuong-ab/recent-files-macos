#!/bin/bash
# Build "Recent Files.app" (bản macOS) từ Swift package. Chỉ Apple Silicon (arm64).
#   ./build.sh               build + cài vào /Applications
#   ./build.sh --no-install  chỉ build (build.noindex/Recent Files.app)
#
# Ký bằng chứng chỉ tự tạo "MiniDict Local Signing" (nếu có) để macOS nhớ quyền truy cập
# Desktop/Documents/Downloads qua các lần build; không có thì ký ad-hoc.
set -euo pipefail
cd "$(dirname "$0")"
APP_NAME="Recent Files"
EXEC_NAME="RecentFiles"
BUNDLE_ID="com.binhphuong-ab.recentfiles.mac"
# Mọi thứ build ra nằm trong build.noindex/: Spotlight bỏ qua thư mục có đuôi .noindex, nên
# bản tạm không hiện thành app thứ hai cạnh bản trong /Applications khi tìm bằng ⌘Space.
OUT="build.noindex"
BUNDLE_NAME="$APP_NAME.app"
BUNDLE="$OUT/$BUNDLE_NAME"
VERSION="1.0.0"
SIGN_ID="${SIGN_ID:-MiniDict Local Signing}"

echo "==> swift build"
swift build -c release --arch arm64 2>&1 | grep -v "search path .* not found" || true
BIN="$(swift build -c release --arch arm64 --show-bin-path)/$EXEC_NAME"
[ -x "$BIN" ] || { echo "build failed"; exit 1; }

echo "==> icon"
rm -rf "$OUT/AppIcon.iconset" && mkdir -p "$OUT"
swift tools/make-icon.swift "$OUT/AppIcon.iconset"
iconutil -c icns "$OUT/AppIcon.iconset" -o "$OUT/AppIcon.icns"

echo "==> bundle"
rm -rf "$BUNDLE"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"
cp "$BIN" "$BUNDLE/Contents/MacOS/$EXEC_NAME"
cp "$OUT/AppIcon.icns" "$BUNDLE/Contents/Resources/AppIcon.icns"

cat > "$BUNDLE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>                 <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>          <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>           <string>$BUNDLE_ID</string>
    <key>CFBundleVersion</key>              <string>$VERSION</string>
    <key>CFBundleShortVersionString</key>   <string>$VERSION</string>
    <key>CFBundlePackageType</key>          <string>APPL</string>
    <key>CFBundleExecutable</key>           <string>$EXEC_NAME</string>
    <key>CFBundleIconFile</key>             <string>AppIcon</string>
    <key>CFBundleDevelopmentRegion</key>    <string>vi</string>
    <key>LSMinimumSystemVersion</key>       <string>14.0</string>
    <key>LSArchitecturePriority</key>       <array><string>arm64</string></array>
    <key>NSHighResolutionCapable</key>      <true/>
    <key>LSApplicationCategoryType</key>    <string>public.app-category.productivity</string>
    <key>NSDesktopFolderUsageDescription</key>   <string>Để xem trước các file trên Desktop.</string>
    <key>NSDocumentsFolderUsageDescription</key> <string>Để xem trước các file trong Documents.</string>
    <key>NSDownloadsFolderUsageDescription</key> <string>Để xem trước các file trong Downloads.</string>
    <key>NSRemovableVolumesUsageDescription</key> <string>Để xem trước các file trên USB, ổ ngoài.</string>
    <key>NSNetworkVolumesUsageDescription</key>  <string>Để xem trước các file trên ổ mạng.</string>
</dict>
</plist>
PLIST

if security find-identity -v -p codesigning 2>/dev/null | grep -q "\"$SIGN_ID\""; then
    codesign --force --deep --sign "$SIGN_ID" "$BUNDLE"
else
    codesign --force --deep --sign - "$BUNDLE"
fi
echo "==> built $BUNDLE"

if [[ "${1:-}" != "--no-install" ]]; then
    osascript -e "quit app \"$APP_NAME\"" 2>/dev/null || true
    rm -rf "/Applications/$BUNDLE_NAME"
    cp -R "$BUNDLE" /Applications/
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/$BUNDLE_NAME"
    echo "==> installed /Applications/$BUNDLE_NAME"
fi

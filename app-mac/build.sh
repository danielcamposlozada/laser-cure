#!/bin/bash
# Arma "Laser Cure.app" y "LaserCure.dmg" en app-mac/dist/
set -euo pipefail
cd "$(dirname "$0")"
VERSION="${VERSION:-1.0.0}"
swift build -c release --product LaserCure --arch arm64 --arch x86_64
BIN="$(swift build -c release --product LaserCure --arch arm64 --arch x86_64 --show-bin-path)/LaserCure"
APP="dist/Laser Cure.app"
rm -rf dist && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/mapas"
cp "$BIN" "$APP/Contents/MacOS/LaserCure"
cp ../mapas/*.lcmap "$APP/Contents/Resources/mapas/"
# ícono (se genera desde Recursos/icono.svg si falta el .icns)
if [ ! -f Recursos/AppIcon.icns ]; then
  sips -s format png Recursos/icono.svg --out /tmp/lasercure_icon.png >/dev/null
  IS=/tmp/LaserCure.iconset; rm -rf $IS; mkdir $IS
  for s in 16 32 128 256 512; do
    sips -z $s $s /tmp/lasercure_icon.png --out $IS/icon_${s}x${s}.png >/dev/null
    sips -z $((s*2)) $((s*2)) /tmp/lasercure_icon.png --out $IS/icon_${s}x${s}@2x.png >/dev/null
  done
  iconutil -c icns $IS -o Recursos/AppIcon.icns
fi
cp Recursos/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Laser Cure</string>
  <key>CFBundleDisplayName</key><string>Laser Cure</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>es</string></array>
  <key>CFBundleIdentifier</key><string>com.noamdan.lasercure</string>
  <key>CFBundleExecutable</key><string>LaserCure</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.photography</string>
  <key>CFBundleDocumentTypes</key><array><dict>
    <key>CFBundleTypeName</key><string>Sony ARW</string>
    <key>CFBundleTypeRole</key><string>Editor</string>
    <key>LSHandlerRank</key><string>Alternate</string>
    <key>LSItemContentTypes</key><array><string>com.sony.arw-raw-image</string><string>public.folder</string></array>
  </dict></array>
</dict></plist>
PLIST
codesign --force --deep -s - "$APP"
# dmg con acceso directo a Aplicaciones
STAGE=$(mktemp -d); cp -R "$APP" "$STAGE/"; ln -s /Applications "$STAGE/Aplicaciones"
hdiutil create -volname "Laser Cure" -srcfolder "$STAGE" -ov -format UDZO dist/LaserCure.dmg >/dev/null
rm -rf "$STAGE"
echo "✅ dist/Laser Cure.app y dist/LaserCure.dmg ($VERSION)"

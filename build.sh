#!/bin/zsh
# Compila a Comuta e cria Comuta.app nesta pasta.
set -e
cd "${0:A:h}"
APP=Comuta.app/Contents
mkdir -p $APP/MacOS
swiftc -O -swift-version 5 -parse-as-library Sources/*.swift -o $APP/MacOS/Comuta
cat > $APP/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Comuta</string>
  <key>CFBundleIdentifier</key><string>local.comuta</string>
  <key>CFBundleExecutable</key><string>Comuta</string>
  <key>CFBundleVersion</key><string>3</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>NSAppleEventsUsageDescription</key><string>A Comuta usa isto para mudar o modo escuro, a Dock e esvaziar o lixo.</string>
</dict></plist>
PLIST
mkdir -p $APP/Resources && cp AppIcon.icns $APP/Resources/
# Com um certificado local estável, o macOS mantém as permissões entre compilações.
# Sem ele, usa uma assinatura anónima.
ID=$(security find-identity -p codesigning | awk '/"Assinatura local \(Comuta e Ilha\)"/ {print $2; exit}')
codesign --force --sign "${ID:--}" Comuta.app
echo "Pronto: $PWD/Comuta.app"

#!/bin/bash
# Pegel bauen und nach /Applications installieren.
#   ./build.sh                     prüfen, bauen, installieren, starten
#   ./build.sh bauen               prüfen und bauen, nichts installieren (.bau/Pegel.app)
#   ./build.sh pruefen             nur die DDC-Prüfung
#   ./build.sh vorschau <ordner>   Panel und Einblendung mit Beispieldaten als PNG
#   ./build.sh bedienung           Drehknopf mit Maus- und Radereignissen
set -euo pipefail
cd "$(dirname "$0")"
case "${1:-}" in
    ""|bauen|pruefen|bedienung) ;;
    vorschau) [ -n "${2:-}" ] || { echo "Zielordner fehlt: ./build.sh vorschau <ordner>"; exit 1; } ;;
    *) sed -n '2,/^set /{/^#/p;}' "$(basename "$0")"; exit 1 ;;
esac

SDK="$(xcrun --sdk macosx --show-sdk-path)"
BAU=.bau
APP="$BAU/Pegel.app"
ZIEL=/Applications/Pegel.app
QUELLEN=(Quellen/DDC.swift Quellen/Drehung.swift Quellen/Knopf.swift Quellen/Bildschirme.swift Quellen/Ton.swift Quellen/Tasten.swift Quellen/Einblendung.swift Quellen/Pegel.swift Quellen/Ansicht.swift)
mkdir -p "$BAU"

baue() { swiftc -O -parse-as-library -target arm64-apple-macos26.0 -sdk "$SDK" -import-objc-header Quellen/Bruecke.h "$@"; }

baue -o "$BAU/pruefung" Quellen/DDC.swift Quellen/Drehung.swift Tests/Pruefung.swift
"$BAU/pruefung"
[ "${1:-}" = pruefen ] && exit
if [ "${1:-}" = vorschau ]; then
    baue -D VORSCHAU -o "$BAU/vorschau" "${QUELLEN[@]}" Tests/Vorschau.swift
    mkdir -p "$2" && "$BAU/vorschau" "$2"
    exit
fi
if [ "${1:-}" = bedienung ]; then
    baue -D VORSCHAU -o "$BAU/bedienung" "${QUELLEN[@]}" Tests/Bedienung.swift
    "$BAU/bedienung"
    exit
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
baue -o "$APP/Contents/MacOS/Pegel" "${QUELLEN[@]}"
cp -R Ressourcen/Schrift Ressourcen/Pegel.icns Ressourcen/knopf-tinte.png Ressourcen/knopf-papier.png "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>ch.joel.pegel</string>
    <key>CFBundleName</key><string>Pegel</string>
    <key>CFBundleDisplayName</key><string>Pegel</string>
    <key>CFBundleExecutable</key><string>Pegel</string>
    <key>CFBundleIconFile</key><string>Pegel</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>$(date +%Y%m%d%H%M)</string>
    <key>CFBundleDevelopmentRegion</key><string>de</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <key>LSUIElement</key><true/>
    <key>ATSApplicationFontsPath</key><string>Schrift</string>
</dict>
</plist>
EOF
# Feste Signatur, damit macOS die Freigaben (Bedienungshilfen, Mikrofon) über Builds hinweg behält.
# Ohne eigenes Zertifikat ad hoc, dann fragt macOS nach jedem Bau neu:  SIGNATUR="Mein Zertifikat" ./build.sh
SIGNATUR="${SIGNATUR:--}"
codesign --force --sign "$SIGNATUR" "$APP"
[ "${1:-}" = bauen ] && exit

osascript -e 'tell application id "ch.joel.pegel" to quit' 2>/dev/null || true
for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -xq Pegel || break; sleep 0.5; done
# Erst die neue Fassung prüfen, dann die alte ersetzen.
rm -rf "$ZIEL.neu"
cp -R "$APP" "$ZIEL.neu"
codesign --verify --strict "$ZIEL.neu"
rm -rf "$ZIEL"
mv "$ZIEL.neu" "$ZIEL"
open "$ZIEL"
echo "Pegel installiert."

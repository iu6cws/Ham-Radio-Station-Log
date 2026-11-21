#!/bin/bash
# Compila "Log di Stazione.app" (Swift nativo) — IU6CWS
# Build "Log di Stazione.app" (native Swift)
#
# Uso / Usage:   ./compila.sh            (Apple Silicon, es. Mac mini M4)
#                ./compila.sh universale (Apple Silicon + Intel)
set -e
cd "$(dirname "$0")"

if ! command -v swiftc >/dev/null 2>&1; then
  echo "Manca il compilatore Swift / Swift compiler missing."
  echo "Installa gli strumenti da riga di comando / Install the command line tools:"
  echo "    xcode-select --install"
  exit 1
fi

APP="build/Log di Stazione.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

compila() {   # $1 = architettura / architecture
  swiftc -O -parse-as-library -target "$1-apple-macos11.0" \
    -o "build/LogStazione-$1" Sorgenti/main.swift \
    -framework Cocoa -framework WebKit -lsqlite3
}

echo "Compilo / Building…"
if [ "$1" = "universale" ] || [ "$1" = "universal" ]; then
  compila arm64
  compila x86_64
  lipo -create -output "$APP/Contents/MacOS/LogStazione" build/LogStazione-arm64 build/LogStazione-x86_64
else
  compila arm64
  mv build/LogStazione-arm64 "$APP/Contents/MacOS/LogStazione"
fi
rm -f build/LogStazione-*

cp Risorse/Info.plist "$APP/Contents/"
cp Risorse/registro.html Risorse/AppIcon.icns "$APP/Contents/Resources/"

# firma locale (ad-hoc), sufficiente per usarla su questo Mac
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true

echo
echo "Fatto / Done:  $(pwd)/$APP"
echo "Trascinala in Applicazioni / Drag it to Applications."
open -R "$APP" 2>/dev/null || true

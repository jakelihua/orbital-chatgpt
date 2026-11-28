#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="${1:-build/Orbital.app}"
contents="$app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources/ui"
cp Info.plist "$contents/Info.plist"
cp ui/index.html ui/style.css ui/studio.js ui/eclipse.jpg ui/observer.jpg ui/observer-line.jpg "$contents/Resources/ui/"
clang -fobjc-arc -O2 -mmacosx-version-min=13.0 -framework Cocoa -framework WebKit -framework UniformTypeIdentifiers DesktopOverlay.m main.m -o "$contents/MacOS/Orbital"
codesign --force --sign - "$app"

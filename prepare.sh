#!/bin/bash
# Builds the asset catalog (app icon + launch colour) that the Xcode project needs.
set -e
A=TorahCompanion/Assets.xcassets
mkdir -p "$A/AppIcon.appiconset" "$A/LaunchBG.colorset"
cat > "$A/Contents.json" <<'J'
{"info":{"author":"xcode","version":1}}
J
cat > "$A/AppIcon.appiconset/Contents.json" <<'J'
{"images":[{"filename":"icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}
J
cat > "$A/LaunchBG.colorset/Contents.json" <<'J'
{"colors":[{"color":{"color-space":"srgb","components":{"red":"0.969","green":"0.945","blue":"0.902","alpha":"1.000"}},"idiom":"universal"}],"info":{"author":"xcode","version":1}}
J
python3 -m pip install --quiet pillow
python3 make_icon.py "$A/AppIcon.appiconset/icon.png"

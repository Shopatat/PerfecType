#!/usr/bin/env bash
# Compile le banc d'essai du clavier et le lance dans un simulateur (workflow « Appli iPhone », job « banc-clavier »).
# Les images sortent en petit dans le journal (lignes « CAPTURE nom base64 »).
set -euo pipefail
cd "$(dirname "$0")/../.."
S="${RUNNER_TEMP:-/tmp}/banc"; APP="$S/Banc.app"; ID=fr.shopatat.perfectype.banc
rm -rf "$S"; mkdir -p "$APP"
xcrun -sdk iphonesimulator swiftc -swift-version 5 -parse-as-library -target "$(uname -m)-apple-ios17.0-simulator" \
  appli-ios/ios/App/App/Partage.swift appli-ios/ios/App/Clavier/KeyboardViewController.swift outils/banc-clavier/Banc.swift -o "$APP/Banc" 2>&1 | grep -E "error" -A4 && exit 1
cat > "$APP/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleExecutable</key><string>Banc</string><key>CFBundleIdentifier</key><string>$ID</string>
<key>CFBundleName</key><string>Banc</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>CFBundleShortVersionString</key><string>1</string>
<key>UILaunchScreen</key><dict/><key>MinimumOSVersion</key><string>17.0</string></dict></plist>
P
codesign -s - --force "$APP"
SIM=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; d=json.load(sys.stdin)["devices"]; print([x["udid"] for k in sorted(d) if "iOS" in k for x in d[k] if x["name"].startswith("iPhone")][-1])')
xcrun simctl bootstatus "$SIM" -b
xcrun simctl install "$SIM" "$APP"
xcrun simctl launch --console-pty "$SIM" $ID | tee "$S/journal.txt" || true
for f in "$(xcrun simctl get_app_container "$SIM" $ID data)"/Documents/*.png; do
  sips -Z 480 "$f" --out "$S/p.png" > /dev/null
  echo "CAPTURE $(basename "$f" .png) $(base64 -i "$S/p.png" | tr -d '\n')"
done
grep -q "BANC : tout est bon" "$S/journal.txt"

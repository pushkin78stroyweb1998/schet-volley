#!/usr/bin/env bash
set -euo pipefail
mkdir -p build/{full,phone}/Payload
xcodebuild build -project Schet.xcodeproj -scheme Schet -configuration Release -destination 'generic/platform=iOS' -derivedDataPath build/device CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO 2>&1 | tee build/device.log | awk '/error:|warning:|BUILD (SUCCEEDED|FAILED)/'
app=build/full/Payload/Schet.app
cp -R build/device/Build/Products/Release-iphoneos/Schet.app "$app"
watch="$app/Watch/SchetWatch.app"
widget="$app/PlugIns/ScoreWidget.appex"
test -s "$watch/SchetWatch" && test -s "$widget/ScoreWidget"
python3 - <<'PY'
import plistlib,pathlib
root=pathlib.Path('build/full/Payload/Schet.app')
def info(p):return plistlib.loads((p/'Info.plist').read_bytes())
a=info(root); w=info(root/'Watch/SchetWatch.app'); assert w['WKCompanionAppBundleIdentifier']==a['CFBundleIdentifier']; assert w['WKApplication'];assert a['NSHealthUpdateUsageDescription'] and a['NSHealthShareUsageDescription'] and a['NSSupportsLiveActivities'];print(a['CFBundleDisplayName'],w['CFBundleDisplayName'])
PY
codesign -f -s - "$widget"
codesign -f -s - "$watch"
phone=build/phone/Payload/Schet.app
mkdir -p "$phone"
rsync -a --exclude '/Watch/' "$app/" "$phone/"
test ! -e "$phone/Watch"
codesign -f -s - "$phone"
codesign -f -s - --entitlements App/Schet.entitlements "$app"
codesign -d --entitlements - "$app" 2>&1 | tee build/entitlements.log
grep -q healthkit build/entitlements.log
(cd build/full && zip -qry ../Schet-0.2.0-Watch.ipa Payload)
(cd build/phone && zip -qry ../Schet-0.2.0-iPhone.ipa Payload)
shasum -a 256 build/*.ipa

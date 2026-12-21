#!/usr/bin/env bash
set -euo pipefail
platform=$1
if [[ $platform == iOS ]]; then
  scheme=Schet; bundle=ru.lst.schet; action=test; sdk=iphonesimulator; screens=(setup live interval result history settings)
else
  scheme=SchetWatch; bundle=ru.lst.schet.watchkitapp; action=build; sdk=watchsimulator; screens=(setup live switch interval result)
fi
out=build/$platform
mkdir -p "$out"
xcrun simctl list devices available -j > "$out/devices.json"
if [[ $platform == watchOS ]] && ! grep -q 'Apple Watch' "$out/devices.json"; then
  xcodebuild -downloadPlatform watchOS
  xcrun simctl list devices available -j > "$out/devices.json"
fi
id=$(python3 - "$platform" "$out/devices.json" <<'PY'
import json,sys,re
p=sys.argv[1]; rows=[]
for rt,ds in json.load(open(sys.argv[2]))['devices'].items():
 if '.'+p+'-' not in rt:continue
 for d in ds:
  if not d['name'].startswith('iPhone' if p=='iOS' else 'Apple Watch'):continue
  rows.append((tuple(map(int,re.findall('[0-9]+',rt))),int(d['name'].endswith(' Pro') or '46mm' in d['name']),d['name'],d['udid']))
print(max(rows)[-1]);print(max(rows)[-2],file=sys.stderr)
PY
)
xcrun simctl bootstatus "$id" -b
xcodebuild "$action" -project Schet.xcodeproj -scheme "$scheme" -destination "id=$id" -derivedDataPath "$out/derived" CODE_SIGNING_ALLOWED=NO 2>&1 | tee "build/$platform.log" | awk '/error:|Test Case|Executed|SUCCEEDED|FAILED/'
app="$out/derived/Build/Products/Debug-$sdk/$scheme.app"
xcrun simctl install "$id" "$app"
xcrun simctl launch "$id" "$bundle" -demoScreen setup -themeID 0
sleep 6
mkdir -p "$out/shots"
for theme in 0 1 2 3 4; do
  for screen in "${screens[@]}"; do
    xcrun simctl launch --terminate-running-process "$id" "$bundle" -demoScreen "$screen" -themeID "$theme" -rallyEnabled YES
    sleep 4
    png="$out/shots/${platform}_${theme}_${screen}.png"
    if ! xcrun simctl io "$id" screenshot --display=1 "$png"; then
      xcrun simctl io "$id" screenshot "$png"
    fi
    test -s "$png"
  done
done
(cd "$out" && zip -qr "../${platform}.zip" shots)

#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != Darwin ]]; then
  echo "Нужна macOS с Xcode." >&2
  exit 1
fi
flutter pub get
flutter build ios --release --no-pub --no-codesign
app=build/ios/iphoneos/Runner.app
test -f "$app/Runner"
test -f "$app/Frameworks/App.framework/App"
test -f "$app/Frameworks/Flutter.framework/Flutter"
xcrun lipo "$app/Runner" -verify_arch arm64
plutil -lint "$app/Info.plist"
mkdir -p dist
tmp="$(mktemp -d "$PWD/build/ipa.XXXXXXXX")"
mkdir "$tmp/Payload"
ditto "$app" "$tmp/Payload/Runner.app"
(cd "$tmp" && COPYFILE_DISABLE=1 /usr/bin/zip -qry AirDropConnect.ipa Payload)
unzip -tq "$tmp/AirDropConnect.ipa"
mv "$tmp/AirDropConnect.ipa" dist/AirDropConnect.ipa
echo "Готово: $PWD/dist/AirDropConnect.ipa"

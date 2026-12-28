#!/usr/bin/env bash
# On a Mac, inside `nix develop`: builds the iPhone app and packs it as
# NomNom-iphone.ipa. An iPhone takes it only after it is signed again with an Apple
# account (docs/notes/milestone-5.md). Arguments go to the Flutter build.
set -euo pipefail
cd "$(dirname "$0")/.."
app=build/ios/iphoneos/Runner.app
flutter build ios --release --no-codesign "$@"

# "-" means without an Apple account. Signing tools read here that the app and the
# share sheet need a folder in common.
for part in "$app"/Frameworks/*; do codesign --force --sign - "$part"; done
codesign --force --sign - --entitlements ios/ShareExtension/ShareExtension.entitlements \
  "$app/PlugIns/ShareExtension.appex"
codesign --force --sign - --entitlements ios/Runner/Runner.entitlements "$app"
codesign --verify --deep --strict "$app"

rm -rf build/ipa NomNom-iphone.ipa
mkdir -p build/ipa/Payload
cp -R "$app" build/ipa/Payload/
(cd build/ipa && zip -qry ../../NomNom-iphone.ipa Payload)

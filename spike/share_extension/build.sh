#!/usr/bin/env bash
# On a Mac: copies the committed project, adds the share extension by script,
# builds it unsigned, and checks the extension is inside the app.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
# Files copied out of the Nix store are read-only.
trap 'chmod -R u+w "$work"; rm -rf "$work"' EXIT
git -C "$here/../.." archive HEAD | tar x -C "$work"
cp -R "$here/ShareExtension" "$work/ios/"
ruby "$here/add_share_extension.rb" "$work"

cd "$work"
flutter build ios --release --no-codesign
app=build/ios/iphoneos/Runner.app
ext=$app/PlugIns/ShareExtension.appex
read_plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$2/Info.plist"; }
for key in CFBundleIdentifier CFBundleShortVersionString CFBundleVersion; do
  echo "$key: app $(read_plist $key "$app"), extension $(read_plist $key "$ext")"
done
test "$(read_plist CFBundleVersion "$app")" = "$(read_plist CFBundleVersion "$ext")"
test "$(read_plist NSExtension:NSExtensionPointIdentifier "$ext")" = com.apple.share-services
file "$ext/ShareExtension" | grep arm64

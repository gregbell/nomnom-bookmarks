#!/usr/bin/env bash
# On a Mac, inside `nix develop`: builds NomNom.app with the nomnom command inside
# and packs it as NomNom-mac.zip. Arguments go to the Flutter and Dart builds.
set -euo pipefail
cd "$(dirname "$0")/.."
app=build/macos/Build/Products/Release/NomNom.app
flutter build macos --release "$@"

# Not next to the app's own program: "NomNom" and "nomnom" are one name on a Mac.
command=$app/Contents/Helpers/nomnom
mkdir -p "$(dirname "$command")"
dart compile exe "${@/--dart-define/--define}" packages/core/bin/nomnom.dart -o "$command"

# A new file breaks the signature, so sign again. "-" means without an Apple
# account: people have to allow the app once, in System Settings.
codesign --force --sign - "$command"
codesign --force --sign - --entitlements macos/Runner/Release.entitlements "$app"
codesign --verify --deep --strict "$app"
"$command" --help >/dev/null
ditto -c -k --keepParent "$app" NomNom-mac.zip

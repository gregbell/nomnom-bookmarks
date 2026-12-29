#!/usr/bin/env bash
# Packs the NomNom button as NomNom-chrome.zip. The same files are in
# build/extension, which "Load unpacked" in a browser accepts.
#   tool/pack-extension.sh          both
#   tool/pack-extension.sh folder   without the zip
#   tool/pack-extension.sh store    NomNom-chrome-store.zip, for the Web Store
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(sed -n 's/^version: \([0-9.]*\).*/\1/p' pubspec.yaml)
grep -q "\"version\": \"$version\"" extension/manifest.json ||
  { echo "extension/manifest.json does not say version $version" >&2; exit 1; }

out=build/extension zip=NomNom-chrome.zip
[ "${1:-}" = store ] && out=build/extension-store zip=NomNom-chrome-store.zip
rm -rf "$out" "$zip"
mkdir -p "$out/fonts"
cp -r extension/. "$out"
cp assets/fonts/{Gabarito,Onest}{.ttf,-OFL.txt} "$out/fonts"
[ "${1:-}" = folder ] && exit
if [ "${1:-}" = store ]; then
  # The key fixes the add-in's ID. The store gives out IDs itself, and refuses a
  # package that brings one.
  sed -i.bak '/^  "key": /d' "$out/manifest.json" && rm "$out/manifest.json.bak"
  if grep -q '"key"' "$out/manifest.json"; then echo "The key is still there" >&2; exit 1; fi
fi
(cd "$out" && zip -qrX "../../$zip" .)
echo "Packed $zip"

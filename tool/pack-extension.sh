#!/usr/bin/env bash
# Packs the NomNom button as NomNom-chrome.zip. The same files are in
# build/extension, which "Load unpacked" in a browser accepts.
#   tool/pack-extension.sh [folder]   "folder" leaves out the zip
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(sed -n 's/^version: \([0-9.]*\).*/\1/p' pubspec.yaml)
grep -q "\"version\": \"$version\"" extension/manifest.json ||
  { echo "extension/manifest.json does not say version $version" >&2; exit 1; }

out=build/extension
rm -rf "$out" NomNom-chrome.zip
mkdir -p "$out/fonts"
cp -r extension/. "$out"
cp assets/fonts/{Gabarito,Onest}{.ttf,-OFL.txt} "$out/fonts"
[ "${1:-}" = folder ] && exit
(cd "$out" && zip -qrX ../../NomNom-chrome.zip .)
echo "Packed NomNom-chrome.zip"

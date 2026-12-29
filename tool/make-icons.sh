#!/usr/bin/env bash
# Redraws every platform's app icon from assets/icon/*.svg.
# Run it inside `nix develop` after changing the artwork, then commit the result.
set -euo pipefail
cd "$(dirname "$0")/.."

square=assets/icon/icon.svg          # iPhone: Apple rounds the corners
rounded=assets/icon/icon-rounded.svg # everywhere else

png() { rsvg-convert --width "$3" --height "$3" "$1" --output "$2"; }

# iPhone: one opaque 1024 image, which Xcode scales. Apple rejects icons with alpha.
ios=ios/Runner/Assets.xcassets/AppIcon.appiconset
png "$square" "$ios/icon-1024.png" 1024
magick "$ios/icon-1024.png" -alpha off -define png:exclude-chunks=date,time "$ios/icon-1024.png"

# Android 7: plain images. Android 8 and up use the vector in res/drawable.
res=android/app/src/main/res
for pair in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  png "$rounded" "$res/mipmap-${pair%:*}/ic_launcher.png" "${pair#*:}"
done

# Mac: the shape fills 824 of 1024, following Apple's icon grid.
mac=macos/Runner/Assets.xcassets/AppIcon.appiconset
for size in 16 32 64 128 256 512 1024; do
  inner=$(((size * 824 + 512) / 1024))
  png "$rounded" "$mac/app_icon_$size.png" "$inner"
  magick "$mac/app_icon_$size.png" -background none -gravity center \
    -extent "${size}x$size" -define png:exclude-chunks=date,time "$mac/app_icon_$size.png"
done

# The button for Chrome. The Web Store wants the big one to be 96 with a clear edge.
for size in 16 32 48; do png "$rounded" "extension/icons/$size.png" "$size"; done
png "$rounded" extension/icons/128.png 96
magick extension/icons/128.png -background none -gravity center -extent 128x128 \
  -define png:exclude-chunks=date,time extension/icons/128.png
cp "$rounded" extension/icons/icon.svg

# Its pictures in the Web Store, which wants them without transparency.
for picture in tile:440 marquee:1400; do
  name=design/store/${picture%:*}
  rsvg-convert --width "${picture#*:}" --keep-aspect-ratio "$name.svg" --output "$name.png"
  magick "$name.png" -alpha off -define png:exclude-chunks=date,time "$name.png"
done

# Windows: one .ico with every size Explorer asks for.
tmp=$(mktemp -d)
trap 'rm -r "$tmp"' EXIT
sizes=(16 24 32 48 64 128 256)
for size in "${sizes[@]}"; do png "$rounded" "$tmp/$size.png" "$size"; done
icons=("${sizes[@]/#/$tmp/}")
magick "${icons[@]/%/.png}" windows/runner/resources/app_icon.ico

# Linux
cp "$rounded" linux/packaging/io.github.gregbell.nomnom.svg

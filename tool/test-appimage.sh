#!/usr/bin/env bash
# Runs the AppImage in plain Linux systems, where nothing from Nix can help it.
#   tool/test-appimage.sh <file.AppImage> <folder for pictures> [image…]
# Needs Docker.
set -euo pipefail
app=$(realpath "$1")
mkdir -p "$2" && out=$(realpath "$2")
shift 2

for system in "${@:-debian:13}"; do
  echo "== $system"
  docker run --rm -i -v "$app:/NomNom.AppImage:ro" -v "$out:/out" -e NAME="${system/:/-}" "$system" bash -euo pipefail <<'INSIDE'
export DEBIAN_FRONTEND=noninteractive APPIMAGE_EXTRACT_AND_RUN=1 # no FUSE in a container
apt-get -qq update >/dev/null
apt-get -qq install -y libgtk-3-0t64 libsecret-1-0 libgl1-mesa-dri libegl1 libgles2 xvfb xdotool imagemagick dbus fonts-dejavu-core >/dev/null 2>&1
export HOME=/root DISPLAY=:7
/NomNom.AppImage save https://example.com --title "Saved by the command" --tags one,two
Xvfb :7 -screen 0 1280x800x24 >/dev/null 2>&1 &
sleep 2
dbus-run-session /NomNom.AppImage >/tmp/log 2>&1 &
for _ in $(seq 60); do
  window=$(xdotool search --onlyvisible --name NomNom 2>/dev/null | head -1) && [ -n "$window" ] && break
  sleep 1
done
[ -n "${window:-}" ] || { cat /tmp/log; exit 1; }
sleep 5
import -window root "/out/$NAME.png"
echo "The window is open."
INSIDE
done

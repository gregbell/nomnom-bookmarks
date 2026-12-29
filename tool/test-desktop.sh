#!/usr/bin/env bash
# On GitHub's Mac and Windows machines: runs integration_test in the real app.
#   tool/test-desktop.sh macos|windows
# Pictures of the screen end up in build/desktop.
set -euo pipefail
cd "$(dirname "$0")/.."
[ -n "${CI:-}" ] || { echo "This would use up your own NomNom data." >&2; exit 1; }
out=$PWD/build/desktop
rm -rf "$out" && mkdir -p "$out"

# The test asks for a picture with a file, because a Mac does not let the app itself
# look at the screen.
picture() {
  if [ "$1" = macos ]; then
    screencapture -x "$2"
  else
    powershell -NoProfile -Command "
      Add-Type -AssemblyName System.Windows.Forms, System.Drawing
      \$screen = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
      \$picture = New-Object System.Drawing.Bitmap \$screen.Width, \$screen.Height
      \$pen = [System.Drawing.Graphics]::FromImage(\$picture)
      \$pen.CopyFromScreen(\$screen.Location, [System.Drawing.Point]::Empty, \$screen.Size)
      \$picture.Save('$(cygpath -w "$2")')"
  fi
}
while sleep 0.5; do
  for ask in "$out"/*.ask; do
    [ -e "$ask" ] || continue
    picture "$1" "${ask%.ask}.png" || echo "No picture of ${ask##*/}." >&2
    rm "$ask"
  done
done &
trap "kill $! 2>/dev/null || true" EXIT

# The app's window does not fit on the screen that the machine starts with.
[ "$1" != windows ] || powershell -NoProfile -Command \
  "Set-DisplayResolution -Width 1920 -Height 1080 -Force" || true

flutter test integration_test -d "$1" \
  --dart-define=NOMNOM_DEV_GITHUB=http://127.0.0.1:47900 \
  --dart-define=NOMNOM_DEV_CLIENT_ID=fake-id \
  --dart-define=NOMNOM_DEV_CLIENT_SECRET=fake-secret

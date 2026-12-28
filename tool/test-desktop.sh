#!/usr/bin/env bash
# On GitHub's Mac and Windows machines: runs integration_test in the real app.
#   tool/test-desktop.sh macos|windows
set -euo pipefail
cd "$(dirname "$0")/.."
[ -n "${CI:-}" ] || { echo "This would use up your own NomNom data." >&2; exit 1; }
flutter test integration_test -d "$1" \
  --dart-define=NOMNOM_DEV_GITHUB=http://127.0.0.1:47900 \
  --dart-define=NOMNOM_DEV_CLIENT_ID=fake-id \
  --dart-define=NOMNOM_DEV_CLIENT_SECRET=fake-secret

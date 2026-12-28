#!/usr/bin/env bash
# Two folders edit at once and sync through a real, private GitHub repo.
# Run: nix develop --command tool/test-real-sync.sh OWNER/TEST-REPO
# Adds and deletes links in that repo, so never point it at real bookmarks.
set -euo pipefail
export NOMNOM_DEV_REPO=${1:?Which test repo?}
case $NOMNOM_DEV_REPO in *test*) ;; *) echo "That does not look like a test repo" >&2; exit 1 ;; esac
NOMNOM_DEV_TOKEN=${NOMNOM_DEV_TOKEN:-$(gh auth token)}
export NOMNOM_DEV_TOKEN
cd "$(dirname "$0")/../packages/core"
exec dart run test/programs/real_sync.dart

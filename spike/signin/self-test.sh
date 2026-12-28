#!/usr/bin/env bash
# Runs signin.dart against fake_github.dart, with a private home folder.
set -euo pipefail
cd "$(dirname "$0")"
dart pub get >/dev/null
work=$(mktemp -d)
dart fake_github.dart &
fake=$!
trap 'kill $fake; rm -rf "$work"' EXIT
mkdir -p "$work/repo/spike/signin" "$work/share"
echo '{"GITHUB_CLIENT_ID":"fake-id","GITHUB_CLIENT_SECRET":"fake-secret"}' >"$work/repo/secrets.json"
cp -r .dart_tool pubspec.* signin.dart "$work/repo/spike/signin/"
browser=$PWD/fake_browser.sh
sleep 1
cd "$work/repo/spike/signin"
XDG_DATA_HOME=$work/share GITHUB_WEB=http://127.0.0.1:47900 GITHUB_API=http://127.0.0.1:47900 \
  SPIKE_BROWSER=$browser SPIKE_WAIT=10 dart signin.dart

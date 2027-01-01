#!/usr/bin/env bash
# On a Mac, inside `nix develop`: signs in, shares a page from Safari and looks for
# it in the app, in a simulator. GitHub is a stand-in on this Mac. Pictures and a
# recording end up in build/iphone.
set -euo pipefail
cd "$(dirname "$0")/.."
out=$PWD/build/iphone
rm -rf "$out" && mkdir -p "$out"

phone=$(xcrun simctl create nomnom "iPhone 17")
(cd packages/core && dart pub get --enforce-lockfile && exec dart run test/programs/demo_github.dart) >"$out/github.log" 2>&1 &
hub=$!
trap 'kill $hub 2>/dev/null || true; xcrun simctl delete "$phone"' EXIT

# Only writes the settings. xcodebuild builds the app along with the test.
flutter build ios --config-only --simulator --debug \
  --dart-define=NOMNOM_DEV_GITHUB=http://127.0.0.1:47900 \
  --dart-define=NOMNOM_DEV_CLIENT_ID=fake-id \
  --dart-define=NOMNOM_DEV_CLIENT_SECRET=fake-secret
xcrun simctl bootstatus "$phone" -b
curl --silent --show-error --retry 20 --retry-connrefused --retry-delay 1 http://127.0.0.1:47900/ >/dev/null
# Safari's very first start takes a minute or more on a new simulator, and this
# call may give up before that.
xcrun simctl openurl "$phone" http://127.0.0.1:47900/ || true

xcrun simctl io "$phone" recordVideo --codec h264 --force "$out/recording.mp4" &
film=$!
passed=true
xcodebuild test -workspace ios/Runner.xcworkspace -scheme Runner -configuration Debug \
  -destination "id=$phone" -only-testing:RunnerUITests \
  -resultBundlePath "$out/result.xcresult" >"$out/test.log" 2>&1 || passed=false
kill -INT $film
wait $film || true
xcrun xcresulttool export attachments --path "$out/result.xcresult" --output-path "$out/pictures" || true
if ! $passed; then
  grep -E "error:|is not on the screen|\*\* TEST" "$out/test.log" | head -40
  exit 1
fi

# The link has to reach GitHub too, not only the screen. Each year has its own file.
links=$(date -u +%Y).jsonl
curl --silent --fail -H 'authorization: Bearer token' \
  "http://127.0.0.1:47900/repos/you/bookmarks/contents/bookmarks/$links" >"$out/$links" || true
grep rust-lang.org "$out/$links"
echo "Shared from Safari, saved, and synced."

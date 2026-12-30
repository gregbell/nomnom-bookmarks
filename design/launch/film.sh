#!/usr/bin/env bash
# Makes the launch video from nothing: films the real app, draws the frames, plays
# the music. Needs Nix, and Chromium on the PATH (or CHROME=…) with the Noto fonts.
#   design/launch/film.sh
# The result is in build/launch/out: wide.mp4 for X, LinkedIn and YouTube, tall.mp4
# for Reels, Shorts and TikTok, and a cover for each.
#
# To change something: the timing is in beats.mjs, the pictures in stage.mjs, the
# music in music.mjs. `node design/launch/look.mjs wide /tmp/look 8 14.9` draws
# single moments, counted in beats.
set -euo pipefail
cd "$(dirname "$0")/../.."
[ "${1:-}" = inside ] || {
  nix develop --command flutter test design/launch/capture_test.dart
  exec nix shell --inputs-from . nixpkgs#ffmpeg nixpkgs#nodejs-slim --command "$0" inside
}
out=build/launch/out
mkdir -p "$out"
node design/launch/button.mjs
node design/launch/music.mjs build/launch/music.wav
for format in wide tall; do
  node design/launch/render.mjs "$format" build/launch/music.wav "$out/$format.mp4"
  node design/launch/look.mjs "$format" "$out" 14.9
  mv "$out/$format-014.9.png" "$out/$format-cover.png"
done

#!/usr/bin/env bash
# Tests the Linux keyring code against a keyring made for the test, a locked
# one, and none at all. Never touches yours.
# Run: nix develop --command nix shell --inputs-from . nixpkgs#gnome-keyring nixpkgs#dbus --command tool/test-keyring.sh
set -euo pipefail
cd "$(dirname "$0")/../packages/core"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

dart compile exe test/secret_service_test.dart -o "$work/test" >/dev/null
export HOME=$work/home XDG_RUNTIME_DIR=$work/run
export XDG_DATA_HOME=$HOME/data XDG_CONFIG_HOME=$HOME/config XDG_CACHE_HOME=$HOME/cache
unset WAYLAND_DISPLAY DISPLAY DBUS_SESSION_BUS_ADDRESS GNOME_KEYRING_CONTROL
mkdir -p "$HOME" "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"
export test="$work/test"

# A session bus that cannot start any service by itself.
cat >"$work/bus.conf" <<CONF
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig>
  <type>session</type>
  <listen>unix:tmpdir=$work</listen>
  <policy context="default">
    <allow send_destination="*" eavesdrop="true"/>
    <allow eavesdrop="true"/>
    <allow own="*"/>
  </policy>
</busconfig>
CONF

run() {
  echo "== keyring: $1"
  NOMNOM_TEST_KEYRING=$1 timeout 60 \
    dbus-run-session --config-file="$work/bus.conf" -- bash -euc "$2"' "$test"'
}
# These expand in the inner shell.
# shellcheck disable=SC2016
{
  run none ''
  run locked 'gnome-keyring-daemon --start --components=secrets >/dev/null 2>&1; sleep 1;'
  run open 'printf test | gnome-keyring-daemon --unlock --components=secrets >/dev/null 2>&1; sleep 1;'
}
if grep -rqa "second" "$XDG_DATA_HOME"; then
  echo "The secret is readable on disk"
  exit 1
fi

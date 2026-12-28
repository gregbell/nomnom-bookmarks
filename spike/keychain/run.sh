#!/usr/bin/env bash
# Builds main.dart in a temporary Flutter project, then runs it against a private
# keyring (not yours), a locked one, and none at all.
# Needs: nix develop, plus gnome-keyring, dbus-run-session and xvfb-run.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

cd "$work"
flutter create --platforms linux --project-name keychain_spike app >/dev/null
cd app
flutter pub add flutter_secure_storage:11.2.0 dbus:0.8.1 >/dev/null
rm -r test
cp "$here/main.dart" lib/main.dart
flutter build linux --release | tail -1
app=$PWD/build/linux/x64/release/bundle/keychain_spike

export HOME=$work/home XDG_RUNTIME_DIR=$work/run
export XDG_DATA_HOME=$HOME/.local/share XDG_CONFIG_HOME=$HOME/.config XDG_CACHE_HOME=$HOME/.cache
export GDK_BACKEND=x11 LIBGL_ALWAYS_SOFTWARE=1
unset WAYLAND_DISPLAY DBUS_SESSION_BUS_ADDRESS GNOME_KEYRING_CONTROL
mkdir -p "$HOME" "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"
export app

# A session bus that cannot start any service on demand.
cat >"$work/bare-bus.conf" <<'CONF'
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig>
  <type>session</type>
  <listen>unix:tmpdir=/tmp</listen>
  <policy context="default">
    <allow send_destination="*" eavesdrop="true"/>
    <allow eavesdrop="true"/>
    <allow own="*"/>
  </policy>
</busconfig>
CONF

run() { xvfb-run -a dbus-run-session "${@:2}" -- bash -c "$1" 2>/dev/null; }
# These run in the inner shell, so they must not expand here.
# shellcheck disable=SC2016
{
  unlock='printf %s spike | gnome-keyring-daemon --unlock --components=secrets >/dev/null; sleep 1;'
  write='SPIKE_STEP=write timeout 20 $app; code=$?; [ $code = 0 ] || echo "write: no result, exit code $code (124 is a hang, 134 is a crash)";'
  read='SPIKE_STEP=read timeout 20 $app;'
}

echo "== with an unlocked keyring"
run "$unlock $write $read"
echo "== is the value readable in the keyring files?"
run "$unlock $write" >/dev/null
if grep -rqa "not a real token" "$XDG_DATA_HOME"; then echo "YES, in the clear"; else echo "no, encrypted"; fi
echo "== a keyring that needs a password, with nobody to type it"
rm -rf "$XDG_DATA_HOME/keyrings"
run "$write"
echo "== no keyring service at all"
rm -rf "$XDG_DATA_HOME/keyrings"
run "$write" --config-file="$work/bare-bus.conf"
echo "== the same, without asking D-Bus first"
run "export SPIKE_GUARD=off; $write" --config-file="$work/bare-bus.conf"

#!/usr/bin/env bash
# test-bt-reconnect.sh - the Bluetooth auto-reconnect daemon (configs/.local/bin/monolith-bt-reconnect) against a
# fake BlueZ and logind on a private D-Bus (tests/bt_reconnect_test.py): boot, devices off at boot and turned on
# later, link loss, intentional disconnection, adapter power, suspend / resume, trust, forgetting, persistence,
# one instance. The real Bluetooth stack is never touched. Skipped (exit 0) without python3-gi or dbus.
# Usage: bash tests/test-bt-reconnect.sh
set -uo pipefail
export LC_ALL=C.UTF-8

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
command -v dbus-run-session >/dev/null 2>&1 || { echo "skip: dbus-run-session is needed"; exit 0; }
python3 -c 'import gi; gi.require_version("Gio", "2.0"); from gi.repository import Gio' 2>/dev/null \
    || { echo "skip: python3 with PyGObject (Gio) is needed"; exit 0; }
exec dbus-run-session -- python3 -I "$ROOT/tests/bt_reconnect_test.py" "$ROOT"

"""bt_reconnect_test.py - monolith-bt-reconnect against a fake BlueZ (and logind) on a private D-Bus.

Run by tests/test-bt-reconnect.sh inside dbus-run-session: this process owns org.bluez and
org.freedesktop.login1 on the session bus and plays the adapter and the devices; the real daemon runs as a
child with --bus session and a shortened clock (--time-scale). Nothing of the real Bluetooth stack is touched.
"""

import glob
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time

import gi

gi.require_version("GLib", "2.0")
gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

ROOT = sys.argv[1]
DAEMON = os.path.join(ROOT, "configs/.local/bin/monolith-bt-reconnect")
SCALE = 0.05
LOCK = f"monolith-bt-test-{os.getpid()}"
BASE = "-0000-1000-8000-00805f9b34fb"
HCI = "/org/bluez/hci0"
ADDR = "8C:00:00:00:00:01"

XML = """<node>
<interface name="org.freedesktop.DBus.ObjectManager">
  <method name="GetManagedObjects"><arg type="a{oa{sa{sv}}}" direction="out"/></method>
</interface>
<interface name="org.bluez.Device1"><method name="Connect"/><method name="Disconnect"/></interface>
<interface name="org.bluez.Adapter1"/>
</node>"""
NODE = Gio.DBusNodeInfo.new_for_xml(XML)
TYPES = {"Address": "s", "Alias": "s", "Name": "s", "Icon": "s", "PowerState": "s", "Adapter": "o", "UUIDs": "as",
         "RSSI": "n"}

PASS = FAIL = 0


def check(desc, cond):
    global PASS, FAIL
    if cond:
        PASS += 1
        print(f"  ok    {desc}", flush=True)
    else:
        FAIL += 1
        print(f"  FAIL  {desc}", flush=True)


def variant(k, v):
    return GLib.Variant(TYPES.get(k, "b"), v)


class FakeBluez:
    def __init__(self, bus):
        self.bus = bus
        self.adapter = {"Address": ADDR, "Powered": True, "PowerState": "on", "UUIDs": []}
        self.devices = {}  # path -> props
        self.regs = {}  # path -> registration id
        self.available = {}  # path -> answers a page
        self.calls = {}  # path -> [monotonic times of Connect()]
        self.inflight = 0
        self.max_inflight = 0
        bus.register_object("/", NODE.lookup_interface("org.freedesktop.DBus.ObjectManager"), self.method)
        bus.register_object(HCI, NODE.lookup_interface("org.bluez.Adapter1"), self.method)

    def add(self, addr, name, kind, trusted=True, available=True, announce=False):
        p = f"{HCI}/dev_{addr.replace(':', '_')}"
        uuids = {"audio": ["0000110b" + BASE, "0000111e" + BASE], "input": ["00001124" + BASE]}[kind]
        self.devices[p] = {"Address": addr, "Alias": name, "Name": name, "Adapter": HCI, "Paired": True,
                           "Bonded": True, "Trusted": trusted, "Blocked": False, "Connected": False, "UUIDs": uuids,
                           "Icon": "audio-headset" if kind == "audio" else "input-keyboard"}
        self.available[p] = available
        self.calls[p] = []
        self.regs[p] = self.bus.register_object(p, NODE.lookup_interface("org.bluez.Device1"), self.method)
        if announce:
            self.bus.emit_signal(None, "/", "org.freedesktop.DBus.ObjectManager", "InterfacesAdded",
                                 GLib.Variant("(oa{sa{sv}})", (p, {"org.bluez.Device1": self.props(self.devices[p])})))
        return p

    @staticmethod
    def props(d):
        return {k: variant(k, v) for k, v in d.items()}

    def managed(self):
        objs = {HCI: {"org.bluez.Adapter1": self.props(self.adapter)}}
        for p, d in self.devices.items():
            objs[p] = {"org.bluez.Device1": self.props(d)}
        return GLib.Variant("(a{oa{sa{sv}}})", (objs,))

    def changed(self, path, iface, props):
        (self.adapter if path == HCI else self.devices[path]).update(props)
        self.bus.emit_signal(None, path, "org.freedesktop.DBus.Properties", "PropertiesChanged",
                             GLib.Variant("(sa{sv}as)", (iface, {k: variant(k, v) for k, v in props.items()}, [])))

    def set_dev(self, path, **props):
        self.changed(path, "org.bluez.Device1", props)

    def set_adapter(self, **props):
        self.changed(HCI, "org.bluez.Adapter1", props)

    def disconnected(self, path, reason, signal_first=True):
        """BlueZ >= 5.71: Device1.Disconnected(reason, message) next to Connected=false (either order)."""
        sig = GLib.Variant("(ss)", (reason, "test"))
        if signal_first:
            self.bus.emit_signal(None, path, "org.bluez.Device1", "Disconnected", sig)
        self.set_dev(path, Connected=False)
        if not signal_first:
            self.bus.emit_signal(None, path, "org.bluez.Device1", "Disconnected", sig)

    def remove(self, path):
        self.bus.unregister_object(self.regs.pop(path))
        del self.devices[path]
        self.bus.emit_signal(None, "/", "org.freedesktop.DBus.ObjectManager", "InterfacesRemoved",
                             GLib.Variant("(oas)", (path, ["org.bluez.Device1"])))

    def sleep(self, going):
        self.bus.emit_signal(None, "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "PrepareForSleep",
                             GLib.Variant("(b)", (going,)))

    def method(self, conn, sender, path, iface, member, params, inv):
        if member == "GetManagedObjects":
            inv.return_value(self.managed())
            return
        if member == "Disconnect":
            self.disconnected(path, "org.bluez.Reason.Local")
            inv.return_value(None)
            return
        # Connect(): answered after a short page, like a radio
        self.calls[path].append(time.monotonic())
        self.inflight += 1
        self.max_inflight = max(self.max_inflight, self.inflight)

        def answer():
            self.inflight -= 1
            d = self.devices.get(path)
            audio_ready = any(u.startswith("0000110a") for u in self.adapter["UUIDs"])
            if d is None:
                inv.return_dbus_error("org.freedesktop.DBus.Error.UnknownObject", "gone")
            elif not self.adapter["Powered"]:
                inv.return_dbus_error("org.bluez.Error.NotReady", "Resource Not Ready")
            elif d["Connected"]:
                inv.return_dbus_error("org.bluez.Error.AlreadyConnected", "Already Connected")
            elif not self.available[path]:
                inv.return_dbus_error("org.bluez.Error.Failed", "br-connection-page-timeout")
            elif "0000110b" + BASE in d["UUIDs"] and not audio_ready:
                inv.return_dbus_error("org.bluez.Error.Failed", "br-connection-profile-unavailable")
            else:
                self.set_dev(path, Connected=True)
                inv.return_value(None)
            return False
        GLib.timeout_add(30 if self.available.get(path) else 60, answer)


def until(cond, seconds):
    end = time.monotonic() + seconds
    ctx = GLib.MainContext.default()
    while time.monotonic() < end:
        while ctx.iteration(False):
            pass
        if cond():
            return True
        time.sleep(0.005)
    return cond()


def pump(seconds):
    until(lambda: False, seconds)


def main():
    bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    fake = FakeBluez(bus)
    tmp = tempfile.mkdtemp(prefix="bt-reconnect-")
    state = os.path.join(tmp, "state", "bt-reconnect.json")
    log_path = os.path.join(tmp, "daemon.log")

    kb = fake.add("11:00:00:00:00:01", "Keyboard", "input")
    hp = fake.add("11:00:00:00:00:02", "Headphones", "audio", available=False)
    spk = fake.add("11:00:00:00:00:03", "Untrusted speaker", "audio", trusted=False)
    mouse = fake.add("11:00:00:00:00:04", "Mouse", "input")
    keys = {p: f"{ADDR}/{fake.devices[p]['Address']}" for p in (kb, hp, spk, mouse)}
    # the state left by the previous boot: keyboard, headphones and the untrusted speaker were connected
    os.makedirs(os.path.dirname(state))
    with open(state, "w") as f:
        json.dump({"version": 1, "devices": {keys[p]: {"name": "x", "since": 1} for p in (kb, hp, spk)}}, f)

    for name in ("org.bluez", "org.freedesktop.login1"):
        bus.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "RequestName",
                      GLib.Variant("(su)", (name, 4)), None, Gio.DBusCallFlags.NONE, -1, None)

    def start():
        with open(log_path, "a") as log:
            return subprocess.Popen([sys.executable, "-I", DAEMON, "--bus", "session", "--state", state,
                                     "--lock", LOCK, "--time-scale", str(SCALE)], stderr=log, stdout=subprocess.DEVNULL)

    def stop(p):
        p.terminate()
        p.wait(5)

    def wanted():
        try:
            with open(state) as f:
                return set(json.load(f)["devices"])
        except (OSError, ValueError):
            return set()

    def connected(p):
        return fake.devices[p]["Connected"]

    def n(p):
        return len(fake.calls[p])

    print("== boot: devices that were connected before the reboot")
    proc = start()
    check("the keyboard (on, trusted) is reconnected without anyone clicking", until(lambda: connected(kb), 5))
    pump(0.6)
    check("the headphones wait for the audio stack (no page before PipeWire)", n(hp) == 0)
    check("the untrusted speaker is never paged", n(spk) == 0)
    check("the mouse (paired, never connected here) is left alone", n(mouse) == 0)

    print("== headphones off at boot, turned on later")
    fake.set_adapter(UUIDs=["0000110a" + BASE, "0000111f" + BASE])  # PipeWire registered its endpoints
    check("the audio stack coming up starts the attempts", until(lambda: n(hp) >= 1, 3))
    check("a device that is off keeps being tried", until(lambda: n(hp) >= 5, 12))
    t = fake.calls[hp]
    gaps = [b - a for a, b in zip(t, t[1:])]
    check(f"the intervals grow ({', '.join(f'{g:.2f}' for g in gaps)} s, scaled x{SCALE})",
          all(b >= a * 0.9 for a, b in zip(gaps, gaps[1:])) and gaps[-1] > gaps[0] * 2)
    fake.available[hp] = True
    check("turned on: reconnected at the next attempt", until(lambda: connected(hp), 6))

    print("== disconnections")
    fake.disconnected(kb, "org.bluez.Reason.Local")  # the user disconnects it in the Bluetooth menu
    before = n(kb)
    pump(1.2)
    check("a disconnection asked on this computer is respected", not connected(kb) and n(kb) == before)
    check("... and forgotten from the state", keys[kb] not in wanted())
    fake.disconnected(hp, "org.bluez.Reason.Timeout", signal_first=False)  # walked out of range
    check("a link loss (out of range) is reconnected", until(lambda: connected(hp), 4))
    fake.available[hp] = False
    fake.disconnected(hp, "org.bluez.Reason.Remote")  # turned off (or switched to the phone)
    before = n(hp)
    pump(1.5)
    check("a device that hung up is not polled (it would be taken from the phone)", n(hp) == before)
    check("... but is kept for the next boot / resume", keys[hp] in wanted())
    fake.available[hp] = True
    fake.set_dev(hp, RSSI=-60)  # discovery sees it (DeviceFound)
    check("seen by discovery: reconnected at once", until(lambda: connected(hp), 3))

    print("== adapter power and suspend")
    fake.set_adapter(PowerState="on-disabling")
    fake.disconnected(hp, "org.bluez.Reason.Local")
    fake.set_adapter(Powered=False, PowerState="off")
    pump(0.6)
    check("turning Bluetooth off does not forget the headphones", keys[hp] in wanted())
    fake.set_adapter(Powered=True, PowerState="on")
    check("turning it back on reconnects them", until(lambda: connected(hp), 4))
    fake.disconnected(hp, "org.bluez.Reason.Local")  # rfkill: the kernel drops the links before the power state
    pump(0.03)
    fake.set_adapter(Powered=False, PowerState="off-blocked")
    pump(0.6)
    check("an rfkill block (Local, power state changed after) does not forget them", keys[hp] in wanted())
    fake.set_adapter(Powered=True, PowerState="on")
    check("unblocked: reconnected", until(lambda: connected(hp), 4))
    fake.sleep(True)
    fake.disconnected(hp, "org.bluez.Reason.Suspend")
    before = n(hp)
    pump(1.0)
    check("nothing is paged while suspended", n(hp) == before)
    fake.sleep(False)
    check("after the resume the headphones come back", until(lambda: connected(hp), 4))

    print("== authorisation and forgetting")
    fake.set_dev(hp, Trusted=False)
    fake.disconnected(hp, "org.bluez.Reason.Timeout")
    before = n(hp)
    pump(1.0)
    check("an untrusted device is not reconnected (and Trusted is left as it is)",
          n(hp) == before and not fake.devices[hp]["Trusted"])
    fake.set_dev(hp, Connected=True)

    def said_how():
        with open(log_path) as f:
            return f"`bluetoothctl trust {keys[hp].split('/')[1]}`" in f.read()
    check("the log says how to trust it, with its address", until(said_how, 3))
    fake.set_dev(hp, Connected=False)
    fake.remove(hp)
    check("removing (forgetting) a device drops it from the state", until(lambda: keys[hp] not in wanted(), 3))

    print("== persistence and single instance")
    fake.set_dev(mouse, Connected=True)  # the user connects the mouse by hand
    check("a device connected by hand is remembered", until(lambda: keys[mouse] in wanted(), 3))
    second = start()
    pump(0.8)
    stop(second)
    with open(log_path) as f:
        check("a second instance waits instead of paging too", "another instance" in f.read())
    stop(proc)
    fake.devices[mouse]["Connected"] = False  # reboot: the link is gone while nobody listens
    proc = start()
    check("after a restart the remembered mouse is reconnected", until(lambda: connected(mouse), 5))
    check("never more than one Connect() at a time", fake.max_inflight == 1)
    stop(proc)

    print("== first run (no state file yet)")
    os.remove(state)
    pad = fake.add("11:00:00:00:00:05", "Gamepad", "input", announce=True)
    fake.set_dev(pad, Connected=True)
    proc = start()
    key_pad = f"{ADDR}/11:00:00:00:00:05"
    check("what is connected at the first run is remembered", until(lambda: key_pad in wanted(), 4))
    check("... and nothing else (the gamepad and the mouse)", wanted() == {key_pad, keys[mouse]})
    stop(proc)

    if FAIL:
        with open(log_path) as f:
            print("--- daemon log ---\n" + f.read())
    shutil.rmtree(tmp, ignore_errors=True)
    print(f"\n{PASS} passed, {FAIL} failed")
    return 1 if FAIL else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception:
        # a check that crashed: show what the daemon said before the traceback
        for d in sorted(glob.glob(os.path.join(tempfile.gettempdir(), "bt-reconnect-*"))):
            with open(os.path.join(d, "daemon.log")) as f:
                print("--- daemon log ---\n" + f.read())
        raise

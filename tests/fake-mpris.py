#!/usr/bin/env python3
"""A music player for the tests: one MPRIS player on the session bus, with the clock of the YouTube Music app.

Usage: fake-mpris.py <bus name suffix> <identity> <base>
The app gives two clocks: while it plays, Position follows its progress bar (the real position), but on play, pause
and seek it sends the <video> element's time, which goes on counting over the tracks played before: <base> seconds
more than the real position. A base of 0 is a well-behaved player.
On a skip the app starts the sound first and tells the new track later, always with position 0.
Commands on stdin: `skip <id> <length> <late> <load>` (a skip: the sound starts after <load> seconds, the new track is
told after <late>), `stall <seconds>` (the sound stops to load, still Playing), `silent <position>` (the progress bar
moves and no signal tells it: a track on repeat), `track <id> <length> <position>`, `play`, `pause`, `seek <position>` (made in the app),
`now` (prints the real position, with its fraction: the player itself only gives whole seconds), `quit`.
"""
import os
import sys
import time

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

PLAYER = "org.mpris.MediaPlayer2.Player"
PATH = "/org/mpris/MediaPlayer2"
BAR_DELAY = 0.6   # seconds until the progress bar moves again (and Position is right) after play or a seek
XML = """<node>
<interface name="org.mpris.MediaPlayer2">
  <property name="Identity" type="s" access="read"/><property name="DesktopEntry" type="s" access="read"/>
  <property name="CanQuit" type="b" access="read"/><property name="CanRaise" type="b" access="read"/>
  <property name="HasTrackList" type="b" access="read"/>
  <property name="SupportedUriSchemes" type="as" access="read"/><property name="SupportedMimeTypes" type="as" access="read"/>
  <method name="Raise"/><method name="Quit"/>
</interface>
<interface name="org.mpris.MediaPlayer2.Player">
  <property name="PlaybackStatus" type="s" access="read"/><property name="Rate" type="d" access="read"/>
  <property name="MinimumRate" type="d" access="read"/><property name="MaximumRate" type="d" access="read"/>
  <property name="Metadata" type="a{sv}" access="read"/><property name="Volume" type="d" access="read"/>
  <property name="Position" type="x" access="read"/><property name="CanGoNext" type="b" access="read"/>
  <property name="CanGoPrevious" type="b" access="read"/><property name="CanPlay" type="b" access="read"/>
  <property name="CanPause" type="b" access="read"/><property name="CanSeek" type="b" access="read"/>
  <property name="CanControl" type="b" access="read"/>
  <method name="Next"/><method name="Previous"/><method name="Pause"/><method name="PlayPause"/><method name="Stop"/><method name="Play"/>
  <method name="Seek"><arg type="x" direction="in"/></method>
  <method name="SetPosition"><arg type="o" direction="in"/><arg type="x" direction="in"/></method>
  <signal name="Seeked"><arg type="x"/></signal>
</interface></node>"""


class Player:
    def __init__(self, suffix, identity, base):
        self.identity, self.base = identity, base
        self.track, self.length = "none", 0
        self.real, self.since, self.playing = 0.0, time.monotonic(), False
        self.video_until = 0.0            # Position gives the video's time until then
        self.zero = None                  # Position is 0 until the progress bar leaves this second
        self.bus = Gio.bus_get_sync(Gio.BusType.SESSION)
        for info in Gio.DBusNodeInfo.new_for_xml(XML).interfaces:
            self.bus.register_object(PATH, info, self.call, self.get, None)
        Gio.bus_own_name_on_connection(self.bus, "org.mpris.MediaPlayer2." + suffix, Gio.BusNameOwnerFlags.NONE, None, None)

    def now(self):
        return self.real + (max(0.0, time.monotonic() - self.since) if self.playing else 0)

    def move(self, position, load=0.0):
        self.real, self.since = position, time.monotonic() + load

    def metadata(self):
        return GLib.Variant("a{sv}", {
            "mpris:trackid": GLib.Variant("o", "/track/" + self.track), "mpris:length": GLib.Variant("x", self.length * 1000000),
            "xesam:title": GLib.Variant("s", self.track), "xesam:artist": GLib.Variant("as", ["Artist"]),
            "xesam:url": GLib.Variant("s", "https://example.org/" + self.track)})

    def get(self, _c, _s, _p, interface, name):
        if name == "Position":
            if self.zero is not None and int(self.now()) == self.zero:
                return GLib.Variant("x", 0)
            self.zero = None
            video = not self.playing or time.monotonic() < self.video_until
            return GLib.Variant("x", int(self.now() + (self.base if video else 0)) * 1000000)
        if name == "Metadata":
            return self.metadata()
        values = {"Identity": ("s", self.identity), "DesktopEntry": ("s", ""), "PlaybackStatus": ("s", self.status()),
                  "SupportedUriSchemes": ("as", []), "SupportedMimeTypes": ("as", []),
                  "CanQuit": ("b", False), "CanRaise": ("b", False), "HasTrackList": ("b", False)}
        if name in values:
            return GLib.Variant(*values[name])
        return GLib.Variant("b", True) if name.startswith("Can") else GLib.Variant("d", 1.0)

    def status(self):
        return "Playing" if self.playing else "Paused"

    def changed(self, name, value):
        self.bus.emit_signal(None, PATH, "org.freedesktop.DBus.Properties", "PropertiesChanged",
                             GLib.Variant("(sa{sv}as)", (PLAYER, {name: value}, [])))

    def send_video_time(self):
        self.video_until = time.monotonic() + BAR_DELAY
        self.bus.emit_signal(None, PATH, PLAYER, "Seeked", GLib.Variant("(x)", (int(self.now() + self.base) * 1000000,)))

    def tell(self, track, length):
        self.track, self.length, self.zero = track, length, int(self.now())
        self.changed("Metadata", self.metadata())
        self.bus.emit_signal(None, PATH, PLAYER, "Seeked", GLib.Variant("(x)", (0,)))
        return False

    def play(self, on):
        self.move(self.now())
        self.playing = on
        self.send_video_time()
        self.changed("PlaybackStatus", GLib.Variant("s", self.status()))

    def seek(self, position):
        self.move(position)
        self.send_video_time()
        return False

    def call(self, _c, _s, _p, _i, method, params, inv):
        if method in ("Play", "Pause", "PlayPause"):
            self.play(not self.playing if method == "PlayPause" else method == "Play")
        elif method == "SetPosition":
            GLib.timeout_add(50, self.seek, params.unpack()[1] / 1000000)
        inv.return_value(None)

    def read(self, stream, _cond):
        data = os.read(stream.fileno(), 4096)      # not readline: one write may bring several commands
        for line in data.decode().splitlines():
            self.command(*line.split())
        return bool(data)

    def command(self, word, *args):
        if word == "track":
            self.track, self.length = args[0], int(args[1])
            self.move(float(args[2]))
            self.video_until = 0.0
            self.changed("Metadata", self.metadata())
            self.bus.emit_signal(None, PATH, PLAYER, "Seeked", GLib.Variant("(x)", (int(self.now()) * 1000000,)))
        elif word in ("play", "pause"):
            self.play(word == "play")
        elif word == "seek":
            self.seek(float(args[0]))
        elif word == "skip":
            self.move(0.0, float(args[3]))
            self.video_until, self.zero = 0.0, None
            GLib.timeout_add(int(float(args[2]) * 1000), self.tell, args[0], int(args[1]))
        elif word == "stall":
            self.move(self.now(), float(args[0]))
        elif word == "silent":
            self.move(float(args[0]))
        elif word == "now":
            print(f"{self.now():.3f}", flush=True)
        elif word == "quit":
            self.bus.flush_sync()
            LOOP.quit()


if __name__ == "__main__":
    LOOP = GLib.MainLoop()
    player = Player(sys.argv[1], sys.argv[2], float(sys.argv[3]))
    GLib.io_add_watch(sys.stdin, GLib.IO_IN, player.read)
    LOOP.run()

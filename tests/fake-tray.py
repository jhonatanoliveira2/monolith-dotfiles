#!/usr/bin/env python3
"""A tray app for the tests: a StatusNotifierItem with a com.canonical.dbusmenu menu, on the session bus.

Usage: fake-tray.py <id> <title> <menu.json> [event log]
The menu is a JSON list of items: {"label", "enabled", "type", "toggle-type", "toggle-state", "icon-name",
"children": [...]}; ids are given in order, from 1. {"delay": ms} as the first item delays the layout's answer.
Commands on stdin: `label <id> <text>` changes one item, `menu <file>` replaces the menu, `quit` leaves the bus.
Clicked items are appended to the event log as `<id> <label>`; nothing else ever happens.
"""
import json
import sys

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

XML = """<node>
<interface name="org.kde.StatusNotifierItem">
  <property name="Id" type="s" access="read"/><property name="Title" type="s" access="read"/>
  <property name="Category" type="s" access="read"/><property name="Status" type="s" access="read"/>
  <property name="IconName" type="s" access="read"/><property name="Menu" type="o" access="read"/>
  <property name="ItemIsMenu" type="b" access="read"/>
  <method name="Activate"><arg type="i" direction="in"/><arg type="i" direction="in"/></method>
  <method name="SecondaryActivate"><arg type="i" direction="in"/><arg type="i" direction="in"/></method>
  <method name="Scroll"><arg type="i" direction="in"/><arg type="s" direction="in"/></method>
</interface>
<interface name="com.canonical.dbusmenu">
  <property name="Version" type="u" access="read"/><property name="Status" type="s" access="read"/>
  <property name="TextDirection" type="s" access="read"/><property name="IconThemePath" type="as" access="read"/>
  <method name="GetLayout"><arg type="i" direction="in"/><arg type="i" direction="in"/><arg type="as" direction="in"/>
    <arg type="u" direction="out"/><arg type="(ia{sv}av)" direction="out"/></method>
  <method name="GetGroupProperties"><arg type="ai" direction="in"/><arg type="as" direction="in"/>
    <arg type="a(ia{sv})" direction="out"/></method>
  <method name="GetProperty"><arg type="i" direction="in"/><arg type="s" direction="in"/><arg type="v" direction="out"/></method>
  <method name="Event"><arg type="i" direction="in"/><arg type="s" direction="in"/><arg type="v" direction="in"/>
    <arg type="u" direction="in"/></method>
  <method name="AboutToShow"><arg type="i" direction="in"/><arg type="b" direction="out"/></method>
  <signal name="ItemsPropertiesUpdated"><arg type="a(ia{sv})"/><arg type="a(ias)"/></signal>
  <signal name="LayoutUpdated"><arg type="u"/><arg type="i"/></signal>
</interface></node>"""

TYPES = {"label": "s", "type": "s", "enabled": "b", "toggle-type": "s", "toggle-state": "i", "icon-name": "s"}
MENU = "/MenuBar"


class Tray:
    def __init__(self, item_id, title, menu_file, log):
        self.item_id, self.title, self.log = item_id, title, log
        self.revision, self.delay, self.items = 1, 0, {}
        self.load(menu_file)
        self.bus = Gio.bus_get_sync(Gio.BusType.SESSION)
        for info, path in zip(Gio.DBusNodeInfo.new_for_xml(XML).interfaces, ("/StatusNotifierItem", MENU)):
            self.bus.register_object(path, info, self.call, self.get, None)
        Gio.bus_watch_name_on_connection(
            self.bus, "org.kde.StatusNotifierWatcher", Gio.BusNameWatcherFlags.NONE, self.join, None)

    def join(self, *_):
        self.bus.call("org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher", "org.kde.StatusNotifierWatcher",
                      "RegisterStatusNotifierItem", GLib.Variant("(s)", (self.bus.get_unique_name(),)), None, 0, -1, None)

    def load(self, path):
        with open(path, encoding="utf-8") as f:
            entries = json.load(f)
        self.delay = entries.pop(0)["delay"] if entries and "delay" in entries[0] else 0
        self.items = {0: {"props": {}, "kids": []}}
        self.add(0, entries)

    def add(self, parent, entries):
        for e in entries:
            i = len(self.items)
            self.items[i] = {"props": {k: v for k, v in e.items() if k != "children"}, "kids": []}
            self.items[parent]["kids"].append(i)
            if "children" in e:
                self.items[i]["props"]["children-display"] = "submenu"
                self.add(i, e["children"])

    def props(self, i):
        return {k: GLib.Variant(TYPES.get(k, "s"), v) for k, v in self.items[i]["props"].items()}

    def layout(self, i, depth):
        kids = [] if depth == 0 else [GLib.Variant("(ia{sv}av)", self.layout(k, depth - 1)) for k in self.items[i]["kids"]]
        return (i, self.props(i), kids)

    def get(self, _c, _s, _p, _i, name):
        values = {"Id": ("s", self.item_id), "Title": ("s", self.title), "Category": ("s", "ApplicationStatus"),
                  "IconName": ("s", "application-x-executable"), "Menu": ("o", MENU), "ItemIsMenu": ("b", False),
                  "Version": ("u", 3), "TextDirection": ("s", "ltr"), "IconThemePath": ("as", [])}
        if name == "Status":
            return GLib.Variant("s", "normal" if _i == "com.canonical.dbusmenu" else "Active")
        return GLib.Variant(*values[name])

    def call(self, _c, _s, _p, _i, method, params, inv):
        args = params.unpack()
        if method == "GetLayout":
            def answer():
                node = self.layout(args[0] if args[0] in self.items else 0, args[1])
                inv.return_value(GLib.Variant("(u(ia{sv}av))", (self.revision, node)))
                return False
            GLib.timeout_add(self.delay, answer) if self.delay else answer()
        elif method == "GetGroupProperties":
            inv.return_value(GLib.Variant("(a(ia{sv}))", ([(i, self.props(i)) for i in args[0] if i in self.items],)))
        elif method == "GetProperty":
            inv.return_value(GLib.Variant("(v)", (self.props(args[0])[args[1]],)))
        elif method == "AboutToShow":
            inv.return_value(GLib.Variant("(b)", (False,)))
        else:
            if self.log:
                with open(self.log, "a", encoding="utf-8") as f:
                    if method != "Event":
                        f.write(method + "\n")
                    elif args[1] == "clicked":
                        f.write(f"{args[0]} {self.items[args[0]]['props'].get('label', '')}\n")
            inv.return_value(None)

    def emit(self, signal, value):
        self.bus.emit_signal(None, MENU, "com.canonical.dbusmenu", signal, value)

    def command(self, stream, _cond):
        line = stream.readline()
        if not line:
            return False
        word, _, rest = line.rstrip("\n").partition(" ")
        if word == "label":
            i, _, text = rest.partition(" ")
            self.items[int(i)]["props"]["label"] = text
            self.emit("ItemsPropertiesUpdated", GLib.Variant("(a(ia{sv})a(ias))", ([(int(i), {"label": GLib.Variant("s", text)})], [])))
        elif word == "menu":
            self.load(rest)
            self.revision += 1
            self.emit("LayoutUpdated", GLib.Variant("(ui)", (self.revision, 0)))
        elif word == "quit":
            self.bus.flush_sync()
            LOOP.quit()
        return True


if __name__ == "__main__":
    LOOP = GLib.MainLoop()
    tray = Tray(sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4] if len(sys.argv) > 4 else "")
    GLib.io_add_watch(sys.stdin, GLib.IO_IN, tray.command)
    LOOP.run()

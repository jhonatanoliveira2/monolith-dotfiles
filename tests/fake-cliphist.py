#!/usr/bin/env python3
"""A stand-in for cliphist in the tests (test-shell.sh, test-scripts.sh, smoke-shell.sh): the commands the shell and
hypr/scripts/clipboard.sh use (store, list, decode, delete, wipe, -max-items) with cliphist's output format
("<id>\t<preview>", newest first; images as "[[ binary data 21 KiB png 800x240 ]]"), its handling of
CLIPBOARD_STATE (sensitive: not stored, clear: the newest entry is removed) and of duplicates (moved to the top with
a new id). The database is a JSON file: $FAKE_CLIPHIST_DB. Standard library only."""
import base64
import json
import os
import struct
import sys

DB = os.environ.get("FAKE_CLIPHIST_DB") or os.path.join(os.environ.get("HOME", "/tmp"), ".fake-cliphist.json")


def load():
    try:
        with open(DB) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {"next": 1, "items": []}


def save(db):
    tmp = DB + ".tmp"
    with open(tmp, "w") as f:
        json.dump(db, f)
    os.replace(tmp, DB)


def size(n):
    if n < 1024:
        return "%d B" % n
    for unit in ("KiB", "MiB", "GiB"):
        n /= 1024
        if n < 1024:
            break
    return "%d %s" % (n, unit)


def preview(data):
    if data.startswith(b"\x89PNG\r\n\x1a\n") and len(data) >= 24:
        w, h = struct.unpack(">II", data[16:24])
        return "[[ binary data %s png %dx%d ]]" % (size(len(data)), w, h)
    try:
        text = data.decode("utf-8")
        if "\x00" in text:
            raise ValueError
    except ValueError:
        return "[[ binary data %s ]]" % size(len(data))
    text = " ".join(text.split())
    return text if len(text) <= 100 else text[:99] + "…"


def ids_from_stdin():
    out = []
    for line in sys.stdin.read().splitlines():
        head = line.split("\t", 1)[0].strip()
        if head.isdigit():
            out.append(int(head))
    return out


def main():
    args = sys.argv[1:]
    max_items = 750
    while args and args[0].startswith("-"):
        flag = args.pop(0)
        if "=" in flag:
            flag, value = flag.split("=", 1)
        else:
            value = args.pop(0) if args else ""
        if flag.lstrip("-") == "max-items":
            max_items = int(value)
    cmd = args[0] if args else ""
    db = load()
    items = db["items"]                      # [id, base64 data], oldest first

    if cmd == "store":
        data = sys.stdin.buffer.read()
        state = os.environ.get("CLIPBOARD_STATE", "")
        if state == "sensitive":
            return 0
        if state == "clear":
            if items:
                items.pop()
                save(db)
            return 0
        if not data.strip() or len(data) > 5_000_000:
            return 0
        enc = base64.b64encode(data).decode()
        db["items"] = items = [it for it in items if it[1] != enc]
        items.append([db["next"], enc])
        db["next"] += 1
        del items[:max(0, len(items) - max_items)]
        save(db)
    elif cmd == "list":
        out = sys.stdout.buffer
        for i, enc in reversed(items):
            out.write(("%d\t%s\n" % (i, preview(base64.b64decode(enc)))).encode())
    elif cmd == "decode":
        want = int(args[1].split("\t", 1)[0]) if len(args) > 1 else (ids_from_stdin() or [0])[0]
        for i, enc in items:
            if i == want:
                sys.stdout.buffer.write(base64.b64decode(enc))
                return 0
        print("not found", file=sys.stderr)
        return 1
    elif cmd == "delete":
        gone = set(ids_from_stdin())
        db["items"] = [it for it in items if it[0] not in gone]
        save(db)
    elif cmd == "wipe":
        db["items"] = []
        save(db)
    else:
        print("usage: cliphist [-max-items N] store|list|decode|delete|wipe", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())

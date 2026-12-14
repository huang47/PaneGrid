#!/usr/bin/env python3
"""Place the focused Hyprland client using PaneGrid's twelfths."""

import json
import os
import re
import subprocess
import sys
from bisect import bisect_left, bisect_right
from pathlib import Path

TILES = {
    "H": (0, 0, 6, 12),
    "L": (6, 0, 6, 12),
    "C": (3, 0, 6, 12),
    "F": (0, 0, 12, 12),
    "A": (0, 0, 4, 12),
    "S": (4, 0, 4, 12),
    "D": (8, 0, 4, 12),
    "Q": (0, 0, 3, 12),
    "W": (3, 0, 3, 12),
    "E": (6, 0, 3, 12),
    "R": (9, 0, 3, 12),
    "T": (0, 0, 12, 4),
    "G": (0, 4, 12, 4),
    "B": (0, 8, 12, 4),
    "O": (6, 0, 6, 6),
    "P": (8, 0, 4, 6),
    "N": (6, 6, 6, 6),
    "M": (8, 6, 4, 6),
    "X": (0, 6, 6, 6),
    "Z": (0, 6, 4, 6),
}


def ctl(*args):
    return subprocess.check_output(["hyprctl", *args], text=True).strip()


def area(m):
    w, h = m["width"], m["height"]
    if m["transform"] % 2:
        w, h = h, w
    l, t, r, b = m["reserved"]
    return (
        m["x"] + l,
        m["y"] + t,
        round(w / m["scale"]) - l - r,
        round(h / m["scale"]) - t - b,
    )


def frame(rect, tile):
    x, y, w, h = rect
    a, b, c, d = tile

    def edge(n, size):
        return (n * size + 6) // 12

    left, top = edge(a, w), edge(b, h)
    return x + left, y + top, edge(a + c, w) - left, edge(b + d, h) - top


def snap(selection, rect, n):
    def span(a, length, start, size):
        edges = [start + (i * size + n // 2) // n for i in range(n + 1)]
        first = max(0, min(n - 1, bisect_right(edges, a) - 1))
        end = min(n, max(first + 1, bisect_left(edges, a + length)))
        return first * (12 // n), (end - first) * (12 // n)

    x, y, w, h = selection
    a, b, c, d = rect
    i, k = span(x, w, a, c)
    j, l = span(y, h, b, d)
    return i, j, k, l


def pick(monitors, n):
    cells = []
    step = 12 // n
    for m in monitors:
        for i in range(n):
            for j in range(n):
                x, y, w, h = frame(area(m), (i * step, j * step, step, step))
                cells.append(f"{x},{y} {w - 2}x{h - 2}\n")
    result = subprocess.run(
        ["slurp", "-c", "70fffaff", "-B", "45678966", "-f", "%x %y %w %h"],
        check=False,
        input="".join(cells),
        text=True,
        stdout=subprocess.PIPE,
    )
    if result.returncode:
        return None
    selection = tuple(map(int, result.stdout.split()))
    x, y, w, h = selection
    for m in monitors:
        a, b, c, d = area(m)
        if a <= x + w / 2 < a + c and b <= y + h / 2 < b + d:
            return m, snap(selection, area(m), n)
    return None


def apply(address, rect, lua, monitor=None):
    if not re.fullmatch("0x[0-9a-fA-F]+", address):
        raise ValueError("Invalid client address")
    x, y, w, h = rect
    target = "address:" + address
    if lua:

        def dispatch(name, args):
            return (
                "hl.dispatch(hl.dsp.window."
                + name
                + '({window="'
                + target
                + '",'
                + args
                + "}))"
            )

        commands = [dispatch("float", 'action="enable"')]
        if monitor is not None:
            commands.append(dispatch("move", f'monitor="{int(monitor)}"'))
        commands += [
            dispatch("resize", f"x={w},y={h},relative=false"),
            dispatch("move", f"x={x},y={y},relative=false"),
        ]
        output = ctl("eval", "; ".join(commands))
    else:
        commands = [f"dispatch setfloating {target}"]
        if monitor is not None:
            commands.append(f"dispatch movewindow mon:{int(monitor)},{target}")
        commands += [
            f"dispatch resizewindowpixel exact {w} {h},{target}",
            f"dispatch movewindowpixel exact {x} {y},{target}",
        ]
        output = ctl("--batch", " ; ".join(commands))
    if re.search("error|invalid|failed|unknown", output, re.IGNORECASE):
        raise RuntimeError(output)


def main(key):
    win = json.loads(ctl("-j", "activewindow"))
    if not win or win.get("fullscreen"):
        return
    monitors = [m for m in json.loads(ctl("-j", "monitors")) if not m.get("disabled")]
    current = next(m for m in monitors if m["id"] == win["monitor"])
    address = win["address"]
    target = current
    state = Path(os.environ["XDG_RUNTIME_DIR"]) / (
        "panegrid-" + os.environ["HYPRLAND_INSTANCE_SIGNATURE"] + ".json"
    )
    if key in ("6", "12"):
        result = pick(monitors, int(key))
        if result is None:
            return
        target, tile = result
    else:
        if key.startswith("TILE-"):
            import settings

            row = settings.read()[int(key[5:])]
            if not row["enabled"]:
                return
            tile = tuple(row["tile"][field] for field in settings.FIELDS)
        else:
            tile = TILES[key]
        previous = json.loads(state.read_text()) if state.exists() else None
        if previous == [address, key, win["at"] + win["size"]] and win["floating"]:
            target = monitors[(monitors.index(current) + 1) % len(monitors)]
    rect = frame(area(target), tile)
    lua = (Path.home() / ".config/hypr/hyprland.lua").exists()
    apply(address, rect, lua, target["id"] if target != current else None)
    state.write_text(json.dumps([address, key, rect]))


if __name__ == "__main__":
    main(sys.argv[1].upper())

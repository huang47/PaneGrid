"""Validate shortcuts before writing compositor commands."""

import json
import subprocess
from pathlib import Path

from panegrid import TILES

PATH = Path.home() / ".config/panegrid/shortcuts.json"
KEYS = set("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789") | {
    "Space",
    "Return",
    "Left",
    "Right",
    "Up",
    "Down",
}
FIELDS = ("x", "y", "width", "height")


def defaults():
    names = [
        "Left half",
        "Right half",
        "Center half",
        "Fill",
        "Left third",
        "Center third",
        "Right third",
        "Quarter 1",
        "Quarter 2",
        "Quarter 3",
        "Quarter 4",
        "Top third",
        "Middle third",
        "Bottom third",
        "Top right",
        "Top right third",
        "Bottom right",
        "Bottom right third",
        "Bottom left",
        "Bottom left third",
    ]
    rows = [
        {"key": "Space", "name": "Show grid 6 × 6"},
        {"key": "Return", "name": "Show grid 12 × 12"},
    ]
    for name, (key, tile) in zip(names, TILES.items(), strict=True):
        rows.append(
            {"key": key, "name": name, "tile": dict(zip(FIELDS, tile, strict=True))}
        )
    return [dict(row, mods=11, enabled=True) for row in rows]


def validate(rows):
    if not isinstance(rows, list) or not 2 <= len(rows) <= 200:
        raise ValueError("Keep both grid shortcuts and at most 198 layouts.")
    seen = set()
    for i, row in enumerate(rows):
        mods = row["mods"]
        if (
            type(mods) is not int
            or not 0 < mods < 16
            or not mods & 11
            or row["key"] not in KEYS
        ):
            raise ValueError("Invalid key combination.")
        if (
            not row["name"].strip()
            or len(row["name"]) > 50
            or type(row["enabled"]) is not bool
        ):
            raise ValueError("Check shortcut names.")
        combo = (mods, row["key"])
        if row["enabled"]:
            if combo in seen:
                raise ValueError("Duplicate shortcut.")
            seen.add(combo)
        if i < 2:
            if row.get("tile") is not None:
                raise ValueError("Expected grid shortcut.")
            continue
        x, y, w, h = (row["tile"][field] for field in FIELDS)
        if not all(type(v) is int for v in (x, y, w, h)) or not (
            0 <= x < x + w <= 12 and 0 <= y < y + h <= 12
        ):
            raise ValueError("Invalid window region.")
    return rows


def read():
    return validate(json.loads(PATH.read_text())) if PATH.exists() else defaults()


def command(i, row, lua):
    mods = [
        key
        for bit, key in enumerate(["CTRL", "ALT", "SHIFT", "SUPER"])
        if row["mods"] & (1 << bit)
    ]
    key = row["key"]
    action = ("6", "12")[i] if i < 2 else "tile-" + str(i)
    run = "python3 $HOME/.local/share/panegrid/panegrid.py " + action
    if lua:
        chord = " + ".join([*mods, key])
        return f'o.bind("{chord}", "PaneGrid {action}", "{run}")'
    return f"bind = {' '.join(mods)}, {key}, exec, {run}"


def save(rows):

    from install import update

    validate(rows)
    folder = Path.home() / ".config/hypr"
    lua = (folder / "hyprland.lua").exists()
    config = folder / ("bindings.lua" if lua else "bindings.conf")
    before = config.read_text()
    old = PATH.read_text() if PATH.exists() else None
    PATH.parent.mkdir(parents=True, exist_ok=True)
    try:
        update(config, lua, False, rows)
        PATH.write_text(json.dumps(rows))
        subprocess.run(["hyprctl", "reload"], check=True)
        errors = subprocess.check_output(["hyprctl", "configerrors"], text=True).strip()
        if errors:
            raise ValueError(
                "Hyprland rejected the changes. Previous bindings restored."
            )
    except Exception:
        config.write_text(before)
        if old is None:
            PATH.unlink(missing_ok=True)
        else:
            PATH.write_text(old)
        subprocess.run(["hyprctl", "reload"], check=False)
        raise


def launch():
    import gi

    gi.require_version("Gtk", "4.0")
    gi.require_version("WebKit", "6.0")
    from gi.repository import Gtk, WebKit

    def activate(app):
        window = Gtk.ApplicationWindow(application=app, title="PaneGrid · Shortcuts")
        window.set_default_size(950, 660)
        window.set_size_request(870, 560)
        view = WebKit.WebView()

        def message(manager, value):
            request = json.loads(value.to_string())
            if request["action"] == "ready":
                js = f"loadEditor({json.dumps(read())},{json.dumps(defaults())},false)"
            elif request["action"] == "save":
                try:
                    save(request["rows"])
                    js = "saved('')"
                except (ValueError, OSError, subprocess.SubprocessError) as exc:
                    js = f"saved({json.dumps(str(exc)[:90])})"
            else:
                return
            view.evaluate_javascript(js, -1, None, None, None, None, None)

        def local_only(view, decision, kind):
            if kind == WebKit.PolicyDecisionType.NAVIGATION_ACTION and (
                decision.get_navigation_action().get_request().get_uri()
                != "about:blank"
            ):
                decision.ignore()
                return True
            return False

        view.connect("decide-policy", local_only)
        manager = view.get_user_content_manager()
        manager.connect("script-message-received::editor", message)
        manager.register_script_message_handler("editor", None)
        view.load_html(Path(__file__).with_name("Editor.html").read_text(), None)
        window.set_child(view)
        window.present()

    app = Gtk.Application(application_id="io.github.huang47.PaneGrid")
    app.connect("activate", activate)
    app.run(None)


if __name__ == "__main__":
    launch()

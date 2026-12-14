#!/usr/bin/env python3
"""Install per-user PaneGrid bindings, preserving unrelated configuration."""

import argparse
import shutil
import subprocess
from pathlib import Path

from panegrid import TILES


def update(config, lua, remove):
    prefix = "--" if lua else "#"
    start, end = [prefix + " PaneGrid " + tag for tag in ("begin", "end")]
    original = config.read_text() if config.exists() else ""
    text = original
    if start in text or end in text:
        if (
            text.count(start) != 1
            or text.count(end) != 1
            or text.index(start) > text.index(end)
        ):
            raise SystemExit("Invalid PaneGrid markers. Check " + str(config))
        before, after = text.split(start)
        text = before + after.split(end)[1].removeprefix("\n")
    if not remove:
        if text and not text.endswith("\n"):
            text += "\n"
        lines = [start]
        for key in [*TILES, "6", "12"]:
            chord = "space" if key == "6" else "Return" if key == "12" else key
            command = "python3 $HOME/.local/share/panegrid/panegrid.py " + key
            if lua:
                lines.append(
                    f'o.bind("SUPER + CTRL + ALT + {chord}", "PaneGrid {key}", "{command}")'
                )
            else:
                lines.append(f"bind = SUPER CTRL ALT, {chord}, exec, {command}")
        text += "\n".join(lines + [end, ""])
    if text != original:
        if config.exists():
            backup = config.with_name(config.name + ".before-panegrid")
            if not backup.exists():
                shutil.copy2(config, backup)
        config.write_text(text)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--remove", action="store_true")
    args = parser.parse_args()
    folder = Path.home() / ".config/hypr"
    lua = (folder / "hyprland.lua").is_file()
    if not lua and not (folder / "hyprland.conf").is_file():
        raise SystemExit("No Omarchy Hyprland configuration found")
    config = folder / ("bindings.lua" if lua else "bindings.conf")
    script = Path.home() / ".local/share/panegrid/panegrid.py"
    if not args.remove:
        if not shutil.which("slurp"):
            raise SystemExit("Install slurp first with sudo pacman -S --needed slurp")
        script.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(Path(__file__).with_name("panegrid.py"), script)
    update(config, lua, args.remove)
    if args.remove:
        script.unlink(missing_ok=True)
    subprocess.run(["hyprctl", "reload"], check=True)
    errors = subprocess.check_output(["hyprctl", "configerrors"], text=True).strip()
    if errors:
        raise SystemExit(errors)
    print(
        "PaneGrid removed"
        if args.remove
        else "PaneGrid installed. Try Super+Ctrl+Alt+H."
    )


if __name__ == "__main__":
    main()

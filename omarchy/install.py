#!/usr/bin/env python3
"""Install per-user PaneGrid bindings, preserving unrelated configuration."""

import argparse
import shutil
import subprocess
from pathlib import Path

import settings


def update(config, lua, remove, rows=None):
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
        for i, row in enumerate(settings.read() if rows is None else rows):
            if row["enabled"]:
                lines.append(settings.command(i, row, lua))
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
    launcher = Path.home() / ".local/share/applications/panegrid-settings.desktop"
    resources = ["panegrid.py", "settings.py", "install.py", "Editor.html"]
    if not args.remove:
        if not shutil.which("slurp"):
            raise SystemExit("Install slurp first with sudo pacman -S --needed slurp")
        script.parent.mkdir(parents=True, exist_ok=True)
        for name in resources:
            source = Path(__file__).with_name(name)
            if name == "Editor.html" and not source.exists():
                source = source.parent.parent / name
            destination = script.parent / name
            if source.resolve() != destination.resolve():
                shutil.copyfile(source, destination)
        launcher.parent.mkdir(parents=True, exist_ok=True)
        launcher.write_text(
            '[Desktop Entry]\nType=Application\nName=PaneGrid Shortcuts\nIcon=preferences-desktop-keyboard-shortcuts\nExec=python3 "'
            + str(script.parent / "settings.py")
            + '"\nCategories=Settings;\n'
        )
    update(config, lua, args.remove)
    if args.remove:
        launcher.unlink(missing_ok=True)
        for name in resources:
            (script.parent / name).unlink(missing_ok=True)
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

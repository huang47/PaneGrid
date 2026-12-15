# PaneGrid for Omarchy (preview)

Run these commands inside your Omarchy desktop after extracting the archive.

```sh
sudo pacman -S --needed python slurp python-gobject gtk4 webkitgtk-6.0
python3 omarchy/install.py
```

The installer places a Python script in ~/.local/share/panegrid and appends a marked block to ~/.config/hypr/bindings.lua or bindings.conf. It backs up an existing file once with the .before-panegrid suffix and reloads Hyprland. It expects the standard Omarchy configuration, including o.bind on Lua installations. Check for conflicting shortcuts before installing.

Open **PaneGrid Shortcuts** in the launcher to edit your bindings. Click a shortcut to record it or select the modifiers and key manually if Hyprland intercepts the combination. Drag a region and click **Save changes**. Settings stay in `~/.config/panegrid/shortcuts.json` after uninstall.

Hold **Super + Ctrl + Alt** with a layout key from the [shortcut table](https://github.com/huang47/PaneGrid/tree/v1.2.0#shortcuts). H and L place the active window on the left or right. Space opens a 6 × 6 grid. Return opens a 12 × 12 grid. Drag across cells or press Escape to cancel. Repeat a placement on an unchanged window to cycle monitors.

The selected window becomes floating. Use your normal toggle-floating shortcut to tile it again. Fullscreen windows are skipped. Apps with minimum sizes may limit placement.

Run `python3 omarchy/install.py --remove` to remove the script and marked bindings. Existing window positions are retained.

Tested with simulated Hyprland responses and Linux syntax checks. Live compositor verification is pending.

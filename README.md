<img src="assets/PaneGrid.png" width="128" alt="PaneGrid logo">

# PaneGrid

A Swift menu bar app for Apple silicon Macs running macOS 14 or later. Move the focused window with 20 keyboard shortcuts or drag across a grid on any display.

This project is independent of [wang-zao/PaneGrid](https://github.com/wang-zao/PaneGrid) and Mizage’s Divvy.

## Downloads

Get the [latest release](https://github.com/huang47/PaneGrid/releases/latest).

- **Apple silicon** · Unzip the arm64 archive, move PaneGrid.app into Applications, quit any conflicting window manager and open PaneGrid. Allow Accessibility on each Mac. The release has its own bundle identifier, so earlier local builds may have a separate permission entry.
- **Omarchy preview** · Extract the Omarchy archive and run `python3 omarchy/install.py` inside your Hyprland session. See the [installation and removal guide](omarchy/README.md). Use **Super + Ctrl + Alt** with the same letters as macOS. Space selects a 6 × 6 grid and Return selects 12 × 12.

## Build on macOS

With Xcode installed, run these commands from the repository root.

```sh
bash build.sh
open build/PaneGrid.app
```

Enable PaneGrid in System Settings → Privacy & Security → Accessibility. The app uses this permission to read and change the focused window’s position and size. It runs locally and makes no network requests.

If the menu bar icon shows an exclamation mark, check the menu for unavailable shortcuts. Quit any app using the same keys and choose **Retry shortcuts**.

Window animations are off by default. To enable them, open **Settings…**, check **Animate Window Moves**, and click **Save changes**. PaneGrid remembers this choice for shortcuts and grid selections. Some apps control their own animations.

## Configure shortcuts

![PaneGrid shortcut editor showing a left-half layout](assets/Shortcuts.png)

On macOS, click the grid icon in the menu bar and choose **Settings…**. On Omarchy, open **PaneGrid Shortcuts** in the launcher.

1. Select an existing layout or choose **Add** and name it.
2. Click the current shortcut and press a new combination, or choose modifiers and a key manually. Escape cancels recording.
3. Drag across the 6 × 6 or 12 × 12 grid. Select **Save changes** to apply all edits.

Disable a binding to keep it without reserving its keys. **Revert** discards unsaved edits. **Restore defaults** prepares the original shortcuts for review before saving.

On macOS, PaneGrid reads and writes `~/.config/panegrid/settings.json`.
On first launch without a file it copies your existing preferences or uses
the defaults. You can symlink the file to a dotfiles checkout. Saving updates
the target atomically and preserves the link. External changes load within
about a second while Settings is closed. If the file changes during editing,
close and reopen Settings before saving. Invalid updates leave the last
working shortcuts active. Run `PaneGrid.app/Contents/MacOS/PaneGrid --check-settings`
to validate the file without starting the menu bar app.

## Shortcuts

Hold **Control + Shift** with each key.

| Keys | Placement |
| --- | --- |
| Space | Show a grid on each display. Select 6 × 6 or 12 × 12 and drag across cells. Escape cancels. |
| H / C / L | Left, center or right half |
| F | Fill usable desktop |
| A / S / D | Left, center or right third |
| Q / W / E / R | Four equal columns, left to right |
| T / G / B | Top, middle or bottom third |
| O / N | Upper or lower right quadrant |
| P / M | Upper or lower half of the right third |
| X / Z | Lower half of the left half or left third |

Repeat a placement shortcut on the same unmoved window to cycle displays. Some windows enforce minimum sizes or disallow resizing. Use ordinary desktop windows outside native full screen.

## Build and test

Run `bash build.sh` in this directory with Xcode installed. The output is build/PaneGrid.app. Set SIGN_ID to your local signing identity to retain a stable signature across builds. The default is ad hoc signing, which may require a fresh Accessibility grant. Run `build/PaneGrid.app/Contents/MacOS/PaneGrid --smoke` to test both halves with a temporary window. Run `build/PaneGrid.app/Contents/MacOS/PaneGrid --editor-test` for an isolated shortcut save test.

## License

[MIT](LICENSE)

## Artwork

After editing the vector logo, regenerate the build input with `rsvg-convert assets/PaneGrid.svg -o assets/PaneGrid.png` using librsvg.

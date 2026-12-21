# Alt Tab for Omarchy

A Mac-style window switcher for the Omarchy shell. Hold Alt and tap Tab to step through the windows on your current workspace. Each one shows as a live preview with its app icon, app name and window title. Let go of Alt to jump to the selected window.

![Alt Tab preview](preview.png)

## Usage

| Keys | Action |
| --- | --- |
| Alt+Tab | Open the switcher, or move to the next window |
| Alt+Shift+Tab | Move to the previous window |
| Release Alt | Switch to the selected window |
| Escape (while holding Alt) | Close without switching |
| Mouse | Hover to select, click to switch |

Windows are listed with the most recently used first, so a quick Alt+Tab goes back to the window you used last. If you let go of Alt within about a tenth of a second, it switches straight away and the switcher never appears.

Windows from every normal workspace are shown, and picking one switches to its workspace. Special windows (qconsole, popped-out floats) are left out.

## Requirements

Omarchy 4.6 or newer, with Hyprland's Lua config and the Quickshell-based Omarchy shell. The plugin also calls `hyprctl` and `omarchy-shell`, which come with Omarchy, so there are no extra dependencies.

## Installation

1. Add and enable the plugin:

   ```bash
   omarchy plugin add https://github.com/veklund/omarchy-alt-tab --enable
   ```

2. Hyprland can't tell a plugin when Alt is released, so a small Lua file does that part. It ships with the plugin. Add this line to the end of `~/.config/hypr/hyprland.lua`:

   ```lua
   pcall(dofile, os.getenv("HOME") .. "/.config/omarchy/plugins/io.github.veklund.alt-tab/hypr/alt-tab.lua")
   ```

   The file replaces Omarchy's default Alt+Tab and Alt+Shift+Tab bindings. Because it's loaded from the plugin folder, plugin updates reach it too. `pcall` keeps your config loading if the plugin is ever removed.

3. Reload Hyprland:

   ```bash
   hyprctl reload
   ```

## Removal

1. Delete the `pcall(dofile, ...)` line from `~/.config/hypr/hyprland.lua`.
2. Remove the plugin and reload Hyprland. Omarchy's own Alt+Tab bindings come back.

   ```bash
   omarchy plugin remove io.github.veklund.alt-tab
   hyprctl reload
   ```

## How it works

- `hypr/alt-tab.lua` binds Alt+Tab and Alt+Shift+Tab, and listens for Alt being released and Escape being pressed. It sends each event to the plugin with `omarchy-shell -q veklund-alt-tab <next|prev|commit|cancel>`.
- `Switcher.qml` keeps a most-recently-used window order from Hyprland focus changes and draws the switcher on the focused monitor. The previews use Quickshell's `ScreencopyView` and stay live only while the switcher is open.
- The plugin reads nothing from the network and changes no files.

## License

MIT

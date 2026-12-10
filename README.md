# D3HUD

A desktop shell for [niri](https://github.com/YaLTeR/niri), written for [Quickshell](https://quickshell.org). It's a frame that comes in from the edges of your screen and has all the information you'd want at a glance. You can see your clock, battery, notifications, hardware stats, wireless info, current media, and audio controls.

When you aren't looking at that stuff, it doesn't take up any space on screen. For the longest time I used a bar at the top of my screen, but I only ever look at it like once an hour, so I could be using my whole screen the rest of the time.

So I made this, and I made it cool, because the rule of cool can live peacefully next to function-first design. My wallpaper is on a rotation, and the accent color uses matugen to sync with each wallpaper.

This is a personal project so it's super specific to my setup, but feel free to use it in your project.

![D3HUD: opening the HUD, flipping the power profile and caffeine, peeking at the inbox and network, skipping a track, nudging levels, and clearing notifications from the palette](demo.gif)

## What's in it

- **HUD** (`Mod+D`): clock and date, stopwatch, battery and power profile, volume / mic / brightness, notifications, CPU / memory / GPU, media, Wi-Fi and Bluetooth, and removable drives while something is plugged in. Each zone shows one value; step in for its details and controls.
- **Island**: notifications, track changes, volume and brightness, a recording indicator, and the stopwatch while it runs.
- **Palette** (`Mod+Space`): apps, clipboard history and commands, keyboard only bc my pointer happens to always be in the middle of the screen.
- **Lock screen**: your wallpaper with the clock, a greeting once you start typing, and a few counters. Overnight the clock grows to fill the screen and a little ASCII tide pool runs underneath it.
- **Polkit agent**: root prompts (`run0`, `pkexec`, apps) turn the island into a password line, with a box underneath showing the command that's actually waiting.
- **Touch Bar**, on T2 MacBooks: sliders, battery, clock, media and alerts, and a row of your niri columns.
- **Notification server**, **screen recorder** (gpu-screen-recorder), **captive portal** sign-in, **rounded screen corners**, and **caffeine**.

## Requirements

- Quickshell 0.3 or newer, built with its Bluetooth, Networking, Polkit, PipeWire, UPower, Mpris, Notifications and PAM modules (Arch: `quickshell`)
- niri (apps launch through `niri msg action spawn`; screenshots use niri's own)
- PipeWire, UPower, power-profiles-daemon, NetworkManager, BlueZ
- `matugen`, for the wallpaper accent (without it, the accent stays grey)
- `gpu-screen-recorder` and `slurp`, for recording
- `cliphist` and `wl-clipboard`, for clipboard history
- `udisks2`, `util-linux` (`lsblk`, `eject`) and `udevadm`, for drives
- `brightnessctl`, `libnotify` (`notify-send`), `procps` (`ps`)
- Fonts: JetBrains Mono and Phosphor (Arch: `ttf-jetbrains-mono`, AUR `ttf-phosphor-icons`)
- The `breeze-dark` icon theme, for app icons (Arch: `breeze-icons`)
- Optional: `chromium` for the captive-portal window, `nvidia-smi` for NVIDIA GPU stats, `hwdata` (`pci.ids`) for GPU model names, `alacritty` for apps that run in a terminal, `tailscale` for the tidepool (the dudes represent each machine and whether they're online or not).

D3HUD is the notification server and the polkit agent, so stop any other notification daemon (mako, dunst, swaync…) and polkit agent first.

## Install

```bash
git clone https://github.com/D3SPR/D3HUD ~/.config/quickshell/d3hud
qs -c d3hud
```

To run it with the session, install the unit and enable it:

```bash
cp ~/.config/quickshell/d3hud/extras/d3hud.service ~/.config/systemd/user/
systemctl --user enable --now d3hud.service
```

Then add the binds from [`extras/niri-binds.kdl`](extras/niri-binds.kdl) to your niri config.

**Wallpaper accent.** Copy `extras/matugen/d3hud-colors.json` to `~/.config/matugen/templates/` and add it to `~/.config/matugen/config.toml`:

```toml
[templates.d3hud]
input_path = "~/.config/matugen/templates/d3hud-colors.json"
output_path = "~/.cache/d3hud/colors.json"
```

D3HUD watches that file and picks up a new accent as soon as matugen writes it. Set `followWallpaper` to `false` in `config/Theme.qml` for plain grey.

**Lock screen.** Put `extras/lock.sh` in `~/.local/bin/` and point your lock bind and idle daemon at it. It asks D3HUD to lock and falls back to hyprlock if D3HUD doesn't confirm within a few seconds. `lock.sh now` skips the fade, for before-sleep and lid-close. The password check uses the PAM file in `services/pam/lock` (`pam_unix` only), so there's nothing to install for it.

**Root prompts for agents:** `extras/ask-root` (put it on your `PATH`) sends a reason to the prompt over IPC and then runs `run0`:

```bash
ask-root "update the system" pacman -Syu
```

The prompt also shows the command line that will run on approval, for safety.

**Captive portals.** Put `extras/portal-login` in `~/.local/bin/`. When NetworkManager reports a portal, D3HUD opens the login page with it and closes it once you're online.

**Touch Bar.** Only on T2 MacBooks; everywhere else it finds no `appletb_backlight` and loads nothing. It needs `extras/touchbar/d3touchbar.c`, a small root daemon that owns the panel, touch and `Fn`, then drops to `nobody`. `extras/touchbar/install USER` (as root, needs `gcc`, `cairo` and `libdrm`) builds it and has `tiny-dfr.service` run it in place of tiny-dfr.

## Keybinds

| key | what |
| --- | --- |
| `Mod+D` | HUD |
| `Mod+Space` | palette: apps |
| `Mod+V` | palette: clipboard history (`Shift+Backspace` removes an entry) |
| `Mod+Shift+Space` | palette: commands |
| `Mod+S` / `Mod+Shift+S` | stopwatch start-pause / reset |
| `Mod+Alt+R` / `Mod+Alt+Shift+R` | record the screen / a region (press again to stop) |
| `Mod+Backspace` | lock |
| `Mod+Shift+A` | restart D3HUD |

**In the HUD**, nothing is focused at first, and typing opens the command palette. `Tab` / `Shift+Tab` cycle through the different widgets clockwise, arrows move to the nearest zone in that direction, `Enter` opens the widget and `Esc` closes that widget, and another press would close the HUD. The mouse works too: hover focuses a widget, click opens, scroll to adjust levels.

**In the palette**, `Tab` cycles apps → clipboard → commands, and a leading `v ` or `>` switches mode inline. Commands also match without the `>`, so `res` finds "Reset stopwatch" and `caf` toggles caffeine.

**On the lock screen**, just type. `Ctrl+U` clears the field, and overnight `Esc` (or ten seconds without a key) brings the big clock back.

**On the Mac Touch Bar**, tap `Fn` to switch rows, or double tap for F1 to F12.

Recordings go to `~/Videos/Recordings` (or `~/videos/Recordings`).

## IPC

```bash
qs ipc -c d3hud show                          # list the functions
qs ipc -c d3hud call d3hud <function> [arg]
qs ipc -c d3hud call lock <lock|now|isLocked>
```

| function | what |
| --- | --- |
| `hud` | toggle the HUD |
| `hudAt <zone>` | open the HUD on one zone: `stopwatch`, `power`, `inbox`, `machine`, `link`, `media`, `drives`, `levels`, or a thing inside one (`volume`, `brightness`, `wifi`, `bt`, `caffeine`, `notifs`, `dnd`, `system`, `eject`) |
| `launcher` / `clipboard` / `commands` | open the palette in that mode |
| `stopwatch <toggle\|reset>` | control the stopwatch |
| `record <screen\|region>` | start or stop a recording |
| `toast <text>` | show a message on the island |
| `authReason <text>` | the reason shown under the next root prompt |

## Configuration

`config/Theme.qml` holds the colors, fonts, sizes and timings. `windowRadius` should match niri's `geometry-corner-radius`, so the HUD's cut-out and the screen corners line up with your windows.

A few things are wired to my own setup and are easy to change:

- The lock's wallpaper is read from `~/.local/state/wallpaper-rotation/current.txt` (a path to an image), in `lock/LockScreens.qml`.
- The lock's counters (`services/Alerts.qml`): days since the last full pacman upgrade, failed systemd units, and days since a `secretary` file in the state folder was touched.
- The tidepool's creatures are my machines, matched by Tailscale hostname, in `services/Tidepool.qml`.
- "Next wallpaper" in the palette runs `~/.local/bin/wallpaper-rotate.py` if you have one.

State lives in `~/.local/state/d3hud/` (stopwatch, caffeine, app launch counts) and the cache in `~/.cache/d3hud/`.

## License

Copyright (C) 2026 D3SPR

[GPL-3.0-or-later](LICENSE): you can use, change and share it, as long as anything you distribute built from it is GPL too and comes with its source.

#!/usr/bin/env bash
# Locks the session with D3HUD's lock screen, or hyprlock if D3HUD isn't
# running or the lock isn't confirmed within a few seconds.
#   lock.sh       slide the lock in (about 0.75 s before it's taken)
#   lock.sh now   take the lock straight away (before-sleep)
# See README.md, "Lock screen".

ipc() { timeout 2 qs -c d3hud ipc call lock "$@" 2>/dev/null; }

if ipc "${1:-lock}" >/dev/null; then
    for _ in $(seq 40); do
        [ "$(ipc isLocked)" = true ] && exit 0
        sleep 0.1
    done
fi

# hyprlock: one instance only; a second near-simultaneous call would spawn a
# process that can never hold the lock.
exec 9>"/run/user/$(id -u)/lock.sh.lock"
flock -n 9 || exit 0

current_wallpaper="$(cat ~/.local/state/wallpaper-rotation/current.txt 2>/dev/null)"
if [ -n "$current_wallpaper" ] && [ -f "$current_wallpaper" ]; then
    ln -sf "$current_wallpaper" ~/.cache/hyprlock-wallpaper.jpg
fi

# tells the Touch Bar to go private until this process (hyprlock) exits
(qs ipc -c d3hud call d3hud locked $$ >/dev/null 2>&1 9>&- &)

exec hyprlock

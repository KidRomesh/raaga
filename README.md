# Raaga 🎶

A sleek now-playing widget for **KDE Plasma 6**: blurred album-art card, wavy seek bar, and controls that actually behave — built for YouTube Music (Chrome app) and Spotify, works with anything that speaks MPRIS.

![Raaga](docs/screenshot.png)

## Features

- **Album-art card** — the cover, blurred and dimmed, becomes the background, so every song brings its own colours
- **Wavy seek bar** — animated while playing, settles flat when paused; click or drag to seek
- **Controls** — previous / play-pause / next, repeat (off → all → one)
- **Scroll to change volume** anywhere on the card
- **Click the cover** to bring the player window to the front (uses a tiny KWin script, so it works even for browser apps)
- **Remembers the last song** — close the app (or reboot) and the card keeps the faded cover; click it to relaunch the app and resume
- **Settings page** — corner radii, accent colour, blur, darkness, what to show, which app to open when idle

### Browser-specific fixes

YouTube Music in Chrome exposes two MPRIS players, and neither is fully reliable. Raaga combines them:

| From | Used for |
|---|---|
| `plasma-browser-integration` | title, artist, album, cover |
| Chrome's own player | position and length (accurate across skips) |

It also keeps its own copy of the cover, so the browser swapping in the app icon mid-song doesn't break the card. Repeat-one for browser players is emulated by Raaga (seek to 0:00 near the end), because the browser doesn't pass repeat through.

## Requirements

- KDE Plasma 6
- `playerctl`
- For browser players: the **Plasma Browser Integration** extension

```bash
sudo pacman -S playerctl            # Arch / CachyOS
```

## Install

```bash
git clone https://github.com/KidRomesh/raaga.git
kpackagetool6 -t Plasma/Applet -i raaga
```

Then right-click the desktop → **Add Widgets** → search **Raaga**.

Update after pulling changes:

```bash
kpackagetool6 -t Plasma/Applet -u raaga && systemctl --user restart plasma-plasmashell
```

## Settings

Right-click the widget → **Configure Raaga…**

The **App to open when idle** field takes a desktop file name. For a Chrome web app, find it with:

```bash
ls ~/.local/share/applications | grep -i chrome
```

Spotify is detected automatically (native, `spotify-launcher` or Flatpak).

## Known limitations

- Shuffle isn't offered — browser players don't support it over MPRIS
- Spotify resets its own repeat when you skip; Raaga just shows the true state
- Repeat-one on browser players jumps back about a second before the song ends
- Designed for the desktop; a slim panel mode is planned

## Roadmap

- [ ] Synced lyrics (LRCLIB)
- [ ] Panel mode

## About

A personal project built on a Sunday afternoon on CachyOS. **The code was written with AI assistance (Claude)**; design, testing and every bug report came from a human with too many John Denver songs on loop.

## License

GPL-2.0-or-later

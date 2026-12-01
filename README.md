# Plexamp Tray for KDE Plasma 6

A native **KDE Plasma 6** system-tray card and lightweight **MPRIS2 media-key bridge** for **Plexamp Headless** (`http://127.0.0.1:32500` or any remote headless instance on your LAN).

Instead of keeping a full Electron desktop window on your taskbar, Plexamp Headless runs quietly in the background into PipeWire, and clicking your Plasma tray icon pops open the real mobile Plexamp UI (Sweet Fades, Guest DJs, Sonic Sage, waveform seekbar, star ratings) flush inside a single native KDE System Tray card.

<p align="center">
  <img src="docs/screenshot-horizontal.png" alt="Plexamp Tray — Horizontal View" height="300" />
  &nbsp;&nbsp;
  <img src="docs/screenshot-vertical.png" alt="Plexamp Tray — Vertical Phone-Card View" height="300" />
</p>

## Features
- **True Plasma 6 System Tray Card:** Edge-to-edge `390×660` popup (configurable size), native System Tray Pin button (`Keep Open`), zero duplicate window borders or browser chrome.
- **Zero Idle Chromium Bloat:** Uses a persistent `WebEngineProfile` (theme & settings survive reloads) wrapped in a lazy `Loader` that unloads `QtWebEngineView` after 60 seconds closed (configurable; set `0` to keep warm).
- **Hardware Media Keys & Lockscreen:** Zero-dependency Python MPRIS2 bridge (`plexamp-tray-mpris`) long-polling `/player/timeline/poll?wait=1` for Play/Pause/Next/Prev, Seek, Volume, and album art on KDE Lockscreen & Plasma Media Player.
- **Localhost-Only by Default:** Includes a tiny Node `--require` preload (`plexamp-tray-localhost.cjs`) that pins port `32500` strictly to `127.0.0.1` unless `PLEXAMP_BIND_HOST` is explicitly overridden.
- **System-Node Safe:** Optional `plexamp-tray-setup-headless` helper installs a self-contained portable Node 20 runtime + Plexamp Headless under `~/.local/share/plexamp-tray/runtime` so Arch/CachyOS rolling system Node (22/24+) stays untouched.
- **Works with Remote Headless Rigs:** Point **Widget Settings → Plexamp Headless URL** (and `~/.config/plexamp-tray/env`) at a Raspberry Pi or NAS running Plexamp Headless.

## Install

### Arch Linux / CachyOS (`makepkg`)
```bash
git clone https://github.com/FloydianSound/plasma6-applets-plexamp-tray.git
cd plasma6-applets-plexamp-tray/packaging/aur
makepkg -si
```
*(AUR package submission pending AUR registration reopening.)*

### From Source
```bash
git clone https://github.com/floydiansound/plasma6-applets-plexamp-tray.git
cd plasma6-applets-plexamp-tray
sudo make install
```

### KDE Store (Plasmoid Only — No Local Daemon/MPRIS)
Install directly from Plasma's **Get New Widgets…** or via the KDE Store listing: https://store.kde.org/p/2383274/

To package locally from source, run `make kdestore-zip` to build `io.github.floydiansound.plexamptray.plasmoid`.

## Quickstart (Local Headless Player)
1. Grab a 4-minute Plex Pass claim token at https://plex.tv/claim.
2. Download portable Node 20 + Plexamp Headless and claim interactively (the prompt hides your claim token so it stays out of shell history; press `Ctrl+C` once it prints `Plexamp is now signed in and ready!`):
   ```bash
   plexamp-tray-setup-headless
   ```
3. Enable and start the background audio daemon + MPRIS2 bridge:
   ```bash
   systemctl --user enable --now plexamp-tray-daemon.service plexamp-tray-mpris.service
   ```
4. Right-click your KDE System Tray → **Configure System Tray…** → **Entries** → set **Plexamp Tray** to **Always shown**.
   *(If not listed yet, reload Plasma once: `systemctl --user restart plasma-plasmashell.service`.)*

## Remote Headless Player (Raspberry Pi / NAS)
1. Right-click the tray icon → **Configure Plexamp Tray…** → set **Plexamp Headless URL** to `http://<host>:32500`.
2. *(Optional MPRIS bridge for remote player)* Create `~/.config/plexamp-tray/env`:
   ```ini
   PLEXAMP_URL=http://<host>:32500
   ```
   Then run `systemctl --user enable --now plexamp-tray-mpris.service`.

## License
MIT — see [LICENSE](LICENSE). Plexamp Headless itself is proprietary software by Plex, Inc. and is not redistributed by this repository.

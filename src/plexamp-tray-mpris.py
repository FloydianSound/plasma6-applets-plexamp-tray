#!/usr/bin/env python3
"""Lightweight MPRIS2 D-Bus bridge for plexamp-headless.

Long-polls Plexamp's timeline endpoint (/player/timeline/poll?wait=1) so
hardware media keys, KDE Lockscreen, and Plasma Media Player control headless
Plexamp natively with near-zero idle CPU.
"""

from __future__ import annotations

import logging
import os
import signal
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

LOG = logging.getLogger("plexamp-tray-mpris")

BASE_URL = os.environ.get("PLEXAMP_URL", "http://127.0.0.1:32500").rstrip("/")
CLIENT_ID = os.environ.get("PLEXAMP_MPRIS_CLIENT_ID", "plexamp-tray-mpris")
BUS_NAME = "org.mpris.MediaPlayer2.plexamp_tray"
OBJ_PATH = "/org/mpris/MediaPlayer2"
MPRIS_IFACE = "org.mpris.MediaPlayer2"
PLAYER_IFACE = "org.mpris.MediaPlayer2.Player"
PROPS_IFACE = "org.freedesktop.DBus.Properties"

STATE_MAP = {
    "playing": "Playing",
    "buffering": "Playing",
    "paused": "Paused",
    "stopped": "Stopped",
}


class PlexampClient:
    def __init__(self, base_url: str, client_id: str) -> None:
        self.base_url = base_url
        self.client_id = client_id
        self._cmd_lock = threading.Lock()
        self._cmd_id = 1

    def _next_cmd_id(self) -> int:
        with self._cmd_lock:
            cid = self._cmd_id
            self._cmd_id += 1
            return cid

    def request(self, path: str, params: dict[str, str] | None = None, timeout: float = 5.0) -> bytes:
        q = dict(params or {})
        q.setdefault("commandID", str(self._next_cmd_id()))
        q.setdefault("type", "music")
        url = f"{self.base_url}{path}?{urllib.parse.urlencode(q)}"
        req = urllib.request.Request(
            url,
            headers={
                "X-Plex-Client-Identifier": self.client_id,
                "X-Plex-Device-Name": "Plexamp Tray MPRIS",
                "Accept": "application/xml, text/xml, */*",
            },
        )
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.read()

    def send_command(self, path: str, params: dict[str, str] | None = None) -> None:
        def _worker() -> None:
            try:
                self.request(path, params=params, timeout=4.0)
            except Exception as exc:
                LOG.debug("Command %s failed: %s", path, exc)

        threading.Thread(target=_worker, daemon=True).start()


def parse_timeline_xml(raw: bytes) -> dict | None:
    if not raw:
        return None
    root = ET.fromstring(raw)
    music_tl = None
    for tl in root.findall(".//Timeline"):
        if tl.attrib.get("type") == "music":
            music_tl = tl
            break
    if music_tl is None:
        return None

    state_raw = (music_tl.attrib.get("state") or "stopped").lower()
    playback_status = STATE_MAP.get(state_raw, "Stopped")
    time_ms = int(float(music_tl.attrib.get("time", "0") or 0))
    duration_ms = int(float(music_tl.attrib.get("duration", "0") or 0))
    vol_pct = music_tl.attrib.get("volume")
    volume = max(0.0, min(1.0, float(vol_pct) / 100.0)) if vol_pct not in (None, "") else None

    track = music_tl.find("Track")
    title = ""
    artist = ""
    album = ""
    art_url = ""
    track_key = music_tl.attrib.get("ratingKey") or music_tl.attrib.get("key") or "0"

    if track is not None:
        title = track.attrib.get("title", "")
        artist = track.attrib.get("originalTitle") or track.attrib.get("grandparentTitle") or ""
        album = track.attrib.get("parentTitle", "")
        track_key = track.attrib.get("ratingKey") or track_key
        thumb = (
            track.attrib.get("thumb")
            or track.attrib.get("parentThumb")
            or track.attrib.get("grandparentThumb")
            or ""
        )
        if thumb:
            if thumb.startswith(("http://", "https://")):
                art_url = thumb
            else:
                proto = music_tl.attrib.get("protocol") or "http"
                addr = music_tl.attrib.get("address") or ""
                port = music_tl.attrib.get("port") or ""
                token = music_tl.attrib.get("token") or ""
                if addr:
                    host = f"{addr}:{port}" if port else addr
                    sep = "&" if "?" in thumb else "?"
                    art_url = f"{proto}://{host}{thumb}"
                    if token:
                        art_url = f"{art_url}{sep}X-Plex-Token={urllib.parse.quote(token)}"

    safe_id = "".join(ch if ch.isalnum() else "_" for ch in str(track_key)) or "0"
    metadata: dict[str, object] = {
        "mpris:trackid": dbus.ObjectPath(f"/io/github/floydiansound/plexamptray/track/{safe_id}"),
    }
    if duration_ms > 0:
        metadata["mpris:length"] = dbus.Int64(duration_ms * 1000)
    if title:
        metadata["xesam:title"] = dbus.String(title)
    if artist:
        metadata["xesam:artist"] = dbus.Array([dbus.String(artist)], signature="s")
    if album:
        metadata["xesam:album"] = dbus.String(album)
    if art_url:
        metadata["mpris:artUrl"] = dbus.String(art_url)

    return {
        "playback_status": playback_status,
        "position_us": max(0, time_ms * 1000),
        "duration_us": max(0, duration_ms * 1000),
        "volume": volume,
        "metadata": metadata,
        "track_sig": (safe_id, title, artist, album, art_url, duration_ms),
    }


class PlexampMPRIS(dbus.service.Object):
    def __init__(self, bus: dbus.SessionBus, client: PlexampClient) -> None:
        self._bus_name = dbus.service.BusName(BUS_NAME, bus=bus)
        super().__init__(bus, OBJ_PATH)
        self.client = client

        self._status = "Stopped"
        self._metadata: dict[str, object] = {}
        self._track_sig: tuple = ()
        self._volume = 1.0
        self._position_us = 0
        self._position_ts = time.monotonic()
        self._duration_us = 0

    def _current_position_us(self) -> int:
        pos = self._position_us
        if self._status == "Playing":
            elapsed_us = int((time.monotonic() - self._position_ts) * 1_000_000)
            pos = max(0, pos + elapsed_us)
            if self._duration_us > 0:
                pos = min(pos, self._duration_us)
        return pos

    def apply_state(self, parsed: dict) -> bool:
        changed: dict[str, object] = {}
        seeked_to: int | None = None

        new_status = parsed["playback_status"]
        if new_status != self._status:
            self._status = new_status
            changed["PlaybackStatus"] = dbus.String(self._status)

        if parsed["track_sig"] != self._track_sig:
            self._track_sig = parsed["track_sig"]
            self._metadata = parsed["metadata"]
            changed["Metadata"] = dbus.Dictionary(self._metadata, signature="sv")

        if parsed["volume"] is not None and abs(parsed["volume"] - self._volume) > 0.005:
            self._volume = parsed["volume"]
            changed["Volume"] = dbus.Double(self._volume)

        old_est = self._current_position_us()
        new_pos = parsed["position_us"]
        self._duration_us = parsed["duration_us"]
        self._position_us = new_pos
        self._position_ts = time.monotonic()

        if abs(new_pos - old_est) > 1_500_000 and "Metadata" not in changed:
            seeked_to = new_pos

        if changed:
            self.PropertiesChanged(
                PLAYER_IFACE,
                dbus.Dictionary(changed, signature="sv"),
                dbus.Array([], signature="s"),
            )
        if seeked_to is not None:
            self.Seeked(dbus.Int64(seeked_to))
        return False

    def mark_offline(self) -> bool:
        if self._status != "Stopped" or self._metadata:
            self._status = "Stopped"
            self._metadata = {}
            self._track_sig = ()
            self._position_us = 0
            self._duration_us = 0
            self.PropertiesChanged(
                PLAYER_IFACE,
                dbus.Dictionary(
                    {
                        "PlaybackStatus": dbus.String("Stopped"),
                        "Metadata": dbus.Dictionary({}, signature="sv"),
                    },
                    signature="sv",
                ),
                dbus.Array([], signature="s"),
            )
        return False

    def _mpris_props(self) -> dict[str, object]:
        return {
            "CanQuit": dbus.Boolean(False),
            "CanRaise": dbus.Boolean(False),
            "HasTrackList": dbus.Boolean(False),
            "Identity": dbus.String("Plexamp Tray"),
            "DesktopEntry": dbus.String("plexamp-tray"),
            "SupportedUriSchemes": dbus.Array([], signature="s"),
            "SupportedMimeTypes": dbus.Array([], signature="s"),
        }

    def _player_props(self) -> dict[str, object]:
        return {
            "PlaybackStatus": dbus.String(self._status),
            "LoopStatus": dbus.String("None"),
            "Rate": dbus.Double(1.0),
            "Shuffle": dbus.Boolean(False),
            "Metadata": dbus.Dictionary(self._metadata, signature="sv"),
            "Volume": dbus.Double(self._volume),
            "Position": dbus.Int64(self._current_position_us()),
            "MinimumRate": dbus.Double(1.0),
            "MaximumRate": dbus.Double(1.0),
            "CanGoNext": dbus.Boolean(True),
            "CanGoPrevious": dbus.Boolean(True),
            "CanPlay": dbus.Boolean(True),
            "CanPause": dbus.Boolean(True),
            "CanSeek": dbus.Boolean(True),
            "CanControl": dbus.Boolean(True),
        }

    @dbus.service.method(MPRIS_IFACE)
    def Raise(self) -> None:
        pass

    @dbus.service.method(MPRIS_IFACE)
    def Quit(self) -> None:
        pass

    @dbus.service.method(PLAYER_IFACE)
    def Play(self) -> None:
        self.client.send_command("/player/playback/play")

    @dbus.service.method(PLAYER_IFACE)
    def Pause(self) -> None:
        self.client.send_command("/player/playback/pause")

    @dbus.service.method(PLAYER_IFACE)
    def PlayPause(self) -> None:
        self.client.send_command("/player/playback/playPause")

    @dbus.service.method(PLAYER_IFACE)
    def Stop(self) -> None:
        self.client.send_command("/player/playback/pause")

    @dbus.service.method(PLAYER_IFACE)
    def Next(self) -> None:
        self.client.send_command("/player/playback/skipNext")

    @dbus.service.method(PLAYER_IFACE)
    def Previous(self) -> None:
        self.client.send_command("/player/playback/skipPrevious")

    @dbus.service.method(PLAYER_IFACE, in_signature="x")
    def Seek(self, offset_us: int) -> None:
        target_us = max(0, self._current_position_us() + int(offset_us))
        if self._duration_us > 0:
            target_us = min(target_us, self._duration_us)
        self._position_us = target_us
        self._position_ts = time.monotonic()
        self.client.send_command("/player/playback/seekTo", {"offset": str(target_us // 1000)})
        self.Seeked(dbus.Int64(target_us))

    @dbus.service.method(PLAYER_IFACE, in_signature="ox")
    def SetPosition(self, _track_id: str, position_us: int) -> None:
        target_us = max(0, int(position_us))
        self._position_us = target_us
        self._position_ts = time.monotonic()
        self.client.send_command("/player/playback/seekTo", {"offset": str(target_us // 1000)})
        self.Seeked(dbus.Int64(target_us))

    @dbus.service.signal(PLAYER_IFACE, signature="x")
    def Seeked(self, position_us: int) -> None:
        pass

    @dbus.service.method(PROPS_IFACE, in_signature="ss", out_signature="v")
    def Get(self, interface_name: str, property_name: str) -> object:
        props = self.GetAll(interface_name)
        if property_name not in props:
            raise dbus.exceptions.DBusException(f"Unknown property {interface_name}.{property_name}")
        return props[property_name]

    @dbus.service.method(PROPS_IFACE, in_signature="s", out_signature="a{sv}")
    def GetAll(self, interface_name: str) -> dict[str, object]:
        if interface_name == MPRIS_IFACE:
            return dbus.Dictionary(self._mpris_props(), signature="sv")
        if interface_name == PLAYER_IFACE:
            return dbus.Dictionary(self._player_props(), signature="sv")
        raise dbus.exceptions.DBusException(f"Unknown interface {interface_name}")

    @dbus.service.method(PROPS_IFACE, in_signature="ssv")
    def Set(self, interface_name: str, property_name: str, value: object) -> None:
        if interface_name == PLAYER_IFACE and property_name == "Volume":
            vol = max(0.0, min(1.0, float(value)))
            self._volume = vol
            self.client.send_command("/player/playback/setParameters", {"volume": str(int(round(vol * 100)))})
            self.PropertiesChanged(
                PLAYER_IFACE,
                dbus.Dictionary({"Volume": dbus.Double(vol)}, signature="sv"),
                dbus.Array([], signature="s"),
            )

    @dbus.service.signal(PROPS_IFACE, signature="sa{sv}as")
    def PropertiesChanged(self, interface_name: str, changed: dict, invalidated: list) -> None:
        pass


def poll_loop(client: PlexampClient, mpris: PlexampMPRIS, stop_event: threading.Event) -> None:
    first = True
    while not stop_event.is_set():
        try:
            raw = client.request(
                "/player/timeline/poll",
                params={"wait": "0" if first else "1", "includeMetadata": "1"},
                timeout=35.0,
            )
            first = False
            parsed = parse_timeline_xml(raw)
            if parsed is not None:
                GLib.idle_add(mpris.apply_state, parsed)
        except urllib.error.URLError as exc:
            first = True
            LOG.debug("Plexamp unreachable: %s", exc)
            GLib.idle_add(mpris.mark_offline)
            stop_event.wait(2.5)
        except TimeoutError:
            continue
        except Exception as exc:
            LOG.warning("Timeline poll error: %s", exc)
            stop_event.wait(2.0)


def main() -> int:
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s %(levelname)s [%(name)s] %(message)s",
    )
    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    bus = dbus.SessionBus()
    client = PlexampClient(BASE_URL, CLIENT_ID)
    mpris = PlexampMPRIS(bus, client)

    loop = GLib.MainLoop()
    stop_event = threading.Event()

    def _shutdown(*_args: object) -> None:
        stop_event.set()
        loop.quit()

    signal.signal(signal.SIGINT, _shutdown)
    signal.signal(signal.SIGTERM, _shutdown)

    poller = threading.Thread(target=poll_loop, args=(client, mpris, stop_event), daemon=True)
    poller.start()

    LOG.info("MPRIS bridge active on %s -> %s", BUS_NAME, BASE_URL)
    loop.run()
    return 0


if __name__ == "__main__":
    sys.exit(main())

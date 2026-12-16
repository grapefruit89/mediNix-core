import argparse
import json
import os
import select
import subprocess
import sys
import time
import evdev
from evdev import ecodes

DEFAULT_OUT = (
    "/var/lib/medinix/jellyfin-desktop/inputmaps/osmc-remote.json"
)

IGNORE_NAMES = (
    "power button",
    "sleep button",
    "video bus",
    "fujitsu fuj02e3",
    "pc speaker",
)

LINUX_TO_QT = {
    "KEY_UP": "Up",
    "KEY_DOWN": "Down",
    "KEY_LEFT": "Left",
    "KEY_RIGHT": "Right",
    "KEY_ENTER": "Return",
    "KEY_KPENTER": "Enter",
    "KEY_OK": "Return",
    "KEY_SELECT": "Return",
    "KEY_ESC": "Escape",
    "KEY_BACK": "Back",
    "KEY_HOMEPAGE": "Home Page",
    "KEY_HOME": "Home",
    "KEY_INFO": "Info",
    "KEY_EPG": "Info",
    "KEY_CONTEXT_MENU": "Menu",
    "KEY_MENU": "Menu",
    "KEY_PLAYPAUSE": "Media Toggle Play Pause",
    "KEY_PLAY": "Media Play",
    "KEY_PAUSE": "Media Pause",
    "KEY_STOP": "Media Stop",
    "KEY_STOPCD": "Media Stop",
    "KEY_NEXTSONG": "Media Next",
    "KEY_PREVIOUSSONG": "Media Previous",
    "KEY_FASTFORWARD": "Media Fast Forward",
    "KEY_REWIND": "Media Rewind",
    "KEY_VOLUMEUP": "Volume Up",
    "KEY_VOLUMEDOWN": "Volume Down",
    "KEY_MUTE": "Volume Mute",
}

ACTIONS = [
    ("up", "HOCH"),
    ("down", "RUNTER"),
    ("left", "LINKS"),
    ("right", "RECHTS"),
    ("select", "OK"),
    ("back", "ZURUECK"),
    ("home", "HOME"),
    ("toggle_osd", "INFO"),
    ("context_menu", "MENUE"),
    ("play_pause", "PLAY / PAUSE"),
    ("stop", "STOP (optional)"),
    ("volume_up", "LAUTER (optional)"),
    ("volume_down", "LEISER (optional)"),
    ("mute", "MUTE (optional)"),
]


def key_name(code):
    raw = ecodes.KEY.get(code, f"KEY_{code}")
    return raw[0] if isinstance(raw, list) else raw


def open_and_grab():
    devs = {}
    matched = []
    for path in sorted(evdev.list_devices()):
        d = None
        try:
            d = evdev.InputDevice(path)
            if "osmc" not in d.name.lower():
                d.close()
                continue
            if ecodes.EV_KEY not in d.capabilities():
                d.close()
                continue
            os.set_blocking(d.fileno(), False)
            d.grab()
            devs[d.fd] = d
            matched.append((path, d.name))
        except Exception:
            if d is not None:
                try:
                    d.close()
                except Exception:
                    pass
    for path, name in matched:
        print(f"Gekapert: {path} {name}", flush=True)
    return devs


def release_all(devs):
    for d in list(devs.values()):
        try:
            d.ungrab()
        except Exception:
            pass
        try:
            d.close()
        except Exception:
            pass
    devs.clear()


def drain(devs):
    while devs:
        r, _, _ = select.select(list(devs.keys()), [], [], 0.02)
        if not r:
            break
        for fd in r:
            d = devs.get(fd)
            if not d:
                continue
            try:
                for _ in d.read():
                    pass
            except BlockingIOError:
                pass
            except OSError:
                devs.pop(fd, None)


def main():
    parser = argparse.ArgumentParser(
        description="Remote-Onboarding (Non-Blocking Grab)"
    )
    parser.add_argument("--out", default=DEFAULT_OUT)
    parser.add_argument("--restart-cage", action="store_true")
    args = parser.parse_args()

    if os.geteuid() != 0:
        print(
            "Bitte mit sudo starten: "
            "sudo learn-remote --restart-cage",
            flush=True,
        )
        sys.exit(1)

    devs = open_and_grab()
    if not devs:
        print(
            "Fehler: Keine Remote-Eingabegeraete gefunden.",
            flush=True,
        )
        sys.exit(1)

    try:
        print(
            f"Eingabe gekapert ({len(devs)} Kanaele aktiv, "
            "non-blocking, TV-Bild bleibt an).",
            flush=True,
        )
        print(
            "Phase 1: Alle Tasten druecken (Reihenfolge egal). "
            "Weiter mit [ENTER] auf der PC-Tastatur.\n",
            flush=True,
        )

        captured = []
        seen = set()
        stdin_fd = sys.stdin.fileno()
        drain(devs)

        while True:
            watch = list(devs.keys()) + [stdin_fd]
            r, _, _ = select.select(watch, [], [], 0.5)
            if not r:
                continue
            if stdin_fd in r:
                sys.stdin.readline()
                break
            for fd in r:
                d = devs.get(fd)
                if not d:
                    continue
                try:
                    for ev in d.read():
                        if (
                            ev.type == ecodes.EV_KEY
                            and ev.value == 1
                        ):
                            k = key_name(ev.code)
                            if k not in seen:
                                seen.add(k)
                                captured.append(k)
                                print(
                                    f"Taste {len(captured)} erfasst: "
                                    f"{k} "
                                    f"({os.path.basename(d.path)})",
                                    flush=True,
                                )
                except BlockingIOError:
                    pass
                except OSError:
                    devs.pop(fd, None)

        if not captured:
            print(
                "Keine Tasten erfasst. Abbruch ohne Aenderung.",
                flush=True,
            )
            return

        print(
            f"\nPhase 2 ({len(captured)} Tasten im Katalog): "
            "Taste druecken oder [ENTER] zum Ueberspringen.\n",
            flush=True,
        )

        mapping = {}
        for action, label in ACTIONS:
            time.sleep(0.15)
            drain(devs)
            sys.stdout.write(f"-> {label:22s}: ")
            sys.stdout.flush()

            chosen = None
            while chosen is None:
                watch = list(devs.keys()) + [stdin_fd]
                r, _, _ = select.select(watch, [], [], 0.5)
                if not r:
                    continue
                if stdin_fd in r:
                    sys.stdin.readline()
                    print("[uebersprungen]", flush=True)
                    break
                for fd in r:
                    d = devs.get(fd)
                    if not d:
                        continue
                    try:
                        for ev in d.read():
                            if (
                                ev.type == ecodes.EV_KEY
                                and ev.value == 1
                                and chosen is None
                            ):
                                chosen = key_name(ev.code)
                    except BlockingIOError:
                        pass
                    except OSError:
                        devs.pop(fd, None)

            if chosen:
                qt_key = LINUX_TO_QT.get(
                    chosen, chosen.replace("KEY_", "").title()
                )
                mapping[qt_key] = action
                print(f"{chosen} -> {qt_key}", flush=True)

        payload = {
            "name": "mediNix Custom Remote",
            "idmatcher": ".*",
            "mapping": mapping,
        }

        os.makedirs(os.path.dirname(args.out), exist_ok=True)
        with open(args.out, "w", encoding="utf-8") as f:
            json.dump(payload, f, indent=2)
            f.write("\n")

        subprocess.run(
            ["chown", "-R", "medinix:users", os.path.dirname(args.out)],
            check=False,
        )

        print(f"\nGespeichert: {args.out}", flush=True)
        print(json.dumps(payload, indent=2), flush=True)

    except KeyboardInterrupt:
        print("\nAbgebrochen.", flush=True)
    finally:
        release_all(devs)
        if args.restart_cage:
            subprocess.run(
                ["systemctl", "restart", "cage-tty1.service"],
                check=False,
            )
            print(
                "Eingabe freigegeben & Jellyfin neu geladen.",
                flush=True,
            )


if __name__ == "__main__":
    main()

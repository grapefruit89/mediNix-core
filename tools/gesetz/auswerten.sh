#!/usr/bin/env bash
# tool: auswerten
# role: gesetz
# entry: bash tools/gesetz/auswerten.sh
# Auswertbarkeit prüfen — die zweite Vorbedingung (Gesetz Art. 10 Abs. 7).
#
# Die Form prüft tools/pruefer.py. Dieses Skript prüft die Bedeutung:
# Lassen sich die Module auswerten, und stimmen die berechneten Werte?
#
# Aufruf:  bash tools/auswerten.sh [BESTAND]
# Ohne Argument wird der Bestand dieser Ablage geprüft (5-medinix-core neben tools/).
# Mit Argument genau der angegebene Pfad — relativ zum Aufrufort oder absolut.
# pruefer.py --bestand X reicht X hier durch, damit statische und ausgewertete
# Prüfung denselben Bestand sehen.
#
# Exit 0 = AUSWERTBAR · 1 = NICHT AUSWERTBAR (oder Nix/Bestand fehlt)
set -euo pipefail
AUFRUF_PWD="$PWD"
cd "$(dirname "$0")/.."

ZIEL="${1:-$PWD/5-medinix-core}"
case "$ZIEL" in
  /*) ;;
  *) ZIEL="$AUFRUF_PWD/$ZIEL" ;;
esac
if ! ZIEL="$(realpath -- "$ZIEL" 2>/dev/null)" || [ ! -d "$ZIEL" ]; then
  echo "NICHT AUSWERTBAR: Bestand nicht gefunden"
  exit 1
fi

if ! command -v nix-instantiate >/dev/null 2>&1; then
  echo "AUSWERTBAR: nicht geprüft (nix-instantiate fehlt)"
  exit 1
fi

FEHLER="$(mktemp)"
trap 'rm -f "$FEHLER"' EXIT

if ! out=$(nix-instantiate --eval --strict --json tools/auswerten.nix \
             --argstr bestand "$ZIEL" 2>"$FEHLER"); then
  echo "NICHT AUSWERTBAR"
  tail -n 5 "$FEHLER"
  exit 1
fi

python3 - "$out" <<'PY'
import json
import sys

d = json.loads(sys.argv[1])
if d["ok"]:
    print("AUSWERTBAR")
    sys.exit(0)
print("NICHT AUSWERTBAR: " + ", ".join(d["fehler"]))
sys.exit(1)
PY

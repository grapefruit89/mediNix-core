#!/usr/bin/env bash
# tool: freigeben-ui
# role: gesetz
# entry: bash tools/gesetz/freigeben-ui.sh
# Ground Truth — Karte erzeugen, Profil freigeben, committen, Urteil zeigen.
# Startet ueber den Desktop-Eintrag "Ground Truth — Profil freigeben".
#
# 0. Arbeitsbaum : Karte schreiben; vorhandene Aenderungen als Arbeitsstand committen
# 1. Karte       : pruefen, dass sie zum Kopfstand passt
# 2. Freigabe    : freigeben.py --ja (Signatur ueber Gesetz, Profil, Pruefer)
# 3. Commit      : genau der freigegebene Stand
# 4. Urteil      : pruefer.py inkl. A11
set -u
export PYTHONDONTWRITEBYTECODE=1

ABLAGE="/home/moritz/repos/mediNix-core"

if ! cd "$ABLAGE"; then
  echo "Ablage nicht gefunden: $ABLAGE"
  read -r -p "Enter zum Schliessen ..." _
  exit 1
fi

echo "0/4  Arbeitsbaum vorbereiten"
if [ ! -d .git ]; then
  echo "Kein Git-Repository — Freigabe ohne Rueckholpunkt wird abgebrochen."
  read -r -p "Enter zum Schliessen ..." _
  exit 1
fi

# Karte vor dem Arbeitsstand-Commit schreiben: der Commit enthaelt dann den
# tatsaechlichen Kartenstand, und die Signatur sieht einen sauberen Baum.
if ! python3 tools/gesetz/karte.py --write; then
  echo
  echo "Karte fehlgeschlagen — es wird NICHT unterschrieben."
  read -r -p "Enter zum Schliessen ..." _
  exit 1
fi

if [ -n "$(git status --porcelain)" ]; then
  echo "      Arbeitsstand wird committet:"
  git status --short | sed 's/^/        /'
  git add -A
  if ! git commit -q -m "Arbeitsstand vor Freigabe $(date +%F)"; then
    echo "      Commit fehlgeschlagen — Abbruch."
    read -r -p "Enter zum Schliessen ..." _
    exit 1
  fi
  echo "      $(git log -1 --oneline)"
else
  echo "      clean"
fi

if [ -n "$(git status --porcelain)" ]; then
  echo "Arbeitsbaum bleibt unclean — Abbruch."
  git status --short
  read -r -p "Enter zum Schliessen ..." _
  exit 1
fi

echo
echo "1/4  Karte pruefen"
if ! python3 tools/gesetz/karte.py --check; then
  echo
  echo "Karte nicht aktuell — es wird NICHT unterschrieben."
  read -r -p "Enter zum Schliessen ..." _
  exit 1
fi

echo
echo "2/4  Profil freigeben"
python3 tools/gesetz/freigeben.py --von "Moritz" --ja
rc=$?

echo
echo "3/4  Freigabe committen"
FASSUNG=$(sed -n 's/.*Fassung: \([0-9][0-9.]*\).*/\1/p' docs/gesetz/00-gesetz.md | head -1)
if [ -n "$(git status --porcelain)" ]; then
  git add -A
  if git commit -q -m "Freigabe ${FASSUNG:-?}"; then
    echo "      $(git log -1 --oneline)"
  else
    echo "      Commit fehlgeschlagen."
  fi
else
  echo "      keine Aenderung"
fi

echo
echo "4/4  Urteil"
python3 tools/gesetz/pruefer.py --mit-auswertung | tail -8

echo
echo "------------------------------------------------------------"
case "$rc" in
  0) echo "FREIGEGEBEN — Karte neu, Pruefsummen 3/3, Stand committet. Gesamturteil siehe oben." ;;
  1) echo "GESCHRIEBEN, ABER UNGUELTIG — Meldung oben lesen." ;;
  *) echo "FEHLER (Exit $rc)." ;;
esac
echo
read -r -p "Enter zum Schliessen ..." _
exit "$rc"

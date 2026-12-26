#!/usr/bin/env bash
# Pocket ID v3 migration dry-run: checks only, never migrates.
# Usage: pocket-id-v3-dry-run.sh --data-dir DIR --app-url URL --backup FILE [--callbacks FILE]
set -u
data_dir=""; app_url=""; backup=""; callbacks=""
while [ $# -gt 0 ]; do case "$1" in
  --data-dir) data_dir="$2"; shift 2;;
  --app-url) app_url="$2"; shift 2;;
  --backup) backup="$2"; shift 2;;
  --callbacks) callbacks="$2"; shift 2;;
  *) echo "ALARM: unbekanntes Argument $1" >&2; exit 2;;
esac; done
fail=0
alarm(){ echo "ALARM: $1" >&2; fail=1; }
[ -n "$data_dir" ] && [ -d "$data_dir" ] || alarm "SQLite: Datenverzeichnis fehlt oder ist kein Ordner (v3 erwartet Ordner statt Datei): ${data_dir:-<leer>}"
case "$app_url" in https://*) ;; *) alarm "APP_URL muss https sein: ${app_url:-<leer>}";; esac
if [ -z "$backup" ] || [ ! -s "$backup" ]; then alarm "Backup-Gate: kein nicht-leeres verifiziertes Backup angegeben"; 
elif command -v sqlite3 >/dev/null && ! sqlite3 "$backup" 'PRAGMA integrity_check;' 2>/dev/null | grep -qx ok; then alarm "Backup-Gate: integrity_check fehlgeschlagen"; fi
if [ -n "$callbacks" ]; then
  [ -f "$callbacks" ] || alarm "Callback-Datei fehlt: $callbacks"
  if [ -f "$callbacks" ]; then while IFS= read -r url; do
    case "$url" in ""|\#*|https://*|http://localhost*|http://127.0.0.1*) ;; *) alarm "Callback nicht https: $url";; esac
  done < "$callbacks"; fi
fi
if [ "$fail" -ne 0 ]; then echo "STOPP: Dry-Run fehlgeschlagen, keine Migration." >&2; exit 1; fi
echo "OK: Dry-Run bestanden (Ordner, APP_URL https, Backup-Gate, Callbacks). Keine Migration ausgefuehrt."

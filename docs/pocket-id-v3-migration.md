---
title: Pocket ID v3 — Prüfbericht und Migrationsbündel
status: active
---
# Pocket ID v3 — Prüfbericht und Migrationsbündel

Stand: 2026-12-26. Kein Upgrade ausgeführt, kein Merge ohne Luigis Freigabe.
Refs #116 #115. Gestapelt auf PR #128 (APP_URL), davor #123.

> [!WARNING]
> Rückweg zu v2 nur über verifiziertes Backup vor dem ersten v3-Start.
> Bei jeder Abweichung im Dry-Run: anhalten und Alarm, nicht durchmigrieren.

## Drei Brüche gegen mediNix geprüft

| Bruch | Befund | Beleg / Maßnahme |
|---|---|---|
| SQLite-Ordner statt Datei | Offen am Host: Datenpfad muss Ordner sein, Datei-Pfad bricht v3 | Dry-Run prüft `--data-dir` als existierenden Ordner, sonst ALARM/STOPP |
| Nur https-Callback-URLs | Offen: alle OIDC-Callbacks (Jellyfin SSO, oauth2-proxy 517, Seerr) inventarisieren; http außer localhost = Bruch | Dry-Run liest Callback-Liste, jede http-URL außer localhost/127.0.0.1 stoppt |
| Fehlende APP_URL | Behoben in PR #128: aus Domain abgeleitet + Assertion bei Exposure ohne Domain | Vor v3-Start #123 → #128 mergen und Domain/APP_URL am Host verifizieren; ohne ableitbare https-Adresse Luigi fragen |

## Backup-Gate und Dry-Run

`tools/pocket-id-v3-dry-run.sh --data-dir DIR --app-url https://… --backup FILE [--callbacks FILE]`

Prüft nur, migriert nie: Datenordner, APP_URL https, nicht-leeres Backup
(SQLite `integrity_check`, falls sqlite3 vorhanden), Callback-Liste.
Abweichung = `ALARM` + Exit 1. Verifiziert 2026-12-26: Negativtest
http-Callback stoppt (Exit 1), Positivtest besteht (Exit 0).

## Reihenfolge

1. Backup erstellen und verifizieren (Gate oben).
2. Dry-Run grün, sonst stoppen und melden.
3. Erst nach Luigis Freigabe: v3-Start, Login/Passkey/Callbacks testen.
4. Rückweg nur Backup-Restore, kein Downgrade ohne Backup.

Keine Secret-Werte in diesem Dokument.

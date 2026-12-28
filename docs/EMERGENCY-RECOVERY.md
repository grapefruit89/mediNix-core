---
title: Notfall-Recovery (Live-USB & Generationen)
status: active
---

# Notfall-Recovery: Live-USB & Generationen retten

Einstieg für den Fall, dass ein Agent oder ein destruktiver Befehl (z. B.
`disko` mit `destroy/format/mount`, Issue #48) einen laufenden Host beschädigt
hat. Host-spezifische Pfade und Geräte bleiben in der privaten Host-Schicht;
dieses Runbook beschreibt nur den host-agnostischen Wiederherstellungsweg.

## 1. Sofort stoppen

1. Keine weiteren Schreibbefehle auf dem beschädigten System ausführen.
2. Falls noch gebootet: keine Reparaturversuche mit `mkfs`, `disko` oder
   `nixos-install` auf belegten Geräten, erst Bestand sichern.
3. Uhrzeit, letzte Befehle und betroffene Geräte notieren (Beweislage).

## 2. Vom Live-USB booten

1. Installations-USB mit mediNix-Installer starten, im Live-System bleiben.
2. Zielgeräte mit `lsblk -f` identifizieren und mit der gewohnten
   Hardware-Zuordnung abgleichen; nichts formatieren.
3. Vorhandene Partitionen nur lesend einhängen (`mount -o ro`), um Daten und
   `nixos`-Konfiguration zu prüfen.

## 3. Generationen und Zustand retten

1. Auf dem Zielsystem die Generationen unter `/nix/var/nix/profiles` prüfen
   (`nix-env --list-generations -p /nix/var/nix/profiles/system`).
2. Beschädigte Dateisysteme zuerst kopieren, dann mit den passenden
   Dateisystem-Werkzeugen reparieren; niemals zuerst formatieren.
3. Sauberen Stand aus dem Flake/Backup wiederherstellen, `nixos-install` bzw.
   den vorgesehenen Deploy-Weg nur nach bestätigter Gerätezuordnung nutzen.
4. Nach dem Boot: `systemctl --failed`, `journalctl -b -p err` und die Gates
   prüfen; Abweichungen dokumentieren.

## 4. Vorbeugung im Core

- `5-medinix-core/59-guardrails/594-agent-guard.nix` (opt-in) blockiert
  destruktive `disko`-Aufrufe ohne `--dry-run`; Dry-Run bleibt frei.
- `5-medinix-core/59-guardrails/disko-guard.sh` ist der Wrapper, der nur mit
  `MEDINIX_ALLOW_DISKO_DESTROY=1` destruktive Modi durchlaesst.
- Host-Details, Gerätepfade und Recovery-Zugänge gehoeren in die private
  Host-Schicht, nie in den Core.

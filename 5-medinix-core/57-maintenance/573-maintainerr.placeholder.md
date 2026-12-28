# Maintainerr — Placeholder

Maintainerr (automatic media cleanup) is interesting for mediNix-core.

## Status: Pending
Maintainerr is currently not natively available in nixpkgs.
Once a nixpkgs package exists: replace this placeholder with
573-maintainerr.nix (Port 5730, nodejs profile, caddyClass=internal).

## Nixflix Reference
kiriwalawren/nixflix has a good implementation as reference:
github.com/kiriwalawren/nixflix/tree/main/modules/maintainerr

## Entscheidung 2026-12-27 (#71)

Maintainerr: noch nicht. Ein Dienst, der Medien löscht, hat Zeit.
TRaSH-Defaults sind kein Ziel; Luigis eigene Quality-Settings bleiben
maßgeblich. Löschen bleibt Jellyfin + 579 Delete-Sync (Least Privilege).

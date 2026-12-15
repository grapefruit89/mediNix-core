# `host-examples/` — anonyme Fixtures und Vorlagen

Kanonische Doku für Rollen, Flake-Module und das Zwei-Repo-Modell:
[`docs/HOST-PROFILES.md`](../../docs/HOST-PROFILES.md).

Hier liegen ausschließlich anonyme, synthetische Beispiele ohne echte
Host-Werte (RFC 5737, `example.com`):

- `server.nix` — Server-Fixture (`nixosModules.server`, Jellyfin/Sonarr/Radarr/Prowlarr)
- `player.nix` — Player-Fixture (`nixosModules.player`, SSH)
- `host-template.nix` — Copy-Paste-Vorlage (`nixosModules.minimal`, REPLACE-Marker)
- `simple.nix`, `vpn-confinement.nix` — minimale bzw. VPN-Killswitch-Prüflinge
- `mergerfs-tiering.nix` — host-seitiges MergerFS/Tiering-Beispiel (kein Check)
- `blank-local.nix.example` — Vorlage für lokale Host-Werte

Echte Werte eines Geräts gehören ins private `mediNix-hosts`-Repository unter
`hosts/<name>/` (bzw. in eine gitignorierte lokale Datei), nie in den Core.

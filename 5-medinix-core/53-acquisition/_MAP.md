# _MAP.md — 53-acquisition

[← _MAP.md](../_MAP.md)

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

| Datei | Art | Zeilen | Titel | provides / requires |
|---|---|---:|---|---|
| [531-core-arrs.nix](531-core-arrs.nix) | mod | 85 | Kern-Arr-Trio: Sonarr (532), Radarr (533), Prowlarr (536) | → core-arrs · ← arr-factory |
| [534-readarr.nix](534-readarr.nix) | mod | 34 | Readarr — Book Management (53-acquisition, Service 534) | → readarr · ← arr-factory |
| [535-lidarr.nix](535-lidarr.nix) | mod | 34 | Lidarr — Music Download Manager (53-acquisition, Service 535) | → lidarr · ← arr-factory |
| [537-recyclarr.nix](537-recyclarr.nix) | mod | 221 | Recyclarr - TRaSH-Guides Sync (Declarative) | → recyclarr · ← framework |
| [538-provisioning.nix](538-provisioning.nix) | mod | 254 | Arr API provisioning oneshot | → provisioning |
| [arr-factory.nix](arr-factory.nix) | lib | 327 | Servarr-Factory: Modul-Factory + .NET-Env + API-Key-Sync (eine Datei) | → arr-factory, 53-acquisition/arr-factory, arr-module, arr-settings, arr-key-sync · ← 50-core/500-framework, 50-core/service-factory, 50-core/503-policies, 51-ingress/ingress-access |

> **Begleitdateien:** `AGENTS.md` (4.5K) · `README.md` (4.6K) · `data/` (4 Dateien, 490K)

# _MAP.md — 52-security

[← _MAP.md](../_MAP.md)

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

| Datei | Art | Zeilen | Titel | provides / requires |
|---|---|---:|---|---|
| [520-core-security.nix](520-core-security.nix) | mod | 244 | Host baseline: media GID, break-glass user, recommended sysctl, optional LUKS+TPM2 | — |
| [521-creds.nix](521-creds.nix) | mod | 241 | Sealed-only systemd-creds contract | → creds |
| [525-vpn.nix](525-vpn.nix) | mod | 411 | WireGuard Interface, Policy Routing & Killswitch (52-security) | → vpn |
| [526-zonen.nix](526-zonen.nix) | draft | 353 | Interface-gebundene Zonen-Firewall: Default-Deny im INPUT-Pfad | → zonen |
| [527-ssh-guard.nix](527-ssh-guard.nix) | mod | 360 | SSH-Aussperrschutz: Assertions für Port, Key und Policy | → ssh-guard |
| [528-geoip.nix](528-geoip.nix) | mod | 209 | GeoIP-Allowlist: nur Privatpersonen aus erlaubten Laendern | → geoip |
| [creds.nix](creds.nix) | lib | 69 | systemd-creds path contract | → creds-helper, 52-security/creds |

> **Begleitdateien:** `AGENTS.md` (3.0K) · `README.md` (9.6K)

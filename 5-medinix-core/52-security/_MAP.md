# _MAP.md — 52-security

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md)

**Kurzrolle:** Fundamentale Host-Sicherheit — sealed systemd-Credentials, Break-glass-Zugang, WireGuard/VPN-Confinement und additive Host-Härtung.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|
| [520-core-security.nix](520-core-security.nix) | core-security | mod | 244 | Host baseline: media GID, break-glass user, recommended sysctl, optional LUKS+TPM2 | — | — |
| [521-creds.nix](521-creds.nix) | creds | mod | 241 | Sealed-only systemd-creds contract | — | — |
| [525-vpn.nix](525-vpn.nix) | vpn | mod | 411 | WireGuard Interface, Policy Routing & Killswitch (52-security) | — | — |
| [526-zonen.nix](526-zonen.nix) | zonen | draft | 353 | Interface-gebundene Zonen-Firewall: Default-Deny im INPUT-Pfad | — | — |
| [527-ssh-guard.nix](527-ssh-guard.nix) | ssh-guard | mod | 360 | SSH-Aussperrschutz: Assertions für Port, Key und Policy | — | — |
| [528-geoip.nix](528-geoip.nix) | geoip | mod | 209 | GeoIP-Allowlist: nur Privatpersonen aus erlaubten Laendern | — | — |
| [creds.nix](creds.nix) | creds-helper | lib | 69 | systemd-creds path contract | — | — |

## Querverbindungen

- **Ausgehende Dekaden:** —
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** [packages/geoip-allow](../../packages/geoip-allow/default.nix)

## Begleitdateien

- [AGENTS.md](AGENTS.md) (3.0K)
- [README.md](README.md) (9.6K)

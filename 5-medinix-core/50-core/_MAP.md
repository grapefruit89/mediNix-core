# _MAP.md — 50-core

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md)

**Kurzrolle:** Fundament-Domäne — Host-Baseline und der **Dezimalrahmen** (ADR-0000) als gemeinsame Basis aller Dienste.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|
| [500-framework.nix](500-framework.nix) | framework | mod | 324 | Dezimalrahmen + Registry + Manifest-Schema (eine Datei) | — | [511-caddy.nix](../51-ingress/511-caddy.nix), [512-pocket-id.nix](../51-ingress/512-pocket-id.nix), [515-blocky.nix](../51-ingress/515-blocky.nix) [+4](#volle-rücklinks--3-verbraucher) |
| [500-host-baseline.nix](500-host-baseline.nix) | host-baseline | mod | 984 | Host Hygiene & Systemd Journald Baseline | — | — |
| [501-decimal-engine.nix](501-decimal-engine.nix) | decimal-engine | mod | 194 | Decimal Framework All-in-One Engine, Validation & UPG Injection (ADR-0000) | — | — |
| [502-host.nix](502-host.nix) | host | mod | 343 | Host Settings, Domain Baseline & Chameleon Host Integration (50-core) | — | — |
| [503-policies.nix](503-policies.nix) | policies | mod | 566 | Systemd-Policies: Haertung, Speicher/OOM, On-Demand-HTTP (eine Datei) | — | [arr-factory.nix](../53-acquisition/arr-factory.nix) |
| [504-roles.nix](504-roles.nix) | roles | mod | 70 | Rollen-Preset: medinix.role (none\|minimal\|server\|player) | — | — |
| [506-smoke-tests.nix](506-smoke-tests.nix) | smoke-tests | mod | 158 | Smoke-Tests: Port-Isomorphie (Modul) und QEMU-Unit-Start | — | — |
| [508-cluster-contract.nix](508-cluster-contract.nix) | cluster-contract | mod | 54 | Cluster-Vertrag: gemeinsame Host-Werte fuer Server- und Player-Host | — | — |
| [509-installer.nix](509-installer.nix) | installer | mod | 707 | Headless WLAN-SSH-USB-Installer | — | — |
| [gpu.nix](gpu.nix) | 50-core-gpu | lib | 240 | GPU hardware acceleration abstraction | — | — |
| [repl.nix](repl.nix) | repl | lib | 34 | Nix-REPL mit gepinnten nixpkgs | — | — |
| [service-contract.nix](service-contract.nix) | service-contract | lib | 495 | Manifest-Schema und Compliance-Assertions | — | — |
| [service-factory.nix](service-factory.nix) | service-factory | lib | 246 | Systemd-native Service Factory (mkService, isolation=systemd-only) | — | [511-caddy.nix](../51-ingress/511-caddy.nix), [512-pocket-id.nix](../51-ingress/512-pocket-id.nix), [513-ddns.nix](../51-ingress/513-ddns.nix) [+3](#volle-rücklinks--3-verbraucher) |

## Querverbindungen

- **Ausgehende Dekaden:** —
- **Eingehende Dekaden:** [51-ingress](../51-ingress/_MAP.md) · [53-acquisition](../53-acquisition/_MAP.md)
- **Genutzte Pakete:** [packages/droppedneedle](../../packages/droppedneedle/default.nix) · [packages/overlook](../../packages/overlook/default.nix) · [packages/readmeabook](../../packages/readmeabook/default.nix)

### Volle Rücklinks (> 3 Verbraucher)

- [500-framework.nix](500-framework.nix): [511-caddy.nix](../51-ingress/511-caddy.nix), [512-pocket-id.nix](../51-ingress/512-pocket-id.nix), [515-blocky.nix](../51-ingress/515-blocky.nix), [516-crowdsec.nix](../51-ingress/516-crowdsec.nix), [517-oauth2-proxy.nix](../51-ingress/517-oauth2-proxy.nix), [537-recyclarr.nix](../53-acquisition/537-recyclarr.nix), [arr-factory.nix](../53-acquisition/arr-factory.nix)
- [service-factory.nix](service-factory.nix): [511-caddy.nix](../51-ingress/511-caddy.nix), [512-pocket-id.nix](../51-ingress/512-pocket-id.nix), [513-ddns.nix](../51-ingress/513-ddns.nix), [515-blocky.nix](../51-ingress/515-blocky.nix), [516-crowdsec.nix](../51-ingress/516-crowdsec.nix), [arr-factory.nix](../53-acquisition/arr-factory.nix)

## Begleitdateien

- [AGENTS.md](AGENTS.md) (5.5K)
- [BANNED_TECHNOLOGIES.md](BANNED_TECHNOLOGIES.md) (19K)
- [README.md](README.md) (1.0K)
- [banned-ratchet.json](banned-ratchet.json) (13K)

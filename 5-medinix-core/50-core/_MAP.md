# _MAP.md — 50-core

[← _MAP.md](../_MAP.md)

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

| Datei | Art | Zeilen | Titel | provides / requires |
|---|---|---:|---|---|
| [500-framework.nix](500-framework.nix) | mod | 324 | Dezimalrahmen + Registry + Manifest-Schema (eine Datei) | — |
| [500-host-baseline.nix](500-host-baseline.nix) | mod | 981 | Host Hygiene & Systemd Journald Baseline | — |
| [501-decimal-engine.nix](501-decimal-engine.nix) | mod | 194 | Decimal Framework All-in-One Engine, Validation & UPG Injection (ADR-0000) | — |
| [502-host.nix](502-host.nix) | mod | 343 | Host Settings, Domain Baseline & Chameleon Host Integration (50-core) | — |
| [503-policies.nix](503-policies.nix) | mod | 566 | Systemd-Policies: Haertung, Speicher/OOM, On-Demand-HTTP (eine Datei) | — |
| [504-roles.nix](504-roles.nix) | mod | 70 | Rollen-Preset: medinix.role (none\|minimal\|server\|player) | — |
| [506-smoke-tests.nix](506-smoke-tests.nix) | mod | 158 | Smoke-Tests: Port-Isomorphie (Modul) und QEMU-Unit-Start | — |
| [508-cluster-contract.nix](508-cluster-contract.nix) | mod | 36 | Cluster-Vertrag: gemeinsame Host-Werte fuer Server- und Player-Host | — |
| [509-installer.nix](509-installer.nix) | mod | 696 | Headless WLAN-SSH-USB-Installer | — |
| [gpu.nix](gpu.nix) | lib | 240 | GPU hardware acceleration abstraction | → gpuLib |
| [repl.nix](repl.nix) | lib | 34 | Nix-REPL mit gepinnten nixpkgs | — |
| [service-contract.nix](service-contract.nix) | lib | 495 | Manifest-Schema und Compliance-Assertions | — |
| [service-factory.nix](service-factory.nix) | lib | 244 | Systemd-native Service Factory (mkService, isolation=systemd-only) | → mkService |

> **Begleitdateien:** `AGENTS.md` (5.5K) · `BANNED_TECHNOLOGIES.md` (19K) · `README.md` (1.0K) · `banned-ratchet.json` (13K)

# 50-core — Fundament

Engine, Host-Grundlagen und Host-Profile. Diese Domäne ist kein Dienst; sie
liefert den Dezimalrahmen (Port = UID = GID = Nummer × 10) und die Bausteine,
die alle anderen Dekaden konsumieren.

## Dateien

| Datei | Rolle |
|---|---|
| `501-decimal-engine.nix` | Formel und Konten-Ableitung |
| `502-host.nix` | Host-Integration (nftables/Router-Adapter), Domain-Assertions |
| `504-profile-blank.nix` | **Host-Profil** `blankTemplate` (opt-in, Default aus) |
| `505-profile-q958.nix` | **Host-Profil** `q958` (opt-in, Default aus) |
| `500-host-baseline.nix` | journald-Baseline, SSH-Aussperrschutz, oomd |
| `500-framework.nix` | SSoT: Dezimalrahmen + Registry (Nummern/Ports/UIDs) + Manifest-Schema |
| `service-factory.nix`, `service-contract.nix` | Unit-Gerüst und Manifest-Schema |
| `503-policies.nix` | systemd-Härtung, OOM-/Speicher-Policy, On-Demand-HTTP |
| `gpu.nix` | 5-Wege-Erkennung (rein deklarativ) |
| `repl.nix` | REPL-Einstieg |
| `506-smoke-tests.nix` | Tests neben dem Vertrag, den sie prüfen (Modul + QEMU) |

## Host-Profile

Die beiden Profile sind standardmäßig **deaktiviert**. Ohne
`medinix.hostProfiles.<profil>.enable = true` setzt dieses Modul keine
Host-Werte (kein `fileSystems`, `boot.*`, `sysctl`, `openssh`, `zramSwap`,
`chrony`/`avahi`/`fstrim`).

- `blankTemplate` — Gerüst für neue Hosts (Disks als Platzhalter, Bootloader,
  SSH-Policy, GPU-Familie, Storage-SSOT)
- `q958` — vollständiges Referenzprofil des Fujitsu Esprimo Q958

Verwendung, Grenze zur lokalen `local.nix` und die GPU-Erkennung:
[`docs/HOST-PROFILES.md`](../../docs/HOST-PROFILES.md)

Flake-Outputs: `nixosModules.hostTemplate` und `nixosModules.q958`.

# _MAP.md — Karte des Bestands

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

**Zahlen:** 56 Module · 7 Libs · 10 Daten · 25 Docs · 7 Beispiele · 8 Pakete

Links: [_QUELLEN.md](_QUELLEN.md) · [_MANIFEST.tsv](../_MANIFEST.tsv)

## Dekaden

| Dekade | Mod | Lib | Kurzrolle |
|---|---:|---:|---|
| [50-core](50-core/_MAP.md) | 9 | 4 | Fundament-Domäne — Host-Baseline und der **Dezimalrahmen** (ADR-0000), |
| [51-ingress](51-ingress/_MAP.md) | 10 | 1 | ingress |
| [52-security](52-security/_MAP.md) | 6 | 1 | Fundamentale Host-Sicherheit: sealed systemd-Credentials (521), Break-glass-User `media-admin` (520), `medinix.recomm... |
| [53-acquisition](53-acquisition/_MAP.md) | 5 | 1 | Beschaffung — Indexer-Anbindung und die *arr-Suite (Suche, Überwachung, Download-Auftrag). |
| [54-processing](54-processing/_MAP.md) | 1 | 0 | Processing — Usenet-Download und das Verschieben von Medien zwischen Speicher-Tiers. |
| [55-core](55-core/_MAP.md) | 7 | 0 | Der Kern des Systems — Wiedergabe und Anfrage, paarweise. |
| [57-maintenance](57-maintenance/_MAP.md) | 6 | 0 | Wartung — Provisionierung, Backup, Drift-/Müll-Erkennung, Updates, Speicher-Tiering. |
| [58-observability](58-observability/_MAP.md) | 10 | 0 | Beobachtbarkeit und Selbstheilung — Benachrichtigungen, Health-Übersicht, Exporters, Wachhunde. |
| [59-guardrails](59-guardrails/_MAP.md) | 2 | 0 | Domänenübergreifende Invarianten — die Assertions, die kein einzelnes Modul allein verantworten kann. |

## Wurzel & Beispiele

- [default.nix](default.nix) (1520 Z)
- Beispiele: [blank-local.nix.example](host-examples/blank-local.nix.example) (146 Z) · [host-template.nix](host-examples/host-template.nix) (86 Z) · [mergerfs-tiering.nix](host-examples/mergerfs-tiering.nix) (107 Z) · [player.nix](host-examples/player.nix) (44 Z) · [server.nix](host-examples/server.nix) (58 Z) · [simple.nix](host-examples/simple.nix) (81 Z) · [vpn-confinement.nix](host-examples/vpn-confinement.nix) (127 Z)

## Pakete (packages/)

Referenzen gescannt über `5-medinix-core/` und `flake.nix`.

| Paket | Referenziert von |
|---|---|
| `packages/arr-provision` | `5-medinix-core/53-acquisition/538-provisioning.nix`, `flake.nix` |
| `packages/droppedneedle` | `5-medinix-core/50-core/500-framework.nix`, `5-medinix-core/55-core/556-droppedneedle.nix`, `5-medinix-core/58-observability/589-overlook.nix`, `flake.nix` |
| `packages/geoip-allow` | `5-medinix-core/52-security/528-geoip.nix` |
| `packages/hostctl` | `flake.nix` |
| `packages/learn-remote` | — |
| `packages/medinix-cli` | `5-medinix-core/default.nix`, `flake.nix` |
| `packages/overlook` | `5-medinix-core/50-core/500-framework.nix`, `5-medinix-core/51-ingress/511-caddy.nix`, `5-medinix-core/58-observability/589-overlook.nix`, `flake.nix` |
| `packages/readmeabook` | `5-medinix-core/50-core/500-framework.nix`, `5-medinix-core/53-acquisition/538-provisioning.nix`, `5-medinix-core/55-core/555-readmeabook.nix`, `5-medinix-core/58-observability/589-overlook.nix`, `flake.nix` |

# _MAP.md — 58-observability

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md)

**Kurzrolle:** Beobachtbarkeit und Selbstheilung — Benachrichtigungen, Health-Übersicht, Exporters und Wachhunde.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|
| [580-victoria.nix](580-victoria.nix) | victoria | mod | 285 | VictoriaLogs & VictoriaMetrics — Zentrales Log- & Metrik-Backend (Slot 580) | — | — |
| [581-ntfy.nix](581-ntfy.nix) | ntfy | mod | 203 | ntfy — internal notification backend | — | — |
| [582-gatus.nix](582-gatus.nix) | gatus | mod | 416 | Gatus — Health Dashboard (Manifest-Konsument, Service 582) | — | — |
| [583-runtime-guard.nix](583-runtime-guard.nix) | runtime-guard | mod | 126 | Runtime-Guard - hourly check of the running machine (nftables/0.0.0.0/VPN) | — | — |
| [584-post-boot-watchdog.nix](584-post-boot-watchdog.nix) | post-boot-watchdog | mod | 89 | Post-Boot Watchdog — once 180s after boot: restart failed services | — | — |
| [585-exporters.nix](585-exporters.nix) | exporters | mod | 108 | Exporters — Manifest-driven Prometheus Exporters (Observability-Konsument) | — | — |
| [586-vpn-selftest.nix](586-vpn-selftest.nix) | vpn-selftest | mod | 139 | VPN-Laufzeit-Selftest & Killswitch-Validierung | — | — |
| [587-disk-health.nix](587-disk-health.nix) | disk-health | mod | 69 | SMART Physical Drive Health & Failure Alerts (smartd) | — | — |
| [588-audit-policy.nix](588-audit-policy.nix) | audit-policy | mod | 76 | Linux-Audit (auditd) — Kernel-Ereignisse als Ereignisquelle | — | — |
| [589-overlook.nix](589-overlook.nix) | overlook | mod | 382 | Overlook — Homelab-Dashboard (read-only Aggregator) | — | — |

## Querverbindungen

- **Ausgehende Dekaden:** —
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** [packages/droppedneedle](../../packages/droppedneedle/default.nix) · [packages/overlook](../../packages/overlook/default.nix) · [packages/readmeabook](../../packages/readmeabook/default.nix)

## Begleitdateien

- [AGENTS.md](AGENTS.md) (3.4K)
- [README.md](README.md) (5.8K)

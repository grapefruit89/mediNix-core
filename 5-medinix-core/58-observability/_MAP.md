# _MAP.md — 58-observability

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-58-observability](../../docs/adr/ADR-58-observability.md)

**Kurzrolle:** Beobachtbarkeit und Selbstheilung — Benachrichtigungen, Health-Übersicht, Exporters und Wachhunde.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [580-victoria.nix](580-victoria.nix) | victoria | mod | 365 | VictoriaLogs & VictoriaMetrics — Zentrales Log- & Metrik-Backend (Slot 580) | — | [framework](../lib/framework.nix), [programm-register](../lib/programm-register.nix), [version-ratchet](../lib/version-ratchet.nix) | — |
| [581-ntfy.nix](581-ntfy.nix) | ntfy | mod | 219 | ntfy — internal notification backend | ntfy | [ingress-access](../lib/ingress-access.nix), [programm-register](../lib/programm-register.nix), [service-factory](../lib/service-factory.nix) | — |
| [582-gatus.nix](582-gatus.nix) | gatus | mod | 431 | Gatus — Health Dashboard (Manifest-Konsument, Service 582) | gatus | [framework](../lib/framework.nix), [programm-register](../lib/programm-register.nix), [service-factory](../lib/service-factory.nix) | — |
| [583-runtime-guard.nix](583-runtime-guard.nix) | runtime-guard | mod | 132 | Runtime-Guard - hourly check of the running machine (nftables/0.0.0.0/VPN) | runtime-guard | [policies](../50-foundation/503-policies.nix), [framework](../lib/framework.nix) | — |
| [584-post-boot-watchdog.nix](584-post-boot-watchdog.nix) | post-boot-watchdog | mod | 97 | Post-Boot Watchdog — once 180s after boot: restart failed services | post-boot-watchdog | [policies](../50-foundation/503-policies.nix), [framework](../lib/framework.nix) | — |
| [585-exporters.nix](585-exporters.nix) | exporters | mod | 115 | Exporters — Manifest-driven Prometheus Exporters (Observability-Konsument) | exporters | [policies](../50-foundation/503-policies.nix), [framework](../lib/framework.nix), [version-ratchet](../lib/version-ratchet.nix) | — |
| [586-vpn-selftest.nix](586-vpn-selftest.nix) | vpn-selftest | mod | 139 | VPN-Laufzeit-Selftest & Killswitch-Validierung | vpn-selftest | — | — |
| [587-disk-health.nix](587-disk-health.nix) | disk-health | mod | 70 | SMART Physical Drive Health & Failure Alerts (smartd) | disk-health | — | — |
| [588-audit-policy.nix](588-audit-policy.nix) | audit-policy | mod | 75 | Linux-Audit (auditd) — Kernel-Ereignisse als Ereignisquelle | audit-policy | — | — |
| [589-overlook.nix](589-overlook.nix) | overlook | mod | 395 | Overlook — Homelab-Dashboard (read-only Aggregator) | overlook | [framework](../lib/framework.nix), [programm-register](../lib/programm-register.nix), [service-factory](../lib/service-factory.nix) | — |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [580-victoria.nix](580-victoria.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md) | [VictoriaMetrics/VictoriaMetrics](https://github.com/VictoriaMetrics/VictoriaMetrics) · [releases](https://github.com/VictoriaMetrics/VictoriaMetrics/releases) | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [581-ntfy.nix](581-ntfy.nix) | active | [andon](../../docs/anchors/andon.md), [least-privilege](../../docs/anchors/least-privilege.md) | [binwiederhier/ntfy](https://github.com/binwiederhier/ntfy) · [releases](https://github.com/binwiederhier/ntfy/releases) · pkg:`ntfy-sh` | [NAVIGATION](../../docs/NAVIGATION.md), [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [582-gatus.nix](582-gatus.nix) | active | [andon](../../docs/anchors/andon.md), [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md) | [TwiN/gatus](https://github.com/TwiN/gatus) · [releases](https://github.com/TwiN/gatus/releases) · pkg:`gatus` | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [583-runtime-guard.nix](583-runtime-guard.nix) | active | [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md), [andon](../../docs/anchors/andon.md), [poka-yoke](../../docs/anchors/poka-yoke.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [584-post-boot-watchdog.nix](584-post-boot-watchdog.nix) | active | [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md), [andon](../../docs/anchors/andon.md), [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [585-exporters.nix](585-exporters.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [least-privilege](../../docs/anchors/least-privilege.md), [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md) | intern | — (kein Doku-Link/Backlink) |
| [586-vpn-selftest.nix](586-vpn-selftest.nix) | active | [testing-pyramid](../../docs/anchors/testing-pyramid.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [587-disk-health.nix](587-disk-health.nix) | active | [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md), [andon](../../docs/anchors/andon.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [588-audit-policy.nix](588-audit-policy.nix) | active | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | — (kein Doku-Link/Backlink) |
| [589-overlook.nix](589-overlook.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [ssot-principle](../../docs/anchors/ssot-principle.md) | [bnlqn/overlook](https://github.com/bnlqn/overlook) · [releases](https://github.com/bnlqn/overlook/releases) | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |

## Querverbindungen

- **Dekaden-ADR:** [ADR-58-observability.md](../../docs/adr/ADR-58-observability.md)
- **Ausgehende Dekaden:** [50-foundation](../50-foundation/_MAP.md)
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** [packages/droppedneedle](../../packages/droppedneedle/default.nix) · [packages/overlook](../../packages/overlook/default.nix) · [packages/readmeabook](../../packages/readmeabook/default.nix)

## Begleitdateien

- [AGENTS.md](AGENTS.md) (3.4K)
- [README.md](README.md) (5.8K)

# _MAP.md — 58-observability

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-58-observability](../../docs/adr/ADR-58-observability.md)

**Kurzrolle:** Beobachtbarkeit und Selbstheilung — Benachrichtigungen, Health-Übersicht, Exporters und Wachhunde.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [580-victoria.nix](580-victoria.nix) | victoria | mod | 285 | VictoriaLogs & VictoriaMetrics — Zentrales Log- & Metrik-Backend (Slot 580) | — | — | — |
| [581-ntfy.nix](581-ntfy.nix) | ntfy | mod | 203 | ntfy — internal notification backend | ntfy | [framework](../50-core/500-framework.nix), [service-factory](../50-core/service-factory.nix), [ingress-access](../51-ingress/ingress-access.nix) | — |
| [582-gatus.nix](582-gatus.nix) | gatus | mod | 416 | Gatus — Health Dashboard (Manifest-Konsument, Service 582) | gatus | [framework](../50-core/500-framework.nix), [service-factory](../50-core/service-factory.nix) | — |
| [583-runtime-guard.nix](583-runtime-guard.nix) | runtime-guard | mod | 126 | Runtime-Guard - hourly check of the running machine (nftables/0.0.0.0/VPN) | runtime-guard | [framework](../50-core/500-framework.nix), [policies](../50-core/503-policies.nix) | — |
| [584-post-boot-watchdog.nix](584-post-boot-watchdog.nix) | post-boot-watchdog | mod | 89 | Post-Boot Watchdog — once 180s after boot: restart failed services | post-boot-watchdog | [framework](../50-core/500-framework.nix), [policies](../50-core/503-policies.nix) | — |
| [585-exporters.nix](585-exporters.nix) | exporters | mod | 108 | Exporters — Manifest-driven Prometheus Exporters (Observability-Konsument) | exporters | [policies](../50-core/503-policies.nix) | — |
| [586-vpn-selftest.nix](586-vpn-selftest.nix) | vpn-selftest | mod | 139 | VPN-Laufzeit-Selftest & Killswitch-Validierung | vpn-selftest | [framework](../50-core/500-framework.nix) | — |
| [587-disk-health.nix](587-disk-health.nix) | disk-health | mod | 69 | SMART Physical Drive Health & Failure Alerts (smartd) | disk-health | [framework](../50-core/500-framework.nix) | — |
| [588-audit-policy.nix](588-audit-policy.nix) | audit-policy | mod | 76 | Linux-Audit (auditd) — Kernel-Ereignisse als Ereignisquelle | audit-policy | — | — |
| [589-overlook.nix](589-overlook.nix) | overlook | mod | 382 | Overlook — Homelab-Dashboard (read-only Aggregator) | overlook | [framework](../50-core/500-framework.nix), [service-factory](../50-core/service-factory.nix) | — |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [580-victoria.nix](580-victoria.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md) | [VictoriaMetrics/VictoriaMetrics](https://github.com/VictoriaMetrics/VictoriaMetrics) · [releases](https://github.com/VictoriaMetrics/VictoriaMetrics/releases) | — |
| [581-ntfy.nix](581-ntfy.nix) | active | [andon](../../docs/anchors/andon.md), [least-privilege](../../docs/anchors/least-privilege.md) | [binwiederhier/ntfy](https://github.com/binwiederhier/ntfy) · [releases](https://github.com/binwiederhier/ntfy/releases) · pkg:`ntfy-sh` | — |
| [582-gatus.nix](582-gatus.nix) | active | [andon](../../docs/anchors/andon.md), [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md) | [TwiN/gatus](https://github.com/TwiN/gatus) · [releases](https://github.com/TwiN/gatus/releases) · pkg:`gatus` | — |
| [583-runtime-guard.nix](583-runtime-guard.nix) | active | [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md), [andon](../../docs/anchors/andon.md), [poka-yoke](../../docs/anchors/poka-yoke.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | — |
| [584-post-boot-watchdog.nix](584-post-boot-watchdog.nix) | active | [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md), [andon](../../docs/anchors/andon.md), [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md) | intern | — |
| [585-exporters.nix](585-exporters.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [least-privilege](../../docs/anchors/least-privilege.md), [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md) | intern | — |
| [586-vpn-selftest.nix](586-vpn-selftest.nix) | active | [testing-pyramid](../../docs/anchors/testing-pyramid.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | — |
| [587-disk-health.nix](587-disk-health.nix) | active | [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md), [andon](../../docs/anchors/andon.md) | intern | — |
| [588-audit-policy.nix](588-audit-policy.nix) | active | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | — |
| [589-overlook.nix](589-overlook.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [ssot-principle](../../docs/anchors/ssot-principle.md) | [bnlqn/overlook](https://github.com/bnlqn/overlook) · [releases](https://github.com/bnlqn/overlook/releases) | — |

## Querverbindungen

- **Dekaden-ADR:** [ADR-58-observability.md](../../docs/adr/ADR-58-observability.md)
- **Ausgehende Dekaden:** [50-core](../50-core/_MAP.md) · [51-ingress](../51-ingress/_MAP.md)
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** [packages/droppedneedle](../../packages/droppedneedle/default.nix) · [packages/overlook](../../packages/overlook/default.nix) · [packages/readmeabook](../../packages/readmeabook/default.nix)

## Begleitdateien

- [AGENTS.md](AGENTS.md) (3.4K)
- [README.md](README.md) (5.8K)

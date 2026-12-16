# _MAP.md — 58-observability

[← _MAP.md](../_MAP.md)

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

| Datei | Art | Zeilen | Titel | provides / requires |
|---|---|---:|---|---|
| [580-victoria.nix](580-victoria.nix) | mod | 285 | VictoriaLogs & VictoriaMetrics — Zentrales Log- & Metrik-Backend (Slot 580) | — |
| [581-ntfy.nix](581-ntfy.nix) | mod | 203 | ntfy — internal notification backend | → ntfy |
| [582-gatus.nix](582-gatus.nix) | mod | 416 | Gatus — Health Dashboard (Manifest-Konsument, Service 582) | → gatus |
| [583-runtime-guard.nix](583-runtime-guard.nix) | mod | 126 | Runtime-Guard - hourly check of the running machine (nftables/0.0.0.0/VPN) | → runtime-guard |
| [584-post-boot-watchdog.nix](584-post-boot-watchdog.nix) | mod | 89 | Post-Boot Watchdog — once 180s after boot: restart failed services | → post-boot-watchdog |
| [585-exporters.nix](585-exporters.nix) | mod | 108 | Exporters — Manifest-driven Prometheus Exporters (Observability-Konsument) | → exporters |
| [586-vpn-selftest.nix](586-vpn-selftest.nix) | mod | 139 | VPN-Laufzeit-Selftest & Killswitch-Validierung | → vpn-selftest |
| [587-disk-health.nix](587-disk-health.nix) | mod | 69 | SMART Physical Drive Health & Failure Alerts (smartd) | → disk-health |
| [588-audit-policy.nix](588-audit-policy.nix) | mod | 76 | Linux-Audit (auditd) — Kernel-Ereignisse als Ereignisquelle | → audit-policy |
| [589-overlook.nix](589-overlook.nix) | mod | 382 | Overlook — Homelab-Dashboard (read-only Aggregator) | → overlook |

> **Begleitdateien:** `AGENTS.md` (3.4K) · `README.md` (5.8K)

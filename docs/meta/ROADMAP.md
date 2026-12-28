---
title: mediNix-core — Roadmap (Aktive Zukunfts-Meilensteine)
status: active
---
# mediNix-core — Roadmap (Aktive Zukunfts-Meilensteine)

Zukunftsorientierte Meilensteine und Entwicklungsphasen.

> **Vor dieser Roadmap lesen:** [SCRATCHBOARD.md](../../SCRATCHBOARD.md) — aktueller
> Projektstand, offene Arbeit und Sicherheitsgrenzen.

> **Regel:** Offene Einzelaufgaben leben ausschließlich in
> `/home/moritz/repos/mediNix-core/docs/archive/todo/tasks.json` (einzige Handquelle seit 2026-11-05;
> die früheren Sichten `docs/TODO.md` und `docs/PLAN.md` sind abgeschafft und existieren nicht mehr).
> Alt-Roadmaps liegen nicht mehr im Repo: `docs/audit/` wurde mit Commit `3ffaf27` nach Obsidian
> ausgelagert; die Quellen migrationsbedingter Punkte stehen als `original_ref` in `tasks.json`.
> Budget: ≤ 50 Zeilen (0x `[x]`).

---

## Phase 1 — Host-Integration & Flotten-Rollout (Welle 1)
- Host-Belegung `esprimo-q958` vollständig verifizieren und deployen.
- VM-Smoke-Test und Service-Verträge auf physischer Hardware abnehmen.
- Ingress-Routing (`511-caddy`), SSO (`512-pocket-id`) und Blocky (`515`) im LAN testen.

## Phase 2 — Backup-Härtung & Drift-Erkennung (Welle 2)
- Automatisierte Backup-Routinen (`576-backup`) mit Offline-Restore-Verifikation.
- Drift-Erkennung und verwaiste Datenbereinigung (`577-hygiene`; die früheren Einzeldateien `577-drift`/`578-orphan-cleanup` sind dort aufgegangen).
- Key-Rotation und sealed Credential-Lifecycle automatisieren.

## Phase 3 — Observability & Alerting-Ausbau (Welle 3)
- Gatus-Dashboards (`582-gatus`) und Push-Benachrichtigungen (`581-ntfy`) schärfen.
- Runtime-Guard (`583`) und Boot-Watchdog (`584`) mit automatischer Selbstheilung.
- Langzeit-Metriken und Exporter-Audit (`585-exporters`).

## Phase 4 — Vollständige Autonomie
- Zero-Docker-Produktivbetrieb im 24/7-Homelab.
- Vollständig deklaratives Flake-Deployment ohne Host-Drift.

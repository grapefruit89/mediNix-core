# _MAP.md — 59-guardrails

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-59-guardrails](../../docs/adr/ADR-59-guardrails.md)

**Kurzrolle:** Domänenübergreifende Invarianten — die Assertions, die kein einzelnes Modul allein verantworten kann.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [591-cross-domain.nix](591-cross-domain.nix) | cross-domain | mod | 400 | Fail-closed assertions across domains | — | [framework](../lib/framework.nix) | — |
| [592-architecture-guardrails.nix](592-architecture-guardrails.nix) | architecture-guardrails | mod | 453 | Globale Architektur-Guardrails: Zero-Container, SQLite-Schutz, Netns-Verbot | — | — | — |
| [593-bind-guard.nix](593-bind-guard.nix) | bind-guard | mod | 89 | Opt-in global SocketBindDeny for registry ports (foreign-bind guard) | — | [framework](../lib/framework.nix) | — |
| [594-agent-guard.nix](594-agent-guard.nix) | agent-guard | mod | 34 | Repo-Guard: destructive disko actions only with explicit human override | — | — | — |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [591-cross-domain.nix](591-cross-domain.nix) | active | [design-by-contract](../../docs/anchors/design-by-contract.md), [poka-yoke](../../docs/anchors/poka-yoke.md) | intern | — (kein Doku-Link/Backlink) |
| [592-architecture-guardrails.nix](592-architecture-guardrails.nix) | active | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [593-bind-guard.nix](593-bind-guard.nix) | active | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | — (kein Doku-Link/Backlink) |
| [594-agent-guard.nix](594-agent-guard.nix) | active | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | [EMERGENCY-RECOVERY](../../docs/EMERGENCY-RECOVERY.md), [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |

## Querverbindungen

- **Dekaden-ADR:** [ADR-59-guardrails.md](../../docs/adr/ADR-59-guardrails.md)
- **Ausgehende Dekaden:** —
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** —

## Begleitdateien

- [AGENTS.md](AGENTS.md) (2.9K)
- [README.md](README.md) (2.1K)
- [disko-guard.sh](disko-guard.sh) (0.6K)

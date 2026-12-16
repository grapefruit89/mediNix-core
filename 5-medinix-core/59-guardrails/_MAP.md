# _MAP.md — 59-guardrails

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-59-guardrails](../../docs/adr/ADR-59-guardrails.md)

**Kurzrolle:** Domänenübergreifende Invarianten — die Assertions, die kein einzelnes Modul allein verantworten kann.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [591-cross-domain.nix](591-cross-domain.nix) | cross-domain | mod | 297 | Fail-closed assertions across domains | — | [framework](../50-core/500-framework.nix) | — |
| [592-architecture-guardrails.nix](592-architecture-guardrails.nix) | architecture-guardrails | mod | 278 | Globale Architektur-Guardrails: Zero-Container, SQLite-Schutz, Netns-Verbot | — | [framework](../50-core/500-framework.nix) | — |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [591-cross-domain.nix](591-cross-domain.nix) | active | [design-by-contract](../../docs/anchors/design-by-contract.md), [poka-yoke](../../docs/anchors/poka-yoke.md) | intern | — |
| [592-architecture-guardrails.nix](592-architecture-guardrails.nix) | active | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | — |

## Querverbindungen

- **Dekaden-ADR:** [ADR-59-guardrails.md](../../docs/adr/ADR-59-guardrails.md)
- **Ausgehende Dekaden:** [50-core](../50-core/_MAP.md)
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** —

## Begleitdateien

- [AGENTS.md](AGENTS.md) (2.6K)
- [README.md](README.md) (2.1K)

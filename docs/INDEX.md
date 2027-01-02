---
title: mediNix-core Knowledge Base
sections: [agent-routing-start-here, service-map, kategorien, vollstaendiger-index]
status: active
---
# mediNix-core Knowledge Base

Diese Dokumentation dient als Single Source of Truth (SSoT) für das mediNix-core Projekt. Sie ist als "OKF-light" Wiki für Agenten und Menschen aufgebaut.

## 🧭 Agent Routing (START HERE)

**Eine Frage, ein Ort.** Wenn du nicht weißt, wo du lesen sollst: hier nachsehen.
Drei Gruppen: **Einstieg** (womit fange ich an) · **Regeln** (was darf ich) ·
**Referenz** (nachschlagen, generiert oder extern).

### Einstieg

| Frage | Ort | Gepflegt von |
|---|---|---|
| Was ist der aktuelle Projektstand und was ist offen? | [`SCRATCHBOARD.md`](../SCRATCHBOARD.md) — zentrales Board (vor TODO/ROADMAP) | Mensch |
| Wie lege ich einen Dienst / Ingress / Credential an? | [`NAVIGATION.md`](NAVIGATION.md) — Aufgabe → Lese-Reihenfolge | Mensch |
| Was ist als Nächstes zu tun? | [`archive/todo/tasks.json`](archive/todo/tasks.json) — via `medinix` / SSoT | Mensch |
| Welcher Dienst hat welchen Port/UID? | `Service Map` weiter unten (aus `5-medinix-core/lib/framework.nix`) | Mensch |
| Was war der Befund vom `<Datum>`? | Obsidian-Archiv (extern: `~/Obsidian/Nix Drama/audit-archive/`) — Historischer Lernweg | Archiv |

### Regeln

| Frage | Ort | Gepflegt von |
|---|---|---|
| Darf ich das überhaupt? Was ist verboten? | [`../AGENTS.md`](../AGENTS.md), [`CONVENTIONS.md`](CONVENTIONS.md), [`LASTEN-PFLICHTENHEFT.md`](LASTEN-PFLICHTENHEFT.md) | Mensch |
| **Verworfen bleibt verworfen (1-SSoT-Ratsche)** | [`../5-medinix-core/50-foundation/banned-ratchet.json`](../5-medinix-core/50-foundation/banned-ratchet.json) + [`../5-medinix-core/50-foundation/BANNED_TECHNOLOGIES.md`](../5-medinix-core/50-foundation/BANNED_TECHNOLOGIES.md) (erzwungen durch `592` & `verify.sh`) | Mensch (append-only) |
| Warum ist etwas so entschieden? | [`adr/`](adr/) — `ADR-<id>-<slug>.md` | Mensch, unveränderlich |

### Referenz (nachschlagen, generiert oder extern)

| Frage | Ort | Gepflegt von |
|---|---|---|
| Wie greifen die Schichten 50–59 ineinander? | [`arch/`](arch/) — `ARCH-51-*.md`, `ARCH-0000-framework-appendix.md` | Mensch |
| Wie sehen vollständige Host-Konfigurationen aus? | [`5-medinix-core/host-examples/`](../5-medinix-core/host-examples/) — simple, vpn-confinement, mergerfs-tiering | Code (Flake-Checks) |
| Wo finde ich den NixOS-Denkrahmen & Vokabular? | [`NIXOS-ANCHORS.md`](NIXOS-ANCHORS.md) | Mensch |
| Warum ist Dienst X so gebaut und nicht anders? | [`MODULE-PAGES.md`](MODULE-PAGES.md) + `58-observability/README.md` | Mensch |
| Wie baue ich ein Modul / eine Unit? | `../lib/service-factory.nix` | Code |
| Wie debugge ich einen Dienst? | [`RUNBOOK.md`](RUNBOOK.md) §5 + `medinix triage <symptom>` | generiert aus `runbook.json` |
| Wie onboarde ich neue Software? | [`RUNBOOK.md`](RUNBOOK.md) §8 — NixOS/systemd zuerst, dann Upstream-Recherche + `5-medinix-core/50-foundation/programm-register.json` | Mensch |
| Wie mache ich X mit Nix? (Fremdwissen) | [`NIXOS-ANCHORS.md`](NIXOS-ANCHORS.md) (Denkrahmen + Vokabular) · nixpkgs-Optionen via `nixos`-MCP | Mensch |
| Legacy-Secrets rotiert? Update-/Logging-Regeln? | [`LEGACY-SECRETS-ROTATION.md`](LEGACY-SECRETS-ROTATION.md) · [`UPDATE-HEALTHCHECK-ROLLBACK.md`](UPDATE-HEALTHCHECK-ROLLBACK.md) · [`LOGGING-INVENTORY.md`](LOGGING-INVENTORY.md) | Mensch |
| **Warum ist Muster X nicht im Code?** (aus fremden Repos geerntet) | [`meta/LEGACY-REPO-HARVEST.md`](meta/LEGACY-REPO-HARVEST.md) — `G1`–`G11` mit Status + Begründung; Fehlmuster in [`meta/antipatterns.md`](meta/antipatterns.md) | Mensch |

**Nicht als Einstieg gedacht:** `docs/audit/`, `docs/anchors/`.

## 🗺 Service Map

Aus [`5-medinix-core/lib/framework.nix`](../5-medinix-core/lib/framework.nix) (SSoT) — live abrufbar via `medinix ids`.

| Dienst | Unit | Num | Port | UID | Primär-GID (UPG) | Profil | caddyClass |
|---|---|---|---|---|---|---|---|
| `caddy` | `–` | 511 | 5110 | 5110 | **5110** | `network` | `none` |
| `pocket-id` | `–` | 512 | 5120 | 5120 | **5120** | `network` | `public` |
| `cloudflare-dns` | `cloudflare-ddns` | 513 | – | 5130 | **5130** | `network` | `none` |
| `blocky` | `–` | 515 | – | 5150 | **5150** | `network` | `none` |
| `crowdsec` | `–` | 516 | – | 5160 | **5160** | `network` | `none` |
| `oauth2-proxy` | `–` | 517 | 5170 | 5170 | **5170** | `network` | `none` |
| `sonarr` | `–` | 532 | 5320 | 5320 | **5320** | `dotnet` | `internal` |
| `radarr` | `–` | 533 | 5330 | 5330 | **5330** | `dotnet` | `internal` |
| `readarr` | `–` | 534 | 5340 | 5340 | **5340** | `dotnet` | `internal` |
| `lidarr` | `–` | 535 | 5350 | 5350 | **5350** | `dotnet` | `internal` |
| `prowlarr` | `–` | 536 | 5360 | 5360 | **5360** | `dotnet` | `internal` |
| `sabnzbd` | `–` | 539 | 5390 | 5390 | **5390** | `python` | `internal` |
| `jellyfin` | `–` | 551 | 5510 | 5510 | **5510** | `dotnet-gpu` | `stream` |
| `audiobookshelf` | `–` | 552 | 5520 | 5520 | **5520** | `nodejs` | `stream` |
| `navidrome` | `–` | 553 | 5530 | 5530 | **5530** | `nodejs` | `stream` |
| `seerr` | `–` | 564 | 5640 | 5640 | **5640** | `nodejs` | `public` |
| `readmeabook` | `–` | 565 | 5650 | 5650 | **5650** | `nodejs` | `public` |
| `droppedneedle` | `–` | 566 | 5660 | 5660 | **5660** | `network` | `public` |
| `ntfy` | `–` | 581 | 5810 | 5810 | **5810** | `network` | `internal` |
| `gatus` | `–` | 582 | 5820 | 5820 | **5820** | `base` | `internal` |

> **UPG (ADR-0000 §4):** `Port = UID = Primär-GID = Nummer × 10`. Die geteilte Gruppe
> `media` (GID 5000) ist **ausschließlich** supplementary (`extraGroups`) — nie Primärgruppe.
> Dienste ohne eigenen Listener (z. B. `cloudflare-dns`) haben keinen Port.

## 📚 Kategorien

Alle detaillierten Dokumente sind thematisch sortiert:

- **[Architecture Decision Records (`adr/`)](adr/)**: Historische und verbindliche Design-Entscheidungen.
- **[Architecture (`arch/`)](arch/)**: Tiefe Architekturdokumentation des Systems.
- **[Modulseiten](MODULE-PAGES.md)**: wann eine „Warum"-Seite lohnt, mit Vorlage.
- **[Patterns]**: Der frühere Fremdwissen-Ort `Nix OS resteküche/patterns/` existiert nicht mehr (geprüft 2026-12-10). Fremdmuster stehen jetzt in [`meta/LEGACY-REPO-HARVEST.md`](meta/LEGACY-REPO-HARVEST.md); repo-spezifische Muster in `adr/` und `arch/`.
- **Alte Concepts/Guides**: Vollständig und verlustfrei archiviert in `Obsidian/Nix Drama/audit-archive/`.

## 📋 Vollständiger Index

### Module (Semantik je Dienst)

- [Modulseiten — Vorlage und Regel](MODULE-PAGES.md)

### Architecture Decision Records

- [NIXMETA V3.0 Header Standard](adr/ADR-00-nixmeta-v3-header.md)
- [Decimal Framework — the Constitution of the Numbering Scheme](adr/ADR-0000-dezimalrahmen-verfassung.md)
- [Source repository registry](adr/ADR-0001-source-repository-registry.md)
- [NixOS-Grundfunktionen (bindend)](adr/ADR-0002-nixos-grundfunktionen.md)
- [Architektur-Manifest (bindend): die fuenf Prinzipien](adr/ADR-0003-architektur-manifest.md)
- [ADR-0010 — Demarkationslinie: Boot-Seeds (Dateisystem) vs. Fachlogik (REST-API)](adr/ADR-0010-api-vs-filesystem.md)
- [ADR-0011 — UID-basiertes nftables-Routing vs. Network Namespaces (netns)](adr/ADR-0011-uid-routing-vs-netns.md)
- [Community-Flakes Benchmark & Architektur-Abgrenzung](adr/ADR-019-community-flakes-benchmark.md)
- [Gerichtete Abhängigkeiten: Quelle → Ableitung (Guardrails lesen nie das Abgeleitete)](adr/ADR-040-gerichtete-abhaengigkeiten.md)
- [ADR-51 — Ingress: Reverse Proxy, TLS, DNS, OIDC und Landingpage](adr/ADR-51-access.md)
- [ADR-52 — Security: Host-Baseline, Secrets und VPN-Killswitch](adr/ADR-52-security.md)
- [ADR-53 — Acquisition: *arr-Stack und Provisioning](adr/ADR-53-ingestion.md)
- [ADR-54 — Processing — reserviert, derzeit leer](adr/ADR-54-processing.md)
- [ADR-55 — Core: Jellyfin, Audiobookshelf, Navidrome](adr/ADR-55-core.md)
- [ADR-56 — Dekade 56: Player (historisch Exposition: Seerr, ReadMeABook, DroppedNeedle)](adr/ADR-56-exposition.md)
- [ADR-57 — Maintenance: Storage, SQLite, Backup, Aufräumen](adr/ADR-57-maintenance.md)
- [ADR-58 — Observability: ntfy, Gatus, Watchdogs](adr/ADR-58-observability.md)
- [ADR-59 — Guardrails: Eval-Zeit-Assertions](adr/ADR-59-guardrails.md)
- [ADR-50 — Core: Assertion-Qualität und systemd-Hardening-Baseline](adr/ADR-50-foundation.md)
- [Architecture decisions](adr/README.md)

### Architecture Blueprints

- [Decimal Framework — Framework Appendix (arc42, ISO 25010, STRIDE, Quality Gates)](arch/ARCH-0000-framework-appendix.md)
- [ARCH 50 — Architecture Blueprint](arch/ARCH-50-architecture-blueprint.md)
- [ARCH 51 — Closure Matrix (OPEN + Edge Security)](arch/ARCH-51-closure-matrix.md)
- [ARCH 51 — DNS & Ingress Strategy (Grey Cloud)](arch/ARCH-51-dns-and-ingress-strategy.md)
- [ARCH 51 — Ingress Architecture Model](arch/ARCH-51-access-architecture-model.md)
- [ARCH 51 — Historical Failure → Contract Registry](arch/ARCH-51-invariant-registry.md)
- [ARCH 57 — Impermanence & Tiered Storage](arch/ARCH-57-impermanence-storage.md)

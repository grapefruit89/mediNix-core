---
sections: [agent-routing-start-here, service-map, kategorien, vollstaendiger-index]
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
| Wie lege ich einen Dienst / Ingress / Credential an? | [`NAVIGATION.md`](NAVIGATION.md) — Aufgabe → Lese-Reihenfolge | Mensch |
| Was ist als Nächstes zu tun? | [`archive/todo/tasks.json`](archive/todo/tasks.json) — via `medinix` / SSoT | Mensch |
| Welcher Dienst hat welchen Port/UID? | `Service Map` weiter unten (aus `5-medinix-core/50-core/500-framework.nix`) | Mensch |
| Was war der Befund vom `<Datum>`? | [Obsidian-Archiv](file:///home/moritz/Obsidian/Nix%20Drama/audit-archive/) — Historischer Lernweg | Archiv |

### Regeln

| Frage | Ort | Gepflegt von |
|---|---|---|
| Darf ich das überhaupt? Was ist verboten? | [`../AGENTS.md`](../AGENTS.md), [`CONVENTIONS.md`](CONVENTIONS.md) | Mensch |
| Warum ist etwas so entschieden? | [`adr/`](adr/) — `ADR-<id>-<slug>.md` | Mensch, unveränderlich |

### Referenz (nachschlagen, generiert oder extern)

| Frage | Ort | Gepflegt von |
|---|---|---|
| Wie greifen die Schichten 50–59 ineinander? | [`arch/`](arch/) — `ARCH-51-*.md`, `ARCH-0000-framework-appendix.md` | Mensch |
| Wie sehen vollständige Host-Konfigurationen aus? | [`examples/`](examples/) — simple, vpn-confinement, mergerfs-tiering | Code (Flake-Checks) |
| Wo finde ich den NixOS-Denkrahmen & Vokabular? | [`NIXOS-ANCHORS.md`](NIXOS-ANCHORS.md) | Mensch |
| Warum ist Dienst X so gebaut und nicht anders? | [`modules/`](modules/) — eine Seite je Dienst | Mensch |
| Wie baue ich ein Modul / eine Unit? | `../50-core/service-factory.nix` | Code |
| Wie debugge ich einen Dienst? | [`RUNBOOK.md`](RUNBOOK.md) §5 + `medinix triage <symptom>` | generiert aus `runbook.json` |
| Wie mache ich X mit Nix? (Fremdwissen) | [`NIXOS-ANCHORS.md`](NIXOS-ANCHORS.md) (Denkrahmen + Vokabular) · nixpkgs-Optionen via `nixos`-MCP | Mensch |
| **Warum ist Muster X nicht im Code?** (aus fremden Repos geerntet) | [`meta/LEGACY-REPO-HARVEST.md`](meta/LEGACY-REPO-HARVEST.md) — `G1`–`G11` mit Status + Begründung; Fehlmuster in [`meta/antipatterns.md`](meta/antipatterns.md) | Mensch |

**Nicht als Einstieg gedacht:** `docs/audit/`, `docs/anchors/`.

## 🗺 Service Map

Aus [`5-medinix-core/50-core/500-framework.nix`](../5-medinix-core/50-core/500-framework.nix) (SSoT) — live abrufbar via `medinix ids`.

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
| `sabnzbd` | `–` | 541 | 5410 | 5410 | **5410** | `python` | `internal` |
| `jellyfin` | `–` | 551 | 5510 | 5510 | **5510** | `dotnet-gpu` | `stream` |
| `audiobookshelf` | `–` | 552 | 5520 | 5520 | **5520** | `nodejs` | `stream` |
| `navidrome` | `–` | 553 | 5530 | 5530 | **5530** | `nodejs` | `stream` |
| `seerr` | `–` | 554 | 5540 | 5540 | **5540** | `nodejs` | `public` |
| `readmeabook` | `–` | 555 | 5550 | 5550 | **5550** | `nodejs` | `public` |
| `droppedneedle` | `–` | 556 | 5560 | 5560 | **5560** | `network` | `public` |
| `ntfy` | `–` | 581 | 5810 | 5810 | **5810** | `network` | `internal` |
| `gatus` | `–` | 582 | 5820 | 5820 | **5820** | `base` | `internal` |

> **UPG (ADR-0000 §4):** `Port = UID = Primär-GID = Nummer × 10`. Die geteilte Gruppe
> `media` (GID 5000) ist **ausschließlich** supplementary (`extraGroups`) — nie Primärgruppe.
> Dienste ohne eigenen Listener (z. B. `cloudflare-dns`) haben keinen Port.

## 📚 Kategorien

Alle detaillierten Dokumente sind thematisch sortiert:

- **[Architecture Decision Records (`adr/`)](adr/)**: Historische und verbindliche Design-Entscheidungen.
- **[Architecture (`arch/`)](arch/)**: Tiefe Architekturdokumentation des Systems.
- **[Module (`modules/`)](modules/)**: Semantik und Verträge einzelner Dienste.
- **[Patterns]**: Der frühere Fremdwissen-Ort `Nix OS resteküche/patterns/` existiert nicht mehr (geprüft 2026-12-10). Fremdmuster stehen jetzt in [`meta/LEGACY-REPO-HARVEST.md`](meta/LEGACY-REPO-HARVEST.md); repo-spezifische Muster in `adr/` und `arch/`.
- **Alte Concepts/Guides**: Vollständig und verlustfrei archiviert in `Obsidian/Nix Drama/audit-archive/`.

## 📋 Vollständiger Index

### Module (Semantik je Dienst)

- [582-gatus — Health-Dashboard (Manifest-Konsument)](modules/582-gatus.md)
- [Module — Semantik je Dienst](modules/README.md)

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
- [Assertion Quality Standard (fail-closed, readable what/why/fix)](adr/ADR-5043-assertion-quality.md)
- [systemd service hardening baseline](adr/ADR-5050-systemd-hardening-baseline.md)
- [Caddy chameleon ingress](adr/ADR-511-caddy.md)
- [Pocket ID OIDC process](adr/ADR-512-pocket-id.md)
- [DNS & TLS-Zertifikate: Direct A-Records, Lego DNS-01 & Token-Isolation](adr/ADR-513-dns-acme.md)
- [Blocky als Split-DNS im Ingress (ersetzt mDNS/Avahi)](adr/ADR-515-blocky-split-dns.md)
- [CrowdSec als einziger Edge-Bouncer (Engine + Firewall-Bouncer)](adr/ADR-516-crowdsec.md)
- [Auth-Flow: OIDC wo möglich, Forward-Auth als Lücke, Jellyfin/Seerr ausgenommen](adr/ADR-517-oauth2-proxy-forward-auth.md)
- [Landingpage Honeypot](adr/ADR-518-landingpage-honeypot.md)
- [Host-Security-Baseline: PrivEsc-Audit, native nftables Firewall & kanonische SSH-Port-Policy](adr/ADR-520-host-security-baseline.md)
- [Secret Management (systemd-creds)](adr/ADR-521-secret-management.md)
- [VPN Kill-Switch Architecture (Policy Routing)](adr/ADR-526-vpn-killswitch.md)
- [Acquisition-Stack: Service-Isolation, deklaratives Recyclarr & Event-Provisioning](adr/ADR-532-arr-stack.md)
- [Cold-Archive-Tiering: On-Demand-Mover statt Cron](adr/ADR-543-cold-archive-tiering.md)
- [Jellyfin media playback](adr/ADR-551-jellyfin-media-playback.md)
- [Audiobookshelf port framework](adr/ADR-552-audiobookshelf.md)
- [Navidrome music streaming](adr/ADR-553-navidrome.md)
- [Seerr request management](adr/ADR-554-seerr.md)
- [ReadMeABook audiobook requests](adr/ADR-555-readmeabook.md)
- [DroppedNeedle music requests](adr/ADR-556-droppedneedle.md)
- [Storage-Tiering: 3-Tier-Modell, XFS-JBOD & MergerFS-Vertrag](adr/ADR-570-storage-tiering-mergerfs.md)
- [SQLite als Standard-Datenbank-Architektur, NVMe-WAL-Tuning & MCP-Schnittstelle](adr/ADR-571-sqlite.md)
- [Backup — Datenklassifizierung (allgemein) und angewandte Strategie (mediNix)](adr/ADR-576-backup-classification.md)
- [Drift Detection & Orphan Cleanup](adr/ADR-578-orphan-cleanup.md)
- [Observability-Stack: Gatus Health-Dashboard, Prometheus-Exporter, Runtime-Guard & Standby-SMART](adr/ADR-580-observability-stack.md)
- [Architecture decisions](adr/README.md)

### Architecture Blueprints

- [Decimal Framework — Framework Appendix (arc42, ISO 25010, STRIDE, Quality Gates)](arch/ARCH-0000-framework-appendix.md)
- [ARCH 50 — Architecture Blueprint](arch/ARCH-50-architecture-blueprint.md)
- [ARCH 51 — Closure Matrix (OPEN + Edge Security)](arch/ARCH-51-closure-matrix.md)
- [ARCH 51 — DNS & Ingress Strategy (Grey Cloud)](arch/ARCH-51-dns-and-ingress-strategy.md)
- [ARCH 51 — Ingress Architecture Model](arch/ARCH-51-ingress-architecture-model.md)
- [ARCH 51 — Historical Failure → Contract Registry](arch/ARCH-51-invariant-registry.md)
- [ARCH 57 — Impermanence & Tiered Storage](arch/ARCH-57-impermanence-storage.md)
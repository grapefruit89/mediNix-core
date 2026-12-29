# _MAP.md — Navigationskarte (5-medinix-core)

Navigationskarte der mediNix-Domänenbibliothek — Einstieg in Dekaden, Pakete, Querverbindungen und Regeln; generierte Ableitung der Modulköpfe.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

**Bestand:** 61 Module · 12 Libs · 11 Daten · 30 Docs · 8 Beispiele · 10 Pakete

Links: [_QUELLEN.md](_QUELLEN.md) · [_MANIFEST.tsv](../_MANIFEST.tsv)

## Inhalt

- [Dekaden](#dekaden) (10)
- [Wurzel & Beispiele](#wurzel--beispiele) (8 Beispiele)
- [Pakete & Beziehungen](#pakete--beziehungen) (10 Pakete)
- [Agentenführung](#agentenführung)
- [Regeln & Invarianten](#regeln--invarianten)
- [Datenqualität](#datenqualität)

Dekadenkarten: [50-foundation](50-foundation/_MAP.md) · [51-access](51-access/_MAP.md) · [52-security](52-security/_MAP.md) · [53-ingestion](53-ingestion/_MAP.md) · [54-processing](54-processing/_MAP.md) · [55-core](55-core/_MAP.md) · [56-player](56-player/_MAP.md) · [57-maintenance](57-maintenance/_MAP.md) · [58-observability](58-observability/_MAP.md) · [59-guardrails](59-guardrails/_MAP.md)

## Dekaden

| Dekade | Mod | Lib | Docs | Nutzt (→) | Genutzt von (←) | Kurzrolle |
|---|---:|---:|---:|---|---|---|
| [50-foundation](50-foundation/_MAP.md) | 10 | 0 | 5 | — | [51-access](51-access/_MAP.md) · [52-security](52-security/_MAP.md) · [53-ingestion](53-ingestion/_MAP.md) · [55-core](55-core/_MAP.md) · [57-maintenance](57-maintenance/_MAP.md) · [58-observability](58-observability/_MAP.md) | Fundament-Domäne — Host-Baseline und der **Dezimalrahmen** (ADR-0000) als gemeinsame Basis aller Dienste. |
| [51-access](51-access/_MAP.md) | 9 | 0 | 4 | [50-foundation](50-foundation/_MAP.md) | — | Ingress und Edge — Reverse Proxy, OIDC-Identität, DNS, Zertifikate und Schutz der Außengrenze. |
| [52-security](52-security/_MAP.md) | 7 | 0 | 3 | [50-foundation](50-foundation/_MAP.md) | — | Fundamentale Host-Sicherheit — sealed systemd-Credentials, Break-glass-Zugang, WireGuard/VPN-Confinement und additive Host-Härtung. |
| [53-ingestion](53-ingestion/_MAP.md) | 5 | 0 | 3 | [50-foundation](50-foundation/_MAP.md) | — | Beschaffung — Indexer-Anbindung und die *arr-Suite für Suche, Überwachung und Download-Aufträge. |
| [54-processing](54-processing/_MAP.md) | 0 | 0 | 2 | — | — | Processing — reserviert, derzeit leer (SABnzbd in 53-ingestion, Mover in 57-maintenance). |
| [55-core](55-core/_MAP.md) | 6 | 0 | 3 | [50-foundation](50-foundation/_MAP.md) | — | Der Kern des Systems — Wiedergabe und Anfrage, paarweise. |
| [56-player](56-player/_MAP.md) | 2 | 0 | 2 | — | — | Player-Domäne — LAN-only TV-Kiosk und Player-Apps (Fladder, Moonfin, Moonlight, YouTube). |
| [57-maintenance](57-maintenance/_MAP.md) | 8 | 0 | 4 | [50-foundation](50-foundation/_MAP.md) | — | Wartung — Provisionierung, Backup, Drift- und Müll-Erkennung, Updates und Speicher-Tiering. |
| [58-observability](58-observability/_MAP.md) | 10 | 0 | 2 | [50-foundation](50-foundation/_MAP.md) | — | Beobachtbarkeit und Selbstheilung — Benachrichtigungen, Health-Übersicht, Exporters und Wachhunde. |
| [59-guardrails](59-guardrails/_MAP.md) | 4 | 0 | 2 | — | — | Domänenübergreifende Invarianten — die Assertions, die kein einzelnes Modul allein verantworten kann. |

## Wurzel & Beispiele

- [default.nix](default.nix) (1659 Z)
- [lib/arr-factory.nix](lib/arr-factory.nix) (359 Z)
- [lib/caddy-render.nix](lib/caddy-render.nix) (504 Z)
- [lib/creds.nix](lib/creds.nix) (67 Z)
- [lib/framework.nix](lib/framework.nix) (350 Z)
- [lib/gpu.nix](lib/gpu.nix) (273 Z)
- [lib/ingress-access.nix](lib/ingress-access.nix) (307 Z)
- [lib/programm-register.nix](lib/programm-register.nix) (23 Z)
- [lib/router-adapter-speedport.nix](lib/router-adapter-speedport.nix) (213 Z)
- [lib/service-contract.nix](lib/service-contract.nix) (709 Z)
- [lib/service-factory.nix](lib/service-factory.nix) (285 Z)
- [lib/version-ratchet.nix](lib/version-ratchet.nix) (45 Z)
- [tools/repl.nix](tools/repl.nix) (29 Z)
- [blank-local.nix.example](host-examples/blank-local.nix.example) (148 Z)
- [host-template.nix](host-examples/host-template.nix) (87 Z)
- [mergerfs-tiering.nix](host-examples/mergerfs-tiering.nix) (105 Z)
- [observer.nix](host-examples/observer.nix) (44 Z)
- [player.nix](host-examples/player.nix) (51 Z)
- [server.nix](host-examples/server.nix) (59 Z)
- [simple.nix](host-examples/simple.nix) (80 Z)
- [vpn-confinement.nix](host-examples/vpn-confinement.nix) (128 Z)

## Pakete & Beziehungen

Referenzen gescannt über `5-medinix-core/` und `flake.nix`.

| Paket | Referenziert von |
|---|---|
| [packages/arr-provision](../packages/arr-provision/default.nix) | [538-provisioning.nix](53-ingestion/538-provisioning.nix), [flake.nix](../flake.nix) |
| [packages/droppedneedle](../packages/droppedneedle/default.nix) | [519-ingress-guardrails.nix](51-access/519-ingress-guardrails.nix), [556-droppedneedle.nix](55-core/556-droppedneedle.nix), [589-overlook.nix](58-observability/589-overlook.nix), [flake.nix](../flake.nix) |
| [packages/geoip-allow](../packages/geoip-allow/default.nix) | [528-geoip.nix](52-security/528-geoip.nix) |
| [packages/hostctl](../packages/hostctl/default.nix) | [flake.nix](../flake.nix) |
| [packages/jellyfin-delete-sync](../packages/jellyfin-delete-sync/default.nix) | [579-jellyfin-delete-sync.nix](57-maintenance/579-jellyfin-delete-sync.nix), [flake.nix](../flake.nix) |
| [packages/learn-remote](../packages/learn-remote/default.nix) | — |
| [packages/medinix-cli](../packages/medinix-cli/default.nix) | [default.nix](default.nix), [flake.nix](../flake.nix) |
| [packages/medinix-ops](../packages/medinix-ops/default.nix) | [574-doctor.nix](57-maintenance/574-doctor.nix), [flake.nix](../flake.nix) |
| [packages/overlook](../packages/overlook/default.nix) | [521-creds.nix](52-security/521-creds.nix), [582-gatus.nix](58-observability/582-gatus.nix), [589-overlook.nix](58-observability/589-overlook.nix), [flake.nix](../flake.nix) |
| [packages/readmeabook](../packages/readmeabook/default.nix) | [519-ingress-guardrails.nix](51-access/519-ingress-guardrails.nix), [538-provisioning.nix](53-ingestion/538-provisioning.nix), [555-readmeabook.nix](55-core/555-readmeabook.nix), [589-overlook.nix](58-observability/589-overlook.nix), [flake.nix](../flake.nix) |

## Agentenführung

| Fragestellung | Zuerst öffnen |
|---|---|
| Neues Modul, Dezimalrahmen, Host-Baseline | [50-foundation/_MAP.md](50-foundation/_MAP.md) · [docs/gesetz/00-gesetz.md](../docs/gesetz/00-gesetz.md) |
| Ingress, Reverse Proxy, DNS, Zertifikate | [51-access/_MAP.md](51-access/_MAP.md) · [52-security/_MAP.md](52-security/_MAP.md) |
| Medienbeschaffung, Download, Wiedergabe | [53-ingestion/_MAP.md](53-ingestion/_MAP.md) · [54-processing/_MAP.md](54-processing/_MAP.md) · [55-core/_MAP.md](55-core/_MAP.md) |
| Wartung, Monitoring, Querschnitts-Guardrails | [57-maintenance/_MAP.md](57-maintenance/_MAP.md) · [58-observability/_MAP.md](58-observability/_MAP.md) · [59-guardrails/_MAP.md](59-guardrails/_MAP.md) |
| Regeln, Verbote, Profil | [AGENTS.md](../AGENTS.md) · [docs/gesetz/05-profil.md](../docs/gesetz/05-profil.md) |

## Regeln & Invarianten

- [AGENTS.md](../AGENTS.md)
- [docs/gesetz/00-gesetz.md](../docs/gesetz/00-gesetz.md)
- [docs/gesetz/05-profil.md](../docs/gesetz/05-profil.md)
- [50-foundation/BANNED_TECHNOLOGIES.md](50-foundation/BANNED_TECHNOLOGIES.md)
- [50-foundation/banned-ratchet.json](50-foundation/banned-ratchet.json)

## Datenqualität

- Generator: [tools/gesetz/karte.py](../tools/gesetz/karte.py)
- Prüfung: `python3 tools/gesetz/karte.py --check` (Parität, Provider-Eindeutigkeit, unaufgelöste `requires`, bidirektionale Symmetrie)
- Zählregeln: Module = nummerierte `.nix`, Libs = unnummerierte `.nix`, Docs = `.md` ohne `_MAP.md`, Daten = Dateien in Unterordnern; Kanten aus `# requires` (via `id`/`provides`/Stamm) und Nix-`import`s.
- Graph-Integrität: 120 bidirektionale Kanten · 0 mehrdeutige Provider · 0 unaufgelöste `requires`
- Unreferenzierte Pakete: [packages/learn-remote](../packages/learn-remote/default.nix)

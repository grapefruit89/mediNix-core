# _MAP.md — Navigationskarte (5-medinix-core)

Navigationskarte der mediNix-Domänenbibliothek — Einstieg in Dekaden, Pakete, Querverbindungen und Regeln; generierte Ableitung der Modulköpfe.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

**Bestand:** 58 Module · 9 Libs · 11 Daten · 29 Docs · 7 Beispiele · 8 Pakete

Links: [_QUELLEN.md](_QUELLEN.md) · [_MANIFEST.tsv](../_MANIFEST.tsv)

## Inhalt

- [Dekaden](#dekaden) (9)
- [Wurzel & Beispiele](#wurzel--beispiele) (7 Beispiele)
- [Pakete & Beziehungen](#pakete--beziehungen) (8 Pakete)
- [Agentenführung](#agentenführung)
- [Regeln & Invarianten](#regeln--invarianten)
- [Datenqualität](#datenqualität)

Dekadenkarten: [50-foundation](50-foundation/_MAP.md) · [51-ingress](51-ingress/_MAP.md) · [52-security](52-security/_MAP.md) · [53-acquisition](53-acquisition/_MAP.md) · [54-processing](54-processing/_MAP.md) · [55-core](55-core/_MAP.md) · [57-maintenance](57-maintenance/_MAP.md) · [58-observability](58-observability/_MAP.md) · [59-guardrails](59-guardrails/_MAP.md)

## Dekaden

| Dekade | Mod | Lib | Docs | Nutzt (→) | Genutzt von (←) | Kurzrolle |
|---|---:|---:|---:|---|---|---|
| [50-foundation](50-foundation/_MAP.md) | 10 | 0 | 3 | — | [52-security](52-security/_MAP.md) · [53-acquisition](53-acquisition/_MAP.md) · [54-processing](54-processing/_MAP.md) · [55-core](55-core/_MAP.md) · [57-maintenance](57-maintenance/_MAP.md) · [58-observability](58-observability/_MAP.md) | Fundament-Domäne — Host-Baseline und der **Dezimalrahmen** (ADR-0000) als gemeinsame Basis aller Dienste. |
| [51-ingress](51-ingress/_MAP.md) | 9 | 0 | 4 | — | — | Ingress und Edge — Reverse Proxy, OIDC-Identität, DNS, Zertifikate und Schutz der Außengrenze. |
| [52-security](52-security/_MAP.md) | 7 | 0 | 3 | [50-foundation](50-foundation/_MAP.md) | — | Fundamentale Host-Sicherheit — sealed systemd-Credentials, Break-glass-Zugang, WireGuard/VPN-Confinement und additive Host-Härtung. |
| [53-acquisition](53-acquisition/_MAP.md) | 5 | 0 | 3 | [50-foundation](50-foundation/_MAP.md) | — | Beschaffung — Indexer-Anbindung und die *arr-Suite für Suche, Überwachung und Download-Aufträge. |
| [54-processing](54-processing/_MAP.md) | 1 | 0 | 3 | [50-foundation](50-foundation/_MAP.md) | — | Processing — Usenet-Download und das Verschieben von Medien zwischen Speicher-Tiers. |
| [55-core](55-core/_MAP.md) | 8 | 0 | 3 | [50-foundation](50-foundation/_MAP.md) | — | Der Kern des Systems — Wiedergabe und Anfrage, paarweise. |
| [57-maintenance](57-maintenance/_MAP.md) | 6 | 0 | 4 | [50-foundation](50-foundation/_MAP.md) | — | Wartung — Provisionierung, Backup, Drift- und Müll-Erkennung, Updates und Speicher-Tiering. |
| [58-observability](58-observability/_MAP.md) | 10 | 0 | 2 | [50-foundation](50-foundation/_MAP.md) | — | Beobachtbarkeit und Selbstheilung — Benachrichtigungen, Health-Übersicht, Exporters und Wachhunde. |
| [59-guardrails](59-guardrails/_MAP.md) | 2 | 0 | 2 | — | — | Domänenübergreifende Invarianten — die Assertions, die kein einzelnes Modul allein verantworten kann. |

## Wurzel & Beispiele

- [default.nix](default.nix) (1531 Z)
- [lib/arr-factory.nix](lib/arr-factory.nix) (326 Z)
- [lib/creds.nix](lib/creds.nix) (64 Z)
- [lib/framework.nix](lib/framework.nix) (371 Z)
- [lib/gpu.nix](lib/gpu.nix) (266 Z)
- [lib/ingress-access.nix](lib/ingress-access.nix) (92 Z)
- [lib/router-adapter-speedport.nix](lib/router-adapter-speedport.nix) (213 Z)
- [lib/service-contract.nix](lib/service-contract.nix) (499 Z)
- [lib/service-factory.nix](lib/service-factory.nix) (240 Z)
- [tools/repl.nix](tools/repl.nix) (29 Z)
- [blank-local.nix.example](host-examples/blank-local.nix.example) (147 Z)
- [host-template.nix](host-examples/host-template.nix) (85 Z)
- [mergerfs-tiering.nix](host-examples/mergerfs-tiering.nix) (104 Z)
- [player.nix](host-examples/player.nix) (48 Z)
- [server.nix](host-examples/server.nix) (57 Z)
- [simple.nix](host-examples/simple.nix) (78 Z)
- [vpn-confinement.nix](host-examples/vpn-confinement.nix) (127 Z)

## Pakete & Beziehungen

Referenzen gescannt über `5-medinix-core/` und `flake.nix`.

| Paket | Referenziert von |
|---|---|
| [packages/arr-provision](../packages/arr-provision/default.nix) | [538-provisioning.nix](53-acquisition/538-provisioning.nix), [flake.nix](../flake.nix) |
| [packages/droppedneedle](../packages/droppedneedle/default.nix) | [556-droppedneedle.nix](55-core/556-droppedneedle.nix), [589-overlook.nix](58-observability/589-overlook.nix), [flake.nix](../flake.nix) |
| [packages/geoip-allow](../packages/geoip-allow/default.nix) | [528-geoip.nix](52-security/528-geoip.nix) |
| [packages/hostctl](../packages/hostctl/default.nix) | [flake.nix](../flake.nix) |
| [packages/learn-remote](../packages/learn-remote/default.nix) | — |
| [packages/medinix-cli](../packages/medinix-cli/default.nix) | [default.nix](default.nix), [flake.nix](../flake.nix) |
| [packages/overlook](../packages/overlook/default.nix) | [511-caddy.nix](51-ingress/511-caddy.nix), [589-overlook.nix](58-observability/589-overlook.nix), [flake.nix](../flake.nix) |
| [packages/readmeabook](../packages/readmeabook/default.nix) | [538-provisioning.nix](53-acquisition/538-provisioning.nix), [555-readmeabook.nix](55-core/555-readmeabook.nix), [589-overlook.nix](58-observability/589-overlook.nix), [flake.nix](../flake.nix) |

## Agentenführung

| Fragestellung | Zuerst öffnen |
|---|---|
| Neues Modul, Dezimalrahmen, Host-Baseline | [50-foundation/_MAP.md](50-foundation/_MAP.md) · [docs/gesetz/00-gesetz.md](../docs/gesetz/00-gesetz.md) |
| Ingress, Reverse Proxy, DNS, Zertifikate | [51-ingress/_MAP.md](51-ingress/_MAP.md) · [52-security/_MAP.md](52-security/_MAP.md) |
| Medienbeschaffung, Download, Wiedergabe | [53-acquisition/_MAP.md](53-acquisition/_MAP.md) · [54-processing/_MAP.md](54-processing/_MAP.md) · [55-core/_MAP.md](55-core/_MAP.md) |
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
- Graph-Integrität: 86 bidirektionale Kanten · 0 mehrdeutige Provider · 0 unaufgelöste `requires`
- Unreferenzierte Pakete: [packages/learn-remote](../packages/learn-remote/default.nix)

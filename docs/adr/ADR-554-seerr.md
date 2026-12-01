---
id: "ADR-554"
title: "ADR 5540 seerr request management"
domain: 55
status: active
complexity: 2
last_reviewed: 2026-08-12
tags:
  - seerr
  - requests
links:
  adr: ""
  repo-harvest: ""
---
# ADR-554: Seerr — Request Management (55-core, Dienst 554)

## Status: active
## Date: 2026-08-11
## Source: Claude gold_final.json (530-acquisition/seerr, 3 chunks) + Grok raw + ADR-0000
## Related: ADR-5320 (Sonarr), ADR-5510 (Jellyfin)

## Decimalrahmen (ADR-0000 §4)
- Dienstnummer: **554** (55-core, _1 Exposition / Request-Management Domain)
- Port: **5540** | UID: **5540** | GID: **5000**

## Context
Seerr handles user requests for media, integrates with Sonarr/Radarr and
notifies Jellyfin. Domain `55-core` is the canonical slot for requests and API gateways.
Seit dem Umbau 2026-12-01 liegt Seerr als `554` im Kern (`55-core`, Paar zu Jellyfin 551);
der Ordner `56-exposition` bleibt als leere Reserve bestehen und traegt keinen Dienst mehr.
Die Optionspfade (`medinix.seerr.*`) bleiben unveraendert — sie sind Vertrag mit der Host-Config.

## Decision
- Seerr native NixOS service, UID 5540, GID 5000
- OIDC via Caddy forward_auth (ADR-5110/5120)
- API keys to Sonarr/Radarr via systemd-credentials (ADR-5000)
- Hardening baseline (ADR-5050)

## Consequences
- ✅ Isolated UID 5540, GID 5000 (shared media)
- ✅ Request flow: Seerr → Sonarr/Radarr → Jellyfin
- ✅ No plaintext API keys

## Gold-Standard (from chat)
> "Seerr = request portal, talks to *arr + Jellyfin via API"
> → Integrates the media pipeline (ADR-5320/5510).

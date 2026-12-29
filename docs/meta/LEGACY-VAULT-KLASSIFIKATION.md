---
title: LEGACY-VAULT-KLASSIFIKATION — Deep-Dives und Vault-Funde gegen main
status: active
type: klassifikation
tags: [medinix, legacy, vault, klassifikation, inventar]
summary: "Klassifikation der Deep-Dive-Konzentrate (#7) und der Vault-Sichtungen (#101, #102) gegen origin/main e0f8948: übernommen, teilweise, offen, verworfen, Halde. Keine Löschung, keine Vault-Inhalte kopiert."
---

# LEGACY-VAULT-KLASSIFIKATION — Deep-Dives und Vault-Funde gegen main

> **Zweck:** Die drei Sammel-Issues #7, #101 und #102 sind Wissens-Halden.
> Diese Datei klassifiziert ihren Inhalt gegen `origin/main` (`e0f8948`,
> 2026-12-29), damit aus Halde eine prüfbare Bilanz wird: was ist schon
> übernommen, was teilweise, was offen, was verworfen, was Halde/Host.
> **Keine Löschung:** Quellen bleiben bestehen, bis Luigi Löschen
> ausdrücklich sagt. **Keine Vault-Inhalte:** Der private Vault wurde
> hier nicht gelesen; klassifiziert wird nur, was die Issues selbst
> belegen. Was nur im Vault steht, ist unten als nicht-prüfbar markiert.
>
> Abgrenzung: `docs/meta/LEGACY-REPO-HARVEST.md` (G1–G11, Legacy-Repos)
> und das Secrets-Rotationsregister (paralleler PR) werden hier nicht
> gedoppelt, nur verwiesen.

## Bilanz in Zahlen

| Quelle | Einheiten | übernommen | teilweise | offen | verworfen | Halde/Host |
|---|---|---|---|---|---|---|
| #7 Deep-Dives | 18 Themen | 3 | 12 | 1 | 10 Korrekturen (Abschnitt 3 des Issues) | 2 |
| #101 Vault `server/nixos` | 67 Dateien | 10 Fundgruppen mit Zielort | — | 4 offene Fragen | 19 Gruppen | Service-Wunschliste → bureauNix |
| #102 Vault `nix-learnings` + `Nix Drama` | 217 Dateien | 10 Fundgruppen + 10 Nachlese-Punkte mit Zielort | — | Reste je Ziel-Issue | 14 Antipattern-Gruppen | 3 Domänen |

Einheiten sind nicht addierbar (Themen ≠ Dateien); die Zeilen stehen
getrennt. Lesebilanz der Quellen laut Issues: #101 67/67 Dateien
beurteilt (66 + 1 Nachlese in #102), #102 217/217 gelesen
(54 `nix-learnings` + 163 `Nix Drama`).

Status-Wörter dieser Datei: `übernommen` = auf main belegt vorhanden ·
`teilweise` = Kern vorhanden, benannter Rest offen · `offen` = auf main
nicht belegt · `verworfen` = begründet nicht übernehmen ·
`Halde/Host` = gehört nicht in den Core · `nicht-prüfbar` = nur im
privaten Vault oder auf Hardware entscheidbar.

## #7 — Deep-Dive-Konzentrat (18 Themen, disc-01…19 ohne disc-10)

Geprüft gegen main per Code-Suche (Trefferzahlen Stand `e0f8948`).
Die Entscheidungsfragen aus Abschnitt 4 des Issues bleiben offen,
solange sie unten als Rest stehen; sie werden hier nicht neu entschieden.

| Thema | Status | Beleg auf main / Rest |
|---|---|---|
| #1 Factory-Sandboxing | übernommen | `ProtectProc`/`RestrictFileSystems` in `5-medinix-core/lib/service-factory.nix` und `5-medinix-core/50-foundation/503-policies.nix`. Rest: `AF_NETLINK`-Bedarf und Security-Score je Profil nicht dokumentiert. |
| #2 `RestrictFileSystems`-Allowlist | teilweise | Im `network`-Profil vorhanden (Harvest G9). Rest: Per-Service-Allowlisten und BPF-LSM-Nachweis auf dem Host (nicht-prüfbar ohne Hardware). |
| #3 `media.slice` + ManagedOOM | offen | `media.slice`: 0 Treffer. `ManagedOOMMemoryPressure` nur in `5-medinix-core/50-foundation/500-host-baseline.nix`/`503-policies.nix`. Rest: Slice + SSoT für Speicherzahlen + PSI-Gate. |
| #4 `systemd-creds` + TPM2 | teilweise | `LoadCredentialEncrypted` breit vorhanden (80 Treffer), u. a. `5-medinix-core/lib/creds.nix`. Rest: TPM2-Bindung, PCR-Policy, Recovery-Runbook. Keine PCR-Bindung im ersten Schritt (Lockout-Risiko) bleibt Gesetz. |
| #5 VPN-Confinement fail-closed | teilweise | `RestrictNetworkInterfaces` vorhanden (31 Treffer, u. a. `5-medinix-core/53-ingestion/539-sabnzbd.nix`), UID-Killswitch statt Netns. Rest: deklarative Top-Level-Assertions (Interface-Menge, VPN-DNS ≠ leer) nicht belegt. |
| #6 journald + Rate-Limits | teilweise | journald-first ist Gesetz (`AGENTS.md`). `LogRateLimit` nur in `5-medinix-core/57-maintenance/571-sqlite-wal.nix` und `577-hygiene.nix`, nicht Factory-weit. Rest: Werte für laute Dienste. |
| #7 Watchdog / `Type=notify` | teilweise | `WatchdogSec` in `5-medinix-core/51-access/511-caddy.nix`. Rest: Jellyfin-`sd_notify` verifizieren, Intervall unter Transcode-Last. Falsches `Type=notify` bleibt verboten. |
| #8 Kernel-Tuning | Halde/Host | `zswap`: 0 Treffer im Core, gehört in die Host-Schicht. Korrekturen bleiben: VM-Sysctls über `boot.kernel.sysctl`, nicht `kernelParams`; keine `mitigations=off` ohne ADR. |
| #9 `systemd-sysext` Debug | Halde/Host | `sysext`: 0 Treffer. Niedrige Priorität, Komfort statt Kern; Host-Seite. |
| #11 Flake-Packaging | übernommen | Flake mit Modul-Exports vorhanden (`flake.nix`, `lib.mkHost`/`mkInstallerSystem`). Das alte Flake-Veto betraf Abhängigkeit, nicht Export. Rest: Overlay/Packages-Output und Mindest-Channel offen. |
| #12 DNS-Optionen host/standalone | teilweise | `5-medinix-core/51-access/513-cloudflare-dns.nix`, `515-blocky.nix`, Tier-Modell. Rest: `dns.mode`/`dns.hostnames`-Contract und Tier-Assertion nicht belegt. Keine Blocky-Pflicht. |
| #13 Standalone-DDNS | teilweise | `ddclient` in `513-cloudflare-dns.nix` (1 Treffer). Rest: `ip route get`-Mechanismus, Token-Quelle, WAN-Delegation an Router. |
| #14 Wildcard-TLS DNS-01 | teilweise | `5-medinix-core/51-access/514-acme.nix`. Rest: host/standalone-Modi, Apex-Lücke (`extraDomainNames`), Staging-Toggle. Kein Caddy-ACME. |
| #15 Unix-Socket-`reverse_proxy` | übernommen | UDS-Transport in der Registry, Caddy-`unix/`-Upstream (Issue-Kommentar 2026-12-19). Default bleibt Loopback-TCP, weil *arr kein UDS können. |
| #16 `.local`-mDNS + Passkey-Policy | teilweise | Avahi vorhanden (40 Treffer). Rest: Passkey-/Secure-Context-Policy festhalten — `.local` ohne gültiges HTTPS ist für Passkeys unbrauchbar, kein stiller Bypass für geschützte UIs. |
| #17 Ingress-Robustheit | teilweise | `ingress.mode` in `511-caddy.nix`/`519-ingress-guardrails.nix`/`591-cross-domain.nix`. Rest: Rekursions-Guard und Port-Kollisions-Assertion; `auto` ggf. abschaffen. |
| #18 GPU-Transcode-Abstraktion | teilweise | `5-medinix-core/lib/gpu.nix`, Vendor-Bezüge in `502-host.nix`/`509-installer.nix`. Rest: Vendor-Enum als Contract, NVIDIA ohne Container, `vendor=none` → Software-Transcode. |
| #19 Host-Contract | teilweise | Host-Agnostik ist Gesetz, `forwardAuthUpstream` vorhanden (16 Treffer), Exporter in `5-medinix-core/58-observability/585-exporters.nix`. Rest: `onFailureUnit`-Hook 0 Treffer, Metrics-Export-Form, UID-Basis-Entscheidung. Nur `mkDefault`, nie `mkForce` auf Host-Optionen. |

Summe #7: 3 übernommen + 12 teilweise + 1 offen + 2 Halde/Host = 18 Themen.
Dazu 10 verworfene Korrekturen aus Abschnitt 3 des Issues (u. a.
Assertions in `systemd.services.*`, Sysctls in `kernelParams`,
PCR-Bindung ab Tag eins, imperatives Secrets-Portal, globales
`RestrictFileSystems`, `ManagedOOM` ohne PSI) — verworfen bleibt
verworfen, nicht wieder vorschlagen.

Nicht-prüfbar ohne Hardware (Vorabprüfungen des Issues): BPF-LSM aktiv,
Backing-FS der Media-Mounts, TPM2 vorhanden, PSI aktiv, WAN-DynDNS
Router- oder Modul-Job. Diese fünf Punkte blockieren #2/#3/#4 und
gehören in einen Hardware-Check, nicht in eine Annahme.

## #101 — Vault `server/nixos` (67 Dateien, davon 50 Patterns)

Gesamturteil des Issues bleibt gültig: Vorstufe von mediNix, keine
zweite Schatzkammer. Tragendes ist im Core strenger umgesetzt
(Caddy statt Traefik, systemd-creds statt sops-nix, UID-Killswitch
statt Netns, Dezimalrahmen statt loser UIDs). Keine Datei 1:1
kopieren, kein neuer Flake-Input, kein neuer Dienst aus dieser Quelle.

Übernehmen (10 Fundgruppen, Zielorte Stand 2026-12-24, hier nicht
erneut gegen die Ziel-Issues geprüft): Anti-Fabrikations-Protokoll →
#52; Service-Dossier-Template → #99/#85; Vendoring-/Offline-Frage →
#95/#93 (Voll-Vendoring verworfen); OKF-Maßstäbe → #56/#86/#96;
Gates (u. a. `abort-on-warn`, `nix-unit`, Drift-Check generierter
Dateien) → #43/#14/#79; `nix-serve` als LAN-Cache statt Attic/Hydra →
#93/#94/#95; Ingress-Lücken (CAA, Cert-Expiry-Alarm, LE-Staging) →
#68/#30/#100; Jailed Agents → #48; QuickSync-Messmatrix nativ →
#27; GUIDE-Drift (`check_sources.py` behauptet, auf main nur noch in
Doku/Archiv-Treffern) → #45/#43.

Verworfen (19 Gruppen): sops-nix, Netns/VPN-Confinement,
Traefik/theme.park, Postgres-Default, TRaSH-Defaults,
flake-parts/Dendritic, microvm, impermanence als Zwang, Tailscale,
forwardproxy, xcaddy, Retiolum/tinc, Matrix-Spec/Hook,
nixarr-Netns/UPnP, Hydra/Attic als Schwergewicht, Justfile,
deprecated Templates, Host-/Disk-Details (Host-Schicht),
Service-Wunschliste (bureauNix-Halde #98).

Antipatterns der Quelle (6): rohe Upstream-READMEs als Pattern ohne
eigenen Bezug, leere ADR-Links, identisches `last_reviewed`,
Doppelschema neben Manifest, Live-Daten als Quelle,
Rollback-Versprechen ohne Beweis.

Offene Fragen: 4 von 5 bleiben offen (CAA domainseitig vorhanden —
nicht-prüfbar ohne Domain; `.graph` im gepinnten nixpkgs;
Vendoring-Entscheidung; Patterns als erledigt/verworfen registrieren
und Quelle danach löschen — Löschentscheidung bei Luigi). Erledigt:
`PATTERN-51-matrix-dendrite` wurde in #102 nachgelesen und verworfen
(rohe Upstream-README, kein Matrix-Bedarf); damit 67/67 beurteilt.

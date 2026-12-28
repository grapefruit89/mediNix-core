---
title: Prüf-Inventar (generiert)
status: active
---

# Prüf-Inventar (generiert, #183)

<!-- GENERIERT aus tools/gate/registry.json via tools/checks/gate_inventory.py --write; nicht handeditieren. Source/Sink-Graph: #56. -->

> Quelle: `tools/gate/registry.json` (Schema 1). Generierter Spiegel; Hand-Edit wird vom Drift-Gate rot gemeldet.

## Kennzahlen

| Bereich | Anzahl |
| :--- | ---: |
| Checks gesamt | 157 |
| Gruppen | 10 |
| Profile | 5 |
| Fast-Jobs in `verify.sh` | 44 |
| Full-Jobs in `verify.sh` | 60 |
| CLI-Gate-Checks (`medinix-cli.py gate`) | 17 |
| Flake-Checks (`flake.nix`) | 87 |
| Gesetzes-Fixtures (`ERWARTUNG.tsv`) | 18 |

- Profil `fast`: 48 Checks — Schnelle tägliche Prüfungen und gezielte lokale Tests (verify.sh --fast).
- Profil `eval`: 49 Checks — Fast-Prüfungen plus Auswertung der Stack-Eval-Derivation (verify.sh --eval).
- Profil `full`: 62 Checks — Alle regulären Repository-Gates plus Flake-Evaluation (verify.sh --full; baut die Flake-Checks nicht).
- Profil `flake`: 87 Checks — Alle Flake-Checks aus flake.nix; im Zielbild gebaut via nix flake check, heute in CI (.github/workflows/flake-check.yml).
- Profil `all`: 157 Checks — Vereinigung von fast, eval, full und flake. Zielbild; die Ausführung folgt in Arbeitspaket 2.

## Gruppen

- `security` (55): Sicherheit und Hygiene — Sicherheitsregeln, Secret-Scan, Host-Hygiene, Firewall-/VPN-Fachschutz.
- `architecture` (24): Architektur und Verträge — Registry, Manifest, Dendritik, Korridor, Anker und Vertragsprüfungen.
- `law` (5): Gesetz, Profil und Nachweise — Dezimalrahmen, Profil und Übergangsprüfungen des alten Gesetzesprüfers.
- `ratchet` (4): Verbote und Bestandsschutz — Verbotsratsche, Struktur-Ratsche, systemd-Sicherheitsbaseline und Löschwächter.
- `docs` (14): Dokumentation und Karten — Doku-Sync, Links, generierte Karten und Manifeste.
- `governance` (12): Aufgaben, ADRs und Projektregeln — Skills, Tasks, ADRs, Quellen, Nixmap, Cockpit und Scratchboard.
- `quality` (17): Formatierung, Linter und Quelltext-Hygiene — Formatierung, statische Linter, Shellcheck, Ruff und Quelltext-Hygiene.
- `systemd` (5): Units und Härtung — Statische systemd-Hygiene, direkte systemd-Prüfung und Sicherheitsbaseline.
- `tests` (79): Werkzeug-, Vertrags- und Regressionstests — Netzvertrag, Negativtests und Beispiel-/Smoke-Prüfungen.
- `nix` (89): Nix-Auswertung und Builds — Flake-Checks, Evaluation und Build-Nachweise.

## Checks

| ID | Profile | Gruppen | Titel |
|---|---|---|---|
| `ratchet.loss-guard` | fast, eval, full | ratchet, quality | Löschwächter (loss_guard) |
| `ratchet.banned-tests` | fast, eval, full | ratchet, security, tests | Verbotsratsche: Policy- und Testfälle |
| `ratchet.structure` | full | ratchet, architecture | Struktur-Ratsche (Bestand) |
| `ratchet.systemd-security` | full | ratchet, systemd, security | systemd-Sicherheitsbaseline |
| `systemd.hygiene` | fast, eval, full | systemd, security | Statische systemd-Hygiene |
| `systemd.verify` | full | systemd, security | Effektive Units verifizieren |
| `law.legacy-required` | fast, eval, full | law | Gesetz: Pflichtartikel A0/A3/A4/A5/A9 |
| `law.selftest` | full | law, tests | Gesetz: Selbsttest des Altprüfers |
| `law.mutations` | full | law, tests | Gesetz: Mutationstests (18 Fixtures) |
| `security.banned` | fast, eval, full | security | Verbotene Technologien |
| `security.corridor` | fast, eval, full | security, architecture | Architektur-Korridor |
| `security.polling` | fast, eval, full | security | Zero-Polling & Anti-Sleep |
| `security.systemd` | fast, eval, full | security, systemd | NixOS-/systemd-Sicherheitsprüfung |
| `security.secrets` | fast, eval, full | security | Secret-Scan |
| `security.host-hygiene` | fast, eval, full | security | Host-Hygiene |
| `governance.scratchboard` | fast, eval, full | governance | Scratchboard-Vertrag |
| `governance.skills` | full | governance | Projekt-Skills |
| `governance.tasks` | full | governance | Offene Arbeit / Tasks |
| `governance.adrs` | full | governance, docs | ADR-Formregel |
| `governance.sources` | full | governance | Upstream-Quellen |
| `governance.nixmap` | full | governance, docs | Nixmap |
| `governance.cockpit` | full | governance | AI-Cockpit-Budgets |
| `docs.sync` | full | docs | Doku-/AGENTS-Sync |
| `docs.links` | full | docs | Markdown-Links |
| `docs.karte` | full | docs | Karte / Manifeste aktuell |
| `architecture.nixmeta` | fast, eval | architecture, docs | NIXMETA-Header |
| `architecture.dendritic` | full | architecture | Dendritische Struktur |
| `architecture.manifest` | full | architecture | Registry → Manifest |
| `architecture.anchors` | full | architecture, docs | NixOS-Anchors |
| `architecture.idioms` | full | architecture, quality | NixOS-Idiome (P0) |
| `quality.nixfmt.changed` | fast, eval | quality | nixfmt (geänderte Dateien) |
| `quality.nixfmt.repository` | full | quality | nixfmt (gesamtes Repository) |
| `quality.nix-parse.changed` | fast, eval | quality | Nix-Parse (geänderte Dateien) |
| `quality.statix` | fast, eval | quality | statix |
| `quality.deadnix` | fast, eval | quality | deadnix |
| `quality.ruff` | fast, eval | quality | ruff |
| `quality.shellcheck` | fast, eval | quality | shellcheck |
| `quality.no-c-sources` | full | quality | Keine C/C++-Quellen |
| `tests.network-contract` | fast, eval, full | tests | WLAN-Recovery-Vertrag |
| `nix.stack-eval` | eval | nix, architecture | Stack-Eval (mediNix-stack-eval) |
| `nix.flake-eval` | full | nix | Flake-Checks evaluieren (ohne Build) |
| `nix.flake.arr-provision` | flake | nix, tests | Flake-Check: arr-provision |
| `nix.flake.deadnix-check` | flake | nix, quality | Flake-Check: deadnix-check |
| `nix.flake.decimal-framework` | flake | nix, architecture | Flake-Check: decimal-framework |
| `nix.flake.hosts.check` | flake | nix, tests | Flake-Check: hosts/check |
| `nix.flake.medinix-acme-positive` | flake | nix, security | Flake-Check: mediNix-acme-positive |
| `nix.flake.medinix-arr-auth-method` | flake | nix, architecture | Flake-Check: mediNix-arr-auth-method |
| `nix.flake.medinix-caddy-single-owner` | flake | nix, architecture | Flake-Check: mediNix-caddy-single-owner |
| `nix.flake.medinix-cluster-sync` | flake | nix, architecture | Flake-Check: mediNix-cluster-sync |
| `nix.flake.medinix-ddns-prune-fqdn` | flake | nix, security | Flake-Check: mediNix-ddns-prune-fqdn |
| `nix.flake.medinix-ddns-speedport-multi-cred` | flake | nix, security | Flake-Check: mediNix-ddns-speedport-multi-cred |
| `nix.flake.medinix-example-host-template` | flake | nix, tests | Flake-Check: mediNix-example-host-template |
| `nix.flake.medinix-example-player` | flake | nix, tests | Flake-Check: mediNix-example-player |
| `nix.flake.medinix-example-server` | flake | nix, tests | Flake-Check: mediNix-example-server |
| `nix.flake.medinix-example-simple` | flake | nix, tests | Flake-Check: mediNix-example-simple |
| `nix.flake.medinix-example-vpn` | flake | nix, security, tests | Flake-Check: mediNix-example-vpn |
| `nix.flake.medinix-firewall-managed` | flake | nix, security | Flake-Check: mediNix-firewall-managed |
| `nix.flake.medinix-frameband-fremdkonten` | flake | nix, security | Flake-Check: mediNix-frameband-fremdkonten |
| `nix.flake.medinix-gpu-detect` | flake | nix, architecture | Flake-Check: mediNix-gpu-detect |
| `nix.flake.medinix-gpu-switch-matrix` | flake | nix, architecture | Flake-Check: mediNix-gpu-switch-matrix |
| `nix.flake.medinix-inaccessible-paths-optional` | flake | nix, architecture | Flake-Check: mediNix-inaccessible-paths-optional |
| `nix.flake.medinix-ingress-accessgroup-consistency` | flake | nix, security | Flake-Check: mediNix-ingress-accessgroup-consistency |
| `nix.flake.medinix-ingress-header-strip` | flake | nix, security | Flake-Check: mediNix-ingress-header-strip |
| `nix.flake.medinix-ingress-header-strip-superset` | flake | nix, security | Flake-Check: mediNix-ingress-header-strip-superset |
| `nix.flake.medinix-landing-tiles` | flake | nix | Flake-Check: mediNix-landing-tiles |
| `nix.flake.medinix-negative-ack-override-revokes` | flake | nix, tests | Negativtest: ack-override-revokes |
| `nix.flake.medinix-negative-acme-domain` | flake | nix, tests, security | Negativtest: acme-domain |
| `nix.flake.medinix-negative-chrony-no-nts` | flake | nix, tests, security | Negativtest: chrony-no-nts |
| `nix.flake.medinix-negative-cidr-injection` | flake | nix, tests, security | Negativtest: cidr-injection |
| `nix.flake.medinix-negative-cidr-prefix-too-wide` | flake | nix, tests, security | Negativtest: cidr-prefix-too-wide |
| `nix.flake.medinix-negative-crowdsec-bouncer` | flake | nix, tests, security | Negativtest: crowdsec-bouncer |
| `nix.flake.medinix-negative-dns-opportunistic` | flake | nix, tests, security | Negativtest: dns-opportunistic |
| `nix.flake.medinix-negative-dns-plaintext` | flake | nix, tests, security | Negativtest: dns-plaintext |
| `nix.flake.medinix-negative-emergency-empty` | flake | nix, tests | Negativtest: emergency-empty |
| `nix.flake.medinix-negative-emergency-unknown` | flake | nix, tests | Negativtest: emergency-unknown |
| `nix.flake.medinix-negative-first-run` | flake | nix, tests | Negativtest: first-run |
| `nix.flake.medinix-negative-forward-auth-upstream` | flake | nix, tests, security | Negativtest: forward-auth-upstream |
| `nix.flake.medinix-negative-forward-auth-upstream-scheme` | flake | nix, tests, security | Negativtest: forward-auth-upstream-scheme |
| `nix.flake.medinix-negative-home-arpa` | flake | nix, tests, security | Negativtest: home-arpa |
| `nix.flake.medinix-negative-identity-wired` | flake | nix, tests | Negativtest: identity-wired |
| `nix.flake.medinix-negative-idp-reserved` | flake | nix, tests, security | Negativtest: idp-reserved |
| `nix.flake.medinix-negative-landing-cidrs` | flake | nix, tests, security | Negativtest: landing-cidrs |
| `nix.flake.medinix-negative-media-as-primary` | flake | nix, tests | Negativtest: media-as-primary |
| `nix.flake.medinix-negative-mover-hot-root` | flake | nix, tests | Negativtest: mover-hot-root |
| `nix.flake.medinix-negative-mover-metadata-overlap` | flake | nix, tests | Negativtest: mover-metadata-overlap |
| `nix.flake.medinix-negative-mover-missing-dirs` | flake | nix, tests | Negativtest: mover-missing-dirs |
| `nix.flake.medinix-negative-oauth2-issuer` | flake | nix, tests, security | Negativtest: oauth2-issuer |
| `nix.flake.medinix-negative-oauth2-secrets` | flake | nix, tests, security | Negativtest: oauth2-secrets |
| `nix.flake.medinix-negative-password-auth` | flake | nix, tests, security | Negativtest: password-auth |
| `nix.flake.medinix-negative-pocket-id-setup-vhost-override` | flake | nix, tests | Negativtest: pocket-id-setup-vhost-override |
| `nix.flake.medinix-negative-sabnzbd-unconfined` | flake | nix, tests | Negativtest: sabnzbd-unconfined |
| `nix.flake.medinix-negative-slot0-daemon` | flake | nix, tests | Negativtest: slot0-daemon |
| `nix.flake.medinix-negative-ssh-key-type` | flake | nix, tests, security | Negativtest: ssh-key-type |
| `nix.flake.medinix-negative-storage-cold-download` | flake | nix, tests | Negativtest: storage-cold-download |
| `nix.flake.medinix-negative-storage-cold-metadata` | flake | nix, tests | Negativtest: storage-cold-metadata |
| `nix.flake.medinix-negative-storage-half-backends` | flake | nix, tests | Negativtest: storage-half-backends |
| `nix.flake.medinix-negative-storage-mode-mismatch` | flake | nix, tests | Negativtest: storage-mode-mismatch |
| `nix.flake.medinix-negative-stream-unacked` | flake | nix, tests | Negativtest: stream-unacked |
| `nix.flake.medinix-negative-timesyncd` | flake | nix, tests, security | Negativtest: timesyncd |
| `nix.flake.medinix-negative-token-shared` | flake | nix, tests, security | Negativtest: token-shared |
| `nix.flake.medinix-negative-uid-chain` | flake | nix, tests | Negativtest: uid-chain |
| `nix.flake.medinix-negative-vhost-unresolved` | flake | nix, tests | Negativtest: vhost-unresolved |
| `nix.flake.medinix-negative-vpn` | flake | nix, tests, security | Negativtest: vpn |
| `nix.flake.medinix-negative-vpn-ipv6` | flake | nix, tests, security | Negativtest: vpn-ipv6 |
| `nix.flake.medinix-ntfy-vhost-and-admin-socket` | flake | nix, security | Flake-Check: mediNix-ntfy-vhost-and-admin-socket |
| `nix.flake.medinix-oauth2-proxy-upg` | flake | nix, security | Flake-Check: mediNix-oauth2-proxy-upg |
| `nix.flake.medinix-own-state-not-inaccessible` | flake | nix, architecture | Flake-Check: mediNix-own-state-not-inaccessible |
| `nix.flake.medinix-ports-verdrahtet` | flake | nix, architecture | Flake-Check: mediNix-ports-verdrahtet |
| `nix.flake.medinix-registry-statedir-consistent` | flake | nix, architecture | Flake-Check: mediNix-registry-statedir-consistent |
| `nix.flake.medinix-smoke` | flake | nix, tests | Flake-Check: mediNix-smoke |
| `nix.flake.medinix-stack-eval` | flake | nix, architecture | Flake-Check: mediNix-stack-eval |
| `nix.flake.medinix-unit-scripts` | flake | nix, tests | Flake-Check: mediNix-unit-scripts |
| `nix.flake.medinix-zero-side-effects` | flake | nix, architecture | Flake-Check: mediNix-zero-side-effects |
| `nix.flake.nixfmt-check` | flake | nix, quality | Flake-Check: nixfmt-check |
| `nix.flake.nixmeta-check` | flake | nix, architecture, docs | Flake-Check: nixmeta-check |
| `nix.flake.nixos-check` | flake | nix, tests | Flake-Check: nixos-check |
| `nix.flake.servicecompliancecheck` | flake | nix, architecture | Flake-Check: serviceComplianceCheck |
| `nix.flake.smoke-test` | flake | nix, tests | Flake-Check: smoke-test |
| `nix.flake.statix-check` | flake | nix, quality | Flake-Check: statix-check |
| `security.wan-policy` | fast, eval, full | security | WAN-Policy und Ausnahmen (#121/#125) |
| `law.verfassungs-gate` | fast, eval, full | law, tests | Verfassungs-Gate (#131) |
| `release.channel-policy` | fast, eval, full | law, tests | Kanalregel kein Downgrade (#92) |
| `security.crowdsec-sharing` | fast, eval, full | security, tests | CrowdSec Signal-Sharing + Community-Blockliste (#87) |
| `security.geoip-policy` | fast, eval, full | security, tests | GeoIP-Allowlist mit Evidenz-Gate (#88) |
| `maintenance.backup-policy` | fast, eval, full | tests, security | Backup-Policy (#90/#91) |
| `architecture.impermanence-policy` | fast, eval, full | architecture, tests | Impermanence-ready (#59/#89) |
| `systemd.time-bootstrap` | fast, eval, full | systemd, tests | Zeit-Bootstrap und Zeit-Gate (#103) |
| `security.version-ratchet` | fast, eval, full | security, tests | Versions-Ratsche (#119) |
| `security.programm-versionen` | fast, eval, full | security, tests | Programmregister + Upstream-Versionen |
| `architecture.mkforce-inventory` | fast, eval, full | architecture | mkForce-Inventar und Ratsche (#55) |
| `security.caddy-headers` | fast, eval, full | security | Caddy Header- und TLS-Zielwerte (#68) |
| `governance.map-counts` | fast, eval, full | governance, docs | map.md Zaehler aus Registry (#175) |
| `governance.landkarte` | fast, eval, full | governance, docs | Generierte Landkarte, Register-Lebenszyklus, Beweisstufen (#201 P1) |
| `security.network-fetch-gate` | fast, eval, full | security, tests | Netzabruf-Gate (#169) |
| `quality.workflow-policy` | fast, eval, full | quality, tests | Workflow-Policy fetch-depth (#172) |
| `quality.ci-heavy-legs` | fast, eval, full | quality, tests | CI schwere Paket-Legs (#170) |
| `nix.flake.medinix-negative-banned-docker` | flake | nix, tests | Check: mediNix-negative-banned-docker |
| `nix.flake.medinix-negative-banned-cron` | flake | nix, tests | Check: mediNix-negative-banned-cron |
| `nix.flake.medinix-negative-banned-tailscale` | flake | nix, tests | Check: mediNix-negative-banned-tailscale |
| `nix.flake.medinix-negative-banned-hd-idle` | flake | nix, tests | Check: mediNix-negative-banned-hd-idle |
| `nix.flake.medinix-negative-banned-openssh-root` | flake | nix, tests | Check: mediNix-negative-banned-openssh-root |
| `nix.flake.medinix-negative-ankreuzbogen-group` | flake | nix, tests | Check: mediNix-negative-ankreuzbogen-group |
| `nix.flake.medinix-negative-ankreuzbogen-ram` | flake | nix, tests | Check: mediNix-negative-ankreuzbogen-ram |
| `nix.flake.vm-fast` | flake | nix, tests | Check: vm-fast |
| `nix.flake.vm-long` | flake | nix, tests | Check: vm-long |
| `quality.eval-budget` | fast, eval, full | quality, tests | Eval-Speicherbudget-Gate (#176) |
| `quality.determinism-gate` | fast, eval, full | quality, tests | Determinismus-Gate (#177) |
| `law.vorrang-matrix` | fast, eval, full | security | Vorrang-Matrix (#159) |
| `security.cve-policy` | fast, eval, full | security | CVE-Policy (#160) |
| `security.bind-guard-probe` | fast, eval, full | security | Bind-Guard-Probe Dry-Run (#163) |
| `docs.spiderweb` | fast, eval, full | docs, tests | Doku-Spinnennetz-Gate (#187-#191) |
| `security.ingress-hardening` | fast, eval, full | security | Ingress-Haertung (#21/#30/#100/#31) |
| `security.vpn-killswitch` | fast, eval, full | security | VPN-Killswitch-Invarianten (#29) |
| `docs.rest182-gates` | fast, eval, full | docs, governance, tests | Rest #182-#186 Generatoren/Skill/Fuzz/VM |
| `security.agent-guard` | fast, eval, full | security | Agent-Guard: disko dry-run & Notfall-Runbook (#48) |
| `governance.registry-ssot` | fast, eval, full | governance, docs | Registry-SSOT Sicht verdrahtet (#210) |
| `governance.bundle1-meta` | fast, eval, full | governance, docs | Buendel-1-Meta-Gate (#201 #210 #202 #45) |

# Prüf-Inventar (Arbeitspaket 1)

> Quelle: `tools/gate/registry.json` (Schema 1). Diese Datei ist eine lesbare Momentaufnahme der Registry; bei Änderungen bitte aus der Registry nachziehen. Stand: 2026-12-20 auf Basis `f9cc801`.

## Kennzahlen

| Bereich | Anzahl |
| :--- | ---: |
| Checks gesamt | 121 |
| Gruppen | 10 |
| Profile | 5 |
| Fast-Jobs in `verify.sh` | 15 |
| Full-Jobs in `verify.sh` | 31 |
| CLI-Gate-Checks (`medinix-cli.py gate`) | 17 |
| Flake-Checks (`flake.nix`) | 80 |
| Gesetzes-Fixtures (`ERWARTUNG.tsv`) | 18 |

- Profil `fast`: 19 Checks, 15 Jobs — Schnelle Repository-Prüfungen und gezielte lokale Tests (verify.sh --fast, 15 Jobs).
- Profil `eval`: 20 Checks, 1 Jobs — Fast-Prüfungen plus Auswertung der Stack-Eval-Derivation (verify.sh --eval).
- Profil `full`: 33 Checks, 31 Jobs — Alle regulären Repository-Gates plus Flake-Evaluation (verify.sh --full, 31 Jobs; baut die Flake-Checks nicht).
- Profil `flake`: 80 Checks — Alle 80 Flake-Checks aus flake.nix; im Zielbild gebaut via nix flake check, heute in CI (.github/workflows/flake-check.yml).
- Profil `all`: Vereinigung von `fast`, `eval`, `full`, `flake` — Vereinigung von fast, eval, full und flake. Zielbild; die Ausführung folgt in Arbeitspaket 2.

## Fast vs. Full (bewusste Unterschiede)

- Gemeinsam in Fast und Full (12): `governance.scratchboard`, `law.legacy-required`, `ratchet.banned-tests`, `ratchet.loss-guard`, `security.banned`, `security.corridor`, `security.host-hygiene`, `security.polling`, `security.secrets`, `security.systemd`, `systemd.hygiene`, `tests.network-contract`
- Nur in Fast (7): `architecture.nixmeta`, `quality.deadnix`, `quality.nix-parse.changed`, `quality.nixfmt.changed`, `quality.ruff`, `quality.shellcheck`, `quality.statix`
- Nur in Full (21): `architecture.anchors`, `architecture.dendritic`, `architecture.idioms`, `architecture.manifest`, `docs.karte`, `docs.links`, `docs.sync`, `governance.adrs`, `governance.cockpit`, `governance.nixmap`, `governance.skills`, `governance.sources`, `governance.tasks`, `law.mutations`, `law.selftest`, `nix.flake-eval`, `quality.nixfmt.repository`, `quality.no-c-sources`, `ratchet.structure`, `ratchet.systemd-security`, `systemd.verify`
- `eval` = Fast + `nix.stack-eval`.
- `flake` = die 80 Flake-Checks. Full enthält `nix.flake-eval`, das diese 80 Checks nur evaluiert und nicht baut; der Build läuft über Profil `flake` bzw. CI `flake-check.yml`.
- Zielbild bleibt `fast ⊆ eval ⊆ full ⊆ all`; die aktuelle Abweichung (Fast-only-Linter/Formatierung, fehlende Fast-Checks in Full) ist hier absichtlich als Ist-Zustand dokumentiert und wird in Arbeitspaket 2/3 aufgelöst.

## Inventar: `tools/verify.sh`

### Fast (`--fast`, 15 Jobs)

| Job in `verify.sh` | Neue Check-IDs |
| :--- | :--- |
| `loss_guard` | `ratchet.loss-guard` |
| `systemd_hygiene` | `systemd.hygiene` |
| `gesetz-fast` | `law.legacy-required` |
| `nixmeta-kind` | `architecture.nixmeta` |
| `security` | `security.banned`, `security.corridor`, `security.polling`, `security.systemd`, `security.secrets` |
| `hygiene` | `security.host-hygiene` |
| `banned-ratchet-tests` | `ratchet.banned-tests` |
| `scratchboard` | `governance.scratchboard` |
| `network-contract` | `tests.network-contract` |
| `nixfmt-changed` | `quality.nixfmt.changed` |
| `nix-parse-changed` | `quality.nix-parse.changed` |
| `statix` | `quality.statix` |
| `deadnix` | `quality.deadnix` |
| `ruff` | `quality.ruff` |
| `shellcheck` | `quality.shellcheck` |

### Eval (`--eval`, 1 zusätzlicher Job)

| Job in `verify.sh` | Neue Check-IDs |
| :--- | :--- |
| `eval mediNix-stack-eval` | `nix.stack-eval` |

### Full (`--full`, 31 Jobs)

| Job in `verify.sh` | Neue Check-IDs |
| :--- | :--- |
| `loss_guard` | `ratchet.loss-guard` |
| `systemd_hygiene` | `systemd.hygiene` |
| `scratchboard` | `governance.scratchboard` |
| `network-contract` | `tests.network-contract` |
| `nixfmt --check` | `quality.nixfmt.repository` |
| `gesetz` | `law.selftest`, `law.mutations`, `law.legacy-required` |
| `dendritic` | `architecture.dendritic` |
| `skills` | `governance.skills` |
| `tasks` | `governance.tasks` |
| `adrs` | `governance.adrs` |
| `meta check-docs` | `docs.sync` |
| `nixmap` | `governance.nixmap` |
| `manifest` | `architecture.manifest` |
| `sources` | `governance.sources` |
| `corridor` | `security.corridor` |
| `anchors` | `architecture.anchors` |
| `banned` | `security.banned` |
| `hygiene` | `security.host-hygiene` |
| `banned-ratchet-tests` | `ratchet.banned-tests` |
| `no-c-sources` | `quality.no-c-sources` |
| `polling` | `security.polling` |
| `systemd` | `security.systemd` |
| `idioms --p0` | `architecture.idioms` |
| `cockpit` | `governance.cockpit` |
| `links` | `docs.links` |
| `secrets` | `security.secrets` |
| `structure_ratchet` | `ratchet.structure` |
| `systemd_security` | `ratchet.systemd-security` |
| `systemd_verify` | `systemd.verify` |
| `karte_check` | `docs.karte` |
| `flake-checks` | `nix.flake-eval` |

### Secrets-only (`--secrets-only`)

- `security.secrets`

### CLI-Gate (`tools/medinix-cli.py gate`)

| CLI-Check | Neue Check-ID |
| :--- | :--- |
| `nixmeta` | `architecture.nixmeta` |
| `dendritic` | `architecture.dendritic` |
| `docs` | `docs.sync` |
| `manifest` | `architecture.manifest` |
| `adrs` | `governance.adrs` |
| `links` | `docs.links` |
| `banned` | `security.banned` |
| `polling` | `security.polling` |
| `systemd` | `security.systemd` |
| `idioms` | `architecture.idioms` |
| `skills` | `governance.skills` |
| `tasks` | `governance.tasks` |
| `sources` | `governance.sources` |
| `corridor` | `security.corridor` |
| `nixmap` | `governance.nixmap` |
| `anchors` | `architecture.anchors` |
| `cockpit` | `governance.cockpit` |

### CI-Workflows und Hooks

| Ort | Zugeordnete Checks / Hinweise |
| :--- | :--- |
| `.github/workflows/order-lint.yml` | `governance.skills`, `governance.adrs`, `architecture.dendritic`, `architecture.manifest`, `governance.sources`, `security.corridor`, `architecture.anchors`, `docs.sync`, `security.banned`, `ratchet.banned-tests`, `security.polling`, `architecture.idioms`, `governance.cockpit`, `governance.tasks` · folder-lint: `bash docs/agents/shared/scripts/folder_lint.sh .` — Nur CI-Workflow, nicht in verify.sh; in Arbeitspaket 1 erfasst, aber ohne eigene Check-ID. |
| `.github/workflows/flake-check.yml` | `ratchet.banned-tests`, `nix.flake-eval` · Befehl: `nix flake check --print-build-logs` · Befehl: `Build all flake packages` · Baut alle Flake-Checks und alle packages; entspricht dem späteren Profil flake. |
| Git-Hook `pre-push` (`tools/setup-dev.sh`) | `security.secrets` · Befehl: `tools/verify.sh --secrets-only` |

## Profil- und Gruppenmitgliedschaft (Repo-Checks)

| Check-ID | Gruppen | Profile | Blockierend | Legacy |
| :--- | :--- | :--- | :---: | :---: |
| `ratchet.loss-guard` | ratchet, quality | fast, eval, full | ja | nein |
| `ratchet.banned-tests` | ratchet, security, tests | fast, eval, full | ja | nein |
| `ratchet.structure` | ratchet, architecture | full | ja | nein |
| `ratchet.systemd-security` | ratchet, systemd, security | full | ja | nein |
| `systemd.hygiene` | systemd, security | fast, eval, full | ja | nein |
| `systemd.verify` | systemd, security | full | ja | nein |
| `law.legacy-required` | law | fast, eval, full | ja | ja |
| `law.selftest` | law, tests | full | ja | ja |
| `law.mutations` | law, tests | full | ja | ja |
| `security.banned` | security | fast, eval, full | ja | nein |
| `security.corridor` | security, architecture | fast, eval, full | ja | nein |
| `security.polling` | security | fast, eval, full | ja | nein |
| `security.systemd` | security, systemd | fast, eval, full | ja | nein |
| `security.secrets` | security | fast, eval, full | ja | nein |
| `security.host-hygiene` | security | fast, eval, full | ja | nein |
| `governance.scratchboard` | governance | fast, eval, full | ja | nein |
| `governance.skills` | governance | full | ja | nein |
| `governance.tasks` | governance | full | ja | nein |
| `governance.adrs` | governance, docs | full | ja | nein |
| `governance.sources` | governance | full | ja | nein |
| `governance.nixmap` | governance, docs | full | ja | nein |
| `governance.cockpit` | governance | full | ja | nein |
| `docs.sync` | docs | full | ja | nein |
| `docs.links` | docs | full | ja | nein |
| `docs.karte` | docs | full | ja | nein |
| `architecture.nixmeta` | architecture, docs | fast, eval | ja | nein |
| `architecture.dendritic` | architecture | full | ja | nein |
| `architecture.manifest` | architecture | full | ja | nein |
| `architecture.anchors` | architecture, docs | full | ja | nein |
| `architecture.idioms` | architecture, quality | full | ja | nein |
| `quality.nixfmt.changed` | quality | fast, eval | ja | nein |
| `quality.nixfmt.repository` | quality | full | ja | nein |
| `quality.nix-parse.changed` | quality | fast, eval | ja | nein |
| `quality.statix` | quality | fast, eval | ja | nein |
| `quality.deadnix` | quality | fast, eval | ja | nein |
| `quality.ruff` | quality | fast, eval | ja | nein |
| `quality.shellcheck` | quality | fast, eval | ja | nein |
| `quality.no-c-sources` | quality | full | ja | nein |
| `tests.network-contract` | tests | fast, eval, full | ja | nein |
| `nix.stack-eval` | nix, architecture | eval | ja | nein |
| `nix.flake-eval` | nix | full | ja | nein |

## Flake-Inventar (`flake.nix`, 80 Checks)

Alle Einträge gehören zum Profil `flake`; die zusätzlichen Gruppen ergeben sich aus Fachbezug/Negativtest. Die kanonische Ausführung ist `checks.x86_64-linux.<flakeName>`.

| Check-ID | Flake-Name | Gruppen |
| :--- | :--- | :--- |
| `nix.flake.arr-provision` | `arr-provision` | nix, tests |
| `nix.flake.deadnix-check` | `deadnix-check` | nix, quality |
| `nix.flake.decimal-framework` | `decimal-framework` | nix, architecture |
| `nix.flake.hosts.check` | `hosts/check` | nix, tests |
| `nix.flake.medinix-acme-positive` | `mediNix-acme-positive` | nix, security |
| `nix.flake.medinix-arr-auth-method` | `mediNix-arr-auth-method` | nix, architecture |
| `nix.flake.medinix-caddy-single-owner` | `mediNix-caddy-single-owner` | nix, architecture |
| `nix.flake.medinix-cluster-sync` | `mediNix-cluster-sync` | nix, architecture |
| `nix.flake.medinix-ddns-prune-fqdn` | `mediNix-ddns-prune-fqdn` | nix, security |
| `nix.flake.medinix-ddns-speedport-multi-cred` | `mediNix-ddns-speedport-multi-cred` | nix, security |
| `nix.flake.medinix-example-host-template` | `mediNix-example-host-template` | nix, tests |
| `nix.flake.medinix-example-player` | `mediNix-example-player` | nix, tests |
| `nix.flake.medinix-example-server` | `mediNix-example-server` | nix, tests |
| `nix.flake.medinix-example-simple` | `mediNix-example-simple` | nix, tests |
| `nix.flake.medinix-example-vpn` | `mediNix-example-vpn` | nix, security, tests |
| `nix.flake.medinix-firewall-managed` | `mediNix-firewall-managed` | nix, security |
| `nix.flake.medinix-frameband-fremdkonten` | `mediNix-frameband-fremdkonten` | nix, security |
| `nix.flake.medinix-gpu-detect` | `mediNix-gpu-detect` | nix, architecture |
| `nix.flake.medinix-gpu-switch-matrix` | `mediNix-gpu-switch-matrix` | nix, architecture |
| `nix.flake.medinix-inaccessible-paths-optional` | `mediNix-inaccessible-paths-optional` | nix, architecture |
| `nix.flake.medinix-ingress-accessgroup-consistency` | `mediNix-ingress-accessgroup-consistency` | nix, security |
| `nix.flake.medinix-ingress-header-strip` | `mediNix-ingress-header-strip` | nix, security |
| `nix.flake.medinix-ingress-header-strip-superset` | `mediNix-ingress-header-strip-superset` | nix, security |
| `nix.flake.medinix-landing-tiles` | `mediNix-landing-tiles` | nix |
| `nix.flake.medinix-negative-ack-override-revokes` | `mediNix-negative-ack-override-revokes` | nix, tests |
| `nix.flake.medinix-negative-acme-domain` | `mediNix-negative-acme-domain` | nix, tests, security |
| `nix.flake.medinix-negative-ankreuzbogen` | `mediNix-negative-ankreuzbogen` | nix, tests |
| `nix.flake.medinix-negative-banned-tech` | `mediNix-negative-banned-tech` | nix, tests, security |
| `nix.flake.medinix-negative-chrony-no-nts` | `mediNix-negative-chrony-no-nts` | nix, tests, security |
| `nix.flake.medinix-negative-cidr-injection` | `mediNix-negative-cidr-injection` | nix, tests, security |
| `nix.flake.medinix-negative-cidr-prefix-too-wide` | `mediNix-negative-cidr-prefix-too-wide` | nix, tests, security |
| `nix.flake.medinix-negative-crowdsec-bouncer` | `mediNix-negative-crowdsec-bouncer` | nix, tests, security |
| `nix.flake.medinix-negative-dns-opportunistic` | `mediNix-negative-dns-opportunistic` | nix, tests, security |
| `nix.flake.medinix-negative-dns-plaintext` | `mediNix-negative-dns-plaintext` | nix, tests, security |
| `nix.flake.medinix-negative-emergency-empty` | `mediNix-negative-emergency-empty` | nix, tests |
| `nix.flake.medinix-negative-emergency-unknown` | `mediNix-negative-emergency-unknown` | nix, tests |
| `nix.flake.medinix-negative-first-run` | `mediNix-negative-first-run` | nix, tests |
| `nix.flake.medinix-negative-forward-auth-upstream` | `mediNix-negative-forward-auth-upstream` | nix, tests, security |
| `nix.flake.medinix-negative-forward-auth-upstream-scheme` | `mediNix-negative-forward-auth-upstream-scheme` | nix, tests, security |
| `nix.flake.medinix-negative-home-arpa` | `mediNix-negative-home-arpa` | nix, tests, security |
| `nix.flake.medinix-negative-identity-wired` | `mediNix-negative-identity-wired` | nix, tests |
| `nix.flake.medinix-negative-idp-reserved` | `mediNix-negative-idp-reserved` | nix, tests, security |
| `nix.flake.medinix-negative-landing-cidrs` | `mediNix-negative-landing-cidrs` | nix, tests, security |
| `nix.flake.medinix-negative-media-as-primary` | `mediNix-negative-media-as-primary` | nix, tests |
| `nix.flake.medinix-negative-mover-hot-root` | `mediNix-negative-mover-hot-root` | nix, tests |
| `nix.flake.medinix-negative-mover-metadata-overlap` | `mediNix-negative-mover-metadata-overlap` | nix, tests |
| `nix.flake.medinix-negative-mover-missing-dirs` | `mediNix-negative-mover-missing-dirs` | nix, tests |
| `nix.flake.medinix-negative-oauth2-issuer` | `mediNix-negative-oauth2-issuer` | nix, tests, security |
| `nix.flake.medinix-negative-oauth2-secrets` | `mediNix-negative-oauth2-secrets` | nix, tests, security |
| `nix.flake.medinix-negative-password-auth` | `mediNix-negative-password-auth` | nix, tests, security |
| `nix.flake.medinix-negative-pocket-id-setup-vhost-override` | `mediNix-negative-pocket-id-setup-vhost-override` | nix, tests |
| `nix.flake.medinix-negative-sabnzbd-unconfined` | `mediNix-negative-sabnzbd-unconfined` | nix, tests |
| `nix.flake.medinix-negative-slot0-daemon` | `mediNix-negative-slot0-daemon` | nix, tests |
| `nix.flake.medinix-negative-ssh-key-type` | `mediNix-negative-ssh-key-type` | nix, tests, security |
| `nix.flake.medinix-negative-storage-cold-download` | `mediNix-negative-storage-cold-download` | nix, tests |
| `nix.flake.medinix-negative-storage-cold-metadata` | `mediNix-negative-storage-cold-metadata` | nix, tests |
| `nix.flake.medinix-negative-storage-half-backends` | `mediNix-negative-storage-half-backends` | nix, tests |
| `nix.flake.medinix-negative-storage-mode-mismatch` | `mediNix-negative-storage-mode-mismatch` | nix, tests |
| `nix.flake.medinix-negative-stream-unacked` | `mediNix-negative-stream-unacked` | nix, tests |
| `nix.flake.medinix-negative-timesyncd` | `mediNix-negative-timesyncd` | nix, tests, security |
| `nix.flake.medinix-negative-token-shared` | `mediNix-negative-token-shared` | nix, tests, security |
| `nix.flake.medinix-negative-uid-chain` | `mediNix-negative-uid-chain` | nix, tests |
| `nix.flake.medinix-negative-vhost-unresolved` | `mediNix-negative-vhost-unresolved` | nix, tests |
| `nix.flake.medinix-negative-vpn` | `mediNix-negative-vpn` | nix, tests, security |
| `nix.flake.medinix-negative-vpn-ipv6` | `mediNix-negative-vpn-ipv6` | nix, tests, security |
| `nix.flake.medinix-ntfy-vhost-and-admin-socket` | `mediNix-ntfy-vhost-and-admin-socket` | nix, security |
| `nix.flake.medinix-oauth2-proxy-upg` | `mediNix-oauth2-proxy-upg` | nix, security |
| `nix.flake.medinix-own-state-not-inaccessible` | `mediNix-own-state-not-inaccessible` | nix, architecture |
| `nix.flake.medinix-ports-verdrahtet` | `mediNix-ports-verdrahtet` | nix, architecture |
| `nix.flake.medinix-registry-statedir-consistent` | `mediNix-registry-statedir-consistent` | nix, architecture |
| `nix.flake.medinix-smoke` | `mediNix-smoke` | nix, tests |
| `nix.flake.medinix-stack-eval` | `mediNix-stack-eval` | nix, architecture |
| `nix.flake.medinix-unit-scripts` | `mediNix-unit-scripts` | nix, tests |
| `nix.flake.medinix-zero-side-effects` | `mediNix-zero-side-effects` | nix, architecture |
| `nix.flake.nixfmt-check` | `nixfmt-check` | nix, quality |
| `nix.flake.nixmeta-check` | `nixmeta-check` | nix, architecture, docs |
| `nix.flake.nixos-check` | `nixos-check` | nix, tests |
| `nix.flake.servicecompliancecheck` | `serviceComplianceCheck` | nix, architecture |
| `nix.flake.smoke-test` | `smoke-test` | nix, tests |
| `nix.flake.statix-check` | `statix-check` | nix, quality |

## Gesetzes-Fixtures (`tools/gesetz/ratschen/ERWARTUNG.tsv`, 18 Fälle)

| Fixture | Artikel | Erwartung |
| :--- | :--- | :--- |
| `a8-ohne-argliste.nix` | `A8` | `GRUEN` |
| `a8-merge-operator.nix` | `A8` | `GRUEN` |
| `a8-in-davor.nix` | `A8` | `GRUEN` |
| `a8-escape-triple.nix` | `A8` | `GRUEN` |
| `a8-escape-interp.nix` | `A8` | `GRUEN` |
| `a8-interpolation.nix` | `A8` | `GRUEN` |
| `a8-brace-string.nix` | `A8` | `GRUEN` |
| `a8-brace-block.nix` | `A8` | `GRUEN` |
| `a8-mkmerge.nix` | `A8` | `GRUEN` |
| `a8-anker-string.nix` | `A8` | `GRUEN` |
| `a8-anker-block.nix` | `A8` | `GRUEN` |
| `a8-let-kommentar.nix` | `A8` | `GRUEN` |
| `a8-let-string.nix` | `A8` | `GRUEN` |
| `a8-let-geruest.nix` | `A8` | `GRUEN` |
| `a8-let-koerper.nix` | `A8` | `ROT` |
| `a8-anker-absteigend.nix` | `A8` | `ROT` |
| `a8-inhalt-vor-anker.nix` | `A8` | `ROT` |
| `a8-koerper-eingerueckt.nix` | `A8` | `GELB` |


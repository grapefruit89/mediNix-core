# LLM Wiki: `50-core`

> **Zweck:** Fundament-Domäne — Host-Baseline und der **Dezimalrahmen** (ADR-0000),
> auf dem alle anderen Domänen aufbauen.

Agentenorientierte Arbeitskarte. Menschliche Doku: [`BANNED_TECHNOLOGIES.md`](BANNED_TECHNOLOGIES.md),
`docs/adr/ADR-0000*` (Dezimalrahmen), `docs/CONVENTIONS.md` (SSoT).

**Rolle:** Kein Dienst, sondern die Engine und die Host-Grundlagen.

**Verantwortung:**
- Host-Hygiene und journald-Baseline (500)
- Dezimalrahmen-Engine + globale Identitäts-Injektion (501, ADR-0000)
- Host-Settings und Domain-Baseline (502)
- `hostIntegration` — `firewall` / `nftables` / `reverseProxy` je `managed|external` (503)
- Rollen-Preset `medinix.role` (`none|minimal|server|player`) (504)
- `repl.nix` — Foundation-Tooling (Nix-REPL mit gepinnten nixpkgs, kein Modul im Auto-Import)
- Verbotsliste `BANNED_TECHNOLOGIES.md` (maschinell: `tools/checks/security.py`)
- Generator **aller** Ordner-`AGENTS.md`: `medinix-cli.py meta generate-docs` / `check-docs`

**Nicht verantwortlich für:**
- Dienste, Ports, Units → die `5X-*`-Domänen
- Edge/Ingress → `51-ingress` · Host-Security-Dienste → `52-security`

**Source of truth:**
- Nummer, UID, Port, GID → `50-core/500-framework.nix` (`derive`, `sharedGid`) + ADR-0000
- Domain: `medinix.domain` ist ein **Alias** von `medinix.host.domain` (`502-host.nix:24`)
- LAN-Erkennung/Namensauflösung: `medinix.network.lanDiscovery` (`500-host-baseline.nix`) aktiviert natives systemd-resolved-mDNS (`.local`) ohne Avahi; Hostnamen und Host-spezifische Werte liegen ausschließlich in `mediNix-hosts`.
- Lokaler Dienst-DNS: `medinix.network.localDns` ist die eng begrenzte Ausnahme (genau eine IPv4, explizite `~`-Domains); mDNS und globales DoT bleiben unberührt. Blocky-Zusatzrecords kommen über `medinix.blocky.localRecords`.
- Erlaubt/verboten → `50-core/BANNED_TECHNOLOGIES.md`
- Was der Host selbst besitzt → `hostIntegration` in `5-medinix-core/default.nix`

**Arbeitsregel:**
- Jede Zahl (Nummer, UID, Port, GID) kommt aus `50-core/500-framework.nix` — **keine Literale**.
- `hostIntegration = "external"` heißt: die Ressource gehört dem Host — nicht überschreiben.

## Was hier leicht schiefgeht (hart erarbeitet)

- **`networking.useIPTables` existiert in nixpkgs nicht.** Ein Guard darauf ist dauerhaft
  wahr und damit wirkungslos (war der tote Guard in `519`). Richtig:
  `networking.firewall.backend == "iptables"` bzw. `networking.nftables.enable`.
- **`systemd_hardened:` im NIXMETA-Header prüft kein Skript** — es ist eine Behauptung.
  Wer `true` schreibt, muss die Härtung im Modul zeigen (`50-core/503-policies.nix`).
- **Zwei Ratschen, beide nur schrumpfend:** `nixmeta_check.py` +
  `tools/gate-policy.json` und `tools/checks/governance.py` +
  `tools/gate-policy.json` (AB-053). Neue Abweichungen sind rot.
- **Generator-Pflicht:** Wer einen NIXMETA-Header ändert, lässt `generate-docs` **im selben**
  Commit laufen. `check-docs` prüft das in **keiner** CI — eine veraltete Karte fällt dort nicht auf.
- **Kein Laufzeit-Müll ins Repo:** `mcp_server.log` ist nicht getrackt und bleibt es.

## Prüfen

```bash
python3 tools/medinix-cli.py meta generate-docs && python3 tools/medinix-cli.py meta check-docs
python3 tools/checks/nixmeta.py            # NIXMETA-Ratsche (Header-Vollstaendigkeit)
python3 tools/checks/governance.py            # Upstream-Quellen je Manifest-Traeger
python3 tools/checks/security.py
python3 tools/checks/governance.py           # Korridor-Regeln aus .agent-state.json
python3 docs/agents/shared/scripts/scan_inconsistencies.py   # Nummer/Port-Konsistenz
```

Nur mit `nix` (CI nutzt die flake-gepinnten Tools, nicht die PATH-Versionen):
`nix eval .#checks.x86_64-linux --apply builtins.attrNames` listet alle 47 Checks,
`nix build --no-link .#checks.x86_64-linux.decimal-framework` baut den Rahmen-Check einzeln.


<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->

> ⚙️ **Maschinell erzeugt** aus den NIXMETA-Headern der Module (`python3 tools/medinix-cli.py meta generate-docs`).
> **Nicht von Hand aendern** — handgepflegt ist nur der Teil **ueber** der Markierung; die Wahrheit steht in den unten verlinkten `.nix`-Dateien (`docs/CONVENTIONS.md` §1).

## Module Map

| ID | Modul-Datei | Status | Komplexitaet | Ports |
|---|---|---|---|---|
| `50-core-gpu` | [`gpu.nix`](gpu.nix) | active | 3/5 | - |
| `cluster-contract` | [`508-cluster-contract.nix`](508-cluster-contract.nix) | active | -/5 | - |
| `decimal-engine` | [`501-decimal-engine.nix`](501-decimal-engine.nix) | active | -/5 | - |
| `framework` | [`500-framework.nix`](500-framework.nix) | active | -/5 | - |
| `host` | [`502-host.nix`](502-host.nix) | active | -/5 | - |
| `host-baseline` | [`500-host-baseline.nix`](500-host-baseline.nix) | active | -/5 | - |
| `installer` | [`509-installer.nix`](509-installer.nix) | active | -/5 | - |
| `policies` | [`503-policies.nix`](503-policies.nix) | active | -/5 | - |
| `repl` | [`repl.nix`](repl.nix) | active | 1/5 | - |
| `roles` | [`504-roles.nix`](504-roles.nix) | active | -/5 | - |
| `service-contract` | [`service-contract.nix`](service-contract.nix) | active | 4/5 | - |
| `service-factory` | [`service-factory.nix`](service-factory.nix) | active | 4/5 | - |
| `smoke-tests` | [`506-smoke-tests.nix`](506-smoke-tests.nix) | active | -/5 | - |

## Interne Abhaengigkeiten (Requires)

Die Module in diesem Ordner benoetigen folgende Bibliotheken/Dateien:


## Dependency Graph

```mermaid
graph TD
  50_core_gpu["50-core-gpu"]
  cluster_contract["cluster-contract"]
  decimal_engine["decimal-engine"]
  framework["framework"]
  host["host"]
  host_baseline["host-baseline"]
  installer["installer"]
  policies["policies"]
  repl["repl"]
  roles["roles"]
  service_contract["service-contract"]
  service_factory["service-factory"]
  smoke_tests["smoke-tests"]
```


---
*Maschinell erzeugt durch `python3 tools/medinix-cli.py meta generate-docs` aus den NIXMETA-Headern der oben verlinkten `.nix`-Dateien. Handgepflegt ist nur der Teil ueber der AUTO-GENERATED-Markierung.*

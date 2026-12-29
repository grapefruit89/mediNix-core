---
name: medinix-core
description: Projektlokaler Maintainer-Skill fuer das host-agnostische NixOS-Flake mediNix-core im Repository /home/moritz/repos/mediNix-core (Manifest, lib/framework.nix, Dienstmodule NNN-*.nix, Gates, tools/verify.sh, Dokumentation). Nur innerhalb von /home/moritz/repos/mediNix-core verwenden; nicht fuer Host-Deployment, SSH, Hardwaretests oder andere Repositories (dafuer mediNix-hosts bzw. globale Skills).
---

# mediNix-core — Repo-Maintainer-Skill

> **Einsatzbereich:** ausschliesslich `/home/moritz/repos/mediNix-core`.
> Liegt das Ziel ausserhalb dieses Verzeichnisses, gilt dieser Skill **nicht**:
> abbrechen und den passenden Host-/Betriebs-Skill nutzen. Hybrid: Der Skill
> bleibt im Core-Repo, wird aber nicht global verlinkt (`setup-dev.sh --skills`
> verlinkt nur `docs/agents/<kategorie>/<skill>/`).

## Mission (north star)

Evolve `medinix` into a strictly host-agnostic, reusable NixOS flake — fusing
separation of concerns, policy-as-code, single source of truth,
ports-and-adapters, and fail-closed boundaries — so the direction is
unmistakable from sentence one: the flake owns reusable architecture,
identities, and contracts; everything site- or hardware-specific is injected
from outside, never committed or hard-coded.

**Externe Instanz-Eingaben (nie im Flake):** Cloudflare-API-Keys,
Indexer-API-Keys/Logins, eigene Domains, Hardware-/Board-/Site-Spezifika.

## Lesereihenfolge vor jeder Aenderung

1. `AGENTS.md` (Root-Cockpit, Budget 70 Z./650 W./6000 B.) und `map.md`.
2. `SCRATCHBOARD.md` (Stand/Befunde) und ggf. `docs/meta/SCRATCHBOARD.md`.
3. Betroffenes Dekaden-`AGENTS.md` unter `5-medinix-core/<dekade>/AGENTS.md`
   (generiert aus NIXMETA-Headern via `meta generate-docs`; nie von Hand editieren).
4. Geltendes Gesetz/ADR: `docs/gesetz/00-gesetz.md`,
   `docs/gesetz/05-profil.md`, `docs/adr/ADR-0000-...` und passende Dekaden-ADR
   (`docs/adr/llm-index.json`).
5. Offene Arbeit: `docs/archive/todo/tasks.json` (SSoT; `gate tasks`).
6. Quellen/Upstream: `docs/UPSTREAM-SOURCES.md`.

## Projektstruktur (Kurzfassung)

- `flake.nix`, `default.nix` — Flake-Outputs: `lib.mkHost`,
  `lib.mkInstallerSystem`, `packages.<system>.installer-img`, Checks.
- `5-medinix-core/` — Dekaden `50-foundation` … `59-guardrails`, jede mit
  generiertem `AGENTS.md`.
- `5-medinix-core/lib/` — Bibliotheken ohne Dienstnummer (`framework.nix`,
  `service-contract.nix`, `service-factory.nix`, `gpu.nix`, …).
- `5-medinix-core/tools/` — core-integrierte Werkzeuge/Pruefskripte.
- `packages/` — host-unabhaengige Pakete (`hostctl` inkl. USB/Installer,
  `arr-provision`, `medinix-cli`, `geoip-allow`, `overlook`, …).
- `tools/` — `verify.sh`, `checks/` (Gates), `gesetz/` (Dezimalrahmen-Pruefer),
  `tests/`, `gate-policy.json`, `metadata-types.json`, `setup-dev.sh`.
- `docs/` — Wissensbasis (`gesetz/`, `adr/`, `agents/`, `arch/`, `anchors/`,
  `meta/`, `RELEASE-POLICY.md`, `UPSTREAM-SOURCES.md`, `archive/todo/`).
- `.agents/skills/` — projektlokale Skills, u. a. dieser `medinix-core`.
- `.github/workflows/` — `order-lint.yml`, `flake-check.yml`,
  `installer-image.yml`.

## Single Source of Truth

- **Manifest-SSOT:** Jedes Dienstmodul deklariert seine Laufzeitidentitaet in
  `medinix.manifest.<name>` (die fruehere `registry.json` ist entfernt).
  Eingabefelder: `num`, `unitName`, `transport` (`tcp|uds|none`), `stateMode`
  (`stateful|stateless`), `realization` (`module|factory|external`),
  `hardeningProfile` sowie Routing-/Auth-Felder.
  **Verboten im Manifest:** `port`, `uid`, `gid`, `primaryGid`, `ip`, `stateDir`
  oder sonstige abgeleitete Werte; diese sind `internal`/`readOnly`.
- **Formel:** ausschliesslich `5-medinix-core/lib/framework.nix`.
  `deriveIdentity name num` liefert die reine Zahlenidentitaet (`derivedPort`,
  `uid`, `primaryGid`, `ip`, `baseStateDir`, `decadeIndex`, `leafIndex`,
  `decadeName`, `sharedGid`, `projectDigit`).
  `deriveService entry` interpretiert `transport`/`stateMode`:
  - `transport = "tcp"` → `port = derivedPort`
  - `transport = "uds" | "none"` → `port = null`
  - `transport = "uds"` → zusaetzlich `socketPath`, `udsPath`, `udsUrl`,
    `runtimeDir`, `endpoint = { type = "uds"; path = ...; }`
  - `stateMode = "stateless"` → `stateDir = null`
  `deriveServices manifests` leitet die Gesamtsicht aus allen Manifesten ab.
- **Verbraucher** lesen `port`, `endpoint`, `udsPath`, `socketPath`, `stateDir`
  aus Manifest/Framework. Kein `num * 10`, keine Dekaden-/Blatt-Ziffernlogik in
  Modulen, Guardrails, `flake.nix` oder Tools. Ausnahmen nur im Framework
  selbst und in externen Vertragstests.
- Die Manifest-Deklaration wird in `lib/service-contract.nix` typisiert und
  fail-closed geprueft (Pflichtfelder, Kollisionen, Unit-Bezug).
- **Datei-Metadaten:** NIXMETA-v3-Header (ADR-00). `kind` ist Pflicht:
  `module | library | tool | data | doc`. Nur `kind: module` traegt `num`.
  Helfer liegen in `5-medinix-core/lib/`, Werkzeuge in
  `5-medinix-core/tools/`.
- **Generierte Spiegel:** `map.md`, `_MANIFEST.tsv`, `5-medinix-core/*/_MAP.md`
  und Dekaden-`AGENTS.md` werden aus Headern/Struktur erzeugt
  (`tools/gesetz/karte.py`, `tools/medinix-cli.py meta generate-docs`). Nie
  von Hand editieren; Quelle aendern und Generator laufen lassen.

## Gestaltungsregeln

- **Dendritisch:** Ein Programm = eine Datei (`NNN-<programm>.nix`), eigener
  Lifecycle, StateDir und Security. Keine Splitter
  (`*-options/-systemd/-firewall.nix`); gemeinsame Logik ist `kind: library`.
  Ausnahmen Arr-Trio `5-medinix-core/53-ingestion/531-core-arrs.nix` und
  Extended-Arr-Paar `5-medinix-core/53-ingestion/534-extended-arrs.nix`.
- **UPG:** `Port = UID = Primaer-GID = num * 10` (nur TCP-Dienste).
  `media` (GID 5000) ist ausschliesslich supplementaere Gruppe, nie
  Primaergruppe. Ablagen `2775 root:media`; flache Modulablage
  `XX-domain/NNN-dienst.nix`.
- **Host-Grenze:** Der Core bleibt strikt host-agnostisch. Keine Hostnamen,
  LAN-IPs, Domains, Hardware-IDs/-Pfade, Geraetepfade, Tastencodes oder
  Credentials im Core; Instanzwerte kommen ueber Optionen/Adapter aus
  `mediNix-hosts` (`lib.mkHost`, `lib.mkInstallerSystem`). Tests/Beispiele nur
  mit Dummy-Werten (`example.invalid`, Dummy-Keys).
- **systemd-first & Zero Docker:** journald, timer/tmpfiles/creds/resolved,
  Socket-Activation, cgroup v2, nftables, oomd, `WatchdogSec`; keine Container,
  keine network namespaces; VPN ueber `meta skuid` + Policy-Routing; Backends
  binden auf die abgeleitete Loopback-Adresse.
- **Fail-closed:** `throw`/Assertions statt Warnungen; fehlende Pflichtwerte
  brechen die Evaluation, kein stiller Default. Secrets nur
  `LoadCredentialEncrypted` oder `EnvironmentFile`.
- **Caddy/Ingress:** global aktiv → inject, sonst `caddy-media`;
  `accessGroup` ueber `lib/ingress-access.nix`; UDS-Dienste nie ueber TCP routen.
- **Konten:** `medinix` mit passwortlosem sudo, kein Root-SSH, TTY-Autologin;
  Assertion bricht den Build.
- **Policy-Konflikt:** (z. B. 526 vs. ADR-52, 443-only, PCR) → stoppen,
  Optionen nennen, auf Entscheidung warten.
- **Wirksamkeit:** Jede Option braucht einen Leser. NixOS-Werte mit
  `nix eval` pruefen, Units mit `systemctl show`/`busctl`; Evaluation ist kein
  Build-, VM-, Laufzeit- oder Deployment-Nachweis.

## Arbeitsablauf

1. Auftrag, Scope und betroffene Dateien bestimmen; nur die Aufgabe bearbeiten
   („alle Hosts“ = alle).
2. Vor Aenderungen die geltenden Vertraege/ADRs lesen; bei neuem Dienst zuerst
   Manifest-Eintrag planen (Felder, freie `num` in passender Dekade,
   `transport`/`stateMode`/`realization`).
3. Chirurgisch implementieren; bestehenden Stil erhalten; keine
   mitgelieferten Nebenumbauten.
4. Doku-Drift im selben Commit beheben: `README.md`, `AGENTS.md`,
   `*-SERVICE.md`, `meta`, betroffene Ordner-`AGENTS.md`, ADR-Index,
   Upstream-Quellen.
5. Verifikation:
   - `bash tools/verify.sh --fast` — Format/Gates
   - `bash tools/verify.sh --eval` — zusaetzlich Kern-Eval
   - `bash tools/verify.sh --full` — alle Repo-Gates/Checks (no-build)
   - `nix flake check` — nur wenn Flake-/Paket-/VM-Aenderungen es verlangen
   - kein `--impure`, keine ungepinnten Quellen.
6. Neues Check-/Gate-Verhalten braucht einen Negativtest (absichtlich
   verletzen → muss rot werden) und darf bei leerer Eingabe nicht gruen sein.
7. Reiner Umzug/Rename: Referenz-`drvPath` muss unveraendert bleiben.
8. Abschlussbericht: `RECHERCHE-CALLS: n | EXTERN: n`, `git diff --stat`,
   Doku-Drift-Status, Restrisiken.

## Gates und Kommandos

- Gates: `nixfmt`, `statix`, `deadnix`, `gate banned`, `gate manifest`,
  `gate sources`, `gate adrs`, `gate corridor`, `gate idioms`, `gate dendritic`,
  `gate nixmeta`, `gate cockpit`, `gate skills`, `gate tasks`, `negative-*`,
  `mediNix-*`.
- Einzelne Gates: `python3 -B tools/medinix-cli.py gate <name>`.
- Karte/Manifest: `python3 -B tools/gesetz/karte.py --write` bzw. `--check`.
- Doku-Sync: `python3 -B tools/medinix-cli.py meta generate-docs` und
  `meta check-docs`.
- Release-Policy: `python3 -B tools/checks/release_policy.py --tag 26.12.19`
  (SSoT `release-policy.json`, Format `YY.MM.DD`).
- Rotes Gate: Ursache beheben, nie umgehen, nie aufweichen.

## Upstream- und Quellcode-Regeln

- Zuerst gepinntes `nixpkgs` (`nix eval`/Option), Noogle, offizielle Doku und
  Release Notes; Notizen sind kein Beleg.
- **Verboten:** Upstream-Quellcode (C/C++/C#/JS/TS/QML) oder Binaer-Datenbanken
  externer Projekte herunterladen, lesen, dekompilieren oder analysieren.
- **Erlaubt:** NixOS-Optionen, `--help`, Konfigurationsdateien, eigener Code im
  Repository.
- Ohne dokumentierte Option nicht steuerbar? Sofort abbrechen und melden.

## Stopp- und Freigaberegeln

- Remote (`ssh`, `ping`, `nixos-rebuild`, rsync) nur auf ausdruecklichen
  Auftrag; Push nur mit Freigabe; kein Deployment aus dem Core-Repo.
- Bei Policy-/ADR-Konflikt stoppen und Optionen vorlegen.
- Nach 3 erfolglosen Lese-/Suchaufrufen stoppen und fragen; nie `grep`/`find`
  ueber `/`.
- Issues nur per `docs/agents/ISSUE-PROTOCOL.md` (Pflicht-Templates, keine
  Freiform).
- Release-Tags und Releases: `YY.MM.DD` (Kalenderdatum, Punkt-getrennt, kein
  `v`-Praefix, kein SemVer). Einzige maschinenlesbare Quelle ist
  `release-policy.json`; Notes nach `.github/RELEASE_NOTES_TEMPLATE.md`.

## References (bei Bedarf laden)

- `references/registry-and-derive.md` — Feldschema, Formel-API, UDS/Stateless,
  Verbraucher, Negativtests.
- `references/verification-and-gates.md` — Pruef-Leiter, Gate-Katalog,
  Generatoren, Release-Policy, typische Fehler.
- `references/host-boundary.md` — erlaubte Core-Konstanten vs. Instanz-Inputs,
  Installer/GPU-Adapter, Hygiene-Pruefung.
- `references/docs-maintenance.md` — ADRs, Gesetz/Profil, SCRATCHBOARD, Tasks,
  generierte Karten, Skill-Pflege.

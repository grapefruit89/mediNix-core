# mediNix-core

Host-agnostische NixOS-Engine für einen persönlichen Media-Stack: native systemd-Dienste,
deklarative Verträge, deterministische Identitäten und fail-closed Architektur — ohne Docker.

Medien, Zugriff und Betrieb sind als wiederverwendbare Module beschrieben. Alles, was einen
konkreten Host ausmacht (Domains, LAN-Adressen, Hardware, Schlüssel), bleibt außerhalb dieses
Repositories und wird über Host-Optionen bzw. das private Host-Repository injiziert.

> **Verfassung:** [`ADR-0000 — Dezimalrahmen`](docs/adr/ADR-0000-dezimalrahmen-verfassung.md)
> · **Einstieg:** [`docs/ONBOARDING.md`](docs/ONBOARDING.md)
> · **Frage → Ort:** [`docs/INDEX.md`](docs/INDEX.md)
> · **Projektstand:** [`SCRATCHBOARD.md`](SCRATCHBOARD.md)
> · **Arbeitsregeln:** [`AGENTS.md`](AGENTS.md)

## Leitgedanken

- **Host-agnostischer Core:** Architektur, Identitäten und Kontrakte leben im Flake; Instanzwerte kommen von außen.
- **Zero Container:** native systemd-Units mit Härtungsprofilen, festen UIDs und Least-Privilege-Sandboxing.
- **Dezimalrahmen als SSoT:** Jedes Dienstmodul deklariert seine Identität selbst in `medinix.manifest.<name>`; abgeleitete Werte kommen ausschließlich aus `5-medinix-core/lib/framework.nix` (`deriveIdentity`/`deriveService`/`deriveServices`).
- **Dendritische Struktur:** ein Programm = eine Datei; geteilte Mechanik = explizite `kind: library`, keine Splitterdateien.
- **Manifest Pub/Sub:** Ingress (Caddy), Monitoring (Gatus), Exporter und Landingpage konsumieren die Dienstbeschreibung, statt einzelne Dienste zu kennen.
- **Fail-Closed:** NixOS-Assertions brechen fehlerhafte oder unsichere Konfigurationen beim Bau ab.
- **Host-Grenze:** keine Hostnamen, LAN-IPs, Domains, Gerätepfade oder Secrets im Core; Tests nutzen Dummy-Werte wie `example.invalid`.

## Schnellstart (Host-Repository)

Ein Host-Repository importiert dieses Flake, setzt die Rolle und liefert nur die Instanzdaten:

```nix
{
  inputs.mediNix-core.url = "github:grapefruit89/mediNix-core";
  inputs.nixpkgs.follows = "mediNix-core/nixpkgs";

  outputs = { self, nixpkgs, mediNix-core, ... }:
    let
      system = "x86_64-linux";
      myhost = mediNix-core.lib.mkHost {
        inherit system;
        modules = [
          { medinix.role = "server"; }
          ./hosts/myhost/default.nix
        ];
      };
    in
    {
      nixosConfigurations.myhost = myhost;
    };
}
```

Rollen-Presets sind `nixosModules.default` (kein Effekt), `.minimal`, `.server`, `.player` und `.observer`.
Ein generisches Installer-Image mit Host-Presets entsteht über
`mediNix-core.lib.mkInstallerSystem` bzw. `packages.<system>.installer-img`.
Details zum Zwei-Repo-Modell, zu `medinix.host.*` und zu den Installer-Presets stehen in
[`docs/HOST-PROFILES.md`](docs/HOST-PROFILES.md).

## Repository-Struktur

| Ort | Inhalt |
|---|---|
| `flake.nix`, `default.nix` | Flake-Outputs: `lib.mkHost`/`mkInstallerSystem`, `nixosModules.*`, `packages.*`, Checks; Root-Wrapper |
| `5-medinix-core/` | Die zehn Dekaden `50-foundation` … `59-guardrails`, `lib/`, `tools/`, `host-examples/` |
| `5-medinix-core/lib/` | Wiederverwendbare Bibliotheken: `framework.nix`, `service-contract.nix`, `service-factory.nix`, `arr-factory.nix`, `gpu.nix`, `creds.nix`, `ingress-access.nix`, `router-adapter-speedport.nix` |
| `5-medinix-core/50-foundation/` | Registry, Host-Baseline, Rollen, Policies, Installer, Smoke-Tests |
| `packages/` | Host-unabhängige Pakete: `hostctl` (USB/Installer), `arr-provision`, `medinix-cli`, `droppedneedle`, `overlook`, `readmeabook`, `docs` |
| `tools/` | `verify.sh` (Prüf-Leiter), `checks/` (Gates), `gesetz/` (Dezimalrahmen-Prüfer), `tests/`, `medinix-cli.py`, `gate-policy.json`, `metadata-types.json` |
| `docs/` | ADRs, Gesetz/Policy, Architektur, Agent-Skills, Runbook, Host-Profile, generierte Karten; Einstieg [`docs/INDEX.md`](docs/INDEX.md) |
| `.github/workflows/` | CI: `order-lint`, `flake-check`, `installer-image` |
| Root | `AGENTS.md`, `map.md`, `SCRATCHBOARD.md`, `release-policy.json`, `_MANIFEST.tsv` |

Generierte Spiegel (`map.md`, `_MANIFEST.tsv`, `_MAP.md`, Ordner-`AGENTS.md`) werden nicht von
Hand gepflegt, sondern über `python3 -B tools/medinix-cli.py meta generate-docs` bzw.
`python3 -B tools/gesetz/karte.py --write` erzeugt.

## Domänen (Auszug)

| Dekade | Beispiele |
|---|---|
| `50-foundation` | Host-Baseline, Dezimal-Engine, Policies, Rollen, Netz-Recovery, Smoke-Tests, Installer |
| `51-access` | Caddy, Pocket-ID, Cloudflare-DNS, ACME, Blocky, CrowdSec, oauth2-proxy, Landingpage |
| `52-security` | Credentials, Deploy-Lockdown, WireGuard/Killswitch, Zonen, SSH-Guard, GeoIP |
| `53-ingestion` | Sonarr/Radarr/Prowlarr (Arr-Factory), Readarr, Lidarr, Recyclarr, Provisioning |
| `54-processing` | reserviert — derzeit leer (SABnzbd in 53, Mover in 57) |
| `55-core` | Jellyfin, Audiobookshelf, Navidrome, Seerr, ReadMeABook, DroppedNeedle (WAN-fähige Dekade, nur per Manifest-Freigabe) |
| `56-player` | LAN-only TV-Kiosk: Fladder, Moonfin, Moonlight, YouTube (VacuumTube) |
| `57-maintenance` | Storage-Tiering, SQLite-WAL, Update-Notifier, Backup, Hygiene, Admin-Trigger |
| `58-observability` | VictoriaMetrics/Logs, ntfy, Gatus, Runtime-Guard, Watchdog, Exporter, VPN-Selftest, Disk-Health, Overlook |
| `59-guardrails` | Cross-Domain- und Architektur-Invarianten |

Die vollständige, generierte Modul- und Abhängigkeitskarte liegt in
[`5-medinix-core/_MAP.md`](5-medinix-core/_MAP.md) und je Dekade unter `5-medinix-core/*/AGENTS.md`.

## Architekturgesetze

### Dendritisch

> **Dendritisch > Konsolidierung > Splitterdateien.**
> Fachliche Selbstständigkeit schlägt Dateigrößen-Optimierung; Atomarität schlägt Fragmentierung.

1. **Ein Programm = eine Datei.** Jede eigenständige Unit bekommt eine Moduldatei `NNN-<programm>.nix`.
   Sammeldateien sind verboten, außer den dokumentierten Arr-Bündeln
   `53-ingestion/531-core-arrs.nix` (Sonarr/Radarr/Prowlarr) und
   `53-ingestion/534-extended-arrs.nix` (Readarr/Lidarr).
2. **Keine Splitterdateien.** `*-options.nix`, `*-systemd.nix`, `*-firewall.nix` und Modul-Importe
   untereinander sind unzulässig; geteilte Mechanik lebt als `kind: library`.
3. **Header-Pflicht.** Neue `.nix`-Dateien tragen einen nixmeta-v3-Header mit `kind`
   (`module`, `library`, `tool`, `data`, `doc`); nur `module` trägt eine `num`.

### Dezimalrahmen und Identität

- Das Manifest (`medinix.manifest.<name>`) ist die einzige Dienstquelle; jedes Modul deklariert
  dort seine Inputs: `num`, `unitName`, `transport` (`tcp|uds|none`), `stateMode`
  (`stateful|stateless`), `realization`, `hardeningProfile` sowie Routing-/Auth-Felder.
  Eine separate Registry-Datei gibt es nicht mehr.
- `deriveIdentity`, `deriveService` und `deriveServices` in `5-medinix-core/lib/framework.nix`
  sind die einzige Quelle für Port, UID, Primär-GID, Loopback-Adresse, StateDir und UDS-Pfade.
  Module und Guardrails duplizieren keine `num * 10`-Formeln.
- `transport = "uds" | "none"` ⇒ `port = null`; `stateMode = "stateless"` ⇒ `stateDir = null`.
- Für TCP-Dienste gilt `Port = UID = Primär-GID = num × 10`; die gemeinsame Gruppe `media`
  (GID 5000) ist ausschließlich supplementär.

### Host-Vertrag und Secrets

- `medinix.host.domain` und `medinix.host.adminEmail` sind die Pflichtwerte für Außenanbindung;
  Host-spezifische Daten liegen im Host-Repo.
- Secrets werden als systemd-Credentials (`LoadCredentialEncrypted`, versiegelte `.cred`-Blobs)
  eingebunden und nie im Nix-Store oder unter `storage.mediaRoot` abgelegt.
- Die Grenze zum Host ist tri-state (`managed` / `external` / `off`), fail-closed und ohne
  unkontrollierte `mkForce`-Übernahmen.

## Prüfung und Entwicklung

```bash
bash tools/verify.sh --fast      # schnelle lokale Gates (~15 Prüfungen)
bash tools/verify.sh --eval      # Rollen-/Fixture-Auswertungen
bash tools/verify.sh --full      # volle Leiter inklusive Builds/Tests
nix flake check --no-build       # alle Flake-Checks auswerten
nix flake check                  # Checks inkl. QEMU-Smoke-Test bauen
nix build .#packages.x86_64-linux.installer-img
```

- Gate- und Meta-Aufrufe: `python3 -B tools/medinix-cli.py gate …` bzw. `… meta …`.
- CI führt Order Lint, Flake Check und (manuell oder bei Releases) das Installer-Image aus.
- Der QEMU-Smoke-Test startet Jellyfin, Seerr und SABnzbd inklusive VPN-Deadswitch-Szenario.

## Releases

Tags und Releases tragen ausschließlich das Kalenderdatum `YY.MM.DD` (Beispiel `26.12.19`),
kein SemVer und kein `v`-Präfix. Die maschinenlesbare Quelle ist
[`release-policy.json`](release-policy.json); die Regel steht in
[`docs/RELEASE-POLICY.md`](docs/RELEASE-POLICY.md), die Notizen folgen
[`.github/RELEASE_NOTES_TEMPLATE.md`](.github/RELEASE_NOTES_TEMPLATE.md).

```bash
python3 -B tools/checks/release_policy.py --tag 26.12.19
gh release create 26.12.19 --title "26.12.19" -F notes.md
```

Bei einem veröffentlichten Release baut der Workflow `Installer Image` das Image und hängt
es xz-komprimiert als `medinix-installer.raw.xz` samt SHA-256-Prüfsumme an das Release an
(GitHub-Release-Assets sind auf 2 GiB begrenzt). Vor dem Schreiben mit `medinix-usb flash`
lokal entpacken: `xz -dk medinix-installer.raw.xz`.

## Lizenz

MIT-Lizenz, siehe [`LICENSE`](LICENSE) (Copyright (c) 2026 Moritz Baumeister).
Dieses Repository ist ein persönliches Homelab- und Architektur-Setup und als Referenz bzw.
Vorlage für eigene gehärtete NixOS-Systeme gedacht — ohne Anspruch auf kommerziellen Support
oder Gewährleistung.

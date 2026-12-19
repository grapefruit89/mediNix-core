# mediNix-core

Portable NixOS module set for a mediNix media-stack host.
Systemd-native, flat, numbered by ADR-0000. No Docker, no hardcoded deployment IPs.

A service describes itself. Ingress organs only consume that description.

## Architektur-Gesetz (dendritische Struktur)

> **Dendritisch > Konsolidierung > Splitterdateien.**
> *(Fachliche Selbstständigkeit schlägt Dateigrößen-Optimierung; Atomarität schlägt Fragmentierung.)*

Verfassungstext in [`ADR-0000 §16`](docs/adr/ADR-0000-dezimalrahmen-verfassung.md#16-dendritische-struktur--ein-programm--eine-datei), mechanisch geprüft von `tools/check_dendritic.py`:

1. **Artikel I — `1 Programm = 1 Datei`.** Jedes eigenständige Programm und jeder unabhängige
   Daemon bildet exakt eine Moduldatei (`NNN-<programm>.nix`). Das Zusammenlegen mehrerer
   Dienste mit eigenem Lebenszyklus, eigenem State-Verzeichnis oder eigenem Security-Profil
   in Sammeldateien ist **verboten** — auch wenn einzelne Dateien dadurch unter 10 KiB liegen.
2. **Artikel II — keine Splitterdateien.** Ein Programm darf nicht ohne technischen Zwang in
   `*-options.nix`, `*-systemd.nix` oder `*-firewall.nix` zerrissen werden; geteilte Mechanik
   wandert in eine explizite `kind: library`-Datei (`arr-factory.nix`, `framework.nix`, `503-policies.nix`).
3. **Artikel III — abschließende Ausnahme.** Gebündelt werden darf nur, was dieselbe
   Modul-Factory erzeugt **und** fachlich ein untrennbares Pflicht-Trio ohne eigene
   Einzel-Logik ist: `53-acquisition/531-core-arrs.nix` (Sonarr, Radarr, Prowlarr).

## Architektur-Highlights

* **Zero-Container Bare-Metal:** Native systemd-Units statt Docker-Overhead.
* **Manifest Pub/Sub (`schemaVersion = 1`):** Vollständige Entkopplung. Caddy, Gatus und Exporter generieren sich autonom aus dem Dienst-Manifest.
* **Dezimalrahmen (SSoT):** Deterministische Zuweisung von Port und UID über `5-medinix-core/lib/framework.nix` (`Port = UID = Modul-ID × 10`).
* **Kernel-Level VPN-Confinement:** SABnzbd läuft nativ unter UID 5410 mit nftables-Killswitch und getrennter DNS-Auflösung – ohne fragile Network Namespaces (`netns`).
* **Fail-Closed Assertions:** Compile-Time-Wächter verhindern Host-Anti-Patterns (`logrotate`, unkontrollierte Auto-Reboots, Namespace-Bypässe).
* **Klare Ablage:** Hilfsbibliotheken liegen unter `5-medinix-core/lib/`, Werkzeuge unter `5-medinix-core/tools/`; der Host-Wrapper (`mediNix-hosts`) enthält nur Daten und nutzt `lib.mkHost`/`lib.mkInstallerSystem`.
* **Generischer Installer:** `packages.<system>.installer-img` liefert ein USB-Image für beliebige Hosts; Rollen, Hardware-Erkennung und `MEDINIX_CFG` sind im Core, Host-Presets im Host-Repo.

> **Neu im Repository?** Lies unbedingt zuerst [`docs/ONBOARDING.md`](docs/ONBOARDING.md) vor der ersten Code-Änderung!
> **Projektstand & offene Arbeit:** [`SCRATCHBOARD.md`](SCRATCHBOARD.md) ist Pflicht-Einstieg nach [`AGENTS.md`](AGENTS.md).

## Architecture (decimal framework, ADR-0000)

**[Decimal Framework — die Verfassung (ADR-0000)](docs/adr/ADR-0000-dezimalrahmen-verfassung.md)**

1. **Tri-state boundary.** mediNix does not take over the host (`mkForce` is banned). The host admin chooses `managed`, `external`, or `off`.
2. **Fail-closed.** No unsafe fallbacks (DNS leaks, silent auth, dead virtual hosts).
3. **Zero containers.** systemd only.
4. **Dendritic modules.** Drop a service file; do not edit the edge engine.

| Domain | Role | Modules |
| --- | --- | --- |
| `51-ingress` | Reverse proxy, TLS, DNS, Split-DNS, OIDC, landing page | 510 how-to, 511-caddy, 512-pocket-id, 513-cloudflare-dns, 514-acme, 515-blocky, 518-landingpage |
| `52-security` | Core security, Credentials, VPN | 520-core-security, 521-creds, 525-vpn-interface, 526-vpn-killswitch |
| `53-acquisition` | *arr indexers | 531-core-arrs (Kern-Trio), 534-readarr, 535-lidarr, 537-recyclarr, 538-provisioning |
| `54-processing` | Usenet & Tiering | 541-sabnzbd, 543-mover |
| `55-core` | Kern: Wiedergabe | 551-jellyfin, 552-audiobookshelf, 553-navidrome |
| `56-exposition` | Anfrage/Frontend | 564-seerr, 565-readmeabook, 566-droppedneedle |
| `57-maintenance` | Storage, Optimize, sync, backup, provision | 570-storage, 571-sqlite-wal, 576-backup, 577-drift-detection, 578-orphan-cleanup, 579-backup-ssh |
| `58-observability` | Notifications & Watchdogs | 581-ntfy, 583-runtime-guard, 584-post-boot-watchdog, 587-disk-health, 588-update-notifier |
| `59-guardrails` | Assertions | 591-cross-domain, 592-architecture-guardrails |

How to attach a new program: [`51-ingress/510-ingress-SERVICE.md`](5-medinix-core/51-ingress/510-ingress-SERVICE.md).

## Service map

| Service | Num | Port | UID | GID | caddyClass | Bind |
| --- | --- | --- | --- | --- | --- | --- |
| Caddy | 511 | 5110 | 5110 | 5000 | stream | 127.0.0.1 |
| Pocket-ID | 512 | 5120 | 5120 | 5000 | public | 127.0.0.1 |
| Cloudflare-DNS | 513 | – | – | 5000 | none | – |
| Sonarr | 532 | 5320 | 5320 | 5000 | internal | 127.0.0.1 |
| Radarr | 533 | 5330 | 5330 | 5000 | internal | 127.0.0.1 |
| Readarr | 534 | 5340 | 5340 | 5000 | internal | 127.0.0.1 |
| Lidarr | 535 | 5350 | 5350 | 5000 | internal | 127.0.0.1 |
| Prowlarr | 536 | 5360 | 5360 | 5000 | internal | 127.0.0.1 |
| SABnzbd | 541 | 5410 | 5410 | 5000 | internal | 127.0.0.1 |
| Jellyfin | 551 | 5510 | 5510 | 5000 | stream | 127.0.0.1 |
| Audiobookshelf | 552 | 5520 | 5520 | 5000 | stream | 127.0.0.1 |
| Navidrome | 553 | 5530 | 5530 | 5000 | stream | 127.0.0.1 |
| Seerr | 564 | 5640 | 5640 | 5000 | public | 127.0.0.1 |
| ReadMeABook | 565 | 5650 | 5650 | 5000 | public | 127.0.0.1 |
| DroppedNeedle | 566 | 5660 | 5660 | 5000 | public | 127.0.0.1 |
| ntfy | 581 | 5810 | 5810 | 5000 | internal | 127.0.0.1 |
**caddyClass / `accessGroup`:** `stream` (media, no auth), `internal` (LAN abort), `public` (forward-auth when on), `idp` (Pocket ID UI), `none` (no vhost). `.local` is always HTTP.

## Quickstart

```nix
{
  inputs.mediNix-core.url = "github:grapefruit89/mediNix-core";

  outputs = { nixpkgs, mediNix-core, ... }: {
    nixosConfigurations.myhost = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        mediNix-core.nixosModules.default
        {
          medinix = {
            enable     = true;
            domain     = "example.com";
            ingress.tls.acmeHost = "example.com";
            ingress.tls.acmeCredential = "/path/to/cf.cred";
            jellyfin.enable       = true;
            storage.mediaRoot     = "/data/media";
            storage.metadataDir   = "/data/cache";
          };
        }
      ];
    };
  };
}
```

## TLS

`514-acme.nix` issues a wildcard via NixOS ACME / Lego (Cloudflare DNS-01).
Caddy never talks to Let's Encrypt (`auto_https off`). 511 reads
`/var/lib/acme/{acmeHost}/fullchain.pem` and `key.pem`.

## Guardrails

Misconfig fails the build (`config.assertions`, ADR-0000 fail-closed).
Host decisions after import: [`docs/ADMIN-HANDOFF.md`](docs/ADMIN-HANDOFF.md).

## Layout

- `default.nix` — Ein-Zeilen-Wrapper auf `5-medinix-core/` (Abwärtskompatibilität)
- `5-medinix-core/` — das komplette Modul: `medinix.*`-Optionen, die zehn
  Dekadenordner, `packages/` und `host-examples/`
- `5-medinix-core/50-foundation/` — registry, service-factory, Rollen-Presets
- `5-medinix-core/51-ingress/` — organs + [`510-ingress-SERVICE.md`](5-medinix-core/51-ingress/510-ingress-SERVICE.md)
- `docs/` — ADRs, [`docs/INDEX.md`](docs/INDEX.md), Host-Profile: [`docs/HOST-PROFILES.md`](docs/HOST-PROFILES.md)
- `flake.nix` — `nixosModules.default`, `.installer`, `.minimal`, `.server`, `.player`, `lib.mkHostTooling`

## Host-Vorlagen und Rollen

Host-spezifische Werte liegen außerhalb des Cores. Als Kopiervorlage und
synthetische Prüf-Fixtures dienen `5-medinix-core/host-examples/host-template.nix`,
`server.nix` und `player.nix`; die Rollen `nixosModules.minimal`, `.server`
und `.player` setzen nur `medinix.role`. Ohne Host-Werte setzt
`nixosModules.default` nichts (Disks, Boot, sysctl, SSH, zramSwap, chrony).
Details, Grenze zur lokalen `local.nix` und die 5-Wege-GPU-Erkennung:
[`docs/HOST-PROFILES.md`](docs/HOST-PROFILES.md).

## License

Dieses Projekt steht unter der [MIT-Lizenz](LICENSE) (Copyright (c) 2026 Moritz Baumeister).

Es handelt sich um ein persönliches Homelab- und Server-Architektur-Setup, das für jedermann frei nutzbar, modifizierbar und weiterverteilbar ist (als Referenz und Vorlage für eigene gehärtete NixOS-Systeme, ohne Anspruch auf kommerziellen Support oder Gewährleistung).


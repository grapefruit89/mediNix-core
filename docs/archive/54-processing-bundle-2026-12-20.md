#BUNDLE-LLM v1
profile=full
root=54-processing
files=4
included=4
excluded=1
lines=499
bytes=21559
est_tokens=5391
content_mode=faithful

## MANIFEST
path	lang	role	status	bytes	lines	tokens	src	bundle	inc	id	title	provides	requires	uses	used_by	unresolved
AGENTS.md	markdown	doc		2532	60	633	1-60	31-90	1		LLM Wiki: `54-processing`					
README.md	markdown	doc		4115	54	1029	1-54	95-148	1	54-processing	Processing & Storage Maintenance Domain					
_MAP.md	markdown	map		1667	31	417	1-31	153-183	1		_MAP.md — 54-processing					
53-ingestion/539-sabnzbd.nix	nix	mod	active	13245	354	3312	1-354	188-541	1	sabnzbd	SABnzbd — Usenet Downloader (Optimized with RestrictNetworkInterfaces)	sabnzbd				../50-foundation/503-policies.nix,../lib/creds.nix

## GRAPH
from	relation	raw	resolution	target	lines	candidates
53-ingestion/539-sabnzbd.nix	imports	../50-foundation/503-policies.nix	not_scanned		34,35	
53-ingestion/539-sabnzbd.nix	imports	../lib/creds.nix	not_scanned		33	

## EXCLUSIONS
reason	path	detail
bundle	5-medinix-core-bundle.md	generated bundle

## FILES
@@FILE path="AGENTS.md" lang="markdown" role="doc" status="" lines=60 bytes=2532 src=1-60 bundle=31-90>>
````markdown
# LLM Wiki: `54-processing`

> **Zweck:** Processing — Usenet-Download und das Verschieben von Medien zwischen Speicher-Tiers.

**Semantic Anchors:**
- Storage Architecture: `Staging & Tiering` (Fast NVMe staging to HDD cold storage)
- Network Isolation: `Bulkhead Pattern` · `Defense in Depth` (SABnzbd restricted to VPN killswitch namespace)
- Execution Pipeline: `Pipes and Filters Pattern` (Fetch → Verify → Unpack → Move)

Alles **unterhalb der AUTO-GENERATED-Markierung** stammt aus den NIXMETA-Headern
(`python3 tools/medinix-cli.py meta generate-docs`) — **nie** von Hand ändern, sonst
wird `check-docs` rot. Dieser manuelle Teil bleibt erhalten (den Marker-String
nicht wörtlich im Text nennen, sonst schneidet der Generator dort ab).

**Rolle:** Processing-/Logistikdomäne (54x).

**Verantwortung:**
- `539` SABnzbd — Usenet-Downloader (`internal`, mit `RestrictNetworkInterfaces`)
- Ondemand-Mover — schiebt Medien von Tier B (SSD) nach Tier C (HDD), wenn der SSD-Platz knapp wird

**Nicht verantwortlich für:**
- Beschaffung/Job-Erzeugung → `53-ingestion` (die *arr setzen die Aufträge ab)
- Zielstruktur der Verzeichnisse/MergerFS → `57-maintenance`
- Backup → `57-maintenance` (Restic)

**Source of truth:**
- Port/UID → `lib/framework.nix`
- Kategoriename je Auftrag → `lib/service-contract.nix` (`arr.category`), Provisioning in `53-ingestion/538-provisioning.nix`
- Tiering-Pfade und Schwellen → das Mover-Modul selbst

**Bekannte Klemmen:**
- ADR-0003 §3: fehlt ein Mountpoint, muss der Mover *fail-closed* abbrechen — nicht stillschweigend aufs falsche Ziel schreiben.


<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->

> ⚙️ **Maschinell erzeugt** aus den NIXMETA-Headern der Module (`python3 tools/medinix-cli.py meta generate-docs`).
> **Nicht von Hand aendern** — handgepflegt ist nur der Teil **ueber** der Markierung; die Wahrheit steht in den unten verlinkten `.nix`-Dateien (`docs/CONVENTIONS.md` §1).

## Module Map

| ID | Modul-Datei | Status | Komplexitaet | Ports |
|---|---|---|---|---|
| `sabnzbd` | [`53-ingestion/539-sabnzbd.nix`](../53-ingestion/539-sabnzbd.nix) | active | -/5 | - |

## Interne Abhaengigkeiten (Requires)

Die Module in diesem Ordner benoetigen folgende Bibliotheken/Dateien:


## Dependency Graph

```mermaid
graph TD
  sabnzbd["sabnzbd"]
```


---
*Maschinell erzeugt durch `python3 tools/medinix-cli.py meta generate-docs` aus den NIXMETA-Headern der oben verlinkten `.nix`-Dateien. Handgepflegt ist nur der Teil ueber der AUTO-GENERATED-Markierung.*
````

@@FILE path="README.md" lang="markdown" role="doc" status="" lines=54 bytes=4115 src=1-54 bundle=95-148>>
````markdown
---
id: 54-processing
title: Processing & Storage Maintenance Domain
description: Manages media downloading and storage tiering (SSD to HDD).
aliases: [Processing, SABnzbd, Mover]
tags: [architecture, medinix, download, sabnzbd, tiering]
anchors: [staging-and-tiering, bulkhead, defense-in-depth, pipes-and-filters]
---

# 54-processing: Processing & Storage Maintenance

The **Processing & Storage Maintenance Domain** (Domain 54) handles the heavy lifting of moving data. It is responsible for downloading media securely via Usenet and managing the flow of data across different storage tiers (from high-speed SSD staging to high-capacity HDD cold storage).

## ⚓ Semantic Anchors

- **`Staging & Tiering`:** Temporary high-speed buffer on SSD decoupled from spinning cold storage.
- **`Bulkhead Pattern` / `Defense in Depth`:** Downloader runs strictly in the VPN network namespace with automated leak-prevention.
- **`Pipes and Filters Pattern`:** Discrete processing stages for ingest, validation, extraction, and relocation.

## 🎯 Core Responsibilities

1. **Usenet Downloading:** Running SABnzbd to fetch files requested by the Acquisition domain (Domain 53).
2. **Storage Tiering (The Mover):** An event-driven script that monitors the SSD staging area (Tier-B). If it gets too full, the Mover automatically transfers large media files to the spinning HDD archive (Tier-C) to free up space, preventing the SSD from filling up completely.

## 🧩 Services in the Dezimalrahmen

Each module is configured according to the mediNix Dezimalrahmen convention:

| ID  | Module / Service | Port/UID | Status | Responsibility |
| :--- | :--- | :--- | :--- | :--- |
| **541** | [sabnzbd](../53-ingestion/539-sabnzbd.nix) <br> [ADR-52](../../docs/adr/ADR-52-security.md) | `5410` | active | **SABnzbd** — The primary Usenet downloader. Writes strictly to the SSD staging directory. |

*(Hinweis: Der Tier-B → Tier-C Mover wurde im Rahmen der Storage-Konsolidierung in [`570-storage.nix`](../57-maintenance/570-storage.nix) überführt).*

## 🔗 Dependencies & Architecture Graph

Die Module in diesem Ordner greifen auf folgende zentrale System-Bibliotheken zurück:

- `50-foundation/503-policies` (Python- und Skript-Hardening)
- `50-foundation/registry` (SSoT für Port 5390, UID 5390, StateDir)

```mermaid
graph TD
  541_sabnzbd["539-sabnzbd"] --> policies["50-foundation/503-policies"]
  541_sabnzbd["539-sabnzbd"] --> registry["50-foundation/registry"]
```

## 🛡️ Key Architecture Decisions

- **Storage-Zentrum & Mover:** Der Mover läuft kanonisch über [`570-storage.nix`](../57-maintenance/570-storage.nix) ([ADR-57](../../docs/adr/ADR-57-maintenance.md)). Er wacht nur auf, wenn Daten auf der SSD liegen und verschiebt erst bei Bedarf auf die HDDs, um Spindown zu maximieren.
- **Mover Safety Safeguards:** Active-handle check via `lsof -t` avoids touching files actively written by unpackers; a 5-minute age buffer (`-mmin +5`) ensures write finality; atomic publish via `.staging_mover` and `mktemp` prevents partially transferred files from being visible; destination collision checks prevent silent overwrites; concurrency protection via `flock`; source files are deleted only upon verified transfer success. Operates directly on the physical storage backends (SSD HOT → HDD COLD) while Jellyfin reads seamlessly via MergerFS.
- **RAM-Disk for Downloads:** SABnzbd (`53-ingestion/539-sabnzbd.nix`) uses a `tmpfs` (RAM disk) mounted at `/run/sabnzbd-tmp` for its temporary download chunks. This drastically reduces write wear on the SSD during the unpacking and repairing phase of large media files.
- **TPM-Bound Provider Credentials:** Usenet provider credentials are not stored in plaintext. They are injected directly from a TPM-encrypted `systemd-credential` file at runtime (`LoadCredentialEncrypted`).
- **Defense-in-Depth Network Confinement:** SABnzbd is dual-protected when usenet-confinement is active: nftables policy routing routes Usenet traffic over the VPN interface with a hard drop rule, while systemd's cgroup-BPF `RestrictNetworkInterfaces = [ "lo" vpnIf ]` restricts network interfaces directly in the Linux kernel.
````

@@FILE path="_MAP.md" lang="markdown" role="map" status="" lines=31 bytes=1667 src=1-31 bundle=153-183>>
```markdown
# _MAP.md — 54-processing

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-54-processing](../../docs/adr/ADR-54-processing.md)

**Kurzrolle:** Processing — Usenet-Download und das Verschieben von Medien zwischen Speicher-Tiers.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [53-ingestion/539-sabnzbd.nix](../53-ingestion/539-sabnzbd.nix) | sabnzbd | mod | 354 | SABnzbd — Usenet Downloader (Optimized with RestrictNetworkInterfaces) | sabnzbd | [policies](../50-foundation/503-policies.nix), [creds-helper](../lib/creds.nix) | — |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [53-ingestion/539-sabnzbd.nix](../53-ingestion/539-sabnzbd.nix) | active | [bulkhead](../../docs/anchors/bulkhead.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md) | [sabnzbd/sabnzbd](https://github.com/sabnzbd/sabnzbd) · [releases](https://github.com/sabnzbd/sabnzbd/releases) · pkg:`sabnzbd` | — |

## Querverbindungen

- **Dekaden-ADR:** [ADR-54-processing.md](../../docs/adr/ADR-54-processing.md)
- **Ausgehende Dekaden:** [50-foundation](../50-foundation/_MAP.md) · [52-security](../52-security/_MAP.md)
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** —

## Begleitdateien

- [AGENTS.md](AGENTS.md) (2.5K)
- [README.md](README.md) (4.0K)
```

@@FILE path="53-ingestion/539-sabnzbd.nix" lang="nix" role="mod" status="active" lines=354 bytes=13245 src=1-354 bundle=188-541>>
```nix
# ---
# id: "sabnzbd"
# num: 541
# title: "SABnzbd — Usenet Downloader (Optimized with RestrictNetworkInterfaces)"
# status: active
# anchors: ["bulkhead", "defense-in-depth", "least-privilege"]
# upstream: "github:sabnzbd/sabnzbd"
# changelog: "https://github.com/sabnzbd/sabnzbd/releases"
# version_source: "nixpkgs"
# provides: ["sabnzbd"]
# package: "sabnzbd"
# ---
# Writes: state + mediaRoot/downloads + tmpfs. Not the library tree.
# Secrets are LoadCredentialEncrypted, never files under mediaRoot.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix.sabnzbd;
  svc = config.medinix;
  meta = config.medinix.manifest.sabnzbd;

  inherit (meta)
    port
    uid
    stateDir
    ip
    ;
  creds = import ../lib/creds.nix { inherit lib; };
  profiles = import ../50-foundation/503-policies.nix { inherit lib; };
  memoryPolicy = import ../50-foundation/503-policies.nix { inherit lib; };
  tempDir = "/run/sabnzbd-tmp";

  vpnIf =
    if (config.services.vpnKillSwitch.vpnInterface or "") != "" then
      config.services.vpnKillSwitch.vpnInterface
    else if svc.vpn.interface != null && svc.vpn.interface != "" then
      svc.vpn.interface
    else
      "";

  # Systemd escapes hyphens in device unit names (e.g. wg-medinix -> wg\x2dmedinix)
  vpnDevUnit =
    if vpnIf != "" then
      "sys-subsystem-net-devices-${lib.replaceStrings [ "-" ] [ "\\x2d" ] vpnIf}.device"
    else
      "";
in
{
  options.medinix.sabnzbd = {
    enable = lib.mkEnableOption "SABnzbd Usenet Downloader";

    package = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      defaultText = lib.literalExpression "null";
      description = ''
        Optionales Paket-Override für sabnzbd.
        null = NixOS-Modul-Default aus nixpkgs.
      '';
    };

    serverCredentialFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        Pfad zur systemd-credential-Datei (.cred) mit Usenet-Server-Credentials.
        Format der entschlüsselten Datei:
          HOST=news.provider.com
          PORT=563
          USER=meinuser
          PASS=meinpasswort
          SSL=1
        Erfordert: systemd-creds encrypt --with-key=tpm2+host (siehe ONBOARDING.md).
      '';
    };

    allowUnconfinedEgress = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Expliziter Poka-Yoke-Override: Erlaubt SABnzbd ungeschuetzt ohne VPN zu laufen (Gefahr von IP-Leaks). Default false = Fail-Closed.";
    };
  };

  config = lib.mkMerge [
    # ── 1. SERVICE-MANIFEST (Top-Level: Immer im Katalog, SSoT) ─────────────
    {
      medinix.manifest.sabnzbd = {
        inherit (cfg) enable;
        num = 541;
        accessGroup = "internal";
        extraGroups = [ "media" ];

        ui = {
          title = "SABnzbd";
          description = "Usenet-Download-Client";
          icon = "sabnzbd";
          group = "Transfer";
        };

        monitoring = {
          inherit (cfg) enable;
          type = "http";
          healthPath = "/api?mode=version";
          expectedStatus = 200;
        };

        arr = {
          role = "downloader";
        };

        ops = {
          priority = "medium";
          ramBudget = "4G";
          notes = "Usenet-Download-Client mit cgroup-VPN-Bindung.";
        };

        sources = {
          upstream = "https://sabnzbd.org/wiki/";
          repo = "https://github.com/sabnzbd/sabnzbd";
          nixos = "https://wiki.nixos.org/wiki/SABnzbd";
          nixpkgsTest = "https://github.com/NixOS/nixpkgs/blob/master/nixos/tests/sabnzbd.nix";
          api = "https://sabnzbd.org/wiki/advanced/api";
        };
      };
    }

    # ── 2. RUNTIME & SYSTEMD (Nur aktiv wenn cfg.enable = true) ─────────────
    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = svc.usenet-confinement.enable || cfg.allowUnconfinedEgress;
          message = ''
            [mediNix/539-sabnzbd] POKA-YOKE: FEHLBEDIENUNGSSCHUTZ AKTIV!
            SABnzbd ist aktiviert (medinix.sabnzbd.enable = true), aber 'medinix.usenet-confinement.enable' ist false!
            Usenet-Traffic darf niemals ungeschuetzt ueber das LAN/WAN geleitet werden.

            BEHEBUNG:
            Aktiviere das VPN-Confinement in deiner Konfiguration:
              medinix.usenet-confinement.enable = true;
            Oder falls dieser unverschluesselte Egress wirklich beabsichtigt ist:
              medinix.sabnzbd.allowUnconfinedEgress = true;
          '';
        }
        {
          assertion = config.services.sabnzbd.settings.misc.port == meta.port;
          message = "[mediNix/539-sabnzbd] Port-Konflikt: SABnzbd MUSS auf ${toString meta.port} laufen.";
        }
        {
          assertion = !(config.systemd.services.sabnzbd.serviceConfig.PrivateNetwork or false);
          message = "[mediNix/539-sabnzbd] 'PrivateNetwork = true' (netns) ist verboten! SABnzbd nutzt UID-Routing (${toString meta.uid}).";
        }
        {
          assertion =
            (!svc.usenet-confinement.enable)
            || ((config.services.vpnKillSwitch.instances.sabnzbd.uid or null) == meta.uid);
          message = "[mediNix/539-sabnzbd] UID-Mismatch: SABnzbd muss für den Killswitch zwingend UID ${toString meta.uid} nutzen.";
        }
        {
          assertion = (!svc.usenet-confinement.enable) || (vpnIf != "");
          message = ''
            [mediNix/539-sabnzbd] FEHLER: VPN-DEADSWITCH KONFIGURATIONSFEHLER!
            SABnzbd ist aktiv mit usenet-confinement.enable = true, aber weder 'medinix.vpn.interface' noch 'services.vpnKillSwitch.vpnInterface' ist definiert.

            ARCHITEKTUR-GRUND:
            SABnzbd lädt geschützte Inhalte. Um IP-Leaks ins WAN bei Verbindungsausfall
            zu 100 % auszuschließen, MUSS zwingend ein physisches VPN-Interface (z. B. "wg0")
            für die cgroup-BPF-Isolation und den systemd-Deadswitch gebunden sein.

            BEHEBUNG:
            Definiere in deiner Host-Konfiguration:
              medinix.vpn.interface = "wg0";
          '';
        }
        {
          assertion =
            let
              ifaces = config.systemd.services.sabnzbd.serviceConfig.RestrictNetworkInterfaces or [ ];
            in
            (!svc.usenet-confinement.enable)
            || (lib.elem "lo" ifaces && lib.elem vpnIf ifaces && (lib.length ifaces == 2));
          message = ''
            [mediNix/539-sabnzbd] FEHLER: RESTRICT_NETWORK_INTERFACES INVARIANTE VERLETZT!
            Die cgroup-Schnittstellenbeschränkung für SABnzbd wurde manipuliert oder ist unvollständig:
            ${toString (config.systemd.services.sabnzbd.serviceConfig.RestrictNetworkInterfaces or [ ])}

            ARCHITEKTUR-GRUND:
            Die Liste darf bei aktivem Confinement STRIKT nur ["lo" "${vpnIf}"] enthalten.
            Jedes zusätzliche Interface öffnet ein potenzielles Leak-Fenster.

            BEHEBUNG:
            Entferne manuelle Überschreibungen von serviceConfig.RestrictNetworkInterfaces.
          '';
        }
        {
          assertion =
            !(svc.usenet-confinement.enable && vpnIf != "")
            || !(lib.any (
              x:
              lib.elem x [
                "0.0.0.0/0"
                "::/0"
                "any"
              ]
            ) (config.systemd.services.sabnzbd.serviceConfig.IPAddressAllow or [ ]));
          message = ''
            [mediNix/539-sabnzbd] FEHLER: IPAddressAllow darf bei aktivem Usenet-Confinement
            kein Wildcard-Routing enthalten!
            Gefunden: "0.0.0.0/0" in serviceConfig.IPAddressAllow.

            ARCHITEKTUR-GRUND:
            Wildcard-Routing im IPAddressAllow-Filter hebelt die RestrictNetworkInterfaces-Isolation
            aus und ermöglicht unkontrollierten Traffic. Ohne Confinement ist WAN-Egress
            dagegen gewollt (Usenet) und networkPolicy.internet setzt das Wildcard bewusst.

            BEHEBUNG:
            Entferne "0.0.0.0/0" aus serviceConfig.IPAddressAllow (oder schalte
            medinix.usenet-confinement ab).
          '';
        }
        {
          assertion = !(svc.usenet-confinement.enable && cfg.allowUnconfinedEgress);
          message = "[mediNix/539-sabnzbd] Widerspruch: usenet-confinement.enable = true und sabnzbd.allowUnconfinedEgress = true duerfen nicht gleichzeitig aktiv sein.";
        }
        {
          assertion = (config.systemd.services.sabnzbd.serviceConfig.TemporaryFileSystem or null) != null;
          message = "[mediNix/539-sabnzbd] SABnzbd benoetigt TemporaryFileSystem fuer temp_dir (keine unfertigen NZB/PAR2-Segmente auf persistentem Storage).";
        }
      ];

      services.sabnzbd = {
        enable = true;
        user = "sabnzbd";
        group = "sabnzbd";
        # H30: the registry stateDir is canonical. nixpkgs derives BOTH
        # StateDirectory and configFile (/var/lib/<stateDir>/sabnzbd.ini) from
        # this option — so mediNix must not additionally set
        # serviceConfig.StateDirectory (that was the conflict).
        stateDir = "sabnzbd";
        openFirewall = false;
        configFile = null;
        allowConfigWrite = true;
        package = lib.mkIf (cfg.package != null) cfg.package;
        settings.misc = {
          inherit port;
          host = ip;
          host_whitelist = "${meta.ui.icon or "sabnzbd"}.lan,sabnzbd,*.lan,${config.medinix.host.lanIp}";
          language = svc.locale.language;
          download_dir = "${svc.storage.downloadDir}";
          temp_dir = tempDir;
          check_new_rel = 0;
        };
      };

      systemd.services.sabnzbd = {
        unitConfig = {
          RequiresMountsFor = [
            stateDir
            svc.storage.downloadDir
          ];
        };
        bindsTo = lib.optionals (svc.usenet-confinement.enable && vpnIf != "") [
          vpnDevUnit
          "wireguard-${vpnIf}.service"
        ];
        wants = [ "network-online.target" ];
        after = [
          "network-online.target"
        ]
        ++ lib.optionals (svc.usenet-confinement.enable && vpnIf != "") [
          vpnDevUnit
          "wireguard-${vpnIf}.service"
        ];
        wantedBy = [ "multi-user.target" ];
        onFailure = [ "alert-ntfy@%p.service" ];
        preStart = ''
          DOWNLOAD_PATH="${svc.storage.downloadDir}"
          ${pkgs.coreutils}/bin/mkdir -p "$DOWNLOAD_PATH"
          DEV=$(${pkgs.coreutils}/bin/df -P "$DOWNLOAD_PATH" | ${pkgs.gawk}/bin/awk 'NR>1 {print $1}')
          DISK=$(${pkgs.util-linux}/bin/lsblk -no PKNAME "$DEV" 2>/dev/null || ${pkgs.coreutils}/bin/basename "$DEV")

          if [ -f "/sys/block/$DISK/queue/rotational" ]; then
            ROTATIONAL=$(${pkgs.coreutils}/bin/cat "/sys/block/$DISK/queue/rotational")
            if [ "$ROTATIONAL" -eq "1" ]; then
              echo "[mediNix/539-sabnzbd] FATAL: Download-Verzeichnis '$DOWNLOAD_PATH' liegt auf einer HDD ($DISK)!" >&2
              echo "Usenet-Downloads und PAR2-Entpackvorgänge auf rotierenden Platten sind verboten (IOPS-Kollaps)." >&2
              exit 1
            fi
          fi
        '';
        serviceConfig = lib.mkMerge [
          (if svc.usenet-confinement.enable && vpnIf != "" then profiles.python-confined else profiles.python)
          memoryPolicy.sabnzbd
          {
            User = "sabnzbd";
            UMask = "0002";
            TemporaryFileSystem = "${tempDir}:size=1G";
            RuntimeDirectory = "sabnzbd-tmp";
            InaccessiblePaths = [
              "-/run/systemd/resolve"
              "-/run/dbus/system_bus_socket"
              "-${creds.storeDir}"
            ];
            ReadWritePaths = [
              tempDir
              stateDir
              "${svc.storage.downloadDir}"
              "${svc.storage.mediaRoot}"
            ];
          }
          # S-06 / S-07: Least-Privilege Socket-Binding (ausschließlich auf den SABnzbd-Port binden)
          {
            SocketBindAllow = [ "ipv4:tcp:${toString port}" ];
          }
          # Defense-in-Depth: cgroup-BPF-Socketfilter im Linux-Kernel
          (lib.mkIf (svc.usenet-confinement.enable && vpnIf != "") {
            RestrictNetworkInterfaces = [
              "lo"
              vpnIf
            ];
          })
          {
            LoadCredentialEncrypted = lib.mkMerge [
              (lib.mkIf (cfg.serverCredentialFile != null) [
                "mediNix-sabnzbd-server:${cfg.serverCredentialFile}"
              ])
              (lib.mkIf (svc.secrets.sabnzbdApiKeyFile != null) [
                "sabnzbd-api-key:${svc.secrets.sabnzbdApiKeyFile}"
              ])
            ];
          }
        ];
        environment = {
          SABNZBD__MISC__TEMP_DIR = tempDir;
        }
        // lib.optionalAttrs (cfg.serverCredentialFile != null) {
          SABNZBD__SERVER_0__CREDENTIAL_FILE = "/run/credentials/sabnzbd.service/mediNix-sabnzbd-server";
        };
      };

      medinix.persist.extraPaths = [ stateDir ];

      services.vpnKillSwitch.instances.sabnzbd = {
        enable = svc.usenet-confinement.enable;
        inherit uid;
        localAllow = [ port ];
      };
    })
  ];
}
```

# ---
# id: "50-foundation-default"
# kind: library
# title: "mediNix Master Boilerplate (SSoT, auto-imports all decades)"
# status: active
# anchors: ["ssot-principle", "dry", "design-by-contract"]
# upstream: "intern"
# provides: ["options.medinix"]
# requires: ["50-foundation/framework", "50-foundation/service-factory"]
# ---

# 50-mediNix Master Boilerplate (SSoT)
#
# Portable module entrypoint. Auto-imports every XX-domain/NNN-*.nix module
# (flat structure, ADR-0000 §1). No hardcoded import list.
#
# Options API ported from grapefruit89/mediNix (709-line default.nix), made
# portable: no my.* references, all paths/domains via options (Regel 3).
{
  lib,
  pkgs,
  config,
  ...
}:

let
  cfg = config.medinix;
  df = import ./lib/framework.nix { inherit lib; };

  # Helper: optional package override (null = nixpkgs default)
  mkPackageOption =
    svc:
    lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      defaultText = lib.literalExpression "null";
      description = ''
        Optionales Paket-Override für ${svc}.
        null = NixOS-Modul-Default aus nixpkgs.
      '';
    };

  # Auto-import: every XX-domain/NNN-*.nix module (lib.pipe für Idiomatik)
  # Wurzel = dieser Ordner: `import ./5-medinix-core` liefert das komplette Modul.
  decadesRoot = ./.;

  moduleFiles =
    let
      entries = builtins.readDir decadesRoot;
      isModuleDir = n: t: t == "directory" && builtins.match "^[0-9]{2}-.*" n != null;
      # NNN-Dateien, die KEINE NixOS-Module sind: reine Bibliotheken bzw.
      # Test-Helfer. Sie werden per `import` benutzt (flake.nix, andere
      # Module), nicht vom Modul-System geladen.
      libraryFiles = [
        "503-policies.nix"
        "506-smoke-tests.nix"
      ];
      importFromDir =
        dir:
        let
          files = builtins.readDir (decadesRoot + "/${dir}");
        in
        map (n: decadesRoot + "/${dir}/${n}") (
          builtins.attrNames (
            lib.filterAttrs (
              n: t:
              t == "regular"
              && builtins.match "^[0-9]{3}-.*\\.nix$" n != null
              && !(lib.hasPrefix "_" n)
              && !(lib.elem n libraryFiles)
            ) files
          )
        );
    in
    lib.pipe entries [
      (lib.filterAttrs isModuleDir)
      builtins.attrNames
      (map importFromDir)
      lib.flatten
    ];
in
{
  imports = moduleFiles ++ [ (decadesRoot + "/lib/service-contract.nix") ];

  options.medinix = {

    hostIntegration = {
      reverseProxy = lib.mkOption {
        type = lib.types.enum [
          "external"
          "managed"
          "off"
        ];
        default = "off";
        description = ''
          Ownership of the host reverse proxy. "off" (default) = mediNix makes
          NO assumption and does not touch a host Caddy — import does not mean
          take over. "managed" = mediNix enables services.caddy. "external" =
          a compatible host Caddy already exists (must be enabled by the host).
        '';
      };
      nftables = lib.mkOption {
        type = lib.types.enum [
          "external"
          "managed"
          "off"
        ];
        default = "external";
      };
      firewall = lib.mkOption {
        type = lib.types.enum [
          "external"
          "managed"
          "off"
        ];
        default = "external";
      };
      storage = lib.mkOption {
        type = lib.types.enum [
          "external"
          "managed"
          "off"
        ];
        default = "external";
      };
      vpn = lib.mkOption {
        type = lib.types.enum [
          "external"
          "managed"
          "off"
        ];
        default = "external";
      };
    };

    host = {
      credentials = lib.mkOption {
        type = lib.types.attrsOf lib.types.path;
        default = { };
        description = "Paths to the TPM-sealed .cred files provided by the host. (e.g. usenet-server = /var/lib/credstore/usenet.cred)";
      };
      # Future host facts can be added here
    };

    recommended = {
      sysctl = lib.mkOption {
        type = lib.types.attrsOf lib.types.anything;
        internal = true;
        default = { };
      };
      nftables = lib.mkOption {
        type = lib.types.attrsOf lib.types.anything;
        internal = true;
        default = { };
      };
      mountOptions = lib.mkOption {
        type = lib.types.attrsOf (lib.types.listOf lib.types.str);
        internal = true;
        default = { };
      };
      firewall = {
        checkReversePath = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          internal = true;
          default = null;
        };
        extraReversePathFilterRules = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          internal = true;
          default = null;
        };
      };
    };

    enable = lib.mkEnableOption "Standalone Media Stack Module";

    cli = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "medinix CLI-Tool installieren (check/repair/status/vpn/secrets).";
      };
    };

    mover = {
      enable = lib.mkEnableOption "ondemand Tier-B→Tier-C Mover (write-batching to HDD during idle piggyback windows)";
      mode = lib.mkOption {
        type = lib.types.enum [
          "ondemand"
          "off"
        ];
        default = "ondemand";
        description = ''
          "ondemand": Mover läuft über den Piggyback-Ticker (nur bei Bedarf, kein HDD-Wake
          unterhalb von criticalFreeGb und keine parallelen Writes bei aktivem Jellyfin-Stream).
          "off": Mover komplett inaktiv.
        '';
      };
      minFreeGb = lib.mkOption {
        type = lib.types.int;
        default = 20;
        description = ''
          Freier Platz auf stagingDir (Tier-B/SSD) in GB unterhalb dessen der Mover
          auf ein Piggyback-Fenster (HDD bereits active/idle, keine Leselast) wartet.
        '';
      };
      criticalFreeGb = lib.mkOption {
        type = lib.types.int;
        default = 5;
        description = ''
          Kritische Untergrenze auf stagingDir (Tier-B/SSD) in GB: fällt der freie
          Platz darunter, darf der Mover die HDD fail-closed wecken (ENOSPC-Schutz).
          Muss strikt kleiner als minFreeGb sein.
        '';
      };
      idleReadThresholdKb = lib.mkOption {
        type = lib.types.int;
        default = 1024;
        description = ''
          Maximale Leseaktivität (KB seit letztem Tick) auf dem Archiv-Blockdevice,
          bei der die HDD noch als lese-inaktiv für das Piggyback-Fenster gilt.
          Schützt Jellyfin-Streams vor Head-Thrashing und Seek-Latenz.
        '';
      };
      piggybackInterval = lib.mkOption {
        type = lib.types.str;
        default = "5m";
        description = ''
          Monotones systemd-Timer-Intervall (OnUnitInactiveSec) zur Prüfung auf ein
          freies Piggyback-Fenster (0 HDD-Zugriffe solange SSD >= minFreeGb oder HDD schläft).
        '';
      };
      archiveDevice = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "/dev/disk/by-label/media-01";
        description = ''
          Optionaler expliziter Blockdevice-Pfad für die `hdparm -C`- und
          `/sys/block/<dev>/stat`-Prüfung. null = automatische Ableitung aus archiveDir.
        '';
      };
      minFileSize = lib.mkOption {
        type = lib.types.str;
        default = "100M";
        description = ''
          Mindestgröße für Videocontainer (find -size +...), die auf Tier-C (HDD)
          verschoben werden dürfen. Verhindert Winzdateien, Samples und Junk auf HDDs.
        '';
      };
      moveAudiobooks = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          Ob Audiobooks (*/audiobooks/*) vom Mover auf Tier-C (HDD) verschoben werden dürfen.
          Standard false: Audiobooks verbleiben auf dem SSD-Tier.
        '';
      };
      stagingDir = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = null;
        example = "/mnt/ssd/movies";
        description = ''
          Expliziter Quell-Pfad auf Tier-B (SSD), z. B. "/mnt/ssd/movies".
          Fail-Closed (null Default): darf NICHT direkt auf backends.hot oder
          storage.metadataDir zeigen (Poka-Yoke gegen versehentliches Verschieben von cache/).
        '';
      };
      archiveDir = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = null;
        example = "/mnt/hdd/movies";
        description = ''
          Expliziter physischer Ziel-Pfad auf Tier-C (HDD), z. B. "/mnt/hdd/movies".
          Fail-Closed (null Default): muss ein physischer Mount (kein MergerFS-Union-Pfad)
          sein und darf NICHT direkt auf backends.cold zeigen.
        '';
      };
    };
    pocketId = {
      enable = lib.mkEnableOption "Pocket ID OIDC Provider";
      package = mkPackageOption "pocket-id";
      encryptionKeyCredential = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          Pfad zum versiegelten systemd-Credential (systemd-creds-Blob, ADR-52)
          mit dem Pocket-ID ENCRYPTION_KEY (mindestens 16 Zeichen, ohne
          Trailing-Newline). Wird via LoadCredentialEncrypted geladen und als
          ENCRYPTION_KEY_FILE=%d/encryption-key bereitgestellt. Pflicht, sobald
          medinix.pocketId.enable = true ist (Pocket-ID v2 verweigert sonst den Start).
        '';
      };
    };
    usenet-confinement.enable = lib.mkEnableOption "Run Usenet stack (SABnzbd/Prowlarr) isolated under WireGuard VPN interface";

    maintenance = {
      recyclarr = {
        enable = lib.mkEnableOption "Recyclarr custom format synchronization";
        package = mkPackageOption "recyclarr";
        schedule = lib.mkOption {
          type = lib.types.str;
          default = "daily";
          description = "Systemd calendar interval for Recyclarr runs.";
        };
      };
      updateNotifier = {
        enable = lib.mkEnableOption "Daily check for mediNix-core updates (ntfy notify, NO auto-update)";
      };
      provisioning = {
        enable = lib.mkEnableOption "API-Provisioning (register SABnzbd/Prowlarr/Root-Folders in *arr)";
        force = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Ignoriert das provisioned-Flag und laeuft trotzdem (einmalig).";
        };
        enforce = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Wenn true, wird der Nix-Sollzustand bei jedem Start erzwungen (ueberschreibt GUI-Aenderungen). Default false = GUI hat Vorrang.";
        };
      };
      backup = {
        enable = lib.mkEnableOption "Restic-Backup mit DB-Safety (stoppt Dienste vor Backup)";
        repository = lib.mkOption {
          type = lib.types.str;
          default = "";
          description = "Restic repository (local path, sftp:, s3:, rclone:<remote>:, ...). Host-Config.";
        };
        passwordFile = lib.mkOption {
          type = lib.types.str;
          default = "";
          description = ''
            Legacy: plain filesystem path to the restic password file. Used only when
            passwordCredentialPath is null. For a new setup prefer passwordCredentialPath
            (systemd-creds, Fail-Closed) -- see ADR-57-classification.
          '';
        };
        passwordCredentialPath = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = ''
            Empfohlen: Pfad zu einem TPM-versiegelten Restic-Passwort-Credential,
            erzeugt via systemd-creds encrypt (z.B.
            tools/medinix-seal-secret.sh restic-password '<pw>'
            -> /var/lib/medinix/secrets/restic-password.encrypted). Wird via
            LoadCredentialEncrypted eingebunden, das Klartext-Passwort landet nie
            auf Platte. Wenn gesetzt, wird passwordFile ignoriert. Siehe ADR-57-classification.
          '';
        };
        schedule = lib.mkOption {
          type = lib.types.str;
          default = "02:00";
          description = "systemd OnCalendar for backup timer.";
        };
        checkDataSubset = lib.mkOption {
          type = lib.types.str;
          default = "5%";
          example = "10%";
          description = ''
            Anteil echter Datenblöcke, den `restic check` zusätzlich liest
            (Nachtrag G11, ADR-57-classification).

            `restic check` ohne diesen Parameter prüft nur Metadaten und
            Struktur. Ein Repository mit stimmigen Metadaten und unlesbaren
            Daten meldet „OK" — der Fehler fällt erst bei der Wiederherstellung
            auf. `--read-data-subset` liest echte Packs und erkennt stille
            Korruption (Bit-Rot, halb geschriebene Packs).

            Format (restic): `<n>%`, `<n>K|M|G|T` oder `<n>/<m>` (m-te Teilmenge
            der Pack-Dateien). Default 5 % = billig genug für wöchentlich,
            teuer genug, um Schäden in Wochen statt Jahren zu finden.
          '';
        };
        healthcheckUrl = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "https://hc-ping.com/00000000-0000-0000-0000-000000000000";
          description = ''
            Dead-Man-Switch (Nachtrag G7, ADR-57-classification): URL, die nach
            einem ERFOLGREICHEN lokalen Backup per POST/PUT gepingt wird.

            Warum: `restic` meldet Fehlschläge, aber nie Abwesenheit. Ein
            ausgefallener Timer (Unit disabled, Maschine tagelang aus, Timer
            verschluckt) bleibt sonst wochenlang unbemerkt — der Host hat dann
            kein Backup und meldet „alles grün".

            null (Default) = kein Ping. Der Endpunkt ist Host-Sache; mediNix
            schreibt keinen externen Dienst vor. Scheitert der Ping, bricht die
            Unit ab (Fail-Closed: der Wächter soll anschlagen, nicht schweigen).
          '';
        };
        offsite = {
          enable = lib.mkEnableOption ''
            Zweite Restic-Kopie (3-2-1: physisch/logisch getrenntes Ziel, z.B.
            Koofr-WebDAV via rclone oder eine zweite externe Platte). Laeuft per
            restic copy NACH einem erfolgreichen lokalen Backup -- kein zweiter
            Service-Stop noetig. ADR-57-classification.
          '';
          repository = lib.mkOption {
            type = lib.types.str;
            default = "";
            description = ''
              Zweites Restic-Repository. Host-Config.

              `restic` spricht alle Ziele nativ — es ist KEIN eigenes Modul und
              kein Zusatz-Daemon noetig. Beispiele:

              - `s3:https://garage.example.lan:3900/mediNix-backup` — selbstgehostetes
                S3 (Garage, MinIO). Garage laeuft auf einem ZWEITEN Host; ein
                S3-Server auf demselben Blech waere keine zweite Kopie.
              - `rclone:koofr:mediNix-backup` — WebDAV/Koofr via rclone.
              - `/mnt/external/restic` — zweite externe Platte.

              Fuer `s3:` kommen die Zugangsdaten (AWS_ACCESS_KEY_ID /
              AWS_SECRET_ACCESS_KEY) als eigenes Credential hinzu — niemals als
              Datei neben dem Repository-Passwort ablegen, sondern ueber
              `LoadCredentialEncrypted` (ADR-52/ADR-57).
            '';
          };
          passwordFile = lib.mkOption {
            type = lib.types.str;
            default = "";
            description = "Legacy: siehe maintenance.backup.passwordFile, gilt fuer das Offsite-Repo.";
          };
          passwordCredentialPath = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Empfohlen: siehe maintenance.backup.passwordCredentialPath, gilt fuer das Offsite-Repo.";
          };
          rcloneConfigFile = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "rclone.conf, falls offsite.repository mit rclone: beginnt (z.B. Koofr WebDAV remote).";
          };
          provider = lib.mkOption {
            type = lib.types.str;
            default = "";
            description = ''
              Offsite-Anbieter als freier Bezeichner (z.B. scaleway, b2, r2).
              Der konkrete Default und Endpoint stehen im Host-Profil, nicht im
              Core (#91); der Core erzwingt keinen Anbieter.
            '';
          };
          objectLock = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Object Lock am Offsite-Bucket ist Pflicht (fail-closed, #91).";
          };
          encryption = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Verschluesselte Offsite-Ablage (restic-Repo mit Passwort) ist Pflicht (#91).";
          };
          objectLockRetentionDays = lib.mkOption {
            type = lib.types.int;
            default = 30;
            description = "Object-Lock-Aufbewahrung in Tagen (muss positiv sein).";
          };
          costCapEur = lib.mkOption {
            type = lib.types.int;
            default = 5;
            description = "Harter Kosten-Deckel fuer den Offsite-Speicher in EUR/Monat.";
          };
          maxStorageGb = lib.mkOption {
            type = lib.types.int;
            default = 10;
            description = "Groessen-Richtwert fuer den Offsite-Speicher in GB; ueber 10 GB nur Warnung, kein Abbruch (#91).";
          };
        };
      };
      sqliteOptimize = {
        enable = lib.mkEnableOption "Periodisches SQLite optimize/ANALYZE für Arr/SABnzbd/Jellyfin";
        schedule = lib.mkOption {
          type = lib.types.str;
          default = "04:00";
          description = "systemd OnCalendar for heavy TRUNCATE timer (default: 04:00).";
        };
        services = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "sonarr"
            "radarr"
            "prowlarr"
            "lidarr"
            "readarr"
            "sabnzbd"
            "jellyfin"
          ];
          description = "SQLite-Nutzer deren DBs optimiert werden (Registry-Namen).";
        };
      };
      orphanCleanup = {
        enable = lib.mkEnableOption "Orphan/Incomplete Cleanup (SABnzbd incomplete + verwaiste Fragmente)";
        schedule = lib.mkOption {
          type = lib.types.str;
          default = "daily";
          description = "systemd OnCalendar for cleanup timer (default: daily).";
        };
        minAgeDays = lib.mkOption {
          type = lib.types.int;
          default = 7;
          description = "Mindestalter (Tage) bevor incomplete/Fragmente gelöscht werden.";
        };
      };
      adminTriggers = {
        enable = lib.mkEnableOption "Admin-Trigger-Units (CLI-only: rebuild / GC) statt Web-Panel und NOPASSWD-sudo";
        flakeDir = lib.mkOption {
          type = lib.types.str;
          default = "/etc/nixos";
          description = "Verzeichnis des Flakes, auf dem rebuild laeuft. Host-Config.";
        };
        flakeAttr = lib.mkOption {
          type = lib.types.str;
          default = "mediNix";
          description = "Flake-Attribut (nixosConfigurations.<attr>) fuer den rebuild.";
        };
        gcOlderThan = lib.mkOption {
          type = lib.types.str;
          default = "14d";
          description = ''
            Aufbewahrungsfenster fuer `nix-collect-garbage --delete-older-than`.
            Bewusst KEIN blindes `-d`: das loescht alle Generationen ausser der
            aktuellen und nimmt jedem Rollback die Grundlage (ADR-50).
          '';
        };
      };
    };

    authProxyPresent = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        true = ein echter Forward-Auth-Proxy (oauth2-proxy, ADR-51)
        lauscht auf ingress.auth.forwardAuthUpstream. Dann
        AUTH__METHOD=External für *arr (nur bei tatsächlich publicer
        vHost-Exposure, siehe F2). false = Forms-Auth.
        Pocket-ID ist KEIN Forward-Auth-Proxy (reiner OIDC-OP, F5) und darf
        NICHT als Upstream eingetragen werden. NIEMALS true ohne echten
        Proxy (Fail-Open-Risk).
      '';
    };

    # --- Chameleon Ingress ---
    ingress = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable Caddy ingress mapping (reverse proxying).";
      };
      splitHorizon = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          true (Default): Blocky (515) liefert explizite Split-DNS-Records fuer
          alle aktiven Dienste (<name>.lan, <name>.<domain>, Aliasse) auf die
          LAN-IP. Cloudflare (513) veroeffentlicht immer nur explizite
          WAN-Records (wanAllowed) plus den wan-DDNS-Anker.
          false: Blocky liefert KEINE generierten Service-Records mehr (nur
          lokale `blocky.localRecords`); die LAN-Namen muessen dann ueber
          Router-DNS/hosts-Dateien des Hosts aufgeloest werden. Der Core
          erzeugt nie einen oeffentlichen Wildcard-CNAME als Fallback.
        '';
      };
      trustedCidrs = lib.mkOption {
        # RT-7: values are interpolated verbatim into the Caddyfile
        # `remote_ip` matcher — unvalidated strings could inject Caddyfile
        # syntax. CIDR charset only (IPv4 + IPv6), like F9 did for paths.
        # Prefix ohne fuehrende Null und >= 1 (`[1-9][0-9]{0,2}`): damit sind
        # `/0` und `/08` schon hier ein Eval-Fehler statt erst in Caddy.
        # Die Prefix-GRENZEN (v4 >= /8, v6 >= /7) prueft 511 — ein zu weites
        # ein /1 haette sonst `lanAbort` halb IPv4 geoeffnet.
        # Ref: Review 2026-10-17, Finding 4.
        type = lib.types.listOf (lib.types.strMatching "^[0-9A-Fa-f:.]+/([1-9][0-9]{0,2})$");
        default = [ ];
        example = [
          "192.0.2.0/24"
          "fd42:1234:5678::/64"
        ];
        description = ''
          Trust boundary: only these CIDRs may reach internal vhosts and the
          `.local` sites. Deliberately has NO broad default (10/8, 192.168/16,
          CGNAT) — set your real LAN CIDR(s). Enabling any vhost with an empty
          trustedCidrs is a build error (fail-closed, no implicit LAN trust).
        '';
      };
      vhosts = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              accessGroup = lib.mkOption {
                type = lib.types.nullOr (
                  lib.types.enum [
                    "stream"
                    "internal"
                    "public"
                    "idp"
                    "none"
                  ]
                );
                default = null;
                description = ''
                  Override the manifest's `accessGroup` for this vhost.
                  `null` (default) = the manifest decides. Resolved by
                  `5-medinix-core/lib/ingress-access.nix` (511, 513, 515, 518).
                '';
              };
              customConfig = lib.mkOption {
                type = lib.types.lines;
                default = "";
              };
              allowUnauthenticated = lib.mkOption {
                # nullOr (wie `accessGroup` und `landing`): `null` (default) =
                # das Manifest entscheidet, `true`/`false` am Vhost GEWINNT.
                # Vorher war es `bool` mit Default false und wurde per ODER mit
                # dem Manifest verknuepft — eine Manifest-Ack konnte so vom Host
                # NICHT widerrufen werden (`false` war ein No-op). Das lief in
                # die falsche Richtung: eine verlorene Ack bricht den Build
                # (sicher), eine geerbte oeffnete still. Ref: Review 2026-10-17.
                type = lib.types.nullOr lib.types.bool;
                default = null;
                description = ''
                  Explicitly acknowledge an intentionally unauthenticated public
                  vhost. Without it, `accessGroup = "public"` while
                  ingress.auth.mode != "forward-auth" is a build error. A public
                  vhost carrying `unauthenticatedPaths` requires a separate
                  `acknowledgePathBypass = true` (or this full ack).

                  `null` (default) = the manifest's `allowUnauthenticated`
                  decides. `true`/`false` set here wins over the manifest —
                  `false` therefore actively REVOKES a manifest ack (and the
                  build fails loudly if the vhost is still public).
                '';
              };
              unauthenticatedPaths = lib.mkOption {
                # Caddy path matchers must start with `/` and a whitespace would
                # split into MULTIPLE matchers (silently widening the bypass).
                # Quotes/braces would break Caddy tokenization.
                type = lib.types.listOf (lib.types.strMatching "^/[^ \t\"{}]*$");
                default = [ ];
                description = ''
                  Paths exempt from forward_auth (Caddy `@needAuth not path …`).
                  This is an AUTHENTICATION BYPASS list — the name is deliberate.
                  Each entry must start with `/`, use `*` for prefixes, and carry
                  no whitespace/quotes/braces. Merged with the global option.
                  On a `public` vhost this additionally requires
                  `acknowledgePathBypass = true` (or `allowUnauthenticated = true`).
                '';
              };
              acknowledgePathBypass = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = ''
                  Explicit acknowledgement for `unauthenticatedPaths` on a
                  `public` vhost. Without it a public vhost carrying bypass
                  paths is a build error. Unlike `allowUnauthenticated`, this
                  keeps `forward_auth` active for every path not listed in
                  `unauthenticatedPaths`.
                '';
              };
              landing = lib.mkOption {
                type = lib.types.nullOr lib.types.bool;
                default = null;
                description = ''
                  Override the manifest's `ui.showOnLanding` for this vhost.
                  `null` (default) = the manifest decides. 518 reads this.
                '';
              };
              iconId = lib.mkOption {
                type = lib.types.str;
                default = "";
                description = ''
                  Sprite id in `5-medinix-core/50-foundation/icons.svg` for the 518 tile. Empty
                  (default) = the manifest's `ui.icon`, else the service name.
                '';
              };
              iconSvg = lib.mkOption {
                type = lib.types.lines;
                default = "";
                description = ''
                  Inline SVG for the 518 tile; wins over the sprite when set.
                '';
              };
            };
          }
        );
        default = { };
        description = "Per-service Caddy vhost configuration.";
      };
      guardrails = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Build-time assertions (519) that keep the ingress on the mediNix path:
            no nginx/httpd/iptables; the firewall stays on. fail2ban is BLOCKED
            too — since 2026-10-15 CrowdSec (516) is implemented and is the
            single edge bouncer (519 RT-3 aufgeloest). This text said the
            opposite ("fail2ban is NOT blocked, 516 is planned") until the
            review of 2026-10-17.
            Disable to opt out of the opinionated defaults entirely.
          '';
        };
        allow = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          example = [ "nginx" ];
          description = ''
            Names exempted from the 519 guardrails (e.g. "nginx"). Each entry
            silences exactly one assertion — the escape hatch the message points to.
          '';
        };
      };
      mode = lib.mkOption {
        type = lib.types.enum [
          "auto"
          "global"
          "standalone"
        ];
        default = "auto";
        description = ''
          auto: Hook into global caddy if config.services.caddy.enable, else standalone.
          global: Force injection into global Caddy. In this mode 511 becomes the
            owner of that instance: it writes `services.caddy.globalConfig`
            (`admin unix//run/caddy/admin.sock` + `auto_https off`, because TLS is
            issued by 514/ACME), renders all vhosts into it and accompanies the
            unit (OOMScoreAdjust/RuntimeDirectory, both mkDefault). A host that
            serves its OWN sites from the same global Caddy loses auto-HTTPS for
            them - use `standalone` if the global Caddy must stay untouched.
            Review 2026-10-17, Finding 7.
          standalone: Force standalone caddy-media on port 80/443.
        '';
      };
      tls = {
        mode = lib.mkOption {
          type = lib.types.enum [
            "off"
            "internal"
            "custom"
          ];
          default = "off";
          description = ''
            off: HTTP :80 only — unless tls.acmeHost is set, which always enables
            HTTPS with the Lego wildcard (514). Caddy never issues certificates.
            internal: HTTP :80 + HTTPS :443 (Caddy internal CA, devices must trust it).
            custom: HTTPS :443 with certFile + keyFile.
          '';
        };
        certFile = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "/var/lib/acme/example.com/cert.pem";
        };
        keyFile = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "/var/lib/acme/example.com/key.pem";
        };
        # TLS via security.acme (Lego, DNS-01 via Cloudflare) — flake-managed.
        # 514-acme.nix konfiguriert security.acme wenn acmeHost != null.
        acmeHost = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "example.com";
          description = ''
            Hostname for the security.acme certificate (apex + wildcard *.acmeHost).
            When set: 514 issues via Lego DNS-01 (Cloudflare); 511 attaches
            fullchain.pem + key.pem to every https://{name}.{domain} vHost — including
            LAN-only services (internal abort). This is the HTTPS-on-LAN path.
            Let's Encrypt cannot sign .local; http://{name}.local stays HTTP.
            Requires ingress.tls.acmeCredential (its own token, Lego DNS-01).
          '';
        };
        # Dedizierter ACME-Token (Lego), unabhaengig vom DDNS-Token.
        acmeCredential = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "/var/lib/credstore.encrypted/cf-acme-token.cred";
          description = ''
            TPM-sealed .cred for the Cloudflare token used by Lego (ACME DNS-01)
            ONLY — loaded into acme-<acmeHost>.service via LoadCredentialEncrypted.
            Content format: CF_DNS_API_TOKEN=<token>
            Required when ingress.tls.acmeHost is set. Must be a DIFFERENT token
            than dns.ddns.cloudflareTokenCredential. Scope: Zone:DNS:Edit on
            exactly the acme zone (TXT _acme-challenge).
          '';
        };
      };
      auth = {
        mode = lib.mkOption {
          type = lib.types.enum [
            "none"
            "forward-auth"
          ];
          default = "none";
        };
        forwardAuthUpstream = lib.mkOption {
          # RT-7: the upstream is interpolated into `forward_auth …` —
          # whitespace/braces/quotes would inject Caddyfile syntax.
          # http(s) upstreams and unix sockets only (empty = unset).
          # Note: `]` must be first and `-` last inside the bracket expression
          # (POSIX ERE) — escaping them (`\[`/`\]`) broke valid URLs.
          type = lib.types.strMatching "^(|https?://[]A-Za-z0-9._~:/@[-]+|unix//[A-Za-z0-9._/-]+)$";
          default = "";
          example = "http://127.0.0.1:5170";
        };
        forwardAuthUri = lib.mkOption {
          type = lib.types.str;
          default = "/oauth2/auth";
        };
        unauthenticatedPaths = lib.mkOption {
          type = lib.types.listOf (lib.types.strMatching "^/[^ \t\"{}]*$");
          default = [ ];
          example = [
            "/metrics"
            "/health"
          ];
          description = ''
            Global authentication-bypass list, merged into every vhost's
            unauthenticatedPaths. Prefer the per-vhost option. Any path listed
            here is reachable WITHOUT forward_auth. Entries must start with `/`,
            use `*` for prefixes, and carry no whitespace/quotes/braces.
          '';
        };
      };
      landing = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Family icon page built by 518 from stream/public vhosts.
            511 serves it in two places:
              - http://dashboard.lan   (LAN, CIDR abort via trustedCidrs)
              - https://{domain}       (WAN apex, TLS, no CIDR abort) - only with
                `wanPublic = true` (default false, review 2026-10-17 Finding 10)
            `.local` is NOT served by Caddy: 515 only publishes an mDNS A record
            ({name}.local). This text claimed "https://{domain} (LAN-only abort)
            and http://home.local" until the review of 2026-10-17.
          '';
        };
        wanPublic = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Also render the landing page at the WAN apex https://{domain}.
            Default false: the apex is nobody's service and would be an
            unauthenticated, unaborted index of every stream/public vhost
            (Review 2026-10-17, Finding 10). With false the apex is simply not
            served - no redirect, nothing to discover. The LAN landing
            (http://dashboard.lan, CIDR abort via trustedCidrs) is unaffected.
          '';
        };
        root = lib.mkOption {
          type = lib.types.nullOr lib.types.path;
          default = null;
          internal = true;
          description = "Nix store path with index.html; set by 518-landingpage.nix.";
        };
        lanRoot = lib.mkOption {
          type = lib.types.nullOr lib.types.path;
          default = null;
          internal = true;
          description = "Nix store path with internal index.html for dashboard.lan; set by 518-landingpage.nix.";
        };
      };
      streamAck = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        example = [ "jellyfin" ];
        description = ''
          Services that may run with `accessGroup = "stream"` although their
          manifest entry declares something else. `stream` is WAN-visible
          without ingress authentication (the app is expected to log in), so a
          deviation from the declared intent needs explicit acknowledgement
          (Review 2026-10-17, Finding 20). Services that already declare
          `stream` in the manifest need no entry.
        '';
      };
    };

    # --- Security (guardrails) ---
    security = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable mediNix security guardrails (assertions, no-password-auth).";
      };
      bindGuard = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Opt-in Fremdbind-Schutz (593, Issue #12, Entscheidung
            2026-12-18): installiert ein globales systemd-Drop-in mit
            SocketBindDeny fuer die exakten Ports der aktiven
            TCP-Manifest-Dienste, damit fremde System-Units diese Ports
            nicht vor dem mediNix-Dienst binden koennen (EADDRINUSE).
            mediNix-Units mit passender SocketBindAllow-Regel bleiben
            erlaubt. Default false = keine Aenderung; der Host
            entscheidet (Publish-Don't-Apply).
          '';
        };
      };
      agentGuard = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Opt-in disko-Wrapper (594, Issue #48): blockiert destruktive
            disko-Aufrufe ohne --dry-run, solange MEDINIX_ALLOW_DISKO_DESTROY
            nicht auf 1 gesetzt ist. Default false = keine Aenderung.
          '';
        };
      };
      loginKeys = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        example = [ "ssh-ed25519 <base64> admin@host" ];
        description = ''
          SSH-Public-Keys fuer den Root-Login. Die Engine erzwingt
          `users.mutableUsers = lib.mkDefault false`; ohne ein privilegiertes
          Konto (root ODER wheel) mit Passwort/Key bricht die nixpkgs-Assertion
          den Build ab - fail-closed, kein Lockout. Der Host liefert die Keys
          (Publish-Don't-Apply, ADR-0003 §1), siehe docs/ADMIN-HANDOFF.md.
          Hosts, die Benutzer lokal pflegen, koennen stattdessen
          `users.mutableUsers = true;` setzen (ueberschreibt den mkDefault).
        '';
      };
      emergencyUser = {
        enable = lib.mkEnableOption "media-admin emergency user (restricted sudo)";
        sshKeys = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "SSH public keys for media-admin user.";
        };
        allowedServices = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          example = [
            "caddy-media"
            "pocket-id"
          ];
          description = ''
            EXACT units media-admin may `systemctl restart`. Deliberately NOT
            "all registry services": the privileged surface is explicit and
            reviewable, and does not grow when the registry grows. Must be
            non-empty when enable = true; every entry must exist in the
            registry (otherwise a build error).
          '';
        };
      };
      backupSsh = {
        enable = lib.mkEnableOption "read-only backup SSH user (rsync pull of State-Dirs)";
        sshKeys = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "SSH public keys for backup user.";
        };
      };
    };

    knownStateDirs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Auto-generated list of all state directories for orphan detection";
    };

    # ABSICHT (ADR-040/L-046): Exporter-Units mit eigener Identitaet
    # (uid = gid). Die Engine leitet daraus die Konten ab; Module wie 585
    # schreiben damit keine users.* mehr, waehrend sie das Manifest lesen
    # (Fixpunkt-Kreuz war die Ursache der Eval-Rekursion).
    exporters = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options.num = lib.mkOption { type = lib.types.int; };
        }
      );
      default = { };
      internal = true;
      description = "Absicht: Exporter-Units mit eigener Identitaet (uid = gid = 8000 + num); die Engine leitet die Konten ueber framework.deriveExporter ab.";
    };

    factoryUnits = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            uid = lib.mkOption { type = lib.types.int; };
            stateDir = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "StateDirectory des Units oder null fuer stateless Units (z. B. Exporters).";
            };
          };
        }
      );
      default = { };
      internal = true;
      description = ''
        Units actually created by 5-medinix-core/lib/service-factory.nix, keyed by the real unit
        name. The ADR-50 guardrail (591) verifies these — not the registry
        names, which would wrongly assume unit name == registry key (the
        standalone reverse proxy is `caddy-media`, not `caddy`).
      '';
    };
    # --- Observability (Notifications) ---
    observability = {
      alertUnit = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = "alert-ntfy@%p.service";
        description = ''
          systemd-Unit fuer OnFailure der Service-Factory (Alarmierungskanal).
          null = kein generisches OnFailure; Host kann eine eigene Unit setzen.
        '';
      };
      central = {
        enable = lib.mkEnableOption ''
          Zentrale Observability-Dienste (VictoriaLogs/VictoriaMetrics, Gatus,
          ntfy, Overlook) ohne Medien-Stack betreiben (z. B. fuer die
          observer-Rolle). Die einzelnen Dienste bleiben opt-in.
        '';
        active = lib.mkOption {
          type = lib.types.bool;
          readOnly = true;
          default =
            config.medinix.observability.central.enable
            || (
              config.medinix.enable
              && !(config.medinix.role == "server" && config.medinix.cluster.collectorHost != "")
            );
          description = ''
            Effektiver Schalter der zentralen Observability-Dienste.
            Bestehendes Verhalten bleibt erhalten: Auf der Server-Rolle mit
            `medinix.enable = true` ist der Collector lokal aktiv, solange kein
            externer `medinix.cluster.collectorHost` konfiguriert ist. Die
            observer-Rolle aktiviert ihn ueber `central.enable`.
          '';
        };
      };
      tier = lib.mkOption {
        type = lib.types.enum [
          "lite"
          "standard"
          "full"
        ];
        default = "full";
        description = ''
          Leistungsstufe der zentralen Observability:
          - lite:     kleine Hosts (z. B. 1 vCPU / 1 GB), kurze Retention,
                       laengeres Scrape-Intervall, kein Overlook;
          - standard: mittlere Instanz, laengere Retention, Overlook erlaubt;
          - full:     unveraenderter Vollausbau (Default, rueckwaertskompatibel).
        '';
      };
      ntfy = {
        enable = lib.mkEnableOption "ntfy.sh push notifications for Arr stack + Jellyfin";
        baseUrl = lib.mkOption {
          type = lib.types.str;
          default = "https://ntfy.sh";
          description = ''
            ntfy server URL. Default ntfy.sh (free, no self-host) oder
            self-hosted (native ntfy-Unit auf Port 5810, caddyClass=public).
          '';
        };
        topic = lib.mkOption {
          type = lib.types.str;
          default = "mediNix";
          description = "ntfy topic name for mediNix notifications.";
        };
      };
      crowdsec = {
        enable = lib.mkEnableOption "CrowdSec native WAF/IPS agent (no Docker)";
        enrollKeyFile = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = ''
            Path to CrowdSec enrollment token file (LoadCredentialEncrypted).
            Wenn null: lokaler Standalone-Modus (kein Central-Sync).
          '';
        };
      };
      runtimeGuard = lib.mkEnableOption "Stündlicher Runtime-Check (nftables/0.0.0.0-bind/VPN-Interface) via ntfy";
      driftDetection = lib.mkEnableOption "Ereignisgesteuerte Pruefung (Boot/Systemwechsel/PathChanged): State-Dir-Permissions + Tier-Mounts via ntfy";
      postBootWatchdog = lib.mkEnableOption "Einmalig 180s nach Boot: failed Services neustarten via ntfy";
    };

    # --- DNS ---
    dns = {
      mode = lib.mkOption {
        type = lib.types.enum [
          "host"
          "standalone"
        ];
        default = "host";
        description = ''
          host: Modul liefert nur Tier-Listen + vHost-Namen. DDNS/ACME macht Host.
          standalone: 513 haelt den Anker wan (WAN-IP) und legt ausschliesslich
          explizite CNAMEs fuer die WAN-Allowlist (wanAllowed) an; kein
          Wildcard- oder Apex-CNAME. lan (LAN-IP) wird nie oeffentlich
          veroeffentlicht (publishLanRecord nur Legacy).
        '';
      };
      hostnames = lib.mkOption {
        # RT-7: aliases become Caddy site addresses ({alias}.{domain});
        # single DNS label only — no whitespace/braces/quotes.
        type = lib.types.attrsOf (lib.types.strMatching "^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$");
        default = { };
        example = {
          jellyfin = "media";
        };
        description = ''
          Extra public hostname for a registry service. 511 serves the same
          template on {alias}.{domain}; 513 prunes leftover CNAMEs for both names.
          Example: jellyfin = "media" → https://media.example.com
        '';
      };
      ddns = {
        enable = lib.mkEnableOption "Eigener dynamischer DNS-Sync (standalone only)";
        zone = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "example.com";
          description = ''
            Cloudflare-Zone (nur API-/Prune-Ziel, ADR-5130 — von ihr wird
            NIEMALS ein Service-Hostname abgeleitet). RT-8 Wildcard-Lücke:
            513 legt nur *.zone an; Wildcards matchen genau EINE Label-Ebene.
            Ist medinix.domain ein Subdomain der Zone (z.B. home.example.com
            bei zone example.com), sind {service}.{domain} DNS-seitig NICHT
            vom Wildcard gedeckt — Split-DNS bleibt host-seitig (ADR-5115)
            oder zone == domain setzen.
          '';
        };
        interval = lib.mkOption {
          type = lib.types.str;
          default = "5m";
        };
        dryRun = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            513 liest und plant nur (deletes/patches/posts), schreibt aber
            nichts zu Cloudflare und gibt den Plan ins Journal aus (#32).
            Pro Lauf auch per DDNS_DRY_RUN=1 in der Unit-Umgebung
            ueberschreibbar. Default false = normaler Sync.
          '';
        };
        # Cloudflare token for DDNS (513) — TPM-cred workflow. NOT for ACME.
        cloudflareTokenCredential = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = ''
            Path to the TPM-sealed .cred for the Cloudflare API token used by
            513 DDNS ONLY (records + prune). Required when DDNS is enabled.
            Must be a DIFFERENT token than ingress.tls.acmeCredential.
            Scope: Zone:DNS:Edit + Zone:Read (for the zone lookup) on
            exactly the DDNS zone, no other zones. A token-verify preflight
            is deliberately not used: it proves only that the token is
            active, not its DNS scope, and account tokens need a different
            verify endpoint (#32).
          '';
        };
        tokenFile = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "/run/secrets/cloudflare_ddns_token";
        };
        publishLanRecord = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            RT-4: publiziert lan.{zone} als öffentlichen A-Record mit der
            privaten RFC1918-Adresse. Default false — interne Adressen gehören
            nicht ins öffentliche DNS (pure Recon-Hilfe für Angreifer, kein
            externer Nutzen; Split-DNS ist host-seitig, ADR-5115). Beim
            Default räumt 513 zusätzlich übrig gebliebene lan-Records aktiv ab
            (self-healing). true = Legacy-Verhalten für bestehende Setups.
          '';
        };
        reconnect = {
          time = lib.mkOption {
            type = lib.types.str;
            default = "*-*-* 05:00:00 Europe/Berlin";
            description = "systemd OnCalendar Zeitangabe für die tägliche Zwangstrennung (inkl. Zeitzone).";
          };
        };
        wanIp = {
          routerIp = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Optionale LAN-IP des Routers (null = Default-Gateway-Erkennung oder SPEEDPORT_HOST).";
          };
          provider = lib.mkOption {
            type = lib.types.enum [
              "host"
              "external"
              "command"
              "speedport"
            ];
            default = "external";
            description = ''
              WAN-IP provider:
              - host:     default gateway (runtime) — placeholder, returns router IP until speedport provider is wired (T-26)
              - external: ifconfig.me / api.ipify.org (current default until T-26)
              - command:  custom shell command (must set WAN_IP)
            '';
          };
          command = lib.mkOption {
            type = lib.types.nullOr lib.types.lines;
            default = null;
            description = "Custom shell command, only when provider = command. Must set WAN_IP.";
          };
          verify = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = ''
              Gegenprobe der vom Router/Adapter gemeldeten WAN-IP gegen einen
              unabhaengigen Beobachter (ifconfig.me, api.ipify.org), bevor
              Cloudflare beschrieben wird. Faengt stilles IP-Drift ab: ein
              veralteter Router-Cache wuerde sonst einen falschen A-Record
              schreiben, ohne dass irgendetwas fehlschlaegt.

              Ist kein Beobachter erreichbar, wird nur gewarnt — ein
              Netzproblem blockiert den Sync nicht. Bei Abweichung bricht der
              Lauf ab (OnFailure -> ntfy); der naechste Intervall versucht es
              erneut. Abschaltbar, wenn der Host bewusst ohne Egress laeuft.
            '';
          };
          speedportPasswordCredential = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Pfad zum TPM-versiegelten Speedport-Passwort (.cred) für speedport-api.";
          };
          speedportPasswordFile = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "VERBOTEN (Legacy): Klartext-Fallback. Wird von 521 abgelehnt; nutze speedportPasswordCredential.";
          };
        };
      };
    };

    # --- Declarative Ports (SSoT: jedes Dienstmodul deklariert seinen eigenen Port) ---
    ports = { };

    # --- Hardware ---
    hardware = {
      ramGB = lib.mkOption {
        type = lib.types.int;
        default = 16;
      };
      accel = lib.mkOption {
        type = lib.types.enum [
          "auto"
          "intel"
          "intel-legacy"
          "intel-modern"
          "amd"
          "nvidia"
          "vaapi"
          "none"
        ];
        default = "auto";
        description = ''
          Hardwarebeschleunigung für Transkodierung. Eine Angabe → DeviceAllow,
          Pakete, Gruppen, ffmpeg-Methode und Umgebungsvariablen
          (5-medinix-core/lib/gpu.nix, fuenf Zustaende).

          "auto"         leitet den Zustand rein deklarativ aus der Host-Config
                         ab (services.xserver.videoDrivers, hardware.nvidia.*,
                         hardware.graphics.extraPackages).
          "intel-legacy" Intel Gen 9…11 (intel-compute-runtime-legacy1)
          "intel-modern" Intel Gen 12+ (intel-compute-runtime)
          "amd"          Mesa/VAAPI + ROCm-OpenCL
          "nvidia"       NVENC/NVDEC
          "none"         Software-Transkodierung

          Altwerte bleiben gültig: "intel" = "intel-modern", "vaapi" = "amd".
        '';
      };
      renderDevice = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "/dev/dri/renderD129";
      };
    };

    locale = {
      language = lib.mkOption {
        type = lib.types.str;
        default = "de";
      };
      default = lib.mkOption {
        type = lib.types.str;
        default = "de_DE.UTF-8";
      };
    };

    storage = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
      };
      mode = lib.mkOption {
        type = lib.types.enum [
          "single-disk"
          "tiered"
        ];
        default = if cfg.storage.backends != { } then "tiered" else "single-disk";
        description = ''
          Zentraler Betriebsmodus fuer die Speicherarchitektur (ADR-57):
          - 'single-disk': Einfachmodus. Alles (State, Metadaten, Medien) laeuft logisch
            getrennt in Unterordnern auf einer einzigen Platte (backends = {}).
          - 'tiered': Mehrstufiger Modus (Dual-SSD/NVMe + HDD JBOD).
            Erfordert strikt backends.hot (Scratch/MediaCover) und backends.cold (Library).
        '';
      };
      mediaRoot = lib.mkOption {
        type = lib.types.path;
        default = "/data";
        description = "Base directory for media storage downloads/library.";
      };
      downloadDir = lib.mkOption {
        type = lib.types.path;
        default = "/var/cache/downloads";
        description = "Schnelles SSD-Download-Verzeichnis (strikt getrennt von mediaRoot).";
      };
      metadataDir = lib.mkOption {
        type = lib.types.path;
        default =
          if cfg.storage.backends ? hot then
            cfg.storage.backends.hot + "/cache"
          else
            "/var/lib/media-metadata";
        description = "Base directory for heavy metadata artwork stores.";
      };
      offloadMediaCover = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Offload MediaCover image caches from /var/lib/{arr}/MediaCover to storage.metadataDir via systemd BindPaths.
          Enforces 'State != Cache' principle to keep backups of /var/lib minimal and prevent SSD wear.
        '';
      };
      backends = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = { };
        example = {
          hot = "/mnt/ssd";
          cold = "/mnt/hdd";
        };
        description = ''
          Storage-Backends für das 3-Tier-Modell (ADR-57):
          - Tier 1 (NVMe State): OS, /var/lib, SQLite WAL, storage.metadataDir (0 HDD-Wakes)
          - Tier 2 (SATA SSD Scratch): downloadDir (SABnzbd PAR2/Unpack) + hot Staging
          - Tier 3 (SATA HDD JBOD Library): große MKVs + statische Audiobooks (XFS, noatime, nofail)
          Leer ({}, Default) = Simple-Modus: nur mediaRoot, keine Tiers.
          Exakt { hot; cold; } = Tiered-Modus (Poka-Yoke-Assertion in 570-storage.nix).
          Host-Pflicht: Physische Mounts (fileSystems."/mnt/ssd" etc.) im Host anlegen.
        '';
      };
    };

    diskHealth = {
      enable = lib.mkEnableOption "SMART disk health monitoring via smartd with standby preservation";
      devices = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ "DEVICESCAN" ];
        example = [ "/dev/disk/by-uuid/<UUID>" ];
        description = ''
          Disks for smartd to monitor. Defaults to DEVICESCAN.
          To target specific mechanical HDDs or avoid scanning virtual/SSD devices,
          specify persistent /dev/disk/by-id/ or /dev/disk/by-label/ device paths.
        '';
      };
      spindownPreservation = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Append '-n standby,q' to smartd checks.
          Ensures smartd NEVER wakes up spun-down mechanical hard drives from standby.
        '';
      };
      notifyNtfy = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Send SMART failure alerts to internal ntfy (port 5810).";
      };
      spindownDelayMinutes = lib.mkOption {
        type = lib.types.ints.between 0 330;
        default = 120;
        description = ''
          ATA standby spindown delay in minutes applied to rotational disks via hdparm -S.
          Default 120 minutes (hdparm -S 244). 0 disables setting spindown timeout.
        '';
      };
      powerLogging = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Enable silent ATA standby/active transition logging to journald
          (SYSLOG_IDENTIFIER=medinix-disk-power) using hdparm -C (0 spin-ups).
        '';
      };
      powerCheckInterval = lib.mkOption {
        type = lib.types.str;
        default = "60s";
        description = "Monotonic systemd timer interval for silent power-state checks.";
      };
    };

    onDemand = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
      };
      internalOffset = lib.mkOption {
        type = lib.types.int;
        default = 1000;
      };
      idleTimeoutSec = lib.mkOption {
        type = lib.types.int;
        default = 900;
      };
    };

    vpn = {
      enable = lib.mkEnableOption "Flake-managed WireGuard VPN (mediNix erstellt das Interface selbst)";

      interface = lib.mkOption {
        type = lib.types.str;
        default = "";
        example = "wg0";
        description = ''
          Effektiver Interface-Name (für Killswitch + Confinement).
          Wenn vpn.enable = true && vpn.useExistingInterface = false:
            → wird automatisch auf vpn.interfaceName gesetzt (via 526-vpn-interface.nix).
          Wenn vpn.useExistingInterface = true:
            → muss manuell auf das Host-Interface gesetzt werden (Legacy-Modus).
          Leer (default) = kein confinement, auch wenn usenet-confinement.enable.
        '';
      };

      interfaceName = lib.mkOption {
        type = lib.types.str;
        default = "wg-medinix";
        description = "Name des WireGuard-Interfaces das mediNix selbst anlegt (vpn.enable = true). Wird als networking.wireguard.interfaces.<interfaceName> registriert.";
      };

      address = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        example = [ "192.0.2.1/32" ];
        description = "IP-Adressen (CIDR) des WireGuard-Interfaces.";
      };

      listenPort = lib.mkOption {
        type = lib.types.nullOr lib.types.port;
        default = null;
        example = 38417;
        description = ''
          Fester UDP-Listenport des WireGuard-Interfaces.

          null (Default) = das Interface bekommt KEINEN ListenPort, der Kernel
          vergibt bei jedem Start einen zufaelligen Port. Das ist fuer den
          Betrieb unkritisch, macht aber jede Firewall-Regel auf einen
          konkreten Port wertlos: nach dem naechsten Reboot lauscht der Tunnel
          woanders, und eine Regel `udp dport 38417` greift ins Leere.

          Sobald eine INPUT-Filterung den WireGuard-Transport explizit
          freigibt, MUSS dieser Wert gesetzt sein (526-zonen.nix prueft das).
        '';
      };

      dns = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        example = [ "192.0.2.1" ];
        description = ''
          DNS-Server für das WireGuard-Interface (DNS-Leak-Schutz).
          Werden auch in dnsServers gespiegelt (Killswitch-Compat).
        '';
      };

      peer = {
        publicKey = lib.mkOption {
          type = lib.types.str;
          default = "";
          description = "WireGuard Public Key des VPN-Peers.";
        };
        endpoint = lib.mkOption {
          type = lib.types.str;
          default = "";
          example = "vpn.provider.com:51820";
          description = "Endpunkt des VPN-Peers (host:port).";
        };
        allowedIPs = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "0.0.0.0/0"
            "::/0"
          ];
          description = "AllowedIPs für den VPN-Peer (Default: Full-Tunnel).";
        };
        persistentKeepalive = lib.mkOption {
          type = lib.types.int;
          default = 25;
          description = "PersistentKeepalive in Sekunden.";
        };
        presharedKeyCredentialPath = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "/var/lib/credstore.encrypted/wg-psk.cred";
          description = ''
            Pfad zur TPM-sealed .cred-Datei mit dem 256-Bit-WireGuard-PresharedKey
            (systemd-creds encrypt --with-key=tpm2+host wg-psk.key wg-psk.cred).
            Wird als LoadCredentialEncrypted in wireguard-<interfaceName>.service geladen
            und als presharedKeyFile für den Peer verwendet (HNDL-Schutz, PP-26-4956).
            Pflicht bei vpn.enable = true und useExistingInterface = false.
          '';
        };
        allowMissingPresharedKey = lib.mkEnableOption "Expliziter Poka-Yoke-Override: Erlaubt WireGuard-Peers ohne 256-Bit-PSK (nur wenn der VPN-Provider keinen PresharedKey unterstuetzt). Default false = Fail-Closed.";
      };

      privateKeyCredentialPath = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "/var/lib/credstore.encrypted/wg-private-key.cred";
        description = ''
          Pfad zur TPM-sealed .cred-Datei (systemd-creds encrypt --with-key=tpm2+host).
          Wird als LoadCredentialEncrypted in wireguard-<interfaceName>.service geladen.
          Zur Laufzeit unter /run/credentials/wireguard-<interfaceName>.service/wg-private-key
          verfügbar (als privateKeyFile für das WireGuard-Interface).
          Nur benötigt wenn vpn.enable = true und vpn.useExistingInterface = false.
        '';
      };

      useExistingInterface = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          false (Default): mediNix erstellt das WireGuard-Interface selbst (flake-first).
          true: mediNix nutzt ein vom Host vorbereitetes Interface (vpn.interface muss gesetzt sein).
          Escape-Hatch für Spezialsetups oder schrittweise Migration vom Legacy-Modus.
        '';
      };

      dnsServers = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ]; # Fail-Closed: Keine automatischen Public-DNS Fallbacks
        example = [ "192.0.2.1" ];
        description = ''
          DNS-Server für Usenet-Sandbox (VPN-DNS). LEER default (kein stiller Public-DNS).
          Wenn vpn.enable = true: automatisch aus vpn.dns befüllt (mkDefault).
          Assertion erzwingt explizite Setzung bei usenet-confinement.enable.
          Für encrypted DNS: lokale Stubs (stubby/cloudflared/nextdns) eintragen.
          Siehe ADMIN-HANDOFF §4a.
        '';
      };
    };

    secrets = {
      secretsDir = lib.mkOption {
        type = lib.types.str;
        default = "/var/lib/media-secrets";
        description = "Base path for all internal and generated secrets.";
      };
      arrApiKeyFile = lib.mkOption {
        type = lib.types.str;
        default = "${cfg.secrets.secretsDir}/arr-apikey";
      };
      sonarrApiKeyFile = lib.mkOption {
        type = lib.types.str;
        default = cfg.secrets.arrApiKeyFile;
      };
      radarrApiKeyFile = lib.mkOption {
        type = lib.types.str;
        default = cfg.secrets.arrApiKeyFile;
      };
      prowlarrApiKeyFile = lib.mkOption {
        type = lib.types.str;
        default = cfg.secrets.arrApiKeyFile;
      };
      lidarrApiKeyFile = lib.mkOption {
        type = lib.types.str;
        default = cfg.secrets.arrApiKeyFile;
      };
      readarrApiKeyFile = lib.mkOption {
        type = lib.types.str;
        default = cfg.secrets.arrApiKeyFile;
      };
      seerrApiKeyFile = lib.mkOption {
        type = lib.types.str;
        default = "${cfg.secrets.secretsDir}/seerr_api_key";
      };
      sabnzbdApiKeyFile = lib.mkOption {
        type = lib.types.str;
        default = "${cfg.secrets.secretsDir}/sabnzbd_api_key";
      };
      treasureMapsApiKeyFile = lib.mkOption {
        type = lib.types.str;
        default = "${cfg.secrets.secretsDir}/treasuremaps_api_key";
        description = "API key for the treasure-maps.com Newznab indexer, registered in Prowlarr.";
      };
      jellyfinAdminPasswordFile = lib.mkOption {
        type = lib.types.str;
        default = "${cfg.secrets.secretsDir}/jellyfin_admin_password";
      };
      navidromeOidcFile = lib.mkOption {
        type = lib.types.str;
        default = "${cfg.secrets.secretsDir}/navidrome-oidc.env";
      };
      autoGenerate = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Generate shared Arr API key + per-service env at boot.";
      };
    };

    persist = {
      enable = lib.mkEnableOption "Hook state paths into local impermanence bindings";
      extraPaths = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
      };
    };
  };

  options.environment.persistence = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options.directories = lib.mkOption {
          type = lib.types.listOf lib.types.anything;
          default = [ ];
        };
      }
    );
    default = { };
    description = "Fallback stub for impermanence if not defined by host.";
  };

  config = lib.mkIf cfg.enable {
    users.groups.media = {
      gid = 5000;
    };

    # Binary-Cache defaults — flake-first: nothing gets compiled on the media host.
    # mkDefault allows the host to extend or override the list without conflict.
    nix.settings = {
      substituters = lib.mkDefault [
        "https://cache.nixos.org"
      ];
      trusted-public-keys = lib.mkDefault [
        "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      ];
    };

    # mediNix Health CLI (Build-Zeit aus Registry generiert)
    environment.systemPackages = lib.mkIf cfg.cli.enable [
      (pkgs.callPackage ../packages/medinix-cli {
        inherit lib;
        registryJson = builtins.toJSON (df.deriveServicesWithRoot cfg.host.stateRoot (cfg.manifest or { }));
        mediaRoot = cfg.storage.mediaRoot;
        metadataDir = cfg.storage.metadataDir;
        mediaDomain = cfg.domain or "";
      })
    ];
  };
}

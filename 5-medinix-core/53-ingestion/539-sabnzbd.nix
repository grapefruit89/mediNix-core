# ---
# id: "sabnzbd"
# kind: module
# num: 539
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
  ia = import ../lib/ingress-access.nix { inherit lib; };
  sabRoute = (ia.routesOf svc (config.medinix.manifest or { })).sabnzbd or { hosts = [ ]; };
  # #118: exakte Hostnamen statt *.lan-Wildcard (inkl. Loopback fuer Healthcheck).
  sabHostWhitelist = lib.concatStringsSep "," (
    lib.unique (
      [
        "sabnzbd"
        "localhost"
        "127.0.0.1"
        meta.ip
      ]
      ++ (sabRoute.hosts or [ ])
    )
  );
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

  # Assertion helper (hoisted from the _9 body: no let in the sectioned body).
  sabnzbdRestrictIfaces =
    config.systemd.services.sabnzbd.serviceConfig.RestrictNetworkInterfaces or [ ];
in
{
  # _0 foundation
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

  options.medinix.ports.sabnzbd = lib.mkOption {
    type = lib.types.port;
    default =
      ((import ../lib/framework.nix { inherit lib; }).deriveIdentity "sabnzbd" (
        (import ../lib/programm-register.nix).numOf "sabnzbd"
      )).derivedPort;
    description = "Port für sabnzbd (Num × 10, ADR-50).";
  };

  # _2 security
  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      systemd.services.sabnzbd.serviceConfig.User = "sabnzbd";
      systemd.services.sabnzbd.serviceConfig.UMask = "0002";
      systemd.services.sabnzbd.serviceConfig.InaccessiblePaths = [
        "-/run/systemd/resolve"
        "-/run/dbus/system_bus_socket"
        "-${creds.storeDir}"
      ];
      # S-06 / S-07: Least-Privilege Socket-Binding (ausschliesslich auf den
      # SABnzbd-Port, nur IPv4; IPv6-Bind ist damit implizit verboten, #118).
      systemd.services.sabnzbd.serviceConfig.SocketBindAllow = [ "ipv4:tcp:${toString port}" ];
      systemd.services.sabnzbd.serviceConfig.LoadCredentialEncrypted = lib.mkMerge [
        (lib.mkIf (cfg.serverCredentialFile != null) [
          "mediNix-sabnzbd-server:${cfg.serverCredentialFile}"
        ])
        (lib.mkIf (svc.secrets.sabnzbdApiKeyFile != null) [
          "sabnzbd-api-key:${svc.secrets.sabnzbdApiKeyFile}"
        ])
      ];
    })

    # Defense-in-Depth: cgroup-BPF-Socketfilter im Linux-Kernel
    (lib.mkIf (cfg.enable && svc.usenet-confinement.enable && vpnIf != "") {
      systemd.services.sabnzbd.serviceConfig.RestrictNetworkInterfaces = [
        "lo"
        vpnIf
      ];
    })

    # _3 ingestion
    # ── 1. SERVICE-MANIFEST (Top-Level: Immer im Katalog, SSoT) ─────────────
    {
      medinix.manifest.sabnzbd = {
        packageVersion = config.services.sabnzbd.package.version;
        inherit (cfg) enable;
        num = (import ../lib/programm-register.nix).numOf "sabnzbd";
        unitName = "sabnzbd";
        transport = "tcp";
        stateMode = "stateful";
        realization = "module";
        hardeningProfile = "python";
        accessGroup = "internal";
        needsSharedGroup = true; # nur fuer downloadDir (D5)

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
        allowConfigWrite = false;
        package = lib.mkIf (cfg.package != null) cfg.package;
        settings.misc = {
          inherit port;
          host = ip;
          host_whitelist = sabHostWhitelist;
          # #118: Proxy-/Exposure-Defaults explizit pinnen, damit 5.2-/Upstream-
          # Aenderungen nicht still ein Leck oder einen Bruch erzeugen.
          inet_exposure = 0; # kein externer Internetzugriff; Caddy bleibt local/loopback
          verify_xff_header = true;
          xff_trusted_hosts = "127.0.0.1" + "/32,::1/128";
          enable_https = false; # TLS endet an Caddy (511)
          allow_old_ssl_tls = false;
          config_lock = true; # UI/Config-API schreibgeschuetzt (Config-as-Code)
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
            TemporaryFileSystem = "${tempDir}:size=1G";
            ReadWritePaths = [
              tempDir
              stateDir
              "${svc.storage.downloadDir}"
              # KEIN mediaRoot: SABnzbd laedt nur herunter, die Bibliothek
              # gehoert Sonarr/Radarr (einordnen) und Jellyfin (ansehen/loeschen).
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

    # _7 maintenance
    (lib.mkIf cfg.enable {
      systemd.services.sabnzbd.serviceConfig.RuntimeDirectory = "sabnzbd-tmp";
    })

    # _9 guardrails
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
          assertion = config.services.sabnzbd.allowConfigWrite == false;
          message = "[mediNix/539-sabnzbd] allowConfigWrite muss false bleiben (Config-as-Code, kein UI-Drift/Secret-Backup; #118).";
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
            (!svc.usenet-confinement.enable)
            || (
              lib.elem "lo" sabnzbdRestrictIfaces
              && lib.elem vpnIf sabnzbdRestrictIfaces
              && (lib.length sabnzbdRestrictIfaces == 2)
            );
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
      warnings = lib.optional cfg.allowUnconfinedEgress ''
        [mediNix/539-sabnzbd] ACHTUNG: medinix.sabnzbd.allowUnconfinedEgress ist gesetzt (true).
        SABnzbd laeuft dann ungeschuetzt ohne VPN-Killswitch (IP-Leak moeglich). Nur als
        bewusste Host-Ausnahme zulaessig; Default bleibt false (Poka-Yoke-Assertion).
      '';
    })
  ];
}

# ---
# id: "502-host"
# title: "Host Settings, Domain Baseline & Chameleon Host Integration (50-core)"
# domain: 50
# folder: 50-core
# status: active
# complexity: 2
# last_reviewed: 2026-11-26
# links:
#   adr: ADR-0000, ADR-0003
# anchors: ["single-source-of-truth", "dry", "gof-strategy-pattern", "deep-modules"]
# ---
# Zentrale Host-Konfiguration fuer mediNix:
#   1. Unicast-Base-Domain, FQDN, Admin-Email, RAM & LAN-IP Baseline
#   2. Chamäleon Host-Integration (ReverseProxy, Firewall, nftables Ownership)
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  gpu = cfg.host.gpu;
  usb = cfg.host.usb;
  splitPair =
    s:
    let
      p = lib.splitString ":" s;
    in
    {
      vid = builtins.elemAt p 0;
      pid = builtins.elemAt p 1;
    };
  isPair = s: builtins.stringLength s == 9 && builtins.substring 4 1 s == ":";
  usbRule =
    attr: value: s:
    let
      pair = splitPair s;
    in
    ''ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="${pair.vid}", ATTR{idProduct}=="${pair.pid}", TEST=="${attr}", ATTR{${attr}}="${value}"'';
  isIntel = gpu.vendor == "intel-legacy" || gpu.vendor == "intel-modern";
  intelLegacyPackages = [
    pkgs.intel-media-driver
    pkgs.intel-compute-runtime-legacy1
    pkgs.vpl-gpu-rt
    pkgs.intel-vaapi-driver
    pkgs.libvdpau-va-gl # VDPAU-Bruecke (Harvest-Set fuer Coffee Lake)
  ];
  intelModernPackages = [
    pkgs.intel-media-driver
    pkgs.intel-compute-runtime
    pkgs.vpl-gpu-rt
    pkgs.intel-vaapi-driver
  ];
in
{
  imports = [
    (lib.mkAliasOptionModule [ "medinix" "domain" ] [ "medinix" "host" "domain" ])
  ];

  options.medinix.host = {
    gpu.vendor = lib.mkOption {
      type = lib.types.enum [
        "none"
        "intel-legacy"
        "intel-modern"
        "amd"
        "nvidia"
      ];
      default = "none";
      description = ''
        GPU-Familie des Zielhosts (5-Wege-Schalter, rein deklarativ aus
        `lspci -nn -d ::0300`). Setzt `medinix.hardware.accel`, die
        VA-API-/OpenCL-Pakete und — bei NVIDIA — den Host-Treiber.

        - "none":          Headless, keine Beschleunigung (accel = "none")
        - "intel-legacy":  Intel Gen 9…11, OpenCL via intel-compute-runtime-legacy1
        - "intel-modern":  Intel Gen 12+ (Xe), OpenCL via intel-compute-runtime
        - "amd":           ROCm-OpenCL (rocmPackages.clr.icd), VA-API via Mesa
        - "nvidia":        NVIDIA-Treiber (unfree), NVENC

        `medinix.hardware.accel` wird hieraus abgeleitet und darf nicht
        zusaetzlich gesetzt werden.
      '';
    };
    domain = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "media.example.com";
      description = ''
        Unicast-Base-Domain für die L2-vHosts ({service}.{domain}).
        null = KEINE L2-Namen. L1-mDNS ({service}.local) läuft unabhängig immer.
        WICHTIG: NIEMALS auf .local enden — .local ist Multicast-DNS (RFC 6762).
      '';
    };

    adminEmail = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "admin@example.com";
      description = "Administrative E-Mail-Adresse für ACME / Alerting.";
    };

    hostname = lib.mkOption {
      type = lib.types.str;
      default = config.networking.hostName or "medinix";
      description = "Hostname des mediNix-Nodes.";
    };

    fqdn = lib.mkOption {
      type = lib.types.str;
      default =
        if cfg.host.domain != null then
          "${cfg.host.hostname}.${cfg.host.domain}"
        else
          "${cfg.host.hostname}.lan";
      description = "Vollständig qualifizierter Domain-Name (FQDN) des Hosts.";
    };

    ramGb = lib.mkOption {
      type = lib.types.int;
      default = 16;
      description = "Physischer Arbeitsspeicher des Hosts in GB.";
    };

    lanIp = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      example = "192.0.2.10";
      description = "Primäre LAN-IPv4 des Hosts für Ingress- und Split-DNS-Clients.";
    };

    wifiMacAddress = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "MAC des USB-WLAN-Sticks; bindet ihn portunabhängig an wifiLinkName. null = generischer wl*-Hotplug per udev-Template.";
    };

    wifiLinkName = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Fester Link-Name für den per wifiMacAddress gebundenen WLAN-Stick (Host-Wert); null = kein Link-Rename.";
    };

    networkMode = lib.mkOption {
      type = lib.types.enum [
        "dhcp"
        "static"
      ];
      default = "dhcp";
      description = "Adressierung der LAN-Hotplug-Schnittstelle (en*): dhcp oder static (lanIp/lanPrefixLength/lanGateway).";
    };

    lanPrefixLength = lib.mkOption {
      type = lib.types.int;
      default = 24;
      description = "Präfixlänge für statische LAN-Konfiguration.";
    };

    lanGateway = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "192.0.2.1";
      description = "IPv4-Gateway für statische LAN-Konfiguration.";
    };

    lanNameservers = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "DNS-Server für statische LAN-Konfiguration.";
    };

    allowedDhcpServers = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "192.0.2.1" ];
      description = "Optionale Allowlist erlaubter DHCPv4-Server (leer = alle); verhindert Lease aus fremdem Subnetz.";
    };

    usb = {
      wakeupDevices = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "USB-Geraete im Format VVVV:PPPP, deren power/wakeup auf enabled gesetzt wird.";
      };
      noWakeupDevices = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "USB-Geraete im Format VVVV:PPPP, deren power/wakeup auf disabled gesetzt wird.";
      };
      noAutosuspend = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "USB-Geraete im Format VVVV:PPPP, deren power/control auf on gesetzt wird.";
      };
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      # ── Chamäleon Host-Integration ───────────────────────────────────────────
      services.caddy.enable = lib.mkIf (cfg.hostIntegration.reverseProxy == "managed") true;
      networking.firewall.enable = lib.mkIf (cfg.hostIntegration.firewall == "managed") (
        lib.mkDefault true
      );
      networking.nftables.enable = lib.mkIf (cfg.hostIntegration.nftables == "managed") true;
      networking.nftables.tables = lib.mkIf (
        cfg.hostIntegration.nftables == "managed"
      ) cfg.recommended.nftables;

      # Bewusst KEIN boot.kernel.sysctl hier: Kernel-/Netz-Sysctls sind
      # Host-Wissen (Routing, Interfaces, VPN) und gehoeren in die Host-Config.
      # Das portable Flake beschreibt Dienste und Rechte, nicht den Kernel.
      # Der Guardrail bleibt in 52-security/525-vpn.nix: `checkReversePath = true`
      # (strict) ist dort per Assertion verboten, weil es asymmetrisches
      # WireGuard-Routing verwirft. Der Host setzt rp_filter/rp_filter-Defaults
      # selbst (Host-Doku).

      # ── Host & Domain Assertions ─────────────────────────────────────────────
      assertions =
        let
          dom = cfg.host.domain;
          tld = if dom != null then lib.last (lib.splitString "." dom) else "";
        in
        [
          {
            assertion =
              dom == null
              || (
                dom != ""
                && builtins.match "^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*$" dom != null
              );
            message = "[mediNix/host] 'medinix.host.domain' darf nicht leer sein und muss einem validen Domain-Format entsprechen! Gegeben: '${toString dom}'";
          }
          {
            assertion =
              cfg.host.adminEmail == null
              || (
                cfg.host.adminEmail != ""
                && builtins.match "^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}$" cfg.host.adminEmail != null
              );
            message = "[mediNix/host] 'medinix.host.adminEmail' muss eine valide E-Mail-Adresse sein! Gegeben: '${toString cfg.host.adminEmail}'";
          }
        ]
        ++ lib.optionals (dom != null) [
          {
            assertion = tld != "local";
            message = ''
              [mediNix/RFC-6762] TLD '.local' ist verboten!
              Grund: '.local' ist per RFC 6762 strikt für mDNS (Multicast DNS / Avahi / Apple Bonjour) reserviert.
              Die Nutzung in Unicast-DNS führt zu Timeouts, Hängern und DNS-Auflösungsfehlern auf macOS und iOS.
              Für das Heimnetz nutzt mediNix fest und unverschlüsselt '*.lan'.
            '';
          }
          {
            assertion = tld != "home";
            message = ''
              [mediNix/RFC-8375] TLD '.home' ist verboten!
              Grund: '.home' wurde von ICANN/IETF wegen massiver Kollisionen eingefroren.
              RFC 8375 definiert stattdessen '.home.arpa', was jedoch unhandlich ist.
              Für das Heimnetz nutzt mediNix fest und unverschlüsselt '*.lan'.
            '';
          }
          {
            assertion = tld != "internal";
            message = ''
              [mediNix/architecture] TLD '.internal' wird für externe Domains nicht unterstützt!
              Grund: mediNix reserviert das interne Routing fest für die 3-Buchstaben-TLD '.lan' (KISS-Prinzip).
              Trage unter 'medinix.host.domain' deine echte öffentliche WAN-Domain (z. B. 'deinedomain.de') für Cloudflare/ACME ein.
            '';
          }
          {
            assertion = !lib.hasSuffix ".lan" dom;
            message = ''
              [mediNix/architecture] 'medinix.host.domain' darf nicht auf '.lan' enden!
              Grund: '.lan' ist im mediNix-Chassis bereits als unveränderliche Invariante für alle internen Dienste
              (z. B. seerr.lan, jellyfin.lan) fest verdrahtet.
              Unter 'medinix.host.domain' gehört ausschließlich deine öffentliche Domain für WAN/HTTPS.
            '';
          }
          {
            assertion =
              ((cfg.ingress.tls.acmeCredential or null) != null)
              || (
                cfg.ingress.tls.mode == "internal"
                || cfg.ingress.tls.mode == "custom"
                || cfg.ingress.tls.mode == "off"
              );
            message = ''
              [mediNix/secrets] Wenn 'medinix.host.domain' gesetzt ist, muss 'ingress.tls.acmeCredential'
              konfiguriert sein, es sei denn ingress.tls.mode steht auf internal/custom/off!
            '';
          }
        ];
    })

    # ── 5-Wege-GPU-Schalter (wertgetrieben, nicht profilgetrieben) ───────
    # `vendor = "none"` (Default) setzt NICHTS. Erst eine explizite Wahl
    # aktiviert Treiberpakete — damit bleibt das Modul ohne Opt-in neutral.
    (lib.mkIf isIntel {
      medinix.hardware.accel = lib.mkDefault gpu.vendor;
      hardware.graphics = {
        enable = lib.mkDefault true;
        # Normale Liste (Prioritaet 100): sie gewinnt gegen den `mkDefault`-
        # Beitrag aus 551-jellyfin.nix, statt sich mit ihm zu ADDIEREN —
        # Legacy- und Modern-Runtime gleichzeitig im ICD-Loader ist genau der
        # Zustand, der auf Gen 9 den falschen Vendor waehlt.
        extraPackages = if gpu.vendor == "intel-legacy" then intelLegacyPackages else intelModernPackages;
      };
    })

    (lib.mkIf (gpu.vendor == "amd") {
      medinix.hardware.accel = lib.mkDefault "amd";
      hardware.graphics = {
        enable = lib.mkDefault true;
        extraPackages = [ pkgs.rocmPackages.clr.icd ];
      };
    })

    (lib.mkIf (gpu.vendor == "nvidia") {
      medinix.hardware.accel = lib.mkDefault "nvidia";
      hardware.graphics.enable = lib.mkDefault true;
      services.xserver.videoDrivers = [ "nvidia" ];
      hardware.nvidia.open = lib.mkDefault true;
    })

    # ── Generische USB-Power-Regeln (VVVV:PPPP) ──────────────────────────
    (lib.mkIf (usb.wakeupDevices != [ ] || usb.noWakeupDevices != [ ] || usb.noAutosuspend != [ ]) {
      assertions = [
        {
          assertion = lib.all isPair (usb.wakeupDevices ++ usb.noWakeupDevices ++ usb.noAutosuspend);
          message = "[mediNix/host.usb] Alle USB-Geraete muessen im Format VVVV:PPPP (4 Hex-Zeichen, Doppelpunkt, 4 Hex-Zeichen) angegeben werden.";
        }
      ];
      services.udev.extraRules = lib.mkAfter (
        lib.concatStringsSep "\n" (
          map (usbRule "power/wakeup" "enabled") usb.wakeupDevices
          ++ map (usbRule "power/wakeup" "disabled") usb.noWakeupDevices
          ++ map (usbRule "power/control" "on") usb.noAutosuspend
        )
        + "\n"
      );
    })
  ];
}

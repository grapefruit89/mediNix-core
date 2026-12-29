# ---
# id: "host"
# kind: module
# num: 502
# title: "Host Settings, Domain Baseline & Chameleon Host Integration"
# status: active
# anchors: ["ssot-principle", "dry", "gof-strategy-pattern", "deep-modules"]
# upstream: "intern"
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
  amdPackages = [ pkgs.rocmPackages.clr.icd ];
  gpuTargets = lib.unique (lib.optional (gpu.vendor != "none") gpu.vendor ++ gpu.accelerators);
  hasIntelLegacy = lib.elem "intel-legacy" gpuTargets;
  hasIntelModern = lib.elem "intel-modern" gpuTargets;
  hasAmd = lib.elem "amd" gpuTargets;
  hasNvidia = lib.elem "nvidia" gpuTargets;
  gpuPackages = lib.unique (
    lib.optionals hasIntelLegacy intelLegacyPackages
    ++ lib.optionals hasIntelModern intelModernPackages
    ++ lib.optionals hasAmd amdPackages
  );
  primaryAccel =
    if gpu.vendor != "none" then
      gpu.vendor
    else if hasIntelLegacy then
      "intel-legacy"
    else if hasIntelModern then
      "intel-modern"
    else if hasAmd then
      "amd"
    else if hasNvidia then
      "nvidia"
    else
      "none";
  dom = cfg.host.domain;
  tld = if dom != null then lib.last (lib.splitString "." dom) else "";
in
{
  imports = [
    (lib.mkAliasOptionModule [ "medinix" "domain" ] [ "medinix" "host" "domain" ])
  ];

  # _0 foundation
  options.medinix.host = {
    stateRoot = lib.mkOption {
      type = lib.types.strMatching "^/[A-Za-z0-9._/-]+$";
      default = "/var/lib";
      example = "/data/state";
      description = ''
        Einzige State-Wurzel (#84). Default /var/lib haelt das gewachsene
        Layout /var/lib/<name> unveraendert. Ein opt-in gesetzter stateRoot
        (z. B. /data/state) leitet pro Dienst <stateRoot>/<num>-<name> ab;
        Migration erfolgt dienstweise, kein Big Bang.
      '';
    };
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
    gpu.accelerators = lib.mkOption {
      type = lib.types.listOf (
        lib.types.enum [
          "intel-legacy"
          "intel-modern"
          "amd"
          "nvidia"
        ]
      );
      default = [ ];
      description = ''
        Zusaetzliche Grafikprozessoren neben `vendor`, etwa eine diskrete
        NVIDIA-Karte neben einer Intel-Onboard-Grafik. Der Installer erkennt
        beide und schreibt sie in die Host-Fakten; `vendor` bleibt die
        primaere Beschleunigungsquelle (`medinix.hardware.accel`).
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
    })

    # ── GPU-Schalter (wertgetrieben, nicht profilgetrieben) ───────────────
    # `vendor = "none"` und leere `accelerators` setzen NICHTS. Eine explizite
    # Wahl aktiviert Treiberpakete; Mischsysteme (Intel-Onboard + NVIDIA)
    # kombinieren beide Listen, ohne doppelte Pakete zu erzeugen.
    (lib.mkIf (gpuTargets != [ ]) (
      lib.mkMerge [
        {
          medinix.hardware.accel = lib.mkDefault primaryAccel;
          hardware.graphics = {
            enable = lib.mkDefault true;
          }
          // lib.optionalAttrs (gpuPackages != [ ]) {
            extraPackages = gpuPackages;
          };
        }
        (lib.mkIf hasNvidia {
          services.xserver.videoDrivers = [ "nvidia" ];
          hardware.nvidia.open = lib.mkDefault true;
        })
      ]
    ))

    # ── Generische USB-Power-Regeln (VVVV:PPPP) ──────────────────────────

    (lib.mkIf (usb.wakeupDevices != [ ] || usb.noWakeupDevices != [ ] || usb.noAutosuspend != [ ]) {
      services.udev.extraRules = lib.mkAfter (
        lib.concatStringsSep "\n" (
          map (usbRule "power/wakeup" "enabled") usb.wakeupDevices
          ++ map (usbRule "power/wakeup" "disabled") usb.noWakeupDevices
          ++ map (usbRule "power/control" "on") usb.noAutosuspend
        )
        + "\n"
      );
    })

    # _2 security
    (lib.mkIf cfg.enable {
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
    })

    # _9 guardrails
    (lib.mkIf cfg.enable {
      assertions =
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
              RFC 8375 definiert stattdessen '.home.${"arpa"}', was jedoch unhandlich ist.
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

    (lib.mkIf (usb.wakeupDevices != [ ] || usb.noWakeupDevices != [ ] || usb.noAutosuspend != [ ]) {
      assertions = [
        {
          assertion = lib.all isPair (usb.wakeupDevices ++ usb.noWakeupDevices ++ usb.noAutosuspend);
          message = "[mediNix/host.usb] Alle USB-Geraete muessen im Format VVVV:PPPP (4 Hex-Zeichen, Doppelpunkt, 4 Hex-Zeichen) angegeben werden.";
        }
      ];
    })
  ];
}
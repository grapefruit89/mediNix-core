# ---
# id: "504-profile-blank"
# title: "Host-Profil: Blanko-Vorlage (opt-in, Default aus)"
# domain: 50
# folder: "50-core"
# status: active
# complexity: 3
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-0000
# anchors: ["declarative", "host-vs-guest", "least-privilege", "fail-closed"]
# provides: ["options.medinix.hostProfiles.blankTemplate"]
# requires: []
# ---
# 50-core/504-profile-blank.nix — generische Host-Vorlage fuer NEUE Zielhosts.
#
# Warum das im Modul liegt und nicht nur in host-examples/: `5-medinix-core/` soll
# das vollstaendige, selbsttragende Gesamtpaket sein — inklusive der
# dokumentierten Host-Profile. `host-examples/` bleibt die duenne Anbindung
# (Wurzel-Wrapper) und der Pruefling.
#
# GRENZE (bleibt hart):
#   Profil  = Host-Wissen, das fuer diese Bauform gilt (Disks, Boot, SSH,
#             GPU-Familie, Storage-SSOT). Nur bei `enable = true` aktiv.
#   local.nix = die ECHTEN Werte eines konkreten Geraets (UUIDs, IP, Keys,
#             WG-Peer). Sie liegt NIE im Repo und gewinnt mit einer normalen
#             Zuweisung gegen jedes `lib.mkDefault` hier.
#
# Ohne `medinix.hostProfiles.blankTemplate.enable = true` setzt dieses Modul
# KEINEN einzigen Host-Wert (kein fileSystems, kein boot.*, kein sysctl,
# kein openssh, kein zramSwap, kein chrony/avahi/fstrim).
#
# Alle ueberschreibbaren Werte sind `lib.mkDefault` — kein `lib.mkForce`.
# Der 5-Wege-GPU-Schalter ist bewusst wertgetrieben (`vendor != "none"`),
# damit er auch vom Q958-Profil (505) genutzt werden kann, ohne dass beide
# Profil-Schalter gleichzeitig an sein muessen.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.medinix;
  profile = cfg.hostProfiles.blankTemplate;
  gpu = cfg.host.gpu;

  isIntel = gpu.vendor == "intel-legacy" || gpu.vendor == "intel-modern";

  # Gen 9…11 (Coffee Lake … Rocket Lake) brauchen das Legacy-NEO-Runtime;
  # `intel-compute-runtime` deckt nur noch Gen 12+ (Xe) ab. Ohne den richtigen
  # ICD findet Jellyfins Tonemapping still keinen OpenCL-Vendor.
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
  options.medinix.hostProfiles = {
    blankTemplate.enable = lib.mkEnableOption ''
      generisches Host-Profil (Disks, Boot, SSH-Policy, GPU-Familie,
      Storage-SSOT) als Startpunkt fuer einen neuen Zielhost. Default: aus —
      ohne Aktivierung setzt mediNix keinen einzigen Host-Wert.
    '';
  };

  options.medinix.host.gpu.vendor = lib.mkOption {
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

  config = lib.mkMerge [
    # ── Guardrail: hoechstens EIN Host-Profil ────────────────────────────
    # Zwei Profile wuerden sich bei fileSystems/boot/storage widersprechen.
    {
      assertions = [
        {
          assertion = !(cfg.hostProfiles.blankTemplate.enable && cfg.hostProfiles.q958.enable);
          message = ''
            [mediNix/50-core] Es darf hoechstens EIN Host-Profil aktiv sein:
            hostProfiles.blankTemplate.enable und hostProfiles.q958.enable
            sind gleichzeitig true. Waehle genau eines (oder committe ein
            eigenes Profil).
          '';
        }
      ];
    }

    # ── Profil: nur bei expliziter Aktivierung ───────────────────────────
    (lib.mkIf profile.enable {
      # ── Bootloader ─────────────────────────────────────────────────────
      # systemd-boot ist der Default dieser Bauform; ein GRUB-Host ueberschreibt
      # es mit einer normalen Zuweisung.
      boot.loader.systemd-boot.enable = lib.mkDefault true;
      boot.loader.efi.canTouchEfiVariables = lib.mkDefault true;

      # ── Disks/Mounts (Platzhalter!) ────────────────────────────────────
      # by-label/by-uuid statt /dev/sdX: Namen sind stabil, Kernel-Buchstaben
      # nicht. nofail + Timeout: ein fehlendes Medium darf den Boot nicht
      # blockieren (Headless-Host ohne Bildschirm). Die echten Werte stehen
      # in der lokalen `local.nix`.
      fileSystems."/mnt/ssd" = {
        device = lib.mkDefault "/dev/disk/by-label/REPLACE-ME-SSD";
        fsType = lib.mkDefault "ext4";
        options = lib.mkDefault [
          "noatime"
          "nofail"
          "x-systemd.device-timeout=10s"
        ];
      };
      fileSystems."/mnt/hdd" = {
        device = lib.mkDefault "/dev/disk/by-uuid/00000000-0000-0000-0000-000000000000";
        fsType = lib.mkDefault "xfs";
        options = lib.mkDefault [
          "noatime"
          "nofail"
          "x-systemd.device-timeout=10s"
        ];
      };

      # ── Storage-SSOT ───────────────────────────────────────────────────
      # Alles, was mediNix ueber Pfade wissen muss. Tiering (hot/cold) ist
      # hier nur deklariert; ob die Platten existieren, entscheidet der Host.
      medinix.storage = {
        mediaRoot = lib.mkDefault "/mnt/ssd/media";
        metadataDir = lib.mkDefault "/mnt/ssd/metadata";
        backends = lib.mkDefault {
          hot = "/mnt/ssd";
          cold = "/mnt/hdd";
        };
      };

      # ── SSH-Policy (Host-Baustein) ─────────────────────────────────────
      # mediNix liefert die Key-Liste (`medinix.security.loginKeys` bzw.
      # users.users.<admin>.openssh.authorizedKeys); die Policy ist Host-Sache.
      services.openssh = {
        enable = lib.mkDefault true;
        ports = lib.mkDefault [ 22 ];
        settings = {
          PermitRootLogin = lib.mkDefault "prohibit-password";
          PasswordAuthentication = lib.mkDefault false;
          KbdInteractiveAuthentication = lib.mkDefault false;
        };
      };
      networking.firewall.allowedTCPPorts = lib.mkDefault [ 22 ];
      systemd.services.sshd.serviceConfig.Restart = lib.mkDefault "always";
      security.sudo.wheelNeedsPassword = lib.mkDefault false;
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

    (lib.mkIf (gpu.vendor == "none") {
      medinix.hardware.accel = lib.mkDefault "none";
      hardware.graphics.enable = lib.mkDefault false;
    })
  ];
}

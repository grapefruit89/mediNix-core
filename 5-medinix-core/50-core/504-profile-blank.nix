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
in
{
  options.medinix.hostProfiles = {
    blankTemplate.enable = lib.mkEnableOption ''
      generisches Host-Profil (Disks, Boot, SSH-Policy, GPU-Familie,
      Storage-SSOT) als Startpunkt fuer einen neuen Zielhost. Default: aus —
      ohne Aktivierung setzt mediNix keinen einzigen Host-Wert.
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

  ];
}

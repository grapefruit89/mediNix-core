# ---
# id: "q958-example-hardware"
# title: "Q958 Hardware, Boot, Kernel, Netzwerk & SSH-Policy"
# domain: 50
# folder: "examples/q958"
# status: example
# complexity: 3
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-0000
# anchors: ["declarative", "defense-in-depth", "least-privilege", "fail-closed"]
# ---
# examples/q958/hardware.nix — Host-Wahrheit des Q958 (Fujitsu Esprimo Q958).
#
# Belegt aus `Nix Drama/` (LEGACY-Q958-HARVEST, storage-backup-doktrin,
# host-security-sysctl-und-luks-unlock, kernel-slim-zwiebelschale,
# deferred-deletion-hdd-spindown, boot-pipeline-ordnungslogik) — und am
# 2026-12-10/11 per SSH Port 22 gegen den laufenden Host geprueft.
#
# Alle ueberschreibbaren Werte sind `lib.mkDefault`: die lokale `local.nix`
# (nicht versioniert) setzt echte Werte mit einer **normalen** Zuweisung und
# gewinnt damit ohne `lib.mkForce`.
#
# Was hier AUSDRUECKLICH NICHT steht und warum:
#   - disko / LUKS-Partitionierung: braucht echte ESP-Groessen (Host-Sache).
#   - i915.enable_guc: Doku widerspricht sich (2 vs. 3) -> erst messen
#     (`dmesg | grep -i guc`); der Host setzt den gemessenen Wert (local.nix).
#   - boot.kernelPackages: linux_latest vs. linuxPackages ist offen.
{ config, lib, ... }:
let
  # Ein Login-Weg: Keys koennen direkt oder per keyFiles (authorized_keys.d)
  # kommen — beides zaehlt.
  usersWithKeys = lib.filterAttrs (
    _: u:
    (u.openssh.authorizedKeys.keys or [ ]) != [ ] || (u.openssh.authorizedKeys.keyFiles or [ ]) != [ ]
  ) config.users.users;
  keyUserNames = builtins.attrNames usersWithKeys;
  allKeys = lib.concatMap (u: (u.openssh.authorizedKeys.keys or [ ])) (
    builtins.attrValues config.users.users
  );
in
{
  options.q958Example.tiering = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Tiering-Layout (2x SSD A/B + 2x HDD C) anlegen. Der reale Q958 hat
        EINE SATA-SSD (gemessen 2026-12-10): local.nix setzt das auf false und
        liefert nur / und /boot. Die Doku nennt das Tiering den Plan, nicht
        den Ist-Zustand.
      '';
    };
    mergerfs = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Union-Mount ueber die beiden Tier-C-HDDs (nur mit tiering.enable).
        Einmal „Normalfall", einmal „optional" in der Doku — deshalb Schalter.
      '';
    };
  };

  config = {
    # ── Bootloader (Host) ────────────────────────────────────────────────
    # Gemessen: systemd-boot, UEFI, Generationenlimit 10. mkDefault, damit ein
    # Host mit GRUB oder anderem Limit es ohne Force ueberschreiben kann.
    boot.loader.systemd-boot = {
      enable = lib.mkDefault true;
      configurationLimit = lib.mkDefault 10;
    };
    boot.loader.efi.canTouchEfiVariables = lib.mkDefault true;

    # ── Disks ────────────────────────────────────────────────────────────
    # Tier A (OS) und /boot sind immer da; die Tier-Mounts nur mit
    # tiering.enable. Alle Pfade mkDefault, echte UUIDs kommen aus local.nix.
    fileSystems = lib.mkMerge [
      {
        "/" = {
          device = lib.mkDefault "/dev/mapper/cryptroot";
          fsType = lib.mkDefault "ext4";
          options = lib.mkDefault [ "relatime" ];
        };
        "/boot" = {
          device = lib.mkDefault "/dev/disk/by-uuid/00000000-0000-0000-0000-000000000000";
          fsType = lib.mkDefault "vfat";
          options = lib.mkDefault [
            "fmask=0022"
            "dmask=0022"
          ];
        };
      }

      (lib.mkIf config.q958Example.tiering.enable {
        "/mnt/cache" = {
          device = lib.mkDefault "/dev/disk/by-label/CACHE";
          fsType = lib.mkDefault "xfs";
          options = lib.mkDefault [
            "noatime"
            "nofail"
            "x-systemd.device-timeout=10s"
          ];
          neededForBoot = false;
        };
        "/mnt/disk1" = {
          device = lib.mkDefault "/dev/disk/by-label/DISK_STORAGE_1";
          fsType = lib.mkDefault "xfs";
          options = lib.mkDefault [
            "noatime"
            "nofail"
            "x-systemd.device-timeout=10s"
          ];
          neededForBoot = false;
        };
        "/mnt/disk2" = {
          device = lib.mkDefault "/dev/disk/by-label/DISK_STORAGE_2";
          fsType = lib.mkDefault "xfs";
          options = lib.mkDefault [
            "noatime"
            "nofail"
            "x-systemd.device-timeout=10s"
          ];
          neededForBoot = false;
        };
      })

      (lib.mkIf (config.q958Example.tiering.enable && config.q958Example.tiering.mergerfs) {
        "/mnt/storage" = {
          device = "/mnt/disk1:/mnt/disk2";
          fsType = "fuse.mergerfs";
          options = [
            "defaults"
            "allow_other"
            "use_ino"
            "category.create=epmfs" # gleichmaessig verteilen (Tier C ist kalt)
            "moveonenospc=mfs"
            "minfreespace=50G"
            "cache.readdir=true"
            "cache.entry=30"
            "cache.negative_entry=30"
            "cache.statfs=30"
            "cache.symlinks=true"
            "dropcacheonclose=true"
          ];
          depends = [
            "/mnt/disk1"
            "/mnt/disk2"
          ];
        };
      })
    ];

    # Gateway-Konfiguration: braucht ein Geraet, das im Boot vorhanden ist.
    boot.initrd.luks.devices.cryptroot.device =
      lib.mkDefault "/dev/disk/by-uuid/00000000-0000-0000-0000-000000000000";
    # Ist-Zustand: TPM-2.0-Auto-Unlock (`crypttabExtraOpts` in
    # 00-core/boot.nix). Ohne diese Zeile verlangt der naechste Boot eine
    # Passphrase am Geraet — ein stiller Rueckschritt fuer einen Host, der
    # ohne Tastatur starten soll.
    boot.initrd.luks.devices.cryptroot.crypttabExtraOpts = lib.mkDefault [ "tpm2-device=auto" ];

    # ── Firmware & Microcode ─────────────────────────────────────────────
    # Gemessen: CPU-Microcode-Revision 0xf6 ist geladen, `kvm-intel` steckt
    # (Virtualisierung). Beides gehoert zum Host, nicht zum Diensteflake.
    hardware.enableRedistributableFirmware = lib.mkDefault true;
    hardware.cpu.intel.updateMicrocode = lib.mkDefault true;
    # mkAfter, nicht mkDefault: nixpkgs setzt `boot.kernelModules` selbst mit
    # normaler Prioritaet (z. B. "wireguard"), ein mkDefault-Listeneintrag
    # wuerde dabei komplett verdraengt.
    boot.kernelModules = lib.mkAfter [ "kvm-intel" ];

    # ── Speicher-SSOT fuer mediNix ───────────────────────────────────────
    medinix.storage = {
      mediaRoot = lib.mkDefault (
        if config.q958Example.tiering.enable && config.q958Example.tiering.mergerfs then
          "/mnt/storage"
        else if config.q958Example.tiering.enable then
          "/mnt/disk1"
        else
          "/data/media"
      );
      downloadDir = lib.mkDefault (
        if config.q958Example.tiering.enable then "/mnt/cache/downloads" else "/var/cache/downloads"
      );
      backends = lib.mkDefault (
        if config.q958Example.tiering.enable then
          {
            hot = "/mnt/cache";
            cold = "/mnt/storage";
          }
        else
          { }
      );
    };

    # ── Kernel: additive Haertung (nix-mineral-Linie) ────────────────────
    # Bewusst eine NORMALE Zuweisung: Listen werden nur bei gleicher
    # Prioritaet verkettet. Mit `mkDefault` wuerde eine gewoehnliche
    # Zuweisung in local.nix diese Haertung komplett verdraengen — der
    # Verlust waere im Unit-Diff unsichtbar. local.nix haengt deshalb mit
    # `lib.mkAfter` an, statt zu ersetzen.
    boot.kernelParams = [
      "slab_nomerge"
      "init_on_free=1"
      "init_on_alloc=1"
      "page_alloc.shuffle=1"
      "randomize_kstack_offset=on"
      "vsyscall=none"
      "debugfs=off"
      "intel_iommu=on"
    ];

    # Kernel-Sysctls sind Host-Wissen und stehen seit 2026-12-11 nur noch hier
    # (nicht in 50-core).
    #
    # rp_filter = 2 (loose) NICHT direkt setzen: nixpkgs schreibt die Werte
    # selbst aus `networking.firewall.checkReversePath` (true=1, "loose"=2,
    # false=0). Ein eigener sysctl-Eintrag kollidiert damit. "loose" ist auch
    # die 525-Guardrail: WireGuard-Policy-Routing routet asymmetrisch, strict
    # wuerde Rueckverkehr verwerfen.
    networking.firewall.checkReversePath = lib.mkDefault "loose";

    boot.kernel.sysctl = lib.mkMerge [
      {
        "net.ipv4.conf.all.accept_source_route" = lib.mkDefault 0;
        "net.ipv4.conf.default.accept_source_route" = lib.mkDefault 0;
        "net.ipv4.conf.all.accept_redirects" = lib.mkDefault 0;
        "net.ipv4.conf.default.accept_redirects" = lib.mkDefault 0;
        "net.ipv4.conf.all.send_redirects" = lib.mkDefault 0;
        "net.ipv4.tcp_syncookies" = lib.mkDefault 1;
        "net.ipv4.conf.all.log_martians" = lib.mkDefault 1;
        "net.ipv4.icmp_ignore_bogus_error_responses" = lib.mkDefault 1;
        "net.core.bpf_jit_harden" = lib.mkDefault 2;
        "kernel.dmesg_restrict" = lib.mkDefault 1;
        # Einzige Ausnahme von mkDefault: nixpkgs setzt `kernel.kptr_restrict`
        # selbst per mkDefault auf 1 (nixos/modules/config/sysctl.nix:114).
        # Zwei mkDefaults mit verschiedenen Werten kollidieren; eine normale
        # Zuweisung (Prioritaet 100) gewinnt gegen mkDefault (1000) — ohne Force.
        "kernel.kptr_restrict" = 2;
        "kernel.yama.ptrace_scope" = lib.mkDefault 1;
        "kernel.unprivileged_bpf_disabled" = lib.mkDefault 1;
        "kernel.sysrq" = lib.mkDefault 0;
        "vm.unprivileged_userfaultfd" = lib.mkDefault 0;
        "fs.protected_hardlinks" = lib.mkDefault 1;
        "fs.protected_symlinks" = lib.mkDefault 1;
        "fs.protected_regular" = lib.mkDefault 2;
      }
      # HDD-Tiering: Dentry/Inode-Cache moeglichst lange im RAM halten, damit
      # Library-Browsing die kalten Platten nicht aufweckt. Der Wert stand bis
      # 2026-12-11 in 5-medinix-core/57-maintenance/570-storage.nix — Kernel-Sysctls gehoeren
      # in den Host, nicht ins portable Flake.
      (lib.mkIf config.q958Example.tiering.enable {
        "vm.vfs_cache_pressure" = lib.mkDefault 10;
      })
    ];

    # ── IPv6 aus (gemessen: net.ipv6.conf.all.disable_ipv6 = 1) ──────────
    # Der VPN-Killswitch verweigert fail-open: wenn IPv6 laeuft, muss
    # vpnKillSwitch.ipv6 = true sein (R16). Der reale Host hat IPv6 komplett
    # aus, deshalb hier mkDefault false — wer IPv6 will, setzt beides.
    networking.enableIPv6 = lib.mkDefault false;

    # Kompression im RAM: 25 % von 16 GB, zstd, vor der Swap-Datei.
    zramSwap = {
      enable = true;
      algorithm = "zstd";
      memoryPercent = 25;
      priority = 100;
    };

    # ── SSH-Policy (Host-Baustein) ───────────────────────────────────────
    # mediNix liefert die Key-Liste, die Policy ist Host-Sache. Alles mkDefault:
    # local.nix setzt PermitRootLogin = "no" und eigene Ports ohne Force.
    services.openssh = {
      enable = lib.mkDefault true;
      ports = lib.mkDefault [ 22 ];
      settings = {
        PermitRootLogin = lib.mkDefault "prohibit-password";
        PasswordAuthentication = lib.mkDefault false;
        KbdInteractiveAuthentication = lib.mkDefault false;
      };
    };

    # Ist-Zustand: der Monitor ist eine Konsole, kein Passwort-Ratespiel
    # (00-core/users.nix setzt getty.autologinUser = "medinix").
    services.getty.autologinUser = lib.mkDefault "medinix";

    systemd.services.sshd.serviceConfig.Restart = lib.mkDefault "always";
    networking.firewall.allowedTCPPorts = lib.mkDefault [ 22 ];
    security.sudo.wheelNeedsPassword = lib.mkDefault false;

    # ── Assertions: der eigentliche Wert ─────────────────────────────────
    assertions = [
      {
        assertion = !(config.users.users ? nixos);
        message = "[q958] Schatten-Account 'nixos' verboten — genau ein Admin-User per SSH.";
      }
      {
        assertion = !(config.users.users ? admin);
        message = "[q958] Schatten-Account 'admin' verboten — kein zweiter SSH-Weg.";
      }
      # Genau EIN login-faehiger Admin-User: root (wenn PermitRootLogin erlaubt)
      # ODER medinix. Kein Zwang zu root — die reale Maschine nutzt medinix.
      {
        assertion =
          builtins.length keyUserNames == 1
          && builtins.elem (builtins.head keyUserNames) [
            "root"
            "medinix"
          ];
        message = ''
          [q958] Es muss genau ein login-faehiger Admin-User mit Key existieren
          (root oder medinix). Gefunden: ${lib.concatStringsSep ", " keyUserNames}.
          root zaehlt nur, wenn PermitRootLogin != "no" — die reale Kiste nutzt
          medinix mit PermitRootLogin = "no".
        '';
      }
      {
        assertion = (config.services.openssh.settings.PermitRootLogin or "no") != "yes";
        message = "[q958] PermitRootLogin=yes verboten (nur prohibit-password oder no).";
      }
      {
        assertion = (config.services.openssh.settings.PasswordAuthentication or true) == false;
        message = "[q958] PasswordAuthentication muss false sein.";
      }
      {
        assertion = (config.services.openssh.settings.KbdInteractiveAuthentication or true) == false;
        message = "[q958] KbdInteractiveAuthentication muss false sein.";
      }
      {
        assertion = (config.systemd.services.sshd.serviceConfig.Restart or "") == "always";
        message = "[q958] sshd.service braucht Restart=always (sonst bleibt SSH nach einem Fehler aus).";
      }
      # Fail-closed gegen Platzhalter: kopierte Vorlage ohne local.nix bricht.
      {
        assertion = !(lib.any (k: lib.hasInfix "CHANGE_ME" k || lib.hasInfix "EXAMPLE" k) allKeys);
        message = ''
          [q958] Platzhalter-Key erkannt (CHANGE_ME/EXAMPLE in authorizedKeys).
          Ein Build mit Beispiel-Key sperrt den Host aus. Ersetze den Key in
          examples/q958/local.nix (echter ssh-ed25519 aus ~/.ssh/*.pub).
        '';
      }
    ];
  };
}

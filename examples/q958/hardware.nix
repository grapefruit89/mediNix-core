# ---
# id: "q958-example-hardware"
# title: "Q958 Hardware, Boot, Kernel, Netzwerk & SSH-Policy"
# domain: 50
# folder: "examples/q958"
# status: example
# complexity: 3
# last_reviewed: 2026-12-10
# links:
#   adr: ADR-0000
# anchors: ["declarative", "defense-in-depth", "least-privilege", "fail-closed"]
# ---
# examples/q958/hardware.nix — Host-Wahrheit des Q958 (Fujitsu Esprimo Q958).
#
# Belegt aus `Nix Drama/` (LEGACY-Q958-HARVEST, storage-backup-doktrin,
# host-security-sysctl-und-luks-unlock, kernel-slim-zwiebelschale,
# deferred-deletion-hdd-spindown, boot-pipeline-ordnungslogik).
#
# Alle Werte mit mkDefault: eine lokale `local.nix` (nicht versioniert)
# ueberschreibt sie mit den echten Labels/IDs, ohne diese Datei zu editieren.
#
# Was hier AUSDRUECKLICH NICHT steht und warum:
#   - boot.loader.* / disko / LUKS: Boot-Pipeline ist Host-Sache und braucht
#     echte ESP-Groessen/UUIDs (im Vault nicht belegt bzw. widerspruechlich).
#   - i915.enable_guc: Doku widerspricht sich (2 vs. 3) -> erst messen
#     (`dmesg | grep -i guc`), nicht raten.
#   - net.ipv4.conf.*.rp_filter: mediNix setzt 2 (loose) wegen
#     WireGuard-Policy-Routing; ein hartes 1 wuerde Rueckverkehr verwerfen.
#   - boot.kernelPackages: linux_latest vs. linuxPackages ist offen; das
#     Flake-Default bleibt, der Host entscheidet.
{
  config,
  lib,
  ...
}:
let
  sshUsers = lib.filterAttrs (_: u: (u.openssh.authorizedKeys.keys or [ ]) != [ ]) config.users.users;
  # Alle autorisierten Keys fuer den Platzhalter-Guard (keyFiles liefern zur
  # Eval-Zeit keinen Inhalt, deshalb zaehlt hier `keys`).
  allKeys = lib.concatMap (u: (u.openssh.authorizedKeys.keys or [ ])) (
    builtins.attrValues config.users.users
  );
in
{
  options.q958Example.mergerfs.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Union-Mount ueber die beiden Tier-C-HDDs. Ohne Union zeigt
      storage.mediaRoot auf /mnt/disk1 (ein Plattenausfall bleibt lokal).
    '';
  };

  config = {
    # ── Tiering: 2× SSD (A/B) + 2× HDD (C) ─────────────────────────────────
    # Tier A = OS/NVMe (root, hier nicht deklariert — die bringt die Installation).
    # Tier B = SATA-SSD im M.2-WLAN-Slot: Ingestion/Unpack/Scratch.
    # Tier C = 2× SATA-HDD als JBOD — KEIN RAID (Plattentod trifft eine Platte).
    #
    # Ein `fileSystems`-Block statt drei Einzelzuweisungen, weil die Union
    # bedingt ist: dasselbe Attribut darf im Modulsystem nur einmal definiert
    # werden — mkMerge ist der saubere Weg.
    fileSystems = lib.mkMerge [
      {
        "/mnt/cache" = {
          device = lib.mkDefault "/dev/disk/by-label/CACHE";
          fsType = lib.mkDefault "xfs";
          options = [
            "noatime"
            "nofail"
            "x-systemd.device-timeout=10s"
          ];
          neededForBoot = false;
        };

        "/mnt/disk1" = {
          device = lib.mkDefault "/dev/disk/by-label/DISK_STORAGE_1";
          fsType = lib.mkDefault "xfs";
          options = [
            "noatime"
            "nofail"
            "x-systemd.device-timeout=10s"
          ];
          neededForBoot = false;
        };

        "/mnt/disk2" = {
          device = lib.mkDefault "/dev/disk/by-label/DISK_STORAGE_2";
          fsType = lib.mkDefault "xfs";
          options = [
            "noatime"
            "nofail"
            "x-systemd.device-timeout=10s"
          ];
          neededForBoot = false;
        };
      }

      # Union ueber beide HDDs. Die Doku nennt mergerfs einmal „Normalfall",
      # einmal „optional" — deshalb als Schalter statt als Dogma. Der Pool wird
      # von 582 als Health-Check erkannt, sobald er hier deklariert ist.
      (lib.mkIf config.q958Example.mergerfs.enable {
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

    # ── Speicher-SSOT fuer mediNix ─────────────────────────────────────────
    # mediaRoot = Union (oder disk1 ohne Union), downloadDir = Tier B,
    # metadataDir bleibt auf Tier A (Default aus backends.hot).
    medinix.storage = {
      mediaRoot = lib.mkDefault (
        if config.q958Example.mergerfs.enable then "/mnt/storage" else "/mnt/disk1"
      );
      downloadDir = lib.mkDefault "/mnt/cache/downloads";
      backends = lib.mkDefault {
        hot = "/mnt/cache";
        cold = "/mnt/storage";
      };
    };

    # ── Kernel: additive Haertung (nix-mineral-Linie) ──────────────────────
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

    boot.kernel.sysctl = {
      # Netz
      "net.ipv4.conf.all.accept_source_route" = 0;
      "net.ipv4.conf.default.accept_source_route" = 0;
      "net.ipv4.conf.all.accept_redirects" = 0;
      "net.ipv4.conf.default.accept_redirects" = 0;
      "net.ipv4.conf.all.send_redirects" = 0;
      "net.ipv4.tcp_syncookies" = 1;
      "net.ipv4.conf.all.log_martians" = 1;
      "net.ipv4.icmp_ignore_bogus_error_responses" = 1;
      "net.core.bpf_jit_harden" = 2;
      # Introspection
      "kernel.dmesg_restrict" = 1;
      "kernel.kptr_restrict" = 2;
      "kernel.yama.ptrace_scope" = 1;
      "kernel.unprivileged_bpf_disabled" = 1;
      "kernel.sysrq" = 0;
      "vm.unprivileged_userfaultfd" = 0;
      # Dateisystem
      "fs.protected_hardlinks" = 1;
      "fs.protected_symlinks" = 1;
      "fs.protected_regular" = 2;
    };

    # Kompression im RAM: 25 % von 16 GB, zstd, vor der Swap-Datei.
    zramSwap = {
      enable = true;
      algorithm = "zstd";
      memoryPercent = 25;
      priority = 100;
    };

    # ── SSH-Policy (Host-Baustein) ─────────────────────────────────────────
    # mediNix liefert die Key-Liste (medinix.security.loginKeys), aber die
    # Policy selbst ist Host-Sache. Root per Key, kein Passwort, sshd darf
    # nicht dauerhaft ausbleiben.
    services.openssh = {
      enable = true;
      # Port 22 ist die Host-Wahrheit des Q958 (gemessen 2026-12-10:
      # LISTEN 0.0.0.0:22). Explizit statt Default, damit der Aussperrschutz
      # in 500-host-baseline Port und Firewall gegeneinander pruefen kann.
      ports = [ 22 ];
      settings = {
        PermitRootLogin = "prohibit-password";
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
      };
    };

    systemd.services.sshd.serviceConfig.Restart = lib.mkDefault "always";

    networking.firewall.allowedTCPPorts = [ 22 ];

    # Die Assertions sind der eigentliche Wert: sie brechen den Build, sobald
    # eine Migration einen Schatten-Account oder Passwort-Login einschleicht.
    assertions = [
      {
        assertion = !(config.users.users ? nixos);
        message = "[q958] Schatten-Account 'nixos' verboten — genau ein SSH-User (root, Key-only).";
      }
      {
        assertion = !(config.users.users ? moritz);
        message = "[q958] Schatten-Account 'moritz' verboten — Zugang nur ueber den Host-User.";
      }
      {
        assertion = !(config.users.users ? admin);
        message = "[q958] Schatten-Account 'admin' verboten — kein zweiter SSH-Weg.";
      }
      {
        assertion = builtins.length (builtins.attrNames sshUsers) <= 1;
        message = "[q958] Mehr als ein User mit authorized_keys (${lib.concatStringsSep ", " (builtins.attrNames sshUsers)}).";
      }
      {
        assertion = (config.services.openssh.settings.PermitRootLogin or "no") != "yes";
        message = "[q958] PermitRootLogin=yes verboten (nur prohibit-password).";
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
      # Fail-closed gegen Platzhalter: wer die Vorlage kopiert und local.nix
      # vergisst, soll am Build scheitern — nicht mit einem toten Key auf einem
      # Host landen, den er dann nicht mehr erreicht.
      {
        assertion = !(lib.any (k: lib.hasInfix "CHANGE_ME" k || lib.hasInfix "EXAMPLE" k) allKeys);
        message = ''
          [q958] Platzhalter-Key erkannt (CHANGE_ME/EXAMPLE in authorizedKeys).
          Ein Build mit Beispiel-Key sperrt den Host aus. Ersetze den Key in
          examples/q958/local.nix (echter ssh-ed25519 aus ~/.ssh/*.pub) — oder
          entferne ihn, dann greift die generische Assertion in
          50-core/500-host-baseline.nix.
        '';
      }
    ];
  };
}

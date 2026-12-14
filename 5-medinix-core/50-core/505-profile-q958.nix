# ---
# id: "505-profile-q958"
# title: "Host-Profil: Fujitsu Esprimo Q958 (opt-in, Default aus)"
# domain: 50
# folder: "50-core"
# status: active
# complexity: 4
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-0000
# anchors: ["declarative", "host-vs-guest", "defense-in-depth", "least-privilege", "fail-closed"]
# provides: ["options.medinix.hostProfiles.q958"]
# requires: []
# ---
# 50-core/505-profile-q958.nix — vollstaendiges Referenzprofil des
# Fujitsu Esprimo Q958 (i3-9100, Coffee Lake / Intel Gen 9, eine SATA-SSD).
#
# Belegt aus `Nix Drama/` (LEGACY-Q958-HARVEST, storage-backup-doktrin,
# host-security-sysctl-und-luks-unlock, kernel-slim-zwiebelschale,
# deferred-deletion-hdd-spindown, boot-pipeline-ordnungslogik) und am
# 2026-12-10/11 per SSH Port 22 gegen den laufenden Host geprueft.
#
# GRENZE (bleibt hart):
#   Profil    = Host-Wissen, das fuer diese Bauform gilt (Disks, Boot, Kernel,
#               SSH-Policy, Zeit/DNS/GC, GPU-Familie). Nur bei `enable = true`.
#   local.nix = die ECHTEN Werte DIESES Geraets (LUKS-UUID, ESP, IP, Keys,
#               WG-Peer, Single-Disk-Override). Nicht im Repo; gewinnt mit
#               einer normalen Zuweisung gegen jedes `lib.mkDefault`.
#
# Ohne `medinix.hostProfiles.q958.enable = true` setzt dieses Modul KEINEN
# Host-Wert (kein fileSystems, kein boot.*, kein sysctl, kein openssh,
# kein zramSwap, kein chrony/avahi/fstrim).
#
# Alle ueberschreibbaren Werte sind `lib.mkDefault` — kein `lib.mkForce`.
# Zwei dokumentierte Ausnahmen, beide ohne Force:
#   - `boot.kernelParams`: normale Liste, damit `local.nix` mit `lib.mkAfter`
#     anhaengen kann (ein mkDefault wuerde die Haertungsliste verdraengen).
#   - `kernel.kptr_restrict`: `lib.mkOverride 500`, weil nixpkgs denselben
#     Schluessel per mkDefault auf 1 setzt; 500 gewinnt dagegen, jede normale
#     Host-Zuweisung (100) gewinnt weiterhin.
{
  config,
  lib,
  ...
}:
let
  cfg = config.medinix;
  profile = cfg.hostProfiles.q958;
  tiering = config.q958Example.tiering;

  # Ein Login-Weg: Keys koennen direkt oder per keyFiles (authorized_keys.d)
  # kommen — beides zaehlt. root zaehlt nur, wenn PermitRootLogin es erlaubt.
  rootAllowed = (config.services.openssh.settings.PermitRootLogin or "no") != "no";
  usersWithKeys = lib.filterAttrs (
    name: u:
    ((u.openssh.authorizedKeys.keys or [ ]) != [ ] || (u.openssh.authorizedKeys.keyFiles or [ ]) != [ ])
    && (name != "root" || rootAllowed)
  ) config.users.users;
  keyUserNames = builtins.attrNames usersWithKeys;
  allKeys = lib.concatMap (u: (u.openssh.authorizedKeys.keys or [ ])) (
    builtins.attrValues config.users.users
  );
in
{
  options.medinix.hostProfiles.q958.enable = lib.mkEnableOption ''
    Referenzprofil des Fujitsu Esprimo Q958: Single-SSD/Tiering-Schalter,
    systemd-boot (Limit 10), Kernel-/Sysctl-Haertung, zramSwap, chrony+NTS,
    nix.gc, Avahi, fstrim, journald-Limits, SSH-Policy und Assertions.
    Default: aus.
  '';

  # Legacy-Namensraum, bewusst beibehalten: die private `local.nix` des Hosts
  # setzt `q958Example.tiering.enable = false` (eine Platte statt Tiering).
  # Ein Umbenennen wuerde diese Datei brechen, ohne etwas zu gewinnen.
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

  config = lib.mkIf profile.enable {
    # ── GPU: Coffee Lake = Intel Gen 9 ──────────────────────────────────
    # Legacy-NEO, sonst faellt HDR-Tonemapping still auf die CPU zurueck.
    medinix.host.gpu.vendor = lib.mkDefault "intel-legacy";

    # ── Bootloader ──────────────────────────────────────────────────────
    # Gemessen: systemd-boot, UEFI, Generationenlimit 10.
    boot.loader.systemd-boot = {
      enable = lib.mkDefault true;
      configurationLimit = lib.mkDefault 10;
    };
    boot.loader.efi.canTouchEfiVariables = lib.mkDefault true;

    # ── Disks ───────────────────────────────────────────────────────────
    # Tier A (OS) und /boot sind immer da; die Tier-Mounts nur mit
    # tiering.enable. Echte UUIDs kommen aus local.nix.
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

      (lib.mkIf tiering.enable {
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

      (lib.mkIf (tiering.enable && tiering.mergerfs) {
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
    # Ist-Zustand: TPM-2.0-Auto-Unlock. Ohne diese Zeile verlangt der naechste
    # Boot eine Passphrase am Geraet — ein stiller Rueckschritt fuer einen
    # Host, der ohne Tastatur starten soll.
    boot.initrd.luks.devices.cryptroot.crypttabExtraOpts = lib.mkDefault [ "tpm2-device=auto" ];

    # ── Firmware & Microcode ────────────────────────────────────────────
    # Gemessen: CPU-Microcode-Revision 0xf6 ist geladen, `kvm-intel` steckt.
    hardware.enableRedistributableFirmware = lib.mkDefault true;
    hardware.cpu.intel.updateMicrocode = lib.mkDefault true;
    # mkAfter, nicht mkDefault: nixpkgs setzt `boot.kernelModules` selbst mit
    # normaler Prioritaet (z. B. "wireguard"), ein mkDefault-Listeneintrag
    # wuerde dabei komplett verdraengt.
    boot.kernelModules = lib.mkAfter [ "kvm-intel" ];

    # ── Speicher-SSOT fuer mediNix ──────────────────────────────────────
    medinix.storage = {
      mediaRoot = lib.mkDefault (
        if tiering.enable && tiering.mergerfs then
          "/mnt/storage"
        else if tiering.enable then
          "/mnt/disk1"
        else
          "/data/media"
      );
      downloadDir = lib.mkDefault (
        if tiering.enable then "/mnt/cache/downloads" else "/var/cache/downloads"
      );
      backends = lib.mkDefault (
        if tiering.enable then
          {
            hot = "/mnt/cache";
            cold = "/mnt/storage";
          }
        else
          { }
      );
    };

    # ── Kernel: additive Haertung (nix-mineral-Linie) ───────────────────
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
    # (nicht im portablen Flake).
    #
    # rp_filter = 2 (loose) NICHT direkt setzen: nixpkgs schreibt die Werte
    # selbst aus `networking.firewall.checkReversePath` (true=1, "loose"=2,
    # false=0). "loose" ist auch die 525-Guardrail: WireGuard-Policy-Routing
    # routet asymmetrisch, strict wuerde Rueckverkehr verwerfen.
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
        # nixpkgs setzt `kernel.kptr_restrict` selbst per mkDefault auf 1
        # (nixos/modules/config/sysctl.nix). Zwei mkDefaults mit
        # verschiedenen Werten kollidieren; 500 gewinnt gegen 1000, jede
        # normale Host-Zuweisung (100) gewinnt weiterhin.
        "kernel.kptr_restrict" = lib.mkOverride 500 2;
        "kernel.yama.ptrace_scope" = lib.mkDefault 1;
        "kernel.unprivileged_bpf_disabled" = lib.mkDefault 1;
        "kernel.sysrq" = lib.mkDefault 0;
        "vm.unprivileged_userfaultfd" = lib.mkDefault 0;
        "fs.protected_hardlinks" = lib.mkDefault 1;
        "fs.protected_symlinks" = lib.mkDefault 1;
        "fs.protected_regular" = lib.mkDefault 2;
      }
      # HDD-Tiering: Dentry/Inode-Cache moeglichst lange im RAM halten, damit
      # Library-Browsing die kalten Platten nicht aufweckt.
      (lib.mkIf tiering.enable {
        "vm.vfs_cache_pressure" = lib.mkDefault 10;
      })
    ];

    # ── IPv6 aus (gemessen: net.ipv6.conf.all.disable_ipv6 = 1) ─────────
    # Der VPN-Killswitch verweigert fail-open: wenn IPv6 laeuft, muss
    # vpnKillSwitch.ipv6 = true sein (R16).
    networking.enableIPv6 = lib.mkDefault false;

    # ── RAM-Kompression: 25 % von 16 GB, zstd, vor der Swap-Datei ───────
    zramSwap = {
      enable = lib.mkDefault true;
      algorithm = lib.mkDefault "zstd";
      memoryPercent = lib.mkDefault 25;
      priority = lib.mkDefault 100;
    };

    # ── SSH-Policy ──────────────────────────────────────────────────────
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

    # Ist-Zustand: der Monitor ist eine Konsole, kein Passwort-Ratespiel.
    services.getty.autologinUser = lib.mkDefault "medinix";

    systemd.services.sshd.serviceConfig.Restart = lib.mkDefault "always";
    networking.firewall.allowedTCPPorts = lib.mkDefault [ 22 ];
    security.sudo.wheelNeedsPassword = lib.mkDefault false;

    # ── Host-Grundlagen: Sprache, Tastatur, Zeitzone ────────────────────
    i18n.defaultLocale = lib.mkDefault "de_DE.UTF-8";
    console.keyMap = lib.mkDefault "de-latin1-nodeadkeys";
    time.timeZone = lib.mkDefault "Europe/Berlin";

    # ── Zeit: chrony mit Network Time Security ──────────────────────────
    # NTS authentifiziert den Zeitserver kryptografisch (kein blindes NTP).
    # timesyncd muss aus, sonst streiten zwei Zeitdienste.
    services.timesyncd.enable = lib.mkDefault false;
    services.chrony = {
      enable = lib.mkDefault true;
      servers = lib.mkDefault [
        "time.cloudflare.com"
        "ntp.zeitgitter.net"
        "ptbtime1.ptb.de"
      ];
      extraConfig = lib.mkDefault ''
        server time.cloudflare.com iburst nts
        server ntp.zeitgitter.net iburst nts
      '';
    };

    # ── Nix: Store optimieren + automatisches Aufraeumen ────────────────
    nix.settings.auto-optimise-store = lib.mkDefault true;
    nix.gc = {
      automatic = lib.mkDefault true;
      dates = lib.mkDefault "weekly";
      options = lib.mkDefault "--delete-older-than 14d";
    };
    # Ohne diese zwei Features ist `nix` auf dem Host blind: kein `nix build`,
    # kein Flake-Update. Gemessen: /etc/nix/nix.conf = "nix-command flakes".
    nix.settings.experimental-features = [
      "nix-command"
      "flakes"
    ];

    # ── mDNS: Discovery im LAN (NICHT als Web-Endpunkt) ─────────────────
    services.avahi = {
      enable = lib.mkDefault true;
      nssmdns4 = lib.mkDefault true;
      settings.publish = lib.mkDefault {
        disable-publishing = false;
        publish-addresses = true;
        publish-workstation = true;
      };
    };

    # ── SSD: woechentliches TRIM ────────────────────────────────────────
    services.fstrim.enable = lib.mkDefault true;

    # ── journald: 1G statt der 500M aus 500-host-baseline ───────────────
    # Drop-in mit hoeherem Sortierschluessel (20- > 10-), damit es das
    # mediNix-Drop-in ueberschreibt, ohne dessen Datei anzufassen.
    environment.etc."systemd/journald.conf.d/20-q958.conf".text = ''
      [Journal]
      Audit=keep
      SystemMaxUse=1G
      SystemMaxFileSize=128M
      RuntimeMaxUse=128M
      SystemKeepFree=2G
      MaxRetentionSec=1month
    '';

    # ── DNS: Host besitzt Blocky (mode = "external") ────────────────────
    # Gemessen: Blocky lauscht NUR auf 127.0.0.1:53, mit Threat-Blocklisten
    # und Quad9/Cloudflare-Upstreams. `external` sagt mediNix: nicht anfassen,
    # nur customDNS mergen. Ohne diesen Block wuerde 515 einen eigenen
    # Listener auf 0.0.0.0:53 bauen und die Blocklisten verlieren.
    medinix.blocky.mode = lib.mkDefault "external";
    services.blocky = {
      enable = lib.mkDefault true;
      settings = {
        ports.dns = "127.0.0.1:53";
        upstreams.groups.default = [
          "https://dns.quad9.net/dns-query"
          "https://cloudflare-dns.com/dns-query"
        ];
        bootstrapDns = {
          upstream = "https://dns.quad9.net/dns-query";
          ips = [
            "9.9.9.9"
            "149.112.112.112"
          ];
        };
        blocking = {
          blackLists.threats = [
            "https://urlhaus.abuse.ch/downloads/hostfile/"
            "https://raw.githubusercontent.com/hagezi/dns-blocklists/main/hosts/tif.light.txt"
          ];
          clientGroupsBlock.default = [ "threats" ];
          blockType = "zeroIp";
        };
        caching = {
          minTime = "5m";
          maxTime = "30m";
          prefetching = true;
        };
      };
    };

    # Blocky bindet Port 53 (< 1024) als DynamicUser: ohne CAP_NET_BIND_SERVICE
    # scheitert der Start. Die uebrigen Zeilen sind die gehaertete Fassung des
    # Hosts — bewusst hier, nicht in mediNix.
    systemd.services.blocky.serviceConfig = {
      AmbientCapabilities = [ "CAP_NET_BIND_SERVICE" ];
      CapabilityBoundingSet = [ "CAP_NET_BIND_SERVICE" ];
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      ProtectClock = true;
      ProtectKernelTunables = true;
      ProtectControlGroups = true;
      RestrictNamespaces = true;
      LockPersonality = true;
      KeyringMode = "private";
      RemoveIPC = true;
      MemoryDenyWriteExecute = true;
    };

    # ── Assertions: der eigentliche Wert ────────────────────────────────
    assertions = [
      {
        assertion = !(config.users.users ? nixos);
        message = "[q958] Schatten-Account 'nixos' verboten — genau ein Admin-User per SSH.";
      }
      {
        assertion = !(config.users.users ? admin);
        message = "[q958] Schatten-Account 'admin' verboten — kein zweiter SSH-Weg.";
      }
      # Genau EIN login-faehiger Admin-User: root (wenn PermitRootLogin
      # erlaubt) ODER medinix. Kein Zwang zu root — die reale Maschine nutzt
      # medinix mit PermitRootLogin = "no".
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
          5-medinix-core/host-examples/q958/local.nix (echter ssh-ed25519 aus ~/.ssh/*.pub).
        '';
      }
    ];
  };
}

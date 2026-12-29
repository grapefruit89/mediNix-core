# ---
# id: "installer"
# kind: module
# num: 509
# title: "Headless WLAN-SSH-USB-Installer"
# status: active
# anchors: ["ssot-principle", "least-privilege", "defense-in-depth"]
# upstream: "intern"
# ---
{
  config,
  lib,
  pkgs,
  options,
  ...
}:

let
  cfg = config.medinix.installer;
  authorizedKeys = lib.concatMapStringsSep " " (
    k: builtins.toJSON k
  ) config.users.users.medinix.openssh.authorizedKeys.keys;

  # Shell-Programme liegen als echte Dateien in scripting/runtime/ (#244/#248);
  # dieses Modul wrappt nur noch Env/Args. Die Shebang-Zeile der .sh-Dateien
  # wird gestrippt, writeShellScriptBin setzt die Runtime-Shell selbst.
  # medinix-motd hat damit genau eine Quelle: Installer-Binary und die auf das
  # Bootstrap-Zielsystem kopierte medinix-motd.sh lesen dieselbe Datei.
  stripShebang = path: lib.removePrefix "#!/usr/bin/env bash\n" (builtins.readFile path);

  medinix-motd = pkgs.writeShellScriptBin "medinix-motd" (
    stripShebang ../../scripting/runtime/509-installer-motd.sh
  );

  medinix-onboard-guide = pkgs.writeShellScriptBin "medinix-onboard-guide" (
    stripShebang ../../scripting/runtime/509-installer-onboard-guide.sh
  );

  medinix-wifi = pkgs.writeShellScriptBin "medinix-wifi" (
    stripShebang ../../scripting/runtime/509-installer-wifi.sh
  );

  medinix-detect-gpu = pkgs.writeShellScriptBin "medinix-detect-gpu" (
    stripShebang ../../scripting/runtime/509-installer-detect-gpu.sh
  );

  presetsJson = pkgs.writeText "medinix-installer-presets.json" (builtins.toJSON cfg.presets);

  medinix-install = pkgs.writeShellScriptBin "medinix-install" ''
    MEDINIX_INSTALL_PRESETS_JSON="${presetsJson}"
    MEDINIX_INSTALL_DEFAULT_FLAKE=${lib.escapeShellArg cfg.defaultFlake}
    MEDINIX_INSTALL_ONBOARD_GUIDE_BIN="${medinix-onboard-guide}/bin/medinix-onboard-guide"
    MEDINIX_INSTALL_DETECT_GPU_BIN="${medinix-detect-gpu}/bin/medinix-detect-gpu"
    MEDINIX_INSTALL_MOTD_SCRIPT="${../../scripting/runtime/509-installer-motd.sh}"
    MEDINIX_INSTALL_AUTHORIZED_KEYS=${lib.escapeShellArg authorizedKeys}
    MEDINIX_INSTALL_ALLOW_NO_PASSWORD_LOGIN="${lib.boolToString (authorizedKeys == "")}"
    export MEDINIX_INSTALL_PRESETS_JSON MEDINIX_INSTALL_DEFAULT_FLAKE
    export MEDINIX_INSTALL_ONBOARD_GUIDE_BIN MEDINIX_INSTALL_DETECT_GPU_BIN
    export MEDINIX_INSTALL_MOTD_SCRIPT MEDINIX_INSTALL_AUTHORIZED_KEYS
    export MEDINIX_INSTALL_ALLOW_NO_PASSWORD_LOGIN
    ${stripShebang ../../scripting/runtime/509-installer-install.sh}
  '';
in
{
  options.medinix.installer = {
    enable = lib.mkEnableOption "Headless WLAN-SSH-USB-Installer (iwd, MEDINIX_CFG, repart)";
    authorizedKeys = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "SSH-Public-Keys fuer den Installer-Benutzer medinix.";
    };
    defaultFlake = lib.mkOption {
      type = lib.types.str;
      default = "git+file:///run/medinix-flake";
      description = "Standard-Flake-Referenz fuer Server-/Player-Installationen.";
    };
    presets = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            role = lib.mkOption {
              type = lib.types.enum [
                "server"
                "player"
              ];
              description = "Zielrolle des Presets.";
            };
            label = lib.mkOption {
              type = lib.types.str;
              description = "Anzeigename im Installationsmenue.";
            };
            flakeAttr = lib.mkOption {
              type = lib.types.str;
              description = "Flake-Host-Attribut (Hostname) des Presets.";
            };
            diskoAttr = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Optionales separates Disko-Konfigurationsattribut.";
            };
            defaultDisk = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Optionaler vorgeschlagener Ziel-Datentraeger.";
            };
          };
        }
      );
      default = { };
      description = "Generische Host-Presets fuer Server und Player.";
    };
  };

  config = lib.mkIf cfg.enable (
    {
      # ── Any-Dongle-WLAN (iwd + systemd-networkd) ──────────────────────
      networking.wireless.iwd = {
        enable = true;
        settings.General.EnableNetworkConfiguration = false;
      };
      boot.kernelPackages = lib.mkDefault pkgs.linuxPackages_latest;
      hardware.enableRedistributableFirmware = lib.mkDefault true;
      networking.useNetworkd = true;
      networking.useDHCP = false;
      networking.nftables.enable = lib.mkDefault true;
      systemd.network.wait-online.enable = false;
      systemd.network.networks = {
        "10-installer-ether" = {
          matchConfig = {
            Type = "ether";
            Kind = "!*";
          };
          linkConfig.RequiredForOnline = "no";
          networkConfig = {
            DHCP = "yes";
            MulticastDNS = "yes";
          };
        };
        "20-installer-wlan" = {
          matchConfig = {
            Type = "wlan";
            Kind = "!*";
          };
          linkConfig.RequiredForOnline = "no";
          networkConfig = {
            DHCP = "yes";
            MulticastDNS = "yes";
          };
        };
      };

      # ── MEDINIX_CFG-Loader ────────────────────────────────────────────
      systemd.services.medinix-cfg-loader = {
        description = "mediNix Installer: WLAN-Zugaenge von MEDINIX_CFG laden";
        after = [ "local-fs.target" ];
        before = [
          "network-pre.target"
          "iwd.service"
        ];
        wantedBy = [ "multi-user.target" ];
        path = [
          pkgs.coreutils
          pkgs.systemd
          pkgs.util-linux
        ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          set -eu
          udevadm settle --timeout=5 || true
          cfg_dev="/dev/disk/by-label/MEDINIX_CFG"
          if [ ! -b "$cfg_dev" ]; then
            exit 0
          fi
          mkdir -p /run/medinix-cfg
          if ! mount -o ro "$cfg_dev" /run/medinix-cfg; then
            exit 0
          fi
          trap 'umount /run/medinix-cfg 2>/dev/null || true' EXIT
          if [ -r /run/medinix-cfg/github-token ]; then
            token="$(tr -d '[:space:]' < /run/medinix-cfg/github-token)"
            if [ -n "$token" ]; then
              mkdir -p -m 0700 /run/medinix
              (
                umask 077
                printf 'access-tokens = github.com=%s\n' "$token" > /run/medinix/nix-access-tokens
              )
              chmod 0600 /run/medinix/nix-access-tokens
            fi
          fi
          if [ -r /run/medinix-cfg/cluster-join.key ]; then
            install -D -m 0400 -o root -g root /run/medinix-cfg/cluster-join.key /run/medinix/cluster-join.key
          fi
          mkdir -p /var/lib/iwd
          chmod 0700 /var/lib/iwd
          shopt -s nullglob
          for f in /run/medinix-cfg/*.psk; do
            install -m 0600 "$f" /var/lib/iwd/
          done
          if [ -r /run/medinix-cfg/authorized_keys ]; then
            mkdir -p -m 0700 /run/medinix
            install -m 0600 -o root -g root /run/medinix-cfg/authorized_keys /run/medinix/authorized_keys
            home_dir="$(getent passwd medinix | cut -d: -f6)"
            install -d -m 0700 -o medinix -g "$(id -gn medinix)" "$home_dir/.ssh"
            install -m 0600 -o medinix -g "$(id -gn medinix)" /run/medinix-cfg/authorized_keys "$home_dir/.ssh/authorized_keys"
          fi
          exit 0
        '';
      };

      # ── Sofort-SSH & mDNS ─────────────────────────────────────────────
      networking.hostName = lib.mkDefault "medinix-installer";
      services.openssh = {
        enable = true;
        openFirewall = true;
        settings = {
          PermitRootLogin = "no";
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
        };
      };
      users.users.medinix = {
        isNormalUser = true;
        extraGroups = [ "wheel" ];
        openssh.authorizedKeys.keys = cfg.authorizedKeys;
      };
      users.users.root.hashedPassword = "!";
      users.allowNoPasswordLogin = lib.mkDefault (authorizedKeys == "");
      security.sudo.wheelNeedsPassword = false;
      services.resolved = {
        enable = true;
        settings.Resolve.MulticastDNS = "yes";
      };
      networking.firewall.allowedUDPPorts = [ 5353 ];

      # ── Rollen-Menue & CLI ────────────────────────────────────────────
      environment.systemPackages = [
        medinix-install
        medinix-detect-gpu
        medinix-motd
        medinix-wifi
        medinix-onboard-guide
        pkgs.disko
        pkgs.gptfdisk
        pkgs.parted
        pkgs.dosfstools
        pkgs.e2fsprogs
        pkgs.iw
        pkgs.iproute2
        pkgs.git
        pkgs.jq
        pkgs.pciutils
      ];
      services.getty.autologinUser = lib.mkDefault "medinix";
      programs.bash.loginShellInit = ''
        medinix-motd || true
        if [ "$(tty 2>/dev/null)" = "/dev/tty1" ]; then
          medinix-install || true
        fi
      '';

      # ── Live-Filesystem & Boot ────────────────────────────────────────
      boot.initrd.availableKernelModules = [
        "xhci_pci"
        "ehci_pci"
        "ahci"
        "nvme"
        "usbhid"
        "usb_storage"
        "sd_mod"
        "sr_mod"
        "erofs"
      ];
      boot.initrd.supportedFilesystems = [
        "erofs"
        "vfat"
      ];
      fileSystems."/" = lib.mkDefault {
        device = "none";
        fsType = "tmpfs";
        options = [ "mode=0755" ];
      };
      fileSystems."/nix/store" = lib.mkDefault {
        device = "/dev/disk/by-label/MEDINIX_STORE";
        fsType = "erofs";
        options = [ "ro" ];
        neededForBoot = true;
      };
      boot.loader.grub.enable = lib.mkDefault false;
    }
    // lib.optionalAttrs (options ? image && options.image ? repart) {
      image.repart = {
        enable = lib.mkDefault true;
        name = "medinix-installer";
        partitions = {
          "10-esp" = {
            repartConfig = {
              Type = "esp";
              Format = "vfat";
              Label = "MEDINIX_ESP";
              SizeMinBytes = "128M";
            };
            contents = {
              "/EFI/BOOT/BOOTX64.EFI".source = "${pkgs.systemd}/lib/systemd/boot/efi/systemd-bootx64.efi";
              "/EFI/medinix/bzImage".source = "${config.boot.kernelPackages.kernel}/bzImage";
              "/EFI/medinix/initrd".source = "${config.system.build.initialRamdisk}/initrd";
              "/loader/loader.conf".source = pkgs.writeText "medinix-installer-loader.conf" ''
                default medinix-installer
                timeout 3
              '';
              "/loader/entries/medinix-installer.conf".source = pkgs.writeText "medinix-installer-entry.conf" ''
                title mediNix Installer
                linux /EFI/medinix/bzImage
                initrd /EFI/medinix/initrd
                options init=${config.system.build.toplevel}/init console=tty0
              '';
            };
          };
          "20-store" = {
            storePaths = [ config.system.build.toplevel ];
            nixStorePrefix = "/";
            repartConfig = {
              Type = "linux-generic";
              Format = "erofs";
              Label = "MEDINIX_STORE";
              ReadOnly = "yes";
              Minimize = "guess";
            };
          };
          "30-cfg" = {
            repartConfig = {
              Type = "linux-generic";
              Format = "vfat";
              Label = "MEDINIX_CFG";
              SizeMinBytes = "64M";
              SizeMaxBytes = "64M";
            };
          };
        };
      };
    }
  );
}

# ---
# id: "509-installer"
# title: "Headless WLAN-SSH-USB-Installer"
# domain: 50
# folder: "50-core"
# status: active
# complexity: 2
# last_reviewed: 2026-12-15
# links:
#   adr: ADR-0000
# anchors: ["declarative", "least-privilege", "fail-closed"]
# provides: ["options.medinix.installer"]
# requires: []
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
  medinix-install = pkgs.writeShellScriptBin "medinix-install" ''
        set -euo pipefail
        role=""
        host=""
        disk=""
        flake=""

        while [ $# -gt 0 ]; do
          case "$1" in
            --role) role="$2"; shift 2 ;;
            --host) host="$2"; shift 2 ;;
            --disk) disk="$2"; shift 2 ;;
            --flake) flake="$2"; shift 2 ;;
            *) echo "Unbekanntes Argument: $1" >&2; exit 2 ;;
          esac
        done

        if [ -z "$role" ]; then
          echo "mediNix Installer — Rolle waehlen:"
          PS3="Rolle [1-3]: "
          select r in server player default; do
            if [ -n "$r" ]; then
              role="$r"
              break
            fi
          done
        fi

        case "$role" in
          server|player|default) ;;
          *) echo "Ungueltige Rolle: $role" >&2; exit 2 ;;
        esac

        if [ "$role" = "default" ]; then
          if [ -z "$host" ]; then
            host="medinix-bootstrap"
          fi
        else
          if [ -z "$host" ]; then
            read -r -p "Hostname: " host
          fi
          if [ -z "$host" ]; then
            echo "Hostname fehlt." >&2
            exit 2
          fi

          if [ -z "$flake" ]; then
            read -r -p "Flake-Referenz [git+file:///run/medinix-flake]: " flake
            if [ -z "$flake" ]; then
              flake="git+file:///run/medinix-flake"
            fi
          fi
        fi

        if [ -z "$disk" ]; then
          mapfile -t disks < <(lsblk -dnpo NAME,TYPE,SIZE,MODEL | awk '$2 == "disk" { print $1 }')
          if [ "''${#disks[@]}" -eq 0 ]; then
            echo "Keine Datentraeger gefunden." >&2
            exit 2
          fi
          echo "Verfuegbare Datentraeger:"
          i=1
          for d in "''${disks[@]}"; do
            echo "  $i) $d ($(lsblk -dnpo SIZE,MODEL "$d" | tr -s ' '))"
            i=$((i + 1))
          done
          PS3="Ziel-Datentraeger [Nummer]: "
          select d in "''${disks[@]}"; do
            if [ -n "$d" ]; then
              disk="$d"
              break
            fi
          done
        fi

        if [ ! -b "$disk" ]; then
          echo "Ziel ist kein Blockgeraet: $disk" >&2
          exit 2
        fi

        echo "Rolle:  $role"
        echo "Host:   $host"
        echo "Disk:   $disk"
        if [ "$role" != "default" ]; then
          echo "Flake:  $flake"
        fi
        read -r -p "Datentraeger $disk wird partitioniert und formatiert. Fortfahren? [j/N] " answer
        case "$answer" in
          j|J|ja|Ja|JA) ;;
          *) echo "Abgebrochen."; exit 1 ;;
        esac

        if [ "$role" = "default" ]; then
          sudo sgdisk --zap-all "$disk"
          sudo sgdisk -n 1:0:+512M -t 1:EF00 -c 1:EFI "$disk"
          sudo sgdisk -n 2:0:0 -t 2:8300 -c 2:nixos "$disk"
          sudo partprobe "$disk"
          sudo udevadm settle --timeout=5
          case "$disk" in
            *[0-9]) p1="''${disk}p1"; p2="''${disk}p2" ;;
            *) p1="''${disk}1"; p2="''${disk}2" ;;
          esac
          sudo mkfs.fat -F 32 -n BOOT "$p1"
          sudo mkfs.ext4 -F -L nixos "$p2"
          sudo mount "$p2" /mnt
          sudo mkdir -p /mnt/boot
          sudo mount "$p1" /mnt/boot
          sudo nixos-generate-config --root /mnt
          sudo tee /mnt/etc/nixos/configuration.nix >/dev/null <<EOF
    { config, lib, pkgs, ... }:
    {
      imports = [ ./hardware-configuration.nix ];

      boot.loader.systemd-boot.enable = true;
      boot.loader.efi.canTouchEfiVariables = true;

      networking.hostName = "''${host}";
      networking.wireless.iwd.enable = true;
      networking.networkmanager.enable = false;
      networking.useNetworkd = true;
      networking.useDHCP = false;

      systemd.network.networks = {
        "10-ether" = {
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
        "20-wlan" = {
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

      services.resolved = {
        enable = true;
        settings.Resolve.MulticastDNS = "yes";
      };

      services.openssh = {
        enable = true;
        openFirewall = true;
        settings = {
          PermitRootLogin = "no";
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
        };
      };

      networking.firewall.allowedUDPPorts = [ 5353 ];

      users.users.medinix = {
        isNormalUser = true;
        extraGroups = [ "wheel" ];
        openssh.authorizedKeys.keys = [ ${authorizedKeys} ];
      };
      users.users.root.hashedPassword = "!";
      security.sudo.wheelNeedsPassword = false;

      nix.settings = {
        experimental-features = [ "nix-command" "flakes" ];
        trusted-users = [ "root" "medinix" ];
      };

      system.stateVersion = "26.05";
    }
    EOF
          sudo mkdir -p -m 0700 /mnt/var/lib/iwd
          shopt -s nullglob
          for f in /var/lib/iwd/*.psk; do
            sudo install -m 0600 "$f" /mnt/var/lib/iwd/
          done
          sudo nixos-install --no-root-passwd
        else
          sudo disko --mode destroy,format,mount --flake "$flake#$host"
          sudo nixos-install --flake "$flake#$host"
        fi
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
        before = [ "iwd.service" ];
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
          mkdir -p /var/lib/iwd
          chmod 0700 /var/lib/iwd
          shopt -s nullglob
          for f in /run/medinix-cfg/*.psk; do
            install -m 0600 "$f" /var/lib/iwd/
          done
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
      security.sudo.wheelNeedsPassword = false;
      services.resolved = {
        enable = true;
        settings.Resolve.MulticastDNS = "yes";
      };
      networking.firewall.allowedUDPPorts = [ 5353 ];

      # ── Rollen-Menue & CLI ────────────────────────────────────────────
      environment.systemPackages = [
        medinix-install
        pkgs.disko
        pkgs.gptfdisk
        pkgs.parted
        pkgs.dosfstools
        pkgs.e2fsprogs
        pkgs.iw
        pkgs.git
        pkgs.jq
      ];
      services.getty.autologinUser = lib.mkDefault "medinix";
      programs.bash.loginShellInit = ''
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

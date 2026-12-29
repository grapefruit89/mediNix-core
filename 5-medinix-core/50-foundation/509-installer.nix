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

  motdScript = ''
    set -u
    host="$(hostname)"
    sshd_state="$(systemctl is-active sshd 2>/dev/null || echo inactive)"
    echo "mediNix — $host ($host.local)"
    echo "SSHD: $sshd_state"
    first_ip=""
    found=0
    while read -r iface addr; do
      case "$iface" in lo|docker*|veth*|wg*) continue ;; esac
      case "$addr" in 127.*|169.254.*) continue ;; esac
      ip="''${addr%%/*}"
      found=1
      [ -n "$first_ip" ] || first_ip="$ip"
      line="  $iface: $ip (dhcp)"
      case "$iface" in
        wl*)
          ssid="$(iw dev "$iface" link 2>/dev/null | awk '/SSID:/ {sub(/^.*SSID: /, ""); print}')"
          [ -n "$ssid" ] && line="$line SSID: $ssid"
          ;;
      esac
      echo "$line"
    done < <(ip -4 -o addr show scope global dynamic 2>/dev/null | awk '{print $2, $4}')
    if [ "$found" -eq 0 ]; then
      while read -r iface addr; do
        case "$iface" in lo|docker*|veth*|wg*) continue ;; esac
        case "$addr" in 127.*|169.254.*) continue ;; esac
        ip="''${addr%%/*}"
        found=1
        [ -n "$first_ip" ] || first_ip="$ip"
        line="  $iface: $ip (static)"
        case "$iface" in
          wl*)
            ssid="$(iw dev "$iface" link 2>/dev/null | awk '/SSID:/ {sub(/^.*SSID: /, ""); print}')"
            [ -n "$ssid" ] && line="$line SSID: $ssid"
            ;;
        esac
        echo "$line"
      done < <(ip -4 -o addr show scope global 2>/dev/null | awk '{print $2, $4}')
    fi
    if [ -n "$first_ip" ]; then
      echo "SSH: ssh medinix@$first_ip"
    else
      echo "Netz: Kein DHCP-Lease vorhanden (Taste [w] fuer WLAN)"
    fi
  '';

  medinix-motd = pkgs.writeShellScriptBin "medinix-motd" motdScript;

  onboardGuide = ''
    mediNix Onboarding (nicht-geheime Schritte)

    1. Host-Modul im privaten Host-Repo anlegen:
       hosts/<name>/default.nix, hardware-configuration.nix, disko.nix
    2. Host-Daten im privaten Inventar pflegen (Workstation):
       im privaten mediNix-hosts-Repo: `nix run .#onboard`
       -> Schritt-fuer-Schritt-TUI fuer Rolle, Tier, Hardware, Netzwerk, Deploy.
    3. Falls der Host im USB-Installer erscheinen soll:
       Installer-Preset im Inventar setzen und `medinix-usb build` ausfuehren.
    4. Nach der Installation per SSH pruefen:
       ssh medinix@<host-ip>
    5. Secrets erst NACH dem Erstboot versiegeln:
       medinix-onboard -> "Secret nach Erstboot versiegeln"
       oder: medinix-secrets <host> seal <key> --cred-name <name>
       Der Wert wird verborgen per stdin uebertragen und mit systemd-creds
       auf dem Ziel versiegelt.

    WICHTIG: Keine Tokens, Passwoerter oder privaten Schluessel auf den
    USB-Stick (MEDINIX_CFG), in Git, inventory.json oder den Nix-Store legen.
    Auf MEDINIX_CFG gehoeren nur nicht-geheime Werte wie Public Keys oder
    WLAN-Zugangsdaten fuer den Installer.
  '';

  medinix-onboard-guide = pkgs.writeShellScriptBin "medinix-onboard-guide" ''
    cat <<'GUIDEEOF'
    ${onboardGuide}
    GUIDEEOF
  '';

  medinix-wifi = pkgs.writeShellScriptBin "medinix-wifi" ''
    set -eu
    mapfile -t wdevs < <(iw dev 2>/dev/null | awk '$1=="Interface"{print $2}')
    if [ "''${#wdevs[@]}" -eq 0 ]; then
      echo "Kein WLAN-Interface gefunden." >&2
      exit 1
    fi
    echo "WLAN-Interfaces:"
    i=1
    for w in "''${wdevs[@]}"; do
      echo "  $i) $w"
      i=$((i + 1))
    done
    if [ "''${#wdevs[@]}" -eq 1 ]; then
      wdev="''${wdevs[0]}"
    else
      read -r -p "Interface [Nummer]: " wi
      case "$wi" in
        '''|*[!0-9]*)
          echo "Ungueltige Auswahl." >&2
          exit 1
          ;;
      esac
      if [ "$wi" -lt 1 ] || [ "$wi" -gt "''${#wdevs[@]}" ]; then
        echo "Ungueltige Auswahl." >&2
        exit 1
      fi
      wdev="''${wdevs[$((wi - 1))]}"
    fi
    iwctl station "$wdev" get-networks 2>/dev/null || true
    read -r -p "SSID: " ssid
    if [ -z "$ssid" ]; then
      echo "Abgebrochen."
      exit 0
    fi
    read -r -s -p "Passphrase: " pass
    echo
    if [ -z "$pass" ]; then
      echo "Abgebrochen."
      exit 0
    fi
    sudo mkdir -p /var/lib/iwd
    sudo chmod 0700 /var/lib/iwd
    printf '[Security]\nPassphrase=%s\n' "$pass" | sudo tee "/var/lib/iwd/$ssid.psk" >/dev/null
    sudo chmod 0600 "/var/lib/iwd/$ssid.psk"
    cfg_dev="/dev/disk/by-label/MEDINIX_CFG"
    if [ -b "$cfg_dev" ]; then
      sudo mkdir -p /run/medinix-cfg-rw
      trap 'sudo umount /run/medinix-cfg-rw 2>/dev/null || true' EXIT
      sudo mount -o rw "$cfg_dev" /run/medinix-cfg-rw
      sudo cp "/var/lib/iwd/$ssid.psk" "/run/medinix-cfg-rw/$ssid.psk"
      sync
      sudo umount /run/medinix-cfg-rw || true
      trap - EXIT
    fi
    sudo systemctl reload-or-restart iwd || true
    sudo iwctl station "$wdev" connect "$ssid" || true
  '';

  medinix-detect-gpu = pkgs.writeShellScriptBin "medinix-detect-gpu" ''
    set -eu
    has_nvidia=0
    has_intel_legacy=0
    has_intel_modern=0
    has_amd=0
    for dev in /sys/bus/pci/devices/*; do
      [ -r "$dev/class" ] || continue
      class="$(cat "$dev/class")"
      case "$class" in
        0x0300*|0x0380*) ;;
        *) continue ;;
      esac
      vendor="$(cat "$dev/vendor")"
      device="$(cat "$dev/device")"
      case "$vendor" in
        0x10de) has_nvidia=1 ;;
        0x1002) has_amd=1 ;;
        0x8086)
          case "$device" in
            0x19*|0x59*|0x3e*|0x9b*|0x8a*) has_intel_legacy=1 ;;
            *) has_intel_modern=1 ;;
          esac
          ;;
      esac
    done
    if [ "$has_nvidia" -eq 1 ]; then echo nvidia; fi
    if [ "$has_intel_legacy" -eq 1 ]; then echo intel-legacy; fi
    if [ "$has_intel_modern" -eq 1 ]; then echo intel-modern; fi
    if [ "$has_amd" -eq 1 ]; then echo amd; fi
    exit 0
  '';

  presetsJson = pkgs.writeText "medinix-installer-presets.json" (builtins.toJSON cfg.presets);

  medinix-install = pkgs.writeShellScriptBin "medinix-install" ''
        set -euo pipefail
        role=""
        host=""
        disk=""
        flake=""
        diskoAttr=""
        defaultDisk=""
        gpu=""

        choose_role() {
          local r="$1"
          local generic="$2"
          mapfile -t rows < <(jq -r --arg role "$r" 'to_entries[] | select(.value.role == $role) | "\(.key)|\(.value.label)"' "${presetsJson}")
          echo "Verfuegbare Profile:"
          local i=1
          local row
          for row in "''${rows[@]}"; do
            echo "  $i) ''${row#*|}"
            i=$((i + 1))
          done
          echo "  $i) $generic"
          local sel
          read -r -p "Auswahl [Nummer]: " sel
          case "$sel" in
            '''|*[!0-9]*)
              echo "Ungueltige Auswahl." >&2
              exit 2
              ;;
          esac
          if [ "$sel" -ge 1 ] && [ "$sel" -lt "$i" ]; then
            row="''${rows[$((sel - 1))]}"
            local key="''${row%%|*}"
            role="$r"
            host="$(jq -r --arg k "$key" '.[$k].flakeAttr' "${presetsJson}")"
            flake="${cfg.defaultFlake}"
            diskoAttr="$(jq -r --arg k "$key" '.[$k].diskoAttr // ""' "${presetsJson}")"
            defaultDisk="$(jq -r --arg k "$key" '.[$k].defaultDisk // ""' "${presetsJson}")"
          elif [ "$sel" -eq "$i" ]; then
            role="$r"
            diskoAttr=""
            defaultDisk=""
          else
            echo "Ungueltige Auswahl." >&2
            exit 2
          fi
        }

        while [ $# -gt 0 ]; do
          case "$1" in
            --role) role="$2"; shift 2 ;;
            --host) host="$2"; shift 2 ;;
            --disk) disk="$2"; shift 2 ;;
            --flake) flake="$2"; shift 2 ;;
            --gpu) gpu="$2"; shift 2 ;;
            *) echo "Unbekanntes Argument: $1" >&2; exit 2 ;;
          esac
        done

        if [ -z "$role" ]; then
          while true; do
            medinix-motd || true
            echo ""
            echo "mediNix Installer — Hauptmenue:"
            echo "  1) Server"
            echo "  2) Player"
            echo "  3) Generisches NixOS (Netz-Bootstrap: WLAN + SSH + mDNS + MOTD)"
            echo "  4) Onboarding-Hinweise (keine Secrets)"
            echo "  w) WLAN einrichten / Schluessel aendern (speichert auf MEDINIX_CFG)"
            echo "  r) Netzwerk-/IP-Status aktualisieren"
            echo "  s) Shell oeffnen"
            read -r -p "Auswahl: " choice || exit 0
            case "$choice" in
              1) choose_role server "Generischer Server"; break ;;
              2) choose_role player "Generischer Player"; break ;;
              3)
                role="default"
                host="medinix-bootstrap"
                break
                ;;
              4)
                ${medinix-onboard-guide}/bin/medinix-onboard-guide || true
                echo ""
                read -r -p "Enter fuer Hauptmenue ... " _ || true
                continue
                ;;
              w|W)
                medinix-wifi || true
                continue
                ;;
              r|R)
                continue
                ;;
              s|S)
                exit 0
                ;;
              *)
                echo "Ungueltige Auswahl."
                continue
                ;;
            esac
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
            read -r -p "Flake-Referenz [${cfg.defaultFlake}]: " flake
            if [ -z "$flake" ]; then
              flake="${cfg.defaultFlake}"
            fi
          fi
        fi

        gpu_values=""
        if [ -n "$gpu" ] && [ "$gpu" != "auto" ]; then
          gpu_values="$gpu"
        else
          gpu_values="$(${medinix-detect-gpu}/bin/medinix-detect-gpu || true)"
        fi
        gpu_primary="$(printf '%s\n' "$gpu_values" | sed '/^$/d' | head -n 1)"
        mapfile -t gpu_rest < <(printf '%s\n' "$gpu_values" | sed '/^$/d' | tail -n +2)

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
          if [ -n "$defaultDisk" ] && [ -b "$defaultDisk" ]; then
            echo "Vorgeschlagen: $defaultDisk"
            read -r -p "Ziel-Datentraeger [Nummer, Enter=$defaultDisk]: " dsel
            if [ -z "$dsel" ]; then
              disk="$defaultDisk"
            elif [[ "$dsel" =~ ^[0-9]+$ ]] && [ "$dsel" -ge 1 ] && [ "$dsel" -le "''${#disks[@]}" ]; then
              disk="''${disks[$((dsel - 1))]}"
            else
              disk="$dsel"
            fi
          else
            PS3="Ziel-Datentraeger [Nummer]: "
            select d in "''${disks[@]}"; do
              if [ -n "$d" ]; then
                disk="$d"
                break
              fi
            done
          fi
        fi

        if [ ! -b "$disk" ]; then
          echo "Ziel ist kein Blockgeraet: $disk" >&2
          exit 2
        fi

        echo "Rolle:  $role"
        echo "Host:   $host"
        echo "Disk:   $disk"
        if [ -n "$gpu_primary" ]; then
          gpu_summary="$gpu_primary"
          for g in "''${gpu_rest[@]}"; do
            gpu_summary="$gpu_summary + $g"
          done
          echo "GPU:    $gpu_summary"
        fi
        if [ "$role" != "default" ]; then
          echo "Flake:  $flake"
          if [ -n "$diskoAttr" ]; then
            echo "Disko:  $diskoAttr"
          fi
        fi
        read -r -p "Datentraeger $disk wird partitioniert und formatiert. Fortfahren? [j/N] " answer
        case "$answer" in
          j|J|ja|Ja|JA) ;;
          *) echo "Abgebrochen."; exit 1 ;;
        esac

        nix_env=()
        if [ -r /run/medinix/nix-access-tokens ] || sudo test -f /run/medinix/nix-access-tokens; then
          export NIX_CONFIG="include /run/medinix/nix-access-tokens"
          nix_env=(env NIX_CONFIG="$NIX_CONFIG")
        fi

        install_flake="$flake"
        if [ "$role" != "default" ] && [ -n "$gpu_primary" ]; then
          sudo mkdir -p /run/medinix-install
          accel_lines=""
          for g in "''${gpu_rest[@]}"; do
            accel_lines="$accel_lines \"$g\""
          done
          sudo tee /run/medinix-install/hardware-facts.nix >/dev/null <<GPUEOF
    { lib, ... }:
    {
      medinix.host.gpu.vendor = lib.mkForce "$gpu_primary";
      medinix.host.gpu.accelerators = lib.mkForce [ $accel_lines ];
    }
    GPUEOF
          target_url="$flake"
          case "$target_url" in
            path:*|git+*|github:*|https:*|file:*) ;;
            /*) target_url="path:$target_url" ;;
          esac
          sudo tee /run/medinix-install/flake.nix >/dev/null <<FLAKEEOF
    {
      inputs.target.url = "$target_url";
      outputs = { self, target }: {
        nixosConfigurations = builtins.mapAttrs (_name: cfg:
          cfg.extendModules { modules = [ ./hardware-facts.nix ]; }
        ) target.nixosConfigurations;
      };
    }
    FLAKEEOF
          install_flake="/run/medinix-install"
        fi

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
      users.allowNoPasswordLogin = ${lib.boolToString (authorizedKeys == "")};
      security.sudo.wheelNeedsPassword = false;

      environment.systemPackages = [
        (pkgs.writeShellScriptBin "medinix-motd" (builtins.readFile ./medinix-motd.sh))
        pkgs.iproute2
        pkgs.iw
      ];
      programs.bash.loginShellInit = "medinix-motd || true";

      nix.settings = {
        experimental-features = [ "nix-command" "flakes" ];
        trusted-users = [ "root" "medinix" ];
      };

      system.stateVersion = "26.05";
    }
    EOF
          sudo tee /mnt/etc/nixos/medinix-motd.sh >/dev/null <<'MOTDEOF'
    ${motdScript}
    MOTDEOF
          sudo chmod 0644 /mnt/etc/nixos/medinix-motd.sh
          sudo mkdir -p -m 0700 /mnt/var/lib/iwd
          # WLAN-Schluessel uebernehmen; uebrige /run/medinix-Dateien bleiben im RAM.
          shopt -s nullglob
          for f in /var/lib/iwd/*.psk; do
            sudo install -m 0600 "$f" /mnt/var/lib/iwd/
          done
          if [ -r /run/medinix/cluster-join.key ]; then
            sudo install -d -m 0755 /mnt/var/lib/medinix
            sudo install -m 0400 -o root -g root /run/medinix/cluster-join.key /mnt/var/lib/medinix/cluster-join.key
          fi
          sudo "''${nix_env[@]}" nixos-install --no-root-passwd
          if [ -r /run/medinix/authorized_keys ]; then
            target_uid="$(awk -F: '$1 == "medinix" { print $3; exit }' /mnt/etc/passwd 2>/dev/null || true)"
            target_gid="$(awk -F: '$1 == "medinix" { print $4; exit }' /mnt/etc/passwd 2>/dev/null || true)"
            target_home="$(awk -F: '$1 == "medinix" { print $6; exit }' /mnt/etc/passwd 2>/dev/null || true)"
            if [ -n "$target_uid" ] && [ -n "$target_gid" ] && [ -n "$target_home" ]; then
              sudo install -d -m 0700 -o "$target_uid" -g "$target_gid" "/mnt$target_home/.ssh"
              sudo install -m 0600 -o "$target_uid" -g "$target_gid" /run/medinix/authorized_keys "/mnt$target_home/.ssh/authorized_keys"
            fi
          fi
        else
          if [ -n "$diskoAttr" ]; then
            sudo "''${nix_env[@]}" disko --mode destroy,format,mount --flake "''${flake}#$diskoAttr"
          else
            sudo "''${nix_env[@]}" disko --mode destroy,format,mount --flake "''${flake}#$host"
          fi
          sudo "''${nix_env[@]}" nixos-install --flake "''${install_flake}#$host"
          if [ -r /run/medinix/cluster-join.key ]; then
            sudo install -d -m 0755 /mnt/var/lib/medinix
            sudo install -m 0400 -o root -g root /run/medinix/cluster-join.key /mnt/var/lib/medinix/cluster-join.key
          fi
        fi

        sudo install -d -m 0755 /mnt/var/lib/medinix
        ${medinix-onboard-guide}/bin/medinix-onboard-guide | sudo tee /mnt/var/lib/medinix/onboarding-checklist.txt >/dev/null
        sudo chmod 0644 /mnt/var/lib/medinix/onboarding-checklist.txt
        echo ""
        echo "Fertig. Onboarding-Hinweise (keine Secrets): /var/lib/medinix/onboarding-checklist.txt"
  '';
in
{
  # _0 foundation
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

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      # ── Any-Dongle-WLAN (iwd + systemd-networkd) ──────────────────────

      hardware.enableRedistributableFirmware = lib.mkDefault true;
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
      services.openssh = {
        enable = true;
        openFirewall = true;
        settings = {
          PermitRootLogin = "no";
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
        };
      };
      services.resolved = {
        enable = true;
        settings.Resolve.MulticastDNS = "yes";
      };

      # ── Rollen-Menue & CLI ────────────────────────────────────────────
      services.getty.autologinUser = lib.mkDefault "medinix";
      programs.bash.loginShellInit = ''
        medinix-motd || true
        if [ "$(tty 2>/dev/null)" = "/dev/tty1" ]; then
          medinix-install || true
        fi
      '';

      # ── Live-Filesystem & Boot ────────────────────────────────────────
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
    })

    # _2 security
    (lib.mkIf cfg.enable {
      networking.wireless.iwd = {
        enable = true;
        settings.General.EnableNetworkConfiguration = false;
      };
      boot.kernelPackages = lib.mkDefault pkgs.linuxPackages_latest;
      networking.useNetworkd = true;
      networking.useDHCP = false;
      networking.nftables.enable = lib.mkDefault true;

      networking.hostName = lib.mkDefault "medinix-installer";
      users.users.medinix = {
        isNormalUser = true;
        extraGroups = [ "wheel" ];
        openssh.authorizedKeys.keys = cfg.authorizedKeys;
      };
      users.users.root.hashedPassword = "!";
      users.allowNoPasswordLogin = lib.mkDefault (authorizedKeys == "");
      security.sudo.wheelNeedsPassword = false;
      networking.firewall.allowedUDPPorts = [ 5353 ];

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
      boot.loader.grub.enable = lib.mkDefault false;
    })

    (lib.mkIf cfg.enable (
      lib.optionalAttrs (options ? image && options.image ? repart) {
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
    ))
  ];
}

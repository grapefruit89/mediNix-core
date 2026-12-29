#!/usr/bin/env bash
# origin: 5-medinix-core/50-foundation/509-installer.nix:197-572 (main e0f8948, extrahiert #244)
# purpose: Live-Installer: Rolle/Host/Disk/GPU waehlen, disko/nixos-install oder generisches Bootstrap-NixOS installieren (Binary medinix-install)
# invocation: tty1-Autologin (loginShellInit) oder direkt; Args: --role/--host/--disk/--flake/--gpu (je Wert), sonst interaktives Menue
# contract: Env (Pflicht, vom Nix-Wrapper gesetzt): MEDINIX_INSTALL_PRESETS_JSON, MEDINIX_INSTALL_DEFAULT_FLAKE, MEDINIX_INSTALL_ONBOARD_GUIDE_BIN, MEDINIX_INSTALL_DETECT_GPU_BIN, MEDINIX_INSTALL_MOTD_SCRIPT, MEDINIX_INSTALL_AUTHORIZED_KEYS (oeffentliche Keys, JSON-quoted), MEDINIX_INSTALL_ALLOW_NO_PASSWORD_LOGIN (true/false). Exit: 2 ungueltiges Argument/Rolle/Auswahl/Hostname/Disk, 1 Abbruch vor Formatierung, 0 Shell-Menue/Ende (set -euo pipefail). State: partitioniert/formatiert Zieldisk nach Bestaetigung, schreibt /mnt, /run/medinix-install. Secrets: keine in Env/argv; liest nur vorhandene /run/medinix-Dateien (nix-access-tokens via NIX_CONFIG-Include, cluster-join.key, authorized_keys)
# used-by: 509-installer.nix loginShellInit + environment.systemPackages
# issue: #244 (Scripting-Umbau #248)
# status: active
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
      mapfile -t rows < <(jq -r --arg role "$r" 'to_entries[] | select(.value.role == $role) | "\(.key)|\(.value.label)"' "$MEDINIX_INSTALL_PRESETS_JSON")
      echo "Verfuegbare Profile:"
      local i=1
      local row
      for row in "${rows[@]}"; do
        echo "  $i) ${row#*|}"
        i=$((i + 1))
      done
      echo "  $i) $generic"
      local sel
      read -r -p "Auswahl [Nummer]: " sel
      case "$sel" in
        ''|*[!0-9]*)
          echo "Ungueltige Auswahl." >&2
          exit 2
          ;;
      esac
      if [ "$sel" -ge 1 ] && [ "$sel" -lt "$i" ]; then
        row="${rows[$((sel - 1))]}"
        local key="${row%%|*}"
        role="$r"
        host="$(jq -r --arg k "$key" '.[$k].flakeAttr' "$MEDINIX_INSTALL_PRESETS_JSON")"
        flake="$MEDINIX_INSTALL_DEFAULT_FLAKE"
        diskoAttr="$(jq -r --arg k "$key" '.[$k].diskoAttr // ""' "$MEDINIX_INSTALL_PRESETS_JSON")"
        defaultDisk="$(jq -r --arg k "$key" '.[$k].defaultDisk // ""' "$MEDINIX_INSTALL_PRESETS_JSON")"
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
            "$MEDINIX_INSTALL_ONBOARD_GUIDE_BIN" || true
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
        read -r -p "Flake-Referenz [$MEDINIX_INSTALL_DEFAULT_FLAKE]: " flake
        if [ -z "$flake" ]; then
          flake="$MEDINIX_INSTALL_DEFAULT_FLAKE"
        fi
      fi
    fi

    gpu_values=""
    if [ -n "$gpu" ] && [ "$gpu" != "auto" ]; then
      gpu_values="$gpu"
    else
      gpu_values="$("$MEDINIX_INSTALL_DETECT_GPU_BIN" || true)"
    fi
    gpu_primary="$(printf '%s\n' "$gpu_values" | sed '/^$/d' | head -n 1)"
    mapfile -t gpu_rest < <(printf '%s\n' "$gpu_values" | sed '/^$/d' | tail -n +2)

    if [ -z "$disk" ]; then
      mapfile -t disks < <(lsblk -dnpo NAME,TYPE,SIZE,MODEL | awk '$2 == "disk" { print $1 }')
      if [ "${#disks[@]}" -eq 0 ]; then
        echo "Keine Datentraeger gefunden." >&2
        exit 2
      fi
      echo "Verfuegbare Datentraeger:"
      i=1
      for d in "${disks[@]}"; do
        echo "  $i) $d ($(lsblk -dnpo SIZE,MODEL "$d" | tr -s ' '))"
        i=$((i + 1))
      done
      if [ -n "$defaultDisk" ] && [ -b "$defaultDisk" ]; then
        echo "Vorgeschlagen: $defaultDisk"
        read -r -p "Ziel-Datentraeger [Nummer, Enter=$defaultDisk]: " dsel
        if [ -z "$dsel" ]; then
          disk="$defaultDisk"
        elif [[ "$dsel" =~ ^[0-9]+$ ]] && [ "$dsel" -ge 1 ] && [ "$dsel" -le "${#disks[@]}" ]; then
          disk="${disks[$((dsel - 1))]}"
        else
          disk="$dsel"
        fi
      else
        PS3="Ziel-Datentraeger [Nummer]: "
        select d in "${disks[@]}"; do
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
      for g in "${gpu_rest[@]}"; do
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
      for g in "${gpu_rest[@]}"; do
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
        *[0-9]) p1="${disk}p1"; p2="${disk}p2" ;;
        *) p1="${disk}1"; p2="${disk}2" ;;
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

  networking.hostName = "${host}";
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
    openssh.authorizedKeys.keys = [ $MEDINIX_INSTALL_AUTHORIZED_KEYS ];
  };
  users.users.root.hashedPassword = "!";
  users.allowNoPasswordLogin = $MEDINIX_INSTALL_ALLOW_NO_PASSWORD_LOGIN;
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
      cat "$MEDINIX_INSTALL_MOTD_SCRIPT" | sudo tee /mnt/etc/nixos/medinix-motd.sh >/dev/null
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
      sudo "${nix_env[@]}" nixos-install --no-root-passwd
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
        sudo "${nix_env[@]}" disko --mode destroy,format,mount --flake "${flake}#$diskoAttr"
      else
        sudo "${nix_env[@]}" disko --mode destroy,format,mount --flake "${flake}#$host"
      fi
      sudo "${nix_env[@]}" nixos-install --flake "${install_flake}#$host"
      if [ -r /run/medinix/cluster-join.key ]; then
        sudo install -d -m 0755 /mnt/var/lib/medinix
        sudo install -m 0400 -o root -g root /run/medinix/cluster-join.key /mnt/var/lib/medinix/cluster-join.key
      fi
    fi

    sudo install -d -m 0755 /mnt/var/lib/medinix
    "$MEDINIX_INSTALL_ONBOARD_GUIDE_BIN" | sudo tee /mnt/var/lib/medinix/onboarding-checklist.txt >/dev/null
    sudo chmod 0644 /mnt/var/lib/medinix/onboarding-checklist.txt
    echo ""
    echo "Fertig. Onboarding-Hinweise (keine Secrets): /var/lib/medinix/onboarding-checklist.txt"

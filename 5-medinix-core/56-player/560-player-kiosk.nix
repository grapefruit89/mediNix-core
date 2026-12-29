# ---
# id: "player-kiosk"
# kind: module
# num: 560
# title: "TV-Kiosk-Player (Wayland Labwc, LAN-only)"
# status: active
# anchors: ["least-privilege", "separation-of-concerns", "blast-radius"]
# upstream: "intern"
# provides: ["player"]
# ---
# 56-player/560-player-kiosk.nix — hardwareunabhaengige Kiosk-Basis der
# LAN-only-Dekade 56-player. Die Kiosk-Basis kennt keine einzelnen Player-Apps:
# die App-Module 561-moonlight, 562-youtube, 563-fladder und 564-moonfin
# steuern ihre Startkommandos ueber `medinix.player.modeCommands` bei.
#
# Ein GUI-Dienst (Labwc als DRM-Kiosk auf tty1 mit genau einem
# Single-App-Kommando), kein X11/Desktop, kein Server-Stack. Der Host liefert
# die GPU-Familie ueber `medinix.host.gpu.vendor`; die passenden
# VA-API-/OpenCL-Variablen kommen aus `lib/gpu.nix`.
#
# Nur bei `medinix.player.enable = true` aktiv (Zero-Side-Effect fuer
# `nixosModules.default`).
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  p = cfg.player;

  gpuLib = import ../lib/gpu.nix { inherit lib pkgs; };
  gpuConfig = gpuLib.resolve cfg.host.gpu.vendor;

  kioskService = "medinix-player-kiosk";
  modeFile = "/run/medinix-player-mode";
  systemctlBin = "${pkgs.systemd}/bin/systemctl";

  remoteName = if p.remoteDevice != null then p.remoteDevice else "";

  # Labwc-Konfiguration: keine Xwayland-Persistenz, keine Desktopshell.
  labwcConfig = pkgs.runCommand "medinix-labwc-config" { } ''
    mkdir -p "$out"
    cat > "$out/rc.xml" <<'EOF'
    <?xml version="1.0"?>
    <labwc_config>
      <core>
        <xwaylandPersistence>no</xwaylandPersistence>
      </core>
      <windowRules>
        <windowRule identifier="*">
          <action name="Maximize" />
        </windowRule>
      </windowRules>
    </labwc_config>
    EOF
  '';

  defaultMode =
    if p.initialMode != "" then
      p.initialMode
    else if p.modes != [ ] then
      lib.head p.modes
    else
      "";

  # Dispatch-Interface: die App-Module liefern ihre Startkommandos in
  # `medinix.player.modeCommands`; die Basis baut daraus die case-Arme und
  # kennt die App-Namen nicht selbst.
  modeCases = lib.concatStringsSep "\n" (
    lib.concatMap (
      mode:
      lib.optional (lib.elem mode p.modes) ''
        ${lib.escapeShellArg mode})
          exec ${p.modeCommands.${mode}}
          ;;
      ''
    ) (builtins.attrNames p.modeCommands)
  );

  defaultKiosk = pkgs.writeShellScriptBin "medinix-player-kiosk" ''
    set -eu
    mode="$(${pkgs.coreutils}/bin/cat ${lib.escapeShellArg modeFile} 2>/dev/null || true)"
    if [ -z "$mode" ]; then
      mode=${lib.escapeShellArg defaultMode}
    fi
    case "$mode" in
    ${modeCases}
      *)
        echo "medinix-player-kiosk: unknown mode '$mode'" >&2
        exit 1
        ;;
    esac
  '';

  resolvedKioskCommand =
    if p.kioskCommand != "" then p.kioskCommand else "${defaultKiosk}/bin/medinix-player-kiosk";

  # Wrapper setzt XDG_RUNTIME_DIR auch ohne PAM-Env und startet Labwc als
  # Single-App-Session: endet das Kiosk-Kommando, endet Labwc (-> Restart).
  kioskLauncher = pkgs.writeShellScript "medinix-player-kiosk-launcher" ''
    set -eu
    export XDG_RUNTIME_DIR="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
    exec ${pkgs.labwc}/bin/labwc \
      -C ${lib.escapeShellArg (toString labwcConfig)} \
      -S ${lib.escapeShellArg resolvedKioskCommand}
  '';

  toggleLines = lib.concatStringsSep "\n" (map (code: "    ${toString code} => 1,") p.toggleKeyCodes);
  modesLines = lib.concatStringsSep "\n" (map (m: "    ${builtins.toJSON m},") p.modes);

  inputDaemon = pkgs.writeScriptBin "medinix-player-input" ''
    #!${pkgs.perl}/bin/perl
    use strict;
    use warnings;

    my $mode_file = ${builtins.toJSON modeFile};
    my $remote_name = ${builtins.toJSON remoteName};
    my $kiosk_service = ${builtins.toJSON "${kioskService}.service"};
    my $systemctl = ${builtins.toJSON systemctlBin};
    my %key_toggle = (
    ${toggleLines}
    );
    my @modes = (
    ${modesLines}
    );

    sub read_mode {
        if (open(my $in, "<", $mode_file)) {
            my $current = <$in> // "";
            chomp $current;
            close($in);
            return $current;
        }
        return "";
    }

    sub write_mode {
        my ($next) = @_;
        if (open(my $out, ">", $mode_file)) {
            print $out "$next\n";
            close($out);
            chmod 0644, $mode_file;
            return 1;
        }
        warn "cannot write $mode_file: $!\n";
        return 0;
    }

    sub kiosk_is_active {
        my $state = `$systemctl show -p ActiveState --value $kiosk_service 2>/dev/null`;
        chomp $state if defined $state;
        return defined $state && $state eq "active";
    }

    sub toggle_target {
        my $current = read_mode();
        return $modes[0] unless @modes;
        for my $i (0 .. $#modes) {
            if ($modes[$i] eq $current) {
                return $modes[($i + 1) % @modes];
            }
        }
        return $modes[0];
    }

    sub restart_kiosk {
        my ($next) = @_;
        return unless write_mode($next);
        my $rc = system($systemctl, "restart", $kiosk_service);
        print STDERR "medinix-player-input: mode=$next systemctl_rc=" . ($rc >> 8) . "\n";
    }

    sub drain_queued {
        my ($fds) = @_;
        my $desired;
        for my $path (keys %$fds) {
            my $fh = $fds->{$path}{fh};
            my $kind = $fds->{$path}{kind};
            while (1) {
                my $rin = "";
                vec($rin, fileno($fh), 1) = 1;
                my $rout = "";
                my $n = select($rout = $rin, undef, undef, 0);
                last unless $n;
                my $r = read($fh, my $buf, 24);
                last unless defined $r && $r == 24;
                my ($sec, $usec, $type, $code, $value) = unpack("q q S S l", $buf);
                next unless $type == 1 && $value == 1;
                if ($kind eq "remote" && $key_toggle{$code}) {
                    $desired = toggle_target();
                }
            }
        }
        return $desired;
    }

    sub set_target {
        my ($fds, $target) = @_;
        while (1) {
            if (read_mode() eq $target && kiosk_is_active()) {
                return;
            }
            restart_kiosk($target);
            my $queued = drain_queued($fds);
            return unless defined $queued;
            $target = $queued;
        }
    }

    sub find_devices {
        my %found;
        for my $path (glob("/sys/class/input/event*/device/name")) {
            open(my $fh, "<", $path) or next;
            my $name = <$fh>;
            close($fh);
            next unless defined $name;
            chomp $name;
            next unless $remote_name ne "" && $name eq $remote_name;
            if ($path =~ m{/sys/class/input/(event\d+)/device/name$}) {
                $found{"/dev/input/$1"} = "remote";
            }
        }
        return %found;
    }

    my %fds;
    while (1) {
        my %found = find_devices();
        for my $path (sort keys %found) {
            my $kind = $found{$path};
            if (exists $fds{$path} && $fds{$path}{kind} eq $kind) {
                next;
            }
            if (exists $fds{$path}) {
                close($fds{$path}{fh});
                delete $fds{$path};
            }
            open(my $fh, "<:raw", $path) or next;
            $fds{$path} = { fh => $fh, kind => $kind };
        }
        for my $path (keys %fds) {
            unless (exists $found{$path}) {
                close($fds{$path}{fh});
                delete $fds{$path};
            }
        }
        if (!keys %fds) {
            select(undef, undef, undef, 1);
            next;
        }
        my $rin = "";
        my %byfileno;
        for my $path (keys %fds) {
            my $fh = $fds{$path}{fh};
            my $fn = fileno($fh);
            vec($rin, $fn, 1) = 1;
            $byfileno{$fn} = $path;
        }
        my $rout = "";
        my $n = select($rout = $rin, undef, undef, 1);
        next unless $n;
        for my $fn (sort keys %byfileno) {
            next unless vec($rout, $fn, 1);
            my $path = $byfileno{$fn};
            my $fh = $fds{$path}{fh};
            next unless exists $fds{$path};
            my $r = read($fh, my $buf, 24);
            if (!defined $r || $r != 24) {
                close($fh);
                delete $fds{$path};
                next;
            }
            my ($sec, $usec, $type, $code, $value) = unpack("q q S S l", $buf);
            next unless $type == 1 && $value == 1;
            if ($fds{$path}{kind} eq "remote" && $key_toggle{$code}) {
                set_target(\%fds, toggle_target());
            }
        }
    }
  '';

  keymapDevice = if p.keymap.deviceName != null then p.keymap.deviceName else remoteName;

  keymapButtonRules = lib.mapAttrsToList (button: key: {
    src = "btn:${button}";
    dst = "key:${key}@kb";
  }) p.keymap.buttons;

  keymapDpadRules = [
    {
      src = "abs:hat0x:-1";
      dst = "key:${p.keymap.dpad.left}:1@kb";
    }
    {
      src = "abs:hat0x:0~";
      dst = "key:${p.keymap.dpad.left}:0@kb";
    }
    {
      src = "abs:hat0x:1";
      dst = "key:${p.keymap.dpad.right}:1@kb";
    }
    {
      src = "abs:hat0x:~0";
      dst = "key:${p.keymap.dpad.right}:0@kb";
    }
    {
      src = "abs:hat0y:-1";
      dst = "key:${p.keymap.dpad.up}:1@kb";
    }
    {
      src = "abs:hat0y:0~";
      dst = "key:${p.keymap.dpad.up}:0@kb";
    }
    {
      src = "abs:hat0y:1";
      dst = "key:${p.keymap.dpad.down}:1@kb";
    }
    {
      src = "abs:hat0y:~0";
      dst = "key:${p.keymap.dpad.down}:0@kb";
    }
  ];

  keymapRuleArgs = lib.concatMapStringsSep " \\\n      " (
    r: "--copy ${lib.escapeShellArg r.src} ${lib.escapeShellArg r.dst}"
  ) (keymapButtonRules ++ keymapDpadRules);

  keymapScript = pkgs.writeShellScriptBin "medinix-player-keymap" ''
    set -eu
    dev=""
    for f in /sys/class/input/event*/device/name; do
      [ -f "$f" ] || continue
      if [ "$(${pkgs.coreutils}/bin/cat "$f" 2>/dev/null || true)" = ${lib.escapeShellArg keymapDevice} ]; then
        ev="''${f#/sys/class/input/}"
        ev="''${ev%/device/name}"
        dev="/dev/input/$ev"
        break
      fi
    done
    if [ -z "$dev" ]; then
      echo "medinix-player-keymap: device ${keymapDevice} not present" >&2
      exit 1
    fi
    exec ${pkgs.evsieve}/bin/evsieve \
      --input "$dev" \
      ${keymapRuleArgs} \
      --output @kb name=${lib.escapeShellArg p.keymap.virtualKeyboardName}
  '';

  modePattern = lib.concatStringsSep "|" (map lib.escapeShellArg p.modes);

  activationModeText =
    if p.modes == [ ] then
      ''
        ${pkgs.coreutils}/bin/printf '%s\n' ${lib.escapeShellArg p.initialMode} > ${lib.escapeShellArg modeFile}
      ''
    else
      ''
        current="$(${pkgs.coreutils}/bin/cat ${lib.escapeShellArg modeFile} 2>/dev/null || true)"
        case "$current" in
          ${modePattern})
            mode="$current"
            ;;
          *)
            mode=${lib.escapeShellArg p.initialMode}
            ;;
        esac
        ${pkgs.coreutils}/bin/printf '%s\n' "$mode" > ${lib.escapeShellArg modeFile}
      '';
in
{
  # _0 foundation
  options.medinix.player = {
    enable = lib.mkEnableOption "LAN-only Wayland-TV-Kiosk (Labwc)";

    user = lib.mkOption {
      type = lib.types.str;
      default = "medinix";
      description = "Kiosk-Ausfuehrungsnutzer (unprivilegiert, Wayland-Sitzung).";
    };

    kioskCommand = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = ''
        Vollstaendiger Pfad zum Kiosk-Programm (ein ausfuehrbares Kommando),
        das Labwc als Single-App-Session startet. Leer (Default) = automatisch
        erzeugtes Kiosk-Kommando aus `medinix.player.modes` und den von den
        Player-App-Modulen beigesteuerten `medinix.player.modeCommands`.
      '';
    };

    modes = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = ''
        Geordnete Liste der Kiosk-Modi (z. B. fladder, moonfin, moonlight,
        youtube). Der Modus-Umschalter zykelt in dieser Reihenfolge; der Kiosk
        startet die Apps ueber den Dispatch aus 560-player-kiosk.nix.
        LAN-only (56-player).
      '';
    };

    initialMode = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Kiosk-Modus beim Booten bzw. bei jeder System-Aktivierung.";
    };

    remoteDevice = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        Exakter Linux-Eingabegeraetename (`/sys/class/input/event*/device/name`),
        dessen Tastendruecke den Kiosk umschalten. null = kein Umschalter.
      '';
    };

    toggleKeyCodes = lib.mkOption {
      type = lib.types.listOf lib.types.int;
      default = [ ];
      description = ''
        Linux-Keycodes, die zum naechsten Modus in `medinix.player.modes`
        weiterschalten (Zyklus, inkl. zurueck zum ersten Modus).
      '';
    };

    modeCommands = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = ''
        Dispatch-Interface der Player-App-Module: Abbildung Kiosk-Modusname auf
        das ausfuehrbare Startkommando. Die Kiosk-Basis kennt keine feste
        App-Liste; jedes App-Modul steuert seinen Eintrag bei.
      '';
    };

    # _2 security
    environment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = "Zusaetzliche Umgebungsvariablen fuer die Labwc-Kiosk-Sitzung.";
    };

    extraPackages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      description = "Zusaetzliche Pakete fuer die Player-Sitzung (System-Pakete).";
    };

    keymap = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Gamepad-zu-Tastatur-Uebersetzung (evsieve) fuer den Kiosk-Modus
          aktivieren, wenn `remoteDevice` gesetzt ist.
        '';
      };

      deviceName = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          Linux-Eingabegeraetename fuer die Tastatur-Uebersetzung.
          null = `medinix.player.remoteDevice` verwenden.
        '';
      };

      virtualKeyboardName = lib.mkOption {
        type = lib.types.str;
        default = "medinix-player-keyboard";
        description = "Name des virtuellen evsieve-Tastaturgeraets.";
      };

      buttons = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = {
          south = "enter";
          east = "backspace";
          north = "playpause";
          west = "f";
          tl = "rewind";
          tr = "fastforward";
          select = "menu";
          start = "kpenter";
          thumbl = "mute";
          thumbr = "f11";
          trigger_happy1 = "search";
          trigger_happy2 = "print";
          trigger_happy3 = "volumeup";
          trigger_happy4 = "volumedown";
        };
        description = ''
          Abbildung physischer Gamepad-Buttons (`btn:<name>`) auf Linux-
          Tastencodes (`key:<name>`) fuer Fladder/Moonfin.
        '';
      };

      dpad = {
        up = lib.mkOption {
          type = lib.types.str;
          default = "up";
        };
        down = lib.mkOption {
          type = lib.types.str;
          default = "down";
        };
        left = lib.mkOption {
          type = lib.types.str;
          default = "left";
        };
        right = lib.mkOption {
          type = lib.types.str;
          default = "right";
        };
      };
    };
  };

  config = lib.mkMerge [
    (lib.mkIf p.enable {
      users.users.medinix = lib.mkIf (p.user == "medinix") {
        isNormalUser = lib.mkDefault true;
        hashedPassword = lib.mkDefault "!";
        # User-Manager schon vor der ersten SSH-/Kiosk-Session starten, damit
        # PipeWire/WirePlumber und die Audio-Sockets beim Kiosk-Start bereit sind.
        linger = lib.mkDefault true;
        extraGroups = [
          "audio"
          "video"
          "input"
          "render"
        ];
      };

      environment.systemPackages = p.extraPackages;

      # PAM-Dienst fuer die Logind-Sitzung des Kiosk-Dienstes (DRM/Input-Zugriff).
      security.pam.services."medinix-kiosk" = {
        startSession = true;
        rules.session.systemd.enable = lib.mkDefault true;
      };
      security.rtkit.enable = true;
    })

    # _6 player
    (lib.mkIf p.enable {
      # ── Audio: PipeWire (ALSA + Pulse-Kompatibilitaet inkl. HDMI) ────────
      services.pipewire = {
        enable = true;
        alsa.enable = true;
        alsa.support32Bit = false;
        pulse.enable = true;
        wireplumber.enable = true;
      };
      services.pulseaudio.enable = lib.mkDefault false;

      # ── Wayland-Kiosk: EIN GUI-Dienst (Labwc), kein X11/DE ───────────────
      systemd.services.${kioskService} = {
        description = "mediNix Wayland TV-Kiosk (Labwc)";
        wantedBy = [ "graphical.target" ];
        conflicts = [ "getty@tty1.service" ];
        after = [
          "systemd-user-sessions.service"
          "plymouth-start.service"
          "plymouth-quit-wait.service"
          "systemd-logind.service"
          "getty@tty1.service"
          "network-online.target"
        ];
        before = [ "graphical.target" ];
        wants = [
          "dbus.socket"
          "systemd-logind.service"
          "plymouth-quit.service"
          "network-online.target"
        ];
        unitConfig.StartLimitIntervalSec = 0;
        "environment" =
          gpuConfig.env
          // p.environment
          // {
            QT_QPA_PLATFORM = "wayland";
            XDG_SESSION_TYPE = "wayland";
          };
        serviceConfig = {
          User = p.user;
          PAMName = "medinix-kiosk";
          TTYPath = "/dev/tty1";
          TTYReset = "yes";
          TTYVHangup = "yes";
          TTYVTDisallocate = "yes";
          StandardInput = "tty-fail";
          StandardOutput = "journal";
          StandardError = "journal";
          IgnoreSIGPIPE = false;
          UtmpIdentifier = "%n";
          UtmpMode = "user";
          ExecStart = "${kioskLauncher}";
          Restart = "always";
          RestartSec = "2s";
          TimeoutStopSec = "2s";
        };
      };

      # Kiosk nach Netzwerk-Start neu starten (Player brauchen Netzzugang).
      services.networkd-dispatcher = {
        enable = true;
        rules."player-network-ready" = {
          onState = [ "routable" ];
          script = ''
            #!/bin/sh
            ${pkgs.systemd}/bin/systemctl --no-block try-restart ${kioskService}.service || true
          '';
        };
      };

      systemd.services."getty@tty1".enable = false;
      systemd.services."autovt@tty1".enable = false;

      # Power-Taste im TV-Kiosk: sauberer Suspend statt Herunterfahren.
      services.logind.settings.Login.HandlePowerKey = lib.mkDefault "suspend";

      system.activationScripts.medinix-player-mode = {
        deps = [ ];
        text = ''
          ${activationModeText}
          ${pkgs.coreutils}/bin/chmod 0644 ${lib.escapeShellArg modeFile}
          ${config.systemd.package}/bin/systemctl restart ${kioskService} || true
        '';
      };
    })

    (lib.mkIf (p.enable && p.remoteDevice != null) {
      systemd.services."medinix-player-input" = {
        description = "mediNix Player: Modus-Umschalter (Eingabegeraet)";
        wantedBy = [ "multi-user.target" ];
        after = [ "local-fs.target" ];
        serviceConfig = {
          ExecStart = "${inputDaemon}/bin/medinix-player-input";
          Restart = "always";
          RestartSec = 2;
        };
      };
    })

    (lib.mkIf (p.enable && p.keymap.enable && keymapDevice != "") {
      systemd.services."medinix-player-keymap" = {
        description = "mediNix Player: Gamepad-zu-Tastatur (evsieve)";
        wantedBy = [ "multi-user.target" ];
        after = [ "local-fs.target" ];
        serviceConfig = {
          ExecStart = "${keymapScript}/bin/medinix-player-keymap";
          Restart = "always";
          RestartSec = 2;
        };
      };
    })

    # _7 maintenance
    (lib.mkIf p.enable {
      # Altprofil der entfernten Jellyfin-Desktop-App restlos loeschen.
      systemd.tmpfiles.rules = [
        "R /var/lib/medinix/jellyfin-desktop"
      ];
    })

    # _9 guardrails
    (lib.mkIf p.enable {
      assertions = [
        {
          assertion = cfg.host.gpu.vendor != "none";
          tag = "mediNix-player-560";
          message = ''
            [mediNix/56-player] medinix.player.enable = true verlangt eine
            explizite GPU-Familie (medinix.host.gpu.vendor != "none").
            Kein stiller CPU-Fallback im Kiosk-Player.
          '';
        }
        {
          assertion = config.users.users ? ${p.user};
          tag = "mediNix-player-560";
          message = ''
            [mediNix/56-player] medinix.player.user = "${p.user}" existiert nicht
            in users.users. Entweder den Nutzer anlegen oder "medinix" nutzen.
          '';
        }
        {
          assertion = p.kioskCommand != "" || p.modes != [ ];
          tag = "mediNix-player-560";
          message = ''
            [mediNix/56-player] medinix.player braucht entweder ein explizites
            kioskCommand oder eine nicht-leere Modusliste `medinix.player.modes`.
          '';
        }
        {
          assertion = lib.all (m: builtins.hasAttr m p.modeCommands) p.modes;
          tag = "mediNix-player-560";
          message = ''
            [mediNix/56-player] medinix.player.modes erlaubt nur Modi, deren
            Startkommando ein Player-App-Modul beisteuert:
            ${lib.concatStringsSep ", " (builtins.attrNames p.modeCommands)}.
          '';
        }
        {
          assertion = builtins.length p.modes == builtins.length (lib.unique p.modes);
          tag = "mediNix-player-560";
          message = ''
            [mediNix/56-player] medinix.player.modes darf keine Duplikate enthalten.
          '';
        }
        {
          assertion = p.modes == [ ] || builtins.elem p.initialMode p.modes;
          tag = "mediNix-player-560";
          message = ''
            [mediNix/56-player] medinix.player.initialMode muss in
            medinix.player.modes enthalten sein.
          '';
        }
        {
          assertion = p.remoteDevice == null || (p.remoteDevice != "" && p.toggleKeyCodes != [ ]);
          tag = "mediNix-player-560";
          message = ''
            [mediNix/56-player] medinix.player.remoteDevice benoetigt einen
            nicht-leeren Geraetenamen sowie mindestens einen toggleKeyCode.
          '';
        }
      ];
    })
  ];
}

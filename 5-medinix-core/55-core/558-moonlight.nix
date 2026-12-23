# ---
# id: "moonlight"
# kind: module
# num: 558
# title: "Player-Modi, Modus-Umschalter und Moonlight-Konfiguration"
# status: active
# anchors: ["separation-of-concerns", "least-privilege"]
# upstream: "github:moonlight-stream/moonlight-qt"
# changelog: "https://github.com/moonlight-stream/moonlight-qt/releases"
# version_source: "nixpkgs"
# provides: ["moonlight"]
# requires: ["player"]
# package: "moonlight-qt"
# ---
# 55-core/558-moonlight.nix — host-agnostische Player-Modi und der
# Modus-Umschalter (`medinix-player-input`) fuer den Wayland-Kiosk aus
# 557-player.nix.
#
# Der Host liefert die Modusliste (`medinix.player.modes`), den Startmodus
# (`medinix.player.initialMode`) und das Kiosk-Kommando (`kioskCommand`).
# Ein optionaler Dienst liest Tasten einer Linux-Eingabequelle (z. B.
# Stadia-Controller) und zykelt per `toggleKeyCodes` durch die Modusliste;
# danach schreibt er `/run/medinix-player-mode` und startet den Kiosk-Dienst
# neu. Die Moonlight-Parameter (Server, App, Stream-Argumente) werden hier
# deklarativ bereitgestellt und vom Host-Kiosk-Kommando verwendet.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  p = config.medinix.player;
  cfg = p.moonlight;

  systemctlBin = "${pkgs.systemd}/bin/systemctl";
  modeFile = "/run/medinix-player-mode";
  kioskService = "medinix-player-kiosk.service";

  remoteName = if p.remoteDevice != null then p.remoteDevice else "";

  toggleLines = lib.concatStringsSep "\n" (map (code: "    ${toString code} => 1,") p.toggleKeyCodes);

  modesLines = lib.concatStringsSep "\n" (map (m: "    ${builtins.toJSON m},") p.modes);

  inputDaemon = pkgs.writeScriptBin "medinix-player-input" ''
    #!${pkgs.perl}/bin/perl
    use strict;
    use warnings;

    my $mode_file = ${builtins.toJSON modeFile};
    my $remote_name = ${builtins.toJSON remoteName};
    my $kiosk_service = ${builtins.toJSON kioskService};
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
        my $rin = "";
        my %byfileno;
        for my $path (keys %fds) {
            my $fh = $fds{$path}{fh};
            my $fn = fileno($fh);
            vec($rin, $fn, 1) = 1;
            $byfileno{$fn} = $path;
        }
        if (!keys %fds) {
            select(undef, undef, undef, 1);
            next;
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
in
{
  options.medinix.player = {
    modes = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = ''
        Geordnete Liste der Kiosk-Modi (Namen der Player-Apps). Der
        Modus-Umschalter zykelt in dieser Reihenfolge durch die Liste.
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

    moonlight = {
      enable = lib.mkEnableOption "Moonlight-Konfiguration im mediNix-Player (Sunshine-Streaming)";

      package = lib.mkOption {
        type = lib.types.nullOr lib.types.package;
        default = null;
        defaultText = lib.literalExpression "null";
        description = ''
          Optionales Paket-Override fuer Moonlight.
          null = `pkgs.moonlight-qt` aus nixpkgs.
        '';
      };

      server = lib.mkOption {
        type = lib.types.str;
        default = "";
        description = "Adresse (IP oder Hostname) des Sunshine-Servers.";
      };

      app = lib.mkOption {
        type = lib.types.str;
        default = "Desktop";
        description = "Name der Sunshine-App, die Moonlight streamen soll.";
      };

      streamArgs = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "--1080"
          "--fps"
          "60"
          "--bitrate"
          "25000"
          "--video-codec"
          "H.264"
          "--video-decoder"
          "hardware"
          "--display-mode"
          "fullscreen"
          "--audio-config"
          "stereo"
        ];
        description = "Zusaetzliche Argumente fuer `moonlight stream` (vor Server und App).";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = p.enable;
        tag = "mediNix-moonlight-558";
        message = ''
          [mediNix/55-core] medinix.player.moonlight.enable = true setzt
          medinix.player.enable = true voraus (Wayland-Kiosk aus 557-player).
        '';
      }
      {
        assertion = cfg.server != "";
        tag = "mediNix-moonlight-558";
        message = ''
          [mediNix/55-core] medinix.player.moonlight.server darf nicht leer sein.
        '';
      }
      {
        assertion = cfg.app != "";
        tag = "mediNix-moonlight-558";
        message = ''
          [mediNix/55-core] medinix.player.moonlight.app darf nicht leer sein.
        '';
      }
      {
        assertion = p.modes != [ ];
        tag = "mediNix-moonlight-558";
        message = ''
          [mediNix/55-core] medinix.player.modes darf nicht leer sein.
        '';
      }
      {
        assertion = builtins.length p.modes == builtins.length (lib.unique p.modes);
        tag = "mediNix-moonlight-558";
        message = ''
          [mediNix/55-core] medinix.player.modes darf keine Duplikate enthalten.
        '';
      }
      {
        assertion = builtins.elem p.initialMode p.modes;
        tag = "mediNix-moonlight-558";
        message = ''
          [mediNix/55-core] medinix.player.initialMode muss in
          medinix.player.modes enthalten sein.
        '';
      }
      {
        assertion = p.remoteDevice == null || (p.remoteDevice != "" && p.toggleKeyCodes != [ ]);
        tag = "mediNix-moonlight-558";
        message = ''
          [mediNix/55-core] medinix.player.remoteDevice benoetigt einen
          nicht-leeren Geraetenamen sowie mindestens einen toggleKeyCode.
        '';
      }
    ];

    systemd.services."medinix-player-input" = lib.mkIf (p.remoteDevice != null) {
      description = "mediNix Player: Modus-Umschalter (Eingabegeraet)";
      wantedBy = [ "multi-user.target" ];
      after = [ "local-fs.target" ];
      serviceConfig = {
        ExecStart = "${inputDaemon}/bin/medinix-player-input";
        Restart = "always";
        RestartSec = 2;
      };
    };

    system.activationScripts.medinix-player-mode = {
      deps = [ ];
      text = ''
        current="$(${pkgs.coreutils}/bin/cat ${lib.escapeShellArg modeFile} 2>/dev/null || true)"
        case "$current" in
          ${lib.concatStringsSep "|" (map lib.escapeShellArg p.modes)})
            mode="$current"
            ;;
          *)
            mode=${lib.escapeShellArg p.initialMode}
            ;;
        esac
        printf '%s\n' "$mode" > ${lib.escapeShellArg modeFile}
        chmod 0644 ${lib.escapeShellArg modeFile}
        ${config.systemd.package}/bin/systemctl restart ${kioskService} || true
      '';
    };
  };
}

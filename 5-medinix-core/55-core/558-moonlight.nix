# ---
# id: "moonlight"
# kind: module
# num: 558
# title: "Moonlight-Kiosk (Sunshine-Streaming im mediNix-Player)"
# status: active
# anchors: ["separation-of-concerns", "least-privilege"]
# upstream: "github:moonlight-stream/moonlight-qt"
# changelog: "https://github.com/moonlight-stream/moonlight-qt/releases"
# version_source: "nixpkgs"
# provides: ["moonlight"]
# requires: ["player"]
# package: "moonlight-qt"
# ---
# 55-core/558-moonlight.nix — host-agnostische Moonlight-Erweiterung fuer den
# mediNix-Player (557-player.nix).
#
# Der Player erhaelt einen zweiten Kiosk-Modus: Moonlight streamt eine App vom
# Sunshine-Host. Ein optionaler Dienst liest Tasten einer Linux-Eingabequelle
# (Fernbedienung oder Controller): Fernbedienungstasten schalten gezielt
# zwischen Jellyfin und Moonlight um; ein aktiver Controller (Geraet erscheint
# oder sendet eine Taste) schaltet automatisch auf Moonlight. Saemtliche
# host-spezifischen Werte (Sunshine-Adresse, App-Name, Geraetenamen,
# Tastencodes, Startmodus) kommen ueber `medinix.player.moonlight.*` aus der
# Host-Konfiguration.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  p = config.medinix.player;
  cfg = p.moonlight;

  moonlightPackage = if cfg.package != null then cfg.package else pkgs.moonlight-qt;
  systemctlBin = "${pkgs.systemd}/bin/systemctl";
  modeFile = "/run/medinix-player-mode";
  moonlightLog = "/tmp/medinix-player-moonlight.log";
  cageService = "cage-tty1.service";

  remoteName = if cfg.remoteDevice != null then cfg.remoteDevice else "";
  controllerName = if cfg.controllerDevice != null then cfg.controllerDevice else "";

  keyLines = lib.concatStringsSep "\n" (
    map (code: "    ${toString code} => \"jellyfin\",") cfg.jellyfinKeyCodes
    ++ map (code: "    ${toString code} => \"moonlight\",") cfg.moonlightKeyCodes
  );

  toggleLines = lib.concatStringsSep "\n" (
    map (code: "    ${toString code} => 1,") cfg.toggleKeyCodes
  );

  kioskLauncher = pkgs.writeShellScriptBin "medinix-player-kiosk" ''
    mode="$(cat ${lib.escapeShellArg modeFile} 2>/dev/null || true)"
    if [ -z "$mode" ]; then
      mode=${lib.escapeShellArg cfg.initialMode}
    fi
    if [ "$mode" = "moonlight" ]; then
      exec >${lib.escapeShellArg moonlightLog} 2>&1
      exec ${moonlightPackage}/bin/moonlight stream \
        ${lib.escapeShellArgs cfg.streamArgs} \
        ${lib.escapeShellArg cfg.server} \
        ${lib.escapeShellArg cfg.app}
    fi
    exec ${pkgs.jellyfin-desktop}/bin/jellyfin-desktop \
      ${lib.escapeShellArgs p.jellyfinArgs} \
      --config-dir ${lib.escapeShellArg p.configDir}
  '';

  inputDaemon = pkgs.writeScriptBin "medinix-player-input" ''
    #!${pkgs.perl}/bin/perl
    use strict;
    use warnings;

    my $mode_file = ${builtins.toJSON modeFile};
    my $remote_name = ${builtins.toJSON remoteName};
    my $controller_name = ${builtins.toJSON controllerName};
    my $cage_service = ${builtins.toJSON cageService};
    my $systemctl = ${builtins.toJSON systemctlBin};
    my %key_target = (
    ${keyLines}
    );
    my %key_toggle = (
    ${toggleLines}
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

    sub cage_is_active {
        my $state = `$systemctl show -p ActiveState --value $cage_service 2>/dev/null`;
        chomp $state if defined $state;
        return defined $state && $state eq "active";
    }

    sub toggle_target {
        my $current = read_mode();
        return $current eq "jellyfin" ? "moonlight" : "jellyfin";
    }

    sub restart_cage {
        my ($next) = @_;
        return unless write_mode($next);
        my $rc = system($systemctl, "restart", $cage_service);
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
                if ($kind eq "remote") {
                    if ($key_toggle{$code}) {
                        $desired = toggle_target();
                    } elsif (exists $key_target{$code}) {
                        $desired = $key_target{$code};
                    }
                } elsif ($kind eq "controller") {
                    $desired = "moonlight";
                }
            }
        }
        return $desired;
    }

    sub set_target {
        my ($fds, $target) = @_;
        while (1) {
            if (read_mode() eq $target && cage_is_active()) {
                return;
            }
            restart_cage($target);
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
            my $kind;
            if ($remote_name ne "" && $name eq $remote_name) {
                $kind = "remote";
            } elsif ($controller_name ne "" && $name eq $controller_name) {
                $kind = "controller";
            }
            next unless defined $kind;
            if ($path =~ m{/sys/class/input/(event\d+)/device/name$}) {
                $found{"/dev/input/$1"} = $kind;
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
            my $kind = $fds{$path}{kind};
            my $r = read($fh, my $buf, 24);
            if (!defined $r || $r != 24) {
                close($fh);
                delete $fds{$path};
                next;
            }
            my ($sec, $usec, $type, $code, $value) = unpack("q q S S l", $buf);
            next unless $type == 1 && $value == 1;
            if ($kind eq "remote") {
                if ($key_toggle{$code}) {
                    set_target(\%fds, toggle_target());
                } elsif (exists $key_target{$code}) {
                    set_target(\%fds, $key_target{$code});
                }
            } elsif ($kind eq "controller") {
                set_target(\%fds, "moonlight");
            }
        }
    }
  '';
in
{
  options.medinix.player.moonlight = {
    enable = lib.mkEnableOption "Moonlight-Kiosk-Modus im mediNix-Player (Sunshine-Streaming)";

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

    initialMode = lib.mkOption {
      type = lib.types.enum [
        "jellyfin"
        "moonlight"
      ];
      default = "jellyfin";
      description = "Kiosk-Modus beim Booten bzw. bei jeder System-Aktivierung.";
    };

    remoteDevice = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        Exakter Linux-Eingabegeraetename (`/sys/class/input/event*/device/name`),
        dessen Tastendruecke den Kiosk umschalten. null = kein Fernbedienungs-Umschalter.
      '';
    };

    controllerDevice = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        Exakter Linux-Eingabegeraetename eines Controllers
        (`/sys/class/input/event*/device/name`). Erscheint das Geraet oder sendet
        es eine Taste, schaltet der Kiosk automatisch auf Moonlight.
        null = keine automatische Controller-Umschaltung.
      '';
    };

    jellyfinKeyCodes = lib.mkOption {
      type = lib.types.listOf lib.types.int;
      default = [ ];
      description = "Linux-Keycodes, die auf den Jellyfin-Modus schalten.";
    };

    moonlightKeyCodes = lib.mkOption {
      type = lib.types.listOf lib.types.int;
      default = [ ];
      description = "Linux-Keycodes, die auf den Moonlight-Modus schalten.";
    };

    toggleKeyCodes = lib.mkOption {
      type = lib.types.listOf lib.types.int;
      default = [ ];
      description = ''
        Linux-Keycodes, die zwischen Jellyfin- und Moonlight-Modus umschalten
        (Toggle statt festem Ziel). Darf nicht mit jellyfinKeyCodes oder
        moonlightKeyCodes ueberlappen.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = p.enable;
        tag = "mediNix-moonlight-558";
        message = ''
          [mediNix/55-core] medinix.player.moonlight.enable = true setzt
          medinix.player.enable = true voraus (cage-Kiosk aus 557-player).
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
        assertion =
          cfg.remoteDevice == null
          || (
            cfg.remoteDevice != ""
            && (cfg.jellyfinKeyCodes != [ ] || cfg.moonlightKeyCodes != [ ] || cfg.toggleKeyCodes != [ ])
          );
        tag = "mediNix-moonlight-558";
        message = ''
          [mediNix/55-core] medinix.player.moonlight.remoteDevice benoetigt einen
          nicht-leeren Geraetenamen sowie mindestens einen Keycode in
          jellyfinKeyCodes, moonlightKeyCodes oder toggleKeyCodes.
        '';
      }
      {
        assertion = cfg.controllerDevice == null || cfg.controllerDevice != "";
        tag = "mediNix-moonlight-558";
        message = ''
          [mediNix/55-core] medinix.player.moonlight.controllerDevice darf nicht
          leer sein (null = aus).
        '';
      }
      {
        assertion =
          builtins.length (
            builtins.filter (
              code: builtins.elem code cfg.jellyfinKeyCodes || builtins.elem code cfg.moonlightKeyCodes
            ) cfg.toggleKeyCodes
          ) == 0
          &&
            builtins.length (
              builtins.filter (code: builtins.elem code cfg.jellyfinKeyCodes) cfg.moonlightKeyCodes
            ) == 0;
        tag = "mediNix-moonlight-558";
        message = ''
          [mediNix/55-core] medinix.player.moonlight: ein Keycode darf nicht
          gleichzeitig Jellyfin, Moonlight und/oder Toggle zugeordnet sein.
        '';
      }
    ];

    services.cage.program = "${kioskLauncher}/bin/medinix-player-kiosk";

    systemd.services."cage-tty1".serviceConfig.TimeoutStopSec = lib.mkDefault "2s";

    systemd.services."medinix-player-input" =
      lib.mkIf (cfg.remoteDevice != null || cfg.controllerDevice != null)
        {
          description = "mediNix Player: Eingabe-Umschalter (Fernbedienung/Controller)";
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
        printf '%s\n' ${lib.escapeShellArg cfg.initialMode} > ${lib.escapeShellArg modeFile}
        chmod 0644 ${lib.escapeShellArg modeFile}
        ${config.systemd.package}/bin/systemctl restart ${cageService} || true
      '';
    };
  };
}

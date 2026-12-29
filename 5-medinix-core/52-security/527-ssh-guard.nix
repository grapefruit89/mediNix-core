# ---
# id: "ssh-guard"
# kind: module
# num: 527
# title: "SSH-Aussperrschutz: Assertions für Port, Key und Policy"
# status: active
# anchors: ["defense-in-depth", "poka-yoke"]
# upstream: "intern"
# provides: ["ssh-guard"]
# ---
# Aussperren ist der einzige Fehler, der das Projekt toetet: ohne SSH kommt
# niemand mehr auf den Host, auch kein Rollback. Dieses Modul macht daraus
# eine Build-Bedingung.
#
# Zwei Schichten:
#   1. Assertions (Build): ein Port, der nicht in der Firewall steht, ein
#      leerer Key, ein Platzhalter, Passwort-Auth oder ein zweiter SSH-Weg
#      brechen den Build — VOR dem Switch.
#   2. Laufzeit-Timer (alle 15 min): sshd laeuft, lauscht auf jedem Port,
#      die effektive Policy ist passwortlos, und fuer jeden Admin-User liegt
#      ein Key. Ein Fehlschlag landet ueber OnFailure bei ntfy.
#
# Die Firewall-Klammer ist der eigentliche Punkt: `openssh.ports` und
# `allowedTCPPorts`/`zones.tcpPorts` sind getrennte Optionen. Wer eine davon
# aendert und die andere vergisst, sperrt sich aus — ohne Fehlermeldung.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix.security.sshGuard;
  ssh = config.services.openssh;
  zones = config.medinix.security.zones;
  ntfy = config.medinix.observability.ntfy;
  internal = config.medinix.security.internalCidrs;

  active = cfg.enable && ssh.enable;
  hostManaged = config.medinix.role != "none";

  # Login-faehige User mit Key. root zaehlt nur, wenn PermitRootLogin es
  # erlaubt — sonst ist ein root-Key ein toter Weg, kein Rettungsanker.
  keyUsersOf =
    u:
    (u.openssh.authorizedKeys.keys or [ ]) != [ ] || (u.openssh.authorizedKeys.keyFiles or [ ]) != [ ];

  rootCounts = (ssh.settings.PermitRootLogin or "no") != "no";
  adminKeyUsers = builtins.filter (
    name: builtins.hasAttr name config.users.users && keyUsersOf config.users.users.${name}
  ) cfg.adminUsers;
  keyUserNames =
    adminKeyUsers
    ++ lib.optional (
      rootCounts && builtins.hasAttr "root" config.users.users && keyUsersOf config.users.users.root
    ) "root";

  allKeys =
    lib.concatMap (name: config.users.users.${name}.openssh.authorizedKeys.keys or [ ]) (
      builtins.filter (name: builtins.hasAttr name config.users.users) (keyUserNames ++ cfg.adminUsers)
    )
    ++ (config.users.users.root.openssh.authorizedKeys.keys or [ ]);

  sshPorts = ssh.ports;
  firewallPorts = config.networking.firewall.allowedTCPPorts;
  zonePorts = zones.tcpPorts;

  installerWithoutKeys = config.medinix.installer.enable && allKeys == [ ];
  missingFromFirewall = builtins.filter (p: !(builtins.elem p firewallPorts)) sshPorts;
  missingFromZones = builtins.filter (p: !(builtins.elem p zonePorts)) sshPorts;
  firewallClaims = (config.networking.firewall.enable or false) && !zones.enable;

  # Laufzeitprobe: dieselben Bedingungen, aber am laufenden System.
  guard = pkgs.writeShellApplication {
    name = "mediNix-ssh-guard";
    runtimeInputs = [
      pkgs.openssh
      pkgs.getent
      pkgs.iproute2
      pkgs.systemd
      pkgs.gnugrep
      pkgs.gnused
      pkgs.coreutils
    ];
    text = ''
      set -uo pipefail
      fail=0

      # 1) Konfiguration ist syntaktisch und semantisch ladbar.
      if ! sshd -t; then
        echo "FAIL: sshd -t lehnt die Konfiguration ab" >&2
        fail=1
      fi

      # 2) Der Dienst laeuft.
      if ! systemctl is-active --quiet sshd; then
        echo "FAIL: sshd.service ist nicht aktiv" >&2
        fail=1
      fi

      # 3) Jeder konfigurierte Port lauscht wirklich.
      ports=( ${lib.concatMapStringsSep " " toString sshPorts} )
      for p in "''${ports[@]}"; do
        if ! ss -H -tln | grep -qE "[:.]''${p}[[:space:]]"; then
          echo "FAIL: sshd lauscht nicht auf Port ''${p}" >&2
          fail=1
        fi
      done

      # 4) Die effektive Policy ist passwortlos.
      effective="$(sshd -T 2>/dev/null || true)"
      for want in "passwordauthentication no" "kbdinteractiveauthentication no"; do
        if ! printf '%s\n' "$effective" | grep -qix "$want"; then
          echo "FAIL: effektive sshd-Policy verletzt: $want" >&2
          fail=1
        fi
      done
      if printf '%s\n' "$effective" | grep -qix "permitrootlogin yes"; then
        echo "FAIL: PermitRootLogin=yes ist verboten" >&2
        fail=1
      fi

      # 5) Fuer jeden Admin-User liegt ein Key.
      users=( ${lib.concatMapStringsSep " " (n: lib.escapeShellArg n) cfg.adminUsers} )
      for u in "''${users[@]}"; do
        home="$(getent passwd "$u" | cut -d: -f6 || true)"
        if [ -z "$home" ]; then
          echo "FAIL: Admin-User $u existiert nicht" >&2
          fail=1
          continue
        fi
        if [ ! -s "$home/.ssh/authorized_keys" ] && [ ! -s "/etc/ssh/authorized_keys.d/$u" ]; then
          echo "FAIL: kein Key fuer $u" >&2
          fail=1
        fi
      done

      if [ "$fail" -ne 0 ]; then
        echo "SSH-GUARD: Aussperrgefahr erkannt" >&2
        exit 1
      fi
      echo "SSH-GUARD ok: ${
        lib.concatMapStringsSep ", " toString sshPorts
      } auf ${toString (builtins.length cfg.adminUsers)} Admin-User, passwortlos"
    '';
  };
  allowUsersOk =
    let
      allow = ssh.settings.AllowUsers or null;
    in
    allow == null || allow == [ ] || lib.any (u: builtins.elem u allow) keyUserNames;
in
{
  # _0 foundation
  options.medinix.security.sshGuard = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        SSH-Aussperrschutz: Build-Assertions fuer Port/Key/Policy und ein
        Laufzeit-Timer, der den laufenden sshd prueft. Abschalten ist nur fuer
        Hosts ohne SSH sinnvoll.
      '';
    };

    adminUsers = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "medinix" ];
      description = ''
        Login-faehige Admin-User. Fuer jeden muss ein Key existieren; keiner
        davon darf ein Platzhalter sein.
      '';
    };

    allowDisable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Erlaubt, sshd auf einem Host mit aktivem Profil abzuschalten. Default
        false: ein Host, der per SSH verwaltet wird, darf sich den Zugang nicht
        selbst nehmen. Nur fuer Kiosk-/Appliance-Hosts setzen.
      '';
    };

    minKeys = lib.mkOption {
      type = lib.types.int;
      default = 1;
      description = "Mindestanzahl autorisierter SSH-Keys fuer Admin-/Root-Login.";
    };

  };

  # _2 security
  config = lib.mkMerge [
    (lib.mkIf active {
      # ── Port 22 nur aus internen Netzen ──────────────────────────────
      # Dein WireGuard sitzt im Router: ein VPN-Client kommt als RFC1918-
      # Adresse an, nie als WAN-Adresse. Deshalb ist die Whitelist zugleich
      # die VPN-Freigabe. WAN-Verkehr auf den SSH-Ports wird verworfen —
      # auch dann, wenn jemand spaeter allowedTCPPorts erweitert oder die
      # Zonen-Firewall abschaltet. `drop` ist final, `accept` aus einer
      # anderen Base-Chain koennte das nicht verhindern.
      networking.nftables.tables.medinix_ssh = lib.mkIf config.networking.nftables.enable {
        family = "inet";
        content = ''
          chain input {
            type filter hook input priority -20; policy accept;

            tcp dport { ${lib.concatMapStringsSep ", " toString sshPorts} } \
              ip saddr { ${lib.concatStringsSep ", " internal.v4} } counter accept

            tcp dport { ${lib.concatMapStringsSep ", " toString sshPorts} } \
              ip6 saddr { ${lib.concatStringsSep ", " internal.v6} } counter accept

            tcp dport { ${lib.concatMapStringsSep ", " toString sshPorts} } counter drop
          }
        '';
      };

      # Ereignisgetrieben, kein Timer:
      #   - einmal beim Boot (nach sshd)
      #   - wenn sich sshd_config oder ein Key aendert (inotify, systemd.path)
      #   - wenn sshd ausfaellt (OnFailure am sshd selbst)
      systemd.services.mediNix-ssh-guard = {
        description = "SSH-Aussperrschutz: laufender sshd, Ports, Policy, Keys";
        wantedBy = [ "multi-user.target" ];
        after = [ "sshd.service" ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = lib.getExe guard;
          OnFailure = lib.optional ntfy.enable "alert-ntfy@%p.service";
        };
      };

      # systemd.path nutzt inotify: die Pruefung laeuft genau dann, wenn sich
      # etwas geaendert hat — nicht alle n Minuten.
      systemd.paths.mediNix-ssh-guard = {
        description = "SSH-Konfiguration oder Key geaendert -> Aussperrschutz pruefen";
        wantedBy = [ "paths.target" ];
        pathConfig = {
          PathChanged = [ "/etc/ssh/sshd_config" ];
          PathModified = [
            "/etc/ssh/authorized_keys.d"
            "/root/.ssh/authorized_keys"
          ];
          Unit = "mediNix-ssh-guard.service";
        };
      };

      # Faellt sshd aus, laeuft die Pruefung sofort und alarmiert.
      systemd.services.sshd.unitConfig.OnFailure = [ "mediNix-ssh-guard.service" ];
    })

    # _9 guardrails
    (lib.mkIf cfg.enable {
      assertions = [
        {
          # Der klassische Lockout: sshd abschalten, waehrend man per SSH
          # arbeitet. Ein Host mit aktivem Profil darf das nur ausdruecklich.
          assertion = ssh.enable || cfg.allowDisable || !hostManaged;
          message = ''
            [mediNix/527] services.openssh.enable = false auf einem
            mediNix-verwalteten Host. Das nimmt dir den einzigen Zugang. Wenn der Host
            wirklich ohne SSH laufen soll: medinix.security.sshGuard.allowDisable = true.
          '';
        }
        {
          assertion = !(config.users.users ? nixos) && !(config.users.users ? admin);
          message = "[mediNix/527] Schatten-Accounts 'nixos'/'admin' sind verboten — Rollen-User medinix nutzen.";
        }
      ]
      ++ lib.optionals ssh.enable [
        {
          assertion = sshPorts != [ ];
          message = ''
            [mediNix/527] services.openssh.ports ist leer — niemand kann sich
            einloggen. Setze mindestens einen Port (Default: [ 22 ]).
          '';
        }
        # Kein harter Fehler: nftables schliesst ip_tables aus, ein Host mit
        # klassischer Firewall kann es also nicht einfach dazuschalten. Aber
        # ohne nftables gibt es keine Kernel-Sperre fuer Port 22 — das muss
        # sichtbar sein, nicht still.
        {
          # Wer das interne Set leert oder verkuerzt, nimmt sich den Zugang.
          assertion = lib.all (c: builtins.elem c internal.v4) [
            "127.0.0.0/8"
            "10.0.0.0/8"
            "192.168.0.0/16"
          ];
          message = ''
            [mediNix/527] medinix.security.internalCidrs.v4 fehlt ein Kernnetz
            (127/8, 10/8 oder 192.168/16). Port 22 waere dann nicht mehr
            erreichbar — Aussperren.
          '';
        }
        {
          assertion = !firewallClaims || missingFromFirewall == [ ];
          message = ''
            [mediNix/527] SSH-Port(s) ${toString missingFromFirewall} fehlen in
            networking.firewall.allowedTCPPorts (${toString firewallPorts}).
            Der Dienst laeuft, die Firewall verwirft — Aussperren.
          '';
        }
        {
          assertion = !zones.enable || missingFromZones == [ ];
          message = ''
            [mediNix/527] SSH-Port(s) ${toString missingFromZones} fehlen in
            medinix.security.zones.tcpPorts (${toString zonePorts}).
            Das ist die LAN-Zone (iifname = LAN-Interface), keine WAN-Freigabe —
            ohne den Eintrag kommt aber auch niemand aus dem LAN mehr rein.
          '';
        }
        {
          assertion = keyUserNames != [ ] || installerWithoutKeys;
          message = ''
            [mediNix/527] Kein login-faehiger Admin-User mit Key.
            Geprueft: ${lib.concatStringsSep ", " cfg.adminUsers}
            ${lib.optionalString rootCounts "und root"}. Setze
            users.users.<admin>.openssh.authorizedKeys.keys.
          '';
        }
        {
          assertion = builtins.length keyUserNames == 1 || installerWithoutKeys;
          message = ''
            [mediNix/527] Genau EIN login-faehiger Weg ist erlaubt, gefunden:
            ${lib.concatStringsSep ", " keyUserNames}. Zwei Wege sind zwei
            Fehlerquellen; root zaehlt nur bei PermitRootLogin != "no".
          '';
        }
        {
          assertion = (ssh.settings.PermitRootLogin or "no") != "yes";
          message = "[mediNix/527] PermitRootLogin=yes ist verboten (nur prohibit-password oder no).";
        }
        {
          assertion = (ssh.settings.PasswordAuthentication or true) == false;
          message = "[mediNix/527] PasswordAuthentication muss false sein.";
        }
        {
          assertion = (ssh.settings.KbdInteractiveAuthentication or true) == false;
          message = "[mediNix/527] KbdInteractiveAuthentication muss false sein.";
        }
        {
          assertion = (config.systemd.services.sshd.serviceConfig.Restart or "") == "always";
          message = "[mediNix/527] sshd.service braucht Restart=always — sonst bleibt SSH nach einem Fehler aus.";
        }
        {
          # AllowUsers ist eine zweite Tuer mit eigenem Schloss: steht der
          # Admin-User nicht darin, hilft der Key nichts.
          assertion = allowUsersOk;
          message = ''
            [mediNix/527] services.openssh.settings.AllowUsers
            (${toString (ssh.settings.AllowUsers or [ ])}) enthaelt keinen
            login-faehigen Admin-User (${toString keyUserNames}).
          '';
        }
        {
          assertion =
            !(lib.any (
              k: lib.hasInfix "CHANGE_ME" k || lib.hasInfix "EXAMPLE" k || lib.hasInfix "REPLACE-ME" k
            ) allKeys);
          message = ''
            [mediNix/527] Platzhalter-Key in authorizedKeys (CHANGE_ME/EXAMPLE/
            REPLACE-ME). Ein Build damit sperrt den Host aus.
          '';
        }
        {
          assertion = builtins.length allKeys >= cfg.minKeys || installerWithoutKeys;
          message = ''
            [mediNix/527] Mindestens ${toString cfg.minKeys} autorisierte SSH-Keys
            erforderlich (gefunden: ${toString (builtins.length allKeys)}).
          '';
        }
      ];
    })

    (lib.mkIf active {
      warnings = lib.optional (!config.networking.nftables.enable) ''
        [mediNix/527] networking.nftables.enable = false: Port 22 ist NICHT auf
        interne Netze begrenzt (allowedTCPPorts wirkt auf jedem Interface).
        Entweder nftables + Zonen nutzen oder WAN-22 am Router blocken.
      '';
    })
  ];
}

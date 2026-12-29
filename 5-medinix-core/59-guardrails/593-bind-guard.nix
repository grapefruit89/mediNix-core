# ---
# id: "bind-guard"
# kind: module
# num: 593
# title: "Opt-in global SocketBindDeny for registry ports (foreign-bind guard)"
# status: active
# anchors: ["defense-in-depth", "least-privilege"]
# upstream: "intern"
# ---
# Entscheidung 2026-12-18 (Issue #12): Der Mechanismus gehoert als opt-in
# in den Core (host-agnostisch, Default false). Er schliesst das Restrisiko
# Boot-Zeit-Fremdbind: Ein fremder systemd-Dienst bindet 0.0.0.0:<Port>
# eines mediNix-Dienstes, bevor dieser startet -> EADDRINUSE.
# Per-Unit-SocketBindAllow (lib/service-factory.nix) schuetzt nur den
# eigenen Prozess, nicht den Port gegen Dritte.
#
# Wirkweise: Globales Drop-in /etc/systemd/system/service.d/ mit
# SocketBindDeny fuer die EXAKTEN Ports der aktiven TCP-Manifest-Dienste
# (aus der Registry abgeleitet, kein Portband, keine Luecken dazwischen).
# systemd-Semantik: Eine Adresse, die einer SocketBindAllow-Regel der
# Unit entspricht, ist erlaubt; erst sonst greift Deny. Die mediNix-Units
# mit exakter Allow-Regel (591-Invariante) und Caddy mit Allow=any
# bleiben also unberuehrt, fremde Units ohne Allow werden abgewiesen.
#
# Grenzen (bewusst): gilt nur fuer System-Units (keine User-/Cron-Prozesse)
# und nur bei medinix.security.bindGuard.enable = true. Der Host entscheidet
# (Publish-Don't-Apply); Default false aendert nichts.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  df = import ../lib/framework.nix { inherit lib; };
  svcReg = df.deriveServicesWithRoot (config.medinix.host.stateRoot or "/var/lib") (
    config.medinix.manifest or { }
  );

  # Dieselbe Menge wie die 591-SocketBindAllow-Invariante: aktive
  # TCP-Manifest-Dienste mit Daemon und abgeleitetem Port, keine UDS.
  activeTcpPorts = lib.unique (
    lib.mapAttrsToList (_: m: m.port) (
      lib.filterAttrs (
        n: m:
        (m.enable or false)
        && (m.hasDaemon or true)
        && m.port != null
        && (svcReg.${n} or null) != null
        && (svcReg.${n}.port or null) != null
        && !(svcReg.${n}.uds_socket or false)
      ) (config.medinix.manifest or { })
    )
  );

  denyLines = lib.concatMapStringsSep "\n" (
    port: "SocketBindDeny=ipv4:tcp:${toString port}\nSocketBindDeny=ipv6:tcp:${toString port}"
  ) (lib.sort (a: b: a < b) activeTcpPorts);
in
{
  # _9 guardrails
  config = lib.mkIf cfg.security.bindGuard.enable {
    assertions = [
      {
        assertion = activeTcpPorts != [ ];
        message = ''
          [mediNix/593] medinix.security.bindGuard.enable = true, aber keine
          aktiven TCP-Manifest-Dienste gefunden — das Drop-in waere leer.
          Entweder Dienste aktivieren oder bindGuard wieder abschalten.
        '';
      }
    ];

    # systemd.packages: NixOS sammelt lib/systemd/system/<dir> rekursiv in
    # system-units; ein environment.etc-Eintrag unter systemd/system/service.d
    # wuerde dagegen am system-units-Symlink scheitern (EACCES). NixOS reloaded
    # die Units beim Aktivieren automatisch.
    systemd.packages = [
      (pkgs.writeTextDir "lib/systemd/system/service.d/10-medinix-bind-guard.conf" ''
        # Generiert von mediNix 593 (Issue #12): Fremdbind-Schutz fuer die
        # exakten Registry-Ports aktiver mediNix-TCP-Dienste. Units mit
        # passender SocketBindAllow-Regel bleiben erlaubt.
        [Service]
        ${denyLines}
      '')
    ];
  };
}

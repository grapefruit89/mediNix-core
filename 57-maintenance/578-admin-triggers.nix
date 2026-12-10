# ---
# id: "578-admin-triggers"
# title: "Admin Trigger Units — CLI-only rebuild / GC (no panel, no NOPASSWD sudo)"
# domain: 57
# folder: 57-maintenance
# status: active
# complexity: 2
# last_reviewed: 2026-12-10
# links:
#   adr: ADR-5043, ADR-5050
# anchors: ["least-privilege", "fail-closed", "declarative"]
# provides: ["systemd.services.mediNix-admin-rebuild", "systemd.services.mediNix-admin-gc"]
# requires: []
# ports: []
# upstream_docs: []
# forum_links: []
# upstream_github: ""
# nixpkgs_attr: ""
# state_dir: ""
# uds_socket: false
# systemd_hardened: false
# ---
# Nachtrag G1 aus docs/archive/LEGACY-REPO-HARVEST.md.
#
# Problem: Ein Web-Panel (OliveTin) führt Shell-Kommandos aus und braucht dafür
# `security.sudo.extraRules` mit NOPASSWD auf genau diese Kommandos — inklusive
# `nixos-rebuild`. Das ist eine zweite Shell mit Root-Rechten und ein
# sudo-Eintrag, den niemand mehr prüft (BANNED §1 "Unrestricted sudo",
# DON'T-Register: oliveTin).
#
# Lösung: dieselbe Wirkung ohne Daemon und ohne sudoers-Zeile.
#   sudo systemctl start mediNix-admin-rebuild
# Die Berechtigung ist die systemd-Policy selbst (bereits vorhanden, weil der
# Aufrufer ohnehin sudo hat), jeder Lauf steht mit Start-/Endzeit und
# Exit-Code im Journal, und es gibt keinen zweiten Prozess mit Shell-Zugriff.
#
# Hardening-Grenze (bewusst, kein Alibi): nixos-rebuild schreibt /nix, /etc und
# /boot; nix-collect-garbage schreibt /nix. ProtectSystem=strict,
# RestrictNamespaces oder PrivateUsers würden beide Units funktionsunfähig
# machen. Deshalb tragen sie ausschließlich Felder, die den Betrieb nicht
# brechen. Was hier nicht gesetzt ist, wird auch nicht behauptet —
# daher `systemd_hardened: false` im Header.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix.maintenance.adminTriggers;

  # Kein Wrapper-Skript: systemd kann das Kommando direkt ausführen. Jede
  # Zwischenschale wäre zusätzliche Angriffsfläche ohne Nutzen.
  rebuildExec = "${pkgs.nixos-rebuild}/bin/nixos-rebuild switch --flake ${lib.escapeShellArg "${cfg.flakeDir}#${cfg.flakeAttr}"}";

  # Bewusst `--delete-older-than`, NICHT `-d`: `-d` löscht jede Generation
  # außer der aktuellen und nimmt jedem Rollback die Grundlage (ADR-5043).
  gcExec = "${pkgs.nix}/bin/nix-collect-garbage --delete-older-than ${lib.escapeShellArg cfg.gcOlderThan}";

  mkAdminUnit = description: exec: {
    inherit description;
    serviceConfig = {
      Type = "oneshot";
      User = "root";
      ExecStart = exec;
      PrivateTmp = true;
      # Journal statt stdout: der Lauf ist sonst nach dem Logout unauffindbar.
      StandardOutput = "journal";
      StandardError = "journal";
      # Ein hängender rebuild darf nicht ewig als "activating" stehen bleiben.
      TimeoutStartSec = "30min";
      # Kein Restart: ein fehlgeschlagener rebuild wird nicht blind wiederholt.
      Restart = "no";
    };
  };
in
{
  config = lib.mkIf cfg.enable {
    # Kein wantedBy: ausschließlich manuell startbar. Ein rebuild, der beim Boot
    # von selbst läuft, ist ein Reboot-Loop mit Ansage.
    systemd.services."mediNix-admin-rebuild" =
      mkAdminUnit "mediNix admin rebuild (nixos-rebuild switch, manual start)" rebuildExec;

    systemd.services."mediNix-admin-gc" =
      mkAdminUnit "mediNix admin garbage collection (delete generations older than ${cfg.gcOlderThan})" gcExec;

    assertions = [
      {
        assertion = lib.hasPrefix "/" cfg.flakeDir;
        message = "[mediNix/578-admin-triggers] maintenance.adminTriggers.flakeDir muss ein absoluter Pfad sein (gegeben: '${cfg.flakeDir}').";
      }
      {
        assertion = builtins.match "^[0-9]+[dhm]$" cfg.gcOlderThan != null;
        message = "[mediNix/578-admin-triggers] maintenance.adminTriggers.gcOlderThan muss eine systemd/nix-Zeitspanne sein (z. B. '14d', '2w'), gegeben: '${cfg.gcOlderThan}'.";
      }
    ];
  };
}

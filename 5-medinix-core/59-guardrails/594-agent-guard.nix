# ---
# id: "agent-guard"
# kind: module
# num: 594
# title: "Repo-Guard: destructive disko actions only with explicit human override"
# status: active
# anchors: ["defense-in-depth", "least-privilege"]
# upstream: "intern"
# ---
# Issue #48: Host-agnostischer Schutz gegen versehentliche destruktive
# disko-Laeufe (z. B. ESP/Superblock auf laufendem Host). Die Fabrik-/
# Installer-Wege rufen disko weiter direkt auf; dieser Guard ist opt-in
# (Default false) und ueberschreibt im PATH das disko-Binary mit einem
# Wrapper: Dry-Run/--help/--version sind frei, destruktive Modi nur mit
# MEDINIX_ALLOW_DISKO_DESTROY=1. Kein Host-Deploy, keine Host-Details im Core.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  guard = pkgs.writeShellScriptBin "disko" ''
    export MEDINIX_REAL_DISKO=${pkgs.disko}/bin/disko
    exec ${pkgs.bash}/bin/bash ${./disko-guard.sh} "$@"
  '';
in
{
  # _2 security
  config = lib.mkIf cfg.security.agentGuard.enable {
    environment.systemPackages = [ guard ];
  };

  # _9 guardrails
  # Traegeranker: kein Guardrail-Schluessel in dieser Datei,
  # der gesamte Inhalt steht unter _2 security.
}

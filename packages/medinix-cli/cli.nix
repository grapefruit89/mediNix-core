# ---
# id: "cli"
# title: "mediNix Health-CLI + Triage (aus der Registry generiert)"
# domain: 50
# folder: "packages/medinix-cli"
# status: active
# kind: package
# complexity: 3
# last_reviewed: 2026-10-15
# links:
#   adr: ADR-0000
# ---
# mediNix Health CLI — registry unitName is the systemd unit.
# ids/show/logs/triage: Ist-Zustand (IDs, Ports, Pfade, Rechte, Logs) in EINEM Aufruf.
# triage <symptom> arbeitet die Kette aus packages/medinix-cli/runbook.json ab (SSoT; docs/RUNBOOK.md §5 generiert).
{
  pkgs,
  registryJson,
  mediaRoot ? "/data/media",
  metadataDir ? "/data/metadata",
  mediaDomain ? "",
  ...
}:

let
  effectiveDomain = if mediaDomain != null then mediaDomain else "";

  # Runbook = SSoT: packages/medinix-cli/runbook.json. EINE Quelle — das CLI liest sie direkt,
  # docs/RUNBOOK.md §5 wird daraus generiert (tools/gen_runbook.py).
  runbookJson = builtins.readFile ./runbook.json;
in
pkgs.writeShellApplication {
  name = "medinix";
  runtimeInputs = [
    pkgs.systemd
    pkgs.iproute2
    pkgs.sqlite
    pkgs.curl
    pkgs.jq
    pkgs.coreutils
    pkgs.util-linux
    pkgs.gawk
    pkgs.gnugrep
    pkgs.gnused
    pkgs.findutils
  ];
  text = ''
  export MEDINIX_SERVICES_JSON=${lib.escapeShellArg (toString (registryJson))}
  export MEDINIX_RUNBOOK_JSON=${lib.escapeShellArg (toString (runbookJson))}
  export MEDINIX_MEDIA_ROOT=${lib.escapeShellArg (toString (mediaRoot))}
  export MEDINIX_METADATA_DIR=${lib.escapeShellArg (toString (metadataDir))}
  export MEDINIX_DOMAIN=${lib.escapeShellArg (toString (effectiveDomain))}
'' + builtins.readFile ../../scripting/eval/189-medinix-cli.sh;
}

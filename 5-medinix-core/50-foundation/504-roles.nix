# ---
# id: "roles"
# kind: module
# num: 504
# title: "Rollen-Preset: medinix.role (none|minimal|server|player|observer)"
# status: active
# anchors: ["ssot-principle", "least-privilege", "defense-in-depth"]
# upstream: "intern"
# ---
# 50-foundation/504-roles.nix — Rollen-Engine fuer mediNix-Hosts.
#
# `medinix.role` ist ein deklarativer Schalter mit fuenf Werten:
#   - "none"     (Default): kein Effekt, bestehende Hosts bleiben unveraendert.
#   - "minimal":  mediNix-Grundmodul bleibt aus.
#   - "server":   Server-Preset, mediNix-Grundmodul per mkDefault aktiv.
#   - "player":   Player-Preset, mediNix-Grundmodul bleibt aus,
#                 medinix.player.enable per mkDefault aktiv.
#   - "observer": Observability-Preset, kein Medien-Stack; zentrale
#                 Observability (VictoriaLogs/Metrics, ntfy, Gatus) per
#                 mkDefault im Tier "lite" aktiv.
#
# Alle gesetzten Werte sind `lib.mkDefault` — ein Host-Wrapper gewinnt immer.
# Fuer jede Rolle ausser "none" werden die Host-Baseline und das generische
# Netzwerk-Hotplug per mkDefault aktiviert; `role == "none"` bleibt wirkungslos.
# `medinix.player.enable` wird bei role == "player" per mkDefault aktiviert.
{
  config,
  lib,
  ...
}:
let
  cfg = config.medinix;
  playerGovernorOk =
    let
      governor = config.powerManagement.cpuFreqGovernor or "";
      allowed = [
        "schedutil"
        "ondemand"
      ];
      kernelDefaultGovernors = builtins.filter (
        p: lib.hasPrefix "cpufreq.default_governor=" p
      ) config.boot.kernelParams;
    in
    builtins.elem governor allowed
    && lib.all (
      p: builtins.elem (lib.removePrefix "cpufreq.default_governor=" p) allowed
    ) kernelDefaultGovernors;
in
{
  # _0 foundation
  options.medinix.role = lib.mkOption {
    type = lib.types.enum [
      "none"
      "minimal"
      "server"
      "player"
      "observer"
    ];
    default = "none";
    description = ''
      Deklarativer Host-Rolle als Preset-Schalter.

      - "none":     kein Effekt (Default, rueckwaertskompatibel)
      - "minimal":  minimale mediNix-Basis ohne Dienst-Stack
      - "server":   Server-Preset (mediNix-Stack aktiv, lokaler Collector-Fallback)
      - "player":   Player-Preset (Wiedergabe-Client)
      - "observer": Observability-Preset (kein Medien-Stack, zentraler Collector lite)
    '';
  };

  config = lib.mkMerge [
    # role == "none": bewusst kein Beitrag (komplett stumm).

    (lib.mkIf (cfg.role != "none") {
      medinix.baseline.enable = lib.mkDefault true;
      medinix.network.hotplug.enable = lib.mkDefault true;
      medinix.network.wlanRecovery.enable = lib.mkDefault true;
    })

    (lib.mkIf (cfg.role == "minimal") {
      medinix.enable = lib.mkDefault false;
    })

    (lib.mkIf (cfg.role == "server") {
      medinix.enable = lib.mkDefault true;
    })

    (lib.mkIf (cfg.role == "player") {
      medinix.enable = lib.mkDefault false;
    })

    (lib.mkIf (cfg.role == "observer") {
      medinix.enable = lib.mkDefault false;
    })

    # _6 player
    (lib.mkIf (cfg.role == "player") {
      medinix.player.enable = lib.mkDefault true;
    })

    # _8 observability
    (lib.mkIf (cfg.role == "server") {
      medinix.observability.tier = lib.mkDefault "full";
    })

    (lib.mkIf (cfg.role == "observer") {
      medinix.observability.central.enable = lib.mkDefault true;
      medinix.observability.tier = lib.mkDefault "lite";
      # Der lite-Stack ist der sinnvolle Default; Hosts koennen einzelne
      # Dienste explizit abwaehlen. Overlook bleibt im lite-Tier verboten.
      medinix.victoria.enable = lib.mkDefault true;
      medinix.observability.ntfy.enable = lib.mkDefault true;
      medinix.gatus.enable = lib.mkDefault true;
    })

    (lib.mkIf (cfg.observability.tier == "lite") {
      medinix.victoria.retention = lib.mkDefault "7d";
      medinix.victoria.metrics.scrapeInterval = lib.mkDefault "60s";
    })

    (lib.mkIf (cfg.observability.tier == "standard") {
      medinix.victoria.retention = lib.mkDefault "14d";
      medinix.victoria.metrics.scrapeInterval = lib.mkDefault "30s";
    })

    # _9 guardrails
    (lib.mkIf (cfg.role == "player") {
      assertions = [
        {
          assertion = playerGovernorOk;
          message = "[mediNix/player] Rolle player darf keinen Hochleistungs-/sonstigen CPU-Governor nutzen: erlaubt sind ausschliesslich schedutil oder ondemand (bedarfsgerecht, sonst ~4 W Idle). Fix: powerManagement.cpuFreqGovernor bzw. cpufreq.default_governor nicht auf performance/powersave/userspace/conservative setzen.";
        }
      ];
    })

    (lib.mkIf (cfg.observability.tier == "lite") {
      assertions = [
        {
          assertion = !(config.medinix.overlook.enable or false);
          message = "[mediNix/observability] tier = \"lite\" verbietet Overlook (RAM-Budget 1 GB); bitte tier \"standard\"/\"full\" waehlen oder Overlook deaktivieren.";
        }
      ];
    })
  ];
}

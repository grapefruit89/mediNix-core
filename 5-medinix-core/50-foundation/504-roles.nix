# ---
# id: "roles"
# kind: module
# num: 504
# title: "Rollen-Preset: medinix.role (none|minimal|server|player)"
# status: active
# anchors: ["ssot-principle", "least-privilege", "defense-in-depth"]
# upstream: "intern"
# ---
# 50-foundation/504-roles.nix — Rollen-Engine fuer mediNix-Hosts.
#
# `medinix.role` ist ein deklarativer Schalter mit vier Werten:
#   - "none"    (Default): kein Effekt, bestehende Hosts bleiben unveraendert.
#   - "minimal": mediNix-Grundmodul bleibt aus.
#   - "server":  Server-Preset, mediNix-Grundmodul per mkDefault aktiv.
#   - "player":  Player-Preset, mediNix-Grundmodul bleibt aus,
#                medinix.player.enable per mkDefault aktiv.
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
in
{
  options.medinix.role = lib.mkOption {
    type = lib.types.enum [
      "none"
      "minimal"
      "server"
      "player"
    ];
    default = "none";
    description = ''
      Deklarative Host-Rolle als Preset-Schalter.

      - "none":    kein Effekt (Default, rueckwaertskompatibel)
      - "minimal": minimale mediNix-Basis ohne Dienst-Stack
      - "server":  Server-Preset (mediNix-Stack aktiv)
      - "player":  Player-Preset (Wiedergabe-Client)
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
      medinix.player.enable = lib.mkDefault true;
    })
  ];
}

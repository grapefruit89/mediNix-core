# ---
# id: "504-roles"
# title: "Rollen-Preset: medinix.role (none|minimal|server|player)"
# domain: 50
# folder: "50-core"
# status: active
# complexity: 2
# last_reviewed: 2026-12-15
# links:
#   adr: ADR-0000
# anchors: ["declarative", "least-privilege", "fail-closed"]
# provides: ["options.medinix.role"]
# requires: []
# ---
# 50-core/504-roles.nix — Rollen-Engine fuer mediNix-Hosts.
#
# `medinix.role` ist ein deklarativer Schalter mit vier Werten:
#   - "none"    (Default): kein Effekt, bestehende Hosts bleiben unveraendert.
#   - "minimal": mediNix-Grundmodul bleibt aus (Vorbereitung fuer Schritt 3).
#   - "server":  Server-Preset, mediNix-Grundmodul per mkDefault aktiv.
#   - "player":  Player-Preset, mediNix-Grundmodul bleibt aus,
#                medinix.player.enable per mkDefault aktiv (Schritt 4).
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
  legacyProfileActive =
    cfg.hostProfiles.blankTemplate.enable
    || cfg.hostProfiles.q958.enable
    || cfg.hostProfiles.s740.enable;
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

      Kombination mit den alten Host-Profilen (`hostProfiles.blankTemplate`,
      `hostProfiles.q958`, `hostProfiles.s740`) ist bis zum Abschluss der
      Migration gesperrt.
    '';
  };

  config = lib.mkMerge [
    # ── Temporäre Migrations-Leitplanke (bis Schritt 7) ──────────────────
    # Bei role == "none" ist die Assertion immer wahr (kein Effekt auf
    # bestehende Alt-Profile). Sobald eine Rolle gewaehlt ist, darf kein
    # altes Host-Profil gleichzeitig aktiv sein.
    {
      assertions = [
        {
          assertion = cfg.role == "none" || !legacyProfileActive;
          message = ''
            [mediNix/50-core] medinix.role = "${cfg.role}" ist nicht mit einem
            der alten Host-Profile kombinierbar:
            hostProfiles.blankTemplate.enable, hostProfiles.q958.enable oder
            hostProfiles.s740.enable ist gleichzeitig true. Entweder die Rolle
            nutzen oder role = "none" lassen (Migration bis Schritt 7).
          '';
        }
      ];
    }

    # role == "none": bewusst kein Beitrag (komplett stumm).

    (lib.mkIf (cfg.role != "none") {
      medinix.baseline.enable = lib.mkDefault true;
      medinix.network.hotplug.enable = lib.mkDefault true;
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

# ---
# id: "version-ratchet"
# kind: library
# title: "Versions-Ratsche: Baseline lesen, Assertions bauen"
# status: active
# anchors: ["fail-closed", "single-source-of-truth"]
# upstream: "intern"
# ---
# lib/version-ratchet.nix — EINE Quelle: 50-foundation/programm-register.json
# (Schema v2, #255a: hier zaehlt nur die ratchet-Zone je Programm).
# Regel (Luigi 2026-12-27): Kein Programm rutscht unter seine aktuelle
# Major-Version zurueck. Baseline steigt nur (Monotonie-Gate in
# tools/checks/version_ratchet.py, inkl. pinnedVersion/securityScores);
# bei Bruch vorwaerts fixen oder Programm entfernen. Kein Downgrade,
# keine Ausnahme, keine Allowlist.
{ lib }:
let
  baseline = builtins.fromJSON (builtins.readFile ../50-foundation/programm-register.json);
  # programs/entryFor = ratchet-Zone (stabile API, z. B. service-contract).
  programs = builtins.mapAttrs (_: e: e.ratchet) baseline.programs;
in
{
  inherit baseline programs;

  # Baseline-Eintrag oder null (interne Skripte ohne Upstream-Programm).
  entryFor = name: programs.${name} or null;

  # Assertion fuer ein Programm gegen die Version des wirksamen Pakets.
  # Unbekanntes Programm = Eval-Fehler (fail-closed), kein stilles Ueberspringen.
  assertionFor = name: packageVersion: {
    assertion =
      let
        entry =
          programs.${name}
            or (throw "[mediNix/version-ratchet] '${name}' fehlt in programm-register.json — neues Programm steigt mit aktueller Major-Version in die Baseline ein.");
      in
      packageVersion != null && lib.versionAtLeast packageVersion entry.minVersion;
    message =
      let
        entry =
          programs.${name} or {
            minVersion = "?";
            minMajor = "?";
          };
      in
      "[mediNix/version-ratchet] ${name} >= ${entry.minVersion} (Major ${entry.minMajor}) required; found ${toString packageVersion}. Kein Downgrade: vorwaerts fixen oder Programm entfernen (#119).";
  };
}

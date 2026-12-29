# ---
# id: "programm-register"
# kind: library
# title: "Programmregister: kanonische Identitaet, Version, WAN und Quellen"
# status: active
# anchors: ["single-source-of-truth", "fail-closed", "design-by-contract"]
# upstream: "intern"
# ---
# lib/programm-register.nix — Nix-Sicht auf die einzige kuratierte Quelle
# 50-foundation/programm-register.json (Schema v2, #255a): declared =
# kuratierte Vorgabe (Nummer, WAN, Kategorie), ratchet = gemessene
# Baseline (Versionen/Scores, lib/version-ratchet.nix). Gelesen, nicht in
# Modulen dupliziert; Header/Dateiname/Manifest sind gepruefte Spiegel
# (tools/checks/programm_register.py).
let
  daten = builtins.fromJSON (builtins.readFile ../50-foundation/programm-register.json);
  fehlt = name: throw "[mediNix/programm-register] '${name}' fehlt in programm-register.json";
  eintrag = name: daten.programs.${name} or (fehlt name);
in
{
  # programs/entryFor = declared-Zone (stabile API fuer Konsumenten).
  programs = builtins.mapAttrs (_: e: e.declared) daten.programs;
  entryFor = name: (eintrag name).declared;
  ratchetOf = name: (eintrag name).ratchet;
  fullEntryFor = eintrag;
  numOf = name: (eintrag name).declared.num;
  wanOf = name: (eintrag name).declared.wan;
  kategorieOf = name: (eintrag name).declared.kategorie;
}

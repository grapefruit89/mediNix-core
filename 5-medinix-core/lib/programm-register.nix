# ---
# id: "programm-register"
# kind: library
# title: "Programmregister: kanonische Identitaet, Version, WAN und Quellen"
# status: active
# anchors: ["single-source-of-truth", "fail-closed", "design-by-contract"]
# upstream: "intern"
# ---
# lib/programm-register.nix — Nix-Sicht auf die einzige kuratierte Quelle
# 50-foundation/programm-register.json. Nummern, WAN-Politik und Versionen
# werden hier gelesen, nicht in Modulen dupliziert; Header/Dateiname/Manifest
# sind gepruefte Spiegel (tools/checks/programm_register.py).
let
  daten = builtins.fromJSON (builtins.readFile ../50-foundation/programm-register.json);
  fehlt = name: throw "[mediNix/programm-register] '${name}' fehlt in programm-register.json";
in
{
  inherit (daten) programs;
  entryFor = name: daten.programs.${name} or (fehlt name);
  numOf = name: (daten.programs.${name} or (fehlt name)).num;
  wanOf = name: (daten.programs.${name} or (fehlt name)).wan;
  kategorieOf = name: (daten.programs.${name} or (fehlt name)).kategorie;
}

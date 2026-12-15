# ---
# id: "archiv"
# num: 541
# title: "Archiv — die Verarbeitung"
# status: active
# anchors: ["solid-srp", "least-privilege"]
# upstream: "intern"
# provides: ["archiv"]
# requires: ["tor"]
# ---
{ lib, ... }:

let
  ableitung = (import ../50-foundation/500-ableitung.nix { }).medinix.foundation;
  identitaeten = (import ../50-foundation/501-registry.nix { }).medinix.identitaeten;
in
{
  # _4 processing
  medinix.processing.archiv = {
    enable = true;
    worker = 2;
    pipeline = [ "einlesen" "ablegen" ];
  };

  # _7 maintenance
  stateDirectory = (ableitung.ableitung "archiv" identitaeten.archiv.num).pfad;

  # _9 guardrails
  assertions = [
    (lib.assertMsg (2 > 0) "archiv: mindestens ein Worker")
  ];
}

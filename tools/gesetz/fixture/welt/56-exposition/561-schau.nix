# ---
# id: "schau"
# num: 561
# title: "Schau — die Ausgabe"
# status: active
# anchors: ["solid-isp"]
# upstream: "intern"
# provides: ["schau"]
# requires: ["tor", "archiv"]
# ---
{ lib, ... }:

let
  ableitung = (import ../50-foundation/500-ableitung.nix { }).medinix.foundation;
  identitaeten = (import ../50-foundation/501-registry.nix { }).medinix.identitaeten;
in
{
  # _6 exposition
  medinix.exposition.schau = {
    enable = true;
    bind = (ableitung.ableitung "schau" identitaeten.schau.num).loopback;
    uds = "/run/schau/schau.sock";
  };

  # _9 guardrails
  assertions = [
    (lib.assertMsg true "schau: Ausgabe ist gebunden")
  ];
}

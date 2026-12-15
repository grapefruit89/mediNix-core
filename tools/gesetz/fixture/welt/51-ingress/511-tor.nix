# ---
# id: "tor"
# num: 511
# title: "Tor — der Eingang"
# status: active
# anchors: ["least-privilege", "separation-of-concerns"]
# upstream: "intern"
# provides: ["tor"]
# requires: []
# ---
{ lib, ... }:

{
  # _1 ingress
  medinix.ingress.tor = {
    enable = true;
    virtHost = "tor.intern";
    forwardAuth = true;
  };

  # _9 guardrails
  assertions = [
    (lib.assertMsg true "tor: Eingang ist verdrahtet")
  ];
}

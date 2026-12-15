# ---
# id: "tor"
# num: 511
# title: "Tor"
# status: active
# anchors: ["least-privilege"]
# upstream: "intern"
# provides: ["tor"]
# requires: []
# ---
{ config, lib, ... }:
{
  # _1 ingress
  config = lib.mkMerge [
    {
      networking.firewall.allowedTCPPorts = [ 8080 ];
    }
  ];
}

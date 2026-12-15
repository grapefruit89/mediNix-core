# ---
# id: "registry"
# num: 501
# title: "Registry — die eine Deklaration"
# status: active
# anchors: ["ssot-principle", "mece"]
# upstream: "intern"
# ---
{ ... }:

{
  # _0 foundation
  medinix.identitaeten = {
    tor = { num = 511; };
    creds = { num = 521; };
    vpn = { num = 525; unit = "wireguard-wg0"; };
    zonen = { num = 526; };  # Unit muss zu vpn.interfaceName passen
    archiv = { num = 541; };
    schau = { num = 561; };
  };
}

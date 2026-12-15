# ---
# id: "ableitung"
# num: 500
# title: "Ableitung — der eine Ort"
# status: active
# anchors: ["ssot-principle", "dry"]
# upstream: "intern"
# ---
{ ... }:

let
  projektziffer = 5;
  faktor = 10;
  ableitung = name: num: {
    port = num * faktor;
    uid = num * faktor;
    primarGid = num * faktor;
    loopback = "127.0.0.${toString projektziffer}";
    pfad = "/var/lib/${name}";
  };
in
{
  # _0 foundation
  medinix.foundation = {
    inherit projektziffer faktor ableitung;
    sharedGid = projektziffer * 1000;
  };
}

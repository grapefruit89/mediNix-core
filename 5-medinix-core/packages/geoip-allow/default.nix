# ---
# id: "pkg-geoip-allow"
# title: "GeoIP-Allowlist-Generator (iptoasn + bad-asn-list, nftables)"
# domain: 52
# folder: "packages/geoip-allow"
# status: active
# kind: package
# complexity: 2
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-52
# anchors: ["defense-in-depth", "least-privilege"]
# ---
# Erzeugt das nftables-Set fuer die GeoIP-Allowlist und wendet es an.
# Die Tabellen-/Ketten-Definition steht im Modul (528-geoip.nix); dieses Paket
# fuellt nur das Set. Politik und Quellen stehen im Python-Kopf.
{
  lib,
  nftables,
  python3,
  writeShellApplication,
}:

writeShellApplication {
  name = "mediNix-geoip-allow";
  runtimeInputs = [
    nftables
    python3
  ];
  text = ''
    set -euo pipefail
    out="''${MEDINIX_GEOIP_OUT:?MEDINIX_GEOIP_OUT fehlt}"
    python3 ${./build_allow_sets.py} \
      --out "$out" \
      --countries "''${MEDINIX_GEOIP_COUNTRIES:-DE,AT,LT}" \
      --min-cidrs "''${MEDINIX_GEOIP_MIN_CIDRS:-5000}"
    nft -f "$out"
  '';
  meta = {
    description = "GeoIP-Allowlist fuer nftables (iptoasn + bad-asn-list)";
    license = lib.licenses.mit;
    mainProgram = "mediNix-geoip-allow";
  };
}

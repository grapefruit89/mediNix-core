# ---
# id: "medinix-ops"
# title: "medinix-ops — statisches Go-CLI fuer Runtime-Guards und Systemkleber"
# domain: 50
# folder: "packages/medinix-ops"
# status: active
# kind: package
# complexity: 2
# last_reviewed: 2026-12-20
# links:
#   adr: ADR-51
# anchors: ["single-binary", "fail-closed", "separation-of-concerns"]
# ---
# Grundstein (Issue #20): statisches Go-Binary ohne Laufzeitabhaengigkeiten.
# Dieses Paket ist stdlib-only (vendorHash = null) und enthaelt aktuell den
# CLI-Rahmen, den Exit-Code-Vertrag (0/10/2), die parallele Stream-Aggregation
# und die reine Gate-Policy. Die API-Probes und die systemd-Integration folgen
# in Issue #20; bestehende Python-Pakete bleiben unangetastet.
{ lib, buildGoModule }:

buildGoModule rec {
  pname = "medinix-ops";
  version = "0.1.0";

  src = lib.cleanSource ./.;

  # Stdlib-only: keine externen Go-Module, kein Vendor-Hash noetig.
  vendorHash = null;
  subPackages = [ "cmd/medinix-ops" ];

  env.CGO_ENABLED = 0;
  flags = [ "-trimpath" ];
  ldflags = [
    "-s"
    "-w"
    "-X main.version=${version}"
  ];

  meta = {
    description = "mediNix cross-cutting runtime guard CLI (static Go, stdlib-only)";
    mainProgram = "medinix-ops";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
  };
}

# ---
# id: "pkg-overlook"
# title: "Overlook — Homelab-Dashboard (Go, ein Binary)"
# domain: 58
# folder: "packages/overlook"
# status: active
# kind: package
# complexity: 2
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-58
# anchors: ["single-binary", "least-privilege", "observability"]
# ---
# Overlook liest vorhandene Quellen (Gatus, Jellyfin, Arr-APIs, …) per GET und
# stellt sie auf EINER Seite dar. Es laeuft keine Pruefung, schreibt nichts und
# alarmiert nie — die Rolle steht in ADR-58.
#
# Upstream liefert nur Docker-Images; hier wird aus dem Quelltext gebaut.
# Web-Assets sind per go:embed im Binary, deshalb kein Node im Build.
{
  lib,
  buildGoModule,
  fetchFromGitHub,
}:

buildGoModule rec {
  pname = "overlook";
  version = "0.9.0";

  src = fetchFromGitHub {
    owner = "bnlqn";
    repo = "overlook";
    rev = "v${version}";
    hash = "sha256-12s1trYjpY2+v+o0YrFwq5EF0uhelzxZDhjsVHOLCgo=";
  };

  vendorHash = "sha256-i9/7BGDMvMIbVBaYM4cMUtLzK7m7ZEdsYuvOKlLzSAo=";

  subPackages = [ "cmd/overlook" ];

  # Wie im Upstream-Release (.goreleaser.yaml): statisch, gestrippt.
  env.CGO_ENABLED = 0;
  flags = [ "-trimpath" ];
  ldflags = [
    "-s"
    "-w"
  ];

  # Nur das Binary und die Lizenz; die Beispielkonfiguration gehoert ins Modul.
  postInstall = ''
    install -Dm444 LICENSE $out/share/overlook/LICENSE
  '';

  meta = {
    description = "Homelab dashboard: reads the tools you already run, changes nothing";
    homepage = "https://github.com/bnlqn/overlook";
    license = lib.licenses.mit;
    mainProgram = "overlook";
    platforms = lib.platforms.linux;
  };
}

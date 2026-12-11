# ---
# id: "repo-default"
# title: "Repo-Einstieg (Wrapper auf 5-medinix-core/)"
# domain: 50
# folder: "."
# status: active
# kind: root-config
# complexity: 1
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-0000
# provides: ["options.medinix"]
# requires: []
# ports: []
# upstream_docs: []
# forum_links: []
# upstream_github: "https://github.com/grapefruit89/mediNix-core"
# nixpkgs_attr: ""
# state_dir: ""
# uds_socket: false
# systemd_hardened: false
# ---
# Repo-Wurzel-Einstieg — 100 % Abwaertskompatibilitaet.
#
# Das eigentliche Modul (Optionen, Dekaden-Auto-Import, Pakete) liegt seit
# 2026-12-11 geschlossen in `5-medinix-core/`. Externe Aufrufer, die weiterhin
# `import /pfad/zu/mediNix-core` sagen, bekommen unveraendert dasselbe Modul.
#
# Neu: `import ./5-medinix-core` (Ordner-Import = dessen `default.nix`).
import ./5-medinix-core

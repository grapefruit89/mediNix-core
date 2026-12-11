# ---
# id: "q958-example-gpu"
# title: "Q958 GPU — Verweis auf 50-core/505-profile-q958.nix"
# domain: 50
# folder: "examples/q958"
# status: example
# complexity: 1
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-0000
# anchors: ["declarative", "single-source-of-truth"]
# ---
# examples/q958/gpu.nix — Platzhalter ohne Logik.
#
# Die Q958-GPU-Wahl (i3-9100 = Coffee Lake = Intel Gen 9 -> "intel-legacy")
# steckt seit 2026-12-11 im Referenzprofil:
#   `5-medinix-core/50-core/505-profile-q958.nix`
#
# Die Datei bleibt bestehen und ist ein LEERES Modul — kein zweiter
# Options-Baum, keine zweite Paketliste. Doku: docs/HOST-PROFILES.md
_: { }

# ---
# id: "host-template-gpu"
# title: "GPU-Schalter — Verweis auf 50-core/504-profile-blank.nix"
# domain: 50
# folder: "examples/host-template"
# status: example
# complexity: 1
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-0000
# anchors: ["declarative", "single-source-of-truth"]
# ---
# examples/host-template/gpu.nix — Platzhalter ohne Logik.
#
# Der 5-Wege-GPU-Schalter (`medinix.host.gpu.vendor`: none | intel-legacy |
# intel-modern | amd | nvidia) lebt seit 2026-12-11 im Modul:
#   `5-medinix-core/50-core/504-profile-blank.nix`
#
# Die Datei bleibt absichtlich bestehen (nichts wird geloescht) und ist ein
# LEERES Modul: ein versehentlicher Import kann keine zweite Options-
# Deklaration erzeugen. Setze die GPU-Familie direkt am Host:
#   medinix.host.gpu.vendor = "intel-legacy";
_: { }

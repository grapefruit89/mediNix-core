# ---
# id: "q958-example-host-services"
# title: "Q958 Host-Dienste — Verweis auf 50-core/505-profile-q958.nix"
# domain: 50
# folder: "examples/q958"
# status: example
# complexity: 1
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-0000
# anchors: ["declarative", "host-vs-guest", "site-reliability-engineering"]
# ---
# examples/q958/host-services.nix — Platzhalter ohne Logik.
#
# chrony+NTS, nix.gc, Avahi, fstrim, journald-Limits, Blocky (external) und
# die Locale-Grundlagen liegen seit 2026-12-11 im Referenzprofil:
#   `5-medinix-core/50-core/505-profile-q958.nix`
#
# Die Datei bleibt bestehen (nichts wird geloescht) und ist ein LEERES Modul:
# ein versehentlicher Import erzeugt keine doppelten Dienst-Definitionen.
_: { }

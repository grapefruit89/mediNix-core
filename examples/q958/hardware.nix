# ---
# id: "q958-example-hardware"
# title: "Q958 Hardware — Verweis auf 50-core/505-profile-q958.nix"
# domain: 50
# folder: "examples/q958"
# status: example
# complexity: 1
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-0000
# anchors: ["declarative", "host-vs-guest"]
# ---
# examples/q958/hardware.nix — Platzhalter ohne Logik.
#
# Der vollstaendige Host-Baustein des Q958 (Bootloader, Disks/Tiering, LUKS,
# Firmware/Microcode, Kernel-Parameter, Sysctl-Haertung, zramSwap, SSH-Policy,
# Storage-SSOT, Assertions) lebt seit 2026-12-11 im Modul:
#   `5-medinix-core/50-core/505-profile-q958.nix`
#
# Aktivierung (statt dieses Imports):
#   inputs.mediNix-core.nixosModules.q958
#   # oder: medinix.hostProfiles.q958.enable = true;
#
# Die echten Werte (LUKS-UUID, ESP, IP, Keys) stehen weiterhin in der lokalen,
# gitignorierten `examples/q958/local.nix` — auch der Tiering-Schalter
# (`q958Example.tiering.enable`) bleibt dort gueltig.
#
# Die Datei bleibt bestehen (nichts wird geloescht) und ist ein LEERES Modul:
# ein versehentlicher Import erzeugt keine zweite Options-Deklaration.
_: { }

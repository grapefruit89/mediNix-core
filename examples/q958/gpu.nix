# ---
# id: "q958-example-gpu"
# title: "Q958 GPU: Intel Gen 9 (Coffee Lake) auf intel-legacy gepinnt"
# domain: 50
# folder: "examples/q958"
# status: example
# complexity: 1
# last_reviewed: 2026-12-10
# links:
#   adr: ADR-0000
# anchors: ["declarative", "single-source-of-truth", "host-vs-guest"]
# ---
# examples/q958/gpu.nix — der Q958-Fall des gemeinsamen GPU-Schalters.
#
# Der Schalter selbst liegt in examples/host-template/gpu.nix (fuenf Zustaende,
# rein deklarativ, kein /sys/lspci zur Eval-Zeit). Diese Datei pinnt ihn auf
# die verbaute Hardware:
#
#   i3-9100 = Coffee Lake-S = Intel Gen 9  ->  intel-legacy
#
# Warum legacy: `pkgs.intel-compute-runtime` (NEO) deckt nur noch Gen 12+ (Xe)
# ab. Auf Gen 9 findet der OpenCL-ICD-Loader keinen Vendor — Jellyfin startet,
# VA-API laeuft, aber HDR-Tone-Mapping faellt STILL auf die 4 CPU-Kerne
# zurueck (kein Logfehler). Der Legacy-Zweig setzt deshalb
# intel-compute-runtime-legacy1 + VDPAU-Bruecke und exportiert
# OCL_ICD_VENDORS fuer die Jellyfin-Unit.
#
# Die Generationslogik bleibt Host-Wissen (Nix Drama/LEGACY-Q958-HARVEST §8.1);
# der portable Flake-Default in 5-medinix-core/55-core/551-jellyfin.nix bleibt modern.
{ ... }:
{
  imports = [ ../host-template/gpu.nix ];

  medinix.host.gpu.vendor = "intel-legacy";
}

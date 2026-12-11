# ---
# id: "host-template-gpu"
# title: "Host-GPU-Schalter (deklarativ, ohne /sys oder lspci)"
# domain: 50
# folder: "examples/host-template"
# status: example
# complexity: 2
# last_reviewed: 2026-12-10
# links:
#   adr: ADR-0000
# anchors: ["declarative", "single-source-of-truth", "least-privilege", "fail-closed"]
# ---
# examples/host-template/gpu.nix — Host-Helfer, NICHT Teil der Default-Module.
#
# Eine einzige Wahrheit fuer die GPU des Zielhosts. Der Wert kommt aus der
# Hardware-Angabe des Hosts (lspci -nn -d ::0300, siehe README) und wird in
# drei Dinge uebersetzt:
#
#   1. medinix.hardware.accel  — exakter Zustand ("intel-legacy" usw.);
#      mediNix-core (551) leitet daraus Geraete, Pakete und die
#      Umgebungsvariablen (LIBVA_DRIVER_NAME, OCL_ICD_VENDORS) ab
#   2. hardware.graphics       — VA-API-/OpenCL-Pakete (Host-Eigentum)
#   3. services.xserver.videoDrivers / hardware.nvidia — nur NVIDIA
#
# KEINE eigenen systemd-Environment-Zuweisungen hier: die Variablen stehen im
# Vendor-Record von 5-medinix-core/50-core/gpu.nix. Zwei Quellen fuer OCL_ICD_VENDORS waeren
# eine Definitions-Kollision (oder schlimmer: zwei verschiedene Pfade).
#
# Bewusst KEINE Laufzeit-Erkennung (/sys, lspci, dmidecode): ein Host, der
# seine GPU nicht kennt, soll den Build brechen, statt still die falsche
# Transcode-Pipeline zu fahren. Die Erkenntnis "Intel Gen 9 braucht
# intel-compute-runtime-legacy1" ist Host-Wissen (siehe
# Nix Drama/LEGACY-Q958-HARVEST.md §8.1) — nicht Flake-Wissen. Deshalb steht
# die Paketwahl hier im Host-Template und nicht in 5-medinix-core/55-core/551-jellyfin.nix.
{
  lib,
  pkgs,
  config,
  ...
}:
let
  cfg = config.medinix.host.gpu;

  isIntel = cfg.vendor == "intel-legacy" || cfg.vendor == "intel-modern";

  # Gen 9…11 (Coffee Lake … Rocket Lake) brauchen das Legacy-NEO-Runtime;
  # das moderne intel-compute-runtime deckt nur noch Gen 12+ (Xe) ab.
  intelLegacyPackages = [
    pkgs.intel-media-driver
    pkgs.intel-compute-runtime-legacy1
    pkgs.vpl-gpu-rt
    pkgs.intel-vaapi-driver
    pkgs.libvdpau-va-gl # VDPAU-Bruecke (Harvest-Set fuer Coffee Lake)
  ];
  intelModernPackages = [
    pkgs.intel-media-driver
    pkgs.intel-compute-runtime
    pkgs.vpl-gpu-rt
    pkgs.intel-vaapi-driver
  ];
in
{
  options.medinix.host.gpu.vendor = lib.mkOption {
    type = lib.types.enum [
      "none"
      "intel-legacy"
      "intel-modern"
      "amd"
      "nvidia"
    ];
    default = "none";
    description = ''
      GPU-Familie des Zielhosts. Setzt medinix.hardware.accel und die
      Treiberpakete; die Option ist die einzige Quelle — medinix.hardware.accel
      wird hieraus abgeleitet und darf nicht zusaetzlich gesetzt werden.

      - "none":          Headless, keine Beschleunigung (accel = "none")
      - "intel-legacy":  Intel Gen 9…11, OpenCL via intel-compute-runtime-legacy1
      - "intel-modern":  Intel Gen 12+ (Xe), OpenCL via intel-compute-runtime
      - "amd":           ROCm-OpenCL (rocmPackages.clr.icd), VA-API via Mesa
      - "nvidia":        proprietary/open NVIDIA-Treiber, NVENC
    '';
  };

  config = lib.mkMerge [
    # ── none: bewusst keine Treiberpakete ────────────────────────────────
    # mkForce, damit ein zufaellig mitgeladenes Modul die Headless-Absicht
    # nicht still aufhebt (z. B. ein generisches Desktop-Profil).
    (lib.mkIf (cfg.vendor == "none") {
      medinix.hardware.accel = "none";
      hardware.graphics.enable = lib.mkForce false;
    })

    # ── Intel (alt + neu) ────────────────────────────────────────────────
    (lib.mkIf isIntel {
      # Exakter Zustand statt Sammelbegriff: 551 nimmt daraus den passenden
      # Vendor-Record (Legacy-NEO vs. NEO) inklusive der Env-Variablen.
      medinix.hardware.accel = if cfg.vendor == "intel-legacy" then "intel-legacy" else "intel-modern";
      hardware.graphics = {
        enable = true;
        # mkForce, weil 551 den Vendor-Record per `lib.mkDefault` beitraegt.
        # Listen addieren sich bei gleicher Prioritaet; legacy1 + modern
        # nebeneinander im ICD-Loader ist genau der Zustand, der auf Gen 9
        # still den falschen Vendor waehlt.
        extraPackages = lib.mkForce (
          if cfg.vendor == "intel-legacy" then intelLegacyPackages else intelModernPackages
        );
      };
    })

    # ── AMD: VA-API kommt aus Mesa, OpenCL aus ROCm ──────────────────────
    (lib.mkIf (cfg.vendor == "amd") {
      medinix.hardware.accel = "amd";
      hardware.graphics = {
        enable = true;
        extraPackages = [ pkgs.rocmPackages.clr.icd ];
      };
    })

    # ── NVIDIA: Treiber + offenes Kernelmodul, NVENC uebernimmt Jellyfin ──
    (lib.mkIf (cfg.vendor == "nvidia") {
      medinix.hardware.accel = "nvidia";
      hardware.graphics.enable = true;
      services.xserver.videoDrivers = [ "nvidia" ];
      hardware.nvidia.open = true;
    })
  ];
}

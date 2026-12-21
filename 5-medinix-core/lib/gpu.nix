# ---
# id: "50-foundation-gpu"
# kind: library
# title: "GPU hardware acceleration abstraction"
# status: active
# anchors: ["abstraction", "poka-yoke", "least-privilege", "dry"]
# upstream: "intern"
# provides: ["gpuLib"]
# requires: []
# ---
#
# Herstellerunabhaengige Hardwarebeschleunigung — fuenf Zustaende, rein
# deklarativ aus der Host-Config abgeleitet (kein /sys, kein lspci, kein
# dmidecode zur Eval-Zeit; der Korridor verbietet Impurity):
#
#   nvidia        services.xserver.videoDrivers / hardware.nvidia.*
#   intel-legacy  intel-compute-runtime-legacy1 oder intel-vaapi-driver
#   intel-modern  intel-media-driver, vpl-gpu-rt oder intel-compute-runtime
#   amd           hardware.graphics.enable = true, ohne NVIDIA/Intel-Pakete
#   none          hardware.graphics.enable = false, kein NVIDIA
#
# Jeder Record traegt neben Geraeten/Gruppen/Paketen auch `env`: die
# Umgebungsvariablen, die den richtigen Treiber im Prozess waehlen
# (LIBVA_DRIVER_NAME, OCL_ICD_VENDORS, LIBVA_DRIVERS_PATH, VDPAU_DRIVER).
# 55-core/551-jellyfin.nix uebernimmt sie unveraendert in die Service-Unit —
# damit gibt es genau EINE Stelle, an der ein Vendor-Wechsel passiert.
#
# GRUNDSTEIN (Issue #27, 2026-12-21, UNGETESTET): Spaeter soll dieser Record ein
# Hardware-Capability-Profil tragen (Render-Device, VAAPI/NVENC, Decoder-Codecs,
# 10/12-Bit HEVC/VP9, AV1, Enhanced NVDEC, Low-Power/HuC, Tonemapping/VPP-Faehigkeit).
# Diese Werte duerfen nur aus realer Messung unter dem Zielhost stammen (vainfo/
# Transcode-Smoke-Test) und werden von 551 fuer Encoding-Seed, Assertions und
# Transcode-Matrix verwendet; bis dahin bleibt alles konservativ/unveraendert.
{ lib, pkgs }:
let
  # Paketnamen stabil vergleichen: `pname` bleibt bei Overrides gleich, `name`
  # traegt die Version. Beides wird geprueft, damit ein umbenanntes Derivat
  # nicht still die Erkennung verliert.
  pkgName = p: p.name or (p.pname or "");
  hasPkg = needles: list: builtins.any (p: builtins.any (n: lib.hasInfix n (pkgName p)) needles) list;

  vendors = {

    # ── Intel Gen 9…11 (Coffee Lake … Rocket Lake) ──────────────────────────
    # Diese Generationen brauchen das Legacy-NEO-OpenCL; `intel-compute-runtime`
    # deckt nur Gen 12+ (Xe). Ohne den expliziten ICD-Pfad findet der Loader
    # keinen Vendor und Jellyfins Tonemapping faellt STILL auf die CPU zurueck.
    intel-legacy = {
      description = "Intel QuickSync (Gen 9…11) über VAAPI, OpenCL via Legacy-NEO";
      hwaccel = "vaapi";
      decoder = {
        api = "vaapi";
        mpv = "vaapi";
        jellyfinHardwareDecoding = "copy";
      };
      devices = [
        "/dev/dri"
        "/dev/dri/card0"
        "/dev/dri/renderD128"
      ];
      renderDevice = "/dev/dri/renderD128";
      packages = with pkgs; [
        intel-media-driver
        intel-compute-runtime-legacy1
        vpl-gpu-rt
        intel-vaapi-driver
        libvdpau-va-gl # VDPAU-Bruecke fuer Coffee Lake
      ];
      groups = [
        "video"
        "render"
      ];
      env = {
        LIBVA_DRIVER_NAME = "iHD";
        LIBVA_DRIVERS_PATH = "${pkgs.intel-media-driver}/lib/dri";
        OCL_ICD_VENDORS = "${pkgs.intel-compute-runtime-legacy1}/etc/OpenCL/vendors";
        VDPAU_DRIVER = "va_gl";
      };
    };

    # ── Intel Gen 12+ (Xe / Arc / Battlemage) ──────────────────────────────
    intel-modern = {
      description = "Intel QuickSync (Gen 12+) über VAAPI, OpenCL via NEO";
      hwaccel = "vaapi";
      decoder = {
        api = "vaapi";
        mpv = "vaapi";
        jellyfinHardwareDecoding = "copy";
      };
      devices = [
        "/dev/dri"
        "/dev/dri/card0"
        "/dev/dri/renderD128"
      ];
      renderDevice = "/dev/dri/renderD128";
      packages = with pkgs; [
        intel-media-driver
        intel-compute-runtime
        vpl-gpu-rt
        intel-vaapi-driver
      ];
      groups = [
        "video"
        "render"
      ];
      env = {
        LIBVA_DRIVER_NAME = "iHD";
        LIBVA_DRIVERS_PATH = "${pkgs.intel-media-driver}/lib/dri";
        OCL_ICD_VENDORS = "${pkgs.intel-compute-runtime}/etc/OpenCL/vendors";
        VDPAU_DRIVER = "va_gl";
      };
    };

    # ── AMD (GCN und neuer) ─────────────────────────────────────────────────
    # Bewusst KEIN OCL_ICD_VENDORS: ROCm registriert seinen ICD ueber
    # `hardware.graphics.extraPackages`; ein falsch geratener Pfad wuerde den
    # Loader auf ein leeres Verzeichnis festnageln und OpenCL komplett kappen.
    amd = {
      description = "AMD über VAAPI (Mesa) / OpenCL via ROCm";
      hwaccel = "vaapi";
      decoder = {
        api = "vaapi";
        mpv = "vaapi";
        jellyfinHardwareDecoding = "copy";
      };
      devices = [
        "/dev/dri"
        "/dev/dri/card0"
        "/dev/dri/renderD128"
      ];
      renderDevice = "/dev/dri/renderD128";
      packages = with pkgs; [
        mesa
        libva-utils
        rocmPackages.clr.icd
      ];
      groups = [
        "video"
        "render"
      ];
      env = {
        LIBVA_DRIVER_NAME = "radeonsi";
      };
    };

    # ── NVIDIA ──────────────────────────────────────────────────────────────
    # NVENC/NVDEC laufen ohne libva; ein LIBVA_DRIVER_NAME waere hier falsch
    # (NVIDIA liefert kein VA-API). Der Treiber selbst ist Host-Sache
    # (Kernelmodul + unfree) — mediNix kann ihn nicht aktivieren.
    nvidia = {
      description = "NVIDIA NVENC/NVDEC";
      hwaccel = "nvenc";
      decoder = {
        api = "nvdec";
        mpv = "nvdec";
        jellyfinHardwareDecoding = "copy";
      };
      devices = [
        "/dev/nvidia0"
        "/dev/nvidiactl"
        "/dev/nvidia-modeset"
        "/dev/nvidia-uvm"
        "/dev/nvidia-uvm-tools"
      ];
      renderDevice = "";
      packages = with pkgs; [
        nvidia-vaapi-driver
        libva-utils
      ];
      groups = [ "video" ];
      env = { };
    };

    # ── Keine Beschleunigung ────────────────────────────────────────────────
    none = {
      description = "Software-Transkodierung (CPU)";
      hwaccel = "none";
      decoder = {
        api = "none";
        mpv = "no";
        jellyfinHardwareDecoding = "none";
      };
      devices = [ ];
      renderDevice = "";
      packages = [ ];
      groups = [ ];
      env = { };
    };
  };

  # Alle beschleunigten Vendor-Records nutzen fuer den eingebetteten
  # libmpv-Pfad `jellyfinHardwareDecoding = "copy"` (mpv `auto-copy`): mpv
  # waehlt daraus zur Laufzeit den passenden Decoder (VAAPI/NVDEC), ohne dass
  # das generische Player-Modul einen Hersteller hartkodiert. Direktes
  # Zero-Copy-VAAPI ist im libmpv-/OpenGL-Renderpfad nicht der stabile Default.
  #
  # Reihenfolge = Praezedenz, und sie ist der eigentliche Wert dieser Funktion:
  #   1. NVIDIA gewinnt, weil der Host-Treiber das Geraet besitzt.
  #   2. Legacy-NEO VOR dem modernen Intel-Zweig, weil das Legacy-Set
  #      `intel-media-driver` ebenfalls enthaelt (sonst faelschlich "modern").
  #   3. `intel-vaapi-driver` allein (i965) ist der Altfall → ebenfalls legacy.
  #   4. Alles andere mit graphics.enable ist AMD (Mesa/ROCm).
  #
  # FALLE `hardware.nvidia.modesetting.enable`: nixpkgs setzt den Default
  # dynamisch auf `lib.versionAtLeast cfg.package.version "535"`. Weil
  # `hardware.nvidia.package` immer einen Wert hat, ist der Default auf JEDEM
  # Host true — auch ohne NVIDIA-Karte. Der Wert allein ist deshalb kein
  # Signal (er machte jeden Host zu "nvidia", gemessen 2026-12-11). NVIDIA
  # erkennt man an einem echten Treiber-Wunsch: videoDrivers, Container-
  # Toolkit oder eine Prime-/Datacenter-Funktion, die ohne Treiber sinnlos ist.
  detect =
    hostConfig:
    let
      extra = hostConfig.hardware.graphics.extraPackages or [ ];
      drivers = hostConfig.services.xserver.videoDrivers or [ ];
      hasNvidia =
        (lib.elem "nvidia" drivers)
        || (hostConfig.hardware.nvidia-container-toolkit.enable or false)
        || (hostConfig.hardware.nvidia.prime.sync.enable or false)
        || (hostConfig.hardware.nvidia.prime.offload.enable or false)
        || (hostConfig.hardware.nvidia.prime.reverseSync.enable or false)
        || (hostConfig.hardware.nvidia.datacenter.enable or false);
      hasLegacyNeo = hasPkg [ "intel-compute-runtime-legacy1" ] extra;
      hasModern = hasPkg [ "intel-media-driver" "vpl-gpu-rt" "intel-compute-runtime" ] extra;
      hasOldVaapi = hasPkg [ "intel-vaapi-driver" ] extra;
      hasGraphics = hostConfig.hardware.graphics.enable or false;
    in
    if hasNvidia then
      "nvidia"
    else if hasLegacyNeo then
      "intel-legacy"
    else if hasModern then
      "intel-modern"
    else if hasOldVaapi then
      "intel-legacy"
    else if hasGraphics then
      "amd"
    else
      "none";

  # Altwerte bleiben gueltig: "intel" war immer das moderne Set, "vaapi" war
  # das alte AMD/Alias. Beide werden normalisiert, damit bestehende
  # Host-Configs nicht brechen.
  normalize =
    accel:
    if accel == "vaapi" then
      "amd"
    else if accel == "intel" then
      "intel-modern"
    else
      accel;

  resolve = accel: vendors.${normalize accel} or vendors.none;
in
{
  inherit
    vendors
    detect
    resolve
    normalize
    ;

  accelTypes = [
    "auto"
    "intel"
    "intel-legacy"
    "intel-modern"
    "amd"
    "nvidia"
    "vaapi"
    "none"
  ];
}

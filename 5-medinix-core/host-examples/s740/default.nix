# ---
# id: "s740-example-default"
# title: "S740 Living Example — Einstiegspunkt (Fujitsu Futro S740, Media-Player)"
# domain: 50
# folder: "host-examples/s740"
# status: example
# complexity: 3
# last_reviewed: 2026-12-14
# links:
#   adr: ADR-0000
# anchors: ["declarative", "single-source-of-truth", "least-privilege", "host-vs-guest"]
# ---
# 5-medinix-core/host-examples/s740/default.nix — Host-Beispiel: Futro S740
# als reiner Jellyfin-Player (cage + jellyfin-desktop, WLAN primaer, LAN-Fallback,
# headless).
#
# ALLE host-spezifischen Werte liegen ausschliesslich in diesem Ordner:
#   local.nix                  -> Hostname, DNS, WLAN, SSH-Keys (gitignored)
#   hardware-configuration.nix -> Disks, Boot, Kernel-Module (gitignored)
# Die Vorlagen stehen in *.example und sind versioniert.
{ inputs, lib, ... }:
{
  imports = [
    inputs.mediNix-core.nixosModules.s740
  ]
  ++ lib.optional (builtins.pathExists ./local.nix) ./local.nix
  ++ lib.optional (builtins.pathExists ./hardware-configuration.nix) ./hardware-configuration.nix;

  medinix.cluster = {
    serverLanIp = lib.mkDefault "192.0.2.10";
    playerLanIp = lib.mkDefault "192.0.2.20";
    jellyfinDomain = lib.mkDefault "jellyfin.m7c5.de";
    idDomain = lib.mkDefault "id.m7c5.de";
  };

  # Host-Identitaet — generischer Platzhalter, local.nix ueberschreibt.
  networking.hostName = lib.mkDefault "s740";

  boot.loader.systemd-boot.enable = lib.mkDefault true;
  boot.loader.efi.canTouchEfiVariables = lib.mkDefault true;
  boot.loader.timeout = lib.mkDefault 3;

  system.stateVersion = lib.mkDefault "26.05";
}

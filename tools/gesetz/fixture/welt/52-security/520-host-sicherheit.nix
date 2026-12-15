# ---
# id: "host-sicherheit"
# num: 520
# title: "Host-Sicherheit — Konten, Härtung, Paketfilter"
# status: active
# anchors: ["defense-in-depth", "least-privilege", "defensive-programming"]
# upstream: "github:NixOS/nixpkgs"
# changelog: "https://nixos.org/manual/nixos/stable/release-notes"
# version_source: "nixpkgs"
# provides: []
# requires: []
# ---
# Übersetzung von `52-security/520-core-security.nix` in das neue Format.
# Bewusst weggelassen: das dreiwertige `hostIntegration.*` (der Flake besitzt den
# Host), der Zwischenschritt `medinix.recommended.*` (Werte werden gesetzt) und
# das Gate `medinix.enable` (die Datei wird importiert oder nicht).
# `networking.firewall.checkReversePath` besitzt 525, nicht diese Datei:
# zwei Defaults auf derselben Option kollidieren.
{ config, lib, ... }:

let
  cfg = config.medinix;
  em = cfg.security.emergencyUser;
  fde = cfg.security.fde;

  ableitung = (import ../50-foundation/500-ableitung.nix { }).medinix.foundation;
  identitaeten = (import ../50-foundation/501-registry.nix { }).medinix.identitaeten;

  # Nur drei Schlüsseltypen sind erlaubt. RSA und Software-ECDSA brechen den Build.
  erlaubteTypen = [
    "ssh-ed25519"
    "sk-ssh-ed25519@openssh.com"
    "sk-ecdsa-sha2-nistp256@openssh.com"
  ];
  erlaubt = erlaubteTypen ++ map (t: "${t}-cert-v01@openssh.com") erlaubteTypen;
  typVon = key: lib.head (lib.splitString " " (lib.trim key));
  deklariert = cfg.security.loginKeys ++ lib.optionals em.enable em.sshKeys;
  fremdeTypen = lib.unique (
    map typVon (lib.filter (k: !(builtins.elem (typVon k) erlaubt)) deklariert)
  );

  sudoRegeln =
    let
      dienste = em.allowedServices;
      unitOf = n: (identitaeten.${n} or { }).unit or n;
      cmds = map (n: "/run/current-system/sw/bin/systemctl restart ${unitOf n}.service") dienste;
    in
    lib.optionalString (cmds != [ ]) ''
      media-admin ALL=(root) NOPASSWD: ${lib.concatStringsSep ", " cmds}
    ''
    + ''
      media-admin ALL=(root) NOPASSWD: /run/current-system/sw/bin/systemctl status * --no-pager
    '';
in
{
  # _0 foundation
  options.medinix.security.loginKeys = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    description = "Öffentliche SSH-Schlüssel für root. Leer = kein Root-Login.";
  };

  options.medinix.security.emergencyUser = {
    enable = lib.mkEnableOption "Notfallkonto media-admin";
    sshKeys = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Schlüssel des Notfallkontos.";
    };
    allowedServices = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Identitäten, die media-admin neu starten darf. Leer ist ein Konfigurationsfehler.";
    };
  };

  options.medinix.security.fde = {
    enable = lib.mkEnableOption "LUKS2 root mit TPM2-Entsperrung";
    rootUuid = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "UUID der LUKS-Root-Partition (blkid).";
    };
  };

  options.medinix.firewall.debug = lib.mkEnableOption "Paketfilter im Reject-Modus mit Logging";

  options.medinix.firewall.rateLimitPort80 = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "nftables-Ratenbegrenzung auf Port 80 (25/min je Quelle).";
  };

  # _2 security
  config.users.groups.media.gid = ableitung.sharedGid;

  config.users.users.media = {
    isSystemUser = true;
    group = "nogroup";
    extraGroups = [ "media" ];
  };

  config.boot.kernel.sysctl = {
    "kernel.kptr_restrict" = 2;
    "kernel.dmesg_restrict" = 1;
    "kernel.kexec_load_disabled" = 1;
    "kernel.yama.ptrace_scope" = 1;
    "fs.protected_hardlinks" = 1;
    "fs.protected_symlinks" = 1;
    "fs.protected_fifos" = 2;
    "fs.protected_regular" = 2;
    "net.ipv4.conf.all.accept_redirects" = 0;
    "net.ipv6.conf.all.accept_redirects" = 0;
    "net.ipv4.conf.all.accept_source_route" = 0;
    "net.ipv4.conf.all.rp_filter" = 2;
    "net.ipv4.conf.default.rp_filter" = 2;
  };

  config.networking.firewall.rejectPackets = lib.mkIf cfg.firewall.debug true;
  config.networking.firewall.logRefusedConnections = lib.mkIf cfg.firewall.debug true;

  config.networking.nftables.tables.medinix_ratelimit =
    lib.mkIf (cfg.firewall.rateLimitPort80 && config.networking.nftables.enable) {
    family = "inet";
    content = ''
      chain ingress_limit {
        type filter hook input priority filter - 1; policy accept;
        tcp dport 80 meter flood-http { ip saddr limit rate over 25/minute burst 50 packets } drop
      }
    '';
  };

  config.users.users.root.openssh.authorizedKeys.keys =
    lib.mkIf (cfg.security.loginKeys != [ ]) cfg.security.loginKeys;

  config.users.users.media-admin = lib.mkIf em.enable {
    isNormalUser = true;
    extraGroups = [ "media" ];
    openssh.authorizedKeys.keys = em.sshKeys;
  };

  config.security.sudo.extraConfig = lib.mkIf em.enable sudoRegeln;

  config.boot.initrd.systemd.enable = lib.mkIf fde.enable true;

  config.boot.initrd.luks.devices.root = lib.mkIf fde.enable {
    device = "/dev/disk/by-uuid/${toString fde.rootUuid}";
    crypttabExtraOpts = [ "tpm2-device=auto" ];
  };

  # _9 guardrails
  config.assertions = lib.mkMerge [
    [
      {
        assertion = config.networking.firewall.enable || config.networking.nftables.enable;
        message = ''
          [medinix] Kein Paketfilter aktiv: networking.firewall.enable oder
          networking.nftables.enable muss gesetzt sein.
        '';
      }
      {
        assertion = fremdeTypen == [ ];
        message = ''
          [medinix] SSH-Keyformat gesperrt: ${lib.concatStringsSep ", " fremdeTypen}
          Erlaubt sind ssh-ed25519, sk-ssh-ed25519@openssh.com und
          sk-ecdsa-sha2-nistp256@openssh.com (je auch als -cert-v01@openssh.com).
        '';
      }
    ]
    (lib.mkIf em.enable [
      {
        assertion = em.allowedServices != [ ];
        message = ''
          [medinix] Notfallkonto ohne allowedServices ist ein Konfigurationsfehler.
        '';
      }
      {
        assertion = lib.all (n: identitaeten ? ${n}) em.allowedServices;
        message = ''
          [medinix] allowedServices nennt unbekannte Identitäten:
          ${lib.concatStringsSep ", " (lib.filter (n: !(identitaeten ? ${n})) em.allowedServices)}
        '';
      }
    ])
    (lib.mkIf fde.enable [
      {
        assertion = fde.rootUuid != null;
        message = ''
          [medinix] security.fde.enable braucht security.fde.rootUuid.
          Vor dem ersten Boot:
            systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=0+2+7 /dev/disk/by-uuid/<UUID>
        '';
      }
    ])
  ];
}

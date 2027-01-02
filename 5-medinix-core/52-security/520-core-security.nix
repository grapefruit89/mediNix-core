# ---
# id: "core-security"
# kind: module
# num: 520
# title: "Host baseline: media GID, break-glass user, recommended sysctl, optional LUKS+TPM2"
# status: active
# anchors: ["defense-in-depth", "least-privilege", "site-reliability-engineering"]
# upstream: "intern"
# ---
# 520 is the host-baseline organ for domain 52.
# Not a kitchen sink: VPN stays in 525 + 526 (different failure domain).
# Former 528 (FDE prep) and 529 (recommended.* only) were header-heavy stubs.
{ config, lib, ... }:

let
  cfg = config.medinix;
  em = cfg.security.emergencyUser;
  fde =
    cfg.security.fde or {
      enable = false;
      rootUuid = null;
    };
  df = import ../lib/framework.nix { inherit lib; };
  manifest = config.medinix.manifest or { };

  # ── Keyformat-Politik (SCRATCHBOARD S-82) ─────────────────────────────────
  # Erlaubt sind ed25519, die beiden FIDO2-Varianten und der
  # Post-Quantum-Hybrid ssh-mldsa44-ed25519 (OpenSSH >= 10.6, #212).
  # Die experimentelle Schreibweise ssh-mldsa44-ed25519@openssh.com
  # (10.4/10.5) bleibt gesperrt: sie ist nicht kompatibel zum finalen Typ.
  # ecdsa-sha2-* (Software-ECDSA), ssh-rsa (jede Laenge) und ssh-dss sind
  # gesperrt. Die Zertifikatsformen derselben Typen bleiben erlaubt (gleiche
  # Krypto, nur mit CA-Signatur).
  #
  # Geprueft wird das Typfeld der authorized_keys-Zeile. Das ist hier korrekt,
  # weil RSA komplett gesperrt ist: eine RSA-Zeile beginnt immer mit "ssh-rsa",
  # auch wenn spaeter rsa-sha2-512 verhandelt wird - ein Allowlist-Check darf
  # deshalb nicht auf "rsa-sha2-*" pruefen.
  allowedKeyTypes = [
    "ssh-ed25519"
    "ssh-mldsa44-ed25519"
    "sk-ssh-ed25519@openssh.com"
    "sk-ecdsa-sha2-nistp256@openssh.com"
  ];
  allowedKeyTypesWithCerts = allowedKeyTypes ++ map (t: "${t}-cert-v01@openssh.com") allowedKeyTypes;
  # authorized_keys-Zeilen koennen Optionen vor dem Key-Typ tragen
  # (z. B. restrict, command="..."). Wir pruefen den ersten Key-Typ-Token,
  # nicht blind das erste Wort der Zeile.
  keyTypeOf =
    key:
    let
      tokens = lib.filter (t: t != "") (lib.splitString " " (lib.trim key));
    in
    lib.findFirst (t: builtins.match "(ssh-|ecdsa-|sk-).*" t != null) "" tokens;
  allUserKeys = lib.concatLists (
    lib.mapAttrsToList (_name: u: u.openssh.authorizedKeys.keys or [ ]) (config.users.users or { })
  );
  initrdKeys = config.boot.initrd.network.ssh.authorizedKeys or [ ];
  declaredKeys = lib.unique (
    cfg.security.loginKeys ++ lib.optionals em.enable em.sshKeys ++ allUserKeys ++ initrdKeys
  );
  badKeyTypes = lib.unique (
    map keyTypeOf (
      lib.filter (key: !(builtins.elem (keyTypeOf key) allowedKeyTypesWithCerts)) declaredKeys
    )
  );
in
{
  options.medinix.firewall.debug = lib.mkEnableOption "Firewall-Debug-Modus (reject + Logging statt stillem drop)";
  options.medinix.firewall.rateLimitPort80 = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Aktiviert kernel-nahes Rate-Limiting via nftables auf Port 80 und 443 (D-27-03, P0 #292: 443 war ungedrosselt).";
  };

  # `medinix.recommended.sysctl` bleibt reine EMPFEHLUNG: Publish-Don't-Apply
  # (ADR-0003, Abschnitt Host-Integration). 520 schreibt kein `boot.kernel.sysctl`.
  #
  # Historie (2026-12-01): Ein Consumer (Option `applyRecommendedSysctl`,
  # `boot.kernel.sysctl = lib.mkDefault cfg.recommended.sysctl`) wurde wieder
  # entfernt. Er hat ADR-0003 stillschweigend ausgehebelt und war fuer den
  # einzigen kritischen Wert redundant: `50-foundation/502-host.nix:94` setzt
  # rp_filter=2 bereits selbst. Der Befund "deklariert, aber nicht wirksam" war
  # falsch - die Empfehlung ist absichtlich nicht angewendet.
  #
  # Wer die Werte will, setzt sie im HOST. Nicht hier.

  options.medinix.security.fde = {
    enable = lib.mkEnableOption "LUKS2 root + TPM2 unlock (initrd systemd)";
    rootUuid = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "UUID of the LUKS root partition (blkid).";
    };
  };

  config = lib.mkMerge [

    (lib.mkIf cfg.enable {
      users.groups.media.gid = df.sharedGid;
      users.users.media = {
        isSystemUser = true;
        group = "media";
      };

      assertions = [
        # C1: firewall = managed → mediNix OWNS the packet filter AND it MUST be
        # active. 500 enables networking.firewall.enable in that case; this
        # assertion is the guardrail. external/off make no claim.
        {
          assertion =
            cfg.hostIntegration.firewall != "managed"
            || config.networking.firewall.enable
            || config.networking.nftables.enable;
          message = ''
            [mediNix] hostIntegration.firewall = managed but no host firewall is
            active (500 enables networking.firewall.enable). Ref: ADR-52.
          '';
        }
        {
          # Security on, not opt-in: mediNix enabled with external/off
          # packet filter is a silent no-op. Host must hand ownership
          # to mediNix (managed) explicitly.
          assertion =
            (cfg.hostIntegration.firewall != "external"
              || config.networking.firewall.enable
              || config.networking.nftables.enable)
            && (cfg.hostIntegration.nftables != "external" || config.networking.nftables.enable);
          message = ''
            [mediNix] Security gate: hostIntegration firewall/nftables =
            external claims the host runs it, but neither networking.firewall
            nor networking.nftables is enabled. Enable it on the host or set
            hostIntegration to "managed".
          '';
        }
        # One packet-filter owner only (firewall XOR nftables managed).
        {
          assertion =
            !(cfg.hostIntegration.firewall == "managed" && cfg.hostIntegration.nftables == "managed");
          message = ''
            [mediNix] Set only one packet-filter owner: firewall = managed XOR
            nftables = managed. Ref: ADR-52.
          '';
        }
      ];

      # Host may apply these. 520 does not write boot.kernel.sysctl itself
      # (additive host integration — README).
      medinix.recommended.sysctl = {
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
      medinix.recommended.firewall.checkReversePath = false;
      medinix.recommended.mountOptions.staging = [
        "noexec"
        "nosuid"
        "nodev"
      ];
    })

    # T-12: Declarative firewall debug-reject mode
    (lib.mkIf (cfg.enable && cfg.firewall.debug && cfg.hostIntegration.firewall == "managed") {
      networking.firewall.rejectPackets = true;
      networking.firewall.logRefusedConnections = true;
    })

    # D-27-03 + P0 #292: Kernel-nahes Rate-Limiting auf Port 80 UND 443
    # (Ersatz fuer caddy-ratelimit; 443 = Login-Brute-Force-Flaeche).
    # Zaehlt nur neue TCP-Verbindungen (ct state new), getrennt fuer IPv4/IPv6;
    # ACKs etablierter Verbindungen und IPv6-Verkehr werden nicht mehr umgangen.
    (lib.mkIf (cfg.enable && cfg.firewall.rateLimitPort80 && cfg.hostIntegration.nftables == "managed")
      {
        networking.nftables.tables.medinix_ratelimit = {
          family = "inet";
          content = ''
            chain ingress_limit {
              type filter hook input priority filter - 1; policy accept;
              meta nfproto ipv4 tcp dport 80 ct state new meter flood_http_v4 { ip saddr limit rate over 25/minute burst 50 packets } drop
              meta nfproto ipv6 tcp dport 80 ct state new meter flood_http_v6 { ip6 saddr limit rate over 25/minute burst 50 packets } drop
              meta nfproto ipv4 tcp dport 443 ct state new meter flood_https_v4 { ip saddr limit rate over 100/minute burst 200 packets } drop
              meta nfproto ipv6 tcp dport 443 ct state new meter flood_https_v6 { ip6 saddr limit rate over 100/minute burst 200 packets } drop
              meta nfproto ipv4 udp dport 443 ct state new meter flood_quic_v4 { ip saddr limit rate over 100/minute burst 200 packets } drop
              meta nfproto ipv6 udp dport 443 ct state new meter flood_quic_v6 { ip6 saddr limit rate over 100/minute burst 200 packets } drop
            }
          '';
        };
      }
    )

    # Login-Credential (L-047): Root-SSH-Keys kommen vom Host. Ohne sie - und ohne
    # users.mutableUsers = true - bricht die nixpkgs-Assertion den Build ab
    # (fail-closed, kein Lockout). listOf merged additiv, kein mkForce.
    (lib.mkIf (cfg.enable && cfg.security.loginKeys != [ ]) {
      users.users.root.openssh.authorizedKeys.keys = cfg.security.loginKeys;
    })

    # S-82: Keyformat-Politik. Nur ed25519, ML-DSA-Hybrid und FIDO2-Typen sind
    # erlaubt; Software-ECDSA, RSA und DSA brechen den Build (fail-closed).
    # Geprueft werden ALLE deklarierten Schluessel: loginKeys, Emergency-Keys,
    # users.users.*.openssh.authorizedKeys.keys und initrd-SSH-Keys.
    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = badKeyTypes == [ ];
          message = ''
            [mediNix] SSH-Keyformat gesperrt: ${lib.concatStringsSep ", " badKeyTypes}
            Erlaubt sind ausschliesslich ssh-ed25519, ssh-mldsa44-ed25519,
            sk-ssh-ed25519@openssh.com
            und sk-ecdsa-sha2-nistp256@openssh.com (jeweils auch als
            -cert-v01@openssh.com). ecdsa-sha2-* (Software), ssh-rsa (jede
            Laenge) und ssh-dss sind gesperrt; geprueft werden alle deklarierten
            loginKeys, Emergency-Keys, authorizedKeys.keys und initrd-SSH-Keys.
            Ref: SCRATCHBOARD S-82.
          '';
        }
      ];
    })

    (lib.mkIf (cfg.enable && em.enable) {
      users.users.media-admin = {
        isNormalUser = true;
        extraGroups = [ "media" ];
        openssh.authorizedKeys.keys = em.sshKeys;
      };

      # R14 / C3+C6: only the explicitly allowed units — never "all registry
      # services" (that would auto-grow the privileged surface with the registry).
      security.sudo.extraConfig =
        let
          allowed = em.allowedServices;
          unitOf = n: (manifest.${n} or { }).unitName or n;
          restartCmds = map (n: "/run/current-system/sw/bin/systemctl restart ${unitOf n}.service") allowed;
          cmdString = lib.concatStringsSep ", \\\n                                           " restartCmds;
        in
        lib.optionalString (restartCmds != [ ]) ''
          media-admin ALL=(root) NOPASSWD: ${cmdString}
        ''
        + lib.optionalString (allowed != [ ]) ''
          media-admin ALL=(root) NOPASSWD: ${lib.concatStringsSep ", " (map (n: "/run/current-system/sw/bin/systemctl --no-pager status ${unitOf n}.service") allowed)}
        '';

      assertions = [
        # C6: an emergency user that may restart nothing is a config error —
        # declare intent explicitly instead of an implicit empty default.
        {
          assertion = em.allowedServices != [ ];
          message = ''
            [mediNix] security.emergencyUser.enable with an empty allowedServices
            is not allowed. List the units media-admin may restart. Ref: ADR-52.
          '';
        }
        # C4+C5: every allowlist entry must be a known registry service.
        {
          assertion = lib.all (n: manifest ? ${n}) em.allowedServices;
          message = ''
            [mediNix] security.emergencyUser.allowedServices has unknown service(s):
            ${lib.concatStringsSep ", " (lib.filter (n: !(manifest ? ${n})) em.allowedServices)}
            Ref: ADR-52.
          '';
        }
      ];
    })

    (lib.mkIf (cfg.enable && fde.enable) {
      assertions = [
        {
          assertion = fde.rootUuid != null;
          message = ''
            [mediNix] security.fde.enable requires security.fde.rootUuid.
            Enroll before first boot:
              systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=0+2+7+14+15 /dev/disk/by-uuid/<UUID>
          '';
        }
      ];
      # #212: Kein boot.initrd.systemd.enable mehr — die Option ist in
      # 26.11 entfernt (systemd Stage 1 ist der einzige Pfad). Der
      # LUKS-TPM2-Unlock laeuft ueber crypttabExtraOpts im systemd-initrd.
      boot.initrd.luks.devices."root" = {
        device = "/dev/disk/by-uuid/${fde.rootUuid}";
        crypttabExtraOpts = [ "tpm2-device=auto" ];
      };
    })
  ];
}

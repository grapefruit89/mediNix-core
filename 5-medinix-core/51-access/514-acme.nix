# ---
# id: "acme"
# kind: module
# num: 514
# title: "Flake-managed ACME (Lego) with Cloudflare DNS-01"
# status: active
# anchors: ["least-privilege", "defense-in-depth", "separation-of-concerns", "design-by-contract"]
# upstream: "intern"
# provides: ["acme"]
# ---
# 51-access/514-acme.nix — ACME/Lego DNS-01 via Cloudflare (wildcard TLS)
#
# ACME uses its OWN Cloudflare token (never the DDNS token). No tokenFile.
#   ingress.tls.acmeCredential
# Scope: Zone:DNS:Edit on exactly this zone (TXT _acme-challenge). Keep it
# separate from the DDNS token so a DDNS compromise cannot break TLS issuance.
# References:
#   ADR-51 access:    `docs/adr/ADR-51-access.md`
#   ADR-50 baseline:  `docs/adr/ADR-50-foundation.md`
#   Caddy (511):      `5-medinix-core/51-access/511-caddy.nix#_1-access`
#   IdP (512):        `5-medinix-core/51-access/512-pocket-id.nix#_1-access`
#   DDNS (513):       `5-medinix-core/51-access/513-cloudflare-dns.nix#_1-access`
#   Blocky (515):     `5-medinix-core/51-access/515-blocky.nix#_1-access`
#   Auth proxy (517): `5-medinix-core/51-access/517-oauth2-proxy.nix#_1-access`
#   Ingress contract: `5-medinix-core/51-access/510-ingress-SERVICE.md`
#   Access resolver:  `5-medinix-core/lib/ingress-access.nix`
#   Pin tests:        `tools/tests/test_ingress_hardening.py`
#   Time bootstrap:   `tools/tests/test_time_bootstrap.py`
#   Semantic anchors: declared in the Nixmeta header (`anchors:`), vocabulary
#                     `tools/gesetz/anchors.json`, definitions `docs/anchors/`
{
  lib,
  config,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  ing = cfg.ingress;
  ddns = cfg.dns.ddns;
  acmeHost = ing.tls.acmeHost;
  active = cfg.enable && ing.enable && acmeHost != null;

  # Sealed credential only. The former plaintext env file
  # (`medinix.secrets.cloudflareEnvFile`, a Nix store path) took PRECEDENCE over
  # the sealed token and thus contradicted ADR-0003 §4 ("No secrets in the Nix
  # store"). Removed: historical review finding 9, 2026-10-17.
  credPath = ing.tls.acmeCredential or null;

  # Deliberately hardcoded system service path instead of
  # `security.acme.certs.<name>.credentialFiles`: the nixpkgs module uses plain
  # `LoadCredential` there (not LoadCredentialEncrypted) and only _FILE/_PATH
  # keys; sealed .cred blobs need EnvironmentFile + LoadCredentialEncrypted.
  credRuntime = "/run/credentials/acme-${acmeHost}.service/cf-token";

  # Extra lego/Cloudflare tuning env. nixpkgs' cert option is `environmentFile`
  # (a path), NOT `environment` (a map) — and it would clash with our sealed
  # token EnvironmentFile below. So these vars live in their own env file (no
  # secrets). Replaces the former invalid `environment = { CLOUDFLARE_* }`.
  cfTuningEnv = pkgs.writeText "acme-cloudflare-tuning.env" ''
    CLOUDFLARE_POLLING_INTERVAL=10
    CLOUDFLARE_PROPAGATION_TIMEOUT=120
  '';

  contactMail = if (cfg.domain or null) != null then "admin@${cfg.domain}" else "admin@${acmeHost}";

  # Strong key types only (PP-26-4956 / HNDL hygiene): a missing or weak
  # keyType must fail the build.
  acmeKeyTypesStrong = lib.all (
    name:
    let
      kt = (config.security.acme.certs.${name} or { }).keyType or null;
    in
    kt != null && kt != "ec256" && kt != "rsa2048"
  ) (builtins.attrNames (config.security.acme.certs or { }));
in
{
  # _1 access
  config = lib.mkMerge [
    (lib.mkIf active {
      security.acme = {
        acceptTerms = true;
        defaults = {
          email = contactMail;
          group = "caddy";
          reloadServices = lib.mkDefault [ "caddy.service" ];
        };
        certs.${acmeHost} = {
          domain = acmeHost;
          keyType = "ec384";
          # `*.${acmeHost}` covers exactly ONE label level. If `domain` is a
          # subdomain of `acmeHost` (domain = home.example.com, acmeHost =
          # example.com), 511 renders {name}.home.example.com — the wildcard does
          # NOT cover that, TLS breaks at runtime. Therefore `*.${domain}` is
          # added as an additional SAN. 513 knows the same one-label limit (RT-8),
          # 514 previously did not.
          # Historical review note: 2026-10-17, finding 17.
          extraDomainNames = [
            "*.${acmeHost}"
          ]
          ++ lib.optional (cfg.domain != null && cfg.domain != acmeHost) "*.${cfg.domain}";
          # #212: renewal behavior pinned instead of inheriting upstream defaults.
          # validMinDays 30 = renew with 30 days remaining (LE 90-day cert: at
          # 2/3 lifetime), daily check with 1h jitter, failed-renew retry after
          # 1h instead of a silent daily grid.
          validMinDays = 30;
          renewInterval = "daily";
          renewJitter = "1h";
          renewIntervalFailed = "1h";
          dnsProvider = "cloudflare";
          # lego DNS resolver. (The former `environment = { CLOUDFLARE_* }`
          # block referenced security.acme.certs.<name>.environment, which does
          # not exist in nixpkgs — it broke the whole acmeHost evaluation.)
          dnsResolver = "1.1.1.1:53";
        };
      };

      systemd.services."acme-${acmeHost}" = {
        # #212: renewal failure becomes loud (ntfy) instead of silently waiting
        # for expiry. Pattern like 513/516.
        unitConfig.OnFailure = [ "alert-ntfy@%p.service" ];
        after = lib.optional (
          cfg.timeBootstrap.enable && (cfg.baseline.enable || cfg.enable)
        ) "mediNix-time-gate.service";
        requires = lib.optional (
          cfg.timeBootstrap.enable && (cfg.baseline.enable || cfg.enable)
        ) "mediNix-time-gate.service";
        serviceConfig.EnvironmentFile = [
          credRuntime
          cfTuningEnv
        ];
      };
    })

    # _2 security
    (lib.mkIf active {
      users.groups.caddy = { };
    })

    (lib.mkIf (active && credPath != null) {
      systemd.services."acme-${acmeHost}".serviceConfig.LoadCredentialEncrypted = [
        "cf-token:${credPath}"
      ];
    })

    # _9 guardrails
    (lib.mkIf active {
      assertions = [
        {
          assertion = credPath != null;
          message = ''
            [mediNix] acmeHost is set but no dedicated ACME credential was provided.
            Set ingress.tls.acmeCredential (its OWN token, NOT the DDNS one).
            Ref: ADR-514.
          '';
        }
        {
          assertion =
            !(
              ddns.enable
              && (ddns.cloudflareTokenCredential or null) != null
              && ing.tls.acmeCredential == ddns.cloudflareTokenCredential
            );
          message = ''
            [mediNix] ACME and DDNS must use SEPARATE Cloudflare credentials.
            ingress.tls.acmeCredential == dns.ddns.cloudflareTokenCredential.
            Two tokens limit the blast radius. Ref: ADR-514 / ADR-51.
          '';
        }
        {
          assertion = (ddns.tokenFile or null) == null;
          message = "[mediNix] dns.ddns.tokenFile is rejected. Use a systemd credential.";
        }
        {
          # F6: the wildcard cert *.{acmeHost} must actually cover the vHosts
          # rendered as {name}.{domain}.
          assertion =
            cfg.domain == null
            || cfg.domain == ing.tls.acmeHost
            || lib.hasSuffix ".${ing.tls.acmeHost}" cfg.domain;
          message = ''
            [mediNix] tls.acmeHost = "${ing.tls.acmeHost}" does not cover
            domain = "${cfg.domain}". The vHosts are {name}.{domain}, so the cert
            needs *.{domain} (added as a SAN when domain != acmeHost) or a domain
            that is a subdomain of acmeHost. Use domain == acmeHost or a subdomain
            of acmeHost.
          '';
        }
        {
          assertion = acmeKeyTypesStrong;
          message = ''
            [mediNix/514] security.acme.certs.<name>.keyType must be explicitly set
            to a strong value (at least ec384; neither ec256 nor rsa2048).
            PP-26-4956 / HNDL hygiene.
          '';
        }
      ];
    })
  ];
}

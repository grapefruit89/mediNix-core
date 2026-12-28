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
# ACME uses its OWN Cloudflare token (never the DDNS token). No tokenFile.
#   ingress.tls.acmeCredential
# Scope: Zone:DNS:Edit on exactly this zone (TXT _acme-challenge). Keep it
# separate from the DDNS token so a DDNS compromise cannot break TLS issuance.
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

  # Nur noch das versiegelte Credential. Die frueher bevorzugte Klartext-Env-Datei
  # (`medinix.secrets.cloudflareEnvFile`, ein Nix-Store-Pfad) hatte VORRANG vor dem
  # sealed Token und widersprach damit ADR-0003 §4 ("No secrets in the Nix store").
  # Entfernt: Review 2026-10-17, Finding 9.
  credPath = ing.tls.acmeCredential or null;

  # Bewusst hartkodierter System-Service-Pfad statt
  # `security.acme.certs.<name>.credentialFiles`: das nixpkgs-Modul nutzt dort
  # plain `LoadCredential` (nicht LoadCredentialEncrypted) und nur _FILE/_PATH-Keys;
  # fuer versiegelte .cred-Blobs bleibt EnvironmentFile + LoadCredentialEncrypted.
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

in
lib.mkIf (cfg.enable && ing.enable && acmeHost != null) {
  users.groups.caddy = { };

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
      assertion = lib.all (
        name:
        let
          kt = (config.security.acme.certs.${name} or { }).keyType or null;
        in
        kt != null && kt != "ec256" && kt != "rsa2048"
      ) (builtins.attrNames (config.security.acme.certs or { }));
      message = ''
        [mediNix/514] security.acme.certs.<name>.keyType muss explizit stark gesetzt sein
        (mindestens ec384; weder ec256 noch rsa2048). PP-26-4956 / HNDL-Hygiene.
      '';
    }
  ];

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
      # `*.${acmeHost}` deckt genau EINE Label-Ebene. Ist `domain` ein Subdomain
      # von `acmeHost` (domain = home.example.com, acmeHost = example.com),
      # rendert 511 {name}.home.example.com — das deckt der Wildcard NICHT ab,
      # TLS bricht zur Laufzeit. Deshalb kommt `*.${domain}` als zusaetzliche SAN
      # dazu. 513 kennt dieselbe Ein-Label-Grenze (RT-8), 514 bisher nicht.
      # Ref: Review 2026-10-17, Finding 17.
      extraDomainNames = [
        "*.${acmeHost}"
      ]
      ++ lib.optional (cfg.domain != null && cfg.domain != acmeHost) "*.${cfg.domain}";
      # #212: Renewal-Verhalten gepinnt statt Upstream-Defaults geerbt.
      # validMinDays 30 = Renewal ab 30 Tagen Restlaufzeit (LE-90-Tage-
      # Zertifikat: bei 2/3 Lebensdauer), taegliche Pruefung mit 1h
      # Jitter, Fehlschlag-Retry nach 1h statt stillem Tagesraster.
      validMinDays = 30;
      renewInterval = "daily";
      renewJitter = "1h";
      renewIntervalFailed = "1h";
      dnsProvider = "cloudflare";
      # lego DNS resolver. (The former `environment = { CLOUDFLARE_* }` block
      # referenced security.acme.certs.<name>.environment, which does not exist
      # in nixpkgs — it broke the whole acmeHost evaluation.)
      dnsResolver = "1.1.1.1:53";
    };
  };

  systemd.services."acme-${acmeHost}" = {
    # #212: Renewal-Fehlschlag wird laut (ntfy) statt still bis zum
    # Ablauf zu warten. Muster wie 513/516.
    unitConfig.OnFailure = [ "alert-ntfy@%p.service" ];
    after = lib.optional (
      cfg.timeBootstrap.enable && (cfg.baseline.enable || cfg.enable)
    ) "mediNix-time-gate.service";
    requires = lib.optional (
      cfg.timeBootstrap.enable && (cfg.baseline.enable || cfg.enable)
    ) "mediNix-time-gate.service";
    serviceConfig = {
      EnvironmentFile = [
        credRuntime
        cfTuningEnv
      ];
    }
    // lib.optionalAttrs (credPath != null) {
      LoadCredentialEncrypted = [ "cf-token:${credPath}" ];
    };
  };
}

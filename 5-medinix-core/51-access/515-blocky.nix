# ---
# id: "blocky"
# kind: module
# num: 515
# title: "Blocky — split-DNS for LAN (replaces mDNS/Avahi)"
# status: "active"
# anchors: ["separation-of-concerns", "least-privilege", "defense-in-depth", "poka-yoke"]
# upstream: "github:0xERR0R/blocky"
# changelog: "https://github.com/0xERR0R/blocky/releases"
# version_source: "nixpkgs"
# provides: ["blocky"]
# requires: ["framework", "ingress-access", "service-factory"]
# package: "blocky"
# ---
# 51-access/515-blocky.nix — split-DNS resolver for LAN (Blocky, port 53, UID 5150)
#
# Contract: managed mode owns port 53 and the full Blocky config; external
# mode only attaches `customDNS` and additive hardening. Records come from
# `lib/ingress-access.nix` (`routesOf`, same route source as 511/513) and
# never include base/wildcard mappings.
#
# References:
#   ADR-51 access:    `docs/adr/ADR-51-access.md#adr-515`
#   ADR-50 baseline:  `docs/adr/ADR-50-foundation.md`
#   Caddy (511):      `5-medinix-core/51-access/511-caddy.nix#_1-access`
#   IdP (512):        `5-medinix-core/51-access/512-pocket-id.nix#_1-access`
#   Auth proxy (517): `5-medinix-core/51-access/517-oauth2-proxy.nix#_1-access`
#   Access resolver:  `5-medinix-core/lib/ingress-access.nix`
#   Service factory:  `5-medinix-core/lib/service-factory.nix`
#   Pin tests:        `tools/tests/test_ingress_hardening.py`
#   MkForce inventory: `tools/checks/mkforce_inventory.py`
#   Semantic anchors: declared in the Nixmeta header (`anchors:`), vocabulary
#                     `tools/gesetz/anchors.json`, definitions `docs/anchors/`
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  active = cfg.enable && (cfg.blocky.enable or true);

  # Chameleon like 511-caddy: mediNix decides whether it OWNS the DNS listener
  # or ATTACHES to an already running Blocky. The host chooses via
  # `medinix.blocky.mode`. Auto-detection via `services.blocky.enable` would be
  # a recursion here because mediNix sets that option itself — unlike Caddy,
  # where 511 never writes `services.caddy.enable`.
  #
  #   "managed"  = mediNix owns Blocky: port, upstreams, blocklists.
  #   "external" = the host already runs Blocky. mediNix touches neither
  #                `enable` nor `ports`, attaches customDNS, and additively sets
  #                systemd hardening SystemCallErrorNumber=EPERM.
  managed = active && cfg.blocky.mode == "managed";
  external = active && cfg.blocky.mode == "external";

  meta = config.medinix.manifest.blocky;
  ia = import ../lib/ingress-access.nix { inherit lib; };
  targetIp = cfg.host.lanIp or meta.ip;

  # Every active, exposed service gets explicit records from the same route
  # source as Caddy/DDNS:
  #   <service>.lan and (when a host domain is set) <service>.<domain> + alias
  # No base mappings "lan"/"<domain>" anymore: Blocky's customDNS would answer
  # them as a wildcard for ALL subdomains (including typos and disabled
  # services). splitHorizon = false yields no generated service records.
  manifest = config.medinix.manifest or { };
  routes = ia.routesOf cfg manifest;
  serviceHosts = lib.unique (lib.concatMap (r: r.hosts) (lib.attrValues routes));

  generatedMapping =
    if cfg.ingress.splitHorizon then
      lib.listToAttrs (map (host: lib.nameValuePair host targetIp) serviceHosts)
    else
      { };

  localRecordNames = lib.attrNames cfg.blocky.localRecords;
  mappingCollisions = lib.intersectLists (lib.attrNames generatedMapping) localRecordNames;

  # localRecords are added but must not silently overwrite generated names
  # (assertion below).
  customMapping = generatedMapping // cfg.blocky.localRecords;

  customDnsSettings = {
    customTTL = "5m";
    filterUnmappedTypes = true;
    mapping = customMapping;
  };

  # #168: Denylist sources, pins, fallback, licences. No moving "latest"
  # tag and no unhashed runtime fetch; updates only as a deliberate PR.
  #
  # HaGeZi (tif.mini, fake, light; wildcard-asterisk format for Blocky):
  # pinned to the immutable commit below, served by the jsDelivr CDN.
  # Licence: GPL-3.0 (hagezi/dns-blocklists). The lists are fetched at
  # runtime, not vendored here; vendoring them would redistribute GPL-3.0
  # data and needs the corresponding licence/attribution handling.
  # Fallback, honestly: loading.strategy = "fast" keeps DNS answering even
  # when the CDN is unreachable or returns 403, and the download cache
  # (loading.downloads.cachePath) serves the last successfully downloaded
  # list from disk. On a cold start with an empty cache and a dead CDN the
  # HaGeZi groups therefore stay empty until a refresh succeeds -- DNS
  # works, blocking is degraded, and nothing in this module alarms on it.
  # failOnError would invert that (CDN failure kills DNS) and is rejected.
  # The remaining fix is a build-time fetchurl hash pin per list (store
  # path, CDN failure turns the build red, the running generation keeps
  # its lists); it needs the real sha256 of each file at this pin and is
  # tracked in #168, not faked here.
  # Update = bump hageziPin (+ hashes once fetchurl lands) in one PR, CI
  # green, never automatic. Luigi 2026-12-27: gambling/popupads/empty ads
  # group removed (rule-4 answer, do not re-add silently).
  hageziPin = "e3ecf06ea1f0fb55d552796dcfc1ac38c73a4bef";
  # #168: phishing.army has no immutable URL (daily republication, expires
  # 4h). A fetchurl hash pin on the moving URL would make every CI red
  # after the next upstream run (hash mismatch, #214 follow-up). Therefore
  # a checked-in snapshot: phishing-army-extended.txt, manifest
  # generated_at 2026-12-28T17:00:53Z, 147135 entries, 3193801 bytes,
  # sha256 42074b92af2618fb224bd3fa32f19605b53428c25542ed4467ee635e5069de59.
  # Licence: Phishing Army imposes no extra restriction on its own
  # aggregation work, but upstream source terms stay with their owners
  # (https://phishing.army/license/); the snapshot header notes URLAbuse
  # data as CC BY-NC 4.0 from 2027-01-01, commercial use via NetSSR.
  # Personal/non-commercial use is the covered case; redistributing this
  # snapshot commercially needs a per-source terms review first.
  # Fallback: snapshot remains the last known list, no runtime fetch, no
  # silent empty list; a missing file fails evaluation, hash/size/entry
  # drift and a snapshot older than 31 days turn
  # tools/tests/test_ingress_hardening.py red (update alarm).
  # Update path (deliberate PR, never automatic): fetch manifest
  # (phishing.army/download/phishing-army-manifest.json), fetch file,
  # verify sha256 against manifest, replace snapshot, update the status
  # lines here and size/hash/date in the test, make verify + CI green.
  phishingSnapshot = ./phishing-army-extended.txt;
  # The snapshot is a plain domain list, which Blocky matches exactly
  # (apex only); upstream publishes a wildcard file for Blocky so that
  # subdomains are covered too. Derive that format deterministically from
  # the checked-in snapshot instead of downloading a second copy: comment
  # and blank lines pass through, every entry gains the "*." prefix.
  phishingList = pkgs.runCommand "phishing-army-wildcard.txt" { } ''
    ${pkgs.gawk}/bin/awk '/^#/ || /^$/ { print; next } { print "*." $0 }' ${phishingSnapshot} > $out
  '';
  defaultDenylists = {
    threats = [
      "https://cdn.jsdelivr.net/gh/hagezi/dns-blocklists@${hageziPin}/wildcard/tif.mini.txt"
      "https://cdn.jsdelivr.net/gh/hagezi/dns-blocklists@${hageziPin}/wildcard/fake.txt"
    ];
    phishing = [
      "${phishingList}"
    ];
    ads_hagezi_light = [
      "https://cdn.jsdelivr.net/gh/hagezi/dns-blocklists@${hageziPin}/wildcard/light.txt"
    ];
  };

  effectiveDenylists = defaultDenylists // cfg.blocky.denylists;
in
{
  # _0 foundation
  options.medinix.blocky = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Blocky split-DNS for LAN (replaces mDNS/Avahi).";
    };
    localRecords = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = {
        "jellyfin.example.com" = "192.0.2.10";
      };
      description = ''
        Additional local DNS A records (FQDN -> IPv4) for split-DNS, e.g.
        services on another LAN host. Merged with the generated explicit
        service mapping; a collision with a generated name fails the build
        (fail-closed).
      '';
    };
    mode = lib.mkOption {
      type = lib.types.enum [
        "managed"
        "external"
      ];
      default = "managed";
      description = ''
        Who owns the DNS listener?

        "managed"  = mediNix configures Blocky completely (enable,
                     ports.dns = 0.0.0.0:53, upstreams, blocklists).
        "external" = a host Blocky is already running (own port, own upstreams,
                     own blocklists). mediNix sets neither `enable` nor `ports`
                     and attaches `customDNS` — an attrset that merges key by
                     key. Additionally mediNix sets systemd hardening
                     `SystemCallErrorNumber = "EPERM"` as mkDefault; the host's
                     Blocky configuration otherwise stays untouched.

        Auto-detection is deliberately absent: mediNix sets
        `services.blocky.enable` itself, testing it would be a recursion.
      '';
    };
    allowlistFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/etc/blocky/allowlist-ads.txt";
      description = ''
        Optional host path to an allowlist that Blocky serves in addition to
        the denylists (group "ads"). Deliberately `str`, not `path`: a `path`
        would have to exist at evaluation time and would break `nix eval` on
        another machine without the file.

        The file remains host property and stays editable at runtime — hence
        `/nix/store` is forbidden as target (assertion). The service receives it
        via ReadOnlyPaths; without an entry ProtectHome from the `network`
        profile stays untouched.
      '';
    };

    listenAddresses = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "127.0.0.1:53" ];
      description = ''
        DNS listener addresses in managed mode (Blocky `ports.dns`).
        Default is loopback only (#205, fail-closed): LAN clients need the
        host LAN address set explicitly, e.g.
        [ "127.0.0.1:53" "<lanIp>:53" ]. Wildcard listeners
        (0.0.0.0/[::]) are rejected by assertion below.
      '';
    };

    upstreams = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "tcp-tls:1.1.1.1:853"
        "tcp-tls:1.0.0.1:853"
      ];
      description = "DoT upstreams of the default group in managed mode.";
    };

    denylists = lib.mkOption {
      type = lib.types.attrsOf (lib.types.listOf lib.types.str);
      default = defaultDenylists;
      description = ''
        Blocky denylists per group (domain, file path, or URL entries).
        Hosts can extend individual groups; base groups come from 515.
      '';
    };

    allowlists = lib.mkOption {
      type = lib.types.attrsOf (lib.types.listOf lib.types.str);
      default = { };
      description = "Blocky allowlists per group (domain, file path, or URL entries).";
    };

    caching = {
      exclude = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ "/^example\\.com$/" ];
        description = "Blocky cache exclusion patterns.";
      };
      minTime = lib.mkOption {
        type = lib.types.str;
        default = "5m";
        description = "Minimum cache duration.";
      };
      maxTime = lib.mkOption {
        type = lib.types.str;
        default = "30m";
        description = "Maximum cache duration.";
      };
      prefetching = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable Blocky cache prefetching.";
      };
    };
  };

  # _1 access
  config = lib.mkMerge [
    {
      medinix.manifest.blocky = {
        packageVersion = (config.services.blocky.package or pkgs.blocky).version;
        enable = active;
        num = (import ../lib/programm-register.nix).numOf "blocky";
        unitName = "blocky";
        transport = "none";
        stateMode = "stateless";
        realization = "module";
        hardeningProfile = "network";
        accessGroup = "none";
        hasDaemon = true;
        role = "split-dns";
        capabilities = [ "CAP_NET_BIND_SERVICE" ];
        ui = {
          title = "Blocky";
          description = "Split-DNS for LAN";
          icon = "blocky";
          group = "Security";
        };
        monitoring = {
          enable = false;
        };
        ops = {
          priority = "high";
          ramBudget = "128M";
          notes = "Split-DNS proxy with explicit <service>.lan/<service>.<domain> records.";
        };
        sources = {
          upstream = "https://0xerr0r.github.io/blocky/";
          repo = "https://github.com/0xerr0r/blocky";
          nixos = "https://search.nixos.org/options?query=services.blocky";
        };
      };
    }

    # Managed mode: mediNix owns the listener and configures enable/settings.
    (lib.mkIf (active && managed) {
      services.blocky = {
        enable = true;
        # Blocky validates the generated configuration at build time (blocky
        # `config test`) — a typo in settings breaks the rebuild instead of
        # killing the resolver only at runtime.
        enableConfigCheck = true;
        settings = {
          ports = {
            dns =
              if builtins.length cfg.blocky.listenAddresses == 1 then
                builtins.head cfg.blocky.listenAddresses
              else
                cfg.blocky.listenAddresses;
            http = "${meta.ip}:${toString meta.derivedPort}";
          };
          upstreams.groups.default = cfg.blocky.upstreams;
          bootstrapDns = {
            upstream = "tcp-tls:9.9.9.9:853";
            ips = [
              "9.9.9.9"
              "149.112.112.112"
            ];
          };
          blocking = {
            denylists = effectiveDenylists;
            # Allowlist as its own "ads" group; the mapping in
            # clientGroupsBlock is mandatory, otherwise Blocky never reads it.
            allowlists =
              cfg.blocky.allowlists
              // lib.optionalAttrs (cfg.blocky.allowlistFile != null) {
                ads = (cfg.blocky.allowlists.ads or [ ]) ++ [ cfg.blocky.allowlistFile ];
              };
            clientGroupsBlock.default = lib.unique (
              builtins.attrNames effectiveDenylists ++ lib.optional (cfg.blocky.allowlistFile != null) "ads"
            );
            blockType = "zeroIp";
            blockTTL = "1m";
            loading = {
              downloads = {
                cachePath = "/var/lib/blocky/lists";
                # Explicit instead of inherited defaults (5s/3/500ms are
                # too tight for multi-MB lists on a slow link, #168).
                timeout = "60s";
                attempts = 5;
                cooldown = "10s";
              };
              refreshPeriod = "24h";
              # "fast": DNS answers before/without list downloads, so a
              # CDN failure degrades blocking, never name resolution.
              strategy = "fast";
              concurrency = 4;
              maxErrorsPerSource = 5;
            };
          };
          caching = {
            inherit (cfg.blocky.caching)
              exclude
              maxTime
              minTime
              prefetching
              ;
          };
          log = {
            level = "info";
            format = "json";
            timestamp = true;
            privacy = false;
          };
        }
        // lib.optionalAttrs (customMapping != { }) {
          customDNS = customDnsSettings;
        };
      };
    })

    (lib.mkIf (active && external) {
      # Chameleon attachment: the host owns the listener. mediNix only adds
      # what can be merged additively — `customDNS` is an attrset, so key by
      # key. Port, upstreams, and blocklists stay untouched because they are
      # scalars or competing lists.
      services.blocky.settings = lib.optionalAttrs (customMapping != { }) {
        customDNS = customDnsSettings;
      };
    })

    (lib.mkIf (active && managed) {
      systemd.services.blocky = (import ../lib/service-factory.nix { inherit lib config pkgs; }) {
        name = "blocky";
        profile = "network";
        ownsAccount = false;
        hardeningOnly = true;
        extraConfig = {
          # Upstream (nixpkgs blocky) sets DynamicUser = true plain. mediNix
          # needs fixed UID 5150 (ADR-0000 §4: UID = port = primary GID, UPG +
          # peer isolation), so mkForce false. See Todo 17.
          DynamicUser = lib.mkForce false;
          # S-07: DNS resolver listens on port 53 (UDP and TCP);
          # metric/HTTP endpoint binds to the derived loopback IP.
          SocketBindAllow = [
            "53"
            "ipv4:tcp:${toString meta.derivedPort}"
          ];
          # Critical infrastructure: DNS must never die under memory pressure.
          Restart = lib.mkDefault "always";
          RestartSec = lib.mkDefault "5s";
          OOMScoreAdjust = lib.mkDefault (-900);
        }
        # ProtectHome = true is part of the `network` profile. A host allowlist
        # under /home (or /etc) must therefore be explicitly readable by the
        # unit — read-only, never writable.
        // lib.optionalAttrs (cfg.blocky.allowlistFile != null) {
          ReadOnlyPaths = [ cfg.blocky.allowlistFile ];
        };
      };
    })

    # _2 security
    (lib.mkIf (active && managed) {
      systemd.services.blocky.serviceConfig.User = "blocky";
      systemd.services.blocky.serviceConfig.Group = "blocky";
    })

    (lib.mkIf (active && external) {
      systemd.services.blocky.serviceConfig.SystemCallErrorNumber = lib.mkDefault "EPERM";
    })

    # Host-owned name resolution (oauth2-proxy, OIDC issuer, health checks)
    # must not depend on Blocky or hairpin NAT: all generated names also land
    # in /etc/hosts.
    (lib.mkIf (active && serviceHosts != [ ]) {
      networking.extraHosts = lib.concatStringsSep " " ([ targetIp ] ++ serviceHosts);
    })

    # Split-DNS requires reachable port 53 for LAN clients with a managed firewall.
    (lib.mkIf (active && cfg.hostIntegration.firewall == "managed" && managed) {
      networking.firewall.allowedTCPPorts = [ 53 ];
      networking.firewall.allowedUDPPorts = [ 53 ];
    })

    # _7 maintenance
    (lib.mkIf (active && managed) {
      # Upstream services.blocky already sets StateDirectory = "blocky"; setting
      # it again would list-merge to ["blocky" "blocky"] (#241). Pin strict mode.
      systemd.services.blocky.serviceConfig.StateDirectoryMode = "0700";
    })

    # _9 guardrails
    (lib.mkIf active {
      # The allowlist is host property and must stay editable at runtime.
      # A path in the Nix store would be invisible after the next rebuild (new
      # hash) and would silently freeze the list at build state.
      assertions = [
        {
          # #168: no silent empty list. Every effective group must carry
          # at least one source, and the default groups must survive a
          # host override (denylists replaces whole groups).
          assertion =
            lib.all (urls: urls != [ ]) (lib.attrValues effectiveDenylists)
            && lib.all (g: lib.hasAttr g effectiveDenylists) (lib.attrNames defaultDenylists);
          message = "[mediNix/515-blocky] Denylist groups must not be empty and default groups (threats/phishing/ads_hagezi_light) must stay present (#168, no silent empty list).";
        }
        {
          # #168/#212: no unhashed runtime fetch anymore. HTTP(S) denylist URLs
          # are allowed only as jsdelivr commit pin; everything else comes in as
          # store path (fetchurl hash pin) or host file.
          assertion = lib.all (
            urls:
            lib.all (
              u:
              !(lib.hasPrefix "http://" u || lib.hasPrefix "https://" u)
              || builtins.match "https://cdn\.jsdelivr\.net/gh/[^@]+@[0-9a-f]{40}/.*" u != null
            ) urls
          ) (lib.attrValues effectiveDenylists);
          message = "[mediNix/515-blocky] HTTP denylists only as jsdelivr commit pin (40 hex) or store/host path (#168, no unhashed runtime fetch).";
        }
        {
          assertion = mappingCollisions == [ ];
          message = "[mediNix/515-blocky] blocky.localRecords collides with generated split-DNS names: ${lib.concatStringsSep ", " mappingCollisions}.";
        }
      ]
      ++ lib.optionals (cfg.blocky.allowlistFile != null) [
        {
          assertion =
            lib.hasPrefix "/" cfg.blocky.allowlistFile
            && !(lib.hasPrefix "/nix/store/" cfg.blocky.allowlistFile);
          message = ''
            [mediNix/515-blocky] medinix.blocky.allowlistFile must be an absolute
            host path and must not live in /nix/store (there the file is
            immutable after the next rebuild). Given:
            "${toString cfg.blocky.allowlistFile}".
          '';
        }
      ]
      ++ lib.optionals managed [
        {
          assertion =
            cfg.blocky.upstreams != [ ]
            && lib.all (u: builtins.match "tcp-tls:[^:]+:853" u != null) cfg.blocky.upstreams;
          message = ''
            [mediNix/515-blocky] DNS policy: Blocky upstreams must be DoT only
            (tcp-tls:<host>:853), no plaintext DNS.
          '';
        }
        {
          # #205: DNS must never listen on every interface by accident;
          # the LAN address is an explicit host decision.
          assertion = lib.all (
            addr: !(lib.hasPrefix "0.0.0.0:" addr || lib.hasPrefix "[::]:" addr || addr == ":53")
          ) cfg.blocky.listenAddresses;
          message = "[mediNix/515-blocky] listenAddresses must not be a wildcard (0.0.0.0/[::]); set the LAN address explicitly (#205).";
        }
        {
          assertion = lib.all (
            ns:
            lib.elem ns [
              "127.0.0.1"
              "::1"
            ]
          ) (config.networking.nameservers or [ ]);
          message = "[mediNix/515-blocky] DNS policy: host nameservers must be local Blocky (127.0.0.1/::1).";
        }
      ];
    })
  ];
}

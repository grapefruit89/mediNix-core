# ---
# id: "cross-domain"
# kind: module
# num: 591
# title: "Fail-closed assertions across domains"
# status: active
# anchors: ["design-by-contract", "poka-yoke"]
# upstream: "intern"
# ---
{ config, lib, ... }:

let
  cfg = config.medinix;
  df = import ../lib/framework.nix { inherit lib; };
  svcReg = {
    services = df.deriveServicesWithRoot (config.medinix.host.stateRoot or "/var/lib") (
      config.medinix.manifest or { }
    );
  };
  ks = config.services.vpnKillSwitch or { instances = { }; };
  confined = name: (builtins.hasAttr name ks.instances) && ks.instances.${name}.enable;

  enabledOf = n: (config.medinix.manifest.${n}.enable or false);

  enabledPortable = lib.filterAttrs (n: svc: svc.port != null && enabledOf n) svcReg.services;

  enabledPorts = lib.mapAttrsToList (_: svc: svc.port) enabledPortable;
  allowedTCP = config.networking.firewall.allowedTCPPorts or [ ];
  allowedUDP = config.networking.firewall.allowedUDPPorts or [ ];
  tcpRanges = config.networking.firewall.allowedTCPPortRanges or [ ];
  udpRanges = config.networking.firewall.allowedUDPPortRanges or [ ];
  inRange = p: r: p >= r.from && p <= r.to;
  leakingPorts = lib.filter (
    p: lib.elem p allowedTCP || lib.elem p allowedUDP || lib.any (inRange p) (tcpRanges ++ udpRanges)
  ) enabledPorts;

  envVals = unit: lib.attrValues (config.systemd.services.${unit}.environment or { });

  isWildcardBind = v: v == "0.0.0.0" || v == "*" || v == "[::]" || v == "::";

  wildcardBinds = lib.attrNames (
    lib.filterAttrs (_n: svc: lib.any isWildcardBind (envVals svc.unitName)) enabledPortable
  );

  # Jeder aktive TCP-Manifest-Dienst muss auf seiner abgeleiteten Loopback-IP
  # und seinem Port binden — exakt eine SocketBindAllow-Regel, keine Wildcards.
  activeTcpManifestServices = lib.filterAttrs (
    n: m:
    (m.enable or false)
    && (m.hasDaemon or true)
    && m.port != null
    && (svcReg.services.${n} or null) != null
    && (svcReg.services.${n}.port or null) != null
    && !(svcReg.services.${n}.uds_socket or false)
  ) (config.medinix.manifest or { });
  tcpBindViolations = lib.flatten (
    lib.mapAttrsToList (
      n: m:
      let
        unit = svcReg.services.${n}.unitName or n;
        unitCfg = config.systemd.services.${unit}.serviceConfig or { };
        allow = unitCfg.SocketBindAllow or [ ];
        expected = "ipv4:tcp:${toString m.port}";
      in
      lib.optional (allow != [ expected ]) "${n}: ${builtins.toJSON allow} (erwartet [ \"${expected}\" ])"
    ) activeTcpManifestServices
  );

  hasFs = path: builtins.hasAttr path (config.fileSystems or { });

  wantsHostCaddy =
    cfg.ingress.enable
    && cfg.hostIntegration.reverseProxy == "external"
    && cfg.ingress.mode != "standalone";

  wantsNft =
    cfg.hostIntegration.nftables == "external" && (cfg.vpn.enable || cfg.usenet-confinement.enable);

  # Decimal-framework invariants over the whole registry (ADR-0000 §4, I1/I2).
  # The folder-name enforcer lives in flake.nix; these check the VALUES.
  portable = lib.filterAttrs (_: svc: svc.port != null) svcReg.services;
  allSvcs = svcReg.services;
  regUids = lib.mapAttrsToList (_: svc: svc.uid) allSvcs;
  regPorts = lib.mapAttrsToList (_: svc: svc.port) portable;
  regIps = lib.mapAttrsToList (_: svc: svc.ip) allSvcs;
  transportViolations = lib.flatten (
    lib.mapAttrsToList (
      n: s:
      lib.optionals (s.transport == "tcp" && s.port == null) [ "${n}: transport=tcp ohne Port" ]
      ++ lib.optionals (s.transport != "tcp" && s.port != null) [
        "${n}: transport=${s.transport} darf keinen TCP-Port tragen"
      ]
      ++ lib.optionals (s.transport == "uds" && (s.uds_path or null) == null) [
        "${n}: transport=uds ohne uds_path"
      ]
      ++ lib.optionals (s.stateMode == "stateless" && s.stateDir != null) [
        "${n}: stateMode=stateless mit stateDir"
      ]
    ) allSvcs
  );
  dfracViolations =
    lib.flatten [
      (lib.mapAttrsToList (
        n: s:
        lib.optional (
          s.num < df.projectDigit * 100
          || s.num >= (df.projectDigit + 1) * 100
          || !(lib.hasPrefix (toString df.projectDigit) (toString s.num))
        ) "${n}: num ${toString s.num} (I1: 3-stellig, I2: Projektziffer ${toString df.projectDigit})"
      ) allSvcs)
      (lib.mapAttrsToList (
        n: s:
        lib.optional (
          s.port <= 1023 || s.port >= 65535
        ) "${n}: Port ${toString s.port} ausserhalb (1023, 65535)"
      ) portable)
      (lib.mapAttrsToList (
        n: s: lib.optional (s.port != s.uid) "${n}: TCP-Port ${toString s.port} != UID ${toString s.uid}"
      ) portable)
      (lib.mapAttrsToList (
        n: s:
        lib.optional (
          s.primaryGid != s.uid
        ) "${n}: Primaer-GID ${toString s.primaryGid} != UID ${toString s.uid}"
      ) allSvcs)
      (lib.mapAttrsToList (
        n: s:
        lib.optional (
          s.sharedGid != df.sharedGid
        ) "${n}: sharedGid ${toString s.sharedGid} != ${toString df.sharedGid} (projektweit geteilt)"
      ) allSvcs)
      (lib.optional (lib.length regUids != lib.length (lib.unique regUids)) "doppelte UID im Registry")
      (lib.optional (
        lib.length regPorts != lib.length (lib.unique regPorts)
      ) "doppelter TCP-Port im Registry")
      (lib.optional (
        lib.length regIps != lib.length (lib.unique regIps)
      ) "doppelte Loopback-IP im Registry")
    ]
    ++ transportViolations;

  # Factory output check (ADR-50): every unit actually created by
  # lib/service-factory.nix must yield User=<unit>, Group=<unit>, StateDirectory (nur
  # bei stateDir != null), and a system user with the factory uid. Keyed by the REAL unit name, so the
  # standalone reverse proxy (caddy-media) is verified as itself instead of the
  # registry key it does not use.
  # Frameband [projectDigit*1000 .. +999] ist fuer mediNix reserviert (ADR-0000).
  # "Kein Fremd-Konto im Band" prueft das ABGELEITETE Ergebnis (users.users) und
  # ist deshalb ein CHECK in flake.nix (checks.mediNix-frameband-fremdkonten),
  # keine Assertion: Assertions laufen waehrend der Config-Auswertung und lesen
  # nur Quellen (AB-040). Als Assertion erstickte diese Pruefung jede
  # Pruefkonfiguration mit synthetischem Manifest-Dienst (L-048).

  factoryUnits = config.medinix.factoryUnits or { };
  svcCfgOf = n: config.systemd.services.${n}.serviceConfig or { };
  factoryViolations = lib.flatten (
    lib.mapAttrsToList (n: u: [
      (lib.optional ((svcCfgOf n).User or null != n) "${n}: unit User != ${n}")
      (lib.optional ((svcCfgOf n).Group or null != n) "${n}: unit Group != ${n} (UPG, ADR-0000 §4)")
      (lib.optional (
        (u.stateDir or null) != null && !((svcCfgOf n) ? StateDirectory)
      ) "${n}: unit StateDirectory missing")
      (lib.optional (
        (config.users.users.${n}.uid or null) != u.uid
      ) "${n}: user uid != factory ${toString u.uid}")
      (lib.optional (
        (config.users.users.${n}.group or null) != n
      ) "${n}: Primaergruppe != ${n} - media ist NUR als extraGroups erlaubt (ADR-0000 §4)")
      (lib.optional (
        ((config.users.groups.${n} or { }).gid or null) != u.uid
      ) "${n}: UPG-Gruppe ${n} fehlt oder gid != ${toString u.uid}")
    ]) factoryUnits
  );

  # ADR-0000 §4: jede mediNix-Daemon-Unit muss User == Group == Service-Name sein
  # (UPG). Gilt AUCH fuer handgebaute Units (551, 552), die nicht ueber die Factory
  # laufen und deshalb in `factoryUnits` fehlen (Vollcheck 2026-11-04, F6).
  # Group = null ist konform (systemd nimmt dann die Primaergruppe des Users).
  manifestDaemons = lib.filterAttrs (_: m: (m.enable or false) && (m.hasDaemon or true)) (
    config.medinix.manifest or { }
  );
  daemonGroupViolations = lib.flatten (
    lib.mapAttrsToList (
      n: _:
      let
        unit = svcReg.services.${n}.unitName or n;
        unitCfg = svcCfgOf unit;
      in
      [
        (lib.optional ((unitCfg.User or null) != n) "${n}: systemd User != ${n} (ADR-0000 §4)")
        (lib.optional
          (
            let
              g = unitCfg.Group or null;
            in
            g != null && g != n
          )
          "${n}: systemd Group = ${toString (unitCfg.Group or "")} != ${n} (UPG, ADR-0000 §4; media nur supplementary)"
        )
      ]
    ) manifestDaemons
  );

  # UDS-Ratsche: Kein Dienst mit uds_socket = true darf TCP-Ports in SocketBindAllow haben
  udsServices = lib.filterAttrs (_: s: s.uds_socket or false) svcReg.services;
  udsViolations = lib.flatten (
    lib.mapAttrsToList (
      n: s:
      let
        unit = s.unitName or n;
        unitCfg = config.systemd.services.${unit}.serviceConfig or { };
        bindAllow = unitCfg.SocketBindAllow or [ ];
        hasTcpAllow = lib.any (
          a: lib.hasPrefix "ipv4:tcp:" a || lib.hasPrefix "tcp:" a || a == "any" || a == "1024-65535"
        ) bindAllow;
      in
      lib.optional ((enabledOf n) && hasTcpAllow) "${n} (unit: ${unit})"
    ) udsServices
  );
  medinixUnitNames = lib.mapAttrsToList (_: s: s.unitName) svcReg.services;
  missingSyscallError = lib.filter (
    svc:
    let
      sc = config.systemd.services.${svc}.serviceConfig or { };
      scf = sc.SystemCallFilter or null;
      scfEmpty = scf == null || scf == "" || scf == [ ];
      scen = sc.SystemCallErrorNumber or null;
      scenEmpty = scen == null || scen == "";
    in
    !scfEmpty && scenEmpty
  ) (lib.filter (s: lib.elem s medinixUnitNames) (lib.attrNames (config.systemd.services or { })));
  crossDomainCheck1 =
    lib.all
      (
        svc:
        let
          sc = config.systemd.services.${svc}.serviceConfig or { };
        in
        !(sc.MemoryDenyWriteExecute or false)
      )
      (
        lib.filter (
          s:
          (config.systemd.services.${s}.enable or false)
          && (lib.elem s [
            "sonarr"
            "radarr"
            "prowlarr"
            "lidarr"
            "readarr"
          ])
        ) (lib.attrNames (config.systemd.services or { }))
      );
  crossDomainCheck2 =
    let
      vpnIf = ks.vpnInterface or "";
      activeNames = lib.attrNames (lib.filterAttrs (_: v: v.enable) ks.instances);
      toList =
        v:
        if builtins.isList v then
          v
        else if builtins.isString v then
          lib.filter (x: x != "") (lib.splitString " " v)
        else
          [ ];
    in
    activeNames == [ ]
    || (
      vpnIf != ""
      && lib.all (
        name:
        let
          u = config.systemd.services.${name} or { };
          binds = toList (u.bindsTo or [ ]) ++ toList (u.unitConfig.BindsTo or "");
          routeRefs = binds ++ toList (u.requires or [ ]);
        in
        lib.elem "wireguard-${vpnIf}.service" binds && lib.elem "medinix-vpn-route.service" routeRefs
      ) activeNames
    );
in
{
  # _9 guardrails
  # Diese Assertions pruefen den VOLLZUG der Engine: sie lesen die abgeleiteten
  # Werte (config.systemd.services, config.users.users, config.users.groups) und
  # pruefen, ob die Fabrik sie korrekt aus der Registry gesetzt hat.
  # Das ist die Ausnahme aus ADR-040 §3 (Vollzugs-Pruefung), nicht die Regel
  # (Quelle -> Ableitung). Bedingung (c) jener Ausnahme ist genau dieser Kommentar.
  # Die Quellen-Pruefungen daneben (registry, derive, manifest) bleiben die Regel.
  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = udsViolations == [ ];
        message = ''
          [mediNix/591] UDS-Ratsche verletzt: Folgende Dienste sind in lib/framework.nix als reiner Unix-Domain-Socket deklariert (uds_socket = true), haben aber TCP-Ports in SocketBindAllow freigegeben:
          ${lib.concatStringsSep ", " udsViolations}
          Ein UDS-Dienst darf NIEMALS auf TCP zurückfallen!
        '';
      }
      {
        assertion = tcpBindViolations == [ ];
        message = ''
          [mediNix/591] SocketBindAllow-Invariante verletzt: Jeder aktive TCP-Manifest-Dienst muss exakt
          "ipv4:tcp:<meta.port>" erlauben (keine Wildcards, keine IPv6-/Port-Pauschalen):
          ${lib.concatStringsSep "\n        " tcpBindViolations}
        '';
      }
      {
        assertion = cfg.usenet-confinement.enable -> confined "sabnzbd";
        message = ''
          [mediNix] usenet-confinement.enable is set, but vpnKillSwitch.instances.sabnzbd is not active.
          Option path: medinix.usenet-confinement.enable.
        '';
      }
      {
        assertion = !confined "prowlarr";
        message = ''
          [mediNix] Prowlarr must NEVER be confined under vpnKillSwitch (it requires direct WAN access for indexers).
        '';
      }
      {
        assertion = leakingPorts == [ ];
        message = ''
          [mediNix] service ports in networking.firewall.allowedTCPPorts/UDPPorts/PortRanges: ${toString leakingPorts}
          Publish only through 511.
        '';
      }
      {
        assertion = wildcardBinds == [ ];
        message = ''
          [mediNix] unit environment binds 0.0.0.0/* for: ${lib.concatStringsSep ", " wildcardBinds}
          Writers stay on their derived loopback meta.ip. 511 is the only published socket.
        '';
      }
      {
        assertion = !wantsHostCaddy || config.services.caddy.enable;
        message = ''
          [mediNix] reverseProxy = "external" and ingress.mode != "standalone",
          but services.caddy.enable is false.
        '';
      }
      {
        assertion = !wantsNft || config.networking.nftables.enable;
        message = ''
          [mediNix] VPN/usenet needs nftables; hostIntegration.nftables = "external"
          and networking.nftables.enable is false.
        '';
      }
      {
        assertion =
          !(
            cfg.hostIntegration.storage == "external"
            && cfg.storage.backends ? hot
            && cfg.storage.backends ? cold
          )
          || (hasFs cfg.storage.backends.hot && hasFs cfg.storage.backends.cold);
        message = ''
          [mediNix] external storage with hot+cold backends, but fileSystems is missing those paths.
        '';
      }
      {
        assertion = dfracViolations == [ ];
        message = ''
          [mediNix] Dezimalrahmen (ADR-0000 §4) verletzt:
          ${lib.concatStringsSep "\n        " dfracViolations}
        '';
      }
      {
        assertion = factoryViolations == [ ];
        message = ''
          [mediNix] Service-Factory (ADR-50) verletzt:
          ${lib.concatStringsSep "\n        " factoryViolations}
        '';
      }
      {
        assertion = daemonGroupViolations == [ ];
        message = ''
          [mediNix/591] UPG-Verletzung in Manifest-Daemons (ADR-0000 §4):
          ${lib.concatStringsSep "\n        " daemonGroupViolations}
        '';
      }
      {
        assertion = lib.all (m: (m ? enable) && m.enable != null) (
          lib.attrValues (config.medinix.manifest or { })
        );
        message = "[mediNix] enabledOf liest aus dem Manifest: jeder Eintrag in medinix.manifest muss `enable` definieren.";
      }
      {
        assertion = crossDomainCheck1;
        message = "[mediNix/591] .NET-Dienst (*arr) hat MemoryDenyWriteExecute = true gesetzt. .NET benötigt W+X für JIT-Kompilierung!";
      }
      {
        assertion = missingSyscallError == [ ];
        message = "[mediNix/591] Folgende Dienste haben SystemCallFilter ohne SystemCallErrorNumber: ${lib.concatStringsSep ", " missingSyscallError}. Ohne SystemCallErrorNumber = EPERM tötet SIGSYS den Dienst still!";
      }
      {
        assertion = (lib.filterAttrs (_: v: v.enable) ks.instances == { }) || cfg.vpn.enable;
        message = "[mediNix/591] Aktive vpnKillSwitch-Instanz erfordert medinix.vpn.enable = true (useExistingInterface ist nur ein Untermodus davon).";
      }
      {
        assertion = crossDomainCheck2;
        message = "[mediNix/591] Jede aktive vpnKillSwitch-Unit muss per BindsTo an wireguard-<if>.service und an medinix-vpn-route.service gebunden sein (Deadswitch-Pflicht).";
      }
    ];
  };
}

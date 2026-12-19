# ---
# id: "framework"
# kind: library
# title: "Dezimalrahmen + Registry + Manifest-Schema (eine Datei)"
# status: active
# anchors: ["ssot-principle", "dry", "design-by-contract", "mece"]
# upstream: "intern"
# ---
# lib/framework.nix — der Dezimalrahmen in EINER Datei.
#
# Zusammengelegt am 2026-12-11 (Dekaden-Verdichtung): `derive.nix` (1,5 KiB),
# `registry.nix` (4 KiB) und `manifest.nix` (3,5 KiB) waren drei Dateien fuer
# denselben Vertrag. Inhalt unveraendert, nur eine Import-Adresse:
#
#   (import ../lib/framework.nix { inherit lib; }).registry.services
#   (import ../lib/framework.nix { inherit lib; }).sharedGid
#
# Die Ableitungsformel bleibt die EINZIGE Quelle: Port = UID = Primaer-GID =
# num * 10 (ADR-0000 §4). `framework` ist der rec-Block, `registry` und
# `manifest` haengen daneben; alle Rahmen-Werte (sharedGid, decadeOf, derive, …)
# liegen zusaetzlich auf der obersten Ebene, damit bestehende Aufrufer
# `(import …).sharedGid` unveraendert weiterverwenden koennen.
{ lib }:
let
  # ── 1. Dezimalrahmen ─────────────────────────────────────────────────────
  framework = rec {
    # Projektziffer (num / 100). Alle mediNix-Dienste liegen in 5xx (ADR-0000).
    projectDigit = 5;
    # H000 — geteilte Ablage, NUR als supplementary Gruppe (nie Primaergruppe).
    sharedGid = projectDigit * 1000;

    # Universelle 10-Slot-Taxonomie (ADR-0000 §3).
    decadeNames = {
      "0" = "foundation";
      "1" = "access";
      "2" = "security";
      "3" = "ingestion";
      "4" = "processing";
      "5" = "core";
      "6" = "exposition";
      "7" = "maintenance";
      "8" = "observability";
      "9" = "guardrails";
    };

    decadeOf = num: (num / 10) - (num / 100) * 10;
    leafOf = num: num - (num / 10) * 10;

    # Reine Identitaetsformel (EINZIGE Quelle fuer num*10-Werte, ADR-0000 §4).
    deriveIdentity = name: num: {
      inherit name num;
      derivedPort = num * 10;
      uid = num * 10;
      primaryGid = num * 10;
      # Loopback-Adresse: 127.0.(P·10+D).B — aus num und Projektziffer abgeleitet.
      ip = "127.0.${toString (projectDigit * 10 + decadeOf num)}.${toString (leafOf num)}";
      baseStateDir = "/var/lib/${name}";
      inherit projectDigit sharedGid;
      decadeIndex = decadeOf num;
      leafIndex = leafOf num;
      decadeName = decadeNames.${toString (decadeOf num)} or "unknown";
    };

    # Dienstansicht aus der Registry: interpretiert transport/stateMode,
    # rechnet aber keine Zahl neu. UDS/none -> port = null; stateless -> stateDir = null.
    deriveService =
      entry:
      let
        name = entry.id;
        ident = deriveIdentity name entry.num;
        isTcp = entry.transport == "tcp";
        isUds = entry.transport == "uds";
        sockPath = "/run/${name}/${name}.sock";
      in
      {
        name = entry.id;
        inherit (entry)
          id
          unitName
          num
          transport
          stateMode
          realization
          ;
        inherit (ident)
          uid
          primaryGid
          ip
          sharedGid
          projectDigit
          derivedPort
          decadeIndex
          leafIndex
          decadeName
          ;
        port = if isTcp then ident.derivedPort else null;
        stateDir = if entry.stateMode == "stateless" then null else ident.baseStateDir;
        runtimeDir = if isUds then "/run/${name}" else null;
        udsPath = if isUds then sockPath else null;
        udsUrl = if isUds then "http://localhost" else null;
        endpoint =
          if isTcp then
            {
              type = "tcp";
              inherit (ident) ip;
              port = ident.derivedPort;
            }
          else if isUds then
            {
              type = "uds";
              path = sockPath;
            }
          else
            null;
      }
      // lib.optionalAttrs isUds {
        uds_socket = true;
        uds_path = sockPath;
        uds_url = "http://localhost";
      };

    # Kompatibilitaets-Alias fuer reine TCP-Identitaeten (Altaufrufer).
    derive =
      name: num:
      let
        ident = deriveIdentity name num;
      in
      ident
      // {
        port = ident.derivedPort;
        stateDir = ident.baseStateDir;
      };
  };

  # ── 2. Registry / SSoT (registry.json) ───────────────────────────────────
  registryFile = builtins.fromJSON (builtins.readFile ../50-foundation/registry.json);
  rawServices =
    if builtins.isAttrs registryFile && registryFile ? services then registryFile.services else { };
  serviceKeys = builtins.attrNames rawServices;
  servicesList = builtins.attrValues rawServices;
  validTransports = [
    "tcp"
    "uds"
    "none"
  ];
  validStateModes = [
    "stateful"
    "stateless"
  ];
  validRealizations = [
    "module"
    "factory"
    "external"
  ];
  forbiddenServiceFields = [
    "port"
    "uid"
    "gid"
    "primaryGid"
    "ip"
    "stateDir"
    "file"
    "folder"
    "path"
    "kind"
  ];
  requiredServiceFields = [
    "num"
    "id"
    "unitName"
    "transport"
    "stateMode"
    "realization"
  ];
  badService =
    key: e:
    if !builtins.isAttrs e then
      [ "services.${key}: kein Objekt" ]
    else
      lib.concatLists (
        map (
          f: lib.optionals (!(builtins.hasAttr f e)) [ "services.${key}: Pflichtfeld '${f}' fehlt" ]
        ) requiredServiceFields
      )
      ++ lib.optionals ((e.id or null) != key) [
        "services.${key}: id '${toString (e.id or "")}' != Schluessel '${key}'"
      ]
      ++ lib.optionals (e ? num && !(builtins.isInt e.num && e.num >= 500 && e.num <= 599)) [
        "services.${key}: num ungueltig"
      ]
      ++ lib.optionals (e ? transport && !(builtins.elem e.transport validTransports)) [
        "services.${key}: transport ungueltig"
      ]
      ++ lib.optionals (e ? stateMode && !(builtins.elem e.stateMode validStateModes)) [
        "services.${key}: stateMode ungueltig"
      ]
      ++ lib.optionals (e ? realization && !(builtins.elem e.realization validRealizations)) [
        "services.${key}: realization ungueltig"
      ]
      ++ lib.concatLists (
        map (
          f:
          lib.optionals (builtins.hasAttr f e) [
            "services.${key}: abgeleitetes/verbotenes Feld '${f}'"
          ]
        ) forbiddenServiceFields
      );
  registryErrors =
    lib.optionals (!(builtins.isAttrs registryFile)) [
      "registry.json: Wurzel ist kein Objekt"
    ]
    ++ lib.optionals (builtins.isAttrs registryFile && !(registryFile ? schemaVersion)) [
      "registry.json: schemaVersion fehlt"
    ]
    ++ lib.optionals (
      builtins.isAttrs registryFile && registryFile ? schemaVersion && registryFile.schemaVersion != 1
    ) [ "registry.json: schemaVersion != 1" ]
    ++ lib.optionals (builtins.isAttrs registryFile && !(registryFile ? services)) [
      "registry.json: services fehlt"
    ]
    ++ lib.concatLists (map (k: badService k rawServices.${k}) serviceKeys)
    ++ (
      let
        nums = map (e: if builtins.isAttrs e then e.num or null else null) servicesList;
      in
      lib.optionals (lib.length nums != lib.length (lib.unique nums)) [
        "registry.json: doppelte num"
      ]
    );
  registryData =
    if builtins.isAttrs registryFile && registryErrors == [ ] then
      registryFile
    else
      throw ("[mediNix/registry] " + lib.concatStringsSep "; " registryErrors);

  registry =
    let
      mkService =
        _key: entry:
        framework.deriveService entry
        // {
          hardeningProfile = entry.hardeningProfile or "base";
          caddyClass = entry.caddyClass or "none";
        };
    in
    rec {
      services = lib.mapAttrs mkService registryData.services;
      ports = lib.filterAttrs (_: v: v != null) (builtins.mapAttrs (_: svc: svc.port) services);
    };

  # ── 3. Manifest-Schema (ex manifest.nix) ─────────────────────────────────
  manifest =
    let
      schemaVersion = 1;

      accessGroups = [
        "stream"
        "internal"
        "public"
        "idp"
        "none"
      ];

      monitoringTypes = [
        "http"
        "tcp"
        "systemd"
        "none"
      ];

      metricsTypes = [
        "exportarr"
        "native"
        "none"
      ];

      uiGroups = [
        "Media"
        "Acquisition"
        "Transfer"
        "Observability"
        "Security"
      ];

      opsPriorities = [
        "low"
        "medium"
        "high"
      ];

      arrRoles = [
        "none"
        "media-manager"
        "indexer"
        "downloader"
      ];

      # mkManifestEntry:
      # Erzeugt einen vollstaendigen, schema-validierten Dienst-Steckbrief fuer config.medinix.manifest.<name>.
      # Validiert essentielle Invarianten (num 500..599, Slot-0-Schutz, accessGroup) zur Eval-Zeit per Assertion.
      mkManifestEntry =
        {
          name,
          num,
          accessGroup,
          enable ? true,
          hasDaemon ? true,
          ui ? { },
          monitoring ? { },
          metrics ? { },
          ops ? { },
          arr ? { },
          sources ? { },
          allowUnauthenticated ? false,
          unauthenticatedPaths ? [ ],
          customConfig ? "",
          role ? null,
          capabilities ? [ ],
          extraGroups ? [ ],
          needsSharedGroup ? null,
          needsMediaGroup ? null,
        }:
        assert (
          lib.assertMsg (num >= 500 && num <= 599)
            "mkManifestEntry [${name}]: num muss zwischen 500 und 599 liegen (ADR-0000), gegeben: ${toString num}"
        );
        assert (
          lib.assertMsg ((num - (num / 10) * 10) != 0 || !hasDaemon)
            "mkManifestEntry [${name}]: Slot 0 (num=${toString num}) ist fuer Ordner/Engines reserviert und darf keinen Daemon tragen (ADR-0000 §2)"
        );
        assert (
          lib.assertMsg (lib.elem accessGroup accessGroups) "mkManifestEntry [${name}]: ungueltige accessGroup '${accessGroup}'! Erlaubt: ${lib.concatStringsSep ", " accessGroups}"
        );
        {
          inherit
            schemaVersion
            enable
            hasDaemon
            num
            accessGroup
            allowUnauthenticated
            unauthenticatedPaths
            customConfig
            role
            capabilities
            extraGroups
            needsSharedGroup
            needsMediaGroup
            ;

          ui = {
            title = name;
            description = "";
            icon = name;
            group = "Media";
            showOnLanding = true;
          }
          // ui;

          monitoring = {
            inherit enable;
            type = "http";
            healthPath = null;
            expectedStatus = 200;
          }
          // monitoring;

          metrics = {
            inherit enable;
            type = "none";
          }
          // metrics;

          ops = {
            priority = "medium";
            ramBudget = "";
            notes = "";
          }
          // ops;

          arr = {
            role = "none";
            category = name;
            apiVersion = "v3";
          }
          // arr;

          sources = {
            upstream = null;
            repo = null;
            nixos = null;
            nixpkgsTest = null;
            api = null;
          }
          // sources;
        };
    in
    {
      inherit
        schemaVersion
        accessGroups
        monitoringTypes
        metricsTypes
        uiGroups
        opsPriorities
        arrRoles
        mkManifestEntry
        ;
    };
in
assert lib.assertMsg (registryErrors == [ ]) (
  "[mediNix/registry] " + lib.concatStringsSep "; " registryErrors
);
# `framework` (Rahmen) und `registry` (services/ports) liegen flach auf der
# obersten Ebene — bestehende Aufrufer `(import …).services` und
# `(import …).sharedGid` funktionieren damit ohne Attribut-Aenderung.
framework
// registry
// {
  inherit registry manifest;
  df = framework;
}

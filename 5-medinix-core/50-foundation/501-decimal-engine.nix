# ---
# id: "decimal-engine"
# kind: module
# num: 501
# title: "Decimal Framework All-in-One Engine, Validation & UPG Injection (ADR-0000)"
# status: active
# anchors: ["ssot-principle", "design-by-contract", "poka-yoke"]
# upstream: "intern"
# ---
{
  config ? { },
  lib,
  ...
}:

let
  # Eine Ableitungs-Quelle: lib/framework.nix (DRY/SSOT). Engine und Registry nutzen
  # dieselbe Formel — nicht doppelt pflegen.
  df = import ../lib/framework.nix { inherit lib; };
  canonicalDecades = df.decadeNames;
  inherit (df) deriveIdentity deriveService;

  mkSpec =
    name:
    let
      # Manifest ist SSOT (Phase 2): die Identitaet kommt aus dem Eintrag des
      # Dienstmoduls selbst, nicht mehr aus einer statischen registry.json.
      meta =
        config.medinix.manifest.${name}
          or (throw "[mediNix/501] Dienst '${name}' fehlt in medinix.manifest (Manifest ist SSOT, kein Fallback).");
    in
    df.deriveService {
      id = name;
      stateRoot = config.medinix.host.stateRoot or "/var/lib";
      inherit (meta)
        num
        transport
        stateMode
        unitName
        realization
        socketPath
        ;
    };

  # 2. Hard Invariants Validation (Design by Contract: I1 - I4)
  validate =
    name: num:
    let
      ident = df.deriveIdentity name num;
    in
    [
      {
        assertion = builtins.isInt num && num >= df.projectDigit * 100 && num < (df.projectDigit + 1) * 100;
        message = "[ADR-0000 I1] What: Service '${name}' has invalid ID '${toString num}'. Expected: ${
          toString (df.projectDigit * 100)
        } <= num <= ${
          toString (df.projectDigit * 100 + 99)
        } (Projektziffer ${toString df.projectDigit}). Fix: Assign a valid service ID in the project decade.";
      }
      {
        assertion = ident.leafIndex != 0;
        message = "[ADR-0000 I2] What: Service '${name}' uses block ID '${toString num}' (ends in 0). Expected: num % 10 != 0. Fix: Slot HD0 is reserved for foundation/options; move to HD1..HD9.";
      }
      {
        assertion = ident.decadeIndex != 0;
        message = "[ADR-0000 I3] What: Service '${name}' (${toString num}) is placed in foundation decade '_0'. Expected: Decade != 0. Fix: Foundation holds structure/options only, never daemons.";
      }
      {
        assertion = ident.decadeIndex != 9;
        message = "[ADR-0000 I4] What: Service '${name}' (${toString num}) is placed in guardrails decade '_9'. Expected: Decade != 9. Fix: Guardrails hold build-time assertions only, never daemons.";
      }
    ];

  # Manifest abstraction (supports decimalFramework or mediNix manifests)
  manifests = config.medinix.manifest or { };
  # ADR-040/L-046: Exporter-Identitaeten sind eine ABSICHT (585 deklariert sie
  # als medinix.exporters); die Konten leitet ausschliesslich die Engine ab.
  exporterIntent = config.medinix.exporters or { };
  activeServices = lib.filterAttrs (_name: meta: meta.enable or false) manifests;
  daemonServices = lib.filterAttrs (
    _name: meta: (meta.enable or false) && (meta.hasDaemon or true)
  ) manifests;
  allActiveIds = lib.mapAttrsToList (_name: meta: meta.num) activeServices;
  exporterAccounts = lib.mapAttrs (_n: e: df.deriveExporter _n e.num) exporterIntent;
  exporterNums = lib.mapAttrsToList (_n: e: e.num) exporterIntent;
  serviceUids = lib.mapAttrsToList (name: meta: (df.deriveIdentity name meta.num).uid) daemonServices;
  exporterUids = lib.mapAttrsToList (_n: spec: spec.uid) exporterAccounts;

  # D5 (Issue #11): Media-Gruppe nur bei ausdruecklichem Bedarf im Manifest.
  # Kein Dekaden-Default mehr: wer Medien anfassen muss, deklariert
  # needsSharedGroup = true; alle anderen bekommen die Gruppe nicht.
  requiresMediaGroup = meta: meta.needsSharedGroup or false;

  allowedCapabilities = [
    "CAP_NET_BIND_SERVICE"
    "CAP_NET_RAW"
    # Nur fuer den GeoIP-Oneshot (528, nftables im Host-Netns), D6.
    "CAP_NET_ADMIN"
  ];

  # D4 (Issue #11): reserviertes 5xx-Dienstband 5110-5980 (P=5, Dekaden 1-9,
  # Blaetter 1-8; 59x ist zwar strukturell, aber host-seitig mit zu reservieren).
  d4BandLo = (df.projectDigit * 100 + 11) * 10;
  d4BandHi = (df.projectDigit * 100 + 98) * 10;

  capabilitiesOk =
    meta:
    let
      capabilities = meta.capabilities or [ ];
    in
    builtins.isList capabilities
    && lib.all (cap: builtins.isString cap && builtins.elem cap allowedCapabilities) capabilities;
  capabilityLeakAssertions =
    name: meta:
    let
      unit = config.systemd.services.${meta.unitName or name} or null;
      sc = if unit == null then { } else unit.serviceConfig or { };
      toWords =
        v: builtins.filter (s: s != "") (lib.splitString " " (lib.concatStringsSep " " (lib.toList v)));
      unitCaps = lib.unique (
        toWords (sc.AmbientCapabilities or [ ]) ++ toWords (sc.CapabilityBoundingSet or [ ])
      );
      allowed =
        (meta.capabilities or [ ])
        ++ lib.optional ((meta.hardeningProfile or "base") == "network") "CAP_NET_BIND_SERVICE";
      leaked = builtins.filter (c: !builtins.elem c allowed) unitCaps;
    in
    lib.optional (meta.enable or false) {
      assertion = leaked == [ ];
      message = "[D6 Capabilities] Unit '${meta.unitName or name}' setzt Capabilities ausserhalb des Manifests: ${lib.concatStringsSep ", " leaked}. Fix: in medinix.manifest.${name}.capabilities deklarieren (Whitelist) und Factory injizieren lassen.";
    };
  d4Assertion =
    let
      own =
        lib.attrNames (config.medinix.factoryUnits or { })
        ++ lib.attrNames (config.medinix.exporters or { })
        ++ lib.attrNames manifests;
      foreign = lib.filterAttrs (
        n: u:
        (u.uid or null) != null
        && u.uid >= d4BandLo
        && u.uid <= d4BandHi
        && !(u.isSystemUser or false)
        && !builtins.elem n own
      ) config.users.users;
    in
    {
      assertion = foreign == { };
      message = "[D4 UID-Band] Explizit gesetzte users.users.*.uid im Dienstband ${toString d4BandLo}-${toString d4BandHi} ausserhalb der Manifest-Konten: ${lib.concatStringsSep ", " (lib.attrNames foreign)}. Fix: UID ausserhalb des Bandes waehlen; das Band gehoert den Dezimalrahmen-Diensten (Issue #11 D4).";
    };
  mkDaemonUser =
    name: meta:
    let
      spec = mkSpec name;
    in
    {
      inherit (spec) uid;
      group = name; # UPG (GID = UID = num * 10)
      extraGroups = lib.optional (requiresMediaGroup meta) "media" ++ (meta.extraGroups or [ ]);
      isSystemUser = true;
    }
    // lib.optionalAttrs (spec.stateDir != null) {
      home = spec.stateDir;
    };
  mkDaemonUnit =
    name: _meta:
    let
      spec = mkSpec name;
    in
    lib.nameValuePair spec.unitName {
      serviceConfig = {
        User = lib.mkOptionDefault name;
        Group = lib.mkOptionDefault name;
        UMask = lib.mkOptionDefault "0002";
      }
      // lib.optionalAttrs (spec.stateDir != null) {
        StateDirectory = lib.mkOptionDefault name;
        StateDirectoryMode = lib.mkOptionDefault "0700";
        WorkingDirectory = lib.mkOptionDefault spec.stateDir;
      };
    };
in
{
  # Expose framework library methods for manual calls if needed
  # _0 foundation
  options.decimalFramework = {
    lib = lib.mkOption {
      default = {
        inherit
          deriveIdentity
          deriveService
          validate
          canonicalDecades
          allowedCapabilities
          ;
      };
      internal = true;
      readOnly = true;
    };
  };

  config = lib.mkMerge [
    (lib.mkIf (config.medinix.enable or true) {
      # 5. Systemd Hardening Defaults (UPG, UMask 0002, clean StateDirectory)
      # Key ist der deklarierte Registry-Unit-Name (spec.unitName), nicht der
      # Manifest-Schluessel (DR-21): beide sind im Normalfall identisch, bei
      # cloudflare-dns/cloudflare-ddns aber nicht.
      systemd.services = lib.mapAttrs' mkDaemonUnit daemonServices;
    })

    # _2 security
    (lib.mkIf (config.medinix.enable or true) {
      # Konten sind rein deklarativ: kein ad-hoc `useradd` (kein Fremd-Konto im 5xxx-Band).
      # Login ist fuer Dienst-Konten bereits gesperrt: `isSystemUser = true` -> die
      # Default-Shell ist `pkgs.shadow` (nologin), und es gibt kein Passwort.

      users.mutableUsers = lib.mkDefault false;

      # 4. UPG & Shared Group Definitions
      users.groups = {
        # SSoT: sharedGid aus lib/framework.nix (projectDigit * 1000), kein Literal.
        media = lib.mkDefault { gid = df.sharedGid; };
      }
      // lib.mapAttrs (_name: _meta: { gid = (mkSpec _name).primaryGid; }) daemonServices
      // lib.mapAttrs (_n: spec: { gid = spec.primaryGid; }) exporterAccounts;

      users.users =
        lib.mapAttrs mkDaemonUser daemonServices
        // lib.mapAttrs (n: spec: {
          inherit (spec) uid;
          group = n;
          isSystemUser = true;
        }) exporterAccounts;
    })

    # _9 guardrails
    (lib.mkIf (config.medinix.enable or true) {
      # 3. Compile-Time Assertions (Uniqueness, Invariants, Role & Capabilities Whitelist)
      assertions =
        lib.concatLists (lib.mapAttrsToList (name: meta: validate name meta.num) daemonServices)
        ++ lib.concatLists (
          lib.mapAttrsToList (name: meta: [
            {
              assertion = !(meta ? role) || meta.role == null || (builtins.isString meta.role && meta.role != "");
              message = "[ADR-0000 I5] What: Service '${name}' declares an empty role string. Fix: Either omit the role field entirely, or declare a non-empty functional role (e.g. 'media-server').";
            }
            {
              assertion = !(builtins.elem "media" (meta.extraGroups or [ ]));
              message = "[D5 Media-Gruppe] Service '${name}' traegt \"media\" in extraGroups. Fix: needsSharedGroup = true deklarieren (einziger Weg, Issue #11 D5) oder Eintrag entfernen.";
            }
            {
              assertion = capabilitiesOk meta;
              message = "[ADR-0000 Capabilities] What: Service '${name}' requests an unauthorized, malformed, or dangerous capability. Fix: Declare only capabilities from the permitted whitelist: ${lib.concatStringsSep ", " allowedCapabilities}.";
            }
          ]) manifests
        )
        # D6: Keine rohe Capability-Setzung an Manifest-Units vorbei am Manifest.
        # Erlaubt sind nur manifest.capabilities plus CAP_NET_BIND_SERVICE aus
        # dem zentralen network-Profil (503-policies, privilegierte Ports).
        ++ lib.concatLists (lib.mapAttrsToList capabilityLeakAssertions manifests)
        # D4 (Issue #11): Kein Offset, UID = num * 10 bleibt. Dafuer darf kein
        # fremdes interaktives Konto explizit eine UID im Dienstband 5110-5980
        # tragen; der Host haelt regulaere User ausserhalb (mediNix-hosts
        # reserviert das Band). Systemkonten der mediNix-Module sind ausgenommen;
        # die breite Frameband-Pruefung bleibt checks.mediNix-frameband-fremdkonten.
        ++ [ d4Assertion ]
        ++ [
          {
            assertion = lib.length allActiveIds == lib.length (lib.unique allActiveIds);
            message = "[ADR-0000 Collision] What: Duplicate service IDs detected among active services. Expected: Strictly injective 3-digit IDs.";
          }
          {
            assertion = lib.length exporterNums == lib.length (lib.unique exporterNums);
            message = "[ADR-040 Exporter] What: Doppelte Exporter-Nummer in medinix.exporters. Expected: jede Exporter-Nummer genau einmal.";
          }
          {
            assertion =
              lib.length (lib.attrNames exporterAccounts)
              == lib.length (lib.unique (lib.attrNames exporterAccounts))
              && lib.intersectLists (lib.attrNames exporterAccounts) (lib.attrNames daemonServices) == [ ]
              && lib.intersectLists exporterUids serviceUids == [ ];
            message = "[ADR-040 Exporter] What: Exporter-Konto kollidiert mit Dienstkonto (Name oder UID). Expected: disjunkte Account-Namensraeume und UIDs.";
          }
        ];
    })
  ];
}

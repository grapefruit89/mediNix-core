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
# Die Ableitungsformel bleibt die EINZIGE Quelle: Port = UID = Primaer-GID =
# num * 10 (ADR-0000 §4). `framework` ist der rec-Block, `manifest` (Schema)
# haengt daneben; alle Rahmen-Werte (sharedGid, decadeOf, derive, …) liegen
# zusaetzlich auf der obersten Ebene. Dienst-Identitaeten werden seit Phase 2
# direkt aus `medinix.manifest` abgeleitet (deriveServices) — Registry-Datei
# und statische Dienstliste sind entfallen.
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
      "6" = "player";
      "7" = "maintenance";
      "8" = "observability";
      "9" = "guardrails";
    };

    decadeOf = num: (num / 10) - (num / 100) * 10;
    leafOf = num: num - (num / 10) * 10;

    # Gemeinsame Projektgruppe "media" (GID = sharedGid) wird NICHT per Dekade
    # vergeben (D5, Issue #11): nur Dienste mit explizitem
    # manifest.needsSharedGroup = true bekommen sie (Least Privilege).

    # Gueltiger Dienstnummernraum: Dekaden 1..8, Blaetter 1..9 (51x..58x).
    # Foundation (50x) und Guardrails (59x) sind Struktur, keine Dienstidentitaeten.
    validServiceNums = lib.concatLists (
      lib.map (d: lib.map (b: projectDigit * 100 + d * 10 + b) (lib.range 1 9)) (lib.range 1 8)
    );
    validServiceId = s: builtins.isString s && builtins.match "[a-z][a-z0-9-]*" s != null;
    validUnitName = s: builtins.isString s && builtins.match "[a-z][a-z0-9@-]*(\\.service)?" s != null;
    normalizeUnitName = s: if builtins.match ".*\\.service" s != null then s else "${s}.service";

    # Reine Identitaetsformel (EINZIGE Quelle fuer num*10-Werte, ADR-0000 §4).
    # stateRoot ist die Host-Wurzel (#84): Default /var/lib erhaelt das
    # historische Layout /var/lib/<name>; ein opt-in gesetzter stateRoot
    # (z. B. /data/state) migriert auf <stateRoot>/<num>-<name>, dienstweise.
    deriveIdentityAt =
      name: num: stateRoot:
      let
        root = lib.removeSuffix "/" stateRoot;
      in
      {
        inherit name num;
        derivedPort = num * 10;
        uid = num * 10;
        primaryGid = num * 10;
        # Loopback-Adresse: 127.0.(P·10+D).B — aus num und Projektziffer abgeleitet.
        ip = "127.0.${toString (projectDigit * 10 + decadeOf num)}.${toString (leafOf num)}";
        baseStateDir = if root == "/var/lib" then "/var/lib/${name}" else "${root}/${toString num}-${name}";
        inherit projectDigit sharedGid;
        decadeIndex = decadeOf num;
        leafIndex = leafOf num;
        decadeName = decadeNames.${toString (decadeOf num)} or "unknown";
      };
    deriveIdentity = name: num: deriveIdentityAt name num "/var/lib";

    # Dienstansicht aus der Registry: interpretiert transport/stateMode,
    # rechnet aber keine Zahl neu. UDS/none -> port = null; stateless -> stateDir = null.
    deriveService =
      entry:
      let
        name = entry.id;
        stateRoot = entry.stateRoot or "/var/lib";
        ident = deriveIdentityAt name entry.num stateRoot;
        isTcp = entry.transport == "tcp";
        isUds = entry.transport == "uds";
        sockPath =
          if (entry.socketPath or null) != null then entry.socketPath else "/run/${name}/${name}.sock";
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
        socketPath = if isUds then sockPath else (entry.socketPath or null);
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

    # Exportarr-Identitaet (eigener Nummernraum 8xxx): uid = gid = 8000 + num.
    exporterPort = num: 8000 + num;
    deriveExporter = name: num: {
      inherit name num;
      uid = exporterPort num;
      primaryGid = exporterPort num;
    };

    # Kompatibilitaets-Alias fuer reine TCP-Identitaeten (Altaufrufer).
    # Delegiert an deriveService, damit transport/stateMode die Realisierung
    # bestimmen (UDS/none -> port = null, stateless -> stateDir = null).
    derive =
      name: num:
      deriveService {
        id = name;
        inherit num;
        unitName = name;
        transport = "tcp";
        stateMode = "stateful";
        realization = "module";
      };

    # Manifest-getriebene Dienstansicht: EINE Ableitung fuer alle Konsumenten.
    # Die fruehere statische registry.json ist ersetzt; jedes Modul deklariert
    # seine Identitaet selbst in medinix.manifest.<name>. Verschwindet das
    # Modul, verschwindet der Dienst aus dieser Sicht.
    deriveServicesWithRoot =
      stateRoot: manifests:
      lib.mapAttrs (
        name: meta:
        deriveService {
          id = name;
          inherit (meta) num;
          unitName = meta.unitName or name;
          transport = meta.transport or "tcp";
          stateMode = meta.stateMode or "stateful";
          realization = meta.realization or "module";
          socketPath = meta.socketPath or null;
          inherit stateRoot;
        }
        // {
          egress = meta.egress or "direct";
          inherit (meta)
            enable
            accessGroup
            wanAllowed
            authMode
            transportClass
            upstreamType
            hardeningProfile
            backupExcludes
            ;
        }
      ) manifests;
    deriveServices = manifests: deriveServicesWithRoot "/var/lib" manifests;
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

      transports = [
        "tcp"
        "uds"
        "none"
      ];

      stateModes = [
        "stateful"
        "stateless"
      ];

      realizations = [
        "module"
        "factory"
        "external"
      ];

      # Egress-Klasse: "vpn" = Killswitch-Confinement durch 525 (UID-Routing),
      # "direct" = normaler Egress. Der Dienst deklariert sie im Manifest;
      # 525 findet confined Dienste nur hierueber, nie per Instanz-Option.
      egressClasses = [
        "direct"
        "vpn"
      ];

      # Einzige Default-Quelle fuer manifest-Optionen (service-contract.nix liest sie).
      defaults = {
        enable = true;
        hasDaemon = true;
        monitoring = {
          enable = true;
          type = "http";
          healthPath = null;
          expectedStatus = 200;
        };
        metrics = {
          enable = false;
          type = "none";
        };
        ops = {
          priority = "medium";
          ramBudget = "";
          notes = "";
        };
        arr = {
          role = "none";
          apiVersion = "v3";
        };
        # #84: Backup-Excludes werden im Manifest deklariert (Muster + Grund).
        # Der Dienst erbt diese Defaults und kann sie dienstweise ersetzen.
        backupExcludes = [
          {
            pattern = "transcodes";
            reason = "regenerierbarer Transcode-Cache";
          }
          {
            pattern = "cache";
            reason = "regenerierbarer Cache";
          }
          {
            pattern = "Cache";
            reason = "regenerierbarer Cache (App-Schreibweise)";
          }
          {
            pattern = "incomplete";
            reason = "unvollstaendige Downloads, kein State";
          }
          {
            pattern = "Downloads";
            reason = "Download-Staging, kein dauerhafter State";
          }
          {
            pattern = "logs";
            reason = "fluechtige Logs (journald bleibt Quelle)";
          }
          {
            pattern = "MediaCover";
            reason = "Cover-Cache, aus Metadaten neu erzeugbar";
          }
          {
            pattern = "Backups";
            reason = "App-interne Backups, nicht doppelt sichern";
          }
        ];
        ui = {
          group = "Media";
          showOnLanding = true;
        };
      };

    in
    {
      inherit
        schemaVersion
        defaults
        accessGroups
        monitoringTypes
        metricsTypes
        uiGroups
        opsPriorities
        arrRoles
        transports
        stateModes
        realizations
        egressClasses
        ;
    };
in
# `framework` (Rahmen) und `manifest` (Schema) liegen flach auf der obersten
# Ebene. Dienst-Identitaeten kommen ausschliesslich aus den Manifest-Eintraegen
# der Module (deriveServices); es gibt keine statische Registry-Datei mehr.
framework
// {
  inherit manifest;
  df = framework;
}

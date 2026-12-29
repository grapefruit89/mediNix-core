# ---
# id: "provisioning"
# kind: module
# num: 538
# title: "Arr API provisioning oneshot"
# status: active
# anchors: ["poka-yoke", "design-by-contract"]
# upstream: "intern"
# provides: ["provisioning"]
# ---
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  flagFile = "/var/lib/mediNix-state/provisioned";
  ntfyEnabled = config.medinix.observability.ntfy.enable or false;
  manifest = config.medinix.manifest or { };
  # packages/ liegt im Repo-Root (seit 2026-12-16): ein Aufstieg.
  arrProv = pkgs.callPackage ../../packages/arr-provision { };
  cred = name: src: "${name}:${src}";
  credPath = name: "%d/${name}";

  # Dynamische Rollen-Ermittlung aus medinix.manifest (SSoT / ADR-0010)
  mediaManagers = lib.filterAttrs (
    _: m: m.enable && (m.arr.role or "none") == "media-manager"
  ) manifest;
  indexers = lib.filterAttrs (_: m: m.enable && (m.arr.role or "none") == "indexer") manifest;
  downloaders = lib.filterAttrs (_: m: m.enable && (m.arr.role or "none") == "downloader") manifest;

  hasIndexer = indexers != { };

  # Issue #245: one manifest-driven producer for the whole Arr wiring.
  # Every Arr service (media-manager, indexer, downloader) is derived from
  # medinix.manifest (enable/num/ip/port/arr.role/arr.category/
  # arr.apiVersion/monitoring.healthPath, see lib/service-contract.nix);
  # adding or removing an Arr is one manifest entry, not env surgery here.
  # The legacy per-service env names below are generated from the manifest
  # as a thin compatibility layer for packages/arr-provision.
  arrServices = lib.filterAttrs (_: m: (m.arr.role or "none") != "none") manifest;
  # Decimal order (num) reproduces the historical wiring order exactly.
  sortedEntries =
    attrs: lib.sort (a: b: a.value.num < b.value.num) (lib.mapAttrsToList lib.nameValuePair attrs);
  arrEntries = sortedEntries arrServices;
  arrNames = map (e: e.name) arrEntries;

  # Legacy env prefix; SABnzbd is the single historical alias (SAB_*).
  envPrefix = name: if name == "sabnzbd" then "SAB" else lib.toUpper name;
  secretFileFor = name: cfg.secrets."${name}ApiKeyFile" or null;
  rootFolderFor = name: (cfg.${name} or { }).rootFolder or null;
  # Downloaders only expose a key file when a secret is configured.
  apiKeyFileFor =
    name: m:
    if (m.arr.role or "none") == "downloader" && secretFileFor name == null then
      ""
    else
      credPath "${name}-apikey";

  # Seerr only manages TV/movie managers: derive from the manifest
  # category instead of a name list (books/music stay out, as before).
  seerrCapable = lib.filterAttrs (
    _: m:
    (m.arr.role or "none") == "media-manager"
    && lib.elem (m.arr.category or null) [
      "tv"
      "movies"
    ]
  ) arrServices;
  seerrManagers = lib.filterAttrs (_: m: m.enable) seerrCapable;
  seerrManagerNames = map (e: e.name) (sortedEntries seerrManagers);

  # Generic target list for arr-provision (ARR_TARGETS_JSON): the Python
  # side loops over this instead of knowing individual service names.
  arrTargets = map (e: {
    inherit (e) name;
    inherit (e.value) enable;
    role = e.value.arr.role;
    category = e.value.arr.category or null;
    host = e.value.ip;
    inherit (e.value) port;
    apiVersion = e.value.arr.apiVersion or "v3";
    apiKeyFile = apiKeyFileFor e.name e.value;
    rootFolder = rootFolderFor e.name;
    healthPath = e.value.monitoring.healthPath or null;
  }) arrEntries;

  # ARR_HOST historically points at the first media-manager (Sonarr).
  mediaManagerEntries = sortedEntries (
    lib.filterAttrs (_: m: (m.arr.role or "none") == "media-manager") arrServices
  );
  arrHost =
    if mediaManagerEntries == [ ] then "127.0.0.1" else (lib.head mediaManagerEntries).value.ip;

  # Generated <PREFIX>_HOST/<PREFIX>_PORT pairs for a manifest subset.
  hostEnv =
    attrs:
    lib.listToAttrs (
      lib.concatMap (e: [
        (lib.nameValuePair "${envPrefix e.name}_HOST" e.value.ip)
        (lib.nameValuePair "${envPrefix e.name}_PORT" (toString e.value.port))
      ]) (sortedEntries attrs)
    );

  # Generated <PREFIX>_KEY_FILE entries (plus the full-name alias when the
  # legacy prefix differs, e.g. SABNZBD_KEY_FILE next to SAB_KEY_FILE).
  keyEnv = lib.listToAttrs (
    lib.concatMap (
      e:
      [
        (lib.nameValuePair "${envPrefix e.name}_KEY_FILE" (apiKeyFileFor e.name e.value))
      ]
      ++ lib.optional (envPrefix e.name != lib.toUpper e.name) (
        lib.nameValuePair "${lib.toUpper e.name}_KEY_FILE" (apiKeyFileFor e.name e.value)
      )
    ) arrEntries
  );

  # Generated SYNC_<NAME> flags: "1" exactly for the enabled names.
  syncEnv =
    enabledNames:
    lib.listToAttrs (
      map (
        e:
        lib.nameValuePair "SYNC_${lib.toUpper e.name}" (if lib.elem e.name enabledNames then "1" else "0")
      ) arrEntries
    );
  enabledArrNames = map (e: e.name) (lib.filter (e: e.value.enable) arrEntries);

  # Generated <PREFIX>_ROOT[_FOLDER] for enabled media-managers that
  # declare a rootFolder option (indexers/downloaders have none).
  rootEnv = lib.listToAttrs (
    lib.concatMap (
      e:
      lib.optionals (rootFolderFor e.name != null) [
        (lib.nameValuePair "${envPrefix e.name}_ROOT" (rootFolderFor e.name))
        (lib.nameValuePair "${envPrefix e.name}_ROOT_FOLDER" (rootFolderFor e.name))
      ]
    ) (sortedEntries mediaManagers)
  );

  # Download-client targets for arr-sync-download-clients dynamically derived from manifest.
  # Category and apiVersion match each media-manager's manifest contract.
  downloadClientTargets = lib.mapAttrsToList (name: m: {
    inherit name;
    host = m.ip;
    inherit (m) port;
    apiVersion = m.arr.apiVersion or "v3";
    apiKeyFile = credPath "${name}-apikey";
    category = m.arr.category;
  }) mediaManagers;

  # Applications dynamically registered with Prowlarr so Prowlarr pushes indexers down automatically.
  prowlarrApps = lib.mapAttrsToList (name: m: {
    inherit name;
    host = m.ip;
    inherit (m) port;
    apiKeyFile = credPath "${name}-apikey";
  }) mediaManagers;

  # Declarative Prowlarr indexers (only when an indexer is active).
  prowlarrIndexers = lib.optionals hasIndexer [
    {
      name = "treasure-maps.com";
      baseUrl = "https://treasure-maps.com";
      apiKeyFile = credPath "treasuremaps-apikey";
    }
  ];

  # Fresh-install bootstrap for SABnzbd's [categories] block — only applied
  # by locale_sync.py when sabnzbd.ini has no [categories] section yet, so
  # this never touches an already-configured live category scheme.
  sabnzbdCategoriesIni = ''
    [categories]
    [[movies]]
    name = movies
    order = 1
    pp = ""
    script = ""
    dir = movies
    newzbin = movies
    [[tv]]
    name = tv
    order = 2
    pp = ""
    script = ""
    dir = tv
    newzbin = tv
    [[music]]
    name = music
    order = 3
    pp = ""
    script = ""
    dir = music
    newzbin = music
    [[audiobooks]]
    name = audiobooks
    order = 4
    pp = ""
    script = ""
    dir = audiobooks
    newzbin = audiobooks
    [[readmeabook]]
    name = readmeabook
    order = 5
    pp = ""
    script = ""
    dir = audiobooks/audiobooks
    newzbin =
    [[schatztruhe]]
    name = schatztruhe
    order = 6
    pp = ""
    script = ""
    dir = schatztruhe
    newzbin = sceneCart
    [[prowlarr]]
    name = prowlarr
    order = 7
    pp = ""
    script = ""
    dir = prowlarr
    newzbin = prowlarr
    [[special]]
    name = special
    order = 8
    pp = ""
    script = ""
    dir = special
    newzbin = special
  '';

  hasJellyfin = manifest.jellyfin.enable or false;
  hasSeerr = manifest.seerr.enable or false;
  finalProvisionPhase =
    if hasSeerr then
      "seerr"
    else if hasJellyfin then
      "jellyfin"
    else
      "core";

  jellyfinAdminCredentialEntries =
    lib.optional (hasJellyfin && (cfg.jellyfin.adminPasswordFile or null) != null) (
      cred "jellyfin-admin-pw" cfg.jellyfin.adminPasswordFile
    )
    ++ lib.optional (
      hasJellyfin
      && (cfg.jellyfin.adminPasswordFile or null) == null
      && (cfg.jellyfin.adminPasswordCredential or null) != null
    ) (cred "jellyfin-admin-pw" cfg.jellyfin.adminPasswordCredential);

  coreCredentials = lib.flatten [
    (lib.mapAttrsToList (
      name: _: cred "${name}-apikey" (cfg.secrets."${name}ApiKeyFile" or cfg.secrets.arrApiKeyFile)
    ) mediaManagers)
    (lib.mapAttrsToList (
      name: _: cred "${name}-apikey" cfg.secrets."${name}ApiKeyFile"
    ) indexers)
    (lib.optional hasIndexer (cred "treasuremaps-apikey" cfg.secrets.treasureMapsApiKeyFile))
    (lib.concatMap (
      name:
      lib.optional (secretFileFor name != null) (cred "${name}-apikey" (secretFileFor name))
    ) (lib.attrNames downloaders))
  ];

  seerrCredentials = lib.flatten [
    jellyfinAdminCredentialEntries
    (lib.optional hasSeerr (cred "seerr-apikey" cfg.secrets.seerrApiKeyFile))
    (lib.mapAttrsToList (
      name: _: cred "${name}-apikey" (cfg.secrets."${name}ApiKeyFile" or cfg.secrets.arrApiKeyFile)
    ) seerrManagers)
  ];

  commonArrEnv =
    hostEnv arrServices
    // keyEnv
    // {
      ARR_HOST = arrHost;
      ARR_TARGETS_JSON = builtins.toJSON arrTargets;
      TARGETS_JSON = builtins.toJSON downloadClientTargets;
      TARGET_LANG = cfg.locale.language;
      TARGET_LOCALE = cfg.locale.default;
      CATEGORIES_INI = sabnzbdCategoriesIni;
      APPS_JSON = builtins.toJSON prowlarrApps;
      INDEXERS_JSON = builtins.toJSON prowlarrIndexers;
    };

  coreEnv =
    commonArrEnv
    // syncEnv enabledArrNames
    // {
      FLAG_FILE = "";
      SYNC_JELLYFIN = "0";
      SYNC_SEERR = "0";
      NTFY_ENABLED = if ntfyEnabled then "1" else "0";
      NTFY_HOST = (manifest.ntfy or { }).ip or "127.0.0.1";
      NTFY_PORT = toString ((manifest.ntfy or { }).derivedPort or 5810);
      NTFY_TOPIC = cfg.observability.ntfy.topic or "mediNix";
    }
    // rootEnv;

  # Deklarative Jellyfin-Bibliotheksliste (Issue #27, ADR-0010): 551 besitzt die
  # Optionshoheit (`medinix.jellyfin.libraries`), 538 uebergibt sie als JSON an
  # jellyfin_setup.py. Keine Secrets; Pfade sind absolut und eindeutig.
  jellyfinLibrariesJson = pkgs.writeText "jellyfin-libraries.json" (
    builtins.toJSON (
      lib.mapAttrsToList (name: library: {
        inherit name;
        inherit (library)
          collectionType
          paths
          metadataLanguage
          metadataCountryCode
          refreshDays
          enableChapterImageExtraction
          ;
      }) cfg.jellyfin.libraries
    )
  );

  jellyfinEnv =
    syncEnv [ ]
    // {
      FLAG_FILE = "";
      SYNC_JELLYFIN = "1";
      SYNC_SEERR = "0";
      JELLYFIN_HOST = (manifest.jellyfin or { }).ip or "127.0.0.1";
      JELLYFIN_PORT = toString ((manifest.jellyfin or { }).port or 0);
      JELLYFIN_LIBRARIES_FILE = "${jellyfinLibrariesJson}";
      JELLYFIN_ADMIN_USER = "admin";
      JELLYFIN_ADMIN_PASSWORD_FILE = credPath "jellyfin-admin-pw";
    };

  seerrEnv =
    commonArrEnv
    // syncEnv seerrManagerNames
    // {
      FLAG_FILE = "";
      SYNC_JELLYFIN = if hasJellyfin then "1" else "0";
      SYNC_SEERR = "1";
      JELLYFIN_HOST = (manifest.jellyfin or { }).ip or "127.0.0.1";
      JELLYFIN_PORT = toString ((manifest.jellyfin or { }).port or 0);
      SEERR_HOST = (manifest.seerr or { }).ip or "127.0.0.1";
      SEERR_PORT = toString ((manifest.seerr or { }).port or 0);
      # Manager entries generated from the Seerr-capable manifest subset
      # (category tv/movies); disabled managers stay listed, as before.
      SEERR_CONFIG_JSON = builtins.toJSON (
        {
          jellyfinHost = (manifest.jellyfin or { }).ip or "127.0.0.1";
          jellyfinPort = (manifest.jellyfin or { }).port or 0;
          jellyfinUseSsl = false;
          adminUsername = "admin";
          adminPasswordFile = credPath "jellyfin-admin-pw";
          apiKeyFile = credPath "seerr-apikey";
          locale = "de";
        }
        // lib.mapAttrs (name: m: {
          enabled = m.enable;
          host = m.ip;
          inherit (m) port;
          apiKeyFile = credPath "${name}-apikey";
        }) seerrCapable
      );
    };

  arrServiceNames = lib.mapAttrsToList (name: _: "${name}.service") (
    lib.filterAttrs (_: m: m.enable && (m.arr.role or "none") != "none") manifest
  );

  # Zwei Ready-Stufen pro App (Nixflix-Muster): *-api-ready.target nach
  # erfolgreicher event-driven API-Probe, *-ready.target nach Provisionierung.
  # Alle App-Namen sind aus dem Manifest abgeleitet, keine Handlisten.
  # Arr apps from the manifest (decimal order), then the two non-Arr
  # provisioning phases when their modules declare a manifest entry.
  phaseApps = lib.filterAttrs (
    name: _:
    lib.elem name [
      "jellyfin"
      "seerr"
    ]
  ) manifest;
  readyProbeApps = arrNames ++ map (e: e.name) (sortedEntries phaseApps);
  enabledReadyApps = lib.filter (name: manifest.${name}.enable or false) readyProbeApps;
  coreReadyApps = lib.filter (name: manifest.${name}.enable or false) arrNames;
  coreApiReadyTargets = map (name: "medinix-${name}-api-ready.target") coreReadyApps;
  coreReadyTargets = map (name: "medinix-${name}-ready.target") coreReadyApps;

  readinessHostEnv =
    hostEnv (arrServices // phaseApps)
    // {
      ARR_HOST = arrHost;
      ARR_TARGETS_JSON = builtins.toJSON arrTargets;
    };

  readinessEnv =
    name:
    readinessHostEnv
    // syncEnv [ name ]
    // {
      SYNC_JELLYFIN = if name == "jellyfin" then "1" else "0";
      SYNC_SEERR = if name == "seerr" then "1" else "0";
    };

  provisionedApps = lib.filter (
    name:
    lib.elem name enabledReadyApps
    && (name != "jellyfin" || hasJellyfin)
    && (name != "seerr" || hasSeerr)
  ) readyProbeApps;

  provisionServiceFor =
    name:
    if name == "jellyfin" then
      "mediNix-provision-jellyfin.service"
    else if name == "seerr" then
      "mediNix-provision-seerr.service"
    else
      "mediNix-provision.service";

  coreProvisionDeps = [
    "network.target"
  ]
  ++ coreApiReadyTargets
  ++ lib.optionals ntfyEnabled [ "ntfy-http.socket" ];
  jellyfinProvisionDeps = [
    "network.target"
  ]
  ++ coreReadyTargets
  ++ lib.optional hasJellyfin "medinix-jellyfin-api-ready.target";
  seerrProvisionDeps = [
    "network.target"
  ]
    ++ map (name: "medinix-${name}-ready.target") seerrManagerNames
  ++ lib.optional hasJellyfin "medinix-jellyfin-ready.target"
  ++ lib.optional hasSeerr "medinix-seerr-api-ready.target";
  provisionServiceDeps = {
    core = coreProvisionDeps;
    jellyfin = lib.optional hasJellyfin jellyfinProvisionDeps;
    seerr = lib.optional hasSeerr seerrProvisionDeps;
  };

  mkApiReadyService = name: {
    description = "Event-driven API readiness probe for ${name}";
    wantedBy = [ "multi-user.target" ];
    before = [ "medinix-${name}-api-ready.target" ];
    after = [ "${name}.service" ];
    unitConfig = {
      StartLimitIntervalSec = "300s";
      StartLimitBurst = 2;
    };
    serviceConfig = lib.mkMerge [
      (import ../50-foundation/503-policies.nix { inherit lib; }).client
      {
        Type = "oneshot";
        RemainAfterExit = true;
        TimeoutStartSec = "90s";
        Restart = "no";
        User = "media";
        Group = "media";
        PrivateUsers = false;
        SupplementaryGroups = [ "systemd-journal" ];
        ExecStart = "${arrProv}/bin/arr-provision ready --timeout 60 --debug";
      }
    ];
    environment = readinessEnv name;
  };

  mkProvisionService =
    {
      description,
      exec,
      env,
      creds,
      after,
      requires ? [ ],
      wants ? [ ],
      final ? false,
    }:
    {
      inherit
        description
        after
        wants
        requires
        ;
      wantedBy = [ "multi-user.target" ];
      unitConfig = {
        StartLimitIntervalSec = "300s";
        StartLimitBurst = 2;
      }
      //
        lib.optionalAttrs (!cfg.maintenance.provisioning.enforce && !cfg.maintenance.provisioning.force)
          {
            ConditionPathExists = "!${flagFile}";
          };
      serviceConfig = lib.mkMerge [
        (import ../50-foundation/503-policies.nix { inherit lib; }).client
        {
          Type = "oneshot";
          TimeoutStartSec = "90s";
          Restart = "on-failure";
          RestartSec = "30s";
          User = "media";
          Group = "media";
          UMask = "002";
          StateDirectory = "mediNix-state";
          StateDirectoryMode = "0750";
          ReadWritePaths = [ "/var/lib/mediNix-state" ];
          # Journald-Stream lesbar machen fuer Kernel-/Journal-Event-Readiness (Zero-Polling)
          PrivateUsers = false;
          SupplementaryGroups = [ "systemd-journal" ];
          LoadCredentialEncrypted = creds;
          ExecStart = exec;
        }
        (lib.mkIf final {
          ExecStartPost = [ "${pkgs.coreutils}/bin/install -m 0640 /dev/null ${flagFile}" ];
        })
      ];
      environment = env;
    };

in
lib.mkIf (cfg.enable && cfg.maintenance.provisioning.enable) {
  assertions = [
    {
      assertion =
        (cfg.sonarr.enable or false) && (cfg.radarr.enable or false) && (cfg.prowlarr.enable or false);
      message = "[mediNix/53] Provisioning erfordert das Kern-Trio: Sonarr, Radarr und Prowlarr müssen aktiv sein.";
    }
    {
      assertion = lib.all (deps: !(lib.any (dep: builtins.elem dep arrServiceNames) deps)) (
        lib.attrValues provisionServiceDeps
      );
      message = "[mediNix/53] Provisioning darf nicht direkt auf App-Services warten; nur auf *-api-ready/*-ready-Targets.";
    }
  ];

  systemd.services = {
    mediNix-provision = mkProvisionService {
      description = "Provision core media services via API";
      exec = "${arrProv}/bin/arr-provision all --debug";
      env = coreEnv;
      creds = coreCredentials;
      after = coreProvisionDeps;
      requires = coreApiReadyTargets;
      wants = lib.optionals ntfyEnabled [ "ntfy-http.socket" ];
      final = finalProvisionPhase == "core";
    };
  }
  // lib.optionalAttrs hasJellyfin {
    mediNix-provision-jellyfin = mkProvisionService {
      description = "Provision Jellyfin libraries, users and options via API";
      exec = "${arrProv}/bin/arr-provision jellyfin --debug";
      env = jellyfinEnv;
      creds = jellyfinAdminCredentialEntries;
      after = jellyfinProvisionDeps;
      requires = coreReadyTargets ++ lib.optional hasJellyfin "medinix-jellyfin-api-ready.target";
      final = finalProvisionPhase == "jellyfin";
    };
  }
  // lib.optionalAttrs hasSeerr {
    mediNix-provision-seerr = mkProvisionService {
      description = "Provision Seerr connections and settings via API";
      exec = "${arrProv}/bin/arr-provision seerr --debug";
      env = seerrEnv;
      creds = seerrCredentials;
      after = seerrProvisionDeps;
      requires =
        map (name: "medinix-${name}-ready.target") seerrManagerNames
        ++ lib.optional hasJellyfin "medinix-jellyfin-ready.target"
        ++ lib.optional hasSeerr "medinix-seerr-api-ready.target";
      final = finalProvisionPhase == "seerr";
    };
  }
  // lib.listToAttrs (
    map (name: lib.nameValuePair "medinix-${name}-api-ready" (mkApiReadyService name)) enabledReadyApps
  );

  systemd.targets = lib.listToAttrs (
    map (
      name:
      lib.nameValuePair "medinix-${name}-api-ready" {
        description = "API readiness target for ${name}";
        wantedBy = [ "multi-user.target" ];
        requires = [ "medinix-${name}-api-ready.service" ];
        after = [ "medinix-${name}-api-ready.service" ];
      }
    ) enabledReadyApps
    ++ map (
      name:
      lib.nameValuePair "medinix-${name}-ready" {
        description = "Provisioning ready target for ${name}";
        wantedBy = [ "multi-user.target" ];
        requires = [ (provisionServiceFor name) ];
        after = [ (provisionServiceFor name) ];
      }
    ) provisionedApps
  );
}

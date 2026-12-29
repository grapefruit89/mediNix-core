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
  hasDownloader = downloaders != { };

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
    (lib.optional hasIndexer (cred "prowlarr-apikey" cfg.secrets.prowlarrApiKeyFile))
    (lib.optional hasIndexer (cred "treasuremaps-apikey" cfg.secrets.treasureMapsApiKeyFile))
    (lib.optional (hasDownloader && (cfg.secrets.sabnzbdApiKeyFile or null) != null) (
      cred "sabnzbd-apikey" cfg.secrets.sabnzbdApiKeyFile
    ))
  ];

  seerrManagers = lib.filterAttrs (name: _: name == "sonarr" || name == "radarr") mediaManagers;
  seerrCredentials = lib.flatten [
    jellyfinAdminCredentialEntries
    (lib.optional hasSeerr (cred "seerr-apikey" cfg.secrets.seerrApiKeyFile))
    (lib.mapAttrsToList (
      name: _: cred "${name}-apikey" (cfg.secrets."${name}ApiKeyFile" or cfg.secrets.arrApiKeyFile)
    ) seerrManagers)
  ];

  commonArrEnv = {
    ARR_HOST = (manifest.sonarr or { }).ip or "127.0.0.1";
    SONARR_HOST = (manifest.sonarr or { }).ip or "127.0.0.1";
    RADARR_HOST = (manifest.radarr or { }).ip or "127.0.0.1";
    READARR_HOST = (manifest.readarr or { }).ip or "127.0.0.1";
    LIDARR_HOST = (manifest.lidarr or { }).ip or "127.0.0.1";
    PROWLARR_HOST = (manifest.prowlarr or { }).ip or "127.0.0.1";
    SAB_HOST = (manifest.sabnzbd or { }).ip or "127.0.0.1";
    SONARR_PORT = toString ((manifest.sonarr or { }).port or 0);
    RADARR_PORT = toString ((manifest.radarr or { }).port or 0);
    READARR_PORT = toString ((manifest.readarr or { }).port or 0);
    LIDARR_PORT = toString ((manifest.lidarr or { }).port or 0);
    PROWLARR_PORT = toString ((manifest.prowlarr or { }).port or 0);
    SAB_PORT = toString ((manifest.sabnzbd or { }).port or 0);
    SONARR_KEY_FILE = credPath "sonarr-apikey";
    RADARR_KEY_FILE = credPath "radarr-apikey";
    READARR_KEY_FILE = credPath "readarr-apikey";
    LIDARR_KEY_FILE = credPath "lidarr-apikey";
    PROWLARR_KEY_FILE = credPath "prowlarr-apikey";
    SABNZBD_KEY_FILE =
      if (cfg.secrets.sabnzbdApiKeyFile or null) != null then credPath "sabnzbd-apikey" else "";
    SAB_KEY_FILE =
      if (cfg.secrets.sabnzbdApiKeyFile or null) != null then credPath "sabnzbd-apikey" else "";
    TARGETS_JSON = builtins.toJSON downloadClientTargets;
    TARGET_LANG = cfg.locale.language;
    TARGET_LOCALE = cfg.locale.default;
    CATEGORIES_INI = sabnzbdCategoriesIni;
    APPS_JSON = builtins.toJSON prowlarrApps;
    INDEXERS_JSON = builtins.toJSON prowlarrIndexers;
  };

  coreEnv =
    commonArrEnv
    // {
      FLAG_FILE = "";
      SYNC_SONARR = if (manifest.sonarr.enable or false) then "1" else "0";
      SYNC_RADARR = if (manifest.radarr.enable or false) then "1" else "0";
      SYNC_READARR = if (manifest.readarr.enable or false) then "1" else "0";
      SYNC_LIDARR = if (manifest.lidarr.enable or false) then "1" else "0";
      SYNC_PROWLARR = if hasIndexer then "1" else "0";
      SYNC_SABNZBD = if hasDownloader then "1" else "0";
      SYNC_JELLYFIN = "0";
      SYNC_SEERR = "0";
      NTFY_ENABLED = if ntfyEnabled then "1" else "0";
      NTFY_HOST = (manifest.ntfy or { }).ip or "127.0.0.1";
      NTFY_PORT = toString ((manifest.ntfy or { }).derivedPort or 5810);
      NTFY_TOPIC = cfg.observability.ntfy.topic or "mediNix";
    }
    // lib.optionalAttrs (manifest.sonarr.enable or false) {
      SONARR_ROOT = cfg.sonarr.rootFolder;
      SONARR_ROOT_FOLDER = cfg.sonarr.rootFolder;
    }
    // lib.optionalAttrs (manifest.radarr.enable or false) {
      RADARR_ROOT = cfg.radarr.rootFolder;
      RADARR_ROOT_FOLDER = cfg.radarr.rootFolder;
    }
    // lib.optionalAttrs (manifest.readarr.enable or false) {
      READARR_ROOT = cfg.readarr.rootFolder;
      READARR_ROOT_FOLDER = cfg.readarr.rootFolder;
    }
    // lib.optionalAttrs (manifest.lidarr.enable or false) {
      LIDARR_ROOT = cfg.lidarr.rootFolder;
      LIDARR_ROOT_FOLDER = cfg.lidarr.rootFolder;
    };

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

  jellyfinEnv = {
    FLAG_FILE = "";
    SYNC_SONARR = "0";
    SYNC_RADARR = "0";
    SYNC_PROWLARR = "0";
    SYNC_SABNZBD = "0";
    SYNC_JELLYFIN = "1";
    SYNC_SEERR = "0";
    JELLYFIN_HOST = (manifest.jellyfin or { }).ip or "127.0.0.1";
    JELLYFIN_PORT = toString ((manifest.jellyfin or { }).port or 0);
    JELLYFIN_LIBRARIES_FILE = "${jellyfinLibrariesJson}";
    JELLYFIN_ADMIN_USER = "admin";
    JELLYFIN_ADMIN_PASSWORD_FILE = credPath "jellyfin-admin-pw";
  };

  seerrEnv = commonArrEnv // {
    FLAG_FILE = "";
    SYNC_SONARR = if (manifest.sonarr.enable or false) then "1" else "0";
    SYNC_RADARR = if (manifest.radarr.enable or false) then "1" else "0";
    SYNC_PROWLARR = "0";
    SYNC_SABNZBD = "0";
    SYNC_JELLYFIN = if hasJellyfin then "1" else "0";
    SYNC_SEERR = "1";
    JELLYFIN_HOST = (manifest.jellyfin or { }).ip or "127.0.0.1";
    JELLYFIN_PORT = toString ((manifest.jellyfin or { }).port or 0);
    SEERR_HOST = (manifest.seerr or { }).ip or "127.0.0.1";
    SEERR_PORT = toString ((manifest.seerr or { }).port or 0);
    SEERR_CONFIG_JSON = builtins.toJSON {
      jellyfinHost = (manifest.jellyfin or { }).ip or "127.0.0.1";
      jellyfinPort = (manifest.jellyfin or { }).port or 0;
      jellyfinUseSsl = false;
      adminUsername = "admin";
      adminPasswordFile = credPath "jellyfin-admin-pw";
      apiKeyFile = credPath "seerr-apikey";
      locale = "de";
      sonarr = {
        enabled = manifest.sonarr.enable or false;
        host = (manifest.sonarr or { }).ip or "127.0.0.1";
        port = (manifest.sonarr or { }).port or 0;
        apiKeyFile = credPath "sonarr-apikey";
      };
      radarr = {
        enabled = manifest.radarr.enable or false;
        host = (manifest.radarr or { }).ip or "127.0.0.1";
        port = (manifest.radarr or { }).port or 0;
        apiKeyFile = credPath "radarr-apikey";
      };
    };
  };

  arrServiceNames = lib.mapAttrsToList (name: _: "${name}.service") (
    lib.filterAttrs (_: m: m.enable && (m.arr.role or "none") != "none") manifest
  );

  # Zwei Ready-Stufen pro App (Nixflix-Muster): *-api-ready.target nach
  # erfolgreicher event-driven API-Probe, *-ready.target nach Provisionierung.
  # Alle App-Namen sind aus dem Manifest abgeleitet, keine Handlisten.
  readyProbeApps = [
    "sonarr"
    "radarr"
    "readarr"
    "lidarr"
    "prowlarr"
    "sabnzbd"
    "jellyfin"
    "seerr"
  ];
  enabledReadyApps = lib.filter (name: manifest.${name}.enable or false) readyProbeApps;
  coreReadyApps = lib.filter (
    name:
    lib.elem name [
      "sonarr"
      "radarr"
      "readarr"
      "lidarr"
      "prowlarr"
      "sabnzbd"
    ]
  ) enabledReadyApps;
  coreApiReadyTargets = map (name: "medinix-${name}-api-ready.target") coreReadyApps;
  coreReadyTargets = map (name: "medinix-${name}-ready.target") coreReadyApps;

  readinessHostEnv = {
    ARR_HOST = (manifest.sonarr or { }).ip or "127.0.0.1";
    SONARR_HOST = (manifest.sonarr or { }).ip or "127.0.0.1";
    SONARR_PORT = toString ((manifest.sonarr or { }).port or 0);
    RADARR_HOST = (manifest.radarr or { }).ip or "127.0.0.1";
    RADARR_PORT = toString ((manifest.radarr or { }).port or 0);
    READARR_HOST = (manifest.readarr or { }).ip or "127.0.0.1";
    READARR_PORT = toString ((manifest.readarr or { }).port or 0);
    LIDARR_HOST = (manifest.lidarr or { }).ip or "127.0.0.1";
    LIDARR_PORT = toString ((manifest.lidarr or { }).port or 0);
    PROWLARR_HOST = (manifest.prowlarr or { }).ip or "127.0.0.1";
    PROWLARR_PORT = toString ((manifest.prowlarr or { }).port or 0);
    SAB_HOST = (manifest.sabnzbd or { }).ip or "127.0.0.1";
    SAB_PORT = toString ((manifest.sabnzbd or { }).port or 0);
    JELLYFIN_HOST = (manifest.jellyfin or { }).ip or "127.0.0.1";
    JELLYFIN_PORT = toString ((manifest.jellyfin or { }).port or 0);
    SEERR_HOST = (manifest.seerr or { }).ip or "127.0.0.1";
    SEERR_PORT = toString ((manifest.seerr or { }).port or 0);
  };

  readinessEnv =
    name:
    readinessHostEnv
    // {
      SYNC_SONARR = if name == "sonarr" then "1" else "0";
      SYNC_RADARR = if name == "radarr" then "1" else "0";
      SYNC_READARR = if name == "readarr" then "1" else "0";
      SYNC_LIDARR = if name == "lidarr" then "1" else "0";
      SYNC_PROWLARR = if name == "prowlarr" then "1" else "0";
      SYNC_SABNZBD = if name == "sabnzbd" then "1" else "0";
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
  ++ lib.optionals (manifest.sonarr.enable or false) [ "medinix-sonarr-ready.target" ]
  ++ lib.optionals (manifest.radarr.enable or false) [ "medinix-radarr-ready.target" ]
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
{
  # _3 ingestion
  config = lib.mkMerge [
    (lib.mkIf (cfg.enable && cfg.maintenance.provisioning.enable) {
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
            lib.optionals (manifest.sonarr.enable or false) [ "medinix-sonarr-ready.target" ]
            ++ lib.optionals (manifest.radarr.enable or false) [ "medinix-radarr-ready.target" ]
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
    })

    # _9 guardrails
    (lib.mkIf (cfg.enable && cfg.maintenance.provisioning.enable) {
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
    })
  ];
}

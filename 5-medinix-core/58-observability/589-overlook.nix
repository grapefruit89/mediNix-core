# ---
# id: "overlook"
# kind: module
# num: 589
# title: "Overlook — Homelab-Dashboard (read-only Aggregator)"
# status: active
# anchors: ["least-privilege", "ssot-principle"]
# upstream: "github:bnlqn/overlook"
# changelog: "https://github.com/bnlqn/overlook/releases"
# version_source: "github-release"
# provides: ["overlook"]
# ---
# Darstellen ist nicht Pruefen: Gatus probt und alarmiert, Overlook liest die
# Quellen (Gatus, Apps) per GET und stellt sie auf einer Seite dar. Es laeuft
# keine Pruefung, schreibt nichts an den Quellen, alarmiert nie und besitzt
# strikt keine `control:`-Grants.
#
# Secrets (API-Keys) werden ausschliesslich ueber systemd-creds
# (`LoadCredentialEncrypted`) in die Prozess-Umgebung injiziert, damit `${VAR}`
# in der read-only `/etc/overlook/overlook.yaml` ohne `.env`-Dateien und ohne
# Store-Klartext aufgeloest wird.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  svc = config.medinix;
  cfg = svc.overlook;
  df = import ../lib/framework.nix { inherit lib; };
  manifest = config.medinix.manifest or { };
  services = df.deriveServices manifest;
  meta = manifest.overlook or (df.deriveIdentity "overlook" 589 // { socketPath = null; });
  inherit (meta)
    uid
    ip
    stateDir
    ;
  port = meta.port or 5890;

  conn = import ../lib/service-factory.nix { inherit lib config pkgs; };
  overlook = pkgs.callPackage ../../packages/overlook { };

  domain = svc.host.domain;
  serviceUrl = name: if domain != null then "https://${name}.${domain}" else "http://${name}.lan";

  # Native Apps mit lokaler Loopback-API (meta.ip), die Overlook 0.9+ direkt liest
  nativeAppSpecs = {
    jellyfin = {
      envVar = "JELLYFIN_API_KEY";
      defaultCred = null;
    };
    audiobookshelf = {
      envVar = "AUDIOBOOKSHELF_API_KEY";
      defaultCred = null;
    };
    radarr = {
      envVar = "RADARR_API_KEY";
      defaultCred = svc.secrets.radarrApiKeyFile or null;
    };
    sonarr = {
      envVar = "SONARR_API_KEY";
      defaultCred = svc.secrets.sonarrApiKeyFile or null;
    };
    prowlarr = {
      envVar = "PROWLARR_API_KEY";
      defaultCred = svc.secrets.prowlarrApiKeyFile or null;
    };
    seerr = {
      envVar = "SEERR_API_KEY";
      defaultCred = svc.secrets.seerrApiKeyFile or null;
    };
  };

  mkNativeSourceOption =
    name: spec:
    let
      appSvc = services.${name} or null;
      appEnabled = (svc.${name}.enable or false) && appSvc != null;
    in
    {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = appEnabled && (cfg.sources.${name}.credentialFile != null);
        description = "Aktiviert Overlook-Quelle `${name}` (Default: aktiv wenn Dienst + Credential gesetzt).";
      };
      url = lib.mkOption {
        type = lib.types.str;
        default = if appSvc == null then "" else "http://${appSvc.ip}:${toString appSvc.port}";
        description = "API-URL fuer `${name}`.";
      };
      credentialFile = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = spec.defaultCred;
        description = "Pfad zur mit systemd-creds versiegelten API-Key-Datei fuer `${name}` (injiziert als `${spec.envVar}`).";
      };
      envVar = lib.mkOption {
        type = lib.types.str;
        default = spec.envVar;
        readOnly = true;
        description = "Umgebungsvariable fuer `${name}` in `overlook.yaml`.";
      };
    };

  mkExternalSourceOption = name: envVar: {
    enable = lib.mkEnableOption "Externe Overlook-Quelle `${name}`";
    url = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "URL fuer externe Quelle `${name}`.";
    };
    credentialFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Pfad zur mit systemd-creds versiegelten Token-Datei fuer `${name}` (injiziert als `${envVar}`).";
    };
    envVar = lib.mkOption {
      type = lib.types.str;
      default = envVar;
      readOnly = true;
      description = "Umgebungsvariable fuer `${name}` in `overlook.yaml`.";
    };
    extra = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = { };
      description = "Zusaetzliche YAML-Felder fuer `${name}`.";
    };
  };

  # Aktive native Quellen fuer `sources.<app>`
  activeNativeSources = lib.filterAttrs (_: src: src.enable) (
    lib.mapAttrs (name: _: cfg.sources.${name}) nativeAppSpecs
  );

  nativeSourceEntries = lib.mapAttrs (_: src: [
    (
      {
        inherit (src) url;
      }
      // lib.optionalAttrs (src.credentialFile != null) {
        key = "\${${src.envVar}}";
      }
    )
  ]) activeNativeSources;

  externalNames = [
    "beszel"
    "homeassistant"
    "github"
  ];

  activeExternalSources = lib.filterAttrs (_: src: src.enable) (
    lib.genAttrs externalNames (name: cfg.sources.${name})
  );

  externalSourceEntries = lib.mapAttrs (_: src: [
    (
      lib.optionalAttrs (src.url != "") { inherit (src) url; }
      // lib.optionalAttrs (src.credentialFile != null) {
        token = "\${${src.envVar}}";
      }
      // src.extra
    )
  ]) activeExternalSources;

  # Gatus-Quelle synchron zu 582-gatus.nix (failure-threshold = 2, Port 5820)
  gatusSourceEntry = lib.optionalAttrs ((svc.gatus.enable or false) && (services ? gatus)) {
    gatus = [
      {
        url = "http://${services.gatus.ip}:${toString services.gatus.port}";
        threshold = 2;
        areas = {
          Ingress = "network";
          Network = "network";
          DNS = "network";
          VPN = "network";
          Security = "servers";
          Identity = "servers";
          Auth = "servers";
          Storage = "storage";
          storage = "storage";
          Maintenance = "storage";
          Observability = "servers";
          Infrastructure = "servers";
          System = "servers";
          Media = "apps";
          Acquisition = "apps";
          Downloads = "apps";
          Presentation = "apps";
          Exposition = "apps";
          Apps = "apps";
        };
      }
    ];
  };

  # Automatische apps:- & tools:-Listen aus dem Manifest
  appServiceNames = [
    "jellyfin"
    "audiobookshelf"
    "navidrome"
    "seerr"
    "readmeabook"
    "droppedneedle"
  ];

  enabledManifest = lib.filterAttrs (n: m: n != "overlook" && m.enable) (svc.manifest or { });

  mkAppEntry =
    name: m:
    {
      name = m.ui.title;
      url = serviceUrl name;
      icon = m.ui.icon;
    }
    // lib.optionalAttrs ((m.monitoring.enable or false) && (m.monitoring.type or "none") != "none") {
      check = m.ui.title;
    };

  autoApps = lib.mapAttrsToList mkAppEntry (
    lib.filterAttrs (n: _: builtins.elem n appServiceNames) enabledManifest
  );

  autoTools = lib.mapAttrsToList mkAppEntry (
    lib.filterAttrs (n: _: !(builtins.elem n appServiceNames)) enabledManifest
  );

  defaultSettings = {
    sources = gatusSourceEntry // nativeSourceEntries // externalSourceEntries;
    # Overlook 0.9.0 kennt noch keinen `memory:`-Block (erst ab 0.9.0+).
  }
  // lib.optionalAttrs (autoApps != [ ]) { apps = autoApps; }
  // lib.optionalAttrs (autoTools != [ ]) { tools = autoTools; }
  // lib.optionalAttrs cfg.mcp.enable {
    mcp = true;
  };

  settings = lib.recursiveUpdate defaultSettings cfg.settings;

  # Alle systemd-creds-Bindungen (Credential-Name -> { envVar; path; })
  allCredSources = lib.filterAttrs (_: src: src.credentialFile != null) (
    activeNativeSources // activeExternalSources
  );

  credBindings = lib.mapAttrsToList (name: src: {
    secretName = "overlook-${name}";
    credName = if builtins.hasAttr name nativeAppSpecs then "${name}-api-key" else "overlook-${name}";
    inherit (src) envVar;
    path = src.credentialFile;
  }) allCredSources;

  loadCredentials = map (b: "${b.credName}:${b.path}") credBindings;

  overlookStart = pkgs.writeShellScript "overlook-start" ''
    set -eu
    ${lib.concatMapStringsSep "\n" (b: ''
      if [ -r "$CREDENTIALS_DIRECTORY/${b.credName}" ]; then
        export ${b.envVar}="$(${pkgs.coreutils}/bin/tr -d '\r\n' < "$CREDENTIALS_DIRECTORY/${b.credName}")"
      fi
    '') credBindings}
    exec ${lib.getExe overlook} -config /etc/overlook/overlook.yaml -listen ${ip}:${toString port}
  '';
in
{
  options.medinix.overlook = {
    enable = lib.mkEnableOption "Overlook-Dashboard (read-only Aggregator, kein Alarmpfad)";

    mcp.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Aktiviert den read-only Overlook-MCP-Endpunkt (nur meta.ip:5890 + Caddy internal).";
    };

    # Fuer Overlook 0.9.0 noch ohne Wirkung (kein `memory:`-Block im Schema).
    memory.keepReadings = lib.mkOption {
      type = lib.types.int;
      default = 30;
      description = "Anzahl Tage fuer Overlook-Memory-Verlauf unter /var/lib/overlook (erst ab Overlook > 0.9.0 wirksam).";
    };

    sources = lib.mapAttrs mkNativeSourceOption nativeAppSpecs // {
      beszel = mkExternalSourceOption "beszel" "BESZEL_TOKEN";
      homeassistant = mkExternalSourceOption "homeassistant" "HOMEASSISTANT_TOKEN";
      github = mkExternalSourceOption "github" "GITHUB_TOKEN";
    };

    settings = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = { };
      description = ''
        Zusaetzliche/ueberschreibende Eintraege fuer `overlook.yaml`. Wird ueber
        die automatisch aus Manifest + `sources.*` generierten Defaults gemerged.
        Strikt read-only: `control:`-Grants sind per Assertion verboten.
      '';
    };

    environmentFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Optionaler Fallback fuer zusaetzliche `KEY=value`-Umgebungsvariablen.
        Standardweg fuer Secrets ist `sources.<name>.credentialFile` via systemd-creds.
      '';
    };
  };

  options.medinix.ports.overlook = lib.mkOption {
    type = lib.types.port;
    default = (df.deriveIdentity "overlook" 589).derivedPort;
    description = "Port für overlook (Num × 10, ADR-50).";
  };

  config = lib.mkIf (svc.observability.central.active && cfg.enable) (
    lib.mkMerge [
      {
        assertions = [
          {
            assertion = !(settings ? control);
            message = "[mediNix/overlook] Overlook ist strikt read-only — 'control:'-Grants sind verboten.";
          }
        ];

        medinix.manifest.overlook = {
          inherit (cfg) enable;
          num = 589;
          unitName = "overlook";
          transport = "tcp";
          stateMode = "stateful";
          realization = "module";
          hardeningProfile = "base";
          accessGroup = "internal";
          ui = {
            title = "Overlook";
            description = "Homelab-Dashboard (read-only)";
            icon = "overlook";
            group = "Observability";
            showOnLanding = true;
          };
          monitoring = {
            enable = true;
            type = "http";
            healthPath = "/";
            expectedStatus = 200;
          };
          ops = {
            priority = "low";
            ramBudget = "128M";
            notes = "Aggregiert Gatus und App-APIs; alarmiert nie, schreibt nie an Quellen.";
          };
          sources = {
            upstream = "https://github.com/bnlqn/overlook";
            repo = "https://github.com/bnlqn/overlook";
          };
        };

        medinix.secrets.required = lib.listToAttrs (
          map (b: {
            name = b.secretName;
            value = {
              inherit (b) path;
              credentialName = b.credName;
              service = "overlook.service";
            };
          }) credBindings
        );

        environment.etc."overlook/overlook.yaml".source =
          (pkgs.formats.yaml { }).generate "overlook.yaml"
            settings;
      }

      (conn {
        name = "overlook";
        ownsAccount = false;
        inherit uid stateDir;
        execStart = "${overlookStart}";
        profile = "base";
        extraConfig = {
          # Quellen liegen lokal oder im LAN (optional GitHub bei externer Quelle)
          RestrictAddressFamilies = [
            "AF_INET"
            "AF_INET6"
            "AF_UNIX"
          ];
          EnvironmentFile = lib.optional (cfg.environmentFile != null) cfg.environmentFile;
          ReadOnlyPaths = [ "/etc/overlook" ];
        }
        // lib.optionalAttrs (loadCredentials != [ ]) {
          LoadCredentialEncrypted = loadCredentials;
        };
      })
    ]
  );
}

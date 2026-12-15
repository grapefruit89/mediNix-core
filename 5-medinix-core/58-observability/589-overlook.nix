# ---
# id: "589-overlook"
# title: "Overlook — Homelab-Dashboard (read-only Aggregator)"
# domain: 58
# folder: "58-observability"
# status: active
# complexity: 3
# last_reviewed: 2026-12-15
# links:
#   adr: ADR-58
# requires: ["50-core/500-framework", "50-core/service-factory", "58-observability/582-gatus"]
# anchors: ["observability", "least-privilege", "single-binary", "single-source-of-truth"]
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
  framework = import ../50-core/500-framework.nix { inherit lib; };
  inherit (framework) services;
  inherit (services.overlook)
    num
    port
    uid
    stateDir
    ;

  conn = import ../50-core/service-factory.nix { inherit lib config pkgs; };
  overlook = pkgs.callPackage ../packages/overlook { };

  domain = svc.host.domain;
  serviceUrl = name: if domain != null then "https://${name}.${domain}" else "http://${name}.lan";

  # Native Apps mit lokaler 127.0.0.1-API, die Overlook 0.9+ direkt liest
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
      appEnabled = svc.${name}.enable or false;
      appPort = services.${name}.port;
    in
    {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = appEnabled && (cfg.sources.${name}.credentialFile != null);
        description = "Aktiviert Overlook-Quelle `${name}` (Default: aktiv wenn Dienst + Credential gesetzt).";
      };
      url = lib.mkOption {
        type = lib.types.str;
        default = "http://127.0.0.1:${toString appPort}";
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

  nativeSourceEntries = lib.mapAttrs (name: src: [
    (
      {
        url = src.url;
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

  externalSourceEntries = lib.mapAttrs (name: src: [
    (
      lib.optionalAttrs (src.url != "") { url = src.url; }
      // lib.optionalAttrs (src.credentialFile != null) {
        token = "\${${src.envVar}}";
      }
      // src.extra
    )
  ]) activeExternalSources;

  # Gatus-Quelle synchron zu 582-gatus.nix (failure-threshold = 2, Port 5820)
  gatusSourceEntry = lib.optionalAttrs (svc.gatus.enable or false) {
    gatus = [
      {
        url = "http://127.0.0.1:${toString services.gatus.port}";
        threshold = 2;
        areas = {
          Ingress = "Network";
          Network = "Network";
          DNS = "Network";
          VPN = "Network";
          Security = "Security";
          Identity = "Security";
          Auth = "Security";
          Storage = "Storage";
          storage = "Storage";
          Maintenance = "Storage";
          Observability = "Servers";
          Infrastructure = "Servers";
          System = "Servers";
          Media = "Apps";
          Acquisition = "Apps";
          Downloads = "Apps";
          Presentation = "Apps";
          Exposition = "Apps";
          Apps = "Apps";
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
    envVar = src.envVar;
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
    exec ${lib.getExe overlook} -config /etc/overlook/overlook.yaml -listen 127.0.0.1:${toString port}
  '';
in
{
  options.medinix.overlook = {
    enable = lib.mkEnableOption "Overlook-Dashboard (read-only Aggregator, kein Alarmpfad)";

    mcp.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Aktiviert den read-only Overlook-MCP-Endpunkt (nur 127.0.0.1:5890 + Caddy internal).";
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

  config = lib.mkIf (svc.enable && cfg.enable) (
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
          inherit num;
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
              path = b.path;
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

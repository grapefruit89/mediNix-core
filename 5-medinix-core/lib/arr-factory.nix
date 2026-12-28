# ---
# id: "arr-factory"
# kind: library
# title: "Servarr-Factory: Modul-Factory + .NET-Env + API-Key-Sync (eine Datei)"
# status: active
# anchors: ["gof-factory-method-pattern", "dry", "twelve-factor-app", "least-privilege"]
# upstream: "intern"
# provides: ["arr-factory", "53-ingestion/arr-factory", "arr-module", "arr-settings", "arr-key-sync"]
# requires: ["framework", "service-factory", "policies", "ingress-access"]
# ---
# lib/arr-factory.nix — EINE Datei fuer alles, was alle Arrs teilen.
#
# Zusammengelegt am 2026-12-11 (Dekaden-Verdichtung): die drei Bausteine
# `arr-module.nix`, `arr-settings.nix` und `arr-key-sync.nix` lagen je unter
# 3 KiB und wurden immer zusammen gebraucht. Inhalt unveraendert:
#
#   1. `settings`    — .NET AppSettings -> Environment (ex arr-settings.nix):
#      `mkArrEnv`, `mkSonarr`, `mkRadarr`, `mkReadarr`, `mkLidarr`, `mkProwlarr`,
#      `mkSeerr`.
#   2. `mkKeySync`   — ExecStartPre-Skript, das den versiegelten API-Key in die
#      config.xml schreibt (ex arr-key-sync.nix).
#   3. `mkArrModule` — die Modul-Factory (ex arr-module.nix).
#
# Kompatibilitaet: `(import ./arr-factory.nix { inherit lib config pkgs; })
# { name = "sonarr"; ... }` funktioniert unveraendert (ueber `__functor`).
# Helfer sind zusaetzlich als Attribute erreichbar:
#   (import ./arr-factory.nix { ... }).mkArrEnv "SONARR" { ... }
{
  lib,
  config,
  pkgs,
}:
let
  # ── 1. .NET AppSettings -> Environment (ex arr-settings.nix) ─────────────
  settings = rec {
    # Rekursiv durch verschachtelte Attrsets iterieren.
    # Baut den VOLLEN Key inkl. Prefix (SONARR__SERVER__PORT), nicht nur den Suffix.
    mkArrEnv =
      prefix: settings:
      let
        go =
          path: val:
          if lib.isAttrs val then
            lib.concatMapAttrs (k: v: go (path ++ [ k ]) v) val
          else
            {
              "${prefix}__${lib.concatStringsSep "__" (map lib.toUpper path)}" =
                if lib.isBool val then lib.boolToString val else toString val;
            };
      in
      go [ ] settings;

    # Convenience-Wrapper für jeden Arr-Dienst (Prefix nach ASP.NET-Konvention)
    mkSonarr = mkArrEnv "SONARR";
    mkRadarr = mkArrEnv "RADARR";
    mkReadarr = mkArrEnv "READARR";
    mkLidarr = mkArrEnv "LIDARR";
    mkProwlarr = mkArrEnv "PROWLARR";
    # Seerr nutzt SEERR (nicht JELLYFIN — eigene App)
    mkSeerr = mkArrEnv "SEERR";
  };

  # ── 2. API-Key-Sync (ex arr-key-sync.nix) ────────────────────────────────
  mkKeySync = # Warum es dieses Skript gibt (Messung 2026-11-07):
    #
    #   Die Arr-Apps erzeugen ihren API-Key selbst und schreiben ihn in
    #   <state>/config.xml. Ein Env-Override existiert NICHT: weder
    #   SONARR__CONFIG__APIKEY (Erstinitialisierung wie bestehende config.xml)
    #   noch SONARR__AUTH__APIKEY haben den Wert uebernommen. Die Docker-Variable
    #   *_API_KEY_FILE wird vom nativen Binary ebenfalls ignoriert (sie wertet nur
    #   der Docker-Entrypoint aus).
    #
    #   Deshalb kommt der versiegelte Key VOR dem Start in die Datei:
    #     - Datei fehlt   -> minimal vorbefuellen. Sonarr startet damit, akzeptiert
    #                        den Key (HTTP 200) und vervollstaendigt die Datei.
    #     - <ApiKey> da   -> ersetzen.
    #     - kein Tag      -> vor </Config> einfuegen.
    #
    #   Laeuft als User=<dienst> (systemd ExecStartPre) und schreibt damit
    #   ausschliesslich in sein eigenes StateDirectory - kein Root, kein Fremdzugriff.
    #
    # Verifikation: nach dem Start muss config.xml den versiegelten Wert tragen und
    # exportarr /metrics HTTP 200 liefern (vorher 500).
    { name }:
    pkgs.writeShellApplication {
      name = "arr-api-key-sync-${name}";
      runtimeInputs = [
        pkgs.gnugrep
        pkgs.gnused
      ];
      text = ''
        set -euo pipefail
        umask 077
        cred="''${CREDENTIALS_DIRECTORY}/${name}-api-key"
        cfg="''${STATE_DIRECTORY}/config.xml"

        if [ ! -r "$cred" ]; then
          echo "arr-key-sync: credential fehlt: $cred" >&2
          exit 1
        fi
        key="$(cat "$cred")"
        if [ -z "$key" ]; then
          echo "arr-key-sync: credential ist leer: $cred" >&2
          exit 1
        fi
        if [[ ! "$key" =~ ^[A-Za-z0-9]{20,32}$ ]]; then
          echo "arr-key-sync: ungueltiges Key-Format" >&2
          exit 1
        fi

        if [ ! -f "$cfg" ]; then
          printf '%s\n' \
            '<?xml version="1.0" encoding="utf-8"?>' \
            '<Config>' \
            "  <ApiKey>$key</ApiKey>" \
            '</Config>' > "$cfg"
          echo "arr-key-sync: $cfg mit dem versiegelten Key angelegt"
        elif grep -q '<ApiKey>' "$cfg"; then
          current="$(sed -n 's:.*<ApiKey>\([^<]*\)</ApiKey>.*:\1:p' "$cfg" | head -n1)"
          if [ "$current" = "$key" ]; then
            echo "arr-key-sync: ApiKey bereits aktuell"
          else
            sed -i "s|<ApiKey>[^<]*|<ApiKey>$key|" "$cfg"
            echo "arr-key-sync: ApiKey in $cfg ersetzt"
          fi
        else
          sed -i "s|</Config>|  <ApiKey>$key</ApiKey>\n</Config>|" "$cfg"
          echo "arr-key-sync: ApiKey in $cfg eingefuegt"
        fi
        chmod 0600 "$cfg"
      '';
    };

  # ── 3. Modul-Factory (ex arr-module.nix) ─────────────────────────────────
  mkArrModule =
    {
      name,
      num,
      title,
      description,
      icon ? name,
      binaryName,
      realization ? "module",
      role ? "media-manager",
      category ? null,
      apiVersion ? if name == "sonarr" || name == "radarr" then "v3" else "v1",
      ramBudget ? "1.5G",
      allowedPeers ? [
        "sabnzbd"
        "prowlarr"
      ],
      healthPath ? "/api/${apiVersion}/system/status",
      updateMechanism ? "External",
      offloadMediaCover ? role == "media-manager",
      opsNotes ? "Arr-${title}-Management mit Prowlarr- und SABnzbd-Kopplung.",
      enableDescription ? "${title} Manager",
      extraOptions ? { },
      extraServiceConfig ? { },
      extraSystemdService ? { },
    }:

    let
      cfg = config.medinix.${name};
      svc = config.medinix;
      keySync = mkKeySync { inherit name; };
      meta = config.medinix.manifest.${name};

      inherit (meta) port uid stateDir;
      inherit ((import ./framework.nix { inherit lib; })) sharedGid;
      mkService = import ./service-factory.nix { inherit lib config; };
      arrSettings = settings;

      package = if cfg.package != null then cfg.package else pkgs.${name};

      # F2: Forward-auth detection follows the RESOLVED exposure — EIN Produzent
      # (lib/ingress-access.nix) statt einer vierten Kopie der Regel.
      exposedPublic =
        (import ./ingress-access.nix { inherit lib; }).accessGroupOf svc name meta == "public";
      authMethod =
        if (config.medinix.ingress.auth.mode == "forward-auth" && exposedPublic) then
          "External"
        else
          "Forms";

      apiKeyFile = svc.secrets."${name}ApiKeyFile" or null;
    in
    {
      options.medinix.${name} = {
        enable = lib.mkEnableOption enableDescription;

        package = lib.mkOption {
          type = lib.types.nullOr lib.types.package;
          default = null;
          defaultText = lib.literalExpression "null";
          description = ''
            Optionales Paket-Override für ${title}.
            null = NixOS-Modul-Default aus nixpkgs.
          '';
        };
      }
      // extraOptions;

      options.medinix.ports.${name} = lib.mkOption {
        type = lib.types.port;
        default = ((import ./framework.nix { inherit lib; }).deriveIdentity name num).derivedPort;
        description = "Port für ${name}. Abgeleitet: Num × 10 (ADR-50).";
      };

      config = lib.mkMerge [
        # ── 1. SERVICE-MANIFEST (Top-Level: Immer im Katalog, SSoT) ─────────────
        {
          medinix.manifest.${name} = {
            packageVersion = package.version or null;
            inherit (cfg) enable;
            inherit num;
            unitName = name;
            transport = "tcp";
            stateMode = "stateful";
            inherit realization;
            hardeningProfile = "dotnet";
            accessGroup = "internal";
            # D5: Nur Media-Manager (einordnen/verschieben) brauchen die
            # media-Gruppe; der Indexer (Prowlarr) ist API-only.
            needsSharedGroup = role == "media-manager";

            ui = {
              inherit title description icon;
              group = "Acquisition";
            };

            monitoring = {
              inherit (cfg) enable;
              type = "http";
              inherit healthPath;
              expectedStatus = 200;
            };

            metrics = {
              inherit (cfg) enable;
              type = "exportarr";
            };

            arr = {
              inherit role apiVersion;
            }
            // lib.optionalAttrs (category != null) { inherit category; };

            ops = {
              priority = "medium";
              inherit ramBudget;
              notes = opsNotes;
            };
          };
        }

        # ── 2. RUNTIME & SYSTEMD (Nur aktiv wenn cfg.enable = true) ─────────────
        (lib.mkIf cfg.enable (
          lib.mkMerge [
            {
              users.groups.media.gid = sharedGid;
            }
            (mkService {
              inherit
                name
                port
                uid
                stateDir
                offloadMediaCover
                allowedPeers
                ;
              ownsAccount = false; # users.users.<name> besitzt die Engine (UPG)
              execStart = "${package}/bin/${binaryName} -nobrowser -data=${stateDir}";
              profile = "dotnet";
              extraConfig = lib.mkMerge [
                {
                  User = name;
                  UMask = "0002";
                  ReadWritePaths = [
                    stateDir
                  ]
                  ++ lib.optional (role == "media-manager") config.medinix.storage.mediaRoot;
                }
                extraServiceConfig
              ];
            })
            {
              systemd.services.${name} = lib.mkMerge [
                {
                  after = [ "network.target" ] ++ lib.optionals (role == "media-manager") [ "prowlarr.service" ];
                  requires = [ "network.target" ];
                  wantedBy = [ "multi-user.target" ];
                  onFailure = [ "alert-ntfy@%p.service" ];
                  environment = {
                    DOTNET_EnableDiagnostics = "0";
                  }
                  // arrSettings.mkArrEnv (lib.toUpper name) {
                    server = {
                      inherit port;
                      bindAddress = meta.ip;
                      urlBase = "";
                      # #117: Host-Header-Allowlist aus Ingress-Ableitung,
                      # nie Handliste. Loopback/IP fuer Provisioner/Prowlarr.
                      allowedHosts = lib.concatStringsSep "," (
                        lib.unique (
                          [
                            "localhost"
                            meta.ip
                            name
                          ]
                          ++ (import ./ingress-access.nix { inherit lib; }).hostnamesOf svc name
                        )
                      );
                    };
                    auth = {
                      method = authMethod;
                      required = "Enabled";
                    };
                    app = {
                      theme = "dark";
                      instanceName = title;
                      analyticsEnabled = false;
                    };
                    log.level = "info";
                    log.consoleLevel = "debug";
                    update = {
                      mechanism = updateMechanism;
                      automatically = false;
                    };
                  };
                }
                (lib.mkIf (apiKeyFile != null) {
                  serviceConfig = {
                    LoadCredentialEncrypted = [ "${name}-api-key:${apiKeyFile}" ];
                    # Die App ignoriert Env-Overrides fuer ApiKey; der versiegelte
                    # Wert wird deshalb vor dem Start in config.xml geschrieben.
                    ExecStartPre = [ "${keySync}/bin/arr-api-key-sync-${name}" ];
                  };
                })
                extraSystemdService
              ];

              systemd.sockets.${name} = lib.mkIf svc.onDemand.enable {
                wantedBy = [ "sockets.target" ];
                listenStreams = [ "${meta.ip}:${toString port}" ];
                socketConfig.Accept = false;
              };
            }
          ]
        ))
      ];
    };
in
settings
// {
  inherit mkKeySync;
  mk = mkArrModule;
  # Erhaelt den alten Aufrufstil `(import ...) { name = ...; }`.
  __functor = _: mkArrModule;
}

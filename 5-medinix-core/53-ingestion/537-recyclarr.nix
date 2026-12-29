# ---
# id: "recyclarr"
# kind: module
# num: 537
# title: "Recyclarr - TRaSH-Guides Sync (Declarative)"
# status: active
# anchors: ["poka-yoke", "ssot-principle"]
# upstream: "github:recyclarr/recyclarr"
# changelog: "https://github.com/recyclarr/recyclarr/releases"
# version_source: "nixpkgs"
# provides: ["recyclarr"]
# requires: ["framework"]
# package: "recyclarr"
# ---
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix.maintenance.recyclarr;
  svc = config.medinix;
  df = import ../lib/framework.nix { inherit lib; };
  services = df.deriveServicesWithRoot (config.medinix.host.stateRoot or "/var/lib") (
    config.medinix.manifest or { }
  );
  portRadarr = (services.radarr or { }).port or null;
  portSonarr = (services.sonarr or { }).port or null;
  ipRadarr = (services.radarr or { ip = "127.0.0.1"; }).ip;
  ipSonarr = (services.sonarr or { ip = "127.0.0.1"; }).ip;

  keyPlaceholder = name: "__MEDINIX_RECYCLARR_${lib.toUpper name}_API_KEY__";
  enabledArrNames =
    lib.optionals svc.sonarr.enable [ "sonarr" ] ++ lib.optionals svc.radarr.enable [ "radarr" ];

  injectSecrets = pkgs.writeShellApplication {
    name = "recyclarr-secret-inject";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.gnused
    ];
    text = ''
      set -euo pipefail
      umask 077
      src="/var/lib/recyclarr/config.yml"
      cfg="/run/recyclarr/config.yml"

      if [ ! -r "$src" ]; then
        echo "recyclarr-secret-inject: Quellconfig fehlt: $src" >&2
        exit 1
      fi
      install -D -m 0600 "$src" "$cfg"

      inject() {
        local name="$1"
        local placeholder="$2"
        local cred="$CREDENTIALS_DIRECTORY/''${name}-api-key"
        local key

        if [ ! -r "$cred" ]; then
          echo "recyclarr-secret-inject: credential fehlt: $cred" >&2
          exit 1
        fi

        key="$(cat "$cred")"
        if [[ ! "$key" =~ ^[A-Za-z0-9]{20,32}$ ]]; then
          echo "recyclarr-secret-inject: ungueltiges Key-Format fuer $name" >&2
          exit 1
        fi

        if ! grep -qF "$placeholder" "$cfg"; then
          echo "recyclarr-secret-inject: Platzhalter fuer $name fehlt in $cfg" >&2
          exit 1
        fi

        sed -i "s|$placeholder|$key|g" "$cfg"

        if grep -qF "$placeholder" "$cfg"; then
          echo "recyclarr-secret-inject: Platzhalter fuer $name nicht ersetzt" >&2
          exit 1
        fi
      }

      ${lib.concatMapStringsSep "\n" (
        name: ''inject "${name}" "${keyPlaceholder name}"''
      ) enabledArrNames}

      # Der injizierte Key liegt nur in der fluechtigen Runtime-Config; Rechte eng halten.
      chmod 0600 "$cfg"
    '';
  };

  germanProfile = {
    name = "German 1080p HEVC";
    min_format_score = 10000;
    upgrade = {
      allowed = true;
      until_quality = "1080p";
      until_score = 35000;
    };
    quality_sort = "top";
    qualities = [
      {
        name = "1080p";
        qualities = [
          "WEBDL-1080p"
          "WEBRip-1080p"
        ];
      }
    ];
    reset_unmatched_scores.enabled = false; # #117: Nutzer-Scores nie anfassen
  };

  englishProfile = {
    name = "English 1080p HEVC";
    min_format_score = 0;
    upgrade = {
      allowed = true;
      until_quality = "1080p";
      until_score = 10000;
    };
    quality_sort = "top";
    qualities = [
      {
        name = "1080p";
        qualities = [
          "WEBDL-1080p"
          "WEBRip-1080p"
        ];
      }
    ];
    reset_unmatched_scores.enabled = false; # #117: Nutzer-Scores nie anfassen
  };

  web1080pSizeLimits = [
    {
      name = "WEBDL-1080p";
      min = 12.5;
      preferred = 50;
      max = 75;
    }
    {
      name = "WEBRip-1080p";
      min = 12.5;
      preferred = 50;
      max = 75;
    }
  ];

  movieQualityDefinition = {
    type = "movie";
    qualities = web1080pSizeLimits;
  };

  seriesQualityDefinition = {
    type = "series";
    qualities = web1080pSizeLimits;
  };

  customFormats = [
    {
      trash_ids = [ "f845be10da4f442654c13e1f2c3d6cd5" ]; # German DL
      assign_scores_to = [
        {
          name = "German 1080p HEVC";
          score = 11000;
        }
        {
          name = "English 1080p HEVC";
          score = -10000;
        }
      ];
    }
    {
      trash_ids = [ "86bc3115eb4e9873ac96904a4a68e19e" ]; # German
      assign_scores_to = [
        {
          name = "German 1080p HEVC";
          score = 10000;
        }
        {
          name = "English 1080p HEVC";
          score = -10000;
        }
      ];
    }
    {
      trash_ids = [ "4eadb75fb23d09dfc0a8e3f687e72287" ]; # Not German or English
      assign_scores_to = [
        {
          name = "German 1080p HEVC";
          score = -35000;
        }
        {
          name = "English 1080p HEVC";
          score = -35000;
        }
      ];
    }
    {
      trash_ids = [ "9170d55c319f4fe40da8711ba9d8050d" ]; # x265/HEVC
      assign_scores_to = [
        {
          name = "German 1080p HEVC";
          score = 500;
        }
        {
          name = "English 1080p HEVC";
          score = 500;
        }
      ];
    }
    {
      trash_ids = [ "ed38b889b31be83fda192888e2286d83" ]; # BR-Disk
      assign_scores_to = [
        {
          name = "German 1080p HEVC";
          score = -35000;
        }
        {
          name = "English 1080p HEVC";
          score = -35000;
        }
      ];
    }
    {
      trash_ids = [ "90a6f9a284dff5103f6346090e6280c8" ]; # LQ
      assign_scores_to = [
        {
          name = "German 1080p HEVC";
          score = -35000;
        }
        {
          name = "English 1080p HEVC";
          score = -35000;
        }
      ];
    }
  ];

in
{
  # _2 security
  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      systemd.services.recyclarr.serviceConfig.LoadCredentialEncrypted = lib.mkMerge [
          (lib.mkIf svc.radarr.enable [ "radarr-api-key:${svc.secrets.radarrApiKeyFile}" ])
          (lib.mkIf svc.sonarr.enable [ "sonarr-api-key:${svc.secrets.sonarrApiKeyFile}" ])
        ];
    })

    # _3 ingestion
    (lib.mkIf cfg.enable {
      services.recyclarr = {
        enable = true;
        configuration = lib.mkMerge [
          (lib.mkIf svc.sonarr.enable {
            sonarr.sonarr = {
              base_url = "http://${ipSonarr}:${toString portSonarr}";
              api_key = keyPlaceholder "sonarr";
              delete_old_custom_formats = false; # #117: nur Saat, kein Prune fremder Formate
              quality_definition = seriesQualityDefinition;
              quality_profiles = [
                germanProfile
                englishProfile
              ];
              custom_formats = customFormats;
            };
          })
          (lib.mkIf svc.radarr.enable {
            radarr.radarr = {
              base_url = "http://${ipRadarr}:${toString portRadarr}";
              api_key = keyPlaceholder "radarr";
              delete_old_custom_formats = false; # #117: nur Saat, kein Prune fremder Formate
              quality_definition = movieQualityDefinition;
              quality_profiles = [
                germanProfile
                englishProfile
              ];
              custom_formats = customFormats;
            };
          })
        ];
      };

      systemd.services.recyclarr = {
        preStart = lib.mkAfter "${injectSecrets}/bin/recyclarr-secret-inject";
        serviceConfig = {
          ReadWritePaths = lib.mkAfter [ "/run/recyclarr" ];
          ExecStart = lib.mkForce "${config.services.recyclarr.package}/bin/recyclarr sync --config /run/recyclarr/config.yml";
          # Recyclarr ist ein kurzlebiger Sync-Job (YAML -> API), kein Dauerlaeufer.
          # Er soll bei Speicherdruck zuerst sterben und nie mehr als 512 MB halten:
          # laeuft er aus dem Ruder, ist der Schaden auf einen Timer-Lauf begrenzt.
          MemoryMax = "512M";
          OOMScoreAdjust = 1000;
        };
      };
    })

    # _7 maintenance
    (lib.mkIf cfg.enable {
      systemd.services.recyclarr.serviceConfig.RuntimeDirectory = "recyclarr";
      systemd.services.recyclarr.serviceConfig.RuntimeDirectoryMode = "0700";
    })

    # _9 guardrails
    (lib.mkIf cfg.enable {
      assertions = [
        ((import ../lib/version-ratchet.nix { inherit lib; }).assertionFor "recyclarr"
          config.services.recyclarr.package.version
        )
      ];
    })
  ];
}

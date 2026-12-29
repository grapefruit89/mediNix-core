# ---
# id: "jellyfin-delete-sync"
# kind: module
# num: 579
# title: "Jellyfin Delete Sync — ItemDeleted raeumt Radarr/Sonarr/Seerr auf"
# status: active
# anchors: ["least-privilege", "defense-in-depth"]
# upstream: "intern"
# provides: ["jellyfin-delete-sync"]
# ---
# 57-maintenance/579-jellyfin-delete-sync.nix — Vermittler fuer Jellyfin-Loeschen.
#
# Warum 579 in 57-maintenance: Aufraeumen verwaister Eintraege ist
# Orphan-Cleanup (Dekadenrolle 57). 55-core scheidet aus: die Dekade ist
# per WAN-Invariante (519) zu 100 % WAN-konzipiert, ein Webhook-Vermittler
# mit API-Keys darf aber niemals WAN-sichtbar sein. Port = UID = 5790.
#
# Ablauf: Nutzer loescht in Jellyfin (Benutzer-Policy "Allow Media Deletion",
# Host-/Benutzerteil, siehe docs/ADMIN-HANDOFF.md). Jellyfin loescht die Datei
# (Schreibrecht nur auf Bibliotheksordner, 551) und das Webhook-Plugin meldet
# ItemDeleted hierher. Dieser Dienst entfernt danach den Eintrag in
# Radarr/Sonarr (deleteFiles=false, KEINE Import-Ausschlussliste) und den
# Medien-Eintrag in Seerr. Er fasst selbst keine Mediendateien an und hat
# deshalb keine media-Gruppe (D5).
#
# Opt-in: Default aus. Aktivierung braucht ein versiegeltes Webhook-Secret
# und je aktivem Ziel (Radarr/Sonarr/Seerr) einen API-Key als
# LoadCredentialEncrypted; ohne sie bricht die Eval fail-closed ab.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.medinix.jellyfinDeleteSync;
  meta = config.medinix.manifest.jellyfin-delete-sync;
  manifest = config.medinix.manifest or { };

  urlOf =
    name:
    let
      m = manifest.${name} or null;
    in
    if m != null && (m.enable or false) && (m.port or null) != null then
      "http://${m.ip}:${toString m.port}"
    else
      "";

  pkg = pkgs.callPackage ../../packages/jellyfin-delete-sync/default.nix { };

  credOption =
    desc:
    lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/var/lib/credstore.encrypted/example.cred";
      description = desc;
    };
in
{
  # _0 foundation
  options.medinix.jellyfinDeleteSync = {
    enable = lib.mkEnableOption "Jellyfin ItemDeleted -> Radarr/Sonarr/Seerr cleanup (579)";

    webhookSecretCredential = credOption ''
      Versiegeltes Shared Secret fuer das Jellyfin-Webhook-Plugin
      (Generic Destination, Header X-Medinix-Secret). Pflicht bei enable.
    '';
    radarrApiKeyCredential = credOption "Versiegelter Radarr-API-Key (LoadCredentialEncrypted).";
    sonarrApiKeyCredential = credOption "Versiegelter Sonarr-API-Key (LoadCredentialEncrypted).";
    seerrApiKeyCredential = credOption "Versiegelter Seerr-API-Key (LoadCredentialEncrypted).";
  };

  options.medinix.ports.jellyfin-delete-sync = lib.mkOption {
    type = lib.types.port;
    default =
      ((import ../lib/framework.nix { inherit lib; }).deriveIdentity "jellyfin-delete-sync" 579)
      .derivedPort;
    description = "Port für jellyfin-delete-sync (Num × 10, ADR-50).";
  };

  # _7 maintenance
  config = lib.mkMerge [
    {
      medinix.manifest.jellyfin-delete-sync = {
        inherit (cfg) enable;
        num = 579;
        unitName = "jellyfin-delete-sync";
        transport = "tcp";
        stateMode = "stateless";
        realization = "module";
        hardeningProfile = "python";
        accessGroup = "none";
        needsSharedGroup = false; # fasst keine Dateien an, nur APIs (D5)

        ui = {
          title = "Jellyfin Delete Sync";
          description = "Raeumt nach Jellyfin-Loeschen Radarr/Sonarr/Seerr auf";
          icon = "jellyfin";
          group = "Media";
          showOnLanding = false;
        };

        monitoring = {
          inherit (cfg) enable;
          type = "http";
          healthPath = "/health";
          expectedStatus = 200;
        };

        ops = {
          priority = "low";
          ramBudget = "128M";
          notes = "Webhook-Vermittler, nur Loopback, opt-in.";
        };

        sources = {
          upstream = "https://jellyfin.org/docs/";
          repo = "https://github.com/jellyfin/jellyfin-plugin-webhook";
        };
      };
    }

    (lib.mkIf cfg.enable {
      systemd.services.jellyfin-delete-sync = {
        description = "Jellyfin ItemDeleted cleanup mediator (579)";
        after = [ "network.target" ];
        wantedBy = [ "multi-user.target" ];
        onFailure = [ "alert-ntfy@%p.service" ];
        environment = {
          LISTEN_HOST = meta.ip;
          LISTEN_PORT = toString meta.port;
          RADARR_URL = urlOf "radarr";
          SONARR_URL = urlOf "sonarr";
          SEERR_URL = urlOf "seerr";
        };
        serviceConfig = lib.mkMerge [
          ((import ../lib/service-factory.nix { inherit lib config pkgs; }) {
            name = "jellyfin-delete-sync";
            inherit (meta) port;
            ownsAccount = false; # Engine besitzt das Konto (UPG)
            hardeningOnly = true;
            extraConfig = {
              User = "jellyfin-delete-sync";
              Group = "jellyfin-delete-sync";
              ExecStart = lib.getExe pkg;
              LoadCredentialEncrypted =
                lib.optional (cfg.webhookSecretCredential != null) "webhook-secret:${cfg.webhookSecretCredential}"
                ++ lib.optional (cfg.radarrApiKeyCredential != null) "radarr-api-key:${cfg.radarrApiKeyCredential}"
                ++ lib.optional (cfg.sonarrApiKeyCredential != null) "sonarr-api-key:${cfg.sonarrApiKeyCredential}"
                ++ lib.optional (cfg.seerrApiKeyCredential != null) "seerr-api-key:${cfg.seerrApiKeyCredential}";
            };
          }).serviceConfig
        ];
      };
    })

    # _9 guardrails
    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = cfg.webhookSecretCredential != null;
          message = "[579] jellyfinDeleteSync braucht webhookSecretCredential (fail-closed, kein offener Webhook).";
        }
        {
          assertion =
            (manifest.radarr.enable or false)
            || (manifest.sonarr.enable or false)
            || (manifest.seerr.enable or false);
          message = "[579] Mindestens ein Ziel (Radarr/Sonarr/Seerr) muss aktiv sein.";
        }
        {
          assertion = !(manifest.radarr.enable or false) || cfg.radarrApiKeyCredential != null;
          message = "[579] Radarr ist aktiv, aber radarrApiKeyCredential fehlt.";
        }
        {
          assertion = !(manifest.sonarr.enable or false) || cfg.sonarrApiKeyCredential != null;
          message = "[579] Sonarr ist aktiv, aber sonarrApiKeyCredential fehlt.";
        }
        {
          assertion = !(manifest.seerr.enable or false) || cfg.seerrApiKeyCredential != null;
          message = "[579] Seerr ist aktiv, aber seerrApiKeyCredential fehlt.";
        }
      ];
    })
  ];
}

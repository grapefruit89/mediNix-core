# ---
# id: "creds"
# num: 521
# title: "Creds — nur versiegelte Blobs"
# status: active
# anchors: ["design-by-contract", "least-privilege", "defensive-programming"]
# upstream: "github:systemd/systemd"
# changelog: "https://github.com/systemd/systemd/blob/main/NEWS"
# version_source: "github-release"
# links: ["https://systemd.io/"]
# provides: ["creds"]
# requires: []
# package: "systemd"
# ---
# Übersetzung von `521-creds.nix` + `creds.nix` in das neue Format. Die drei
# Prädikate aus `creds.nix` sind hierher gewandert: eine Datei, ein Vertrag,
# ein Aufrufer. `checkNotUnderMedia` entfällt, weil es `storage.mediaRoot`
# voraussetzt und diese Ablage noch nicht existiert.
{ config, lib, ... }:

let
  cfg = config.medinix;
  storeDir = "/var/lib/medinix/secrets";

  istVersiegelt =
    pfad:
    let
      p = toString pfad;
    in
    p != ""
    && (
      lib.hasSuffix ".encrypted" p
      || lib.hasSuffix ".cred" p
      || lib.hasInfix "/credstore.encrypted/" p
      || lib.hasInfix "/etc/credstore.encrypted/" p
    );

  versiegelt = blob: "${storeDir}/${blob}.encrypted";

  pruefe = name: blob: pfad: {
    assertion = pfad == null || pfad == "" || istVersiegelt pfad;
    message = ''
      [medinix] ${name} ist kein systemd-creds-Blob: ${toString pfad}
      Versiegeln:
        echo -n GEHEIM | sudo systemd-creds encrypt --name=${blob} - ${storeDir}/${blob}.encrypted
      LoadCredentialEncrypted akzeptiert keine Klartextdatei.
    '';
  };

  # Secrets, die nicht in diesem Ordner deklariert sind. `or null` macht die
  # Prüfung sicher, solange die Option noch nicht existiert.
  extern = {
    "jellyfin.adminPasswordFile" = cfg.jellyfin.adminPasswordFile or null;
    "jellyfin.adminPasswordCredential" = cfg.jellyfin.adminPasswordCredential or null;
    "sabnzbd.serverCredentialFile" = cfg.sabnzbd.serverCredentialFile or null;
    "dns.ddns.cloudflareTokenCredential" = cfg.dns.ddns.cloudflareTokenCredential or null;
    "ingress.tls.acmeCredential" = cfg.ingress.tls.acmeCredential or null;
    "vpn.privateKeyCredentialPath" = cfg.vpn.privateKeyCredentialPath or null;
    "maintenance.backup.passwordCredentialPath" = cfg.maintenance.backup.passwordCredentialPath or null;
    "maintenance.backup.offsite.passwordCredentialPath" =
      cfg.maintenance.backup.offsite.passwordCredentialPath or null;
    "maintenance.backup.offsite.rcloneConfigFile" =
      cfg.maintenance.backup.offsite.rcloneConfigFile or null;
  }
  // lib.mapAttrs' (n: v: lib.nameValuePair "host.credentials.${n}" v) (cfg.host.credentials or { });

  # Name der Option → Name des Blobs
  blobs = {
    arrApiKeyFile = "arr-apikey";
    sonarrApiKeyFile = "sonarr-apikey";
    radarrApiKeyFile = "radarr-apikey";
    prowlarrApiKeyFile = "prowlarr-apikey";
    lidarrApiKeyFile = "lidarr-apikey";
    readarrApiKeyFile = "readarr-apikey";
    seerrApiKeyFile = "seerr-apikey";
    sabnzbdApiKeyFile = "sabnzbd-apikey";
    treasureMapsApiKeyFile = "treasuremaps-apikey";
    jellyfinAdminPasswordFile = "jellyfin-admin";
    navidromeOidcFile = "navidrome-oidc";
    seerrEnvFile = "seerr-env";
  };

  vorgaben = lib.mapAttrs (_name: blob: versiegelt blob) blobs;
in
{
  # _0 foundation
  options.medinix.secrets =
    (lib.genAttrs (lib.attrNames blobs) (
      _:
      lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Pfad auf einen versiegelten systemd-creds-Blob (*.encrypted oder *.cred).";
      }
    ))
    // {
      autoGenerate = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Erzeugt Klartextschlüssel. Abgeschaltet: Secrets werden versiegelt.";
      };
    };

  # _2 security
  config.medinix.secrets = lib.mkDefault vorgaben;

  # _7 maintenance
  config.systemd.tmpfiles.rules = [
    "d ${storeDir} 0700 root root -"
  ];

  # _9 guardrails
  config.assertions = [
    {
      assertion = !cfg.secrets.autoGenerate;
      message = "[medinix] secrets.autoGenerate schreibt Klartext. Abgeschaltet.";
    }
    {
      assertion = (cfg.dns.ddns.tokenFile or null) == null;
      message = "[medinix] dns.ddns.tokenFile ist Klartext. Token versiegeln.";
    }
    {
      assertion =
        (cfg.maintenance.backup.passwordFile or "") == ""
        && (cfg.maintenance.backup.offsite.passwordFile or "") == "";
      message = "[medinix] passwordFile ist Klartext. passwordCredentialPath benutzen.";
    }
    {
      assertion =
        !(cfg.maintenance.backup.enable or false)
        || istVersiegelt (cfg.maintenance.backup.passwordCredentialPath or "");
      message = "[medinix] backup.enable braucht passwordCredentialPath als .encrypted/.cred.";
    }
    {
      assertion =
        !(cfg.maintenance.backup.offsite.enable or false)
        || istVersiegelt (cfg.maintenance.backup.offsite.passwordCredentialPath or "");
      message = "[medinix] offsite.enable braucht passwordCredentialPath als .encrypted/.cred.";
    }
  ]
  ++ map (n: pruefe n blobs.${n} (cfg.secrets.${n} or null)) (lib.attrNames blobs)
  ++ lib.mapAttrsToList (n: pfad: pruefe n n pfad) extern;
}

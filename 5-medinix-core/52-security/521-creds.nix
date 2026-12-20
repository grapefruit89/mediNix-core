# ---
# id: "creds"
# kind: module
# num: 521
# title: "Sealed-only systemd-creds contract"
# status: active
# anchors: ["design-by-contract", "least-privilege", "defense-in-depth"]
# upstream: "intern"
# provides: ["creds"]
# ---
{ config, lib, ... }:

let
  cfg = config.medinix;
  creds = import ../lib/creds.nix { inherit lib; };
  inherit (creds) check;
  notMedia = creds.checkNotUnderMedia (cfg.storage.mediaRoot or null);
  sealed = name: "${creds.storeDir}/${name}.encrypted";

  hostCreds = lib.mapAttrsToList (n: p: check "host.credentials.${n}" p) (
    cfg.host.credentials or { }
  );

  namedSecrets = {
    "secrets.arrApiKeyFile" = cfg.secrets.arrApiKeyFile;
    "secrets.sonarrApiKeyFile" = cfg.secrets.sonarrApiKeyFile;
    "secrets.radarrApiKeyFile" = cfg.secrets.radarrApiKeyFile;
    "secrets.prowlarrApiKeyFile" = cfg.secrets.prowlarrApiKeyFile;
    "secrets.lidarrApiKeyFile" = cfg.secrets.lidarrApiKeyFile;
    "secrets.readarrApiKeyFile" = cfg.secrets.readarrApiKeyFile;
    "secrets.seerrApiKeyFile" = cfg.secrets.seerrApiKeyFile;
    "secrets.sabnzbdApiKeyFile" = cfg.secrets.sabnzbdApiKeyFile;
    "secrets.treasureMapsApiKeyFile" = cfg.secrets.treasureMapsApiKeyFile;
    "secrets.jellyfinAdminPasswordFile" = cfg.secrets.jellyfinAdminPasswordFile;
    "secrets.navidromeOidcFile" = cfg.secrets.navidromeOidcFile;
    "secrets.seerrEnvFile" = cfg.secrets.seerrEnvFile;
    "jellyfin.adminPasswordFile" = cfg.jellyfin.adminPasswordFile or null;
    "jellyfin.adminPasswordCredential" = cfg.jellyfin.adminPasswordCredential or null;
    "sabnzbd.serverCredentialFile" = cfg.sabnzbd.serverCredentialFile or null;
    "dns.ddns.cloudflareTokenCredential" = cfg.dns.ddns.cloudflareTokenCredential or null;
    "ingress.tls.acmeCredential" = cfg.ingress.tls.acmeCredential or null;
    "pocketId.encryptionKeyCredential" = cfg.pocketId.encryptionKeyCredential or null;
    "vpn.privateKeyCredentialPath" = cfg.vpn.privateKeyCredentialPath or null;
    "vpn.peer.presharedKeyCredentialPath" = cfg.vpn.peer.presharedKeyCredentialPath or null;
    "maintenance.backup.passwordCredentialPath" = cfg.maintenance.backup.passwordCredentialPath or null;
    "maintenance.backup.offsite.passwordCredentialPath" =
      cfg.maintenance.backup.offsite.passwordCredentialPath or null;
    "maintenance.backup.offsite.rcloneConfigFile" =
      cfg.maintenance.backup.offsite.rcloneConfigFile or null;
    "oauth2Proxy.clientSecretCredential" = cfg.oauth2Proxy.clientSecretCredential or null;
    "oauth2Proxy.cookieSecretCredential" = cfg.oauth2Proxy.cookieSecretCredential or null;
    "network.lanMesh.privateKeyFile" = cfg.network.lanMesh.privateKeyFile or "";
  };

  secretChecks = lib.mapAttrsToList check namedSecrets;
  mediaChecks = lib.mapAttrsToList notMedia namedSecrets;

  lanMeshPeerChecks = lib.concatLists (
    lib.imap0 (
      i: p:
      let
        name = "network.lanMesh.peers[${toString i}].presharedKeyFile";
      in
      [
        (check name p.presharedKeyFile)
        (notMedia name p.presharedKeyFile)
      ]
    ) (cfg.network.lanMesh.peers or [ ])
  );

  # Kein rekursives Durchlaufen von config.medinix: nur die realen
  # systemd-Credentials und die WireGuard-Key-Pfade pruefen.
  parseCredentialPath =
    entry:
    if builtins.isAttrs entry then
      entry.path or ""
    else
      let
        m = builtins.match "([^:]+):(.*)" entry;
      in
      if m == null then entry else builtins.elemAt m 1;

  # Negative Tests bauen absichtlich ungueltige Configs (null-Secrets bei
  # aktiviertem oauth2-proxy/vpn); deren serviceConfig interpoliert null.
  # Die fachlichen Assertions der Module feuern weiterhin; hier nur die
  # valide Konfiguration scannen statt am fremden Fehler zu scheitern.
  unscannableService =
    svc:
    (
      svc == "oauth2-proxy"
      && (cfg.oauth2Proxy.enable or false)
      && (
        (cfg.oauth2Proxy.oidcIssuerUrl or "") == ""
        || (cfg.oauth2Proxy.clientSecretCredential or null) == null
        || (cfg.oauth2Proxy.cookieSecretCredential or null) == null
      )
    )
    || (
      lib.hasPrefix "wireguard-" svc
      && (cfg.vpn.enable or false)
      && !(cfg.vpn.useExistingInterface or false)
      && (cfg.vpn.privateKeyCredentialPath or null) == null
    );

  serviceCredentialChecks = lib.concatLists (
    lib.mapAttrsToList (
      svc: unit:
      if unscannableService svc then
        [ ]
      else
        let
          sc = unit.serviceConfig or { };
          rawEntries = sc.LoadCredentialEncrypted or [ ];
          entries = lib.filter (e: e != null && e != "") (
            if builtins.isList rawEntries then rawEntries else [ rawEntries ]
          );
        in
        lib.concatLists (
          lib.imap0 (
            idx: entry:
            let
              credPath = parseCredentialPath entry;
              name = "systemd.services.${svc}.serviceConfig.LoadCredentialEncrypted[${toString idx}]";
            in
            [
              (check name credPath)
              (notMedia name credPath)
            ]
          ) entries
        )
    ) (config.systemd.services or { })
  );

  mkSecret = path: credentialName: service: {
    inherit credentialName service;
    path = toString path;
  };

  # Least-Privilege-Matrix fuer API-Keys: Credential-Name -> erlaubte Units.
  # Die Assertion unten verhindert, dass eine Unit versehentlich fremde
  # API-Keys geladen bekommt (z. B. Seerr mit dem SABnzbd-Key).
  apiCredentialConsumers = {
    "sonarr-api-key" = [
      "sonarr"
      "mediNix-provision"
      "recyclarr"
      "exportarr-sonarr"
      "overlook"
    ];
    "radarr-api-key" = [
      "radarr"
      "mediNix-provision"
      "recyclarr"
      "exportarr-radarr"
      "overlook"
    ];
    "prowlarr-api-key" = [
      "prowlarr"
      "mediNix-provision"
      "exportarr-prowlarr"
      "overlook"
    ];
    "lidarr-api-key" = [
      "lidarr"
      "exportarr-lidarr"
      "overlook"
    ];
    "readarr-api-key" = [
      "readarr"
      "exportarr-readarr"
      "overlook"
    ];
    "sabnzbd-api-key" = [
      "sabnzbd"
      "mediNix-provision"
      "overlook"
      "exportarr-sabnzbd"
    ];
    "seerr-api-key" = [
      "seerr"
      "overlook"
    ];
    "treasuremaps-apikey" = [
      "mediNix-provision"
    ];
    # Der Provisioner nutzt historisch die Kurzform "<name>-apikey".
    # Beide Schreibweisen sind auf dieselbe Rolle begrenzt.
    "sonarr-apikey" = [
      "mediNix-provision"
      "mediNix-provision-seerr"
    ];
    "radarr-apikey" = [
      "mediNix-provision"
      "mediNix-provision-seerr"
    ];
    "prowlarr-apikey" = [
      "mediNix-provision"
    ];
    "sabnzbd-apikey" = [
      "mediNix-provision"
    ];
    "seerr-apikey" = [
      "mediNix-provision-seerr"
    ];
    "lidarr-apikey" = [
      "mediNix-provision"
    ];
    "readarr-apikey" = [
      "mediNix-provision"
    ];
    "jellyfin-admin-pw" = [
      "jellyfin"
      "mediNix-provision-jellyfin"
      "mediNix-provision-seerr"
    ];
  };

  # Prueft, ob eine Unit ein API-Key-Credential laedt, das nicht in ihrer
  # erlaubten Consumer-Liste steht.
  credentialNameOf =
    entry:
    if builtins.isString entry then
      let
        m = builtins.match "([^:]+):(.*)" entry;
      in
      if m == null then null else builtins.elemAt m 0
    else
      null;

  apiCredentialConsumerChecks = lib.concatLists (
    lib.mapAttrsToList (
      svc: unit:
      if unscannableService svc then
        [ ]
      else
        let
          sc = unit.serviceConfig or { };
          rawEntries = sc.LoadCredentialEncrypted or [ ];
          entries = lib.filter (e: e != null && e != "") (
            if builtins.isList rawEntries then rawEntries else [ rawEntries ]
          );
        in
        lib.concatLists (
          lib.map (
            entry:
            let
              credName = credentialNameOf entry;
              isApiCred =
                credName != null
                && (
                  apiCredentialConsumers ? ${credName}
                  || lib.hasInfix "api-key" credName
                  || lib.hasSuffix "-apikey" credName
                );
              allowed = lib.optionals (
                isApiCred && apiCredentialConsumers ? ${credName}
              ) apiCredentialConsumers.${credName};
              forbidden = isApiCred && (!(apiCredentialConsumers ? ${credName}) || !(lib.elem svc allowed));
            in
            lib.optional forbidden {
              assertion = false;
              message =
                if !(apiCredentialConsumers ? ${credName}) then
                  "[mediNix/521] Least-Privilege verletzt: API-Credential '${credName}' in systemd.services.${svc} ist nicht in apiCredentialConsumers deklariert."
                else
                  "[mediNix/521] Least-Privilege verletzt: systemd.services.${svc} laedt nicht erlaubtes API-Credential '${credName}'. Erlaubte Units: ${lib.concatStringsSep ", " allowed}.";
            }
          ) entries
        )
    ) (config.systemd.services or { })
  );

  arrNames = [
    "sonarr"
    "radarr"
    "prowlarr"
    "lidarr"
    "readarr"
  ];
  arrRequired = lib.listToAttrs (
    lib.concatMap (
      name:
      let
        enabled = cfg.${name}.enable or false;
        apiKeyFile = cfg.secrets."${name}ApiKeyFile" or null;
      in
      lib.optionals (enabled && apiKeyFile != null) [
        (lib.nameValuePair "${name}-api-key" (mkSecret apiKeyFile "${name}-api-key" "${name}.service"))
      ]
    ) arrNames
  );

  jellyfinAdminCred =
    if (cfg.jellyfin.adminPasswordFile or null) != null then
      cfg.jellyfin.adminPasswordFile
    else
      cfg.jellyfin.adminPasswordCredential or null;

  sabnzbdServerCred = cfg.sabnzbd.serverCredentialFile or null;
  sabnzbdApiKey = cfg.secrets.sabnzbdApiKeyFile or null;

  vpnIf = cfg.vpn.interfaceName or (cfg.vpn.interface or "wg0");
  vpnCred = cfg.vpn.privateKeyCredentialPath or null;
  vpnPskCred = cfg.vpn.peer.presharedKeyCredentialPath or null;

  ddnsEnabled = cfg.dns.ddns.enable or false;
  ddnsCred = cfg.dns.ddns.cloudflareTokenCredential or null;
  ddnsWanIp = cfg.dns.ddns.wanIp or { };
  ddnsSpeedportCred = ddnsWanIp.speedportPasswordCredential or null;

  acmeHost = cfg.ingress.tls.acmeHost or null;
  acmeCred = cfg.ingress.tls.acmeCredential or null;

  bkp = cfg.maintenance.backup or { };
  bkpOffsite = bkp.offsite or { };
  bkpEnabled = bkp.enable or false;
  bkpCred = bkp.passwordCredentialPath or null;
  bkpOffsiteEnabled = bkpOffsite.enable or false;
  bkpOffsiteCred = bkpOffsite.passwordCredentialPath or null;
  bkpOffsiteRclone = bkpOffsite.rcloneConfigFile or null;

  required =
    { }
    // lib.optionalAttrs ((cfg.jellyfin.enable or false) && jellyfinAdminCred != null) {
      "jellyfin-admin-pw" = mkSecret jellyfinAdminCred "jellyfin-admin-pw" "jellyfin.service";
    }
    // arrRequired
    // lib.optionalAttrs ((cfg.sabnzbd.enable or false) && sabnzbdServerCred != null) {
      "sabnzbd-server-credential" = mkSecret sabnzbdServerCred "mediNix-sabnzbd-server" "sabnzbd.service";
    }
    // lib.optionalAttrs ((cfg.sabnzbd.enable or false) && sabnzbdApiKey != null) {
      "sabnzbd-api-key" = mkSecret sabnzbdApiKey "sabnzbd-api-key" "sabnzbd.service";
    }
    //
      lib.optionalAttrs
        ((cfg.vpn.enable or false) && !(cfg.vpn.useExistingInterface or false) && vpnCred != null)
        {
          "vpn-wg-private-key" = mkSecret vpnCred "wg-private-key" "wireguard-${vpnIf}.service";
        }
    //
      lib.optionalAttrs
        ((cfg.vpn.enable or false) && !(cfg.vpn.useExistingInterface or false) && vpnPskCred != null)
        {
          "vpn-wg-preshared-key" = mkSecret vpnPskCred "wg-preshared-key" "wireguard-${vpnIf}.service";
        }
    // lib.optionalAttrs (ddnsEnabled && ddnsCred != null) {
      "ddns-cf-token" = mkSecret ddnsCred "cf-ddns-token" "cloudflare-ddns.service";
    }
    //
      lib.optionalAttrs
        (ddnsEnabled && (ddnsWanIp.provider or "") == "speedport" && ddnsSpeedportCred != null)
        {
          "ddns-speedport-password" =
            mkSecret ddnsSpeedportCred "speedport-password"
              "cloudflare-ddns.service";
        }
    // lib.optionalAttrs ((cfg.ingress.enable or false) && acmeHost != null && acmeCred != null) {
      "acme-cf-token" = mkSecret acmeCred "cf-token" "acme-${acmeHost}.service";
    }
    //
      lib.optionalAttrs
        ((cfg.pocketId.enable or false) && (cfg.pocketId.encryptionKeyCredential or null) != null)
        {
          "pocket-id-encryption-key" =
            mkSecret cfg.pocketId.encryptionKeyCredential "encryption-key"
              "pocket-id.service";
        }
    // lib.optionalAttrs (bkpEnabled && bkpCred != null) {
      "backup-restic-password" = mkSecret bkpCred "restic-password" "restic-backups-mediNix.service";
    }
    // lib.optionalAttrs (bkpEnabled && bkpOffsiteEnabled && bkpOffsiteCred != null) {
      "backup-offsite-restic-password" =
        mkSecret bkpOffsiteCred "restic-password-offsite"
          "mediNix-backup-offsite-copy.service";
    }
    // lib.optionalAttrs (bkpEnabled && bkpOffsiteEnabled && bkpOffsiteRclone != null) {
      "backup-offsite-rclone-conf" =
        mkSecret bkpOffsiteRclone "rclone.conf"
          "mediNix-backup-offsite-copy.service";
    }
    //
      lib.optionalAttrs
        ((cfg.oauth2Proxy.enable or false) && (cfg.oauth2Proxy.clientSecretCredential or null) != null)
        {
          "oauth2-proxy-client-secret" =
            mkSecret cfg.oauth2Proxy.clientSecretCredential "client-secret"
              "oauth2-proxy.service";
        }
    //
      lib.optionalAttrs
        ((cfg.oauth2Proxy.enable or false) && (cfg.oauth2Proxy.cookieSecretCredential or null) != null)
        {
          "oauth2-proxy-cookie-secret" =
            mkSecret cfg.oauth2Proxy.cookieSecretCredential "cookie-secret"
              "oauth2-proxy.service";
        }
    //
      lib.optionalAttrs
        ((cfg.network.lanMesh.enable or false) && (cfg.network.lanMesh.privateKeyFile or "") != "")
        {
          "lanmesh-wg-private-key" =
            mkSecret cfg.network.lanMesh.privateKeyFile "wg-private-key"
              "wireguard-${cfg.network.lanMesh.interface or "wg-lan"}.service";
        };
in
{
  options.medinix.secrets.required = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          path = lib.mkOption { type = lib.types.str; };
          credentialName = lib.mkOption { type = lib.types.str; };
          service = lib.mkOption { type = lib.types.str; };
        };
      }
    );
    default = { };
    description = ''
      Dynamically derived list of sealed systemd credentials required by the
      services enabled on this host. Empty when medinix is disabled.
    '';
  };

  config = lib.mkIf cfg.enable {
    medinix.secrets = {
      inherit required;
      secretsDir = lib.mkDefault creds.storeDir;
      arrApiKeyFile = lib.mkDefault (sealed "arr-apikey");
      sonarrApiKeyFile = lib.mkDefault (sealed "sonarr-apikey");
      radarrApiKeyFile = lib.mkDefault (sealed "radarr-apikey");
      prowlarrApiKeyFile = lib.mkDefault (sealed "prowlarr-apikey");
      lidarrApiKeyFile = lib.mkDefault (sealed "lidarr-apikey");
      readarrApiKeyFile = lib.mkDefault (sealed "readarr-apikey");
      seerrApiKeyFile = lib.mkDefault (sealed "seerr-apikey");
      sabnzbdApiKeyFile = lib.mkDefault (sealed "sabnzbd-apikey");
      treasureMapsApiKeyFile = lib.mkDefault (sealed "treasuremaps-apikey");
      jellyfinAdminPasswordFile = lib.mkDefault (sealed "jellyfin-admin");
      navidromeOidcFile = lib.mkDefault (sealed "navidrome-oidc");
      seerrEnvFile = lib.mkDefault (sealed "seerr-env");
      autoGenerate = lib.mkDefault false;
    };

    assertions =
      secretChecks
      ++ mediaChecks
      ++ hostCreds
      ++ lanMeshPeerChecks
      ++ serviceCredentialChecks
      ++ apiCredentialConsumerChecks
      ++ [
        (notMedia "secrets.secretsDir" cfg.secrets.secretsDir)
        {
          assertion = !(cfg.secrets.autoGenerate or false);
          message = ''
            [mediNix] secrets.autoGenerate writes plaintext keys. Off.
            Use nix run .#secrets (lib.mkHostTooling) and LoadCredentialEncrypted.
          '';
        }
        {
          assertion = (cfg.dns.ddns.tokenFile or null) == null;
          message = ''
            [mediNix] dns.ddns.tokenFile is rejected.
            Seal the Cloudflare token and set acmeCredential or cloudflareTokenCredential.
          '';
        }
        {
          assertion =
            !cfg.maintenance.backup.enable
            || (
              cfg.maintenance.backup.passwordCredentialPath != null
              && creds.isSealedPath cfg.maintenance.backup.passwordCredentialPath
            );
          message = ''
            [mediNix] backup.enable needs passwordCredentialPath as a .encrypted/.cred blob.
            passwordFile is plaintext and is not accepted.
          '';
        }
        {
          assertion =
            !(cfg.maintenance.backup.offsite.enable or false)
            || (
              (cfg.maintenance.backup.offsite.passwordCredentialPath or null) != null
              && creds.isSealedPath cfg.maintenance.backup.offsite.passwordCredentialPath
            );
          message = ''
            [mediNix] offsite.enable needs offsite.passwordCredentialPath as a sealed blob.
          '';
        }
        {
          assertion =
            (cfg.maintenance.backup.passwordFile or "") == ""
            && (cfg.maintenance.backup.offsite.passwordFile or "") == "";
          message = ''
            [mediNix] backup passwordFile paths are rejected. Use passwordCredentialPath.
          '';
        }
      ];
  };
}

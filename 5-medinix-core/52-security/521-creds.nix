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
    "jellyfin.adminPasswordFile" = cfg.jellyfin.adminPasswordFile or null;
    "jellyfin.adminPasswordCredential" = cfg.jellyfin.adminPasswordCredential or null;
    "sabnzbd.serverCredentialFile" = cfg.sabnzbd.serverCredentialFile or null;
    "dns.ddns.cloudflareTokenCredential" = cfg.dns.ddns.cloudflareTokenCredential or null;
    "dns.ddns.wanIp.speedportPasswordCredential" =
      (cfg.dns.ddns.wanIp or { }).speedportPasswordCredential or null;
    "readmeabook.databaseUrlCredential" = (cfg.readmeabook or { }).databaseUrlCredential or null;
    "readmeabook.configEncryptionKeyCredential" =
      (cfg.readmeabook or { }).configEncryptionKeyCredential or null;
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
    "gatus.storageHealth.tokenCredential" = cfg.gatus.storageHealth.tokenCredential or null;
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

  # #115: Nur mediNix-eigene Units (Manifest + Factory) pruefen; Upstream-
  # NixOS-Units (z. B. systemd-tmpfiles-resetup mit ImportCredential) sind
  # nicht Teil des mediNix-Credential-Vertrags.
  isMediNixUnit =
    svc:
    lib.hasAttr svc (config.medinix.manifest or { })
    || lib.hasAttr svc (config.medinix.factoryUnits or { });

  forbiddenCredentialSettingChecks = lib.concatLists (
    lib.mapAttrsToList (
      svc: unit:
      if unscannableService svc || !(isMediNixUnit svc) then
        [ ]
      else
        let
          sc = unit.serviceConfig or { };
          entriesOf =
            raw: lib.filter (e: e != null && e != "") (if builtins.isList raw then raw else [ raw ]);
          hasSetCredential = entriesOf (sc.SetCredential or [ ]) != [ ];
          hasSetCredentialEncrypted = entriesOf (sc.SetCredentialEncrypted or [ ]) != [ ];
          # #115: Klartext-Wege ebenfalls verbieten. Einzige Ausnahme ist
          # ein oeffentliches TLS-Zertifikat (kein Secret) in 580.
          plainCredentialNames = map (
            e:
            let
              m = if builtins.isString e then builtins.match "([^:]+):(.*)" e else null;
            in
            if m == null then "" else builtins.elemAt m 0
          ) (entriesOf (sc.LoadCredential or [ ]));
          forbiddenPlainCredentials = lib.filter (
            n: n != "medinix-collector-tls-cert" && !(cfg.security.allowPlainCredentialFiles or false)
          ) plainCredentialNames;
          hasImportCredential = entriesOf (sc.ImportCredential or [ ]) != [ ];
        in
        lib.optional hasSetCredential {
          assertion = false;
          message = "[mediNix/521] SetCredential ist verboten: systemd.services.${svc} legt Klartext-Credentials in Unit/D-Bus offen. Nutze LoadCredentialEncrypted mit sealed Blob.";
        }
        ++ lib.optional hasSetCredentialEncrypted {
          assertion = false;
          message = "[mediNix/521] SetCredentialEncrypted ist verboten: systemd.services.${svc} bettet verschluesselten Ciphertext in die Unit ein; nutze LoadCredentialEncrypted aus einem sealed Blob.";
        }
        ++ lib.optional (forbiddenPlainCredentials != [ ]) {
          assertion = false;
          message = "[mediNix/521] LoadCredential (Klartext) ist verboten: systemd.services.${svc} laedt ${lib.concatStringsSep ", " forbiddenPlainCredentials} unversiegelt. Nutze LoadCredentialEncrypted mit sealed Blob (Ausnahme nur oeffentliches Cert medinix-collector-tls-cert).";
        }
        ++ lib.optional hasImportCredential {
          assertion = false;
          message = "[mediNix/521] ImportCredential ist verboten: systemd.services.${svc} importiert Credentials ausserhalb des sealed-only Vertrags (ADR-52).";
        }
    ) (config.systemd.services or { })
  );

  # Plain-credential inventory (#236): every LoadCredential entry on a
  # mediNix unit, as "unit:credential". This is the transition inventory
  # for allowPlainCredentialFiles — what still has to be sealed before the
  # deadline. Names only, never values or paths with secret content.
  plainCredentialInventory = lib.concatLists (
    lib.mapAttrsToList (
      svc: unit:
      if unscannableService svc || !(isMediNixUnit svc) then
        [ ]
      else
        let
          sc = unit.serviceConfig or { };
          raw = sc.LoadCredential or [ ];
          entries = lib.filter (e: e != null && e != "") (if builtins.isList raw then raw else [ raw ]);
        in
        map (
          e:
          let
            m = if builtins.isString e then builtins.match "([^:]+):(.*)" e else null;
          in
          "${svc}:${if m == null then "?" else builtins.elemAt m 0}"
        ) entries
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
    //
      lib.optionalAttrs
        (
          ((cfg.navidrome or { }).enable or false)
          && ((cfg.navidrome or { }).adminPasswordCredential or null) != null
        )
        {
          "navidrome-admin-pw" =
            mkSecret cfg.navidrome.adminPasswordCredential "nd-admin-pw"
              "navidrome.service";
        }
    //
      lib.optionalAttrs
        (((cfg.seerr or { }).enable or false) && (cfg.secrets.seerrApiKeyFile or null) != null)
        {
          "seerr-api-key" = mkSecret cfg.secrets.seerrApiKeyFile "seerr-api-key" "seerr.service";
        }
    //
      lib.optionalAttrs
        (((cfg.prowlarr or { }).enable or false) && (cfg.secrets.treasureMapsApiKeyFile or null) != null)
        {
          "treasuremaps-apikey" =
            mkSecret cfg.secrets.treasureMapsApiKeyFile "treasuremaps-apikey"
              "mediNix-provision.service";
        }
    //
      lib.optionalAttrs
        (
          ((cfg.readmeabook or { }).enable or false)
          && ((cfg.readmeabook or { }).databaseUrlCredential or null) != null
        )
        {
          "readmeabook-database-url" =
            mkSecret cfg.readmeabook.databaseUrlCredential "readmeabook-database-url"
              "readmeabook.service";
        }
    //
      lib.optionalAttrs
        (
          ((cfg.readmeabook or { }).enable or false)
          && ((cfg.readmeabook or { }).configEncryptionKeyCredential or null) != null
        )
        {
          "readmeabook-config-encryption-key" =
            mkSecret cfg.readmeabook.configEncryptionKeyCredential "readmeabook-config-encryption-key"
              "readmeabook.service";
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
        ((cfg.gatus.enable or false) && (cfg.gatus.storageHealth.tokenCredential or null) != null)
        {
          "gatus-storage-token" =
            mkSecret cfg.gatus.storageHealth.tokenCredential "gatus-storage-token"
              "gatus.service";
        }
    //
      lib.optionalAttrs
        ((cfg.network.lanMesh.enable or false) && (cfg.network.lanMesh.privateKeyFile or "") != "")
        {
          "lanmesh-wg-private-key" =
            mkSecret cfg.network.lanMesh.privateKeyFile "wg-private-key"
              "wireguard-${cfg.network.lanMesh.interface or "wg-lan"}.service";
        }
    // lib.listToAttrs (
      lib.concatLists (
        lib.imap0 (
          i: p:
          lib.optional (p.presharedKeyFile != null) (
            lib.nameValuePair "lanmesh-wg-preshared-key-${toString i}" (
              mkSecret p.presharedKeyFile "wg-preshared-key-${toString i}"
                "wireguard-${cfg.network.lanMesh.interface or "wg-lan"}.service"
            )
          )
        ) (cfg.network.lanMesh.peers or [ ])
      )
    );

  # Vollstaendiger Slot-Katalog fuer Inventar/Rotation: alle bekannten
  # systemd-Credentials, auch optionale oder noch nicht aktivierte Dienste.
  # Aktive Host-Optionen ueberschreiben den kanonischen Default via `// required`.
  catalogBase = {
    "arr-api-key" = mkSecret (sealed "arr-apikey") "arr-api-key" "mediNix-provision.service";
    "sonarr-api-key" = mkSecret (sealed "sonarr-apikey") "sonarr-api-key" "sonarr.service";
    "radarr-api-key" = mkSecret (sealed "radarr-apikey") "radarr-api-key" "radarr.service";
    "prowlarr-api-key" = mkSecret (sealed "prowlarr-apikey") "prowlarr-api-key" "prowlarr.service";
    "lidarr-api-key" = mkSecret (sealed "lidarr-apikey") "lidarr-api-key" "lidarr.service";
    "readarr-api-key" = mkSecret (sealed "readarr-apikey") "readarr-api-key" "readarr.service";
    "seerr-api-key" = mkSecret (sealed "seerr-apikey") "seerr-api-key" "seerr.service";
    "sabnzbd-api-key" = mkSecret (sealed "sabnzbd-apikey") "sabnzbd-api-key" "sabnzbd.service";
    "treasuremaps-apikey" =
      mkSecret (sealed "treasuremaps-apikey") "treasuremaps-apikey"
        "mediNix-provision.service";
    "jellyfin-admin-pw" = mkSecret (sealed "jellyfin-admin") "jellyfin-admin-pw" "jellyfin.service";
    "navidrome-admin-pw" = mkSecret (sealed "navidrome-admin") "nd-admin-pw" "navidrome.service";
    "sabnzbd-server-credential" =
      mkSecret (sealed "sabnzbd-server") "mediNix-sabnzbd-server"
        "sabnzbd.service";
    "vpn-wg-private-key" = mkSecret (sealed "wg-key") "wg-private-key" "wireguard-${vpnIf}.service";
    "vpn-wg-preshared-key" = mkSecret (sealed "wg-psk") "wg-preshared-key" "wireguard-${vpnIf}.service";
    "lanmesh-wg-private-key" =
      mkSecret (sealed "wg-lan-key") "wg-private-key"
        "wireguard-wg-lan.service";
    "lanmesh-wg-preshared-key" =
      mkSecret (sealed "wg-lan-psk") "wg-preshared-key-0"
        "wireguard-wg-lan.service";
    "ddns-cf-token" = mkSecret (sealed "cf-ddns-token") "cf-ddns-token" "cloudflare-ddns.service";
    "ddns-speedport-password" =
      mkSecret (sealed "speedport-password") "speedport-password"
        "cloudflare-ddns.service";
    "acme-cf-token" =
      mkSecret (sealed "cf-token") "cf-token"
        "acme-${if acmeHost != null then acmeHost else "host"}.service";
    "pocket-id-encryption-key" =
      mkSecret (sealed "encryption-key") "encryption-key"
        "pocket-id.service";
    "oauth2-proxy-client-secret" =
      mkSecret (sealed "oauth2-client-secret") "client-secret"
        "oauth2-proxy.service";
    "oauth2-proxy-cookie-secret" =
      mkSecret (sealed "oauth2-cookie-secret") "cookie-secret"
        "oauth2-proxy.service";
    "backup-restic-password" =
      mkSecret (sealed "restic-password") "restic-password"
        "restic-backups-mediNix.service";
    "backup-offsite-restic-password" =
      mkSecret (sealed "restic-password-offsite") "restic-password-offsite"
        "mediNix-backup-offsite-copy.service";
    "backup-offsite-rclone-conf" =
      mkSecret (sealed "rclone.conf") "rclone.conf"
        "mediNix-backup-offsite-copy.service";
    "readmeabook-database-url" =
      mkSecret (sealed "readmeabook-db") "readmeabook-database-url"
        "readmeabook.service";
    "readmeabook-config-encryption-key" =
      mkSecret (sealed "readmeabook-config-key") "readmeabook-config-encryption-key"
        "readmeabook.service";
    "overlook-beszel" = mkSecret (sealed "overlook-beszel") "overlook-beszel" "overlook.service";
    "overlook-homeassistant" =
      mkSecret (sealed "overlook-homeassistant") "overlook-homeassistant"
        "overlook.service";
    "overlook-github" = mkSecret (sealed "overlook-github") "overlook-github" "overlook.service";
    "medinix-collector-tls-key" =
      mkSecret "/var/lib/medinix/secrets/medinix-collector-tls-key.encrypted" "medinix-collector-tls-key"
        "victorialogs.service";
    "wireless-env" = mkSecret (sealed "wireless.env") "wireless-env" "wpa_supplicant.service";
    "navidrome-oidc" = mkSecret (sealed "navidrome-oidc") "navidrome-oidc" "navidrome.service";
    # #252: Gatus storage-health push token. Consumers are gatus.service
    # (environment expansion in the generated config) and
    # mediNix-storage-health.service (curl --config - on stdin); the
    # catalog service names the primary consumer. Like every catalogBase
    # entry this is inventory/rotation only and does not require the file
    # to exist; enforcement is the conditional `required` entry above,
    # active only when storageHealth.tokenCredential is set.
    "gatus-storage-token" =
      mkSecret (sealed "gatus-storage-token") "gatus-storage-token"
        "gatus.service";
    # CrowdSec plain-file transition slots (#236): root-only files loaded
    # via LoadCredential until TPM2/systemd-creds sealing (#34, #61).
    # LAPI credentials and the bouncer key are generated on the host and
    # belong to the rotation inventory (#235).
    "crowdsec-capi" =
      mkSecret "/var/lib/medinix/secrets/crowdsec-capi.yaml" "capiCredentials"
        "crowdsec.service";
    "crowdsec-lapi" =
      mkSecret "/var/lib/crowdsec/data/local_api_credentials.yaml" "local-api-credentials"
        "crowdsec.service";
    "crowdsec-bouncer-key" =
      mkSecret "/var/lib/crowdsec-firewall-bouncer-register/api-key.cred" "api-key"
        "crowdsec-firewall-bouncer.service";

  };
  catalog = catalogBase // required;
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

  options.medinix.secrets.catalog = lib.mkOption {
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
      Vollständiger Slot-Katalog aller bekannten systemd-Credentials
      (Inventar-/Rotationsbasis), unabhängig davon, ob der Dienst auf diesem
      Host aktiviert ist. Aktive Einträge aus `secrets.required` überschreiben
      die kanonischen Default-Pfade.
    '';
  };

  options.medinix.security.allowPlainCredentialFiles = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Transition only (#236): allow mediNix units to load LoadCredential
      (plaintext) from root-only secret files (0600 in a root:0700
      directory). The default stays sealed-only; the end state remains
      TPM2/systemd-creds encryption (#34, #61). Requires
      allowPlainCredentialFilesUntil; the affected units/credentials are
      listed in medinix.security.plainCredentialInventory.
    '';
  };

  options.medinix.security.allowPlainCredentialFilesUntil = lib.mkOption {
    type = lib.types.str;
    default = "";
    example = "2027-03-31";
    description = ''
      Deadline (YYYY-MM-DD) for the plain-credential transition (#236).
      Required when allowPlainCredentialFiles is true; without it the
      transition would silently become the end state. Pure eval has no
      clock, so expiry is enforced at runtime (516 secrets audit) and the
      deadline is surfaced in a warning with the inventory. End state:
      TPM2/systemd-creds (#34, #61).
    '';
  };

  options.medinix.security.plainCredentialInventory = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    internal = true;
    description = ''
      Derived inventory of plain LoadCredential entries on mediNix units
      ("unit:credential", names only) for the #236 transition deadline.
    '';
  };

  config = lib.mkIf cfg.enable {
    medinix.security.plainCredentialInventory = plainCredentialInventory;

    warnings = lib.optional (cfg.security.allowPlainCredentialFiles or false) ''
      [mediNix/521] allowPlainCredentialFiles is ON (transition, #236) until ${cfg.security.allowPlainCredentialFilesUntil}.
      Plain LoadCredential inventory: ${lib.concatStringsSep ", " plainCredentialInventory}
      Seal these with TPM2/systemd-creds (#34, #61) before the deadline; do not let the transition become the end state.
    '';

    medinix.secrets = {
      inherit required catalog;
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
      autoGenerate = lib.mkDefault false;
    };

    assertions =
      secretChecks
      ++ mediaChecks
      ++ hostCreds
      ++ lanMeshPeerChecks
      ++ serviceCredentialChecks
      ++ forbiddenCredentialSettingChecks
      ++ apiCredentialConsumerChecks
      ++ [
        (notMedia "secrets.secretsDir" cfg.secrets.secretsDir)
        {
          assertion =
            !(cfg.security.allowPlainCredentialFiles or false)
            || (
              let
                d = cfg.security.allowPlainCredentialFilesUntil or "";
                m = builtins.match "([0-9]{4})-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])" d;
              in
              if m == null then
                false
              else
                let
                  digit = {
                    "0" = 0;
                    "1" = 1;
                    "2" = 2;
                    "3" = 3;
                    "4" = 4;
                    "5" = 5;
                    "6" = 6;
                    "7" = 7;
                    "8" = 8;
                    "9" = 9;
                  };
                  toDec = s: lib.foldl' (a: c: a * 10 + digit.${c}) 0 (lib.stringToCharacters s);
                  y = toDec (builtins.elemAt m 0);
                  mo = toDec (builtins.elemAt m 1);
                  da = toDec (builtins.elemAt m 2);
                  mod = a: b: a - (a / b) * b;
                  leap = (mod y 4 == 0 && mod y 100 != 0) || mod y 400 == 0;
                  maxDay =
                    if mo == 2 then
                      (if leap then 29 else 28)
                    else if
                      builtins.elem mo [
                        4
                        6
                        9
                        11
                      ]
                    then
                      30
                    else
                      31;
                in
                da <= maxDay
            );
          message = ''
            [mediNix/521] allowPlainCredentialFiles = true requires
            allowPlainCredentialFilesUntil = "YYYY-MM-DD" (#236): the
            plain-file transition needs a deadline, an inventory
            (medinix.security.plainCredentialInventory) and the TPM2/
            systemd-creds end state (#34, #61). Set a deliberate date or
            seal the credentials and turn the transition off.
          '';
        }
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
          assertion = ((cfg.dns.ddns.wanIp or { }).speedportPasswordFile or null) == null;
          message = ''
            [mediNix] dns.ddns.wanIp.speedportPasswordFile is rejected (plaintext fallback).
            Seal the Speedport password and set speedportPasswordCredential.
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

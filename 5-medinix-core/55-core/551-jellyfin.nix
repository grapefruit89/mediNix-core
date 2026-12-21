# ---
# id: "jellyfin"
# kind: module
# num: 551
# title: "Jellyfin — Media Playback"
# status: active
# anchors: ["least-privilege", "separation-of-concerns"]
# upstream: "github:jellyfin/jellyfin"
# changelog: "https://github.com/jellyfin/jellyfin/releases"
# version_source: "nixpkgs"
# provides: ["jellyfin"]
# package: "jellyfin"
# ---
# AUTH-KETTE (ADR-51): OIDC-Plugin (SSO-Auth) gegen Pocket ID — Stufe 2.
# accessGroup = "stream" ist nur Routing (kein Caddy-forward_auth); 518 tiles it.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix.jellyfin;
  svc = config.medinix;
  meta = config.medinix.manifest.jellyfin;

  # Kanonisch aus dem Manifest abgeleitet:
  inherit (meta)
    port
    stateDir
    uid
    ip
    ;
  gid = (import ../lib/framework.nix { inherit lib; }).sharedGid;
  package = if cfg.package != null then cfg.package else pkgs.jellyfin;
  creds = import ../lib/creds.nix { inherit lib; };
  metadataDir = "${svc.storage.metadataDir}/jellyfin";
  profiles = import ../50-foundation/503-policies.nix { inherit lib; };
  # dotnet-gpu bringt die allgemeine Internet-Freigabe mit. Jellyfin bindet
  # ausschliesslich an seine Loopback-Adresse; die IP-Felder deshalb vor dem
  # Merge entfernen und unten exakt setzen (Listen wuerden sonst addieren).
  jellyfinProfile = lib.removeAttrs profiles.dotnet-gpu [
    "IPAddressDeny"
    "IPAddressAllow"
  ];
  memoryPolicy = import ../50-foundation/503-policies.nix { inherit lib config; };
  adminCred =
    if cfg.adminPasswordFile != null then
      cfg.adminPasswordFile
    else if cfg.adminPasswordCredential != null then
      cfg.adminPasswordCredential
    else
      null;

  jellyfinUrl =
    if svc.domain != null then "https://jellyfin.${svc.domain}" else "http://jellyfin.lan";
  jellyfinMetadataDir = "${metadataDir}/metadata";

  gpuLib = import ../lib/gpu.nix { inherit lib pkgs; };
  # "auto" = verbaute GPU erkennen. Zwei Schichten, klar getrennt:
  #   (B) Eval (lib/gpu.nix `detect`): die HOST-DEKLARATION entscheidet —
  #       `services.xserver.videoDrivers`, `hardware.nvidia.*` und
  #       `hardware.graphics.extraPackages` ergeben genau einen von fuenf
  #       Zustaenden. Kein /sys, kein lspci (Korridor verbietet Impurity).
  #       Den NVIDIA-Treiber kann kein Modul selbst aktivieren — er ist
  #       Kernelmodul + unfree, also Host-Sache.
  #   (A) Laufzeit: `preStart` verifiziert die Vendor-ID aus /sys/class/drm,
  #       aber nur wenn die Eval-Erkennung Beschleunigung versprochen hat —
  #       so kann eine falsch deklarierte GPU laut scheitern statt still die
  #       CPU zu nehmen.
  hostGpu = gpuLib.detect config;
  accelResolved =
    if svc.hardware.accel == "auto" then hostGpu else gpuLib.normalize svc.hardware.accel;
  gpuConfig = gpuLib.resolve accelResolved;
  hwAccel = accelResolved != "none";
  hwEncoder = gpuConfig.hwaccel;
  # Eingebaute GPU automatisch: ohne explizite Angabe das berechnete Render-Device.
  renderDevice =
    if svc.hardware.renderDevice != null then
      svc.hardware.renderDevice
    else if gpuConfig.renderDevice != "" then
      gpuConfig.renderDevice
    else
      null;
  deviceAllows =
    if svc.hardware.renderDevice != null then
      [ "${svc.hardware.renderDevice} rwm" ]
    else
      map (d: "${d} rwm") gpuConfig.devices;
  trickplayHwAccel = if hwAccel then "true" else "false";

  systemXmlSeed = pkgs.writeText "jellyfin-system.xml" (
    builtins.replaceStrings
      [ "@METADATA_DIR@" "@LOCALE_LANG@" "@LOCALE_CC@" "@LOCALE_UI@" "@TRICKPLAY_HW_ACCEL@" ]
      [ jellyfinMetadataDir "de" "DE" "de-DE" trickplayHwAccel ]
      (builtins.readFile ./data/jellyfin-system.xml)
  );

  networkXmlSeed = pkgs.writeText "jellyfin-network.xml" (
    builtins.replaceStrings
      [ "@JELLYFIN_PORT@" "@JELLYFIN_IP@" "@JELLYFIN_URL@" ]
      [
        (toString port)
        ip
        jellyfinUrl
      ]
      (builtins.readFile ./data/jellyfin-network.xml)
  );

  brandingXmlSeed = ./data/jellyfin-branding.xml;

  # Echter Transcode-Mechanismus: Jellyfin liest den Pfad aus config/encoding.xml
  # (TranscodingTempPath) — nicht aus einer Env-Variable.
  encodingXmlSeed = pkgs.writeText "jellyfin-encoding.xml" (
    builtins.replaceStrings
      [ "@TRANSCODE_DIR@" "@VAAPI_DEVICE@" ]
      [
        "/transcode"
        (if renderDevice != null then renderDevice else "")
      ]
      (builtins.readFile ./data/jellyfin-encoding.xml)
  );

  ssoPlugin = pkgs.fetchzip {
    url = "https://github.com/K0lin/jellyfin-plugin-sso/releases/download/v5.1.1/sso-authentication_5.1.1.zip";
    hash = "sha256-QYzyg8pJvsLvmJbgOujhms7vY7BmLlqgcndxqNGyJcI=";
    stripRoot = false;
  };

  ssoXmlSeed = pkgs.writeText "jellyfin-sso-auth.xml" (
    builtins.replaceStrings
      [
        "@OID_ENDPOINT@"
        "@OID_CLIENT_ID@"
        "@ADMIN_ROLE@"
        "@USER_ROLE@"
      ]
      [
        cfg.sso.oidcEndpoint
        cfg.sso.clientId
        cfg.sso.adminRole
        cfg.sso.userRole
      ]
      (builtins.readFile ./data/jellyfin-sso-auth.xml)
  );
in
{
  options.medinix.jellyfin = {
    enable = lib.mkEnableOption "Jellyfin Media Server";

    sso = {
      enable = lib.mkEnableOption "k0lin SSO-Auth OIDC Plugin fuer Jellyfin (Pocket-ID Integration)";

      oidcEndpoint = lib.mkOption {
        type = lib.types.str;
        default =
          if svc.domain != null then
            "https://pocketid.${svc.domain}/.well-known/openid-configuration"
          else
            "http://pocketid.lan/.well-known/openid-configuration";
        description = "OpenID Connect Discovery Endpoint (z.B. Pocket-ID).";
      };

      clientId = lib.mkOption {
        type = lib.types.str;
        default = "jellyfin";
        description = "OIDC Client-ID.";
      };

      adminRole = lib.mkOption {
        type = lib.types.str;
        default = "jellyfin_admins";
        description = "OIDC Group/Role Claim fuer Jellyfin Administratoren.";
      };

      userRole = lib.mkOption {
        type = lib.types.str;
        default = "jellyfin_users";
        description = "OIDC Group/Role Claim fuer Standard Jellyfin Benutzer.";
      };
    };

    package = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      defaultText = lib.literalExpression "null";
      description = ''
        Optionales Paket-Override für jellyfin.
        null = NixOS-Modul-Default aus nixpkgs.
      '';
    };

    adminPasswordFile = lib.mkOption {
      type = lib.types.nullOr (lib.types.either lib.types.path lib.types.str);
      default = null;
      description = ''
        Pfad zur verschlüsselten Admin-Passwort-Datei (systemd-creds encrypt).
        ADR-5510: Jellyfin speichert First-Run-Status in DB (nicht Config) — Passwort
        MUSS vor dem ersten Start da sein (LoadCredentialEncrypted). Ohne: Web-UI blockiert.
      '';
    };

    adminPasswordCredential = lib.mkOption {
      type = lib.types.nullOr (lib.types.either lib.types.path lib.types.str);
      default = null;
      description = ''
        Pfad zur .cred-Datei (systemd-creds TPM-verschlüsselt) für Jellyfin Admin-Passwort.
        Wird via LoadCredentialEncrypted als mediNix-jellyfin-admin gemountet.
      '';
    };
  };

  options.medinix.ports.jellyfin = lib.mkOption {
    type = lib.types.port;
    default =
      ((import ../lib/framework.nix { inherit lib; }).deriveIdentity "jellyfin" 551).derivedPort;
    description = "Port für jellyfin (Num × 10, ADR-50).";
  };

  config = lib.mkMerge [
    # ── 1. SERVICE-MANIFEST (Top-Level: Immer im Katalog, SSoT) ─────────────
    {
      medinix.manifest.jellyfin = {
        inherit (cfg) enable;
        num = 551;
        unitName = "jellyfin";
        transport = "tcp";
        stateMode = "stateful";
        realization = "module";
        hardeningProfile = "dotnet-gpu";
        accessGroup = "stream";
        wanAllowed = true;
        authMode = "oidc-plugin";
        extraGroups = [
          "video"
          "render"
        ];

        ui = {
          title = "Jellyfin";
          description = "Medien-Streaming (Filme & Serien)";
          icon = "jellyfin";
          group = "Media";
        };

        monitoring = {
          inherit (cfg) enable;
          type = "http";
          healthPath = "/health";
          expectedStatus = 200;
        };

        ops = {
          priority = "high";
          ramBudget = "6G";
          notes = "Haupt-Mediaserver mit Hardware-Transcoding.";
        };

        sources = {
          upstream = "https://jellyfin.org/docs/";
          repo = "https://github.com/jellyfin/jellyfin";
          nixos = "https://wiki.nixos.org/wiki/Jellyfin";
          nixpkgsTest = "https://github.com/NixOS/nixpkgs/blob/master/nixos/tests/jellyfin.nix";
          api = "https://api.jellyfin.org/";
        };
      };
    }

    # ── 2. RUNTIME & SYSTEMD (Nur aktiv wenn cfg.enable = true) ─────────────
    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = cfg.sso.enable;
          message = ''
            [mediNix/551-jellyfin] Jellyfin MUSS das SSO-Auth-OIDC-Plugin gegen
            Pocket ID nutzen: medinix.jellyfin.sso.enable = true ist Pflicht.
            Kein Rueckfall auf lokalen Admin-Login/allowUnauthenticated oder
            Caddy-forward_auth (ADR-51 Stufe 2, OIDC-Plugin). Der Admin-Credential
            bleibt optionaler Bootstrap, ersetzt aber das OIDC-Plugin nicht.
          '';
        }
        {
          assertion =
            let
              tfs = config.systemd.services.jellyfin.serviceConfig.TemporaryFileSystem or [ ];
            in
            lib.any (entry: lib.hasPrefix "/transcode" entry) (lib.toList tfs);
          message = "[mediNix/551-jellyfin] ARCHITEKTUR-VERLETZUNG: Transcoding MUSS zwingend im RAM (TemporaryFileSystem = '/transcode:size=...') stattfinden!";
        }
        {
          assertion = lib.hasInfix "<EnableThrottling>true</EnableThrottling>" (
            builtins.readFile ./data/jellyfin-encoding.xml
          );
          message = "[mediNix/551-jellyfin] ARCHITEKTUR-VERLETZUNG: Deklaratives Transcode-Throttling (<EnableThrottling>true</EnableThrottling>) muss in 55-core/data/jellyfin-encoding.xml aktiv bleiben!";
        }
        {
          assertion =
            !(
              accelResolved == "nvidia"
              && svc.hardware.renderDevice != null
              && lib.hasPrefix "/dev/dri" svc.hardware.renderDevice
            );
          message = "[mediNix/551-jellyfin] accel ist 'nvidia', aber renderDevice zeigt auf /dev/dri. NVENC benötigt /dev/nvidia*!";
        }
        # A-93: Wiedergabe heisst LESEN. Jellyfin oeffnet die Bibliothek nur ueber
        # BindReadOnlyPaths; ein ReadWritePaths-Eintrag unter storage.mediaRoot
        # waere ein stiller Schreibzugriff auf das Kaltarchiv (Transcode-Reste,
        # Thumbnails, .nfo) und wuerde die Tier-C-Grenze (G2) unterlaufen.
        {
          assertion =
            let
              rw = lib.toList (config.systemd.services.jellyfin.serviceConfig.ReadWritePaths or [ ]);
              insideMediaRoot =
                entry:
                let
                  p = lib.removeSuffix "/" (lib.removePrefix "-" (toString entry)) + "/";
                in
                lib.hasPrefix (lib.removeSuffix "/" (toString svc.storage.mediaRoot) + "/") p;
            in
            !(lib.any insideMediaRoot rw);
          message = ''
            [mediNix/551-jellyfin] ARCHITEKTUR-VERLETZUNG: Die Medienbibliothek
            (${toString svc.storage.mediaRoot}) steht in ReadWritePaths der Unit.
            Jellyfin ist ein Wiedergabe-Dienst und bekommt die Bibliothek nur
            lesend (BindReadOnlyPaths); schreibbare Pfade sind stateDir,
            metadataDir und /var/cache/jellyfin-cache (Anti-Pattern A-93).
          '';
        }
      ];

      # users.users.jellyfin besitzt die Engine (50-foundation/501-decimal-engine.nix, UPG).
      # video/render stehen im Manifest (extraGroups).
      users.groups.media.gid = gid;

      systemd.tmpfiles.rules = [
        "d '${stateDir}' 0750 jellyfin jellyfin -"
        "d '${metadataDir}' 0775 jellyfin jellyfin -"
        "d '${jellyfinMetadataDir}' 0775 jellyfin jellyfin -"
      ]
      ++ lib.optionals cfg.sso.enable [
        "d '${stateDir}/plugins' 0755 jellyfin jellyfin -"
        "L+ '${stateDir}/plugins/SSO-Auth_5.1.1' - - - - ${ssoPlugin}"
        "d '${stateDir}/plugins/configurations' 0755 jellyfin jellyfin -"
      ];

      systemd.services.jellyfin = {
        unitConfig = {
          RequiresMountsFor = [
            stateDir
            svc.storage.mediaRoot
            metadataDir
          ];
        };
        after = [ "network-online.target" ];
        requires = [ "network-online.target" ];
        wantedBy = [ "multi-user.target" ];
        onFailure = [ "alert-ntfy@%p.service" ];
        preStart = ''
          # network.xml ist schema-unabhaengig und MUSS immer geseedet werden:
          # ohne sie startet Jellyfin auf 0.0.0.0:8096, wogegen die
          # SocketBindAllow-Regel (Port ${toString port}) den Bind verweigert.
          ${pkgs.coreutils}/bin/mkdir -p '${stateDir}/config'
          if [ ! -f '${stateDir}/config/network.xml' ]; then
            ${pkgs.coreutils}/bin/cp '${networkXmlSeed}' '${stateDir}/config/network.xml'
            ${pkgs.coreutils}/bin/chmod 0640 '${stateDir}/config/network.xml'
          fi
          # Jellyfin ueberschreibt ASPNETCORE_URLS mit seinen Kestrel-Endpunkten.
          # Die Bind-Adresse muss daher als LocalNetworkAddresses in network.xml
          # stehen und die abgeleitete Adresse auf lo existieren.
          ${pkgs.gnused}/bin/sed -i \
            -e '/<LocalNetworkAddresses>/,/<\/LocalNetworkAddresses>/d' \
            '${stateDir}/config/network.xml'
          ${pkgs.gnused}/bin/sed -i \
            -e 's|</InternalHttpPort>|</InternalHttpPort>\n  <LocalNetworkAddresses>\n    <string>${ip}</string>\n  </LocalNetworkAddresses>|' \
            '${stateDir}/config/network.xml'

          # First-boot guard: Jellyfin must initialize its SQLite schema (ActivityLog etc.)
          # unseeded. Pre-seeding system.xml triggers migration against a non-existent DB (L7/docs/RUNBOOK.md §1).
          if [ ! -f '${stateDir}/data/jellyfin.db' ]; then
            exit 0
          fi

          if [ ! -f '${stateDir}/config/system.xml' ]; then
            ${pkgs.coreutils}/bin/cp '${systemXmlSeed}' '${stateDir}/config/system.xml'
            ${pkgs.coreutils}/bin/chmod 0640 '${stateDir}/config/system.xml'
          fi
          if [ ! -f '${stateDir}/config/branding.xml' ]; then
            ${pkgs.coreutils}/bin/cp '${brandingXmlSeed}' '${stateDir}/config/branding.xml'
            ${pkgs.coreutils}/bin/chmod 0640 '${stateDir}/config/branding.xml'
          fi
          if [ ! -f '${stateDir}/config/encoding.xml' ]; then
            hw='${hwEncoder}'
            ${lib.optionalString (svc.hardware.accel == "auto" && hwAccel) ''
              # (A) Laufzeit-Erkennung der verbauten GPU ueber die Vendor-ID.
              vendor=""
              for f in /sys/class/drm/renderD*/device/vendor; do
                if [ -r "$f" ]; then
                  vendor="$(cat "$f")"
                  break
                fi
              done
              case "$vendor" in
                0x10de)
                  if [ ! -e /dev/nvidia0 ]; then
                    echo "[mediNix/551-jellyfin] NVIDIA erkannt, aber /dev/nvidia0 fehlt — der Treiber ist nicht aktiv. Setze medinix.hardware.accel explizit oder aktiviere den NVIDIA-Treiber auf dem Host (services.xserver.videoDrivers)." >&2
                    exit 1
                  fi
                  hw="nvenc"
                  ;;
                0x8086 | 0x1002) hw="vaapi" ;;
              esac
            ''}
            ${pkgs.gnused}/bin/sed "s|@HWACCEL@|$hw|" '${encodingXmlSeed}' > '${stateDir}/config/encoding.xml'
            ${pkgs.coreutils}/bin/chmod 0640 '${stateDir}/config/encoding.xml'
          fi

          ${lib.optionalString cfg.sso.enable ''
            ${pkgs.coreutils}/bin/mkdir -p '${stateDir}/plugins/configurations'
            if [ ! -f '${stateDir}/plugins/configurations/SSO-Auth.xml' ]; then
              ${pkgs.coreutils}/bin/cp '${ssoXmlSeed}' '${stateDir}/plugins/configurations/SSO-Auth.xml'
              ${pkgs.coreutils}/bin/chmod 0640 '${stateDir}/plugins/configurations/SSO-Auth.xml'
            fi
          ''}
        '';
        serviceConfig = lib.mkMerge [
          jellyfinProfile
          memoryPolicy.jellyfin
          {
            # --webdir NICHT setzen: der Wrapper von pkgs.jellyfin bringt
            # --webdir=${jellyfin-web}/share/jellyfin-web bereits mit; ein eigener
            # Wert würde ihn überschreiben (und zeigte ins Leere).
            ExecStart = "${package}/bin/jellyfin --datadir ${stateDir} --cachedir /var/cache/jellyfin-cache";
            User = "jellyfin";
            Group = "jellyfin"; # UPG (ADR-0000 §4): media nur als Supplementary
            UMask = "0002";
            # systemd >= 262 erzwingt SocketBindAllow auch beim bind() (vorher nur
            # connect/send). Die Bind-Adresse kommt aus ASPNETCORE_URLS; diese
            # Port-Regel erlaubt den Bind auf dem abgeleiteten Loopback-Port.
            SocketBindAllow = [
              "ipv4:tcp:${toString port}"
            ];
            # cgroup-BPF-Schranke: nur die abgeleitete Loopback-Adresse ist
            # erlaubt, direkte LAN-Zugriffe auf den Port werden abgewiesen.
            IPAddressDeny = "any";
            IPAddressAllow = [
              "${meta.ip}/32"
            ];
            SupplementaryGroups = [
              "video"
              "render"
              "media"
            ];
            DeviceAllow = lib.mkIf hwAccel deviceAllows;
            CacheDirectory = "jellyfin-cache";
            ReadWritePaths = [
              stateDir
              metadataDir
              "/var/cache/jellyfin-cache"
            ];
            BindReadOnlyPaths = [ "${svc.storage.mediaRoot}:${svc.storage.mediaRoot}" ];
            InaccessiblePaths = [ "-${creds.storeDir}" ];
            TemporaryFileSystem = "/transcode:size=4G,mode=0750,uid=${toString uid},gid=${toString gid}";
            LoadCredentialEncrypted = lib.mkIf (adminCred != null) [
              "jellyfin-admin-pw:${adminCred}"
            ];
            # Jellyfin filtert LocalNetworkAddresses gegen die lokal bekannten
            # Interface-Adressen; der abgeleitete Loopback-Punkt muss auf lo
            # stehen, sonst faellt Kestrel auf 0.0.0.0 zurueck.
            ExecStartPre = [
              "+${pkgs.iproute2}/bin/ip addr replace ${ip}/32 dev lo"
            ];
          }
        ];
        environment = {
          ASPNETCORE_URLS = "http://${meta.ip}:${toString meta.port}";
          JELLYFIN_PublishedServerUrl =
            if svc.domain != null then "https://jellyfin.${svc.domain}" else "http://jellyfin.lan";
          JELLYFIN_NetworkConfiguration__LocalNetworkAddresses = ip;
        }
        // gpuConfig.env;
      };

      # Treiberpakete kommen aus dem GPU-Record (lib/gpu.nix), aber nur
      # bei EXPLIZITER accel-Wahl: bei "auto" wuerde mediNix damit seine
      # eigene Erkennungsgrundlage (`hardware.graphics.extraPackages`)
      # veraendern — eine Rekursion, die den Zustand zufaellig macht.
      # `mkDefault`, damit ein Host, der die Pakete selbst deklariert
      # (Beispiel: 5-medinix-core/host-examples/host-template.nix), sie ohne Konflikt
      # ueberschreibt statt sie zu doppeln.
      hardware.graphics = lib.mkIf (svc.hardware.accel != "auto" && gpuConfig.packages != [ ]) {
        enable = true;
        extraPackages = lib.mkDefault gpuConfig.packages;
      };
    })
  ];
}

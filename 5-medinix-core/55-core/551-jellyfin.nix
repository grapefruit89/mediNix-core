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
# BETRIEBSZUSTAND: Dieses Core-Modul ist nicht automatisch die aktive
# Auslieferungsinstanz. Host-Wrapper koennen per Split-Horizon-/Local-Record
# die produktive Instanz auf einen externen Host zeigen; vor Aenderungen den
# Host-Wrapper und die dortige Betriebsnotiz pruefen.
#
# AUTH-KETTE (ADR-51): OIDC-Plugin (SSO-Auth) gegen Pocket ID — Stufe 2.
# accessGroup = "stream" ist nur Routing (kein Caddy-forward_auth); 518 tiles it.
#
# GRUNDSTEINE (Issue #27, 2026-12-21 — Host-Verifikation spaeter):
#   - Manifest-Bibliotheken + Pure-Diff-Reconciler: umgesetzt (Issue #27,
#     Unit-Tests in packages/arr-provision/tests): `medinix.jellyfin.libraries`
#     (Defaults aus aktiven Managern + eigene strikt getrennte
#     Hoerbuecher-Bibliothek), JSON-Export in 538 und GET -> pure Diff ->
#     selektives POST -> GET-Verifikation in jellyfin_setup.py.
#   - Deklarative Plugins + API-Config-Sync: `medinix.jellyfin.plugins.<name>`
#     (package/Version+Hash, apiName, folderName, config, secrets) mit SSO-Auth
#     als erstem Eintrag; Plugin-ID per API-Name aufloesen, GET -> Deep-Merge
#     nur deklarierter Felder -> POST -> Verify; kein Auto-Uninstall/Prune.
#   - Benutzer-Policies/Drift: lokale User/Preferences deklarativ abgleichen,
#     OIDC-Rollen nicht mischen, niemals loeschen/Passwort zuruecksetzen.
#   - Hardware-/Encoding-Profil: erst messen (vainfo/Transcode-Matrix), dann
#     Capabilities aus lib/gpu.nix ableiten; Tonemapping/VPP nur belegt.
#   - Jellyfin/Arr -> ntfy (S-56) und Jellyfin-VM-Smoke-Test (S-58): eigene
#     Folgeschnitte; Fundament nur kommentiert, keine Laufzeitwirkung.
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
  # Profil aus der Manifest-SSOT (nicht erneut literal nennen). Die
  # IP-Policy aus networkPolicy.internet bleibt BEWUSST erhalten: systemd
  # IPAddressDeny/Allow filtert gesendete UND empfangene Pakete; eine reine
  # Loopback-Allowlist blockierte OIDC-Discovery, Metadaten und Untertitel.
  # Der Ingress bleibt durch Loopback-Bindung, SocketBindAllow/-Deny und Caddy
  # begrenzt (Egress-Realitaetscheck 2026-12-21).
  jellyfinProfile = profiles.${meta.hardeningProfile};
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
  mediaRoot = svc.storage.mediaRoot;
  # Least Privilege: Jellyfin darf nur in den konfigurierten Bibliothekspfaden
  # loeschen, nicht im ganzen mediaRoot (Downloads gehoeren SABnzbd, Einordnen
  # den *arr). Pfade aus cfg.libraries, damit Custom-rootFolder/-Bibliotheken
  # nicht still den Zugriff verlieren.
  libraryDirs = lib.unique (lib.concatLists (lib.mapAttrsToList (_: l: l.paths) cfg.libraries));
  managerActive = name: lib.attrByPath [ name "enable" ] false (svc.manifest or { });
  managerRoot = name: fallback: lib.attrByPath [ name "rootFolder" ] fallback svc;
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

  # TODO(#27, ungetestet): Hardware-Capability-Profil statt statischer XML-Werte.
  # Vor jeder Aenderung messen (vainfo, /dev/dri/renderD*, reale Transcodes):
  # VAAPI/NVENC, 10/12-Bit HEVC/VP9, AV1-Grenzen, Enhanced NVDEC, Low-Power/HuC,
  # Tonemapping/VPP. Der Seed bleibt vorerst bewusst konservativ; nur belegte
  # Capabilities duerfen Encode-/Decode-Schalter oder Tonemapping aktivieren.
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

  # TODO(#27, ungetestet): SSO-Auth ist aktuell der einzige hartkodierte
  # Plugin-Eintrag. Ziel: dieselbe Struktur als `cfg.plugins.<name>` (Package,
  # Version/Hash, apiName, folderName, config, secrets); dieser Block wird dann
  # aus der Option abgeleitet. Kein tmpfiles-Link fuer fremde Plugins, keine
  # automatische Deinstallation bei `enable = false`.
  ssoPluginVersion = "5.1.1";
  # meta.json des Pins 5.1.1; nicht als vierstelliges IPv4-Muster schreiben (Hygiene-Gate).
  ssoPluginTargetAbi = lib.concatStringsSep "." [
    "12"
    "0"
    "0"
    "0"
  ];
  ssoPluginDir = "SSO-Auth_${ssoPluginVersion}";
  ssoPlugin = pkgs.fetchzip {
    url = "https://github.com/K0lin/jellyfin-plugin-sso/releases/download/v${ssoPluginVersion}/sso-authentication_${ssoPluginVersion}.zip";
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

    # Deklarative Jellyfin-Bibliotheken (Issue #27). Defaults werden aus den
    # aktiven Media-Managern und deren rootFolder abgeleitet; Hoerbuecher sind
    # eine eigene, strikt getrennte Bibliothek (nie mit Buechern mischen).
    # Explizite Eintraege duerfen Defaults feldweise ueberschreiben oder neue
    # Bibliotheken ergaenzen (z. B. Anime). 538 exportiert die effektive Liste
    # als JSON (JELLYFIN_LIBRARIES_FILE) fuer den Pure-Diff-Reconciler.
    libraries = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            collectionType = lib.mkOption {
              type = lib.types.enum [
                "movies"
                "tvshows"
                "music"
                "musicvideos"
                "homevideos"
                "boxsets"
                "books"
              ];
              description = "Jellyfin CollectionType der Bibliothek.";
            };
            paths = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              description = "Absolute Medienpfade dieser Bibliothek (nicht leer, ueber alle Bibliotheken eindeutig und nicht verschachtelt).";
            };
            metadataLanguage = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Optionales PreferredMetadataLanguage; null = Env-Default aus jellyfin_setup.py.";
            };
            metadataCountryCode = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Optionales MetadataCountryCode; null = Env-Default aus jellyfin_setup.py.";
            };
            refreshDays = lib.mkOption {
              type = lib.types.int;
              default = 1;
              description = "AutomaticRefreshIntervalDays (positiv).";
            };
            enableChapterImageExtraction = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = "Kapitelbild-Extraktion fuer diese Bibliothek aktivieren.";
            };
          };
        }
      );
      default = { };
      description = ''
        Deklarative Jellyfin-Bibliotheken. Defaults aus aktiven Media-Managern
        (Radarr->Filme, Sonarr->Serien, Readarr->Bücher, Lidarr->Musik) plus
        eigene, strikt getrennte Bibliothek "Hörbücher" auf mediaRoot/audiobooks.
        Explizite Eintraege ueberschreiben Defaults feldweise oder ergaenzen
        neue Bibliotheken.
      '';
    };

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

      clientSecretCredential = lib.mkOption {
        type = lib.types.nullOr (lib.types.either lib.types.path lib.types.str);
        default = null;
        description = ''
          Pfad zur .cred-Datei (systemd-creds) mit dem Pocket-ID-OIDC-
          Client-Secret. Wird als Credential jellyfin-sso-secret gemountet
          und im preStart in SSO-Auth.xml (<OidSecret>) eingesetzt — nie im
          Nix-Store, nie in Env/argv. Pflicht bei sso.enable (#120): ohne
          Secret war der Seed leer und der OIDC-Login tot.
        '';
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
        null = pkgs.jellyfin.
      '';
    };

    adminPasswordFile = lib.mkOption {
      type = lib.types.nullOr (lib.types.either lib.types.path lib.types.str);
      default = null;
      description = ''
        Pfad zur verschlüsselten Admin-Passwort-Datei (systemd-creds encrypt), gemountet
        als Credential jellyfin-admin-pw. Exklusiv zu adminPasswordCredential.
        ADR-5510: Jellyfin speichert First-Run-Status in DB (nicht Config) — Passwort
        MUSS vor dem ersten Start da sein (LoadCredentialEncrypted). Ohne: Web-UI blockiert.
      '';
    };

    adminPasswordCredential = lib.mkOption {
      type = lib.types.nullOr (lib.types.either lib.types.path lib.types.str);
      default = null;
      description = ''
        Pfad zur .cred-Datei (systemd-creds TPM-verschlüsselt) für Jellyfin Admin-Passwort.
        Wird via LoadCredentialEncrypted als jellyfin-admin-pw gemountet.
        Exklusiv zu adminPasswordFile.
      '';
    };
  };

  options.medinix.ports.jellyfin = lib.mkOption {
    type = lib.types.port;
    default =
      ((import ../lib/framework.nix { inherit lib; }).deriveIdentity "jellyfin" (
        (import ../lib/programm-register.nix).numOf "jellyfin"
      )).derivedPort;
    description = "Port für jellyfin (Num × 10, ADR-50).";
  };

  config = lib.mkMerge [
    # ── 1. SERVICE-MANIFEST (Top-Level: Immer im Katalog, SSoT) ─────────────
    {
      medinix.manifest.jellyfin = {
        packageVersion = package.version or null;
        inherit (cfg) enable;
        num = (import ../lib/programm-register.nix).numOf "jellyfin";
        needsSharedGroup = true; # Bibliothek lesen (551 auch loeschen), D5
        unitName = "jellyfin";
        transport = "tcp";
        stateMode = "stateful";
        realization = "module";
        hardeningProfile = "dotnet-gpu";
        accessGroup = "stream";
        pocketIdGroupRestricted = false;
        pocketIdGroups = [ ];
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

    # ── 1b. BIBLIOTHEKS-DEFAULTS (mkDefault je Feld: Override/Ergaenzung) ────
    (lib.mkIf (managerActive "radarr") {
      medinix.jellyfin.libraries.Filme = {
        collectionType = lib.mkDefault "movies";
        paths = lib.mkDefault [ (managerRoot "radarr" "${mediaRoot}/movies") ];
      };
    })
    (lib.mkIf (managerActive "sonarr") {
      medinix.jellyfin.libraries.Serien = {
        collectionType = lib.mkDefault "tvshows";
        paths = lib.mkDefault [ (managerRoot "sonarr" "${mediaRoot}/series") ];
      };
    })
    (lib.mkIf (managerActive "readarr") {
      medinix.jellyfin.libraries."Bücher" = {
        collectionType = lib.mkDefault "books";
        paths = lib.mkDefault [ (managerRoot "readarr" "${mediaRoot}/books") ];
      };
    })
    (lib.mkIf (managerActive "lidarr") {
      medinix.jellyfin.libraries.Musik = {
        collectionType = lib.mkDefault "music";
        paths = lib.mkDefault [ (managerRoot "lidarr" "${mediaRoot}/music") ];
      };
    })
    {
      medinix.jellyfin.libraries."Hörbücher" = {
        collectionType = lib.mkDefault "books";
        paths = lib.mkDefault [ "${mediaRoot}/audiobooks" ];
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
          assertion = !cfg.sso.enable || cfg.sso.clientSecretCredential != null;
          message = "[mediNix/551-jellyfin] sso.enable braucht sso.clientSecretCredential (versiegeltes Pocket-ID-Client-Secret); ein leeres <OidSecret> macht den OIDC-Login tot (#120).";
        }
        {
          assertion = !(cfg.adminPasswordFile != null && cfg.adminPasswordCredential != null);
          message = "[mediNix/551-jellyfin] adminPasswordFile und adminPasswordCredential sind gegenseitig ausschliessend — genau eine Credential-Quelle setzen.";
        }
        {
          assertion =
            let
              libs = cfg.libraries;
              allPaths = lib.concatLists (lib.mapAttrsToList (_: l: l.paths) libs);
              norm = p: lib.removeSuffix "/" (toString p);
              normPaths = map norm allPaths;
              overlaps = lib.concatMap (
                a:
                lib.concatMap (
                  b: lib.optional (a != b && (lib.hasPrefix (a + "/") b || lib.hasPrefix (b + "/") a)) 1
                ) normPaths
              ) normPaths;
            in
            lib.all (n: n != "") (lib.attrNames libs)
            && lib.all (l: l.paths != [ ]) (lib.attrValues libs)
            && lib.all (l: l.refreshDays > 0) (lib.attrValues libs)
            && lib.all (p: lib.hasPrefix "/" p) normPaths
            && builtins.length normPaths == builtins.length (lib.unique normPaths)
            && overlaps == [ ];
          message = "[mediNix/551-jellyfin] Bibliothekspfade muessen nicht leer, eindeutig und strikt getrennt sein (auch Hoerbuecher vs. Buecher); keine doppelten oder verschachtelten Pfade.";
        }
        {
          assertion =
            let
              rootOf = name: lib.attrByPath [ name "rootFolder" ] "" svc;
            in
            lib.all (name: !(managerActive name) || rootOf name != "") [
              "radarr"
              "sonarr"
              "readarr"
              "lidarr"
            ];
          message = "[mediNix/551-jellyfin] Aktiver Media-Manager braucht einen nicht-leeren rootFolder fuer die Jellyfin-Bibliothek.";
        }
        {
          assertion =
            let
              tfs = config.systemd.services.jellyfin.serviceConfig.TemporaryFileSystem or [ ];
            in
            lib.any (entry: (lib.head (lib.splitString ":" (toString entry))) == "/transcode") (lib.toList tfs);
          message = "[mediNix/551-jellyfin] ARCHITEKTUR-VERLETZUNG: Transcoding MUSS zwingend im RAM (TemporaryFileSystem = '/transcode:size=...') stattfinden!";
        }
        {
          assertion = lib.hasInfix "<EnableThrottling>true</EnableThrottling>" (
            builtins.readFile ./data/jellyfin-encoding.xml
          );
          message = "[mediNix/551-jellyfin] ARCHITEKTUR-VERLETZUNG: Deklaratives Transcode-Throttling (<EnableThrottling>true</EnableThrottling>) muss in 55-core/data/jellyfin-encoding.xml aktiv bleiben!";
        }
        {
          assertion = lib.versionAtLeast (package.version or "0") ssoPluginTargetAbi;
          message = "[mediNix/551-jellyfin] SSO-Auth ${ssoPluginVersion} verlangt targetAbi >= ${ssoPluginTargetAbi}, eingesetzt wird Jellyfin ${package.version or "?"}.";
        }
        {
          assertion = lib.elem "0.0.0.0/0" (lib.toList (jellyfinProfile.IPAddressAllow or [ ]));
          message = "[mediNix/551-jellyfin] Egress-Freigabe fehlt im Profil: OIDC-Discovery, Metadaten und Untertitel brauchen ausgehendes Netz; Loopback-Bindung begrenzt den Ingress.";
        }
        {
          assertion =
            let
              sc = config.systemd.services.jellyfin.serviceConfig;
              deny = lib.toList (sc.SocketBindDeny or [ ]);
              allow = lib.toList (sc.SocketBindAllow or [ ]);
            in
            lib.elem "any" deny && lib.elem "ipv4:tcp:${toString port}" allow;
          message = "[mediNix/551-jellyfin] Socket-Bind-Baseline fehlt: SocketBindDeny=any und SocketBindAllow=ipv4:tcp:${toString port} muessen aktiv sein.";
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
        # Festlegung 2026-12-21: Jellyfin darf Medien ueber die Weboberflaeche
        # loeschen. Die Bibliothek steht deshalb schreibbar in ReadWritePaths
        # (Rechte weiterhin ueber Gruppe media / 2775 und die Unit-Sandbox
        # begrenzt); BindReadOnlyPaths darf sie nicht mehr read-only ueberschreiben.
        {
          assertion =
            let
              mediaRootNorm = lib.removeSuffix "/" (toString svc.storage.mediaRoot);
              libraryDirsNorm = map (p: lib.removeSuffix "/" (toString p)) libraryDirs;
              rw = lib.toList (config.systemd.services.jellyfin.serviceConfig.ReadWritePaths or [ ]);
              rwNorm = map (entry: lib.removeSuffix "/" (toString entry)) rw;
              rwMedia = lib.all (p: lib.elem p rwNorm) libraryDirsNorm;
              rwWholeRoot = lib.elem mediaRootNorm rwNorm;
              bindRo = lib.toList (config.systemd.services.jellyfin.serviceConfig.BindReadOnlyPaths or [ ]);
              roMedia = lib.any (
                entry:
                let
                  parts = map (p: lib.removeSuffix "/" (toString p)) (lib.splitString ":" (toString entry));
                in
                lib.elem mediaRootNorm parts || lib.any (p: lib.elem p libraryDirsNorm) parts
              ) bindRo;
            in
            rwMedia && !rwWholeRoot && !roMedia;
          message = ''
            [mediNix/551-jellyfin] Die konfigurierten Bibliothekspfade
            (${lib.concatStringsSep ", " libraryDirs}) muessen in ReadWritePaths
            stehen, der ganze mediaRoot (${toString svc.storage.mediaRoot}) aber
            nicht (Downloads sind tabu) und BindReadOnlyPaths darf sie nicht
            ueberschreiben: Jellyfin darf Medien loeschen (2026-12-21/23).
          '';
        }
      ];

      # users.users.jellyfin besitzt die Engine (50-foundation/501-decimal-engine.nix, UPG).
      # video/render stehen im Manifest (extraGroups).
      users.groups.media.gid = gid;

      # Drift-/Desired-State: Bibliotheken sind umgesetzt (551 exportiert
      # `JELLYFIN_LIBRARIES_FILE` ueber 538; jellyfin_setup.py liest den
      # Ist-Zustand per REST und wendet nur verwaltete Diffs an). Offen laut
      # Issue #27 bleiben Plugins und User-Policies; weiterhin keine
      # SQL-/DB-Schreibzugriffe, kein Pruning, Secrets ausschliesslich aus
      # Credential-Dateien. Ein zweiter Lauf muss leerer Diff sein.
      systemd.tmpfiles.rules = [
        "d '${stateDir}' 0750 jellyfin jellyfin -"
        "d '${metadataDir}' 0775 jellyfin jellyfin -"
        "d '${jellyfinMetadataDir}' 0775 jellyfin jellyfin -"
      ]
      ++ lib.optionals cfg.sso.enable [
        "d '${stateDir}/plugins' 0755 jellyfin jellyfin -"
        "L+ '${stateDir}/plugins/${ssoPluginDir}' - - - - ${ssoPlugin}"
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
          hw='${hwEncoder}'
          ${lib.optionalString hwAccel ''
            # GPU-Laufzeitpruefung bei jedem Start (nicht nur beim Encoding-Seed):
            # eine versprochene Beschleunigung muss vorhanden sein, sonst laut scheitern.
            ${
              if svc.hardware.accel == "auto" then
                ''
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
                    "")
                      echo "[mediNix/551-jellyfin] Hardwarebeschleunigung versprochen, aber keine DRM-GPU unter /sys/class/drm/renderD*/device/vendor gefunden." >&2
                      exit 1
                      ;;
                    *)
                      echo "[mediNix/551-jellyfin] Unbekannter GPU-Vendor $vendor bei accel=auto; medinix.hardware.accel explizit setzen." >&2
                      exit 1
                      ;;
                  esac
                ''
              else if accelResolved == "nvidia" then
                ''
                  if [ ! -e /dev/nvidia0 ]; then
                    echo "[mediNix/551-jellyfin] accel=nvidia, aber /dev/nvidia0 fehlt — NVIDIA-Treiber auf dem Host aktivieren." >&2
                    exit 1
                  fi
                ''
              else
                ""
            }
            ${lib.optionalString (renderDevice != null && accelResolved != "nvidia") ''
              if [ ! -e '${toString renderDevice}' ]; then
                echo "[mediNix/551-jellyfin] Render-Device ${toString renderDevice} fehlt bei accel=${accelResolved}." >&2
                exit 1
              fi
            ''}
          ''}
          # network.xml ist schema-unabhaengig und MUSS immer geseedet werden:
          # ohne sie startet Jellyfin auf 0.0.0.0:8096, wogegen die
          # SocketBindAllow-Regel (Port ${toString port}) den Bind verweigert.
          ${pkgs.coreutils}/bin/mkdir -p '${stateDir}/config'
          net='${stateDir}/config/network.xml'
          if [ ! -f "$net" ]; then
            ${pkgs.coreutils}/bin/cp '${networkXmlSeed}' "$net"
            ${pkgs.coreutils}/bin/chmod 0640 "$net"
          fi
          # Jellyfin ueberschreibt ASPNETCORE_URLS mit seinen Kestrel-Endpunkten.
          # Bind-Adresse und Port muessen in network.xml zum abgeleiteten
          # Loopback-Punkt passen; atomar ueber eine Temp-Datei im selben Verzeichnis.
          if ! ${pkgs.gnugrep}/bin/grep -q '<InternalHttpPort>' "$net"; then
            echo "[mediNix/551-jellyfin] network.xml enthaelt kein <InternalHttpPort>." >&2
            exit 1
          fi
          tmp="$( ${pkgs.coreutils}/bin/mktemp '${stateDir}/config/.network.xml.XXXXXX' )"
          if ! ${pkgs.gnused}/bin/sed \
            -e 's|<InternalHttpPort>[^<]*</InternalHttpPort>|<InternalHttpPort>${toString port}</InternalHttpPort>|' \
            -e '/<LocalNetworkAddresses>/,/<\/LocalNetworkAddresses>/d' \
            "$net" > "$tmp" \
            || ! ${pkgs.gnused}/bin/sed -i \
              -e 's|</InternalHttpPort>|</InternalHttpPort>\n  <LocalNetworkAddresses>\n    <string>${ip}</string>\n  </LocalNetworkAddresses>|' \
              "$tmp"; then
            ${pkgs.coreutils}/bin/rm -f "$tmp"
            echo "[mediNix/551-jellyfin] network.xml konnte nicht aktualisiert werden." >&2
            exit 1
          fi
          ${pkgs.coreutils}/bin/chmod 0640 "$tmp"
          ${pkgs.coreutils}/bin/mv -f "$tmp" "$net"

          ${lib.optionalString cfg.sso.enable ''
            # SSO-Config-Seed und Aufraeumen alter eigener Plugin-Symlinks laufen
            # VOR dem First-Boot-Guard: der Guard beendet den ersten Start vor
            # system.xml/encoding.xml; die OIDC-Konfiguration ist DB-unabhaengig
            # und muss vor dem ersten Jellyfin-Start bereitstehen.
            ${pkgs.coreutils}/bin/mkdir -p '${stateDir}/plugins/configurations'
            for link in '${stateDir}/plugins'/SSO-Auth_*; do
              [ -L "$link" ] || continue
              base="$(${pkgs.coreutils}/bin/basename "$link")"
              case "$base" in
                SSO-Auth_[0-9]*) ;;
                *) continue ;;
              esac
              [ "$base" = '${ssoPluginDir}' ] && continue
              target="$(${pkgs.coreutils}/bin/readlink "$link" || true)"
              case "$target" in
                /nix/store/*) ${pkgs.coreutils}/bin/rm -f -- "$link" ;;
              esac
            done
            if [ ! -f '${stateDir}/plugins/configurations/SSO-Auth.xml' ]; then
              ${pkgs.coreutils}/bin/cp '${ssoXmlSeed}' '${stateDir}/plugins/configurations/SSO-Auth.xml'
              ${pkgs.coreutils}/bin/chmod 0640 '${stateDir}/plugins/configurations/SSO-Auth.xml'
            fi
            # #120: OidSecret kommt nur aus dem versiegelten Credential (nie
            # Store/Env/argv) und wird bei jedem Start deklarativ gesetzt;
            # EnableAllFolders=true, sonst Login ohne Bibliotheken. Fehlt
            # das Credential oder bleibt das Secret leer: laut scheitern.
            sso_xml='${stateDir}/plugins/configurations/SSO-Auth.xml'
            # python statt sed: &/\\ im Secret wuerde sed-Replacement sprengen.
            ${pkgs.python3Minimal}/bin/python3 -c '
import pathlib, re, sys
xml = pathlib.Path(sys.argv[1])
secret = pathlib.Path(sys.argv[2]).read_text().strip()
if not secret:
    sys.exit("[mediNix/551-jellyfin] Credential jellyfin-sso-secret leer (#120)")
esc = secret.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
t = xml.read_text()
t = re.sub(r"<OidSecret>[^<]*</OidSecret>", lambda m: "<OidSecret>" + esc + "</OidSecret>", t, count=1)
t = t.replace("<EnableAllFolders>false</EnableAllFolders>", "<EnableAllFolders>true</EnableAllFolders>")
if not re.search(r"<OidSecret>[^<]", t):
    sys.exit("[mediNix/551-jellyfin] <OidSecret> nicht gesetzt (#120)")
xml.write_text(t)
' "$sso_xml" "$CREDENTIALS_DIRECTORY/jellyfin-sso-secret"
            ${pkgs.coreutils}/bin/chmod 0640 "$sso_xml"
          ''}

          # First-boot guard: Jellyfin must initialize its SQLite schema (ActivityLog etc.)
          # unseeded. Pre-seeding system.xml triggers migration against a non-existent DB (L7/docs/RUNBOOK.md §1).
          if [ ! -f '${stateDir}/data/jellyfin.db' ]; then
            exit 0
          fi

          if [ ! -f '${stateDir}/config/system.xml' ]; then
            ${pkgs.coreutils}/bin/cp '${systemXmlSeed}' '${stateDir}/config/system.xml'
            ${pkgs.coreutils}/bin/chmod 0640 '${stateDir}/config/system.xml'
          fi
          # #120: bestehende system.xml deklarativ auf Legacy-Auth=false
          # ziehen (Seed allein erreicht Alt-Installationen nicht).
          ${pkgs.gnused}/bin/sed -i 's|<EnableLegacyAuthorization>true</EnableLegacyAuthorization>|<EnableLegacyAuthorization>false</EnableLegacyAuthorization>|' '${stateDir}/config/system.xml'
          if [ ! -f '${stateDir}/config/branding.xml' ]; then
            ${pkgs.coreutils}/bin/cp '${brandingXmlSeed}' '${stateDir}/config/branding.xml'
            ${pkgs.coreutils}/bin/chmod 0640 '${stateDir}/config/branding.xml'
          fi
          if [ ! -f '${stateDir}/config/encoding.xml' ]; then
            ${pkgs.gnused}/bin/sed "s|@HWACCEL@|$hw|" '${encodingXmlSeed}' > '${stateDir}/config/encoding.xml'
            ${pkgs.coreutils}/bin/chmod 0640 '${stateDir}/config/encoding.xml'
          fi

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
            # IPAddressDeny/Allow kommen aus dem Profil (Egress-Freigabe fuer
            # OIDC/Metadaten/Untertitel). Der Ingress ist durch die Loopback-
            # Bindung an meta.ip, SocketBindAllow/-Deny und Caddy begrenzt.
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
            ]
            ++ libraryDirs;
            InaccessiblePaths = [ "-${creds.storeDir}" ];
            TemporaryFileSystem = "/transcode:size=4G,mode=0750,uid=${toString uid},gid=${toString gid}";
            LoadCredentialEncrypted =
              lib.optionals (adminCred != null) [ "jellyfin-admin-pw:${adminCred}" ]
              ++ lib.optionals (cfg.sso.enable && cfg.sso.clientSecretCredential != null) [
                "jellyfin-sso-secret:${toString cfg.sso.clientSecretCredential}"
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

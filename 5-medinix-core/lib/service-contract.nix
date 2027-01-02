# ---
# id: "service-contract"
# kind: library
# title: "Manifest-Schema und Compliance-Assertions"
# status: active
# anchors: ["design-by-contract", "poka-yoke", "single-source-of-truth", "fail-loud"]
# upstream: "intern"
# ---
# lib/service-contract.nix
#
# mediNix-core: Zentraler Metadaten-Vertrag (Manifest)
# Definiert den typisierten Steckbrief für alle mediNix-Dienste.
# Reiner Vertrag für Ingress, Monitoring und UI — KEIN systemd-Generator!
{ config, lib, ... }:

let
  cfg = config.medinix;
  df = import ./framework.nix { inherit lib; };
  ratchet = import ./version-ratchet.nix { inherit lib; };
  register = import ./programm-register.nix;
in
{
  options.medinix.schemaVersion = lib.mkOption {
    type = lib.types.int;
    default = df.manifest.schemaVersion;
    description = "Version des mediNix-Manifest-Vertrags (ADR-0010); SSoT in lib/framework.nix.";
  };

  options.medinix.manifest = lib.mkOption {
    description = ''
      Deklarativer Dienst-Steckbrief. Jeder Dienst in mediNix deklariert
      hier seine Identität, Routing-Klasse, UI-Daten und Monitoring-Ziele.
    '';
    default = { };
    type = lib.types.attrsOf (
      lib.types.submodule (
        { name, config, ... }:
        let
          derived = df.deriveService {
            id = name;
            stateRoot = cfg.host.stateRoot or "/var/lib";
            inherit (config)
              num
              unitName
              transport
              stateMode
              realization
              socketPath
              ;
          };
        in
        {
          options = {
            schemaVersion = lib.mkOption {
              type = lib.types.int;
              default = df.manifest.schemaVersion;
              description = "Version des mediNix-Manifest-Vertrags (ADR-0010); SSoT in lib/framework.nix.";
            };

            enable = lib.mkOption {
              type = lib.types.bool;
              default = df.manifest.defaults.enable;
              description = "Aktivierungsstatus des Dienstes im Gesamtsystem.";
            };

            hasDaemon = lib.mkOption {
              type = lib.types.bool;
              default = df.manifest.defaults.hasDaemon;
              description = "Gibt an, ob der Dienst einen eigenen systemd-Daemon besitzt (false für statische SPAs ohne systemd-Daemon).";
            };

            # --- PFLICHTFELDER (Kein Default: Fehlt die Angabe, bricht die Eval ab) ---
            num = lib.mkOption {
              type = lib.types.int;
              example = 551;
              description = "3-stellige Dezimalrahmen-ID (z. B. 551 -> Port 5510, UID 5510).";
            };

            accessGroup = lib.mkOption {
              type = lib.types.enum df.manifest.accessGroups;
              description = "Routing-Klasse im Chameleon-Caddy (511); erlaubte Werte aus lib/framework.nix.";
            };

            # --- DIENST-IDENTITAET (SSoT je Modul; ersetzt die fruehere registry.json) ---
            unitName = lib.mkOption {
              type = lib.types.str;
              default = name;
              description = "Systemd-Unit-Name (ohne .service); Default = Manifest-Schluessel.";
            };

            transport = lib.mkOption {
              type = lib.types.enum df.manifest.transports;
              default = "tcp";
              description = "Dienst-Transport: tcp | uds | none.";
            };

            stateMode = lib.mkOption {
              type = lib.types.enum df.manifest.stateModes;
              default = "stateful";
              description = "stateful = eigener StateDir /var/lib/<name>; stateless = null.";
            };

            persist = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = ''
                Deklariert, ob der StateDir dieses Dienstes in die generierte
                Persistenz-Liste (Issue #59/#89) aufgenommen wird. Stateless-
                Dienste sind ohnehin nie enthalten; Wipe bleibt Host-Sache.
              '';
            };

            backupExcludes = lib.mkOption {
              type = lib.types.listOf (
                lib.types.submodule {
                  options = {
                    pattern = lib.mkOption {
                      type = lib.types.strMatching "^[A-Za-z0-9._/-]+$";
                      description = "Restic-Exclude-Muster relativ zum StateDir (ohne fuehrenden Stern).";
                    };
                    reason = lib.mkOption {
                      type = lib.types.str;
                      description = "Begruendung, warum das Muster nicht ins Backup gehoert.";
                    };
                  };
                }
              );
              default = df.manifest.defaults.backupExcludes;
              description = "Deklarierte Backup-Excludes je Dienst (Issue #84); der Generator baut daraus restic --exclude und backup-state-list.json.";
            };

            realization = lib.mkOption {
              type = lib.types.enum df.manifest.realizations;
              default = "module";
              description = "Realisierung: module | factory | external.";
            };

            egress = lib.mkOption {
              type = lib.types.enum df.manifest.egressClasses;
              default = "direct";
              description = "Egress-Klasse: direct | vpn. vpn = 525-Killswitch (UID-Routing, nft-Drop, DNS-Lock); nur fuer Dienste, die nie unverschluesselt raus duerfen.";
            };

            # --- VERSIONS-RATSCHE (#119): Defaults aus der Baseline
            # (50-foundation/programm-register.json, eine Quelle). Module
            # deklarieren nur packageVersion des wirksamen Pakets.
            minMajor = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default =
                let
                  e = ratchet.entryFor name;
                in
                if e == null then null else e.minMajor;
              description = "Aktuelle Major-Version als Untergrenze (0.x: Minor). Default aus programm-register.json.";
            };

            minVersion = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default =
                let
                  e = ratchet.entryFor name;
                in
                if e == null then null else e.minVersion;
              description = "Mindestversion (Maximum aus Major-Ratsche und CVE-Fix). Default aus programm-register.json.";
            };

            packageVersion = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Version des wirksamen Pakets, vom Dienstmodul deklariert (Ratschen-Assertion).";
            };

            hardeningProfile = lib.mkOption {
              type = lib.types.str;
              default = "base";
              description = "Hardening-Profil aus 50-foundation/503-policies.nix.";
            };

            customConfig = lib.mkOption {
              type = lib.types.str;
              default = "";
              description = "Optionale Caddyfile-Direktiven für diesen Dienst.";
            };

            transportClass = lib.mkOption {
              type = lib.types.nullOr (
                lib.types.enum [
                  "http"
                  "stream"
                ]
              );
              default = null;
              description = ''
                Caddy-Transportklasse. null = aus accessGroup ableiten
                (stream => stream, sonst http). Explizit "stream" setzen für
                Dienste, die trotz public/internal Streaming-Transport brauchen.
              '';
            };

            upstreamType = lib.mkOption {
              type = lib.types.enum [
                "tcp"
                "uds"
              ];
              default = "tcp";
              description = "Upstream-Transport für Caddy: TCP-Loopback oder Unix-Domain-Socket.";
            };

            socketPath = lib.mkOption {
              type = lib.types.nullOr (lib.types.strMatching "^/[A-Za-z0-9._/-]+$");
              default = null;
              description = "UDS-Socket-Pfad (Pflicht bei upstreamType = \"uds\").";
            };

            allowUnauthenticated = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = "Erlaubt WAN-Zugriff ohne forward_auth für public-Dienste.";
            };

            wanAllowed = lib.mkOption {
              type = lib.types.bool;
              default = if lib.hasAttr name register.programs then register.wanOf name else false;
              description = ''
                Erlaubt diesem Dienst WAN-Exposition (public/stream/idp).
                Nur 55-core-Dienste (551-556) mit WAN-Klasse im Manifest sowie
                die zentral in 51-access/wan-policy.json benannten Edge-/IdP-
                Ausnahmen (511 Caddy, 512 Pocket ID) duerfen dies setzen;
                511 und 513 leiten daraus ihre WAN-Allowlist ab. Default false =
                LAN-only (fail-closed).
              '';
            };

            pocketIdGroupRestricted = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = ''
                Declares `is_group_restricted` for the Pocket ID OIDC client of a
                WAN service (#249). For 55-core services this must be `false`
                (with empty `pocketIdGroups`) so non-admin Pocket ID guests see
                and can launch the app in "My apps". Time-limited exceptions live
                in `51-access/wan-policy.json`.
              '';
            };

            pocketIdGroups = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = ''
                Optional Pocket ID groups restricting the OIDC client of a WAN
                service (#249). For 55-core services this must be `[ ]` (guest-
                visible in "My apps") unless a time-limited exception is
                declared in `51-access/wan-policy.json`.
              '';
            };

            authMode = lib.mkOption {
              type = lib.types.enum [
                "unspecified"
                "oidc-native"
                "oidc-plugin"
                "forward-auth"
                "app-login"
                "idp"
              ];
              default = "unspecified";
              description = ''
                Deklarierte Authentifizierungsklasse (ADR-51):
                oidc-native = App spricht OIDC selbst (552/555/556);
                oidc-plugin = OIDC nur per Erweiterung (551 Jellyfin);
                forward-auth = Caddy forward_auth via oauth2-proxy (553, *arr);
                app-login = bewusste App-Login-Ausnahme (554 Seerr);
                idp = Pocket ID selbst (512).
              '';
            };

            unauthenticatedPaths = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = "Pfade, die von forward_auth ausgenommen werden (z. B. Webhooks/APIs).";
            };

            # --- SEMANTISCHE ROLLE & CAPABILITIES (ADR-0000) ---
            role = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Optionale funktionale Rolle des Dienstes (z. B. 'media-server', 'reverse-proxy'). Dokumentarisch.";
            };

            capabilities = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = "Optionale Linux-Capabilities des Dienstes (validiert gegen restriktive Whitelist).";
            };

            extraGroups = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = ''
                Zusaetzliche Gruppen des Systembenutzers, z. B. [ "video" "render" ].
                Die Service-Engine (50-foundation/501-decimal-engine.nix) besitzt users.users.<name>
                und ergaenzt "media" (GID 5000) nur bei needsSharedGroup = true (D5);
                "media" hier einzutragen ist verboten (Assertion in 501).
              '';
            };

            needsSharedGroup = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = ''
                D5 (Issue #11): Mitgliedschaft in der geteilten Gruppe "media"
                nur bei ausdruecklichem Medienzugriff (Lesen/Schreiben der
                Bibliothek oder Downloads). Default false, keine Dekadenregel.
              '';
            };

            # --- MONITORING (Gatus / Health-Checks) ---
            monitoring = {
              enable = lib.mkOption {
                type = lib.types.bool;
                default = df.manifest.defaults.monitoring.enable;
                description = "Gatus-Monitoring für diesen Dienst aktivieren.";
              };

              type = lib.mkOption {
                type = lib.types.enum df.manifest.monitoringTypes;
                default = df.manifest.defaults.monitoring.type;
                description = ''
                  Prüfmethode für Gatus:
                  - http: GET-Request auf Port + healthPath.
                  - tcp: Reiner TCP-Socket-Check (für Daemons ohne Web-UI).
                  - systemd: Prüft nur den Unit-Status 'active (running)'.
                  - none: Kein Monitoring (z. B. für Oneshot-Mover oder statische SPAs).
                '';
              };

              healthPath = lib.mkOption {
                type = lib.types.nullOr (lib.types.strMatching "^/.*$");
                default = df.manifest.defaults.monitoring.healthPath;
                example = "/health";
                description = "HTTP-Pfad für den Healthcheck. Pflicht wenn type == 'http'.";
              };

              expectedStatus = lib.mkOption {
                type = lib.types.int;
                default = df.manifest.defaults.monitoring.expectedStatus;
                description = "Erwarteter HTTP-Statuscode (z. B. 200 oder 302).";
              };
            };

            # --- METRICS (Prometheus Exporter) ---
            metrics = {
              enable = lib.mkOption {
                type = lib.types.bool;
                default = df.manifest.defaults.metrics.enable;
                description = "Prometheus-Metriken aktivieren.";
              };

              type = lib.mkOption {
                type = lib.types.enum df.manifest.metricsTypes;
                default = df.manifest.defaults.metrics.type;
                description = "Art des Metriken-Exporters (exportarr, native, none).";
              };
            };

            # --- ARR STACK & PROVISIONING (538) ---
            arr = {
              role = lib.mkOption {
                type = lib.types.enum df.manifest.arrRoles;
                default = df.manifest.defaults.arr.role;
                description = "Rolle im Arr-Automations-Stack für generisches Provisioning.";
              };

              category = lib.mkOption {
                type = lib.types.str;
                default = name;
                description = "SABnzbd-Download-Kategorie für diesen Media-Manager.";
              };

              apiVersion = lib.mkOption {
                type = lib.types.str;
                default = "v3";
                description = "API-Version des *arr-Dienstes (v3 für Sonarr/Radarr, v1 für Lidarr/Readarr/Prowlarr).";
              };
            };

            # --- UI & LANDINGPAGE (518) ---
            ui = {
              title = lib.mkOption {
                type = lib.types.str;
                default = name;
                description = "Anzeigename auf der Landingpage.";
              };

              description = lib.mkOption {
                type = lib.types.str;
                default = "";
                description = "Kurzbeschreibung der Funktionalität.";
              };

              icon = lib.mkOption {
                type = lib.types.str;
                default = name;
                description = "Icon-Identifier (SVG-Symbol-ID im Sprite).";
              };

              group = lib.mkOption {
                # Die Fehlermeldung des Typs stammt aus `type.description`
                # (lib/modules.nix) - deshalb steht der Fix-Pfad direkt in der
                # Build-Fehlermeldung, nicht nur in der Doku.
                type = lib.types.enum df.manifest.uiGroups // {
                  description = ''
                    one of ${lib.concatStringsSep ", " df.manifest.uiGroups}
                    (SSoT: lib/framework.nix::manifest.uiGroups)'';
                };
                default = df.manifest.defaults.ui.group;
                description = ''
                  Kategorie auf der Landingpage und in Gatus (Ankreuzbogen:
                  geschlossene Liste). Die Werte stammen aus den bestehenden
                  Manifest-Eintraegen; eine neue Kategorie wird hier bewusst
                  ergaenzt statt stillschweigend erfunden.
                '';
              };

              showOnLanding = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Deprecated/unused since #249; app discovery moved to Pocket ID 'My apps'.";
              };
            };

            # --- OPERATIONAL METADATA (OPS) ---
            ops = {
              priority = lib.mkOption {
                type = lib.types.enum df.manifest.opsPriorities // {
                  description = ''
                    one of ${lib.concatStringsSep ", " df.manifest.opsPriorities}
                    (SSoT: lib/framework.nix::manifest.opsPriorities)'';
                };
                default = df.manifest.defaults.ops.priority;
                description = "Betriebsprioritaet (Ankreuzbogen: low | medium | high).";
              };

              ramBudget = lib.mkOption {
                # Bewusst kein Enum: die Werte sind dienstspezifisch
                # (1G, 1.5G, 512M, 256M, ...). Geprueft wird das FORMAT,
                # leer bedeutet "unbekannt".
                #
                # "0M" ist ein bewusster Sentinel fuer "kein eigener Prozess"
                # (statische SPAs haben keinen eigenen Prozess) - nicht
                # "braucht 0 MB".
                #
                # ANZEIGE-/Planungswert. Die DURCHSETZUNG (cgroup MemoryMin/Low/
                # High/Max) macht 50-foundation/503-policies.nix (SSoT) — nicht dieses Feld.
                type = lib.types.strMatching "^([0-9]+(\\.[0-9]+)?[MG])?$" // {
                  description = ''
                    string matching the pattern ^([0-9]+(\.[0-9]+)?[MG])?$
                    (0M = kein eigener Prozess, leer = unbekannt; Format aus
                    lib/service-contract.nix)'';
                };
                default = "";
                description = "Erwartetes RAM-Budget, z. B. \"512M\", \"1.5G\" oder \"\" (unbekannt).";
              };

              notes = lib.mkOption {
                type = lib.types.str;
                default = "";
                description = "Betriebsnotizen für Administratoren.";
              };
            };

            # --- QUELLEN & DOKUMENTATION (SOURCES) ---
            sources = {
              upstream = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = "Offizielle Dokumentation.";
              };

              repo = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = "Quellcode-Repository.";
              };

              nixos = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = "NixOS Wiki oder Nixpkgs Package Search.";
              };

              nixpkgsTest = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = "Referenz-Integrationstest in nixpkgs/nixos/tests.";
              };

              api = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = "API-Dokumentation / Swagger.";
              };
            };

            # --- ABGELEITETE SSoT-WERTE (Internal & Read-Only: aus framework.deriveService) ---
            port = lib.mkOption {
              type = lib.types.nullOr lib.types.port;
              internal = true;
              readOnly = true;
              default = derived.port;
              description = "Abgeleiteter TCP-Port; null bei transport = uds|none.";
            };

            derivedPort = lib.mkOption {
              type = lib.types.port;
              internal = true;
              readOnly = true;
              default = derived.derivedPort;
              description = "Dezimalrahmen-Port num * 10 (auch fuer UDS-Socket-Proxies).";
            };

            uid = lib.mkOption {
              type = lib.types.int;
              internal = true;
              readOnly = true;
              default = derived.uid;
              description = "Mathematisch abgeleitete Dienst-UID.";
            };

            primaryGid = lib.mkOption {
              type = lib.types.int;
              internal = true;
              readOnly = true;
              default = derived.primaryGid;
              description = "Mathematisch abgeleitete Primaer-GID (UPG = UID).";
            };

            sharedGid = lib.mkOption {
              type = lib.types.int;
              internal = true;
              readOnly = true;
              default = derived.sharedGid;
              description = "Projektweit geteilte Zusatzgruppe (media, GID 5000).";
            };

            stateDir = lib.mkOption {
              type = lib.types.nullOr lib.types.path;
              internal = true;
              readOnly = true;
              # ADR-0000 §4: kein Port-Suffix; null bei stateMode = stateless.
              default = derived.stateDir;
              description = "Standard-StateDirectory des Dienstes; null bei stateless.";
            };

            ip = lib.mkOption {
              type = lib.types.str;
              internal = true;
              readOnly = true;
              default = derived.ip;
              description = "Mathematisch abgeleitete Loopback-Adresse (127.0.(P·10+D).B).";
            };

            runtimeDir = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              internal = true;
              readOnly = true;
              default = derived.runtimeDir;
              description = "RuntimeDirectory (/run/<name>) fuer UDS-Dienste.";
            };

            udsPath = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              internal = true;
              readOnly = true;
              default = derived.udsPath;
              description = "Abgeleiteter Unix-Domain-Socket-Pfad (nur bei transport = uds).";
            };

            udsUrl = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              internal = true;
              readOnly = true;
              default = derived.udsUrl;
              description = "Basis-URL fuer UDS-Clients (http://localhost) oder null.";
            };
          };
        }
      )
    );
  };

  config = lib.mkIf cfg.enable {
    assertions =
      let
        allNums = lib.mapAttrsToList (_: m: m.num) cfg.manifest;
        hasDuplicateNums = lib.length allNums != lib.length (lib.unique allNums);
        duplicateNums = lib.filter (num: lib.length (lib.filter (n: n == num) allNums) > 1) (
          lib.unique allNums
        );
      in
      lib.flatten [
        # 0. Schema-Version Invariante (ADR-0010): schemaVersion muss 1 sein
        [
          {
            assertion = cfg.schemaVersion == 1;
            message = ''
              [mediNix/contract] Inkompatible Manifest-Schema-Version (${toString cfg.schemaVersion})!
              Erwartet wird Version 1 (ADR-0010).
            '';
          }
        ]
        (lib.mapAttrsToList (name: m: {
          assertion = m.schemaVersion == 1;
          message = ''
            [mediNix/manifest] Dienst '${name}' deklariert inkompatible schemaVersion = ${toString m.schemaVersion}!
            Erwartet wird Version 1 (ADR-0010).
          '';
        }) cfg.manifest)

        # 1. Monitoring Invariante: Wenn type == "http", muss ein healthPath angegeben sein
        (lib.mapAttrsToList (name: m: {
          assertion =
            !(
              m.enable && m.monitoring.enable && m.monitoring.type == "http" && m.monitoring.healthPath == null
            );
          message = ''
            [mediNix/manifest] Dienst '${name}' hat monitoring.type = "http", aber 'healthPath' ist null!
            -> Lösung: Setze medinix.manifest.${name}.monitoring.healthPath = "/..." (z. B. "/" oder "/health")
               oder wähle type = "tcp", "systemd" oder "none".
          '';
        }) cfg.manifest)

        # 2. Dezimalrahmen Invariante: num muss eine Dienstnummer sein (Dekade 1..8, Blatt 1..9)
        (lib.mapAttrsToList (name: m: {
          assertion = builtins.elem m.num df.validServiceNums;
          message = ''
            [mediNix/manifest] Dienst '${name}' nutzt num = ${toString m.num}.
            Der mediNix-Dezimalrahmen (ADR-0000) erlaubt nur Dienstnummern in Dekaden 1..8 mit Blaettern 1..9 (z. B. 511..589)!
          '';
        }) cfg.manifest)

        # 3. Kollisions-Invariante: Jede num darf nur einmal vergeben sein (ADR-0000 Port/UID-Eindeutigkeit)
        [
          {
            assertion = !hasDuplicateNums;
            message = ''
              [mediNix/manifest] Kollision im Dezimalrahmen: Doppelte 'num' im Manifest gefunden!
              Doppelte IDs: ${lib.concatMapStringsSep ", " toString duplicateNums}
              Jede Dienst-ID 'num' muss eindeutig sein (ADR-0000), da Port und UID (num * 10) daraus abgeleitet werden.
            '';
          }
        ]

        # 4. Metrik-Invariante: metrics.enable darf nicht mit metrics.type = "none" kombiniert werden
        (lib.mapAttrsToList (name: m: {
          assertion = (!m.metrics.enable) || (m.metrics.type != "none");
          message = "[mediNix/manifest] Dienst '${name}': metrics.enable darf nicht mit metrics.type = 'none' kombiniert werden.";
        }) cfg.manifest)

        # 5. Verdrahtungs-Invariante: jeder aktive Manifest-Daemon MUSS eine
        # Unit mit dem deklarierten Manifest-Unit-Namen besitzen und unter dem
        # abgeleiteten Benutzer laufen (UPG, ADR-0000 §4; ARCH-11).
        (lib.mapAttrsToList (name: m: {
          assertion =
            let
              unit = m.unitName;
              svc = config.systemd.services.${unit} or null;
            in
            !(m.enable && (m.hasDaemon or true)) || (svc != null && (svc.serviceConfig.User or name) == name);
          message = "[mediNix/manifest] Dienst '${name}': aktive Daemon-Unit fehlt oder laeuft nicht unter dem abgeleiteten Benutzer '${name}' (UPG, ADR-0000 §4).";
        }) cfg.manifest)

        # 6. Leaf-Slot-Invariante (ADR-0000 §2): Slot 0 ist die Block-ID eines
        # Ordners (Struktur/Engine) und traegt niemals einen Daemon.
        (lib.mapAttrsToList (name: m: {
          assertion = df.leafOf m.num != 0 || !(m.hasDaemon or true);
          message = "[mediNix/manifest] Dienst '${name}': Slot 0 ist reserviert (Block-ID, ADR-0000 §2) — hier ist kein Daemon zulaessig.";
        }) cfg.manifest)

        # 8. Versions-Ratsche (#119): kein Programm unter seine Major-
        # Version. Baseline-Eintrag + aktives Programm => packageVersion
        # Pflicht und >= minVersion; minVersion darf nicht unter Baseline.
        (lib.mapAttrsToList (name: m: {
          assertion =
            let
              e = ratchet.entryFor name;
            in
            e == null
            || !m.enable
            || (
              m.minVersion != null
              && lib.versionAtLeast m.minVersion e.minVersion
              && m.packageVersion != null
              && lib.versionAtLeast m.packageVersion m.minVersion
            );
          message = "[mediNix/version-ratchet] '${name}' unter Baseline oder ohne packageVersion (minVersion=${toString m.minVersion}, packageVersion=${toString m.packageVersion}). Kein Downgrade: vorwaerts fixen oder Programm entfernen (#119).";
        }) cfg.manifest)

        # 7. Ankreuzbogen-Invariante: die Auswahlfelder werden hier bewusst
        # GELESEN. NixOS-Typen sind lazy — ein types.enum auf einem Feld, das
        # niemand auswertet, feuert nie (gemessen 2026-10-15: ui.group = "Bogus"
        # lief durch, weil nur 582-gatus das Feld liest, und zwar nur fuer
        # aktiv ueberwachte Dienste). Diese Assertion erzwingt die Auswertung
        # fuer JEDEN Manifest-Eintrag, damit die Enums/Formate greifen.
        {
          assertion = lib.all (
            m:
            builtins.isString m.ui.group
            && builtins.isString m.ops.priority
            && builtins.isString m.ops.ramBudget
          ) (lib.attrValues cfg.manifest);
          message = "[mediNix/manifest] Ankreuzbogen verletzt: ui.group, ops.priority und ops.ramBudget muessen Zeichenketten aus der erlaubten Liste sein (siehe lib/service-contract.nix).";
        }
      ];
  };
}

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
in
{
  options.medinix.schemaVersion = lib.mkOption {
    type = lib.types.int;
    default = 1;
    description = "Version des mediNix-Manifest-Vertrags (ADR-0010).";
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
          regEntry = df.services.${name} or null;
          svcView =
            if regEntry != null then
              regEntry
            else
              df.deriveService {
                id = name;
                inherit (config) num;
                transport = "tcp";
                stateMode = "stateful";
                unitName = name;
                realization = "module";
              };
        in
        {
          options = {
            schemaVersion = lib.mkOption {
              type = lib.types.int;
              default = 1;
              description = "Version des mediNix-Manifest-Vertrags (ADR-0010).";
            };

            enable = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = "Aktivierungsstatus des Dienstes im Gesamtsystem.";
            };

            hasDaemon = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = "Gibt an, ob der Dienst einen eigenen systemd-Daemon besitzt (false für statische SPAs ohne systemd-Daemon).";
            };

            # --- PFLICHTFELDER (Kein Default: Fehlt die Angabe, bricht die Eval ab) ---
            num = lib.mkOption {
              type = lib.types.int;
              example = 551;
              description = "3-stellige Dezimalrahmen-ID (z. B. 551 -> Port 5510, UID 5510).";
            };

            accessGroup = lib.mkOption {
              type = lib.types.enum [
                "stream"
                "internal"
                "public"
                "idp"
                "none"
              ];
              description = "Routing-Klasse im Chameleon-Caddy (511).";
            };

            customConfig = lib.mkOption {
              type = lib.types.str;
              default = "";
              description = "Optionale Caddyfile-Direktiven für diesen Dienst.";
            };

            allowUnauthenticated = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = "Erlaubt WAN-Zugriff ohne forward_auth für public-Dienste.";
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
                und ergaenzt "media" (GID 5000) nach der Dekaden-Regel; hier steht nur,
                was darueber hinaus noetig ist.
              '';
            };

            needsSharedGroup = lib.mkOption {
              type = lib.types.nullOr lib.types.bool;
              default = null;
              description = ''
                Expliziter Override der Dekaden-Regel (hat Vorrang vor needsMediaGroup).
                null = Dekaden-Regel (3/4/5/7 erhalten "media").
              '';
            };

            needsMediaGroup = lib.mkOption {
              type = lib.types.nullOr lib.types.bool;
              default = null;
              description = ''
                Expliziter Override der Dekaden-Regel. null = Dekaden-Regel;
                true = Dienst braucht die geteilte Gruppe "media" (GID 5000).
              '';
            };

            # --- MONITORING (Gatus / Health-Checks) ---
            monitoring = {
              enable = lib.mkOption {
                type = lib.types.bool;
                default = true;
                description = "Gatus-Monitoring für diesen Dienst aktivieren.";
              };

              type = lib.mkOption {
                type = lib.types.enum [
                  "http"
                  "tcp"
                  "systemd"
                  "none"
                ];
                default = "http";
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
                default = null;
                example = "/health";
                description = "HTTP-Pfad für den Healthcheck. Pflicht wenn type == 'http'.";
              };

              expectedStatus = lib.mkOption {
                type = lib.types.int;
                default = 200;
                description = "Erwarteter HTTP-Statuscode (z. B. 200 oder 302).";
              };
            };

            # --- METRICS (Prometheus Exporter) ---
            metrics = {
              enable = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Prometheus-Metriken aktivieren.";
              };

              type = lib.mkOption {
                type = lib.types.enum [
                  "exportarr"
                  "native"
                  "none"
                ];
                default = "none";
                description = "Art des Metriken-Exporters (exportarr, native, none).";
              };
            };

            # --- ARR STACK & PROVISIONING (538) ---
            arr = {
              role = lib.mkOption {
                type = lib.types.enum [
                  "none"
                  "media-manager"
                  "indexer"
                  "downloader"
                ];
                default = "none";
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
                type =
                  lib.types.enum [
                    "Media"
                    "Acquisition"
                    "Transfer"
                    "Observability"
                    "Security"
                  ]
                  // {
                    description = ''
                      one of "Media", "Acquisition", "Transfer", "Observability", "Security"
                      (neue Kategorie? in lib/service-contract.nix unter ui.group ergaenzen)'';
                  };
                default = "Media";
                description = ''
                  Kategorie auf der Landingpage und in Gatus (Ankreuzbogen:
                  geschlossene Liste). Die Werte stammen aus den bestehenden
                  Manifest-Eintraegen; eine neue Kategorie wird hier bewusst
                  ergaenzt statt stillschweigend erfunden.
                '';
              };

              showOnLanding = lib.mkOption {
                type = lib.types.bool;
                default = true;
                description = "Dienst auf der Landingpage darstellen (nur bei stream/public wirksam).";
              };
            };

            # --- OPERATIONAL METADATA (OPS) ---
            ops = {
              priority = lib.mkOption {
                type =
                  lib.types.enum [
                    "low"
                    "medium"
                    "high"
                  ]
                  // {
                    description = ''
                      one of "low", "medium", "high" (neue Stufe? in
                      lib/service-contract.nix unter ops.priority ergaenzen)'';
                  };
                default = "medium";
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
              default = svcView.port;
              description = "Abgeleiteter TCP-Port; null bei transport = uds|none.";
            };

            uid = lib.mkOption {
              type = lib.types.int;
              internal = true;
              readOnly = true;
              default = svcView.uid;
              description = "Mathematisch abgeleitete Dienst-UID.";
            };

            stateDir = lib.mkOption {
              type = lib.types.nullOr lib.types.path;
              internal = true;
              readOnly = true;
              # ADR-0000 §4: kein Port-Suffix; null bei stateMode = stateless.
              default = svcView.stateDir;
              description = "Standard-StateDirectory des Dienstes; null bei stateless.";
            };

            ip = lib.mkOption {
              type = lib.types.str;
              internal = true;
              readOnly = true;
              default = svcView.ip;
              description = "Mathematisch abgeleitete Loopback-Adresse (127.0.(P·10+D).B).";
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

        # 2. Dezimalrahmen Invariante: num muss im Bereich 500..599 liegen (ADR-0000)
        (lib.mapAttrsToList (name: m: {
          assertion = m.num >= 500 && m.num <= 599;
          message = ''
            [mediNix/manifest] Dienst '${name}' nutzt num = ${toString m.num}.
            Der mediNix-Dezimalrahmen (ADR-0000) erlaubt für Projekt 5 nur Nummern zwischen 500 und 599!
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

        # 5. Verdrahtungs-Invariante: die abgeleitete Identitaet muss auch BENUTZT
        # werden. Die fruehere Pruefung ("port == num * 10") war tautologisch —
        # port und uid werden readOnly aus num abgeleitet und koennen nie
        # abweichen. Geprueft wird jetzt, dass die Unit wirklich unter dem
        # abgeleiteten Benutzer laeuft (UPG).
        (lib.mapAttrsToList (name: _: {
          assertion =
            (config.systemd.services.${name} or { }) == { }
            || (config.systemd.services.${name}.serviceConfig.User or name) == name;
          message = "[mediNix/manifest] Dienst '${name}': die Unit laeuft nicht unter dem abgeleiteten Benutzer '${name}' (UPG, ADR-0000 §4).";
        }) cfg.manifest)

        # 6. Leaf-Slot-Invariante (ADR-0000 §2): Slot 0 ist die Block-ID eines
        # Ordners (Struktur/Engine) und traegt niemals einen Daemon.
        (lib.mapAttrsToList (name: m: {
          assertion = (m.num - (m.num / 10) * 10) != 0 || !(m.hasDaemon or true);
          message = "[mediNix/manifest] Dienst '${name}': Slot 0 ist reserviert (Block-ID, ADR-0000 §2) — hier ist kein Daemon zulaessig.";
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

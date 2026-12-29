# ---
# id: "gatus"
# kind: module
# num: 582
# title: "Gatus — Health Dashboard (Manifest-Konsument, Service 582)"
# status: active
# anchors: ["andon", "least-privilege", "defense-in-depth"]
# upstream: "github:TwiN/gatus"
# changelog: "https://github.com/TwiN/gatus/releases"
# version_source: "nixpkgs"
# provides: ["gatus"]
# package: "gatus"
# ---
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix.gatus;
  svc = config.medinix;
  active = svc.observability.central.active && cfg.enable;
  df = import ../lib/framework.nix { inherit lib; };
  manifest = config.medinix.manifest or { };
  meta = manifest.gatus or { };
  services = df.deriveServicesWithRoot (config.medinix.host.stateRoot or "/var/lib") manifest;

  inherit (meta)
    port
    uid
    ip
    sharedGid
    stateDir
    ;

  # Aktive und überwachbare Dienste aus dem Manifest filtern
  activeServices = lib.filterAttrs (
    _: m: m.enable && m.monitoring.enable && m.monitoring.type != "none"
  ) manifest;

  ntfyReg = services.ntfy or { };
  # `medinix.ntfy` existiert nicht (die Option liegt unter observability);
  # `svc.ntfy.enable or false` war deshalb immer false und haengte an keinen
  # Endpunkt einen Alarm. Ein Name, eine Quelle.
  ntfyEnabled = active && (svc.observability.ntfy.enable or false);

  # 1. HTTP-Endpunkte generieren (S-13: UDS-Dienste wie Navidrome über Caddy-vHost mit Host-Header abfragen)
  httpEndpoints = lib.mapAttrsToList (
    name: m:
    let
      isUds = (m.transport or "tcp") == "uds";
      domain = svc.host.domain;
      hostHeader = if domain != null then "${name}.${domain}" else "${name}.lan";
      url =
        if isUds then
          "http://${svc.host.lanIp}:80${m.monitoring.healthPath}"
        else
          "http://${m.ip}:${toString m.port}${m.monitoring.healthPath}";
      headers = lib.optionalAttrs isUds {
        Host = hostHeader;
      };
    in
    {
      name = m.ui.title;
      group = m.ui.group;
      inherit url;
      interval = "30s";
      conditions = [
        "[STATUS] == ${toString m.monitoring.expectedStatus}"
      ];
      alerts = lib.optional ntfyEnabled {
        type = "ntfy";
      };
    }
    // lib.optionalAttrs (headers != { }) {
      inherit headers;
    }
  ) (lib.filterAttrs (_: m: m.monitoring.type == "http") activeServices);

  # 2. TCP-Socket-Pings generieren
  tcpEndpoints = lib.mapAttrsToList (_: m: {
    name = m.ui.title;
    group = m.ui.group;
    url = "tcp://${m.ip}:${toString m.port}";
    interval = "30s";
    conditions = [
      "[CONNECTED] == true"
    ];
    alerts = lib.optional ntfyEnabled {
      type = "ntfy";
    };
  }) (lib.filterAttrs (_: m: m.monitoring.type == "tcp" && m.port != null) activeServices);

  overlookEndpoints = lib.optionals ((svc.overlook.enable or false) && (services ? overlook)) [
    {
      name = "Overlook Sources";
      group = "Observability";
      url = "http://${services.overlook.ip}:${toString services.overlook.port}/checks/sources";
      interval = "30s";
      conditions = [
        "[STATUS] == 200"
      ];
      alerts = lib.optional ntfyEnabled {
        type = "ntfy";
      };
    }
  ];

  allEndpoints = httpEndpoints ++ tcpEndpoints ++ overlookEndpoints;

  # ── mergerfs-Pool-Health (ADR-57) ──────────────────────────────────────
  # Ein Pool, der gemountet ist, aber einen Branch verloren hat, sieht fuer
  # den Mover wie eine fast volle Platte aus: er schreibt weiter, nur nicht
  # mehr dorthin, wo Platz waere. Alles hier wird aus der Config abgeleitet
  # (`fileSystems` + `storage.backends`) — keine hartkodierte Pfadliste.
  #
  # Gatus 5.38 kann keine lokalen Kommandos ausfuehren (nur HTTP/TCP/SSH;
  # `command` gibt es dort nicht). Deshalb der native Weg: `external-endpoints`
  # plus ein Timer, der das Ergebnis per Push-API meldet. Der Push-API-Port
  # ist derselbe Gatus-Port, der nur lokal erreichbar sein soll.
  storageCfg = svc.storage;
  shOpt = cfg.storageHealth;

  # #252: the push token must never be interpolated into a store script,
  # the generated Gatus config, or curl argv. Two modes, exactly one
  # token source each:
  #   * tokenCredential set: sealed systemd credential (ADR-521), read at
  #     runtime from $CREDENTIALS_DIRECTORY by both units; the Gatus
  #     config only carries the ${MEDINIX_GATUS_STORAGE_TOKEN} placeholder
  #     that Gatus expands from its environment.
  #   * tokenCredential null: the public local default below. It is not a
  #     secret (it only flips dashboard status on the local endpoint) and
  #     the assertion in the config section pins `token` to it, so a
  #     custom plaintext token can no longer leak into the store.
  localToken = "mediNix-dashboard-local";
  inherit (shOpt) tokenCredential;
  useTokenCredential = tokenCredential != null;
  gatusTokenValue = if useTokenCredential then "\${MEDINIX_GATUS_STORAGE_TOKEN}" else localToken;

  # Shell fragment resolving $token for the pool-health push. Generated
  # per mode so the credential-mode script contains no token at all and
  # the default-mode script contains only the public local default.
  storageTokenSource =
    if useTokenCredential then
      ''
        if [ -z "''${CREDENTIALS_DIRECTORY:-}" ] || [ ! -r "$CREDENTIALS_DIRECTORY/gatus-storage-token" ]; then
          echo "WARN: gatus-storage-token credential missing; Gatus push skipped" >&2
          token=""
        else
          token="$(cat "$CREDENTIALS_DIRECTORY/gatus-storage-token")"
        fi
      ''
    else
      ''
        # Public local default (asserted non-secret, #252): not a credential.
        token=${lib.escapeShellArg localToken}
      '';

  # Branches eines Pools: `device = "/mnt/a:/mnt/b"` (NixOS-Konvention) oder
  # die mergerfs-Option `branches=/mnt/a:/mnt/b`.
  branchesOf =
    fs:
    let
      fromOpts = lib.concatMapStringsSep ":" (o: lib.removePrefix "branches=" o) (
        builtins.filter (lib.hasPrefix "branches=") (fs.options or [ ])
      );
      raw = if fromOpts != "" then fromOpts else toString (fs.device or "");
      parts = lib.splitString ":" (builtins.replaceStrings [ "," ] [ ":" ] raw);
    in
    builtins.filter (b: b != "") (map (b: lib.removeSuffix "/" b) parts);

  # Ein Branch ist entweder selbst ein Mount, ein Verzeichnis mit mehreren
  # Kind-Mounts (JBOD: /mnt/tier-c/disk1 …) oder ein reines Verzeichnis auf
  # einem grossen Mount. Daraus folgt, was geprueft werden MUSS.
  checksForBranch =
    branch:
    let
      parent = lib.removeSuffix "/" (lib.removeSuffix "*" branch);
      childMounts = builtins.filter (mp: mp != parent && lib.hasPrefix (parent + "/") mp) (
        builtins.attrNames config.fileSystems
      );
    in
    if builtins.hasAttr branch config.fileSystems then
      [
        {
          path = branch;
          mustBeMount = true;
        }
      ]
    else if childMounts != [ ] then
      map (mp: {
        path = mp;
        mustBeMount = true;
      }) childMounts
    else
      [
        {
          path = parent;
          mustBeMount = false;
        }
      ];

  # Nur Pools, die mediNix kennt: mediaRoot ist der Pool ODER ein Backend
  # liegt als Branch darin. Fremde mergerfs-Mounts des Hosts bleiben unberuehrt.
  knownBackends = builtins.filter (b: b != "") [
    (storageCfg.backends.hot or "")
    (storageCfg.backends.cold or "")
  ];

  pools =
    lib.mapAttrsToList
      (
        mp: fs:
        let
          branches = branchesOf fs;
          slug = lib.removePrefix "-" (lib.replaceStrings [ "/" "." " " ] [ "-" "-" "-" ] (lib.toLower mp));
          checks = lib.concatMap checksForBranch branches;
        in
        {
          inherit mp branches checks;
          name = "mergerfs-${slug}";
          key = "storage_mergerfs-${slug}";
        }
      )
      (
        lib.filterAttrs (
          mp: fs:
          (fs.fsType or "") == "fuse.mergerfs"
          && (
            toString storageCfg.mediaRoot == mp
            || builtins.any (b: builtins.elem b (branchesOf fs)) knownBackends
          )
        ) config.fileSystems
      );

  # Gatus-Konfiguration. Bewusst NICHT ueber services.gatus: das Upstream-Modul
  # setzt DynamicUser = true (verletzt die locked_invariants: DynamicUser = false,
  # UID = Port = 5820) und bindet standardmaessig Port 8080 statt 5820.
  gatusConfig = {
    web = {
      address = ip;
      inherit port;
    };
    metrics = true;
    ui = {
      title = "mediNix Status";
      header = "mediNix Infrastructure Health";
    };
    endpoints = allEndpoints;
    # Ohne Provider-Block kennt Gatus den Typ "ntfy" nicht und verwirft die
    # Alarme still. Der Dienst lauscht nur auf dem Unix-Socket; fuer Gatus
    # (Go-HTTP-Client, kein UDS) steht deshalb die Loopback-Bruecke unten.
    alerting = lib.optionalAttrs ntfyEnabled {
      ntfy = {
        url = "http://${ntfyReg.ip}:${toString ntfyReg.derivedPort}";
        topic = svc.observability.ntfy.topic;
        priority = 3;
        default-alert = {
          enabled = true;
          failure-threshold = 2;
          success-threshold = 2;
        };
      };
    };
    # Pool-Health kommt per Push (siehe unten), nicht per HTTP-Probe: Gatus
    # kennt keinen lokalen Kommando-Endpunkt. `heartbeat` laesst den Endpunkt
    # fehlschlagen, wenn der Timer gar nicht mehr laeuft — ein toter Check
    # darf nicht als "gruen" durchgehen.
    "external-endpoints" = map (pool: {
      inherit (pool) name;
      group = "storage";
      # Secret origin (#252): sealed credential via environment expansion
      # (tokenCredential), or the asserted public local default. Never a
      # host-supplied plaintext token in this generated config.
      token = gatusTokenValue;
      heartbeat.interval = "15m";
      alerts = lib.optional ntfyEnabled {
        type = "ntfy";
      };
    }) pools;
  };

  # Gatus itself needs the token to check pushes. With a sealed
  # credential, a thin wrapper exports it from $CREDENTIALS_DIRECTORY
  # into the environment (owner/root-only via /proc/<pid>/environ, never
  # store or argv) and Gatus expands the placeholder in its config.
  # Without a credential the plain binary runs, as before.
  gatusExec =
    if useTokenCredential then
      "${
        pkgs.writeShellApplication {
          name = "gatus-with-storage-token";
          runtimeInputs = [ pkgs.coreutils ];
          text = ''
            cred="''${CREDENTIALS_DIRECTORY:-}/gatus-storage-token"
            if [ -z "''${CREDENTIALS_DIRECTORY:-}" ] || [ ! -r "$cred" ]; then
              echo "gatus: gatus-storage-token credential missing (fail-closed, #252)" >&2
              exit 1
            fi
            MEDINIX_GATUS_STORAGE_TOKEN="$(cat "$cred")"
            if [ -z "$MEDINIX_GATUS_STORAGE_TOKEN" ]; then
              echo "gatus: gatus-storage-token credential is empty (fail-closed, #252)" >&2
              exit 1
            fi
            export MEDINIX_GATUS_STORAGE_TOKEN
            exec ${pkgs.gatus}/bin/gatus "$@"
          '';
        }
      }/bin/gatus-with-storage-token"
    else
      "${pkgs.gatus}/bin/gatus";

  # Pool-Health-Skript je Pool (Geruest, #232): Token-Logik unveraendert.
  poolHealthCheck =
          pool:
          let
            check = pkgs.writeShellApplication {
              name = "mediNix-pool-${pool.name}";
              runtimeInputs = [
                pkgs.coreutils
                pkgs.util-linux
                pkgs.curl
              ];
              text = ''
                set -uo pipefail
                errors=""
                if ! mountpoint -q ${lib.escapeShellArg pool.mp}; then
                  errors="pool ${pool.mp} not mounted;"
                else
                ${lib.concatMapStringsSep "\n" (
                  c:
                  if c.mustBeMount then
                    ''
                      mountpoint -q ${lib.escapeShellArg c.path} || errors="$errors ${c.path} not mounted;"
                    ''
                  else
                    ''
                      [ -d ${lib.escapeShellArg c.path} ] || errors="$errors ${c.path} missing;"
                    ''
                ) pool.checks}
                fi

                if [ -n "$errors" ]; then
                  echo "FAIL: $errors" >&2
                  success=false
                else
                  echo "OK: ${pool.name} (${toString (builtins.length pool.branches)} branches)"
                  success=true
                fi

                ${storageTokenSource}
                # Token via curl config on stdin (#252): never in the store
                # script and never in argv (/proc/<pid>/cmdline). The
                # charset check keeps the quoted config value unambiguous;
                # an unusable token skips the push and the Gatus heartbeat
                # turns the endpoint red instead of silently staying green.
                case "$token" in
                  ""|*[!A-Za-z0-9._~+/=-]*)
                    echo "WARN: storage-health token empty or unsafe; Gatus push skipped (${pool.key})" >&2
                    ;;
                  *)
                    printf 'header = "Authorization: Bearer %s"\n' "$token" \
                      | curl --config - -fsS -m 5 -X POST -G \
                          --data-urlencode "success=$success" \
                          --data-urlencode "error=$errors" \
                          ${lib.escapeShellArg "http://${ip}:${toString port}/api/v1/endpoints/${pool.key}/external"} \
                      || echo "WARN: Gatus push failed (${pool.key})" >&2
                    ;;
                esac

                [ "$success" = true ]
              '';
            };
          in
          "${check}/bin/mediNix-pool-${pool.name} || true";

  # Unit ueber die Factory: Hardening-Profil + StateDirectory an einer Stelle.
  conn = import ../lib/service-factory.nix { inherit lib config pkgs; };
in
{
  # _0 foundation
  options.medinix.gatus = {
    enable = lib.mkEnableOption "Gatus Health-Monitoring Dashboard";
    storageHealth = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Prueft jeden als `fuse.mergerfs` deklarierten Pool, der zu
          `storage.mediaRoot` oder `storage.backends` gehoert: ist der Pool
          gemountet, und sind alle erwarteten Branches da? Meldet das Ergebnis
          an einen Gatus-`external-endpoint` (Push-API), damit ein
          weggebrochener Branch nicht still wie eine volle Platte aussieht.
        '';
      };
      interval = lib.mkOption {
        type = lib.types.str;
        default = "5m";
        description = "systemd-Timer-Intervall der Pool-Pruefung.";
      };
      token = lib.mkOption {
        type = lib.types.str;
        default = localToken;
        description = ''
          Public local default token for the Gatus push API. This is not a
          secret: it only flips dashboard status on the local endpoint.
          Since #252 any other value fails evaluation (assertion below),
          because a plaintext token would land in the world-readable Nix
          store (generated script and Gatus config) and in curl argv.
          For a real secret, seal it and set `tokenCredential` instead;
          leave this option at its default.
        '';
      };
      tokenCredential = lib.mkOption {
        type = lib.types.nullOr (lib.types.strMatching "^/.+");
        default = null;
        description = ''
          Absolute path **string** (quoted) to the sealed systemd
          credential (ADR-521) holding the Gatus push token, sealed with
          `--name=gatus-storage-token`. Loaded via
          `LoadCredentialEncrypted` into both the gatus unit (exported to
          Gatus via environment expansion in its config) and the
          mediNix-storage-health unit (read from $CREDENTIALS_DIRECTORY,
          handed to curl via `--config -` on stdin). The token never
          enters the Nix store or any argv. Null (default) keeps the
          asserted public local default token; set this before exposing
          Gatus beyond the local endpoint. Do not pass an unquoted Nix
          path literal: Nix would copy the secret into the store.
        '';
      };
    };
  };

  options.medinix.ports.gatus = lib.mkOption {
    type = lib.types.port;
    default =
      (df.deriveIdentity "gatus" ((import ../lib/programm-register.nix).numOf "gatus")).derivedPort;
    description = "Port für gatus (Num × 10, ADR-50).";
  };

  # _2 security
  config = lib.mkMerge [
    (lib.mkIf active {
      users.groups.media.gid = sharedGid;

      # Konfiguration deklarativ ablegen; Gatus liest sie ueber GATUS_CONFIG_PATH.
      environment.etc."gatus/config.yaml".source =
        (pkgs.formats.yaml { }).generate "gatus-config.yaml"
          gatusConfig;
    })

    # _8 observability
    # ── 1. Eigener Manifest-Eintrag (Gatus überwacht sich selbst nicht rekursiv)
    {
      medinix.manifest.gatus = {
        packageVersion = pkgs.gatus.version;
        enable = active;
        num = (import ../lib/programm-register.nix).numOf "gatus";
        unitName = "gatus";
        transport = "tcp";
        stateMode = "stateful";
        realization = "module";
        hardeningProfile = "base";
        accessGroup = "internal";

        ui = {
          title = "Gatus";
          description = "Service Health & Uptime Dashboard";
          icon = "gatus";
          group = "Observability";
        };

        monitoring = {
          enable = false; # Selbstreferenzielle Prüfung vermeiden
          type = "none";
        };

        ops = {
          priority = "high";
          ramBudget = "128M";
          notes = "Zentraler Health-Monitor. Reines Go-Binary.";
        };
      };
    }

    # ── 2. Laufzeit-Konfiguration ──────────────────────────────────────────
    (lib.mkIf active {
      # ── Pool-Health: ein Oneshot je Lauf, ein Push je Pool ─────────────
      # Jedes Skript meldet sein eigenes Ergebnis und endet mit seinem
      # Status; der Timer-Aufruf ignoriert den Rueckgabewert (`|| true`),
      # damit ein einzelner roter Pool nicht die ganze Unit rot macht —
      # Alarmierung laeuft ueber Gatus/ntfy, nicht ueber systemd-Fehler.
      systemd.services.mediNix-storage-health = lib.mkIf (shOpt.enable && pools != [ ]) {
        description = "mergerfs pool health → Gatus external endpoints";
        path = [
          pkgs.util-linux
          pkgs.curl
        ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = false;
        }
        // lib.optionalAttrs useTokenCredential {
          LoadCredentialEncrypted = [ "gatus-storage-token:${tokenCredential}" ];
        };
        script = lib.concatMapStringsSep "\n" poolHealthCheck pools;
      };

      systemd.timers.mediNix-storage-health = lib.mkIf (shOpt.enable && pools != [ ]) {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = "2m";
          OnUnitActiveSec = shOpt.interval;
        };
      };
    })

    # Nativ statt services.gatus (siehe gatusConfig oben). ownsAccount = false:
    # users.users.gatus, UPG-Group und StateDirectory besitzt die Engine.
    # Die Factory liefert ein ganzes Config-Fragment (systemd.* + medinix.*),
    # deshalb wird sie als eigener Block in mkMerge gemergt, nicht zugewiesen.
    # Hinweis: ICMP-Pruefungen wuerden CAP_NET_RAW brauchen (AmbientCapabilities
    # + CapabilityBoundingSet); die generierten Endpunkte sind HTTP/TCP.
    (lib.mkIf active (conn {
      name = "gatus";
      ownsAccount = false;
      inherit uid stateDir;
      execStart = gatusExec;
      profile = "base";
      extraConfig = {
        Environment = [ "GATUS_CONFIG_PATH=/etc/gatus/config.yaml" ];
      }
      // lib.optionalAttrs useTokenCredential {
        LoadCredentialEncrypted = [ "gatus-storage-token:${tokenCredential}" ];
      };
    }))

    # Gatus erreicht ntfy ueber die Loopback-Bruecke (ntfy-http.socket).
    (lib.mkIf (active && ntfyEnabled) {
      systemd.services.gatus.wants = [ "ntfy-http.socket" ];
      systemd.services.gatus.after = [ "ntfy-http.socket" ];
    })

    # _9 guardrails
    # #252 guardrail: a custom plaintext token would be baked into the
    # generated store script/config and curl argv. Fail closed with the
    # migration path instead of silently leaking or silently ignoring it.
    (lib.mkIf active {
      assertions = [
        {
          assertion = shOpt.token == localToken;
          message = ''
            [mediNix/582] medinix.gatus.storageHealth.token must stay at the
            public local default "${localToken}" (#252).
            What: a custom plaintext token would land in the world-readable
            Nix store (pool-health script, generated Gatus config) and in
            curl argv.
            How: seal the token with
              systemd-creds encrypt --name=gatus-storage-token - /var/lib/medinix/secrets/gatus-storage-token.encrypted
            and set medinix.gatus.storageHealth.tokenCredential to that
            path (quoted string), then remove the token override.
          '';
        }
      ];
    })
  ];
}

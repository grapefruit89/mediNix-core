# ---
# id: "gatus"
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
  reg = (import ../50-core/500-framework.nix { inherit lib; }).services.gatus;

  inherit (reg)
    num
    port
    uid
    sharedGid
    stateDir
    ;

  # Aktive und überwachbare Dienste aus dem Manifest filtern
  activeServices = lib.filterAttrs (
    _: m: m.enable && m.monitoring.enable && m.monitoring.type != "none"
  ) config.medinix.manifest;

  svcRegistry = (import ../50-core/500-framework.nix { inherit lib; }).services;
  ntfyReg = svcRegistry.ntfy;
  # `medinix.ntfy` existiert nicht (die Option liegt unter observability);
  # `svc.ntfy.enable or false` war deshalb immer false und haengte an keinen
  # Endpunkt einen Alarm. Ein Name, eine Quelle.
  ntfyEnabled = svc.observability.ntfy.enable or false;

  # 1. HTTP-Endpunkte generieren (S-13: UDS-Dienste wie Navidrome über Caddy-vHost mit Host-Header abfragen)
  httpEndpoints = lib.mapAttrsToList (
    name: m:
    let
      regEntry = svcRegistry.${name} or { };
      isUds = regEntry.uds_socket or false;
      domain = svc.host.domain;
      hostHeader = if domain != null then "${name}.${domain}" else "${name}.lan";
      url =
        if isUds then
          "http://127.0.0.1:80${m.monitoring.healthPath}"
        else
          "http://127.0.0.1:${toString m.port}${m.monitoring.healthPath}";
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
    url = "tcp://127.0.0.1:${toString m.port}";
    interval = "30s";
    conditions = [
      "[CONNECTED] == true"
    ];
    alerts = lib.optional ntfyEnabled {
      type = "ntfy";
    };
  }) (lib.filterAttrs (_: m: m.monitoring.type == "tcp") activeServices);

  overlookEndpoints = lib.optionals (svc.overlook.enable or false) [
    {
      name = "Overlook Sources";
      group = "Observability";
      url = "http://127.0.0.1:${toString svcRegistry.overlook.port}/checks/sources";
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
      address = "127.0.0.1";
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
        url = "http://127.0.0.1:${toString ntfyReg.port}";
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
      inherit (shOpt) token;
      heartbeat.interval = "15m";
      alerts = lib.optional ntfyEnabled {
        type = "ntfy";
      };
    }) pools;
  };

  # Unit ueber die Factory: Hardening-Profil + StateDirectory an einer Stelle.
  conn = import ../50-core/service-factory.nix { inherit lib config pkgs; };
in
{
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
        default = "mediNix-dashboard-local";
        description = ''
          Bearer-Token fuer die Gatus-Push-API. Bewusst kein Secret: der
          Endpunkt aendert nur den Dashboard-Status, Gatus lauscht lokal und
          der Token steht ohnehin im generierten Store-Skript. Wer Gatus je
          nach aussen verlegt, muss ihn ersetzen.
        '';
      };
    };
  };

  config = lib.mkMerge [
    # ── 1. Eigener Manifest-Eintrag (Gatus überwacht sich selbst nicht rekursiv)
    {
      medinix.manifest.gatus = {
        inherit (cfg) enable;
        inherit num;
        accessGroup = "internal";
        extraGroups = [ "media" ];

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
    (lib.mkIf cfg.enable {
      users.groups.media.gid = sharedGid;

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
        };
        script = lib.concatMapStringsSep "\n" (
          pool:
          let
            check = pkgs.writeShellApplication {
              name = "mediNix-pool-${pool.name}";
              runtimeInputs = [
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

                curl -fsS -m 5 -X POST -G                   -H ${lib.escapeShellArg "Authorization: Bearer ${shOpt.token}"} \
                  --data-urlencode "success=$success" \
                  --data-urlencode "error=$errors" \
                  ${lib.escapeShellArg "http://127.0.0.1:${toString port}/api/v1/endpoints/${pool.key}/external"} \
                  || echo "WARN: Gatus push failed (${pool.key})" >&2

                [ "$success" = true ]
              '';
            };
          in
          "${check}/bin/mediNix-pool-${pool.name} || true"
        ) pools;
      };

      systemd.timers.mediNix-storage-health = lib.mkIf (shOpt.enable && pools != [ ]) {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = "2m";
          OnUnitActiveSec = shOpt.interval;
        };
      };

      # Konfiguration deklarativ ablegen; Gatus liest sie ueber GATUS_CONFIG_PATH.
      environment.etc."gatus/config.yaml".source =
        (pkgs.formats.yaml { }).generate "gatus-config.yaml"
          gatusConfig;

      # Gatus kann keinen Unix-Socket ansprechen (Go-HTTP-Client). Statt ntfy
      # wieder auf TCP lauschen zu lassen, gibt es eine reine Loopback-Bruecke:
      # socket-proxyd haengt am Socket und leitet jede Verbindung an den
      # ntfy-UDS. Nur 127.0.0.1, nur solange Gatus und ntfy laufen.
      systemd.sockets."ntfy-http" = lib.mkIf ntfyEnabled {
        description = "Loopback-HTTP-Bruecke zu ntfy (nur fuer Gatus)";
        wantedBy = [ "sockets.target" ];
        socketConfig = {
          ListenStream = "127.0.0.1:${toString ntfyReg.port}";
          Accept = false;
        };
      };

      systemd.services."ntfy-http" = lib.mkIf ntfyEnabled {
        description = "socket-proxyd: 127.0.0.1:${toString ntfyReg.port} -> ${ntfyReg.uds_path}";
        requires = [ "ntfy-http.socket" ];
        after = [ "ntfy.service" ];
        serviceConfig = {
          ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd --exit-idle-time=10min ${ntfyReg.uds_path}";
          User = "ntfy";
          Group = "ntfy";
          SupplementaryGroups = [ "ntfy" ];
          CapabilityBoundingSet = "";
          AmbientCapabilities = "";
          NoNewPrivileges = true;
          ProtectSystem = "strict";
          ProtectHome = true;
          PrivateTmp = true;
          PrivateDevices = true;
          ProtectKernelTunables = true;
          ProtectKernelModules = true;
          ProtectControlGroups = true;
          ProtectClock = true;
          ProtectKernelLogs = true;
          ProtectHostname = true;
          RestrictNamespaces = true;
          LockPersonality = true;
          MemoryDenyWriteExecute = true;
          RestrictSUIDSGID = true;
          RestrictRealtime = true;
          RestrictAddressFamilies = [
            "AF_INET"
            "AF_INET6"
            "AF_UNIX"
          ];
          SystemCallFilter = [
            "@system-service"
            "~@privileged"
            "~@resources"
          ];
          SystemCallArchitectures = "native";
          UMask = "0077";
          IPAddressDeny = "any";
          IPAddressAllow = [ "localhost" ];
        };
      };
    })

    # Nativ statt services.gatus (siehe gatusConfig oben). ownsAccount = false:
    # users.users.gatus, UPG-Group und StateDirectory besitzt die Engine.
    # Die Factory liefert ein ganzes Config-Fragment (systemd.* + medinix.*),
    # deshalb wird sie als eigener Block in mkMerge gemergt, nicht zugewiesen.
    # Hinweis: ICMP-Pruefungen wuerden CAP_NET_RAW brauchen (AmbientCapabilities
    # + CapabilityBoundingSet); die generierten Endpunkte sind HTTP/TCP.
    (lib.mkIf cfg.enable (conn {
      name = "gatus";
      ownsAccount = false;
      inherit uid stateDir;
      execStart = "${pkgs.gatus}/bin/gatus";
      profile = "base";
      extraConfig = {
        Environment = [ "GATUS_CONFIG_PATH=/etc/gatus/config.yaml" ];
      };
    }))
  ];
}

# ---
# id: "crowdsec"
# kind: module
# num: 516
# title: "CrowdSec — Edge-IPS (Engine + Firewall-Bouncer)"
# status: "active"
# anchors: ["defense-in-depth", "poka-yoke", "least-privilege", "site-reliability-engineering"]
# upstream: "github:crowdsecurity/crowdsec"
# changelog: "https://github.com/crowdsecurity/crowdsec/releases"
# version_source: "nixpkgs"
# provides: ["crowdsec"]
# requires: ["framework", "ingress-access", "service-factory", "caddy"]
# package: "crowdsec"
# ---
# 51-access/516-crowdsec.nix — CrowdSec Edge-IPS
# ADR-51: genau EIN Edge-Bouncer (ADR-0000 §3, _1 = Access).
#
# Was hier passiert:
#   Engine  (nativ: services.crowdsec) liest die Caddy-Access-Logs aus dem
#           journald (511 loggt JSON nach stdout → journald, kein Datei-Umbau)
#           und erzeugt Entscheidungen (Ban).
#   Bouncer (services.crowdsec-firewall-bouncer) setzt die Entscheidungen in
#           nftables um — NUR wenn der Host die Firewall verwaltet
#           (hostIntegration.nftables == "managed", Publish-Don't-Apply).
#
# Nicht hier: TLS/ACME (514), Caddyfile (511). 516 hat keinen Ingress-Port und
# keinen Caddy-vHost (caddyClass = "none"); die lokale CrowdSec-LAPI lauscht
# ausschliesslich auf dem Betriebsport 8080 (SocketBindAllow, kein Registry-Endpunkt).
#
# Vorher war der Rand OHNE Bouncer: 519 (RT-3) liess fail2ban bewusst
# ungeschoren, weil 516 nicht existierte. Mit diesem Modul greift RT-3.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  active = cfg.crowdsec.enable;
  managed = cfg.hostIntegration.nftables == "managed";
  ia = import ../lib/ingress-access.nix { inherit lib; };
  internal = cfg.security.internalCidrs;
  df = import ../lib/framework.nix { inherit lib; };
  policies = import ../50-foundation/503-policies.nix { inherit lib config; };
  # Statisches Bouncer-Konto statt DynamicUser (Soft-Constraint 2026-12-21).
  # Kein Manifest-Dienst: diese Datei traegt bereits das Engine-Manifest
  # (dendritic Artikel I) und 511-519 sind belegt; Slot 519 ist die
  # Identitaets-Nummer des Bouncers (UID/GID 5190). Der Frameband-Check in
  # flake.nix pinnt genau Name+UID+Systemkonto als Ausnahme (Issue #43).
  bouncerIdent = df.deriveIdentity "crowdsec-firewall-bouncer" 519;

  # Caddy schreibt den Access-Log (JSON, Header gestrippt) nach stdout →
  # journald. Die Acquisition liest genau diese Unit — kein zusaetzliches
  # Datei-Log, keine Rotation, keine zweite Quelle.
  # Die Unit haengt am Modus: global laeuft der Host-Caddy (`caddy.service`),
  # standalone die eigene `caddy-media.service`. Vorher stand hier hartkodiert
  # `caddy-media.service` — im Global-Modus las CrowdSec damit ins Leere, ohne
  # Assertion und ohne Warnung (stiller Blindflug, kein Ban mehr).
  # Ref: Review 2026-10-17, Finding 13.
  caddyUnit = ia.caddyUnitOf cfg.ingress.mode config.services.caddy.enable;

  centralApi = cfg.crowdsec.centralApi;
  cscli = lib.getExe' config.services.crowdsec.package "cscli";
  blocklistGuard = pkgs.writeShellScriptBin "mediNix-crowdsec-blocklist-guard" ''
    set -eu
    file=${lib.escapeShellArg centralApi.freshnessFile}
    max_age=$(( ${toString centralApi.maxListAgeHours} * 3600 ))
    if [ ! -s "$file" ]; then
      echo "FAIL: CrowdSec Community-Blockliste fehlt ($file); kein stilles Weiterlaufen ohne CAPI-Liste." >&2
      exit 1
    fi
    now="$(${pkgs.coreutils}/bin/date +%s)"
    mtime="$(${pkgs.coreutils}/bin/stat -c %Y "$file")"
    if [ $((now - mtime)) -gt "$max_age" ]; then
      echo "FAIL: CrowdSec Community-Blockliste veraltet ($file aelter als ${toString centralApi.maxListAgeHours}h)." >&2
      exit 1
    fi
  '';
  blocklistSync = pkgs.writeShellScriptBin "mediNix-crowdsec-blocklist-sync" ''
        set -eu
        count="$(${cscli} decisions list --all --origin CAPI --limit 0 -o json | ${pkgs.python3}/bin/python3 -c 'import json, sys
    d = json.load(sys.stdin)
    items = d if isinstance(d, list) else d.get("decisions", [])
    print(len(items))
    sys.exit(0 if items else 1)')"
        if [ "$count" -lt 1 ]; then
          echo "FAIL: keine aktiven CAPI-Entscheidungen (Community-Blockliste leer/abgelaufen)." >&2
          exit 1
        fi
        ${pkgs.coreutils}/bin/touch ${lib.escapeShellArg centralApi.freshnessFile}
  '';
  # Eigenes Setup-Skript: Upstream ruft `cscli capi register` auf, sobald
  # die Runtime-Credential nicht im Setup-Namespace liegt. Unsere
  # CAPI-Credentials liegen aber als root-only Secret-Datei bereit.
  crowdsecSetup = pkgs.writeShellScript "mediNix-crowdsec-setup" ''
    set -o errexit
    set -o nounset
    set -o pipefail

    echo "Updating hub..."
    ${cscli} hub update

    echo "Installing resources..."
    ${cscli} collections install crowdsecurity/caddy

    if [ ! -s /var/lib/crowdsec/data/local_api_credentials.yaml ]; then
      echo "No local API credentials currently created. Generating local API credentials..."
      ${cscli} machines add "${config.networking.hostName}" --auto --file /var/lib/crowdsec/data/local_api_credentials.yaml
    fi

    ${lib.optionalString (cfg.crowdsec.centralApi.enrollKeyCredential != null) ''
      if [ -e "$CREDENTIALS_DIRECTORY/enrollKeyFile" ]; then
        echo "Enrolling to the online console..."
        ${cscli} console enroll "$(<"$CREDENTIALS_DIRECTORY/enrollKeyFile")" --name "${config.networking.hostName}"
      fi
    ''}

    echo "Completed crowdsec setup"
  '';
  cscliLocalConfig = pkgs.writeText "mediNix-crowdsec-cscli.yaml" ''
    common:
      log_media: stdout
    config_paths:
      config_dir: /etc/crowdsec
      data_dir: /var/lib/crowdsec-firewall-bouncer-register
      hub_dir: /var/lib/crowdsec/data/hub
      index_path: /var/lib/crowdsec/data/hub/.index.json
      simulation_path: /etc/crowdsec/simulation.yaml
      plugin_dir: /etc/crowdsec/plugins
      notification_dir: /etc/crowdsec/notifications
      pattern_dir: /etc/crowdsec/patterns
    api:
      client:
        credentials_path: /var/lib/crowdsec/data/local_api_credentials.yaml
      server:
        enable: true
        listen_uri: 127.0.0.1:8080
        profiles_path: /etc/crowdsec/profiles.yaml
        console_path: /var/lib/crowdsec/data/console.yaml
        online_client:
          credentials_path: /dev/null
    db_config:
      type: sqlite
      db_path: /var/lib/crowdsec/data/crowdsec.db
  '';
  bouncerRegister = pkgs.writeShellScript "mediNix-crowdsec-bouncer-register" ''
    set -eu
    key_file=/var/lib/crowdsec-firewall-bouncer-register/api-key.cred
    log=/var/lib/crowdsec-firewall-bouncer-register/register.log
    rm -f "$log"
    cscli_local="${cscli} -c ${cscliLocalConfig}"

    if ! bouncers_json="$($cscli_local bouncers list --output json 2>&1)"; then
      {
        echo "CrowdSec LAPI not reachable for bouncer registration:"
        echo "$bouncers_json"
      } >"$log" 2>&1 || true
      chmod 0644 "$log" || true
      exit 1
    fi

    if printf '%s' "$bouncers_json" | ${pkgs.jq}/bin/jq -e -- \
      'any(.[]; .name == "mediNix-firewall-bouncer")' >/dev/null; then
      if [ -f "$key_file" ]; then
        exit 0
      fi
      $cscli_local bouncers delete mediNix-firewall-bouncer || true
    else
      rm -f "$key_file"
    fi

    if ! $cscli_local bouncers add --output raw -- mediNix-firewall-bouncer >"$key_file" 2>&1; then
      {
        echo "Failed to register bouncer:"
        cat "$key_file"
      } >"$log" 2>&1 || true
      chmod 0644 "$log" || true
      rm -f "$key_file"
      exit 1
    fi
    chmod 0440 "$key_file" || true
  '';
in
{
  options.medinix.crowdsec = {
    enable = lib.mkEnableOption "CrowdSec Edge-IPS (Engine + optionaler Firewall-Bouncer)";

    bouncer = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Firewall-Bouncer aktivieren (setzt Entscheidungen in nftables um).
        Verlangt `medinix.hostIntegration.nftables = "managed"` — sonst bricht
        die Assertion ab (fail-closed), statt still nichts zu tun.
      '';
    };

    centralApi = {
      # Entscheidung Luigi 2026-12-27 (#87/#88): Signal-Sharing JA. Kein
      # enable-Schalter/Gate mehr; es gehen nur Angreifer-IP, Szenario und
      # Zeitstempel an die Central API, keine Inhalte/Passwoerter/Medien.
      enrollKeyCredential = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          Optionale root-only Secret-Datei (0600) mit dem CrowdSec-Console-
          Enroll-Key. null = keine Console-Anmeldung; Central API,
          Signal-Sharing und Community-Blockliste bleiben aktiv.
        '';
      };

      credentialsFile = lib.mkOption {
        type = lib.types.str;
        default = "/var/lib/medinix/secrets/crowdsec-capi.yaml";
        description = "Root-only Secret-Datei (0600) mit den Central-API-Credentials.";
      };

      communityBlocklist = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Community-Blockliste ueber die Central API nutzen und Frische ueberwachen.";
      };

      maxListAgeHours = lib.mkOption {
        type = lib.types.int;
        default = 24;
        description = "Maximales Alter der Community-Blockliste, bevor das Gate Alarm ausloest.";
      };

      freshnessFile = lib.mkOption {
        type = lib.types.str;
        default = "/var/lib/crowdsec/community-blocklist.stamp";
        description = "Stamp-Datei, die der CAPI-Blocklist-Sync aktualisiert.";
      };
    };
  };

  config = lib.mkMerge [
    {
      # Dienst-Steckbrief: die Engine besitzt den Account (UID = GID = 5160,
      # UPG nach ADR-0000 §4). extraGroups systemd-journal: die Engine muss die
      # Journal-Eintraege von caddy-media lesen duerfen.
      medinix.manifest.crowdsec = {
        packageVersion = config.services.crowdsec.package.version;
        enable = active;
        num = (import ../lib/programm-register.nix).numOf "crowdsec";
        unitName = "crowdsec";
        transport = "none";
        stateMode = "stateful";
        realization = "module";
        hardeningProfile = "network";
        accessGroup = "none";
        hasDaemon = true;
        extraGroups = [ "systemd-journal" ];
        ui = {
          title = "CrowdSec";
          description = "Edge-IPS (Caddy-Access-Logs)";
          icon = "crowdsec";
          group = "Security";
          showOnLanding = false;
        };
        monitoring = {
          enable = false; # keine HTTP-Schnittstelle nach aussen
        };
        ops = {
          priority = "high";
          ramBudget = "256M";
          notes = "Liest caddy-media aus dem Journal; Ban-Entscheidungen gehen an den Firewall-Bouncer.";
        };
        sources = {
          upstream = "https://docs.crowdsec.net/docs/data_sources/intro";
          repo = "https://github.com/crowdsecurity/crowdsec";
          nixos = "https://search.nixos.org/options?query=services.crowdsec";
        };
      };
    }

    (lib.mkIf active {
      assertions = [
        {
          # Ohne ingress.enable existiert keine Caddy-Unit — die Engine liefe
          # ohne Datenquelle und bannte nichts (fail-open durch Stille).
          # Ref: Review 2026-10-17, Finding 13.
          assertion = cfg.ingress.enable;
          message = ''
            [mediNix/516] CrowdSec ist aktiv, aber medinix.ingress ist aus.
            Die Engine liest ihre Daten ausschliesslich aus den Caddy-Access-Logs
            (Unit ${caddyUnit}) — ohne Ingress gibt es keine Quelle und keine Bans.
            Entweder medinix.ingress.enable = true setzen oder
            medinix.crowdsec.enable = false.
          '';
        }
        {
          assertion = !(cfg.crowdsec.bouncer && !managed);
          message = ''
            [mediNix/516] CrowdSec Firewall-Bouncer ist aktiv (medinix.crowdsec.bouncer = true),
            aber der Host verwaltet die Firewall nicht (medinix.hostIntegration.nftables =
            "${cfg.hostIntegration.nftables}", erwartet "managed").

            Der Bouncer schreibt in nftables - das ist Host-Hoheit (Publish-Don't-Apply,
            ADR-0000). Zwei Wege:
              a) Host uebernimmt die Firewall:  medinix.hostIntegration.nftables = "managed";
              b) nur die Engine betreiben:       medinix.crowdsec.bouncer = false;
                 (die Host-Pflicht steht dann in docs/ADMIN-HANDOFF.md)
          '';
        }
        {
          assertion =
            cfg.crowdsec.centralApi.credentialsFile != ""
            && (
              cfg.crowdsec.centralApi.enrollKeyCredential == null
              || cfg.crowdsec.centralApi.enrollKeyCredential != ""
            );
          message = ''
            [mediNix/516] CrowdSec Central API ist aktiv, aber CAPI-Credentials
            fehlen (fail-closed): ohne Zugang darf die Erkennung nicht still
            weiterlaufen. CAPI-Secret-Datei setzen; Enroll-Key ist optional (Console).
          '';
        }
        {
          assertion =
            !cfg.crowdsec.centralApi.communityBlocklist || cfg.crowdsec.centralApi.maxListAgeHours > 0;
          message = "[mediNix/516] Community-Blockliste braucht ein positives Frische-Limit (maxListAgeHours > 0).";
        }
      ];

      # ── Engine (nativ) ────────────────────────────────────────────────
      services.crowdsec = {
        enable = true;
        # #212: Hub-Update-Verhalten gepinnt: taeglicher
        # autoUpdateService-Timer statt geerbtem Aus-Default.
        # Boot ohne Netz bleibt Rest: das Setup laedt Hub-Collections
        # beim Start (nixpkgs kennt in der gepinnten Rev kein
        # hub.updateOnStart, CI-Eval PR #214); Fehlschlag wird per
        # OnFailure unten laut statt still blind.
        autoUpdateService = true;
        # Collection = Caddy-Parser + base-http-scenarios (Hub: crowdsecurity/caddy,
        # zieht crowdsecurity/base-http-scenarios inkl. http-probing nach).
        hub.collections = [
          "crowdsecurity/caddy"
        ];
        settings = {
          # Central API: nur Angreifer-IP, Szenario, Zeitstempel; Community-
          # Blockliste via CAPI. Kein Kontext-/Custom-Sharing.
          config = {
            api.server.online_client = {
              credentials_path = "/run/credentials/crowdsec.service/capiCredentials";
              sharing = true;
              pull.community = true;
              pull.blocklists = false;
            };
          };
          console = lib.optionalAttrs (cfg.crowdsec.centralApi.enrollKeyCredential != null) {
            enrollKeyFile = cfg.crowdsec.centralApi.enrollKeyCredential;
            configuration = {
              share_context = false;
              share_custom = false;
              share_manual_decisions = false;
              share_tainted = false;
            };
          };
          acquisitions = [
            {
              source = "journalctl";
              journalctl_filter = [ "_SYSTEMD_UNIT=${caddyUnit}" ];
              labels.type = "caddy";
            }
          ];
          # Interne Netze werden nie gebannt (Nutzer-Vorgabe 2026-12-11,
          # Vorbild Unraid: Parser-Whitelist in s02-enrich). Der Treffer
          # verwirft die Logzeile, BEVOR ein Szenario sie sieht — es entsteht
          # weder Alert noch Decision. Abgedeckt: Loopback, RFC1918,
          # Link-Local, IPv6-ULA und CGNAT (dort liegt das WireGuard-Netz
          # 100.64.0.0/10, siehe medinix.vpn.address).
          parsers.s02Enrich = [
            {
              name = "mediNix/whitelist-internal";
              description = "RFC1918, Loopback, Link-Local, ULA und VPN: den Betreiber nie aussperren";
              whitelist = {
                reason = "mediNix internal networks (LAN, VPN, host)";
                ip = [ "::1" ];
                cidr = [
                  "127.0.0.0/8"
                  "10.0.0.0/8"
                  "172.16.0.0/12"
                  "192.168.0.0/16"
                  "169.254.0.0/16"
                  "100.64.0.0/10"
                  "fc00::/7"
                  "fe80::/10"
                ]
                ++ cfg.vpn.address;
              };
            }
          ];

          # Ohne Profil reagiert CrowdSec auf KEINE Entscheidung (Modulwarnung).
          profiles = [
            {
              name = "default.yaml";
              filters = [ "Alert.Remediation == true && Alert.GetScope() == \"Ip\"" ];
              decisions = [
                {
                  type = "ban";
                  duration = "168h";
                }
              ];
              on_success = "break";
            }
          ];
        };
      };

      # CrowdSec-Upstream setzt DynamicUser=true, obwohl der Dienst einen
      # statischen Account (crowdsec, UID/GID 5160) besitzt. Mit DynamicUser
      # zeigen State-Dirs auf /var/lib/private/crowdsec (0700 root) und
      # Schwester-Units ohne eigenen State-Dir-Mount (Setup, Bouncer-Register)
      # scheitern an cscli ("mkdir /var/lib/crowdsec: file exists").
      # Alle drei Units laufen daher mit dem statischen Account.
      # #212: Setup-/Hub-Update-Fehlschlag wird laut statt still.
      systemd.services.crowdsec-setup.unitConfig.OnFailure = [ "alert-ntfy@%p.service" ];
      systemd.services.crowdsec-update-hub.unitConfig.OnFailure = [ "alert-ntfy@%p.service" ];
      systemd.services.crowdsec-setup.serviceConfig = {
        DynamicUser = lib.mkForce false;
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        RestrictSUIDSGID = true;
        # Setup braucht keine Capabilities (cscli als crowdsec-Konto; das
        # ExecStartPre=+chown laeuft per "+"-Praefix ohnehin mit vollen
        # Rechten). Ohne diese Zeilen lag die Unit ueber der
        # systemd_security-Baseline (Issue #43).
        CapabilityBoundingSet = [ ];
        MemoryDenyWriteExecute = true;
        RemoveIPC = true;
        ProcSubset = "pid";
      };
      systemd.services.crowdsec-setup.serviceConfig.ExecStart = lib.mkForce "${crowdsecSetup}";
      systemd.services.crowdsec-firewall-bouncer-register.serviceConfig = {
        DynamicUser = lib.mkForce false;
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        RestrictSUIDSGID = true;
        RestrictAddressFamilies = lib.mkForce [
          "AF_UNIX"
          "AF_INET"
          "AF_INET6"
        ];
        ExecStartPre = "${pkgs.curl}/bin/curl --fail --silent --show-error --max-time 2 --retry 30 --retry-delay 1 --retry-connrefused http://127.0.0.1:8080/health";
        ExecStart = lib.mkForce "${bouncerRegister}";
      };
      # State-Dirs vor den Units anlegen (statischer Account). Bewusst
      # tmpfiles statt StateDirectory an den Upstream-Units, weil die Units
      # dadurch reproduzierbar vorbereitet sind; die Hardening-Optionen oben
      # halten den systemd-analyze-Score trotz statischem Account unter dem
      # DynamicUser-Baseline.
      systemd.tmpfiles.rules = [
        "d /var/lib/crowdsec 0750 crowdsec crowdsec -"
        "d /var/lib/crowdsec/data 0750 crowdsec crowdsec -"
        "d /var/lib/crowdsec/data/hub 0750 crowdsec crowdsec -"
      ];

      systemd.services."mediNix-crowdsec-blocklist-guard" =
        lib.mkIf cfg.crowdsec.centralApi.communityBlocklist
          {
            description = "CrowdSec Community-Blockliste Frische-Gate (Alarm statt still)";
            serviceConfig = policies.base // {
              Type = "oneshot";
              ExecStart = lib.getExe blocklistGuard;
              User = "crowdsec";
              Group = "crowdsec";
              MemoryDenyWriteExecute = true;
              PrivateDevices = true;
            };
            unitConfig.OnFailure = [ "alert-ntfy@%p.service" ];
          };
      systemd.timers."mediNix-crowdsec-blocklist-guard" =
        lib.mkIf cfg.crowdsec.centralApi.communityBlocklist
          {
            description = "CrowdSec Community-Blockliste Frische-Check";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = "hourly";
              Persistent = true;
            };
          };

      systemd.services."mediNix-crowdsec-blocklist-sync" =
        lib.mkIf cfg.crowdsec.centralApi.communityBlocklist
          {
            description = "CrowdSec Community-Blockliste ueber CAPI pruefen und Stamp aktualisieren";
            after = [ "crowdsec.service" ];
            wants = [ "crowdsec.service" ];
            serviceConfig = policies.base // {
              Type = "oneshot";
              ExecStart = lib.getExe blocklistSync;
              User = "crowdsec";
              Group = "crowdsec";
              ReadWritePaths = [ (builtins.dirOf centralApi.freshnessFile) ];
              MemoryDenyWriteExecute = true;
              PrivateDevices = true;
            };
            unitConfig.OnFailure = [ "alert-ntfy@%p.service" ];
          };
      systemd.timers."mediNix-crowdsec-blocklist-sync" =
        lib.mkIf cfg.crowdsec.centralApi.communityBlocklist
          {
            description = "CrowdSec Community-Blockliste stündlich ueber CAPI verifizieren";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = "hourly";
              Persistent = true;
            };
          };

      # Hardening-Injektion (kein Account: den besitzt die Engine, s. Manifest).
      # Kein RestrictNetworkInterfaces: die Engine laedt Hub-Szenarien und
      # Konsens-Daten aus dem Internet.
      systemd.services.crowdsec = (import ../lib/service-factory.nix { inherit lib config pkgs; }) {
        name = "crowdsec";
        profile = "network";
        stateDir = "/var/lib/crowdsec";
        ownsAccount = false;
        hardeningOnly = true;
        extraConfig = {
          DynamicUser = lib.mkForce false;
          ReadWritePaths = [ "/var/lib/crowdsec" ];
          ProtectControlGroups = "strict";
          ProtectHostname = "true:${config.services.crowdsec.name}";
          ProtectKernelLogs = false;
          # S-07: CrowdSec LAPI lauscht auf Port 8080
          SocketBindAllow = [ "ipv4:tcp:8080" ];
          # Root-only Secret-Dateien: systemd liest sie als root und reicht sie
          # ueber /run/credentials/crowdsec.service/ weiter; kein Klartext im
          # Store. Ohne sie startet die Engine nicht (fail-closed). Enroll-Key
          # nur fuer optionale Console-Anmeldung.
          LoadCredential = lib.mkForce (
            [
              "capiCredentials:${cfg.crowdsec.centralApi.credentialsFile}"
            ]
            ++ lib.optional (
              cfg.crowdsec.centralApi.enrollKeyCredential != null
            ) "enrollKeyFile:${cfg.crowdsec.centralApi.enrollKeyCredential}"
          );
        };
      };

      # ── Firewall-Bouncer (nur mit Host-Verwaltung) ────────────────────
      systemd.services.crowdsec-firewall-bouncer.restartTriggers = lib.mkIf (
        cfg.crowdsec.bouncer && managed
      ) [ bouncerRegister ];
      services.crowdsec-firewall-bouncer = lib.mkIf (cfg.crowdsec.bouncer && managed) {
        enable = true;
        # Statischer Account statt Upstream-DynamicUser.
        createRulesets = false;
        settings.mode = "nftables";
        settings.nftables = {
          ipv4 = {
            table = "crowdsec";
            chain = "crowdsec-chain";
            set-only = true;
          };
          ipv6 = {
            table = "crowdsec6";
            chain = "crowdsec6-chain";
            set-only = true;
          };
        };
        registerBouncer.bouncerName = "mediNix-firewall-bouncer";
      };

      users.groups.crowdsec-firewall-bouncer = lib.mkIf (cfg.crowdsec.bouncer && managed) {
        gid = bouncerIdent.uid;
      };
      users.users.crowdsec-firewall-bouncer = lib.mkIf (cfg.crowdsec.bouncer && managed) {
        inherit (bouncerIdent) uid;
        group = "crowdsec-firewall-bouncer";
        isSystemUser = true;
      };
      systemd.services.crowdsec-firewall-bouncer.serviceConfig =
        lib.mkIf (cfg.crowdsec.bouncer && managed)
          {
            User = lib.mkDefault "crowdsec-firewall-bouncer";
            Group = lib.mkDefault "crowdsec-firewall-bouncer";
            DynamicUser = lib.mkForce false;
            # Die Upstream-Unit laeuft an der Factory vorbei und brachte
            # diese Haertung nicht mit (systemd_security-Ratsche, Issue #43:
            # Exposure 2.3 gegen Baseline 1.6). Werte wie im Factory-Profil
            # (503-policies); CAP_NET_ADMIN bleibt als AmbientCapability des
            # Upstreams, weil der Bouncer nftables-Sets schreiben muss.
            # ProtectSystem=strict laesst RuntimeDirectory schreibbar.
            NoNewPrivileges = true;
            PrivateTmp = true;
            ProtectSystem = "strict";
            RestrictSUIDSGID = true;
            MemoryDenyWriteExecute = true;
            RemoveIPC = true;
          };

      # ── Kernel-nahe Ausnahme: interne Quellen werden nie verworfen ────
      # Warum nicht im Zonen-Table (526): `accept` in einer Base-Chain ist
      # nicht final — ein `drop` in einer anderen Base-Chain gewinnt immer.
      # Und ein Set laesst sich in nftables nicht table-uebergreifend
      # referenzieren. Deshalb steht die Ban-Regel in DERSELBEN Tabelle wie
      # das Set, ergaenzt um `ip saddr != @medinix_internal`.
      #
      # Wirkung: selbst wenn CrowdSec eine Entscheidung fuer einen LAN-Client
      # erzeugt (Parser-Luecke, manueller Ban, neues Szenario), verwirft der
      # Kernel das Paket nicht. Die Engine-Whitelist (s02-enrich) bleibt die
      # erste Schicht; das hier ist die letzte.
      networking.nftables.tables.crowdsec = lib.mkIf (cfg.crowdsec.bouncer && managed) {
        family = "ip";
        content = ''
          set crowdsec-blacklists {
            type ipv4_addr
            flags timeout
          }

          set medinix_internal_v4 {
            type ipv4_addr
            flags interval
            elements = { ${lib.concatStringsSep ", " internal.v4} }
          }

          chain crowdsec-chain {
            type filter hook input priority filter; policy accept;
            ip saddr @crowdsec-blacklists ip saddr != @medinix_internal_v4 drop
          }
        '';
      };

      networking.nftables.tables.crowdsec6 = lib.mkIf (cfg.crowdsec.bouncer && managed) {
        family = "ip6";
        content = ''
          set crowdsec6-blacklists {
            type ipv6_addr
            flags timeout
          }

          set medinix_internal_v6 {
            type ipv6_addr
            flags interval
            elements = { ${lib.concatStringsSep ", " internal.v6} }
          }

          chain crowdsec6-chain {
            type filter hook input priority filter; policy accept;
            ip6 saddr @crowdsec6-blacklists ip6 saddr != @medinix_internal_v6 drop
          }
        '';
      };
    })
  ];
}

# Gold-Standard (ADR-51):
# - Genau EIN Edge-Bouncer; fail2ban ist damit Legacy (519 RT-3 greift)
# - Engine liest journald (511 loggt JSON nach stdout) — keine zweite Logquelle
# - Profile sind Pflicht: ohne sie reagiert CrowdSec nicht
# - Der Bouncer schreibt nur bei hostIntegration.nftables == "managed" in
#   nftables; sonst ist die Host-Pflicht in ADMIN-HANDOFF.md dokumentiert
# - UPG: Primaergruppe = crowdsec (UID/GID 5160); systemd-journal nur als
#   supplementary group im Manifest (extraGroups)

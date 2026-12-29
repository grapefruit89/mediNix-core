# ---
# id: "doctor"
# kind: module
# num: 574
# title: "Doctor + Audit: medinix-ops Soll/Ist, audit-cve/audit-security (lesend, JSON)"
# status: active
# anchors: ["ssot-principle", "design-by-contract", "least-privilege"]
# upstream: "intern"
# ---
# Issue #99, Pilot P0: Der Go-Motor (packages/medinix-ops) liest eine
# generierte Soll-JSON (eine Ableitungsstufe Manifest -> Sicht) und
# vergleicht sie lesend mit der laufenden Maschine. Keine Policy im
# Go-Code, keine Secret-Werte, kein Daemon, kein Root: Oneshot-Unit
# mit eigenem Systembenutzer und Härtung. Apply/Plan folgen erst nach
# Host-Beweis dieses Piloten.
#
# Issue #255b/c: dieselbe Nummer traegt zusaetzlich die beiden Audit-
# Oneshots (audit-cve Orange-Lampe, audit-security Live-Ratsche) samt
# Tages-Timern. Begruendung: 570-579 sind alle vergeben, gleicher
# Eigentuemer (medinix-ops, lesend, kein Daemon), gleiche Haertung und
# gleicher Systembenutzer; ein neues Modul wuerde nur eine Nummer
# erfinden. Knopfdruck: systemctl start medinix-audit-cve.service bzw.
# medinix-audit-security.service (oder medinix-ops direkt, s. u.).
# Exit 11 (orange) ist SuccessExitStatus: Warnung, aber kein
# fehlgeschlagener Dienst; Exit 2 bleibt fail-closed rot. Sichtbarkeit
# (Review #259): Bei aktivem ntfy (581, central.active && ntfy.enable)
# posten beide Audits Orange/Rot per --notify an das interne Topic
# (Loopback-Bruecke ntfy-http, URL aus Manifest/Topic abgeleitet wie
# 538/582, keine hartcodierte Domain, kein externer Push), und Rot/
# Crash loest zusaetzlich OnFailure -> alert-ntfy@ (UDS, Topic alerts)
# aus. Rot meldet damit doppelt (Detail-Topic + Crash-Topic); Ent-
# dopplung braeuchte ein Go-Flag "nur orange" (Rest, nicht hier).
# Notify-Fehler macht Go zu Exit 2 (fail-closed) -> OnFailure. Gruen
# bleibt still. Ohne aktives ntfy existiert weder Bruecke noch Alert-
# Template: Orange bleibt dann ehrlich nur Journal, Rot nur failed
# Unit. audit-cve braucht ausgehendes HTTPS zu api.osv.dev (kein
# Inbound, kein wanAllowed); audit-security braucht ohne ntfy nur
# AF_UNIX, mit Notify zusaetzlich AF_INET/6 nur auf localhost
# (IPAddressDeny=any, Allow=localhost).
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.medinix;
  # #99: eigenes Systemkonto ausserhalb des reservierten Framebands
  # 5000-5999 (ADR-0000 §4; Frameband-Check verlangt 1xxx).
  doctorUid = 1574;
  ops = pkgs.callPackage ../../packages/medinix-ops { };

  enabledServices = lib.filterAttrs (_: m: m.enable) cfg.manifest;
  soll = {
    schemaVersion = 1;
    services = lib.mapAttrsToList (name: m: {
      inherit name;
      inherit (m) num wanAllowed;
      unit = m.unitName;
      stateDir = if m.stateDir == null then "" else toString m.stateDir;
      stateMode = if m.stateDir == null then "" else "0700";
      port = if m.port == null then 0 else m.port;
    }) enabledServices;
  };
  sollFile = pkgs.writeText "medinix-doctor-soll.json" (builtins.toJSON soll);

  # #255: eine Ableitungsstufe Register (SSO) -> schmale Audit-Sicht.
  # Die declaredOf/ratchetOf-Bruecke liest v1 (flach) und v2
  # (declared/ratchet, #255a) gleichermassen; nach dem v2-Schnitt kann
  # der Koordinator sie auf declared/ratchet vereinfachen. Programme
  # ohne cve_id bleiben mit cveId = null in der Sicht: audit-cve meldet
  # sie orange statt sie still zu ueberspringen (blinder Fleck).
  register = builtins.fromJSON (builtins.readFile ../50-foundation/programm-register.json);
  declaredOf = p: p.declared or p;
  ratchetOf = p: p.ratchet or p;
  cvePolitik = register.cve_politik or (register.ratchet.cve_politik or { });
  ratchetView = {
    schemaVersion = 1;
    wanCvssMinFailClosed = cvePolitik.wan_cvss_min_fail_closed or 7.0;
    programs = lib.mapAttrsToList (name: p: {
      inherit name;
      inherit (declaredOf p) num wan;
      # Installierte Version aus dem Manifest (Eval-Ergebnis des
      # wirksamen Pakets, lib/service-contract.nix packageVersion,
      # von den Dienstmodulen deklariert); pinnedVersion ist nur
      # kuratierter Schnappschuss (PROGRAMM-INDEX) und daher nur
      # Fallback fuer Programme ohne Manifest-Eintrag oder ohne
      # packageVersion (null). Register- und Manifest-Slugs sind
      # identisch (numOf/entryFor lesen denselben Schluessel).
      version =
        let
          installed = (cfg.manifest.${name} or { }).packageVersion or null;
        in
        if installed != null then installed else (ratchetOf p).pinnedVersion or "";
      cveId = (declaredOf p).cve_id or null;
      securityScores = (ratchetOf p).securityScores or { };
    }) register.programs;
    # Nur Programm-Units: securitySystemUnits stammen aus der
    # stack-eval (inkl. example.invalid-Units) und existieren auf
    # einem echten Host teils nicht; sie bleiben Eval-Ratsche.
    securityScores = lib.foldl' (acc: p: acc // ((ratchetOf p).securityScores or { })) { } (
      builtins.attrValues register.programs
    );
    exceptions = cvePolitik.ausnahmen or [ ];
  };
  ratchetFile = pkgs.writeText "medinix-register-ratchet.json" (builtins.toJSON ratchetView);

  # Sichtbarkeit der Audits (Review #259), schmaler Bestandsweg statt
  # neuer Option: alert-ntfy@ und die Loopback-Bruecke ntfy-http
  # existieren nur bei aktivem ntfy (581: central.active && enable),
  # daher exakt dieses Gate. Die Notify-URL wird wie in 538/582 aus
  # Manifest (ip/derivedPort) und Topic abgeleitet; sie steht damit
  # wie dort in der Unit-Umgebung (intern, Loopback, kein Secret und
  # keine externe Domain). Ohne ntfy wird nichts verdrahtet.
  ntfyActive =
    (cfg.observability.central.active or false) && (cfg.observability.ntfy.enable or false);
  auditNotifyUrl = "http://${(cfg.manifest.ntfy or { }).ip or "127.0.0.1"}:${
    toString ((cfg.manifest.ntfy or { }).derivedPort or 5810)
  }/${cfg.observability.ntfy.topic or "mediNix"}";
  auditNotifyEnv = lib.optionalAttrs ntfyActive {
    MEDINIX_AUDIT_NOTIFY_URL = auditNotifyUrl;
  };
  auditNotifyFlag = lib.optionalString ntfyActive " --notify";
  auditOnFailure = lib.optional ntfyActive "alert-ntfy@%p.service";
  auditNtfyDeps = lib.optional ntfyActive "ntfy-http.socket";

  # Gemeinsame Haertung aller drei lesenden Oneshots (Doctor + Audits).
  hardening = {
    Type = "oneshot";
    User = "medinix-doctor";
    Group = "medinix-doctor";
    DynamicUser = false;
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
    SystemCallFilter = [
      "@system-service"
      "~@privileged"
      "~@resources"
    ];
    SystemCallArchitectures = "native";
    UMask = "0077";
    TimeoutStartSec = 180;
  };

  mkAuditTimer = unit: {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      # Externer/zeitbasierter Zustand (neue Advisories, Score-Drift):
      # kein Ereignis existiert, daher Tages-Timer statt Polling.
      OnCalendar = "daily";
      Persistent = true;
      RandomizedDelaySec = "1h";
      Unit = unit;
    };
  };
in
{
  options.medinix.doctor.enable = lib.mkOption {
    type = lib.types.bool;
    default = cfg.enable;
    description = "Doctor-Pilot (#99): lesender Soll/Ist-Check per medinix-ops doctor --json als Oneshot-Unit.";
  };

  options.medinix.doctor.audit.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Audit-Oneshots (#255): medinix-ops audit-cve/audit-security gegen /etc/medinix/register-ratchet.json, per Knopfdruck oder Tages-Timer.";
  };

  config = lib.mkIf cfg.doctor.enable {
    users.groups.medinix-doctor.gid = doctorUid;
    users.users.medinix-doctor = {
      uid = doctorUid;
      group = "medinix-doctor";
      isSystemUser = true;
      home = "/var/lib/medinix-doctor";
    };

    environment.systemPackages = [ ops ];

    systemd.services.medinix-doctor = {
      description = "mediNix Doctor: Soll/Ist-Vergleich (lesend, JSON, #99)";
      serviceConfig = hardening // {
        ExecStart = "${ops}/bin/medinix-ops doctor --soll ${sollFile} --json";
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_UNIX"
        ];
        TimeoutStartSec = 120;
      };
    };

    # #255: generierte Audit-Sicht, eine Ableitung aus dem Register.
    environment.etc."medinix/register-ratchet.json".source = ratchetFile;

    systemd.services.medinix-audit-cve = lib.mkIf cfg.doctor.audit.enable {
      description = "mediNix Audit-CVE: OSV.dev Batch, Orange-Lampe (#255)";
      # Rot/Crash -> alert-ntfy@ (UDS); Orange/Rot-Detail -> --notify.
      onFailure = auditOnFailure;
      wants = auditNtfyDeps;
      after = auditNtfyDeps;
      environment = auditNotifyEnv;
      serviceConfig = hardening // {
        ExecStart = "${ops}/bin/medinix-ops audit-cve --ratchet /etc/medinix/register-ratchet.json --json${auditNotifyFlag}";
        # Orange (11) ist Warnung, kein Dienstfehler; Rot (2) faellt.
        SuccessExitStatus = [ 11 ];
        # Nur ausgehend (DNS + HTTPS api.osv.dev), kein Inbound/WAN-Dienst.
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_UNIX"
        ];
      };
    };

    systemd.services.medinix-audit-security = lib.mkIf cfg.doctor.audit.enable {
      description = "mediNix Audit-Security: systemd-analyze gegen Ratsche (#255)";
      onFailure = auditOnFailure;
      wants = auditNtfyDeps;
      after = auditNtfyDeps;
      environment = auditNotifyEnv;
      serviceConfig =
        hardening
        // {
          ExecStart = "${ops}/bin/medinix-ops audit-security --ratchet /etc/medinix/register-ratchet.json --json --systemd-analyze ${pkgs.systemd}/bin/systemd-analyze${auditNotifyFlag}";
          SuccessExitStatus = [ 11 ];
          # Ohne ntfy kein Netz (nur D-Bus/Unit-Dateien); mit Notify
          # AF_INET/6 nur fuer die Loopback-Bruecke (s. u.).
          RestrictAddressFamilies =
            if ntfyActive then
              [
                "AF_INET"
                "AF_INET6"
                "AF_UNIX"
              ]
            else
              [ "AF_UNIX" ];
        }
        // lib.optionalAttrs ntfyActive {
          IPAddressDeny = "any";
          IPAddressAllow = [ "localhost" ];
        };
    };

    systemd.timers.medinix-audit-cve = lib.mkIf cfg.doctor.audit.enable (
      mkAuditTimer "medinix-audit-cve.service"
    );
    systemd.timers.medinix-audit-security = lib.mkIf cfg.doctor.audit.enable (
      mkAuditTimer "medinix-audit-security.service"
    );
  };
}

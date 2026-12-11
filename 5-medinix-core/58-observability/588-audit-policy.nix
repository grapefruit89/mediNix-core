# ---
# id: "588-audit-policy"
# title: "Linux-Audit (auditd) — Kernel-Ereignisse als Ereignisquelle"
# domain: 58
# folder: 58-observability
# status: active
# complexity: 2
# last_reviewed: 2026-12-01
# links:
#   adr: ADR-580
# requires: ["50-core/hardening-profiles"]
# anchors: ["defense-in-depth", "least-privilege", "audit-trail"]
# ---
# Ereignisquelle, keine Auswertung: auditd liefert Kernel-Ereignisse, die
# journald allein nicht sieht (execve mit euid 0, Modul-Laden, Schreibzugriff
# auf Identitäts- und Rechte-Dateien). Die Auswertung erfolgt getrennt.
#
# Regelmenge bewusst klein: keine pauschale Syscall-Überwachung, nur die im
# Scope genannten Kategorien (Authentifizierung, Rechte, Konfiguration,
# Kernel-Module, Netz-Identität).
{
  config,
  lib,
  pkgs,
  ...
}:

let
  svc = config.medinix;
  cfg = config.medinix.auditPolicy;
in
{
  options.medinix.auditPolicy = {
    enable = lib.mkEnableOption "Linux-Audit (auditd) als Ereignisquelle";

    rules = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        # Benutzer und Rechte
        "-w /etc/passwd -p wa -k identity"
        "-w /etc/group -p wa -k identity"
        "-w /etc/shadow -p wa -k identity"
        "-w /etc/sudoers -p wa -k sudoers"
        "-w /etc/sudoers.d -p wa -k sudoers"

        # Authentifizierung
        "-w /etc/ssh/sshd_config -p wa -k sshd_config"
        "-w /etc/pam.d -p wa -k pam"

        # Privilegierte Ausführung: euid 0 durch einen echten Benutzer
        "-a always,exit -F arch=b64 -F euid=0 -F auid>=1000 -F auid!=4294967295 -k root_exec"

        # Kernel-Module
        "-a always,exit -F arch=b64 -S init_module -S finit_module -S delete_module -k modules"

        # Netz-Identität
        "-a always,exit -F arch=b64 -S sethostname -S setdomainname -k net_identity"
      ];
      description = ''
        Zeilen der audit.rules. Default deckt die Scope-Kategorien ab:
        Identität, sudo, SSH/PAM-Konfiguration, privilegierte Ausführung,
        Modul-Laden, Netz-Identität.

        Hinweis: nur arch=b64. Ein 32-Bit-Binary könnte die Regeln umgehen;
        auf einem reinen x86_64-System ist das der bewusst akzeptierte Rest.
      '';
    };
  };

  config = lib.mkIf (svc.enable && cfg.enable) {
    security.auditd.enable = true;
    security.audit.rules = cfg.rules;

    # Werkzeuge für die Auswertung: ausearch/aureport (audit), jq (JSON).
    environment.systemPackages = [
      pkgs.audit
      pkgs.jq
    ];
  };
}

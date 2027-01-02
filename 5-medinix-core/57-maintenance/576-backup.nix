# ---
# id: "backup"
# kind: module
# num: 576
# title: "Backup of class-A2 state (Restic & optional SSH-pull, DB-safe stop)"
# status: active
# anchors: ["least-privilege", "defense-in-depth"]
# upstream: "intern"
# provides: ["backup"]
# ---
# Kanonisches Backup-Modul (ADR-57):
#   1. Restic-Backup der A2-State-Verzeichnisse mit DB-Safe Stop/Start
#   2. Optionales Offsite-Copy (z. B. S3, SFTP via rclone) & wöchentlicher Check
#   3. Optionaler SSH-Pull-User (backup) für externe Backups via rsync/Polkit
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  bkp = cfg.maintenance.backup;
  sshCfg = cfg.security.backupSsh;
  profiles = import ../50-foundation/503-policies.nix { inherit lib; };
  df = import ../lib/framework.nix { inherit lib; };
  services = df.deriveServicesWithRoot (config.medinix.host.stateRoot or "/var/lib") (
    config.medinix.manifest or { }
  );

  optEnable =
    name:
    if name == "pocket-id" then
      cfg.pocketId.enable or false
    else if name == "caddy" then
      cfg.ingress.enable or false
    else
      cfg.${name}.enable or false;

  # ntfy mountet /var/lib/ntfy als ephemeres 256M-tmpfs (581-ntfy.nix) — kein Backup-State.
  stateful = lib.filterAttrs (n: s: s.stateDir != null && n != "ntfy") services;
  enabledStateful = lib.filterAttrs (n: _: optEnable n) stateful;

  mediaStateDirs = lib.mapAttrsToList (_: s: s.stateDir) enabledStateful;
  # #84: Excludes kommen aus dem Manifest (Muster + Begruendung), nicht aus
  # einer zweiten Handliste in diesem Modul.
  backupExcludeEntries = lib.sort (a: b: a.pattern < b.pattern) (
    lib.unique (
      lib.concatMap (
        n:
        lib.map (e: {
          service = n;
          inherit (e) pattern reason;
        }) (enabledStateful.${n}.backupExcludes or [ ])
      ) (lib.attrNames enabledStateful)
    )
  );

  stoppable = lib.filterAttrs (n: _: n != "caddy") enabledStateful;
  mediaServices = lib.mapAttrsToList (_: s: "${s.unitName}.service") stoppable;

  preCmd = pkgs.writeShellApplication {
    name = "mediNix-backup-pre";
    runtimeInputs = [ pkgs.systemd ];
    text = ''
      set -euo pipefail
      echo "mediNix-backup: stopping writers for DB-safety..."
      ${lib.optionalString (mediaServices != [ ]) ''
        # Fail-closed: laeuft ein Writer weiter, ist das Backup nicht DB-sicher.
        systemctl stop ${lib.concatStringsSep " " mediaServices}
      ''}
    '';
  };

  postCmd = pkgs.writeShellApplication {
    name = "mediNix-backup-post";
    runtimeInputs = [ pkgs.systemd ];
    text = ''
      set -euo pipefail
      echo "mediNix-backup: restarting writers..."
      ${lib.optionalString (mediaServices != [ ]) ''
        # Fail-closed: Writer, die nicht wieder starten, sind ein Alarm, kein Detail.
        systemctl start ${lib.concatStringsSep " " mediaServices}
      ''}
    '';
  };

  # passwordFile-Fallback (Assertion erlaubt ihn) muss auch verdrahtet sein:
  # Credential-Pfad nur, wenn ein versiegelter Blob gesetzt ist.
  primaryPasswordFile =
    if bkp.passwordCredentialPath != null then
      "/run/credentials/restic-backups-mediNix.service/restic-password"
    else
      bkp.passwordFile;
  offsitePasswordFile = "/run/credentials/mediNix-backup-offsite-copy.service/restic-password-offsite";

  # ── WARNUNG: Credential-Deadlock (Anti-Pattern A-89) ───────────────────────
  # Das Restic-Passwort kommt als LoadCredentialEncrypted aus einem
  # systemd-creds-Blob. Dieser Blob ist mit dem Host-Schluessel
  # /var/lib/systemd/credential.secret (plus TPM2) versiegelt — beides liegt
  # auf DEMSELBEN Datentraeger, der gesichert wird.
  #
  # Stirbt die NVMe oder wird die TPM2-Hierarchie zurueckgesetzt (BIOS-Update,
  # Clear-TPM, Mainboard-Tausch), ist der Blob nicht mehr entschluesselbar:
  # der Host bootet, aber restic kann das Repository nicht oeffnen. Aus einem
  # vollstaendigen Backup werden dann Zufallsbytes.
  #
  # Pflicht vor dem ersten Lauf (nicht optional, nicht "spaeter"):
  #   1. Klartext-Passwort in Vaultwarden als eigene Notiz ablegen.
  #   2. Zusaetzlich eine Offline-Kopie (Papier im Safe / verschluesselter
  #      USB-Stick an einem anderen Ort).
  #   3. Probe: `restic -r <repo> --password-file <kopie> snapshots` von einem
  #      FREMDEN Rechner gegen das Offsite-Repo — erst damit ist bewiesen, dass
  #      das Passwort ausserhalb des Hosts existiert und funktioniert.
  # Das Passwort selbst gehoert nie in dieses Repo, nie in ein Ticket, nie in
  # einen Chat: nur der Speicherort wird dokumentiert.

  ntfy =
    services.ntfy or {
      udsPath = "/run/ntfy/ntfy.sock";
      udsUrl = "http://localhost";
    };
  ntfyUrl = "${ntfy.udsUrl}/${cfg.observability.ntfy.topic or "mediNix-backup"}";
  ntfyEnabled = cfg.observability.ntfy.enable or false;

  offsiteCopyCmd = pkgs.writeShellApplication {
    name = "mediNix-backup-offsite-copy";
    runtimeInputs = [
      pkgs.restic
      pkgs.rclone
      pkgs.curl
    ];
    text = ''
      set -euo pipefail
      echo "mediNix-backup: replicating latest snapshot offsite..."
      if ! restic -r "${bkp.offsite.repository}" --password-file "${offsitePasswordFile}" \
          copy --from-repo "${bkp.repository}" --from-password-file "${primaryPasswordFile}"; then
        ${lib.optionalString ntfyEnabled ''
          curl -s --unix-socket "${ntfy.udsPath}" \
            -H "Title: mediNix Offsite-Backup FAILED" -H "Tags: warning,cloud" -H "Priority: 4" \
            -d "restic copy to offsite failed. Local snapshot may still be fine." \
            "${ntfyUrl}" || true
        ''}
        exit 1
      fi
    '';
  };

  healthcheckCmd = pkgs.writeShellApplication {
    name = "mediNix-backup-healthcheck";
    runtimeInputs = [ pkgs.curl ];
    text = ''
      set -euo pipefail
      # Fail-Closed: kein `|| true`. Ein stummer Ping ist derselbe Fehler wie
      # ein fehlendes Backup.
      echo "mediNix-backup: reporting successful run to the dead-man switch..."
      curl --fail --silent --show-error --max-time 10 \
        --retry 3 --retry-delay 5 --retry-all-errors \
        -X POST ${lib.escapeShellArg (toString bkp.healthcheckUrl)} > /dev/null
      echo "mediNix-backup: liveness reported."
    '';
  };

  checkCmd = pkgs.writeShellApplication {
    name = "mediNix-backup-check";
    runtimeInputs = [
      pkgs.restic
      pkgs.curl
    ];
    text = ''
      set -euo pipefail
      echo "mediNix-backup: checking repository integrity (data subset ${bkp.checkDataSubset})..."
      if ! restic -r "${bkp.repository}" --password-file "${primaryPasswordFile}" \
           check --read-data-subset=${lib.escapeShellArg bkp.checkDataSubset}; then
        ${lib.optionalString ntfyEnabled ''
          curl -s --unix-socket "${ntfy.udsPath}" \
            -H "Title: mediNix Backup Integrity FAILED" -H "Tags: skull,database" -H "Priority: 5" \
            -d "Local restic repository check failed (data subset). Investigate immediately." \
            "${ntfyUrl}" || true
        ''}
        exit 1
      fi
    '';
  };

  restoreDrillCmd = pkgs.writeShellApplication {
    name = "mediNix-backup-restore-drill";
    runtimeInputs = [
      pkgs.restic
      pkgs.coreutils
    ];
    text = ''
      set -euo pipefail
      target="''${MEDINIX_RESTORE_DRILL_TARGET:?MEDINIX_RESTORE_DRILL_TARGET fehlt}"
      case "$target" in
        /|/var|/var/lib|/nix|/nix/store)
          echo "FAIL: Restore-Drill darf nicht in Live-Pfade schreiben: $target" >&2
          exit 1
          ;;
      esac
      mkdir -p "$target"
      restic -r "${bkp.repository}" --password-file "${primaryPasswordFile}" \
        restore latest --target "$target" --verify
      count="$(find "$target" -type f | wc -l)"
      if [ "$count" -lt 1 ]; then
        echo "FAIL: Restore-Drill hat keine Dateien wiederhergestellt" >&2
        exit 1
      fi
      echo "OK: Restore-Drill: $count Dateien wiederhergestellt und verifiziert (Ziel $target)"
    '';
  };

  # SSH-Pull Units & Polkit
  units = lib.mapAttrsToList (_: s: "${s.unitName}.service") stateful;
  unitList = lib.concatMapStringsSep ", " (u: "\"${u}\"") units;
in
{
  config = lib.mkMerge [
    # ── Restic Backup Engine ─────────────────────────────────────────────────
    (lib.mkIf bkp.enable {
      assertions = [
        ((import ../lib/version-ratchet.nix { inherit lib; }).assertionFor "restic" pkgs.restic.version)
        ((import ../lib/version-ratchet.nix { inherit lib; }).assertionFor "rclone" pkgs.rclone.version)
        {
          assertion = bkp.repository != "";
          message = "mediNix: maintenance.backup.repository must be set when backup is enabled.";
        }
        {
          assertion = bkp.passwordCredentialPath != null || bkp.passwordFile != "";
          message = "mediNix: maintenance.backup requires either passwordCredentialPath (preferred, systemd-creds) or passwordFile.";
        }
        {
          assertion = !(bkp.offsite.enable && bkp.offsite.repository == "");
          message = "mediNix: maintenance.backup.offsite.repository must be set when offsite backup is enabled.";
        }
        {
          assertion = !(bkp.offsite.enable && bkp.offsite.passwordCredentialPath == null);
          message = "mediNix: maintenance.backup.offsite.passwordCredentialPath must be set when offsite backup is enabled.";
        }
        {
          assertion =
            !bkp.offsite.enable
            || (
              bkp.offsite.provider != ""
              && bkp.offsite.objectLock
              && bkp.offsite.encryption
              && bkp.offsite.objectLockRetentionDays > 0
              && bkp.offsite.costCapEur > 0
              && bkp.offsite.maxStorageGb > 0
            );
          message = "mediNix: Offsite braucht Provider (aus dem Host-Profil), Object Lock, Verschluesselung, positives Retention-Ziel, Kosten-Deckel > 0 und positives maxStorageGb (#91).";
        }
        {
          assertion = mediaStateDirs != [ ];
          message = "mediNix: Backup aktiv, aber keine stateful Dienste aus dem Manifest ableitbar (leere Kern-State-Liste).";
        }
        {
          # G11: restic akzeptiert <n>%, <n>K|M|G|T oder <n>/<m>. Ein Tippfehler
          # hier macht sonst erst der Timer-Lauf sichtbar — also beim Build brechen.
          assertion = builtins.match "^[0-9]+(%|[KMGT]|[0-9]+/[0-9]+)$" bkp.checkDataSubset != null;
          message = "mediNix: maintenance.backup.checkDataSubset muss '<n>%', '<n>K|M|G|T' oder '<n>/<m>' sein (restic --read-data-subset), gegeben: '${bkp.checkDataSubset}'.";
        }
      ];

      warnings =
        lib.optional (bkp.offsite.enable && bkp.offsite.maxStorageGb > 10)
          "mediNix: Offsite maxStorageGb > 10 GB (${toString bkp.offsite.maxStorageGb} GB) — Warnung, kein Abbruch (#91).";

      services.restic.backups.mediNix = {
        inherit (bkp) repository;
        paths = mediaStateDirs ++ [ cfg.secrets.secretsDir ];
        passwordFile = primaryPasswordFile;
        timerConfig.OnCalendar = bkp.schedule;
        backupPrepareCommand = lib.getExe preCmd;
        backupCleanupCommand = lib.getExe postCmd;
        pruneOpts = [
          "--keep-daily 7"
          "--keep-weekly 4"
          "--keep-monthly 6"
        ];
        extraBackupArgs = lib.map (e: "--exclude=${e.pattern}") backupExcludeEntries;
      };

      environment.etc."medinix/backup-state-list.json".text = builtins.toJSON {
        source = "manifest";
        services = lib.attrNames enabledStateful;
        paths = mediaStateDirs;
        excludes = backupExcludeEntries;
        stateRoot = cfg.host.stateRoot or "/var/lib";
        secrets = cfg.secrets.secretsDir;
        offsite = lib.optionalAttrs bkp.offsite.enable {
          provider = bkp.offsite.provider;
          objectLock = bkp.offsite.objectLock;
          objectLockRetentionDays = bkp.offsite.objectLockRetentionDays;
          costCapEur = bkp.offsite.costCapEur;
          maxStorageGb = bkp.offsite.maxStorageGb;
        };
      };
      environment.systemPackages = [ restoreDrillCmd ];

      systemd.services."restic-backups-mediNix".serviceConfig =
        lib.mkIf (bkp.passwordCredentialPath != null)
          {
            LoadCredentialEncrypted = "restic-password:${toString bkp.passwordCredentialPath}";
          };

      systemd.services."mediNix-backup-offsite-copy" = lib.mkIf bkp.offsite.enable {
        description = "mediNix offsite restic copy";
        serviceConfig = lib.mkMerge [
          profiles.client
          {
            Type = "oneshot";
            ExecStart = lib.getExe offsiteCopyCmd;
            LoadCredentialEncrypted = lib.mkMerge [
              [ "restic-password-offsite:${toString bkp.offsite.passwordCredentialPath}" ]
              (lib.optional (
                bkp.offsite.rcloneConfigFile != null
              ) "rclone.conf:${toString bkp.offsite.rcloneConfigFile}")
            ];
          }
        ];
        environment = lib.mkIf (bkp.offsite.rcloneConfigFile != null) {
          RCLONE_CONFIG = "%d/rclone.conf";
        };
      };

      systemd.services."mediNix-backup-check" = {
        description = "mediNix restic check";
        serviceConfig = lib.mkMerge [
          profiles.script
          {
            Type = "oneshot";
            ExecStart = lib.getExe checkCmd;
            LoadCredentialEncrypted = lib.mkIf (
              bkp.passwordCredentialPath != null
            ) "restic-password:${toString bkp.passwordCredentialPath}";
          }
        ];
      };
      systemd.timers."mediNix-backup-check" = {
        description = "Weekly restic check";
        wantedBy = [ "timers.target" ];
        timerConfig.OnCalendar = "weekly";
        timerConfig.Persistent = true;
      };

      # ── Restore-Nachweis als Betrieb, nicht nur als Kommando ────────────────
      # Monatlicher Drill in ein eigenes State-Verzeichnis (nie Live-Pfade,
      # Guard im Kommando), verpasste Laeufe werden nachgeholt, Fehler
      # alarmieren. Erst ein gruener Timer-Lauf ist der Restore-Beweis;
      # das installierte Kommando allein beweist nichts.
      systemd.services."mediNix-backup-restore-drill" = {
        description = "mediNix restic restore drill (monatlicher Nachweis)";
        unitConfig.OnFailure = [ "alert-ntfy@%n.service" ];
        environment.MEDINIX_RESTORE_DRILL_TARGET = "/var/lib/medinix-restore-drill/restore";
        serviceConfig = lib.mkMerge [
          profiles.script
          {
            Type = "oneshot";
            StateDirectory = "medinix-restore-drill";
            ExecStartPre = "${pkgs.coreutils}/bin/rm -rf /var/lib/medinix-restore-drill/restore";
            ExecStart = lib.getExe restoreDrillCmd;
            LoadCredentialEncrypted = lib.mkIf (
              bkp.passwordCredentialPath != null
            ) "restic-password:${toString bkp.passwordCredentialPath}";
          }
        ];
      };
      systemd.timers."mediNix-backup-restore-drill" = {
        description = "Monthly restic restore drill";
        wantedBy = [ "timers.target" ];
        timerConfig.OnCalendar = "monthly";
        timerConfig.Persistent = true;
        timerConfig.RandomizedDelaySec = "1h";
      };

      # ── G7: Dead-Man-Switch nach erfolgreichem Backup ───────────────────────
      # restic meldet Fehlschläge (OnFailure -> alert-ntfy), aber nie Abwesenheit.
      # Ein stillgelegter Timer, eine wochenlang abgeschaltete Maschine oder ein
      # verschluckter Lauf bleiben unsichtbar. Der externe Wächter schlägt nur
      # aus, wenn dieser Ping AUSBLEIBT — deshalb muss er bei Erfolg laufen und
      # bei Netzfehler laut scheitern (kein `|| true`).
      systemd.services."mediNix-backup-healthcheck" = lib.mkIf (bkp.healthcheckUrl != null) {
        description = "mediNix backup liveness ping (dead-man-switch)";
        serviceConfig = lib.mkMerge [
          # `client`, NICHT `script`: das script-Profil setzt PrivateNetwork=true
          # und RestrictAddressFamilies=[AF_UNIX] — der Ping käme nie raus.
          profiles.client
          {
            Type = "oneshot";
            ExecStart = lib.getExe healthcheckCmd;
          }
        ];
      };

      systemd.services."restic-backups-mediNix".unitConfig.OnSuccess = lib.mkMerge [
        (lib.mkIf bkp.offsite.enable [ "mediNix-backup-offsite-copy.service" ])
        (lib.mkIf (bkp.healthcheckUrl != null) [ "mediNix-backup-healthcheck.service" ])
      ];
    })

    # ── Optionaler SSH-Pull Backup User (ehemals 579-backup-ssh) ─────────────
    (lib.mkIf sshCfg.enable {
      users.users.backup = {
        isNormalUser = true;
        extraGroups = [ "media" ];
        openssh.authorizedKeys.keys = sshCfg.sshKeys;
      };

      services.openssh.extraConfig = ''
        Match User backup
          AllowTcpForwarding no
          X11Forwarding no
          PermitTTY no
          ForceCommand ${pkgs.rsync}/bin/rsync --server --sender -vlogDtprze.iLsfxCIvu . /var/lib/
      '';

      security.polkit.extraConfig = ''
        polkit.addRule(function(action, subject) {
          var allowedUnits = [ ${unitList} ];
          if (action.id == "org.freedesktop.systemd1.manage-units" && subject.user == "backup") {
            var unit = action.lookup("unit");
            if (allowedUnits.indexOf(unit) !== -1) {
              return polkit.Result.YES;
            }
          }
        });
      '';
    })
  ];
}

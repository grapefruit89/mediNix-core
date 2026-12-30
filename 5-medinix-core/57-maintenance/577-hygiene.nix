# ---
# id: "hygiene"
# kind: module
# num: 577
# title: "System Hygiene — State Directory Drift Detection & Orphan Cleanup (57-maintenance)"
# status: active
# anchors: ["defensive-programming", "poka-yoke"]
# upstream: "intern"
# provides: ["hygiene"]
# ---
# Kanonisches Hygiene-Modul fuer mediNix (ADR-57):
#   1. Drift Detection (Boot/Systemwechsel/Pfadereignisse): State-Dir Permissions, Tier-Mounts & Secrets
#   2. Orphan Cleanup (Boot/Systemwechsel/Pfadereignisse): Findet verwaiste Ordner unter /var/lib/medinix
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  profiles = import ../50-foundation/503-policies.nix { inherit lib; };
  df = import ../lib/framework.nix { inherit lib; };
  ntfy =
    config.medinix.manifest.ntfy or {
      udsPath = "/run/ntfy/ntfy.sock";
      udsUrl = "http://localhost";
    };
  driftNtfy = "${ntfy.udsUrl}/mediNix-drift";

  secretFiles = [
    cfg.secrets.sabnzbdApiKeyFile
    cfg.secrets.prowlarrApiKeyFile
    cfg.secrets.jellyfinAdminPasswordFile
    cfg.secrets.navidromeOidcFile
  ];

  # Ereignisquellen: Boot + Systemwechsel + Aenderungen an State-/Medienpfaden.
  # /var/lib/medinix wird nicht-rekursiv beobachtet, damit Schreiblast in
  # Unterverzeichnissen keinen PathChanged-Sturm ausloest.
  driftWatchPaths = lib.unique (
    [
      "/run/current-system"
      "/nix/var/nix/profiles/system"
      "/var/lib/medinix"
      (toString cfg.storage.mediaRoot)
      "${toString cfg.storage.mediaRoot}/downloads"
    ]
    ++ lib.filter (p: p != "") (map toString secretFiles)
  );
  orphanWatchPaths = [
    "/run/current-system"
    "/nix/var/nix/profiles/system"
    "/var/lib/medinix"
  ];

  # ── Drift Detection Skript ─────────────────────────────────────────────────
  driftScript = pkgs.writeShellApplication {
    name = "mediNix-drift-detection";
    runtimeInputs = [
      pkgs.findutils
      pkgs.coreutils
      pkgs.curl
      pkgs.util-linux
    ];
    text = ''
      set -euo pipefail
      NTFY="${driftNtfy}"
      NTFY_SOCK="${ntfy.udsPath}"

      DRIFT=0
      # 1. All state dirs must belong to GID 5000 (media)
      while read -r dir; do
        gid=$(stat -c %g "$dir")
        if [ "$gid" != "${toString df.sharedGid}" ]; then
          DRIFT=1
          curl -s --unix-socket "$NTFY_SOCK" -d "DRIFT: $dir has GID $gid instead of ${toString df.sharedGid} (media)" "$NTFY" || true
        fi
      done < <(find /var/lib -maxdepth 1 -name "*-5[0-9][0-9][0-9]" -type d)

      # 2. Tier-C (Media HDD) mounted?
      MEDIA_ROOT="${toString cfg.storage.mediaRoot}"
      if [ -n "$MEDIA_ROOT" ] && ! mountpoint -q "$MEDIA_ROOT" 2>/dev/null; then
        DRIFT=1
        curl -s --unix-socket "$NTFY_SOCK" -d "CRITICAL: Tier-C ($MEDIA_ROOT) not mounted!" "$NTFY" || true
      fi

      # 3. Tier-B (Downloads-SSD) mounted?
      DOWNLOADS="$MEDIA_ROOT/downloads"
      if [ -d "$DOWNLOADS" ] && ! mountpoint -q "$DOWNLOADS" 2>/dev/null; then
        DRIFT=1
        curl -s --unix-socket "$NTFY_SOCK" -d "WARNING: Tier-B ($DOWNLOADS) not mounted!" "$NTFY" || true
      fi

      # 4. Configured secret files present + not empty (DO NOT log content)
      for sec in "${toString cfg.secrets.sabnzbdApiKeyFile}" \
                 "${toString cfg.secrets.prowlarrApiKeyFile}" \
                 "${toString cfg.secrets.jellyfinAdminPasswordFile}" \
                 "${toString cfg.secrets.navidromeOidcFile}"; do
        if [ -n "$sec" ] && { [ ! -f "$sec" ] || [ ! -s "$sec" ]; }; then
          DRIFT=1
          curl -s --unix-socket "$NTFY_SOCK" -d "DRIFT: Secret missing/empty: $sec" "$NTFY" || true
        fi
      done

      # Fail-closed: gefundener Drift ist ein roter Lauf, kein OK mit ntfy-Notiz.
      if [ "$DRIFT" -ne 0 ]; then
        echo "FAIL: Drift gefunden (siehe oben)" >&2
        exit 1
      fi
      echo "Drift-Detection OK"
    '';
  };

  # ── Orphan Cleanup Skript ──────────────────────────────────────────────────
  knownDirChecks = lib.concatMapStringsSep "\n" (dir: ''
    if [ "$dir" = ${lib.escapeShellArg dir} ]; then
      IS_KNOWN=1
    fi
  '') cfg.knownStateDirs;

  orphanScript = pkgs.writeShellApplication {
    name = "medinix-orphan-cleanup";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.curl
    ];
    text = ''
        set -euo pipefail
        echo "[AI/Admin Context] Checking for orphaned app directories in /var/lib/medinix..."

        BASE_DIR="/var/lib/medinix"
        if [ ! -d "$BASE_DIR" ]; then
          echo "Base directory $BASE_DIR does not exist. Exiting."
          exit 0
        fi

        ORPHANS_FOUND=0
        ORPHAN_LIST=""

        for dir in "$BASE_DIR"/*; do
          [ -e "$dir" ] || continue

          BASENAME="$(basename "$dir")"
          case "$BASENAME" in
            secrets|CROWDSEC-HASH.md)
              continue
              ;;
          esac

          IS_KNOWN=0
          ${knownDirChecks}

          if [ "$IS_KNOWN" -eq 0 ]; then
            echo "WARNING: Orphaned directory found: $dir"
            ORPHANS_FOUND=$((ORPHANS_FOUND + 1))
            ORPHAN_LIST="$ORPHAN_LIST
      - $dir"
          fi
        done

        if [ "$ORPHANS_FOUND" -gt 0 ]; then
          echo "Found $ORPHANS_FOUND orphans. Sending Ntfy alert..."
          curl --unix-socket "${ntfy.udsPath}" -H "Title: mediNix Orphan Cleanup" \
            -H "Tags: warning,broom" \
            -H "Priority: 3" \
            -d "Found $ORPHANS_FOUND orphaned directories in /var/lib/medinix that are no longer managed by the Nix Flake: $ORPHAN_LIST" \
            "${ntfy.udsUrl}/alerts"
          echo "FAIL: $ORPHANS_FOUND verwaiste Verzeichnisse" >&2
          exit 1
        else
          echo "No orphans found. System is clean."
        fi
    '';
  };
in
{
  options.medinix.orphanCleanup = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable the event-driven orphan cleanup check (boot, system switch, path change)";
    };
  };

  config = lib.mkMerge [
    # ── Drift Detection (Boot/Systemwechsel/Pfadereignisse) ──────────────────
    (lib.mkIf (cfg.enable && cfg.observability.driftDetection) {
      systemd.services.mediNix-drift-detection = {
        unitConfig.OnFailure = [ "alert-ntfy@%n.service" ];
        wantedBy = [ "multi-user.target" ];
        after = [ "local-fs.target" ];
        serviceConfig = lib.mkMerge [
          profiles.script
          {
            Type = "oneshot";
            LogRateLimitBurst = 5;
            LogRateLimitIntervalSec = "30s";
          }
        ];
        path = [
          pkgs.findutils
          pkgs.coreutils
          pkgs.curl
          pkgs.util-linux
        ];
        script = "${lib.getExe driftScript}";
      };

      systemd.paths.mediNix-drift-detection = {
        description = "State-/Mount-/Secret-Aenderungen -> Drift-Pruefung";
        wantedBy = [ "paths.target" ];
        pathConfig = {
          PathChanged = driftWatchPaths;
          Unit = "mediNix-drift-detection.service";
        };
      };
    })

    # ── Orphan Cleanup (Boot/Systemwechsel/Pfadereignisse) ───────────────────
    (lib.mkIf (cfg.enable && cfg.orphanCleanup.enable) {
      systemd.services.medinix-orphan-cleanup = {
        unitConfig.OnFailure = [ "alert-ntfy@%n.service" ];
        description = "mediNix Orphan Cleanup Check";
        wantedBy = [ "multi-user.target" ];
        after = [ "local-fs.target" ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = lib.getExe orphanScript;
          User = "root";
        };
      };

      systemd.paths.medinix-orphan-cleanup = {
        description = "State-Dir-Aenderungen -> Orphan-Pruefung";
        wantedBy = [ "paths.target" ];
        pathConfig = {
          PathChanged = orphanWatchPaths;
          Unit = "medinix-orphan-cleanup.service";
        };
      };
    })
  ];
}

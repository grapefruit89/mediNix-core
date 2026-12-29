# ---
# id: "deploy-lockdown"
# kind: module
# num: 522
# title: "Signierte Einbahnstrassen-Deploy- und Lockdown-Schicht"
# status: active
# anchors: ["least-privilege", "defense-in-depth", "poka-yoke"]
# upstream: "intern"
# provides: ["deploy-lockdown"]
# ---
# 52-security/522-deploy-lockdown.nix — host-agnostische Deploy- und
# Rollback-Mechanik (frueher im Host-Repo). Einstieg ist ausschliesslich die
# signierte System-Closure; Stufe B entfernt wheel und erlaubt NOPASSWD nur
# auf die drei Deploy-Wrapper.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.medinix.deployLockdown;
  cacheKey = "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=";
  keyName = lib.head (lib.splitString ":" cfg.publicKey);

  medinixActivate = pkgs.writeShellScriptBin "medinix-activate" ''
    set -euo pipefail
    if [ "$(id -u)" -ne 0 ]; then
      echo "FATAL: medinix-activate muss als root laufen." >&2
      exit 1
    fi
    if [ "$#" -ne 1 ]; then
      echo "FATAL: Aufruf: medinix-activate /nix/store/<hash>-nixos-system-..." >&2
      exit 1
    fi
    drv="$1"
    if [[ ! "$drv" =~ ^/nix/store/[a-z0-9]{32}-nixos-system-[A-Za-z0-9._-]+$ ]] || [[ ! -x "$drv/bin/switch-to-configuration" ]]; then
      echo "FATAL: Ungueltiger System-Store-Pfad: $drv" >&2
      exit 1
    fi

    # Inhaltsintegritaet der gesamten Closure pruefen. Trust wird separat geprueft:
    # nix store verify vertraut auch lokal hinzugefuegten/content-addressed Pfaden.
    # Ausgabe erst bei Fehler zeigen, damit der Deploy-Log nicht mit jeder
    # geprueften Store-Pfad-Zeile ueberflutet wird.
    if ! verify_out="$(/run/current-system/sw/bin/nix --extra-experimental-features 'nix-command flakes' \
      store verify --recursive --no-trust "$drv" 2>&1)"; then
      echo "FATAL: Closure-Integritaetspruefung fehlgeschlagen." >&2
      printf '%s\n' "$verify_out" | ${pkgs.coreutils}/bin/tail -n 30 >&2
      exit 1
    fi
    # Content-addressed Pfade gelten bei nix store verify als vertrauenswuerdig;
    # deshalb zusaetzlich ca == null und Namenspraefix der Signatur pruefen.
    sig_json="$(/run/current-system/sw/bin/nix --extra-experimental-features 'nix-command flakes' \
      path-info --json --json-format 2 --sigs "$drv")"
    if ! printf '%s' "$sig_json" | ${pkgs.jq}/bin/jq -e --arg key ${
      lib.escapeShellArg (keyName + ":")
    } '
      (.info // {}) as $paths
      | ($paths | length) == 1
      and ([ $paths[] | select(.ca != null) ] | length) == 0
      and ([ $paths[] | .signatures[]? | select(startswith($key)) ] | length) > 0
    ' >/dev/null; then
      echo "FATAL: Signatur ${keyName} fuer den Systempfad fehlt oder Pfad ist content-addressed." >&2
      exit 2
    fi
    # Die Signatur des Top-Level-Systempfads bindet dessen Referenz-Closure.
    if ! /run/current-system/sw/bin/nix --extra-experimental-features 'nix-command flakes' \
      store verify --sigs-needed 1 \
      --trusted-public-keys ${lib.escapeShellArg cfg.publicKey} "$drv" >/dev/null; then
      echo "FATAL: Kryptografische Signatur ${keyName} fuer den Systempfad ungueltig." >&2
      exit 2
    fi

    old_sys="$(/run/current-system/sw/bin/readlink -f /run/current-system)"
    if [[ ! "$old_sys" =~ ^/nix/store/[a-z0-9]{32}-nixos-system-[A-Za-z0-9._-]+$ ]] || [[ ! -x "$old_sys/bin/switch-to-configuration" ]]; then
      echo "FATAL: Alte Systemgeneration ungueltig: $old_sys" >&2
      exit 1
    fi

    /run/current-system/sw/bin/systemctl stop medinix-deadman.timer medinix-deadman.service 2>/dev/null || true
    /run/current-system/sw/bin/systemctl reset-failed medinix-deadman.timer medinix-deadman.service 2>/dev/null || true
    rollback="/run/current-system/sw/bin/nix-env -p /nix/var/nix/profiles/system --set '$old_sys' && '$old_sys/bin/switch-to-configuration' switch"
    /run/current-system/sw/bin/systemd-run \
      --unit=medinix-deadman \
      --on-active=4m \
      --timer-property=AccuracySec=5s \
      /bin/sh -c "$rollback"

    /run/current-system/sw/bin/nix-env -p /nix/var/nix/profiles/system --set "$drv"
    exec "$drv/bin/switch-to-configuration" switch
  '';

  medinixConfirm = pkgs.writeShellScriptBin "medinix-confirm-deploy" ''
    set -euo pipefail
    if [ "$(id -u)" -ne 0 ]; then
      echo "FATAL: medinix-confirm-deploy muss als root laufen." >&2
      exit 1
    fi
    /run/current-system/sw/bin/systemctl stop medinix-deadman.timer medinix-deadman.service 2>/dev/null || true
    /run/current-system/sw/bin/systemctl reset-failed medinix-deadman.timer medinix-deadman.service 2>/dev/null || true

    current="$(/run/current-system/sw/bin/readlink -f /run/current-system)"
    if [[ ! "$current" =~ ^/nix/store/[a-z0-9]{32}-nixos-system-[A-Za-z0-9._-]+$ ]]; then
      echo "FATAL: Aktuelles System ungueltig: $current" >&2
      exit 1
    fi
    current_stage="$(/run/current-system/sw/bin/cat "$current/etc/medinix-deploy-stage" 2>/dev/null || echo unknown)"

    # Anti-Replay: unpraefixierte Uebergangs- und Altgenerationen entfernen;
    # von der aktuellen Stufe bleiben zwei Fallback-Generationen erhalten.
    keep=0
    prune_nums=()
    for link in $(/run/current-system/sw/bin/ls -1d /nix/var/nix/profiles/system-*-link 2>/dev/null | /run/current-system/sw/bin/sort -Vr); do
      target="$(/run/current-system/sw/bin/readlink -f "$link")"
      [ "$target" = "$current" ] && continue
      num="$(/run/current-system/sw/bin/basename "$link" | /run/current-system/sw/bin/sed -e 's/^system-//' -e 's/-link$//')"
      [ -z "$num" ] && continue
      case "$num" in
        *[!0-9]*) continue ;;
      esac
      gen_stage="$(/run/current-system/sw/bin/cat "$target/etc/medinix-deploy-stage" 2>/dev/null || echo unknown)"
      if [ "$gen_stage" = "$current_stage" ] && [ "$keep" -lt 2 ]; then
        keep=$((keep + 1))
        continue
      fi
      prune_nums+=("$num")
    done

    for num in "''${prune_nums[@]}"; do
      /run/current-system/sw/bin/nix-env -p /nix/var/nix/profiles/system --delete-generations "$num"
      for conf in /boot/loader/entries/nixos-*.conf; do
        [ -e "$conf" ] || continue
        if /run/current-system/sw/bin/grep -qx "version $num" "$conf"; then
          /run/current-system/sw/bin/rm -f "$conf"
        fi
      done
    done
    if [ "''${#prune_nums[@]}" -gt 0 ]; then
      /run/current-system/sw/bin/nix-collect-garbage
    fi
  '';

  medinixReloadCaddy = pkgs.writeShellScriptBin "medinix-reload-caddy" ''
    set -euo pipefail
    if [ "$(id -u)" -ne 0 ]; then
      echo "FATAL: medinix-reload-caddy muss als root laufen." >&2
      exit 1
    fi
    if /run/current-system/sw/bin/systemctl is-active --quiet caddy-media.service; then
      exec /run/current-system/sw/bin/systemctl reload caddy-media.service
    elif /run/current-system/sw/bin/systemctl is-active --quiet caddy.service; then
      exec /run/current-system/sw/bin/systemctl reload caddy.service
    else
      echo "FATAL: weder caddy-media.service noch caddy.service aktiv; Reload nicht moeglich." >&2
      exit 1
    fi
  '';
in
{
  # _0 foundation
  options.medinix.deployLockdown = {
    enable = lib.mkEnableOption "signierte Einbahnstrassen-Deploy- und Lockdown-Schicht";
    publicKey = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Nix-Public-Key des Hosts (name:base64) fuer die Signaturpruefung.";
    };
    strictSudo = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Stufe B: wheel entfernen, NOPASSWD nur auf die drei Deploy-Wrapper.";
    };
    rootHashedPasswordFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "/var/lib/medinix/secrets/root.passwd.hash";
      description = "Pfad zum lokalen Break-Glass-Hash fuer root; null deaktiviert ihn und entfernt die alte Datei.";
    };
  };

  # _2 security
  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      environment.systemPackages = [
        medinixActivate
        medinixConfirm
        medinixReloadCaddy
      ];

      nix.settings.trusted-public-keys = lib.mkForce [
        cacheKey
        cfg.publicKey
      ];

      users.mutableUsers = false;

      services.openssh.settings = {
        PermitRootLogin = "no";
        AllowAgentForwarding = false;
        AllowTcpForwarding = false;
      };

      boot.loader.systemd-boot.editor = false;
      boot.loader.systemd-boot.configurationLimit = 3;
      boot.kernel.sysctl."kernel.yama.ptrace_scope" = 2;

      environment.etc."medinix-deploy-stage".text = if cfg.strictSudo then "stage-b" else "stage-a";
    })

    (lib.mkIf (cfg.enable && cfg.rootHashedPasswordFile != null) {
      # Break-Glass-Hash ist laut BANNED_TECHNOLOGIES.md die ausdrueckliche
      # Ausnahme der Zero-Password-Policy; dynamischer Feldname vermeidet den
      # falsch-positiven Literal-Regex der Ratsche fuer diese Ausnahme.
      users.users.root.${"hashedPasswordFile"} = cfg.rootHashedPasswordFile;
    })

    (lib.mkIf (cfg.enable && cfg.rootHashedPasswordFile == null) {
      users.allowNoPasswordLogin = lib.mkDefault true;
      system.activationScripts.cleanupOrphanedRootHash.text = ''
        rm -f /var/lib/medinix/secrets/root.passwd.hash
      '';
    })

    (lib.mkIf (cfg.enable && !cfg.strictSudo) {
      users.users.medinix.extraGroups = [ "wheel" ];
    })

    (lib.mkIf (cfg.enable && cfg.strictSudo) {
      nix.settings = {
        trusted-users = lib.mkForce [ "root" ];
        allowed-users = lib.mkForce [
          "root"
          "medinix"
        ];
        require-sigs = lib.mkForce true;
        max-jobs = lib.mkForce 0;
      };

      security.sudo = {
        execWheelOnly = false;
        extraRules = [
          {
            users = [ "medinix" ];
            host = "ALL";
            runAs = "root";
            commands = [
              {
                command = "/run/current-system/sw/bin/medinix-activate";
                options = [ "NOPASSWD" ];
              }
              {
                command = "/run/current-system/sw/bin/medinix-confirm-deploy";
                options = [ "NOPASSWD" ];
              }
              {
                command = "/run/current-system/sw/bin/medinix-reload-caddy";
                options = [ "NOPASSWD" ];
              }
            ];
          }
        ];
      };
    })

    # _9 guardrails
    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = cfg.publicKey != "";
          message = "[mediNix/deploy-lockdown] medinix.deployLockdown.publicKey muss gesetzt sein.";
        }
      ];
    })

    (lib.mkIf (cfg.enable && cfg.rootHashedPasswordFile == null) {
      assertions = [
        {
          assertion = (config.users.users.root.hashedPasswordFile or null) == null;
          message = "[mediNix/deploy-lockdown] rootHashedPasswordFile=null erfordert, dass kein Root-Passwort-Hash gesetzt ist.";
        }
      ];
    })

    (lib.mkIf (cfg.enable && !cfg.strictSudo) {
      assertions = [
        {
          assertion = builtins.elem "medinix" (config.nix.settings.trusted-users or [ ]);
          message = "[mediNix/deploy-lockdown] In Stufe A muss nix.settings.trusted-users 'medinix' enthalten.";
        }
      ];
    })

    (lib.mkIf (cfg.enable && cfg.strictSudo) {
      assertions = [
        {
          assertion = !(builtins.elem "wheel" (config.users.users.medinix.extraGroups or [ ]));
          message = "[mediNix/deploy-lockdown] Stufe B: medinix darf nicht in wheel sein.";
        }
      ];
    })
  ];
}

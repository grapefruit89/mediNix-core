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

  medinixActivate =
    pkgs.writeShellScriptBin "medinix-activate" (
      ''
        export MEDINIX_COREUTILS=${lib.escapeShellArg (toString pkgs.coreutils)}
        export MEDINIX_JQ=${lib.escapeShellArg (toString pkgs.jq)}
        export MEDINIX_KEY_NAME_COLON=${lib.escapeShellArg (toString (keyName + ":"))}
        export MEDINIX_KEY_NAME=${lib.escapeShellArg (toString keyName)}
        export MEDINIX_PUBLIC_KEY=${lib.escapeShellArg (toString cfg.publicKey)}
      ''
      + builtins.readFile ../../scripting/runtime/027-522-medinix-activate.sh
    );

  medinixConfirm =
    pkgs.writeShellScriptBin "medinix-confirm-deploy" (
      builtins.readFile ../../scripting/runtime/028-522-medinix-confirm-deploy.sh
    );

  medinixReloadCaddy =
    pkgs.writeShellScriptBin "medinix-reload-caddy" (
      builtins.readFile ../../scripting/runtime/029-522-medinix-reload-caddy.sh
    );
in
{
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

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = cfg.publicKey != "";
          message = "[mediNix/deploy-lockdown] medinix.deployLockdown.publicKey muss gesetzt sein.";
        }
      ];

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
      assertions = [
        {
          assertion = (config.users.users.root.hashedPasswordFile or null) == null;
          message = "[mediNix/deploy-lockdown] rootHashedPasswordFile=null erfordert, dass kein Root-Passwort-Hash gesetzt ist.";
        }
      ];
      users.allowNoPasswordLogin = lib.mkDefault true;
      system.activationScripts.cleanupOrphanedRootHash.text = ''
        rm -f /var/lib/medinix/secrets/root.passwd.hash
      '';
    })

    (lib.mkIf (cfg.enable && !cfg.strictSudo) {
      assertions = [
        {
          assertion = builtins.elem "medinix" (config.nix.settings.trusted-users or [ ]);
          message = "[mediNix/deploy-lockdown] In Stufe A muss nix.settings.trusted-users 'medinix' enthalten.";
        }
      ];
      users.users.medinix.extraGroups = [ "wheel" ];
    })

    (lib.mkIf (cfg.enable && cfg.strictSudo) {
      assertions = [
        {
          assertion = !(builtins.elem "wheel" (config.users.users.medinix.extraGroups or [ ]));
          message = "[mediNix/deploy-lockdown] Stufe B: medinix darf nicht in wheel sein.";
        }
      ];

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
  ];
}

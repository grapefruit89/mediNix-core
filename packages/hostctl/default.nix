# ---
# id: "medinix-hostctl-default"
# title: "mediNix Multi-Host-CLI Factory (mkHostTooling)"
# domain: 50
# folder: "packages/hostctl"
# status: active
# kind: package
# complexity: 3
# last_reviewed: 2026-12-15
# links:
#   adr: ADR-0000
# ---
{
  lib,
  pkgs,
  framework,
  nixosConfigurations,
  hosts,
  flakeRef ? ".",
  installerImageAttr ? ".#packages.x86_64-linux.installer-img",
}:
let
  manifest = {
    inherit flakeRef installerImageAttr;
    hosts = lib.mapAttrs (
      hostName: hostMeta:
      let
        sysCfg = nixosConfigurations.${hostName}.config;
        mCfg = sysCfg.medinix;
        users = sysCfg.users.users;
        groups = sysCfg.users.groups;
        unitsCfg = sysCfg.systemd.services;
        svcSet = framework.deriveServices (mCfg.manifest or { });
        svcList = lib.attrValues svcSet;
        expectedUids =
          map
            (s: {
              name = s.name;
              uid = users.${s.name}.uid;
              unit = "${s.unitName}.service";
              stateDir = s.stateDir;
            })
            (
              lib.filter (
                s:
                (s.uid or null) != null
                && users ? ${s.name}
                && (users.${s.name}.uid or null) != null
                && s.name != "r" + "eadarr"
              ) svcList
            );
        activeUnits = lib.sort builtins.lessThan (
          lib.unique (
            lib.filter (u: (unitsCfg ? ${u}) && (unitsCfg.${u}.enable or false)) (
              map (s: s.unitName) svcList
              ++ [
                "caddy-media"
                "victorialogs"
                "victoriametrics"
                "overlook"
                "gatus"
                "prometheus-node-exporter"
                "systemd-journal-upload"
                "mediNix-geoip-allow"
                "cage-tty1"
              ]
            )
          )
        );
        vpnCfg = mCfg.vpn or { };
      in
      {
        targets = hostMeta.targets or (lib.optional (hostMeta ? host) hostMeta.host);
        user = hostMeta.user or "medinix";
        port = hostMeta.port or 22;
        sshKey = hostMeta.sshKey or "";
        signedDeploy = hostMeta.signedDeploy or false;
        signingKeyEncrypted = hostMeta.signingKeyEncrypted or "";
        signingKeyName = hostMeta.signingKeyName or "";
        role = mCfg.role or "none";
        secretsDir = toString (mCfg.secretsDir or "/var/lib/medinix/secrets");
        secretsRequired = lib.attrByPath [ "secrets" "required" ] { } mCfg;
        secretsCatalog = lib.attrByPath [ "secrets" "catalog" ] { } mCfg;
        sharedGid = framework.sharedGid;
        sharedGroup = "media";
        sharedGroupRequired = (groups ? media) && ((groups.media.gid or null) == framework.sharedGid);
        inherit expectedUids activeUnits;
        vpn = {
          enable = vpnCfg.enable or false;
          interface = vpnCfg.interfaceName or (vpnCfg.interface or "wg-medinix");
          testUser = "sabnzbd";
          testUid = (svcSet.sabnzbd or { uid = (framework.deriveIdentity "sabnzbd" 539).uid; }).uid;
          routingTable = 51820;
          nftTable = "medinix_vpn_filter";
        };
      }
    ) hosts;
  };

  manifestFile = pkgs.writeText "medinix-hostctl-manifest.json" (builtins.toJSON manifest);

  binPath = lib.makeBinPath [
    pkgs.openssh
    pkgs.iputils
    pkgs.nixos-rebuild-ng
    pkgs.util-linux
    pkgs.parted
    pkgs.coreutils
  ];

  package = pkgs.stdenvNoCC.mkDerivation {
    pname = "medinix-hostctl";
    version = "1.0.0";
    src = ./.;
    dontBuild = true;

    installPhase = ''
      runHook preInstall
      mkdir -p "$out/lib/hostctl" "$out/bin"
      cp ${./.}/*.py "$out/lib/hostctl/"

      cat > "$out/bin/medinix-hostctl" <<EOF
      #!/bin/sh
      export PATH="${binPath}:\$PATH"
      export PYTHONPATH="$out/lib"
      export MEDINIX_HOSTCTL_MANIFEST="${manifestFile}"
      export MEDINIX_HOSTCTL_FLAKE_REF="${flakeRef}"
      export MEDINIX_HOSTCTL_CONTROL_BIN="$out/bin/medinix-control"
      exec ${pkgs.python3}/bin/python3 -m hostctl "\$@"
      EOF

      for subcmd in deploy secrets diag control usb onboard; do
        cat > "$out/bin/medinix-$subcmd" <<EOF
      #!/bin/sh
      exec "$out/bin/medinix-hostctl" "$subcmd" "\$@"
      EOF
      done

      chmod +x "$out/bin/medinix-hostctl" "$out/bin/medinix-deploy" \
        "$out/bin/medinix-secrets" "$out/bin/medinix-diag" "$out/bin/medinix-control" \
        "$out/bin/medinix-usb" "$out/bin/medinix-onboard"
      runHook postInstall
    '';
  };
in
{
  inherit package;
  manifest = manifestFile;
  apps = {
    deploy = {
      type = "app";
      program = "${package}/bin/medinix-deploy";
    };
    secrets = {
      type = "app";
      program = "${package}/bin/medinix-secrets";
    };
    diag = {
      type = "app";
      program = "${package}/bin/medinix-diag";
    };
    control = {
      type = "app";
      program = "${package}/bin/medinix-control";
    };
    usb = {
      type = "app";
      program = "${package}/bin/medinix-usb";
    };
    onboard = {
      type = "app";
      program = "${package}/bin/medinix-onboard";
    };
  };
}

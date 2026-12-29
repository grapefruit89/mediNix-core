# ---
# id: "exporters"
# kind: module
# num: 585
# title: "Exporters — Manifest-driven Prometheus Exporters (Observability-Konsument)"
# status: active
# anchors: ["ssot-principle", "least-privilege", "site-reliability-engineering"]
# upstream: "intern"
# provides: ["exporters"]
# ---
# Reiner Manifest-Konsument: Kennt keinen Dienst namentlich.
# Iteriert über config.medinix.manifest und generiert für alle
# Dienste mit `metrics.enable && metrics.type == "exportarr"`
# einen gehärteten Exportarr-Dienst auf Port 8000 + m.num.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  profiles = import ../50-foundation/503-policies.nix { inherit lib; };
  df = import ../lib/framework.nix { inherit lib; };

  # Aktive Dienste mit Exportarr-Metriken filtern
  exportarrServices = lib.filterAttrs (
    _: m: m.enable && (m.metrics.enable or false) && (m.metrics.type or "none") == "exportarr"
  ) (config.medinix.manifest or { });

  # Identitaet je Exporter: eigener UPG-Account, uid = gid = Port = 8000 + num
  # (ADR-0000: uid == port). Deklariert wird nur die ABSICHT; die Konten leitet
  # die Engine ab (ADR-040/L-046: kein Modul schreibt users.*, waehrend es das
  # Manifest liest).
  unitOf = name: "exportarr-${name}";
  uidOf = m: df.exporterPort m.num;

  # Generiere einen systemd-Service pro exportarr-fähigem Dienst
  mkExportarrService =
    name: m:
    let
      unit = unitOf name;
      exporterPort = df.exporterPort m.num;

      # Exportarr braucht einen API-Key, sonst beendet es sich mit der
      # Usage-Meldung (status=1). Der Key kommt aus demselben versiegelten
      # Blob wie beim Dienst selbst (medinix.secrets.<name>ApiKeyFile).
      apiKeyFile = config.medinix.secrets."${name}ApiKeyFile" or null;
      credentialName = "${name}-api-key";
    in
    {
      name = unit;
      value = {
        description = "Exportarr Prometheus Exporter for ${m.ui.title or name}";
        after = [
          "network-online.target"
          "${name}.service"
        ];
        requires = [ "network-online.target" ];
        wantedBy = [ "multi-user.target" ];
        onFailure = [ "alert-ntfy@%p.service" ];
        serviceConfig = lib.mkMerge [
          # network-Profile: Go binary, port binding via CAP_NET_BIND_SERVICE
          profiles.network
          {
            SocketBindAllow = [ "ipv4:tcp:${toString exporterPort}" ];
            SocketBindDeny = [ "any" ];
            ExecStart =
              "${pkgs.exportarr}/bin/exportarr ${name} --interface ${m.ip} --port ${toString exporterPort} --url http://${m.ip}:${toString m.port}"
              + lib.optionalString (
                apiKeyFile != null
              ) " --api-key-file /run/credentials/${unit}.service/${credentialName}";
            User = unit;
            Group = unit;
            UMask = "0002";
            Restart = "on-failure";
            RestartSec = "10s";
          }
          (lib.optionalAttrs (apiKeyFile != null) {
            LoadCredentialEncrypted = [ "${credentialName}:${apiKeyFile}" ];
          })
        ];
      };
    };
in
{
  # _8 observability
  config = lib.mkMerge [
    {
      systemd.services = lib.listToAttrs (lib.mapAttrsToList mkExportarrService exportarrServices);

      # ABSICHT (ADR-040): die Engine leitet daraus die Konten ab.
      medinix.exporters = lib.listToAttrs (
        lib.mapAttrsToList (name: m: {
          name = unitOf name;
          value.num = m.num;
        }) exportarrServices
      );

      # Fabrik-Registrierung: der ADR-50-Guardrail (591) prueft damit User/
      # Group/StateDirectory dieser Units (stateDir = null: stateless).
      medinix.factoryUnits = lib.listToAttrs (
        lib.mapAttrsToList (name: m: {
          name = unitOf name;
          value = {
            uid = uidOf m;
            stateDir = null;
          };
        }) exportarrServices
      );
    }

    # _9 guardrails
    {
      assertions = [
        ((import ../lib/version-ratchet.nix { inherit lib; }).assertionFor "exportarr"
          pkgs.exportarr.version
        )
      ];
    }
  ];
}

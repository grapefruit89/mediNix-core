# ---
# id: "router-adapter-speedport"
# kind: library
# title: "Speedport Smart 4 — Router-Adapter für 513-cloudflare-dns"
# status: active
# anchors: ["separation-of-concerns", "defensive-programming"]
# upstream: "intern"
# provides: ["router-adapter-speedport"]
# requires: ["ddns"]
# ---
# Reiner Hardware-Übersetzer. Weiß NICHTS über Cloudflare, DNS-Records oder
# Timer — das ist Aufgabe von 513-cloudflare-dns.nix.
#
# Vertrag:
#   routerScripts.check     → stdout = aktuelle WAN-IPv4, exit 0/1
#   routerScripts.reconnect → stdout = neue WAN-IPv4, exit 0/1
#
# Beide Aktionen laufen in EINER Login-Session via speedport-api.
# Kein Dauerpolling, keine Retry-Schleife mit neuen Logins.
# Login-Budget: 1 pro Aufruf.
#
# Reconnect-Ablauf (EIN Login):
#   sp.login() → alte IP + Uptime lesen → try: sp.reconnect()
#   → 25s asyncio.sleep (15s Reset + 10s Puffer)
#   → bis zu 3× Status-Read (gleiche Session, KEIN neuer Login)
#   → Erfolg = new_up > old_up und gültige IPv4 → neue IP auf stdout
#   → new_up < old_up → FATAL
#   → new_ip == old_ip bei new_up > old_up → WARN, trotzdem exit 0 mit IP
#   → Fehlschlag = exit 1 → OnFailure → alert-ntfy
{
  lib,
  pkgs,
  config,
  ...
}:

let
  cfg = config.medinix;
  ddns = cfg.dns.ddns;

  # speedport-api 0.6.0 komplett inline gebaut (kein separates Helfer-Modul mehr)
  speedportPkg = pkgs.python3Packages.buildPythonPackage rec {
    pname = "speedport-api";
    version = "0.6.0";
    pyproject = true;
    src = pkgs.fetchPypi {
      inherit pname version;
      hash = "sha256-QVewcFQeSfhSNHE++jEVI9ZWTew5hfl9Un47//oIx6c=";
    };
    build-system = [ pkgs.python3Packages.setuptools ];
    propagatedBuildInputs = [
      pkgs.python3Packages.aiohttp
      pkgs.python3Packages.pycryptodome
    ];
    doCheck = false;
  };

  pythonEnv = pkgs.python3.withPackages (_: [ speedportPkg ]);

  speedportClient = pkgs.writeText "speedport-client.py" (builtins.readFile ../../scripting/runtime/074-speedport-client.py);

  readPw = ''
    if [ -n "''${CREDENTIALS_DIRECTORY:-}" ] && [ -r "$CREDENTIALS_DIRECTORY/speedport-password" ]; then
      PW_FILE="$CREDENTIALS_DIRECTORY/speedport-password"
    elif [ -n "''${SPEEDPORT_PASSWORD_FILE:-}" ] && [ -r "$SPEEDPORT_PASSWORD_FILE" ]; then
      PW_FILE="$SPEEDPORT_PASSWORD_FILE"
    else
      echo "FATAL: speedport password not found (neither in credentials directory nor SPEEDPORT_PASSWORD_FILE)" >&2
      exit 1
    fi
  '';

in
{
  config =
    lib.mkIf
      (cfg.enable && cfg.dns.mode == "standalone" && ddns.enable && ddns.wanIp.provider == "speedport")
      {
        medinix._internal.ddns.routerScripts = {
          check = pkgs.writeShellScript "speedport-check" ''
            set -euo pipefail
            ${readPw}
            ROUTER="''${SPEEDPORT_HOST:-${if ddns.wanIp.routerIp != null then ddns.wanIp.routerIp else ""}}"
            if [ -z "$ROUTER" ]; then
              ROUTER=$(ip -4 route show default 2>/dev/null | awk 'NR==1 {print $3}')
            fi
            [ -n "$ROUTER" ] || { echo "FATAL: no router IP or default route" >&2; exit 1; }
            exec ${pythonEnv}/bin/python3 ${speedportClient} check "$ROUTER" "$PW_FILE"
          '';

          reconnect = pkgs.writeShellScript "speedport-reconnect" ''
            set -euo pipefail
            ${readPw}
            ROUTER="''${SPEEDPORT_HOST:-${if ddns.wanIp.routerIp != null then ddns.wanIp.routerIp else ""}}"
            if [ -z "$ROUTER" ]; then
              ROUTER=$(ip -4 route show default 2>/dev/null | awk 'NR==1 {print $3}')
            fi
            [ -n "$ROUTER" ] || { echo "FATAL: no router IP or default route" >&2; exit 1; }
            exec ${pythonEnv}/bin/python3 ${speedportClient} reconnect "$ROUTER" "$PW_FILE"
          '';
        };
      };
}

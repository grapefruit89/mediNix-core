# ---
# id: "framework"
# title: "Dezimalrahmen + Registry + Manifest-Schema (eine Datei)"
# domain: 50
# folder: 50-core
# status: active
# kind: library
# complexity: 2
# last_reviewed: 2026-12-18
# anchors: ["ssot-principle", "dry", "design-by-contract", "mece"]
# links:
#   adr: ADR-0000
# upstream: "intern"
# ---
# 50-core/framework.nix — der Dezimalrahmen in EINER Datei.
#
# Zusammengelegt am 2026-12-11 (Dekaden-Verdichtung): `derive.nix` (1,5 KiB),
# `registry.nix` (4 KiB) und `manifest.nix` (3,5 KiB) waren drei Dateien fuer
# denselben Vertrag. Inhalt unveraendert, nur eine Import-Adresse:
#
#   (import ../50-core/framework.nix { inherit lib; }).registry.services
#   (import ../50-core/framework.nix { inherit lib; }).sharedGid
#
# Die Ableitungsformel bleibt die EINZIGE Quelle: Port = UID = Primaer-GID =
# num * 10 (ADR-0000 §4). `framework` ist der rec-Block, `registry` und
# `manifest` haengen daneben; alle Rahmen-Werte (sharedGid, decadeOf, derive, …)
# liegen zusaetzlich auf der obersten Ebene, damit bestehende Aufrufer
# `(import …).sharedGid` unveraendert weiterverwenden koennen.
{ lib }:
let
  # ── 1. Dezimalrahmen (ex derive.nix) ─────────────────────────────────────
  framework = rec {
    # Projektziffer (num / 100). Alle mediNix-Dienste liegen in 5xx (ADR-0000).
    projectDigit = 5;
    # H000 — geteilte Ablage, NUR als supplementary Gruppe (nie Primaergruppe).
    sharedGid = projectDigit * 1000;

    # Universelle 10-Slot-Taxonomie (ADR-0000 §3).
    decadeNames = {
      "0" = "foundation";
      "1" = "access";
      "2" = "security";
      "3" = "ingestion";
      "4" = "processing";
      "5" = "core";
      "6" = "exposition";
      "7" = "maintenance";
      "8" = "observability";
      "9" = "guardrails";
    };

    decadeOf = num: (num / 10) - (num / 100) * 10;
    leafOf = num: num - (num / 10) * 10;

    # Ableitung: Port = UID = Primaer-GID = num*10 (UPG, ADR-0000 §4).
    derive = name: num: {
      inherit name num;
      port = num * 10;
      uid = num * 10;
      primaryGid = num * 10;
      # Loopback-Adresse: 127.0.(P·10+D).B — aus num und Projektziffer abgeleitet.
      ip = "127.0.${toString (projectDigit * 10 + decadeOf num)}.${toString (leafOf num)}";
      stateDir = "/var/lib/${name}"; # ADR-0000 §4: ohne Port-Suffix
      inherit projectDigit sharedGid;
      decadeIndex = decadeOf num;
      decadeName = decadeNames.${toString (decadeOf num)} or "unknown";
    };
  };

  # ── 2. Registry / SSoT (ex registry.nix) ─────────────────────────────────
  registry =
    let
      # EINE Ableitungs-Formel (50-core/framework.nix) — nicht doppelt pflegen (DRY/SSOT).

      mkServiceWithUnit = name: number: profile: caddyClass: unitName: {
        inherit name;
        unitName = if unitName != null then unitName else name;
        inherit (framework.derive name number)
          num
          port
          uid
          ip
          sharedGid
          stateDir
          ;
        hardeningProfile = profile;
        inherit caddyClass;
      };
      mkService =
        name: number: profile: caddyClass:
        mkServiceWithUnit name number profile caddyClass name;

      mkNoPortWithUnit = name: number: profile: caddyClass: unitName: {
        inherit name;
        inherit unitName;
        num = number;
        port = null;
        # Unit ohne eigenen Listener: Account existiert (z. B. 513 -> 5130), aber keine Bindung
        uid = if unitName != null then number * 10 else null;
        inherit (framework.derive name number) sharedGid ip;
        stateDir = null;
        hardeningProfile = profile;
        inherit caddyClass;
      };
      mkUdsService =
        name: number: profile: caddyClass: unitName:
        (mkServiceWithUnit name number profile caddyClass unitName)
        // {
          uds_socket = true;
          uds_path = "/run/${name}/${name}.sock";
          # Der Host-Header ist fuer einen Unix-Socket ohne Bedeutung; curl
          # braucht trotzdem eine syntaktisch gueltige URL (--unix-socket).
          uds_url = "http://localhost";
          # port NICHT überschreiben — bleibt number * 10
        };
    in
    rec {
      services = {
        caddy = mkService "caddy" 511 "network" "none";
        pocket-id = mkUdsService "pocket-id" 512 "network" "public" "pocket-id";
        # L1a: "network", nicht "script". `script` setzt PrivateNetwork = true und
        # RestrictAddressFamilies = [ "AF_UNIX" ] — ein DDNS-Client ohne Netz ist
        # nutzlos. Das Modul uebergibt "network"; die Registry war falsch.
        cloudflare-dns = mkNoPortWithUnit "cloudflare-dns" 513 "network" "none" "cloudflare-ddns";
        # Die Zweit-Unit `cloudflare-ddns-reconnect` (513-ddns.nix) steht bewusst
        # NICHT in dieser Registry: sie hat keinen eigenen Account, keinen Port und
        # teilt uid/stateDir mit cloudflare-dns. Sie uebergibt ihr Profil explizit.
        blocky = mkNoPortWithUnit "blocky" 515 "network" "none" "blocky";
        crowdsec = mkNoPortWithUnit "crowdsec" 516 "network" "none" "crowdsec";
        # L1b-Folge: 517 handbaut seine serviceConfig (517-oauth2-proxy.nix) und
        # nutzt das Profil noch nicht. Der Wert hier ist der SOLL-Zustand.
        oauth2-proxy = mkUdsService "oauth2-proxy" 517 "network" "none" "oauth2-proxy";

        sonarr = mkService "sonarr" 532 "dotnet" "internal";
        radarr = mkService "radarr" 533 "dotnet" "internal";
        readarr = mkService "readarr" 534 "dotnet" "internal";
        lidarr = mkService "lidarr" 535 "dotnet" "internal";
        prowlarr = mkService "prowlarr" 536 "dotnet" "internal";

        sabnzbd = mkService "sabnzbd" 541 "python" "internal";

        jellyfin = mkService "jellyfin" 551 "dotnet-gpu" "stream";
        audiobookshelf = mkService "audiobookshelf" 552 "nodejs" "stream";
        navidrome = mkUdsService "navidrome" 553 "nodejs" "stream" "navidrome";
        seerr = mkService "seerr" 554 "nodejs" "public";
        readmeabook = mkService "readmeabook" 555 "nodejs" "public";
        droppedneedle = mkService "droppedneedle" 556 "network" "public";

        # L1a: "base", nicht "network". 582 uebergibt "base" bewusst (der Dienst
        # pollt HTTP-Endpunkte; `network` braechte IPAddressDeny/SocketBind* und
        # PrivateDevices — ungeprueft). Die Registry war der SOLL-Wert, das Modul
        # der Ist-Zustand; jetzt steht beides gleich.
        gatus = mkService "gatus" 582 "base" "internal";
        overlook = mkService "overlook" 589 "base" "internal";

        # caddyClass "internal" (RT-5/Doc-Konsistenz): 581 veröffentlicht den
        # ntfy-vHost als internal (Assertion verbietet public/stream) — die
        # Registry dokumentiert dasselbe, statt "none" zu behaupten.
        ntfy = mkUdsService "ntfy" 581 "network" "internal" "ntfy";
      };

      ports = lib.filterAttrs (_: v: v != null) (builtins.mapAttrs (_: svc: svc.port) services);
    };

  # ── 3. Manifest-Schema (ex manifest.nix) ─────────────────────────────────
  manifest =
    let
      schemaVersion = 1;

      accessGroups = [
        "stream"
        "internal"
        "public"
        "idp"
        "none"
      ];

      monitoringTypes = [
        "http"
        "tcp"
        "systemd"
        "none"
      ];

      metricsTypes = [
        "exportarr"
        "native"
        "none"
      ];

      uiGroups = [
        "Media"
        "Acquisition"
        "Transfer"
        "Observability"
        "Security"
      ];

      opsPriorities = [
        "low"
        "medium"
        "high"
      ];

      arrRoles = [
        "none"
        "media-manager"
        "indexer"
        "downloader"
      ];

      # mkManifestEntry:
      # Erzeugt einen vollstaendigen, schema-validierten Dienst-Steckbrief fuer config.medinix.manifest.<name>.
      # Validiert essentielle Invarianten (num 500..599, Slot-0-Schutz, accessGroup) zur Eval-Zeit per Assertion.
      mkManifestEntry =
        {
          name,
          num,
          accessGroup,
          enable ? true,
          hasDaemon ? true,
          ui ? { },
          monitoring ? { },
          metrics ? { },
          ops ? { },
          arr ? { },
          sources ? { },
          allowUnauthenticated ? false,
          unauthenticatedPaths ? [ ],
          customConfig ? "",
          role ? null,
          capabilities ? [ ],
          extraGroups ? [ ],
          needsSharedGroup ? null,
          needsMediaGroup ? null,
        }:
        assert (
          lib.assertMsg (num >= 500 && num <= 599)
            "mkManifestEntry [${name}]: num muss zwischen 500 und 599 liegen (ADR-0000), gegeben: ${toString num}"
        );
        assert (
          lib.assertMsg ((num - (num / 10) * 10) != 0 || !hasDaemon)
            "mkManifestEntry [${name}]: Slot 0 (num=${toString num}) ist fuer Ordner/Engines reserviert und darf keinen Daemon tragen (ADR-0000 §2)"
        );
        assert (
          lib.assertMsg (lib.elem accessGroup accessGroups) "mkManifestEntry [${name}]: ungueltige accessGroup '${accessGroup}'! Erlaubt: ${lib.concatStringsSep ", " accessGroups}"
        );
        {
          inherit
            schemaVersion
            enable
            hasDaemon
            num
            accessGroup
            allowUnauthenticated
            unauthenticatedPaths
            customConfig
            role
            capabilities
            extraGroups
            needsSharedGroup
            needsMediaGroup
            ;

          ui = {
            title = name;
            description = "";
            icon = name;
            group = "Media";
            showOnLanding = true;
          }
          // ui;

          monitoring = {
            inherit enable;
            type = "http";
            healthPath = null;
            expectedStatus = 200;
          }
          // monitoring;

          metrics = {
            inherit enable;
            type = "none";
          }
          // metrics;

          ops = {
            priority = "medium";
            ramBudget = "";
            notes = "";
          }
          // ops;

          arr = {
            role = "none";
            category = name;
            apiVersion = "v3";
          }
          // arr;

          sources = {
            upstream = null;
            repo = null;
            nixos = null;
            nixpkgsTest = null;
            api = null;
          }
          // sources;
        };
    in
    {
      inherit
        schemaVersion
        accessGroups
        monitoringTypes
        metricsTypes
        uiGroups
        opsPriorities
        arrRoles
        mkManifestEntry
        ;
    };
in
# `framework` (Rahmen) und `registry` (services/ports) liegen flach auf der
# obersten Ebene — bestehende Aufrufer `(import …).services` und
# `(import …).sharedGid` funktionieren damit ohne Attribut-Aenderung.
framework
// registry
// {
  inherit registry manifest;
  df = framework;
}

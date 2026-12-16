# ---
# id: "architecture-guardrails"
# num: 592
# title: "Globale Architektur-Guardrails: Zero-Container, SQLite-Schutz, Netns-Verbot"
# status: active
# anchors: ["defense-in-depth", "least-privilege"]
# upstream: "intern"
# ---
# 59-guardrails/592-architecture-guardrails.nix — die harten Architektur-Grenzen.
#
# Aus 50-core/500-host-baseline.nix herausgezogen (2026-12-11), weil es keine
# Host-Hygiene ist, sondern eine Aussage ueber das GESAMTE System:
#
#   - Zero-Container: kein Docker-Daemon, keine systemd-nspawn-Container,
#     kein PrivateNetwork/Netns fuer mediNix-Dienste (UID-nftables stattdessen).
#   - SQLite-Schutz: StateDirectory niemals unter storage.mediaRoot und nie
#     auf dem Cold-Tier; downloadDir nie unter mediaRoot.
#   - WireGuard: keine Network-Namespaces (weder global noch pro Interface).
#
# Die Assertions sind unveraendert uebernommen; sie greifen wie zuvor
# unabhaengig von `medinix.hostHygiene.enable`.
{
  config,
  lib,
  ...
}:
let
  # SSoT: UID nicht hartkodieren, sondern aus der Framework-Registry ableiten.
  framework = import ../50-core/500-framework.nix { inherit lib; };

  # Host-Beispiele duerfen keine eigenen Netzwerk-Hacks definieren.
  collectHostFiles =
    dir:
    let
      entries = builtins.readDir dir;
    in
    lib.concatMap (
      name:
      let
        path = dir + "/${name}";
      in
      if entries.${name} == "directory" then
        collectHostFiles path
      else
        lib.optional (lib.hasSuffix ".nix" name || lib.hasSuffix ".example" name) path
    ) (builtins.attrNames entries);
  collectCoreFiles =
    dir:
    let
      entries = builtins.readDir dir;
    in
    lib.concatMap (
      name:
      let
        path = dir + "/${name}";
      in
      if entries.${name} == "directory" then
        collectCoreFiles path
      else
        lib.optional (lib.hasSuffix ".nix" name) path
    ) (builtins.attrNames entries);
  coreFiles = collectCoreFiles ../50-core;
  # Engine-Hygiene: alle .nix-Dateien in den Dekaden 5[0-8]-* (direkte
  # Geschwisterordner von 5-medinix-core). host-examples/ und 59-guardrails/
  # matchen nicht und bleiben ausgenommen.
  engineRootEntries = builtins.readDir (../.);
  engineDirs = lib.concatMap (
    name:
    lib.optional (
      engineRootEntries.${name} == "directory" && builtins.match "^5[0-8]-.*" name != null
    ) (../. + "/${name}")
  ) (builtins.attrNames engineRootEntries);
  hygieneFiles = lib.concatMap collectCoreFiles engineDirs;
  # 1-SSoT-Ratsche: maschinenlesbare Verbotsliste aus 50-core/banned-ratchet.json
  # (identische POSIX-ERE-Muster wie tools/checks/security.py).
  bannedRatchet = builtins.fromJSON (builtins.readFile ../50-core/banned-ratchet.json);
  ratchetPatterns = map (e: e.pattern) bannedRatchet.entries;
  hygieneLineBad =
    line:
    let
      # Kommentare ausblenden, damit Doku-Hinweise (z. B. "no sops-nix") nicht
      # als Verstoss zaehlen; Code und Stringinhalte bleiben sichtbar.
      codeLine =
        if
          builtins.match "[[:space:]]*#.*" line != null
          ||
            builtins.match "[[:space:]]*(message|description|help|warning|example)[[:space:]]*=.*" line != null
        then
          ""
        else
          lib.head (lib.splitString " #" line);
    in
    codeLine != "" && lib.any (pat: builtins.match ".*(${pat}).*" codeLine != null) ratchetPatterns;
  hygieneFileBad =
    file:
    let
      lines = lib.splitString "\n" (builtins.readFile file);
      final =
        builtins.foldl'
          (
            acc: line:
            let
              toggles = builtins.length (lib.splitString "''" line) - 1;
              odd = lib.mod toggles 2 == 1;
              inTextBefore = acc.inText;
              inTextAfter = if odd then !inTextBefore else inTextBefore;
            in
            {
              inText = inTextAfter;
              bad = acc.bad || (!inTextBefore && !odd && hygieneLineBad line);
            }
          )
          {
            inText = false;
            bad = false;
          }
          lines;
    in
    final.bad;
  hygieneOffenders = lib.concatMap (
    file: lib.optional (hygieneFileBad file) (lib.removePrefix (toString (../.) + "/") (toString file))
  ) hygieneFiles;
  coreLineBad =
    line:
    lib.any (pat: builtins.match ".*${pat}.*" line != null) [
      "[0-9a-fA-F]{4}:[0-9a-fA-F]{4}"
      "(idVendor|idProduct)[^\"]*\"[0-9a-fA-F]{4}\""
      "192\\.168\\.[0-9]"
      "(^|[^A-Za-z0-9_])(eno1|eth0|wlan0)([^A-Za-z0-9_]|$)"
      "([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}"
    ];
  coreOffenders = lib.concatMap (
    file:
    lib.optional (lib.any coreLineBad (lib.splitString "\n" (builtins.readFile file))) (
      baseNameOf (toString file)
    )
  ) coreFiles;
  hostFiles = collectHostFiles ../host-examples;
  hasHostHack =
    content:
    lib.any (pat: lib.hasInfix pat content) [
      "systemd.network.networks"
      "networking.wireless.interfaces"
      "wpa_supplicant-"
      "wpa_supplicant@"
    ];
in
{
  config = lib.mkMerge [
    {
      assertions = [
        {
          assertion = !(config.networking.wireguard.useNetworkNamespace or false);
          message = "[mediNix/architecture] WireGuard-Network-Namespaces sind verboten. Ausschließlich UID-nftables-Routing.";
        }
        {
          assertion = lib.all (
            i: (i.interfaceNamespace or null) == null && (i.socketNamespace or null) == null
          ) (lib.attrValues (config.networking.wireguard.interfaces or { }));
          message = "[mediNix/architecture] WireGuard-Netns (interfaceNamespace/socketNamespace) ist verboten.";
        }
        {
          assertion =
            let
              ksInst = config.services.vpnKillSwitch.instances or { };
              active = lib.attrNames (lib.filterAttrs (_: v: v.enable or false) ksInst);
              toWords =
                v:
                if builtins.isList v then
                  v
                else if builtins.isString v then
                  lib.filter (x: x != "") (lib.splitString " " v)
                else
                  [ ];
            in
            lib.all (
              name:
              let
                sc = (config.systemd.services.${name} or { }).serviceConfig or { };
                caps = toWords (sc.CapabilityBoundingSet or [ ]);
                ambient = toWords (sc.AmbientCapabilities or [ ]);
                af = toWords (sc.RestrictAddressFamilies or [ ]);
              in
              !(lib.elem "CAP_NET_RAW" caps)
              && !(lib.elem "CAP_NET_RAW" ambient)
              && af != [ ]
              && !(lib.elem "AF_PACKET" af)
            ) active;
          message = "[mediNix/architecture] L2-Bypass-Gefahr: Confined Units duerfen weder CAP_NET_RAW (CapabilityBoundingSet/AmbientCapabilities) noch AF_PACKET (RestrictAddressFamilies) besitzen.";
        }
        {
          assertion =
            let
              ksCfg = config.services.vpnKillSwitch or { instances = { }; };
              vpnIf = ksCfg.vpnInterface or "";
              ksInst = ksCfg.instances or { };
              active = lib.attrNames (lib.filterAttrs (_: v: v.enable or false) ksInst);
            in
            active == [ ]
            || (
              vpnIf != ""
              && lib.all (
                name:
                let
                  sc = (config.systemd.services.${name} or { }).serviceConfig or { };
                  ifaces = sc.RestrictNetworkInterfaces or [ ];
                  ipAllow = sc.IPAddressAllow or [ ];
                in
                lib.elem "lo" ifaces
                && lib.elem vpnIf ifaces
                && lib.length ifaces == 2
                && !(lib.any (
                  x:
                  lib.elem x [
                    "0.0.0.0/0"
                    "::/0"
                    "any"
                  ]
                ) ipAllow)
              ) active
            );
          message = "[mediNix/architecture] Cgroup-BPF-Invariante verletzt: Jede aktive Killswitch-Unit braucht RestrictNetworkInterfaces = [\"lo\" vpnIf] und kein Wildcard in IPAddressAllow.";
        }
        {
          assertion =
            let
              ksInst = config.services.vpnKillSwitch.instances or { };
              active = lib.attrNames (lib.filterAttrs (_: v: v.enable or false) ksInst);
            in
            lib.all (
              name:
              let
                u = config.systemd.services.${name} or { };
                sc = u.serviceConfig or { };
                uc = u.unitConfig or { };
              in
              !(sc.PrivateNetwork or false)
              && (sc.NetworkNamespacePath or null) == null
              && !(uc ? JoinsNamespaceOf)
            ) active;
          message = "[mediNix/architecture] Aktive VPN-confined Unit nutzt verbotenes Network-Namespace-Isolierungs-Feature (PrivateNetwork/NetworkNamespacePath/JoinsNamespaceOf).";
        }
        {
          assertion =
            let
              managed =
                (config.medinix.enable or false)
                && (config.medinix.vpn.enable or false)
                && !(config.medinix.vpn.useExistingInterface or false);
              ifaceName = config.medinix.vpn.interfaceName or "wg-medinix";
              iface = config.networking.wireguard.interfaces.${ifaceName} or { };
              privOk = lib.hasPrefix "/run/credentials/" (toString (iface.privateKeyFile or ""));
              allowMissingPsk = config.medinix.vpn.peer.allowMissingPresharedKey or false;
              managedPeerPub = config.medinix.vpn.peer.publicKey or "";
              peerOk =
                p:
                let
                  pk = p.presharedKeyFile or null;
                  managedOverride = allowMissingPsk && (p.publicKey or "") == managedPeerPub;
                in
                if pk == null then managedOverride else lib.hasPrefix "/run/credentials/" (toString pk);
              peersOk = lib.all peerOk (iface.peers or [ ]);
            in
            !managed || (privOk && peersOk);
          message = "[mediNix/architecture] WireGuard-Key-Hygiene verletzt: Das mediNix-verwaltete Interface muss privateKeyFile und presharedKeyFile aus /run/credentials/ (systemd-creds) beziehen.";
        }
        {
          assertion =
            let
              ksInst = config.services.vpnKillSwitch.instances or { };
              active = lib.attrNames (lib.filterAttrs (_: v: v.enable or false) ksInst);
            in
            lib.all (
              name:
              let
                inst = ksInst.${name};
                reg = framework.services.${name} or null;
              in
              reg != null && (inst.uid or null) == reg.uid
            ) active;
          message = "[mediNix/architecture] vpnKillSwitch-Instanz ohne passende Framework-Registry-UID (oder unbekannter Dienst).";
        }
        {
          assertion =
            !(config.virtualisation.docker.enable or false) && !(config.virtualisation.podman.enable or false);
          message = "[mediNix/architecture] Docker-Daemon ('virtualisation.docker.enable = true') und Podman sind verboten! mediNix nutzt native systemd-Services und KEINE Container-Engine (ADR-0000).";
        }
        {
          assertion = (config.containers or { }) == { };
          message = "[mediNix/architecture] 'containers.<name>' (systemd-nspawn) ist verboten! Alle mediNix-Dienste laufen nativ unter systemd.";
        }
        {
          assertion = lib.all (
            name:
            let
              svc = config.systemd.services.${name} or { };
            in
            !(svc.serviceConfig.PrivateNetwork or false)
          ) (lib.attrNames (config.medinix.manifest or { }));
          message = "[mediNix/architecture] Zero-Container-Invariante verletzt: Kein mediNix-Dienst darf 'PrivateNetwork = true' (netns) nutzen!";
        }
        {
          assertion = lib.all (
            m: !lib.hasPrefix (toString config.medinix.storage.mediaRoot) (toString m.stateDir)
          ) (lib.attrValues (config.medinix.manifest or { }));
          message = "[mediNix/architecture] SQLite-Schutz-Invariante verletzt: StateDirectory darf niemals unter storage.mediaRoot liegen!";
        }
        # G2 (Nachtrag aus LEGACY-REPO-HARVEST): State nie auf Tier-C.
        # Die mediaRoot-Pruefung oben greift nur, wenn das Archiv AUCH mediaRoot
        # ist. Im Tiered-Modus (570) kann `backends.cold` ein eigener Mount sein
        # (/mnt/archive) — dort eine SQLite-DB abzulegen heisst: WAL-Commit und
        # jeder Read gehen ueber eine rotierende Platte, die im Spindown haengt.
        # Bewusst KEINE Namensliste erlaubter Dienste (das waere A-74: ein Gate,
        # das sich nicht selbst pflegt); die Invariante gilt fuer alle.
        {
          assertion =
            let
              cold = (config.medinix.storage.backends or { }).cold or null;
            in
            cold == null
            || lib.all (m: !lib.hasPrefix (toString cold) (toString m.stateDir)) (
              lib.attrValues (config.medinix.manifest or { })
            );
          message = "[mediNix/storage] StateDirectory darf niemals auf dem Cold-Backend (Tier C, storage.backends.cold) liegen — Datenbanken und WAL gehoeren auf den Hot-Tier.";
        }
        {
          assertion =
            !lib.hasPrefix (toString config.medinix.storage.mediaRoot) (
              toString config.medinix.storage.downloadDir
            );
          message = "[mediNix/storage] Das Download-Verzeichnis darf kein Teil des HDD-Archivs (mediaRoot) sein.";
        }
        {
          assertion = !(config.systemd.network.wait-online.enable or false);
          message = "[mediNix/architecture] systemd-networkd-wait-online darf den Boot nicht blockieren (systemd.network.wait-online.enable muss false sein).";
        }
        {
          assertion = lib.all (n: builtins.match ".*u[0-9]+.*" n == null) (
            config.networking.wireless.interfaces or [ ]
          );
          message = "[mediNix/architecture] USB-portabhaengiger Interface-Name (z. B. wlp...u...) ist in networking.wireless.interfaces verboten: MAC-Link auf wlan0 nutzen.";
        }
        {
          assertion = lib.all (
            net: builtins.match ".*u[0-9]+.*" (toString (net.matchConfig.Name or "")) == null
          ) (lib.attrValues (config.systemd.network.networks or { }));
          message = "[mediNix/architecture] USB-portabhaengiger Interface-Name in systemd.network.networks ist verboten: Wildcards en*/wl* nutzen.";
        }
        {
          assertion = lib.all (file: !(hasHostHack (builtins.readFile file))) hostFiles;
          message = "[mediNix/architecture] host-examples duerfen keine eigenen systemd.network.networks-, networking.wireless.interfaces- oder wpa_supplicant-Dienste definieren; Baseline-Optionen nutzen.";
        }
        {
          assertion = coreOffenders == [ ];
          message = "[mediNix/architecture] 50-core muss hardware- und netzwerkagnostisch sein (keine USB-/MAC-IDs, privaten IP-Adressen oder festen Interface-Namen). Gefunden in: ${lib.concatStringsSep ", " coreOffenders}";
        }
        {
          assertion = hygieneOffenders == [ ];
          message = "[mediNix/engine-hygiene] Engine-Dekaden 50..58 duerfen keine konkreten Hostnamen, Home-Pfade oder Host-Hardware-Tokens enthalten (m7c5.de, /home/moritz, s740/q958, r8188eu/8188eu/rtl8xxxu/snd_hda_intel). Gefunden in: ${lib.concatStringsSep ", " hygieneOffenders}";
        }
        {
          assertion =
            let
              activeDaemons = lib.filterAttrs (_name: m: (m.enable or false) && (m.hasDaemon or true)) (
                config.medinix.manifest or { }
              );
            in
            lib.all (
              name:
              let
                svc = config.systemd.services.${name} or null;
                sc = if svc == null then { } else svc.serviceConfig or { };
              in
              svc != null
              && (sc.NoNewPrivileges or false) == true
              && (sc.ProtectSystem or null) == "strict"
              && (sc.ProtectHome or null) == true
            ) (lib.attrNames activeDaemons);
          message = "[mediNix/architecture] Jede aktive Manifest-Unit braucht NoNewPrivileges = true, ProtectSystem = \"strict\" und ProtectHome = true (service-factory/503-Profil).";
        }
        {
          assertion = lib.all (
            name:
            let
              m = config.medinix.manifest.${name};
            in
            m.port == m.num * 10 && m.uid == m.num * 10 && m.ip == (framework.derive name m.num).ip
          ) (lib.attrNames (config.medinix.manifest or { }));
          message = "[mediNix/architecture] Manifest-Invariante verletzt: port/uid muessen num * 10 und ip muss 127.0.(P·10+D).B entsprechen (UPG, Art. 2).";
        }
      ];
    }
    (lib.mkIf (config.medinix.role != "none") {
      assertions = [
        {
          assertion = !(config.services.timesyncd.enable or false);
          message = "[mediNix/nts] services.timesyncd ist veraltet & unsicher — nur NTS (RFC 8915) erlaubt.";
        }
        {
          assertion = !(config.services.ntp.enable or false);
          message = "[mediNix/nts] services.ntp ist veraltet & unsicher — nur NTS (RFC 8915) erlaubt.";
        }
        {
          assertion = !(config.services.openntpd.enable or false);
          message = "[mediNix/nts] services.openntpd ist veraltet & unsicher — nur NTS (RFC 8915) erlaubt.";
        }
        {
          assertion =
            (
              (config.services.chrony.enable or false)
              && (config.services.chrony.enableNTS or false)
              && lib.hasInfix "authselectmode require" (config.services.chrony.extraConfig or "")
              && lib.all (s: !(lib.hasInfix "pool.ntp.org" s) && builtins.match ".*192\\.168\\..*" s == null) (
                config.services.chrony.servers or [ ]
              )
            )
            || (config.services.ntpd-rs.enable or false);
          message = "[mediNix/nts] Unauthentifiziertes NTP ist veraltet & unsicher — nur NTS (chrony mit enableNTS + authselectmode require ohne pool.ntp.org/192.168.* oder ntpd-rs) erlaubt.";
        }
        {
          assertion = !(config.services.cron.enable or false);
          message = "[mediNix/architecture] services.cron ist veraltet & unsicher — nur systemd.timers erlaubt.";
        }
        {
          assertion = config.networking.nftables.enable or false;
          message = "[mediNix/architecture] Legacy iptables ist veraltet & unsicher — networking.nftables.enable = true ist Pflicht.";
        }
      ];
    })
  ];
}

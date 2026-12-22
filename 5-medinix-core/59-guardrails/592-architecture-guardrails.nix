# ---
# id: "architecture-guardrails"
# kind: module
# num: 592
# title: "Globale Architektur-Guardrails: Zero-Container, SQLite-Schutz, Netns-Verbot"
# status: active
# anchors: ["defense-in-depth", "least-privilege"]
# upstream: "intern"
# ---
# 59-guardrails/592-architecture-guardrails.nix — die harten Architektur-Grenzen.
#
# Aus 50-foundation/500-host-baseline.nix herausgezogen (2026-12-11), weil es keine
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
  # Engine-Hygiene: alle .nix-Dateien in den Dekaden 5[0-8]-* (direkte
  # Geschwisterordner von 5-medinix-core). host-examples/ und 59-guardrails/
  # matchen nicht und bleiben ausgenommen.
  engineRootEntries = builtins.readDir ../.;
  engineDirs = lib.concatMap (
    name:
    lib.optional (
      engineRootEntries.${name} == "directory" && builtins.match "^5[0-8]-.*" name != null
    ) (../. + "/${name}")
  ) (builtins.attrNames engineRootEntries);
  hygieneFiles =
    lib.concatMap collectCoreFiles engineDirs ++ collectCoreFiles ../lib ++ collectCoreFiles ../tools;
  # 1-SSoT-Ratsche: maschinenlesbare Verbotsliste aus 50-foundation/banned-ratchet.json.
  # Dieselbe Wrapper-Semantik (Scope, rawString, Kommentar-/String-Blinding) wie
  # tools/checks/banned_ratchet.py; Muster werden nicht in 592 dupliziert.
  bannedEval = import ../../tools/checks/banned-ratchet-eval.nix;
  hostHygieneEval = import ../../tools/checks/host-hygiene-eval.nix;
  hygieneFileBad =
    file:
    let
      rel = lib.removePrefix (toString ../. + "/") (toString file);
    in
    bannedEval.evaluateText ("5-medinix-core/" + rel) (builtins.readFile file) != [ ];
  hygieneOffenders = lib.concatMap (
    file: lib.optional (hygieneFileBad file) (lib.removePrefix (toString ../. + "/") (toString file))
  ) hygieneFiles;
  hostHygieneHits = lib.concatMap (
    file:
    let
      rel = lib.removePrefix (toString ../. + "/") (toString file);
      hits = hostHygieneEval.evaluateText ("5-medinix-core/" + rel) (builtins.readFile file);
    in
    map (hit: "${rel}:${toString hit.line}:${hit.id}") hits
  ) (hygieneFiles ++ [ ../default.nix ]);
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
          assertion =
            !(config.boot ? lanzaboote)
            && !(lib.any (p: lib.hasInfix "lanzaboote" (toString p)) (
              config.environment.systemPackages or [ ]
            ));
          message = "[mediNix/architecture] Lanzaboote/Secure-Boot-Erweiterung ist per Architektur-Ratsche strikt verboten; systemd-boot bleibt ohne Lanzaboote. Fix: Input/Modul/Paket restlos entfernen.";
        }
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
              lanMesh =
                (config.medinix.network.lanMesh.enable or false)
                && ((config.medinix.enable or false) || (config.medinix.baseline.enable or false));
              lanMeshIface =
                config.networking.wireguard.interfaces.${config.medinix.network.lanMesh.interface or "wg-lan"}
                  or { };
              lanMeshOk =
                !lanMesh
                || (
                  lib.hasPrefix "/run/credentials/" (toString (lanMeshIface.privateKeyFile or ""))
                  && lib.all (
                    p:
                    let
                      pk = p.presharedKeyFile or null;
                    in
                    pk != null && lib.hasPrefix "/run/credentials/" (toString pk)
                  ) (lanMeshIface.peers or [ ])
                );
            in
            (!managed || (privOk && peersOk)) && lanMeshOk;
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
                meta = config.medinix.manifest.${name} or null;
              in
              meta != null && (inst.uid or null) == meta.uid
            ) active;
          message = "[mediNix/architecture] vpnKillSwitch-Instanz ohne passende Manifest-UID (oder unbekannter Dienst).";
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
          assertion = (config.networking.wireless.interfaces or [ ]) == [ ];
          message = "[mediNix/architecture] networking.wireless.interfaces muss leer bleiben: WLAN wird generisch per DEVTYPE=wlan/autoDetectInterfaces erkannt (kein Interface- oder MAC-Pin); Host-Werte wie wlan0 oder wlp...u... sind verboten.";
        }
        {
          assertion = lib.all (
            net: builtins.match ".*u[0-9]+.*" (toString (net.matchConfig.Name or "")) == null
          ) (lib.attrValues (config.systemd.network.networks or { }));
          message = "[mediNix/architecture] USB-portabhaengiger Interface-Name in systemd.network.networks ist verboten: Wildcards en*/wl* nutzen.";
        }
        {
          assertion =
            let
              isIpLiteral = s: builtins.match "([0-9]{1,3}\\.){3}[0-9]{1,3}|.*:.*" s != null;
              p = toString (config.medinix.cluster.playerHost or "");
              s = toString (config.medinix.cluster.serverHost or "");
            in
            !(isIpLiteral p) && !(isIpLiteral s);
          message = "[mediNix/cluster] playerHost/serverHost muessen host-agnostische DNS-/mDNS-Namen sein, keine IPv4/IPv6-Literale (kein statisches IP-Pinning).";
        }
        {
          assertion = lib.all (
            net:
            let
              mc = net.matchConfig or { };
              name = toString (mc.Name or "");
              mac = toString (mc.MACAddress or "");
            in
            mac == "" && builtins.match "(wl|wlan).*" name == null
          ) (lib.attrValues (config.systemd.network.networks or { }));
          message = "[mediNix/architecture] WLAN darf nicht per Interface-Name/MAC in systemd.network gepinnt werden; nur generisch Type=wlan (jeder Stick in jedem Port).";
        }
        {
          assertion =
            let
              lines = lib.splitString "\n" (toString (config.services.udev.extraRules or ""));
              portPin =
                line: lib.hasInfix "DEVPATH" line || builtins.match ".*KERNEL==\"usb[0-9]+\".*" line != null;
            in
            !(lib.any portPin lines);
          message = "[mediNix/architecture] udev-Regeln duerfen keine USB-Portpfade (DEVPATH/KERNEL==\"usbN\") pinnen; Geraete generisch nach Typ/Kennung behandeln.";
        }
        {
          assertion = lib.all (file: !(hasHostHack (builtins.readFile file))) hostFiles;
          message = "[mediNix/architecture] host-examples duerfen keine eigenen systemd.network.networks-, networking.wireless.interfaces- oder wpa_supplicant-Dienste definieren; Baseline-Optionen nutzen.";
        }
        {
          assertion = hostHygieneHits == [ ];
          message = "[mediNix/architecture] Host-Hygiene-SSoT verletzt (50-foundation/host-hygiene-rules.json): ${lib.concatStringsSep ", " hostHygieneHits}";
        }
        {
          assertion = hygieneOffenders == [ ];
          message = "[mediNix/engine-hygiene] Engine-Dekaden 50..58 duerfen keine konkreten Hostnamen, Home-Pfade oder Host-Hardware-Tokens enthalten (m7c5.de, /home/moritz, s740/q958, r8188eu/8188eu/rtl8xxxu/snd_hda_intel). Gefunden in: ${lib.concatStringsSep ", " hygieneOffenders}";
        }
        {
          assertion =
            let
              manifest = config.medinix.manifest or { };
              activeDaemons = lib.filterAttrs (_name: m: (m.enable or false) && (m.hasDaemon or true)) manifest;
            in
            lib.all (
              name:
              let
                unit = manifest.${name}.unitName or name;
                svc = config.systemd.services.${unit} or null;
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
          assertion =
            let
              names = lib.attrNames (config.medinix.manifest or { });
              ids = lib.map (n: config.medinix.manifest.${n}.uid) names;
              ports = lib.filter (p: p != null) (lib.map (n: config.medinix.manifest.${n}.port) names);
              ips = lib.map (n: config.medinix.manifest.${n}.ip) names;
            in
            lib.length ids == lib.length (lib.unique ids)
            && lib.length ports == lib.length (lib.unique ports)
            && lib.length ips == lib.length (lib.unique ips)
            && lib.all (
              n:
              let
                m = config.medinix.manifest.${n};
              in
              m.port == null || m.port == m.uid
            ) names;
          message = "[mediNix/architecture] Manifest-Invariante verletzt: UID/Port/IP muessen eindeutig sein; TCP-Port == UID (UPG, Art. 2).";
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

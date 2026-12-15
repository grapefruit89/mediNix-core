# ---
# id: "592-architecture-guardrails"
# title: "Globale Architektur-Guardrails: Zero-Container, SQLite-Schutz, Netns-Verbot"
# domain: 59
# folder: "59-guardrails"
# status: active
# complexity: 2
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-0000, ADR-0003
# anchors: ["fail-closed", "defense-in-depth", "least-privilege"]
# provides: []
# requires: ["50-core/500-framework"]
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
  sab = (import ../50-core/500-framework.nix { inherit lib; }).services.sabnzbd;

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
  hygieneLineBad =
    line:
    let
      # Kommentare ausblenden, damit Doku-Hinweise (z. B. "no sops-nix") nicht
      # als Verstoss zaehlen; Code und Stringinhalte bleiben sichtbar.
      codeLine =
        if builtins.match "[[:space:]]*#.*" line != null then "" else lib.head (lib.splitString " #" line);
    in
    lib.any (pat: builtins.match ".*${pat}.*" codeLine != null) [
      "m7c5\\.de"
      "/home/moritz"
      "([^A-Za-z0-9_]|^)([sS]740|[qQ]958)([^A-Za-z0-9_]|$)"
      "FallbackNTP"
      "pool\\.ntp\\.org"
      "services\\.timesyncd\\.enable[[:space:]]*=[[:space:]]*true"
      "services\\.ntp\\.enable[[:space:]]*=[[:space:]]*true"
      "services\\.openntpd\\.enable[[:space:]]*=[[:space:]]*true"
      "UseNTP[[:space:]]*=[[:space:]]*true"
      "UseDNS[[:space:]]*=[[:space:]]*true"
      "DNSOverTLS[[:space:]]*=[[:space:]]*\"opportunistic\""
      "dnsovertls[[:space:]]*=[[:space:]]*\"opportunistic\""
      "FallbackDNS.*[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+"
      "(udp|tcp):[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+:53"
      "agenix"
      "sops-nix"
      "anacron"
      "fcron"
      "authelia"
      "maroka-chan"
      "ip[[:space:]]+netns"
      "virtualisation\\.docker\\.enable[[:space:]]*=[[:space:]]*true"
      "virtualisation\\.podman\\.enable[[:space:]]*=[[:space:]]*true"
      "oci-containers\\.containers[[:space:]]*=[[:space:]]*\\{[[:space:]]*[^}]"
      "services\\.tailscale\\.enable[[:space:]]*=[[:space:]]*true"
      "services\\.hd-idle\\.enable[[:space:]]*=[[:space:]]*true"
      "services\\.cron\\.enable[[:space:]]*=[[:space:]]*true"
      "services\\.nginx\\.enable[[:space:]]*=[[:space:]]*true"
      "services\\.traefik\\.enable[[:space:]]*=[[:space:]]*true"
      "PermitRootLogin[[:space:]]*=[[:space:]]*\"(yes|prohibit-password)\""
      "PasswordAuthentication[[:space:]]*=[[:space:]]*true"
    ]
    ||
      builtins.match "(.*[^A-Za-z0-9_]|^)(r8188eu|8188eu|rtl8xxxu|snd_hda_intel)([^A-Za-z0-9_].*|$)" codeLine
      != null;
  hygieneBannedLineBad =
    line:
    lib.any (pat: builtins.match ".*${pat}.*" line != null) [
      "agenix"
      "sops-nix"
      "virtualisation\\.docker"
      "virtualisation\\.podman"
      "oci-containers"
      "services\\.tailscale"
      "services\\.hd-idle"
      "services\\.cron\\.enable[[:space:]]*=[[:space:]]*true"
      "anacron"
      "fcron"
      "services\\.nginx\\.enable[[:space:]]*=[[:space:]]*true"
      "services\\.traefik"
      "authelia"
      "maroka-chan"
      "ip[[:space:]]+netns"
      "PermitRootLogin[[:space:]]*=[[:space:]]*\"(yes|prohibit-password)\""
      "PasswordAuthentication[[:space:]]*=[[:space:]]*true"
    ];
  hygieneSelfAssertion =
    file:
    let
      rel = lib.removePrefix (toString (../.) + "/") (toString file);
    in
    rel == "50-core/500-host-baseline.nix" || rel == "52-security/520-core-security.nix";
  hygieneFileOffenders =
    file:
    let
      excluded = hygieneSelfAssertion file;
    in
    builtins.filter (
      line:
      builtins.match "^[[:space:]]*#.*" line == null
      && hygieneLineBad line
      && !(excluded && hygieneBannedLineBad line)
    ) (lib.splitString "\n" (builtins.readFile file));
  hygieneOffenders = lib.concatMap (
    file:
    lib.optional (hygieneFileOffenders file != [ ]) (
      lib.removePrefix (toString (../.) + "/") (toString file)
    )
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
            !(config.systemd.services ? sabnzbd)
            || (
              !(config.systemd.services.sabnzbd.serviceConfig.PrivateNetwork or false)
              && ((config.systemd.services.sabnzbd.serviceConfig.NetworkNamespacePath or null) == null)
              && !((config.systemd.services.sabnzbd.unitConfig or { }) ? JoinsNamespaceOf)
            );
          message = "[mediNix/architecture] VPN-confined Unit (sabnzbd) nutzt verbotenes Network-Namespace-Isolierungs-Feature.";
        }
        {
          assertion =
            config.services.vpnKillSwitch.instances == { }
            || (
              (config.services.vpnKillSwitch.instances ? sabnzbd)
              && (config.services.vpnKillSwitch.instances.sabnzbd.uid == sab.uid)
              && (lib.attrNames config.services.vpnKillSwitch.instances == [ "sabnzbd" ])
            );
          message = "[mediNix/security] Killswitch-Verletzung: Ausschließlich SABnzbd mit UID ${toString sab.uid} darf registriert sein.";
        }
        {
          assertion = !(config.virtualisation.docker.enable or false);
          message = "[mediNix/architecture] Docker-Daemon ('virtualisation.docker.enable = true') ist verboten! mediNix nutzt native systemd-Services und KEINE Container-Engine (ADR-0000).";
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
          assertion = (config.networking.nftables.enable or false);
          message = "[mediNix/architecture] Legacy iptables ist veraltet & unsicher — networking.nftables.enable = true ist Pflicht.";
        }
      ];
    })
  ];
}

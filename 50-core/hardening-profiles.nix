# ---
# id: "hardening-profiles"
# title: "Systemd hardening profiles"
# domain: 50
# folder: 50-core
# status: active
# kind: library
# complexity: 2
# last_reviewed: 2026-09-02
# anchors: ["single-source-of-truth", "dry", "least-privilege", "defense-in-depth"]
# links:
#   adr: ADR-5050
# ---
# Bind policy (SocketBind*) is independent from egress policy (IPAddress*).
# 526 marks packets by UID and drops anything not leaving via the VPN iface.
# IPAddressDeny=any with only loopback allow runs in cgroup eBPF *before*
# routing — that vetoes NNTP even when the killswitch is perfect.
# RestrictAddressFamilies lives on `base`. Do not drop AF_NETLINK on network
# units (resolve, wg, nft helpers). Scripts get AF_UNIX only.
{ lib }:

rec {
  # Bewusst KEIN Log-Shipper (Abarbeitungsstand G5 in docs/meta/LEGACY-REPO-HARVEST.md).
  # Alle Units schreiben per Fabrik nach `journald` (SyslogIdentifier = Unit-Name,
  # StandardOutput/Error = "journal"). Ein zweiter Weg — Vector, Loki, Promtail —
  # waere genau die Technologie, die BANNED §1 ausschliesst ("Third-Party Loggers
  # -> journald"), und wuerde eine zweite Wahrheit ueber denselben Vorfall erzeugen.
  # Die Aufbewahrung regelt `50-core/500-host-baseline.nix` (SystemMaxUse,
  # SystemKeepFree, MaxRetentionSec, RateLimitBurst) — messbar, nicht behauptet.
  # Folge fuer Redaktion: es gibt keinen Versandweg, also auch keine Stelle, an
  # der ein Secret aus einem Log entfernt werden muesste. Kommt je ein Export
  # dazu, ist die Redaktion Pflicht (Regelsammlung in LEGACY-REPO-HARVEST G5).
  networkPolicy.loopback = {
    IPAddressDeny = [ "any" ];
    IPAddressAllow = [
      "127.0.0.1"
      "::1"
    ];
    SocketBindDeny = [ "any" ];
  };
  # Connect anywhere; still bind only localhost. 526 is the WAN choke.
  networkPolicy.internet = {
    IPAddressDeny = [ "any" ];
    IPAddressAllow = [
      "127.0.0.1"
      "::1"
      "0.0.0.0/0"
      "::/0"
    ];
    SocketBindDeny = [ "any" ];
  };
  networkPolicy.proxy = {
    SocketBindAllow = [ "any" ];
  };

  # Netzwerk-Achse OHNE IPAddress*-Filter. Die Grenze zieht der cgroup-BPF-
  # Socketfilter via RestrictNetworkInterfaces (541 unter usenet-confinement,
  # ADR-526). Ein leeres IPAddressDeny laesst sich wegen der Listen-Konkatena-
  # tion im serviceConfig-Merge sonst nur per lib.mkForce durchsetzen - und
  # mkForce ist laut BANNED §2 verboten.
  networkPolicy.confined = {
    SocketBindDeny = [ "any" ];
  };

  base = {
    NoNewPrivileges = true;
    ProtectSystem = "strict";
    ProtectHome = true;
    PrivateTmp = true;
    UMask = lib.mkDefault "0002";
    ProtectKernelTunables = true;
    ProtectKernelModules = true;
    ProtectKernelLogs = true;
    ProtectControlGroups = true;
    ProtectProc = "invisible";
    ProcSubset = "pid";
    RestrictNamespaces = true;
    RestrictRealtime = true;
    RestrictSUIDSGID = true;
    LockPersonality = true;
    SystemCallFilter = [ "@system-service" ];
    SystemCallErrorNumber = "EPERM";
    SystemCallArchitectures = "native";
    ProtectClock = true;
    ProtectHostname = true;
    RemoveIPC = true;
    # mkDefault: 50-core/memory-policy.nix is the SSoT for OOMScoreAdjust.
    OOMScoreAdjust = lib.mkDefault 500;
    RestrictAddressFamilies = [
      "AF_UNIX"
      "AF_INET"
      "AF_INET6"
      "AF_NETLINK"
    ];
    # mkDefault: spezifische Einheiten (z. B. 538-provisioning) duerfen fuer
    # Journal-Stream-Leserechte PrivateUsers = false setzen, ohne Kollision.
    PrivateUsers = lib.mkDefault true;
    CapabilityBoundingSet = [ "" ];
    AmbientCapabilities = [ "" ];
    # mkDefault (wie RestartSec unten): spezifische Module/Upstream-Module duerfen
    # abweichen (pocket-id: Restart = "always"), ohne dass zwei plain
    # Definitionen kollidieren.
    Restart = lib.mkDefault "on-failure";
    # mkDefault: spezifische Module duerfen abweichen (z. B. 585-exporters: 10s),
    # ohne dass zwei plain Definitionen kollidieren.
    RestartSec = lib.mkDefault "5s";
    StartLimitBurst = 5;
    StartLimitIntervalSec = 60;
    SuccessExitStatus = [
      0
      143
    ];
    # "-" prefix (systemd.exec): ignore the entry when the path does not exist.
    # Without it a missing path (e.g. /run/secrets, legacy) aborts the unit with
    # 226/NAMESPACE at namespace setup. All entries are "deny if present".
    InaccessiblePaths = [
      "-/root"
      "-/home"
      "-/boot"
      "-/etc/shadow"
      "-/etc/ssh"
      "-/run/secrets"
    ];
  };

  dotnet =
    base
    // {
      MemoryDenyWriteExecute = false;
      PrivateDevices = true;
      UMask = lib.mkDefault "0002";
      SystemCallErrorNumber = "EPERM";
    }
    // networkPolicy.internet;

  # VA-API /dev/dri lives in the host user namespace. PrivateUsers would
  # hide the render node from the jellyfin uid even with DeviceAllow.
  dotnet-gpu =
    dotnet
    // {
      PrivateDevices = false;
      PrivateUsers = false;
      SystemCallErrorNumber = "EPERM";
    }
    // networkPolicy.internet;

  # SABnzbd: bind 127.0.0.1, talk to NNTP anywhere. Path is 526, not eBPF deny.
  python =
    base
    // {
      MemoryDenyWriteExecute = true;
      PrivateDevices = true;
      SystemCallErrorNumber = "EPERM";
    }
    // networkPolicy.internet;

  # SABnzbd unter Usenet-Confinement (ADR-526): wie `python`, aber ohne
  # IPAddress*-Filter - die Netzwerkgrenze zieht RestrictNetworkInterfaces.
  # Siehe networkPolicy.confined.
  python-confined =
    base
    // {
      MemoryDenyWriteExecute = true;
      PrivateDevices = true;
      SystemCallErrorNumber = "EPERM";
    }
    // networkPolicy.confined;

  nodejs =
    base
    // {
      MemoryDenyWriteExecute = false;
      PrivateDevices = true;
      SystemCallErrorNumber = "EPERM";
    }
    // networkPolicy.internet;

  node = nodejs;

  network =
    base
    // {
      MemoryDenyWriteExecute = true;
      PrivateDevices = true;
      # mkDefault: der Basisfall sind Dienste, die einen privilegierten Port
      # (<1024) binden - die brauchen den Host-User-Namespace. Ein Modul oder
      # Upstream-Modul, das eine STAERKERE Isolation will (pocket-id bindet 5120
      # und setzt PrivateUsers = true), gewinnt bewusst.
      PrivateUsers = lib.mkDefault false;
      AmbientCapabilities = [ "CAP_NET_BIND_SERVICE" ];
      CapabilityBoundingSet = [ "CAP_NET_BIND_SERVICE" ];
      # mkDefault: 50-core/memory-policy.nix is the SSoT for OOMScoreAdjust.
      OOMScoreAdjust = lib.mkDefault (-500);
      # S-03: Dateisystem-Sandboxing für Ingress & Security (kein FUSE/MergerFS)
      RestrictFileSystems = [
        "@basic-api"
        "@common-block"
        "@temporary"
        "@anonymous"
      ];
    }
    // networkPolicy.confined;

  client = base // {
    MemoryDenyWriteExecute = true;
    PrivateDevices = true;
    PrivateNetwork = false;
  };

  script =
    base
    // {
      MemoryDenyWriteExecute = true;
      PrivateDevices = true;
      PrivateNetwork = true;
      RestrictAddressFamilies = [ "AF_UNIX" ];
    }
    // networkPolicy.loopback;
}

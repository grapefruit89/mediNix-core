# ---
# id: "service-factory"
# kind: library
# title: "Systemd-native Service Factory (mkService, isolation=systemd-only)"
# status: active
# anchors: ["gof-factory-method-pattern", "dry", "least-privilege"]
# upstream: "intern"
# provides: ["mkService"]
# requires: []
# ---
#
# lib/service-factory.nix — Systemd-native Service Factory
# Generates a systemd service from a descriptor attrset. No docker, no netns.
# Hardening comes from 50-foundation/503-policies.nix. The profile defaults to
# `registry.services.<name>.hardeningProfile` (SSoT); the caller may override it
# with an explicit `profile =` argument when a deployment mode requires a
# different hardening profile (e.g. python vs. python-confined).
{ lib, config, ... }:

let
  policies = import ../50-foundation/503-policies.nix { inherit lib; };
  profiles = policies;
  memoryPolicy = policies;
  df = import ./framework.nix { inherit lib; };
  manifest = config.medinix.manifest or { };
  services = df.deriveServicesWithRoot (config.medinix.host.stateRoot or "/var/lib") manifest;
  profileOf = n: (services.${n} or { }).hardeningProfile or "base";

  # L1c: Profil-Attribute als Default ausliefern, damit eine Modul-Definition
  # ohne lib.mkForce gewinnt (BANNED §2, additive Config). Bereits gewrappte
  # Werte bleiben unangetastet: ein zweites mkDefault um einen Override-Attrset
  # wuerde den Inhalt (den eigentlichen Wert) zerstoeren.
  # Grenze: fuer Listen aendert mkDefault nichts - sie werden weiterhin
  # konkateniert. Wer eine Liste ersetzen will, braucht ein eigenes Profil
  # (Vorbild: python-confined in 541).
  asDefault = v: if lib.isAttrs v && (v._type or "") == "override" then v else lib.mkDefault v;

  # Generiere InaccessiblePaths für fremde State-Dirs (außer allowedPeers).
  # Jeder Dienst sieht nur seine eigenen + erlaubte Peer-State-Dirs.
  mkPeerIsolation =
    _selfName: selfStateDir: allowedPeers:
    let
      foreign = lib.filter (
        svc:
        (svc.stateDir or null) != null
        && svc.stateDir != selfStateDir
        # The unit name can differ from the registry key (unit "caddy-media"
        # vs registry "caddy"). Exclude by the actual own stateDir too, so a
        # unit never makes its OWN StateDirectory inaccessible (H29).
        && !(lib.elem svc.id allowedPeers)
      ) (lib.attrValues services);
      allStateDirs = lib.unique (map (svc: svc.stateDir) foreign);
    in
    # "-" prefix (systemd.exec): ignore the entry when the path does not exist.
    # A foreign state dir is absent until that service has run at least once;
    # without the prefix systemd aborts the unit with 226/NAMESPACE.
    map (p: "-${p}") allStateDirs;
in
{
  name, # service name (kebab-case)
  uid ? null, # UID from registry
  port ? null, # Port from registry or manifest
  execStart ? null, # the start command as string
  stateDir ? null, # z. B. "/var/lib/jellyfin" (ADR-0000 §4: ohne Port-Suffix)
  profile ? (profileOf name), # SSoT: Manifest; override nur wo bedingt (541)
  allowedPeers ? [ ], # service names whose stateDir is reachable (e.g. ["sabnzbd" "prowlarr"])
  extraConfig ? { }, # additional serviceConfig fields (service-specific deviations)
  hardeningOnly ? false, # return only serviceConfig for NixOS upstream modules
  ownsAccount ? true, # false = engine owns users.users.<name> (manifest service)
  mediaGroup ? false, # true = supplementary extraGroups = [ "media" ] (shared media storage)
  offloadMediaCover ? false, # offload MediaCover to metadataDir via systemd BindPaths
  sectioned ? false, # true = return { carrier, security, maintenance, guardrails } for §8/A9 (#237)
  ...
}:
let
  metadataDir = toString (config.medinix.storage.metadataDir or "/var/lib/media-metadata");
  useMediaCover =
    offloadMediaCover && (config.medinix.storage.offloadMediaCover or true) && (stateDir != null);
  mediaCoverSource = "${metadataDir}/${name}-MediaCover";
  # Gruppe des privaten State-Verzeichnisses: bei Fabrik-eigenem Account die UPG
  # (Unit-Name). Vorher stand hier fest "media" (ADR-0000 §4: kein Peer darf ein
  # fremdes /var/lib/<name> lesen).
  stateDirGroup = name; # UPG: dienstspezifische Gruppe (Engine oder Factory), nie media

  # S-07: Präzises SocketBindAllow & UDS-Ratsche
  svc = services.${name} or { };
  reg = services.${name} or null;
  alertUnit = config.medinix.observability.alertUnit or "alert-ntfy@%p.service";
  # #308: Unbekanntes Profil ist ein Eval-Fehler, kein stiller base-Fallback.
  # Sonst sieht eine falsch geschriebene Policy wie gehaertet aus.
  selectedProfile =
    profiles.${profile}
      or (throw "service-factory [${name}]: unknown hardening profile '${profile}' (fail-closed, #308)");
  isUds = svc.uds_socket or false;
  targetPort = if port != null then port else (svc.port or null);
  # D6 (Issue #11/#40): Capabilities kommen ausschliesslich aus dem Manifest
  # (SSoT) und werden hier injiziert. Ambient + Bounding identisch, damit der
  # Dienst genau die deklarierten Caps hat und keine weiteren erben kann.
  # Grenze (bewusst, #40): D6 gilt nur fuer Manifest-Dienste, die diese
  # Factory durchlaufen. Nicht-Manifest-Root-Units (systemd-/NixOS-eigene
  # Units, Host-Units aus mediNix-hosts) werden hier nicht erfasst und
  # koennen rohe Capabilities tragen; sie sind Host-/Upstream-Verantwortung
  # und werden ueber systemd_security-Baseline und Host-Audit beobachtet,
  # nicht per Assertion in der Factory. Eine Erweiterung auf alle Root-Units
  # waere ein eigener Guardrail (59) mit eigener Baseline, kein D6-Nachtrag.
  manifestCaps = (manifest.${name} or { }).capabilities or [ ];
  capsConfig = lib.optionalAttrs (manifestCaps != [ ]) {
    AmbientCapabilities = lib.mkForce manifestCaps;
    CapabilityBoundingSet = lib.mkForce manifestCaps;
  };
  socketBindConfig =
    if isUds then
      {
        SocketBindDeny = [ "any" ];
      }
    else if name == "caddy" || name == "caddy-media" || profile == "proxy" then
      {
        SocketBindAllow = [ "any" ];
      }
    else if targetPort != null then
      {
        SocketBindDeny = [ "any" ];
        # IP+Port: Der Dienst darf ausschliesslich auf seiner abgeleiteten
        # Loopback-Adresse binden (auch mit allowConfigWrite = true).
        SocketBindAllow = [
          "ipv4:tcp:${toString targetPort}"
        ];
      }
    else
      { };
  # §8 / A9 field classification (matches docs/gesetz/05-profil.md §8 and tools/gesetz/pruefer.py).
  unitSecurityKeys = [
    "User"
    "Group"
    "DynamicUser"
    "SupplementaryGroups"
    "LoadCredential"
    "LoadCredentialEncrypted"
    "SetCredential"
    "SetCredentialEncrypted"
    "UMask"
    "ProtectSystem"
    "ProtectHome"
    "ProtectClock"
    "ProtectControlGroups"
    "ProtectHostname"
    "ProtectKernelLogs"
    "ProtectKernelModules"
    "ProtectKernelTunables"
    "ProtectProc"
    "ProcSubset"
    "PrivateTmp"
    "PrivateDevices"
    "PrivateNetwork"
    "PrivateUsers"
    "PrivateMounts"
    "NoNewPrivileges"
    "CapabilityBoundingSet"
    "AmbientCapabilities"
    "SocketBindDeny"
    "SocketBindAllow"
    "RestrictFileSystems"
    "RestrictAddressFamilies"
    "RestrictNetworkInterfaces"
    "RestrictNamespaces"
    "RestrictRealtime"
    "RestrictSUIDSGID"
    "MemoryDenyWriteExecute"
    "LockPersonality"
    "RemoveIPC"
    "SystemCallFilter"
    "SystemCallArchitectures"
    "SystemCallErrorNumber"
    "InaccessiblePaths"
    "ReadOnlyPaths"
    "NoExecPaths"
    "ExecPaths"
  ];
  unitMaintenanceKeys = [
    "RuntimeDirectory"
    "RuntimeDirectoryMode"
    "StateDirectory"
    "StateDirectoryMode"
    "CacheDirectory"
    "CacheDirectoryMode"
    "LogsDirectory"
    "LogsDirectoryMode"
  ];
  splitBySection =
    attrs:
    let
      sec = lib.filterAttrs (k: _: lib.elem k unitSecurityKeys) attrs;
      maint = lib.filterAttrs (k: _: lib.elem k unitMaintenanceKeys) attrs;
      carrier = removeAttrs attrs (unitSecurityKeys ++ unitMaintenanceKeys);
    in
    {
      inherit carrier sec maint;
    };
  profileDefaults = lib.mapAttrs (_: asDefault) selectedProfile;
  profileSplit = splitBySection profileDefaults;
  extraSplit = splitBySection extraConfig;
  peerPaths = mkPeerIsolation name stateDir allowedPeers;
  stateDirIsVarLib = stateDir != null && lib.hasPrefix "/var/lib/" stateDir;
  stateDirName = if stateDirIsVarLib then lib.removePrefix "/var/lib/" stateDir else null;
  factoryAssertions = [
    {
      assertion = reg == null || uid == null || uid == reg.uid;
      message = "service-factory [${name}]: uid != manifest.uid (${toString (reg.uid or null)}).";
    }
    {
      assertion =
        reg == null
        || stateDir == null
        || (reg.stateDir or null) == null
        || stateDir == (reg.stateDir or null);
      message = "service-factory [${name}]: stateDir != manifest.stateDir (${
        toString (reg.stateDir or null)
      }).";
    }
  ];
  carrierHardeningSc = lib.mkMerge [
    {
      SyslogIdentifier = name;
      StandardOutput = "journal";
      StandardError = "journal";
    }
    profileSplit.carrier
    (memoryPolicy.${name} or memoryPolicy.default)
    (lib.optionalAttrs (stateDir != null && !stateDirIsVarLib) {
      ReadWritePaths = [ stateDir ];
    })
    (lib.optionalAttrs useMediaCover {
      ReadWritePaths = [ mediaCoverSource ];
      BindPaths = [ "${mediaCoverSource}:${stateDir}/MediaCover" ];
    })
    extraSplit.carrier
  ];
  securityHardeningSc = lib.mkMerge [
    {
      SystemCallErrorNumber = "EPERM";
    }
    socketBindConfig
    profileSplit.sec
    capsConfig
    (lib.optionalAttrs (peerPaths != [ ]) {
      InaccessiblePaths = peerPaths;
    })
    (lib.optionalAttrs ownsAccount {
      User = name;
      Group = name;
    })
    extraSplit.sec
  ];
  maintenanceHardeningSc = lib.mkMerge [
    profileSplit.maint
    (lib.optionalAttrs stateDirIsVarLib {
      StateDirectory = stateDirName;
      StateDirectoryMode = if hardeningOnly then lib.mkDefault "0700" else "0700";
    })
    (lib.optionalAttrs ownsAccount {
      RuntimeDirectory = name;
    })
    extraSplit.maint
  ];
in
if sectioned && hardeningOnly then
  {
    carrier = {
      serviceConfig = carrierHardeningSc;
    };
    security = {
      serviceConfig = securityHardeningSc;
    };
    maintenance = {
      serviceConfig = maintenanceHardeningSc;
    };
    guardrails = { };
  }
else if sectioned then
  {
    carrier = {
      systemd.services."${name}" = {
        wantedBy = [ "multi-user.target" ];
        after = [ "network.target" ];
        requires = [ "network.target" ];
        unitConfig = {
          StartLimitBurst = lib.mkDefault 5;
          StartLimitIntervalSec = lib.mkDefault 60;
        }
        // lib.optionalAttrs (alertUnit != null) {
          OnFailure = [ alertUnit ];
        };
        serviceConfig = lib.mkMerge [
          carrierHardeningSc
          { ExecStart = execStart; }
        ];
      };
      medinix.factoryUnits."${name}" = { inherit uid stateDir; };
    };
    security = {
      systemd.services."${name}".serviceConfig = securityHardeningSc;
    }
    // lib.optionalAttrs ownsAccount {
      users.groups."${name}" = {
        gid = uid;
      };
      users.users."${name}" = {
        inherit uid;
        group = name;
        extraGroups = lib.optional mediaGroup "media";
        isSystemUser = true;
        home = stateDir;
        createHome = true;
      };
    };
    maintenance = {
      systemd.services."${name}".serviceConfig = maintenanceHardeningSc;
      systemd.tmpfiles.rules =
        lib.optionals (stateDir != null) [
          "d '${stateDir}' 0700 ${name} ${stateDirGroup} -"
        ]
        ++ lib.optionals useMediaCover [
          "d '${stateDir}/MediaCover' 0775 ${name} media -"
          "d '${mediaCoverSource}' 0775 ${name} media -"
        ];
      medinix.knownStateDirs = lib.optional (stateDir != null) stateDir;
    };
    guardrails = {
      assertions = factoryAssertions;
    };
  }
else if hardeningOnly then
  {
    serviceConfig = lib.mkMerge [
      {
        SyslogIdentifier = name;
        StandardOutput = "journal";
        StandardError = "journal";
        SystemCallErrorNumber = "EPERM";
      }
      socketBindConfig
      (lib.mapAttrs (_: asDefault) selectedProfile)
      capsConfig
      (memoryPolicy.${name} or memoryPolicy.default)
      (lib.optionalAttrs (stateDir != null && lib.hasPrefix "/var/lib/" stateDir) {
        StateDirectory = lib.removePrefix "/var/lib/" stateDir;
        StateDirectoryMode = lib.mkDefault "0700";
      })
      (lib.optionalAttrs (stateDir != null && !(lib.hasPrefix "/var/lib/" stateDir)) {
        ReadWritePaths = [ stateDir ];
      })
      (
        let
          paths = mkPeerIsolation name stateDir allowedPeers;
        in
        lib.optionalAttrs (paths != [ ]) {
          InaccessiblePaths = paths;
        }
      )
      (lib.optionalAttrs useMediaCover {
        ReadWritePaths = [ mediaCoverSource ];
        BindPaths = [ "${mediaCoverSource}:${stateDir}/MediaCover" ];
      })
      # 2) Service-spezifische Basis - NUR wenn die Fabrik den Account besitzt
      #    (hardeningOnly + ownsAccount, z. B. 513). Upstream-Module (512/581/582)
      #    setzen User/Group selbst und kommen mit ownsAccount = false.
      #    Ohne das lief die Unit als ROOT (gemessen 2026-10-15: 513).
      (lib.optionalAttrs ownsAccount {
        User = name;
        Group = name; # UPG (ADR-0000 §4): Primaergruppe = Unit-Name, GID = uid
        RuntimeDirectory = name;
      })
      extraConfig
    ];
  }
else
  {
    # Bewusst KEIN `restartTriggers` (Abarbeitungsstand G4 in
    # docs/meta/LEGACY-REPO-HARVEST.md): Die Unit wird hier vollstaendig
    # GENERIERT. Aendert sich Paket, Kommando, Profil oder eine ReadWritePath,
    # aendert sich die Unit-Datei selbst — und `nixos-rebuild switch` startet
    # die Unit dann ohnehin neu. Ein `restartTriggers`-Eintrag auf denselben
    # Store-Pfad waere ein No-Op; einer auf `/run/credentials/...` wuerde bei
    # jedem Boot neu zuenden. Fuer Secret-Rotation ist der bewusste
    # `systemctl restart` der richtige Hebel, nicht ein Timer.
    assertions = [
      {
        assertion = reg == null || uid == null || uid == reg.uid;
        message = "service-factory [${name}]: uid != manifest.uid (${toString (reg.uid or null)}).";
      }
      {
        assertion =
          reg == null
          || stateDir == null
          || (reg.stateDir or null) == null
          || stateDir == (reg.stateDir or null);
        message = "service-factory [${name}]: stateDir != manifest.stateDir (${
          toString (reg.stateDir or null)
        }).";
      }
    ];
    systemd.services."${name}" = {
      wantedBy = [ "multi-user.target" ];
      after = [ "network.target" ];
      requires = [ "network.target" ];
      unitConfig = {
        StartLimitBurst = lib.mkDefault 5;
        StartLimitIntervalSec = lib.mkDefault 60;
      }
      // lib.optionalAttrs (alertUnit != null) {
        OnFailure = [ alertUnit ];
      };
      serviceConfig = lib.mkMerge [
        # 0) Standard-Logging: alles in Journal (kein /var/log-File, kein stdout-Verlust)
        {
          SyslogIdentifier = name;
          StandardOutput = "journal";
          StandardError = "journal";
          SystemCallErrorNumber = "EPERM";
        }
        socketBindConfig
        # 1) Zentrales Hardening-Profil (ADR-50) — nie per-Modul dupliziert
        (lib.mapAttrs (_: asDefault) selectedProfile)
        capsConfig
        # 1b) Zentrale Memory- & OOM-Policy (50-foundation/503-policies.nix)
        (memoryPolicy.${name} or memoryPolicy.default)
        # 2) Service-spezifische Basis (User/Exec/State)
        {
          User = "${name}";
          ExecStart = execStart;
          RuntimeDirectory = name;
        }
        (lib.optionalAttrs (stateDir != null && lib.hasPrefix "/var/lib/" stateDir) {
          StateDirectory = lib.removePrefix "/var/lib/" stateDir;
          StateDirectoryMode = "0700"; # #84: Eigentuemer volle Rechte, sonst niemand
        })
        (lib.optionalAttrs (stateDir != null && !(lib.hasPrefix "/var/lib/" stateDir)) {
          ReadWritePaths = [ stateDir ];
        })
        # Group: UPG (ADR-0000 §4) - Primaergruppe = Unit-Name, GID = uid.
        # Fuer Manifest-Dienste setzt die Engine sie, fuer Fabrik-eigene Units
        # (caddy-media) setzen wir sie hier.
        (lib.optionalAttrs ownsAccount { Group = name; })
        # 3) Peer-Isolation: fremde State-Dirs unsichtbar machen (außer allowedPeers)
        (
          let
            paths = mkPeerIsolation name stateDir allowedPeers;
          in
          lib.optionalAttrs (paths != [ ]) {
            InaccessiblePaths = paths;
          }
        )
        # 3b) MediaCover offloading (State != Cache) via BindPaths
        (lib.optionalAttrs useMediaCover {
          ReadWritePaths = [ mediaCoverSource ];
          BindPaths = [ "${mediaCoverSource}:${stateDir}/MediaCover" ];
        })
        # 4) Pro-Dienst-Abweichungen (ReadWritePaths, DeviceAllow, etc.)
        extraConfig
      ];
    };
    # BindPaths requires BOTH sides (source AND destination mountpoint) to exist before namespace setup.
    # Parent state directory must ALWAYS be declared first to prevent implicit root:root ownership.
    systemd.tmpfiles.rules =
      lib.optionals (stateDir != null) [
        "d '${stateDir}' 0700 ${name} ${stateDirGroup} -"
      ]
      ++ lib.optionals useMediaCover [
        "d '${stateDir}/MediaCover' 0775 ${name} media -"
        "d '${mediaCoverSource}' 0775 ${name} media -"
      ];
    medinix.knownStateDirs = lib.optional (stateDir != null) stateDir;
    medinix.factoryUnits."${name}" = { inherit uid stateDir; };
  }
  // lib.optionalAttrs ownsAccount {
    # Nur fuer Units OHNE Manifest-Eintrag: sonst besitzt die Engine den Account.
    # UPG wie bei der Engine (ADR-0000 §4): Primaergruppe = Unit-Name, GID = uid.
    # Die geteilte Gruppe media (5000) ist ausschliesslich supplementary und wird
    # nur mit mediaGroup = true vergeben.
    users.groups."${name}" = {
      gid = uid;
    };
    users.users."${name}" = {
      inherit uid;
      group = name;
      extraGroups = lib.optional mediaGroup "media";
      isSystemUser = true;
      home = stateDir;
      createHome = true;
    };
  }

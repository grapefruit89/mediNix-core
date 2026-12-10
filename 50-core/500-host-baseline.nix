# ---
# id: "500-host-baseline"
# title: "Host Hygiene & Systemd Journald Baseline"
# domain: 50
# folder: 50-core
# status: active
# complexity: 1
# last_reviewed: 2026-10-12
# links:
#   adr: ADR-0003
# anchors: ["least-privilege", "defense-in-depth", "declarative", "site-reliability-engineering"]
# ---
{
  config,
  lib,
  ...
}@args:

let
  cfg = config.medinix;
  self = args.self or null;
  # SSoT: UID nicht hartkodieren, sondern aus der Registry ableiten.
  sab = (import ./registry.nix { inherit lib; }).services.sabnzbd;
in
{
  options.medinix.hostHygiene = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Aktiviert mediNix Host-Hygiene, Journald-Limits und Anti-Pattern-Wächter.";
    };
  };

  config = lib.mkMerge [
    {
      assertions = [
        {
          assertion =
            !((config.system.autoUpgrade.enable or false) && (config.system.autoUpgrade.allowReboot or false));
          message = "[mediNix/hostHygiene] 'system.autoUpgrade.allowReboot = true' ist verboten! Unkontrollierte Reboots gefährden laufende Datenbank- und Transcode-Jobs.";
        }
        # sshd muss dauerhaft laufen (A-90, geerntet aus v5 ADR-012): Socket-
        # Aktivierung startet pro Verbindung eine Instanz. Der Host ist dann
        # ohne offenen SSH-Port unsichtbar UND ohne Lauscher - ein Netzwerk-
        # oder firewalld-Fehler ist nicht mehr am offenen Port erkennbar, und
        # jede Verbindung zahlt den Kaltstart. Ein Headless-Server braucht den
        # laufenden Daemon als Messpunkt, nicht als Sparmassnahme.
        {
          assertion =
            !((config.services.openssh.enable or false) && (config.services.openssh.startWhenNeeded or false));
          message = ''
            [mediNix/hostHygiene] 'services.openssh.startWhenNeeded = true' ist verboten!
            sshd muss dauerhaft laufen (ADR-012 im Legacy-Repo, Anti-Pattern A-90).
            Ein socket-aktivierter sshd hat keinen offenen Port, an dem man einen
            Netzwerk-/Firewall-Fehler erkennt, und startet pro Verbindung neu.
            Fix: services.openssh.startWhenNeeded = false (Default) — oder den Host
            bewusst ohne SSH betreiben, dann aber services.openssh.enable = false.
          '';
        }
        # Aussperrschutz 1/2 (A-101-Klasse, portabel): sshd an, aber niemand
        # kann sich anmelden. Ein Host mit offenem Port und ohne Key ist
        # entweder unerreichbar oder — schlimmer — offen fuer Passwoerter.
        # Geprueft wird nur die Existenz EINES Weges, nicht wer oder welcher
        # Key: Ports, User und Keys sind Host-Wissen.
        {
          assertion =
            let
              prl = config.services.openssh.settings.PermitRootLogin or "no";
              # PermitRootLogin kann bool sein ("no" vs. false) — beides ist
              # "kein Root-Login".
              rootAllowed = prl != "no" && prl != false;
              loginCapable =
                u:
                ((u.isNormalUser or false) || ((u.uid or null) == 0 && rootAllowed))
                && (
                  let
                    sh = u.shell or null;
                  in
                  sh == null || !(lib.hasSuffix "/nologin" (toString sh) || lib.hasSuffix "/false" (toString sh))
                );
              hasKeys =
                u:
                (u.openssh.authorizedKeys.keys or [ ]) != [ ] || (u.openssh.authorizedKeys.keyFiles or [ ]) != [ ];
            in
            !(config.services.openssh.enable or false)
            || lib.any (u: loginCapable u && hasKeys u) (builtins.attrValues config.users.users);
          message = ''
            [mediNix/hostHygiene] sshd ist aktiv, aber KEIN login-faehiger User hat
            autorisierte Keys (weder openssh.authorizedKeys.keys noch keyFiles).
            Das ist ein Aussperrrisiko: der Host ist per SSH nicht erreichbar —
            oder (bei Passwort-Login) ungeschuetzt. Fix: medinix.security.loginKeys
            setzen oder einen Host-User mit keyFiles (authorized_keys.d) versorgen.
          '';
        }
        # Aussperrschutz 2/2: der Port, auf dem sshd lauscht, muss in der
        # Firewall offen sein — sonst lauscht er nur fuer localhost. Gilt nur,
        # wenn die Host-Firewall ueberhaupt aktiv ist und nicht bereits eine
        # eigene Zonen-Firewall (medinix.security.zones) die Freigabe macht.
        {
          assertion =
            let
              firewallClaims =
                (config.networking.firewall.enable or false) && !(config.medinix.security.zones.enable or false);
              ports = config.services.openssh.ports or [ ];
              missing = builtins.filter (
                p: !(builtins.elem p (config.networking.firewall.allowedTCPPorts or [ ]))
              ) ports;
            in
            !(config.services.openssh.enable or false) || !firewallClaims || (ports != [ ] && missing == [ ]);
          message = ''
            [mediNix/hostHygiene] SSH-Ports sind nicht (alle) in der Firewall
            freigegeben. services.openssh.ports lauscht, networking.firewall
            verwirft. Fix: jeden SSH-Port in networking.firewall.allowedTCPPorts
            eintragen (oder bewusst networking.firewall.enable = false bzw. die
            Zonen-Firewall nutzen).
          '';
        }
        # Bewusst KEINE Pruefung auf `services.logrotate.enable`: nixpkgs setzt in
        # nixos/modules/system/boot/systemd.nix selbst Eintraege fuer
        # /var/log/wtmp und /var/log/btmp. Dadurch ist der Default von `enable`
        # bereits true, ohne dass der Host etwas tut. Die alte Fassung schlug
        # deshalb je nach nixpkgs-Stand zufaellig fehl (Host e554fab: true,
        # mediNix-CI 3ec6363: false) - Versions-Skew, kein Architekturverstoss.
        # Geprueft wird jetzt das eigentliche Ziel: der Host bringt keine EIGENEN
        # logrotate-Settings mit, sondern ueberlaesst das journald.
        {
          assertion =
            let
              upstreamDefaults = [
                "/var/log/wtmp"
                "/var/log/btmp"
              ];
              ownSettings = builtins.filter (name: !(builtins.elem name upstreamDefaults)) (
                builtins.attrNames (config.services.logrotate.settings or { })
              );
            in
            ownSettings == [ ];
          message = "[mediNix/hostHygiene] Eigene logrotate-Settings erkannt! mediNix nutzt natives systemd-journald mit SystemMaxUse - Host-Logrotation ist unnoetig.";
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
      ];
    }

    (lib.mkIf (cfg.enable && cfg.hostHygiene.enable) {
      services.logrotate.enable = lib.mkDefault false;
      # Vorher `RateLimitIntervalSec=0` + `RateLimitBurst=0` = UNBEGRENZT.
      # Folge: ein Log-Sturm (Dienst in Fehlerschleife, SSH-Bruteforce,
      # fehlerhafter Container) schreibt bis SystemMaxUse (500M) voll und
      # verdraengt dabei genau die Ereignisse, die man danach auswertet.
      # SystemKeepFree=2G verhindert nur, dass die Platte ganz vollaeuft -
      # nicht, dass die Vorfallspur verschwindet.
      #
      # Best Practice: die systemd-Vorgabe. `RateLimitBurst=10000` pro 30 s ist
      # der Default aus journald.conf(5) - eine Abweichung braucht Messwerte
      # (Sptzenrate je 30-s-Fenster aus `journalctl -o json`), nicht Geschmack.
      #
      # Zwei Eigenschaften, die man kennen muss (journald.conf(5)):
      #   1. Die Grenze gilt PRO DIENST, nicht systemweit. 50 Dienste in
      #      Fehlerschleife erzeugen weiterhin 50x den Burst.
      #   2. Das effektive Limit wird mit einem Faktor aus dem freien
      #      Plattenplatz multipliziert.
      #
      # Verworfene Alternative: 0/0 behalten und nur ueber SystemMaxUse
      # begrenzen. Dann ist die Aufbewahrungsdauer eine Funktion der
      # Angriffsintensitaet - der Angreifer bestimmt, wie weit zurueck die
      # Spur reicht.
      environment.etc."systemd/journald.conf.d/10-mediNix.conf".text = ''
        [Journal]
        Storage=persistent
        SystemMaxUse=500M
        SystemMaxFileSize=50M
        SystemKeepFree=2G
        MaxRetentionSec=2week
        RateLimitIntervalSec=30s
        RateLimitBurst=10000
      '';
    })

    (lib.mkIf cfg.enable {
      # ── systemd-oomd: die Bruecke von Direktive zu Wirkung ───────────────
      # 50-core/memory-policy.nix setzt pro Dienst
      #   ManagedOOMMemoryPressure = "kill"
      #   ManagedOOMMemoryPressureLimit = "80%"
      # Diese Direktiven werden ausschliesslich vom Userspace-Daemon
      # systemd-oomd ausgewertet. Ohne ihn sind sie Dekoration: der Kernel-
      # OOM-Killer greift weiterhin, aber ohne PSI-Fruehwarnung, ohne
      # Slice-Bewusstsein und ohne die 80%-Schwelle. Root- und System-Slice
      # sind Pflicht, sonst gilt die Policy nur fuer User-Sessions.
      systemd.oomd = {
        enable = true;
        enableRootSlice = true;
        enableSystemSlice = true;
        enableUserSlices = true;
      };

      system.nixos.label = lib.mkIf (
        self != null
      ) "${config.system.nixos.version}-${self.shortRev or "dirty"}";
      system.configurationRevision = lib.mkIf (self != null) (self.rev or null);
    })
  ];
}

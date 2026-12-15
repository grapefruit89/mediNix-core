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
  pkgs,
  ...
}@args:

let
  cfg = config.medinix;
  self = args.self or null;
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

    {
      # Kein Boot-Block durch fehlendes Netz: networkd-wait-online aus.
      systemd.network.wait-online.enable = lib.mkForce false;
      boot.initrd.systemd.network.wait-online.enable = lib.mkForce false;
      # resolved aus: kollidiert sonst mit networkd-Default (mkDefault true).
      services.resolved.enable = lib.mkOverride 900 false;

      # Boot-/Generationen-Hygiene und Energie-Defaults fuer alle Hosts.
      boot.loader.systemd-boot.configurationLimit = lib.mkDefault 8;
      nix.gc.automatic = lib.mkDefault true;
      nix.gc.dates = lib.mkDefault "weekly";
      nix.gc.options = lib.mkDefault "--delete-older-than 14d";
      nix.settings.auto-optimise-store = lib.mkDefault false;
      nix.settings.connect-timeout = lib.mkDefault 5;
      nix.optimise.automatic = lib.mkDefault true;
      nix.optimise.dates = lib.mkDefault "weekly";
      powerManagement.cpuFreqGovernor = lib.mkDefault "schedutil";
      boot.kernelParams = lib.mkAfter [ "snd_hda_intel.power_save=1" ];
      boot.extraModprobeConfig = lib.mkAfter ''
        options r8188eu rtw_power_mgnt=0 rtw_enusbss=0
        options 8188eu rtw_power_mgnt=0 rtw_enusbss=0
        options rtl8xxxu dma_aggregation=0
      '';

      # Netzwerk-Hotplug fuer ALLE Hosts: systemd-networkd mit Wildcards.
      systemd.network.enable = lib.mkDefault true;
      networking.networkmanager.enable = lib.mkDefault false;
      networking.useDHCP = lib.mkDefault false;

      systemd.network.networks = {
        "10-lan-hotplug" = {
          matchConfig.Name = "en*";
          networkConfig =
            if cfg.host.networkMode == "static" then
              (
                {
                  Address = [ "${cfg.host.lanIp}/${toString cfg.host.lanPrefixLength}" ];
                  IPv6AcceptRA = false;
                }
                // lib.optionalAttrs (cfg.host.lanGateway != null) {
                  Gateway = cfg.host.lanGateway;
                }
                // lib.optionalAttrs (cfg.host.lanNameservers != [ ]) {
                  DNS = cfg.host.lanNameservers;
                }
              )
            else
              {
                DHCP = "yes";
                IPv6AcceptRA = true;
              };
          dhcpV4Config = lib.mkIf (cfg.host.networkMode == "dhcp") (
            {
              RouteMetric = 100;
              SendRelease = false;
            }
            // lib.optionalAttrs (cfg.host.allowedDhcpServers != [ ]) {
              AllowList = cfg.host.allowedDhcpServers;
            }
          );
          linkConfig.RequiredForOnline = "no";
        };
        "20-wlan-hotplug" = {
          matchConfig.Name = "wl*";
          networkConfig = {
            DHCP = "yes";
            IPv6AcceptRA = true;
          };
          dhcpV4Config = {
            RouteMetric = 200;
          }
          // lib.optionalAttrs (cfg.host.allowedDhcpServers != [ ]) {
            AllowList = cfg.host.allowedDhcpServers;
          };
          linkConfig.RequiredForOnline = "no";
        };
      };

      # USB-WLAN-Stick optional portunabhaengig auf den Host-Link-Namen pinnen.
      systemd.network.links."10-usb-wifi" =
        lib.mkIf (cfg.host.wifiMacAddress != null && cfg.host.wifiLinkName != null)
          {
            matchConfig.MACAddress = lib.toLower cfg.host.wifiMacAddress;
            linkConfig.Name = cfg.host.wifiLinkName;
          };
      # Natives NixOS-Wireless-Hotplug: keine festen interfaces, Auto-Detect an.
      networking.wireless.autoDetectInterfaces = lib.mkDefault true;
      # Host-Option: USB-Geraete ausgewaehlter Hersteller nie in Autosuspend; Powersave aus.
      services.udev.extraRules =
        lib.concatMapStrings (vendor: ''
          ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="${vendor}", TEST=="power/control", ATTR{power/control}="on"
        '') cfg.host.usbNoAutosuspendVendorIds
        + lib.optionalString (config.networking.wireless.enable or false) ''
          ACTION=="add", SUBSYSTEM=="net", KERNEL=="wl*", RUN+="${pkgs.iw}/bin/iw dev %k set power_save off"
        '';
      # Hotplug/Wiederverbinden laeuft rein ereignisgesteuert ueber die
      # native NixOS-udev-Regel (wl* add/remove -> try-restart wpa_supplicant).
      # Zusaetzlich D-Bus-Events von systemd-networkd (kein Timer/Polling).
      services.networkd-dispatcher = lib.mkIf (config.networking.wireless.enable or false) {
        enable = lib.mkDefault true;
        rules."wlan-reset" = {
          onState = [
            "no-carrier"
            "degraded"
          ];
          script = ''
            iface="''${IFACE:-$1}"
            case "$iface" in
              wl*)
                counter="/run/medinix-wlan-reset-$iface.count"
                handled="/run/medinix-wlan-reset-$iface.handled"
                if [ -e "$handled" ]; then
                  ${pkgs.coreutils}/bin/rm -f "$handled"
                  exit 0
                fi
                : > "$handled"
                count=0
                if [ -f "$counter" ]; then
                  count=$(${pkgs.coreutils}/bin/cat "$counter")
                fi
                count=$((count + 1))
                echo "$count" > "$counter"
                step=$(( ((count - 1) % 3) + 1 ))
                if [ "$step" -le 2 ]; then
                  ${pkgs.iproute2}/bin/ip link set "$iface" down || true
                  ${pkgs.iproute2}/bin/ip link set "$iface" up || true
                else
                  dev=$(${pkgs.coreutils}/bin/readlink -f "/sys/class/net/$iface/device" 2>/dev/null || true)
                  while [ -n "$dev" ] && [ "$dev" != "/" ] && [ "$dev" != "/sys" ]; do
                    if [ -f "$dev/idVendor" ] && [ -f "$dev/busnum" ]; then
                      usb_dev=$(${pkgs.coreutils}/bin/basename "$dev")
                      echo "$usb_dev" > /sys/bus/usb/drivers/usb/unbind || true
                      echo "$usb_dev" > /sys/bus/usb/drivers/usb/bind || true
                      break
                    fi
                    dev=$(${pkgs.coreutils}/bin/dirname "$dev")
                  done
                fi
                ${pkgs.systemd}/bin/systemctl reset-failed wpa_supplicant.service || true
                ${pkgs.systemd}/bin/systemctl try-restart wpa_supplicant.service || true
                ${pkgs.systemd}/bin/systemctl is-active --quiet wpa_supplicant.service ||
                  ${pkgs.systemd}/bin/systemctl start wpa_supplicant.service || true
                ;;
            esac
          '';
        };
        rules."wlan-healthy" = {
          onState = [
            "routable"
            "configured"
          ];
          script = ''
            iface="''${IFACE:-$1}"
            case "$iface" in
              wl*) ${pkgs.coreutils}/bin/rm -f "/run/medinix-wlan-reset-$iface" "/run/medinix-wlan-reset-$iface.count" "/run/medinix-wlan-reset-$iface.handled" ;;
            esac
          '';
        };
      };
      systemd.services.wpa_supplicant = lib.mkIf (config.networking.wireless.enable or false) {
        unitConfig.StartLimitIntervalSec = 0;
      };
    }

    (lib.mkIf cfg.enable {
      # ── systemd-oomd: die Bruecke von Direktive zu Wirkung ───────────────
      # 50-core/503-policies.nix setzt pro Dienst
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

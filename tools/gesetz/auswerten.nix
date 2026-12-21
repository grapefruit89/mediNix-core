# Auswertbarkeit — die zweite Vorbedingung (Gesetz Art. 10 Abs. 7).
#
# Prüft nicht die Form (das tut tools/pruefer.py), sondern die Bedeutung:
# Lassen sich die Module überhaupt auswerten, und stimmen die Werte, die dabei
# herauskommen? Bewusst mit einer festen Modulliste — ein Modul, das niemand
# importiert, ist kein Bestand.
#
# Aufruf: bash tools/auswerten.sh
{
  bestand ? null,
}:

let
  lib = import (<nixpkgs> + "/lib");
  eval = import (<nixpkgs> + "/nixos/lib/eval-config.nix");
  # Der Bestand kommt vom Aufrufer (pruefer.py --bestand). Kein hartkodierter Pfad:
  # ein Fixture-Lauf darf nicht still den Originalbestand messen.
  w = if bestand == null then ./.. + "/5-medinix-core" else builtins.toPath bestand;
  m = eval {
    system = "x86_64-linux";
    modules = [
      {
        system.stateVersion = "26.11";
        networking.nftables.enable = true;

        # Notfallkonto aktiv, damit die Unit-Abbildung wirklich läuft.
        medinix.security.emergencyUser.enable = true;
        medinix.security.emergencyUser.allowedServices = [ "vpn" ];
        medinix.security.emergencyUser.sshKeys = [ "ssh-ed25519 AAAAC3Nza test@host" ];

        # Eine erfundene Instanz, damit der Killswitch-Zweig auswertet.
        systemd.services.demo = {
          script = "true";
          serviceConfig.User = "media";
        };
        medinix.security.zones.enable = true;
        medinix.security.zones.lanInterface = "eno1";
        medinix.security.zones.tcpPorts = [
          22
          80
          5510
        ];

        services.vpnKillSwitch.instances.demo = {
          enable = true;
          uid = 5000;
        };
      }
      (w + "/52-security/520-host-sicherheit.nix")
      (w + "/52-security/521-creds.nix")
      (w + "/52-security/525-vpn.nix")
      (w + "/52-security/526-zonen.nix")
    ];
  };
  c = m.config;

  # ── Ableitungskette: Norm (05-profil §4.1) → Formel (500-ableitung.nix) → Wert ──
  # Die Sollwerte sind die Profilformeln, von Hand auf zwei Identitäten angewandt:
  #   Port = UID = Primär-GID = num × 10 · Shared-GID = H × 1000 · Loopback = 127.0.0.H
  #   tor   (511) → 5110 / 5110 / 5110 / 127.0.0.5 / /var/lib/tor
  #   schau (561) → 5610 / 5610 / 5610 / 127.0.0.5
  # Grenze: innerhalb eines Projekts (H = 5) ist ein hartkodiertes "127.0.0.5" von der
  # Formel nicht unterscheidbar. Der Wertnachweis prüft die Zahl, nicht ihre Herkunft.
  a = (import (w + "/50-foundation/500-ableitung.nix") { }).medinix.foundation;
  # Alle sechs Identitaeten der Registry, nicht nur zwei: die Ableitung ist
  # total (Art. 2 Abs. 4) und liefert fuer jede Nummer dieselbe Formel.
  reg = (import (w + "/50-foundation/501-registry.nix") { }).medinix.identitaeten;
  # Sollwerte je Identitaet: num x 10 aus der Registry-Nummer, von Hand
  # eingetragen. Der Vergleich benutzt NICHT a.faktor — sonst wuerde eine
  # Aenderung des Faktors beide Seiten gleich verschieben.
  soll = {
    tor = 5110;
    creds = 5210;
    vpn = 5250;
    zonen = 5260;
    archiv = 5410;
    schau = 5610;
  };
  alleWerte = builtins.all (
    n:
    let
      r = a.ableitung n reg.${n}.num;
    in
    r.port == soll.${n}
    && r.uid == soll.${n}
    && r.primarGid == soll.${n}
    && r.loopback == "127.0.0.5"
    && r.pfad == "/var/lib/${n}"
  ) (builtins.attrNames reg);
  ableitung = {
    port511 = (a.ableitung "tor" 511).port == 5110;
    uid511 = (a.ableitung "tor" 511).uid == 5110;
    primarGid511 = (a.ableitung "tor" 511).primarGid == 5110;
    loopback511 = (a.ableitung "tor" 511).loopback == "127.0.0.5";
    pfad511 = (a.ableitung "tor" 511).pfad == "/var/lib/tor";
    port561 = (a.ableitung "schau" 561).port == 5610;
    uid561 = (a.ableitung "schau" 561).uid == 5610;
    loopback561 = (a.ableitung "schau" 561).loopback == "127.0.0.5";
    sharedGid = a.sharedGid == 5000;
    alleIdentitaeten = alleWerte;
  };

  # ── Verbrauchernachweis: der Wert, den die Datei selbst erzeugt ─────────────
  # Kein Testwert: `import` wertet die echte Datei aus, gelesen wird das Attribut,
  # das sie zurueckgibt. 561 und 541 deklarieren keine Option; es gibt deshalb
  # keinen effektiven (verschmolzenen) Wert, nur den deklarierten. Genau der ist
  # hier der Verbraucherwert: die Datei veroeffentlicht ihn, niemand liest ihn.
  m561 = import (w + "/56-exposition/561-schau.nix") { inherit lib; };
  m541 = import (w + "/54-processing/541-archiv.nix") { inherit lib; };
  verbraucher = {
    bind561 = m561.medinix.exposition.schau.bind == "127.0.0.5";
    stateDir541 = m541.stateDirectory == "/var/lib/archiv";
  };

  erwartet = {
    gid = c.users.groups.media.gid == 5000;
    sysctl = c.boot.kernel.sysctl."kernel.kptr_restrict" == 2;
    secret = c.medinix.secrets.arrApiKeyFile == "/var/lib/medinix/secrets/arr-apikey.encrypted";
    tmpfiles = builtins.any (
      r: builtins.match "d /var/lib/medinix/secrets 0700 .*" r != null
    ) c.systemd.tmpfiles.rules;
    rpfilter = c.networking.firewall.checkReversePath == "loose";
    sudoUnit = builtins.match ".*wireguard-wg0\\.service.*" c.security.sudo.extraConfig != null;
    ratelimit = c.networking.nftables.tables ? medinix_ratelimit;
    killswitch = c.networking.nftables.tables.medinix_vpn_filter.family == "inet";
    zonen = c.networking.nftables.tables ? medinix_zonen;
    zonenPolicy = lib.hasInfix "policy drop" c.networking.nftables.tables.medinix_zonen.content;
  }
  // ableitung
  // verbraucher;
  fehler = builtins.filter (k: !erwartet.${k}) (builtins.attrNames erwartet);
in
{
  ok = fehler == [ ];
  fehler = fehler;
}

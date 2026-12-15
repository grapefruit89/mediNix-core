---
tags:
  - architektur
  - referenz
  - lastenheft
  - pflichtenheft
  - guardrails
---

# Lasten- & Pflichtenheft: mediNix

> **Referenzdokument** für `mediNix-core` und `mediNix-hosts`.
> Es bündelt Auftraggeber-Sicht (*Was & Wofür*) und Umsetzer-Sicht (*Wie & Womit*)
> in einem Dokument, weil beide Ebenen bei mediNix direkt ineinandergreifen.

## Lastenheft vs. Pflichtenheft

| Dokument | Perspektive | Leitfrage | Inhalt |
| --- | --- | --- | --- |
| **Lastenheft** | Auftraggeber | **WAS & WOFÜR?** | Ziele, Einsatzszenarien, Rahmenbedingungen, harte Ausschlusskriterien („Was muss das System leisten — und was darf es nicht?“) |
| **Pflichtenheft** | Umsetzer | **WIE & WOMIT?** | Konkrete Architektur, Protokolle, Module, Schnittstellen und prüfbare Abnahmekriterien |

---

## 1. Projektziel & Systemgrenzen (Lastenheft)

### 1.1 Kernziel

mediNix ist eine vollständig deklarative, reproduzierbare und wartungsarme
NixOS-Infrastruktur für zwei klar getrennte Heimnetz-Rollen:

1. **Media- & Automatisierungs-Server (`server`)**
   Betreibt den kompletten Medien-, Download-, Ingress- und Observability-Stack
   nativ ohne Container, mit maximaler Sicherheit (fail-closed, versiegelte
   Secrets) und geringem Energieverbrauch (HDD-Spindown, Hardware-Transcoding).
2. **Autonomer TV-Player (`player`)**
   Ersetzt einen proprietären Streaming-Stick (z. B. Amazon Fire TV) am
   Fernseher durch einen lautlosen, wartungsarmen Kiosk-Client mit
   Hardware-Dekodierung, Fernbedienungs-Steuerung und echtem S3-Deep-Sleep.

### 1.2 Das „Schalterbrett“-Prinzip

> [!IMPORTANT]
> **Logik zentral, Host minimal.**

- **Zentrale Engine:** Sämtliche System-, Netzwerk-, Sicherheits- und Service-Logik
  lebt als parametrisierte, umschaltbare Engine in `mediNix-core`.
- **Dünner Host-Wrapper:** Eine einzelne Maschine soll im Zielzustand nur noch als
  kompaktes „Schalterbrett“ (~20–30 Zeilen Konfiguration plus unvermeidliche
  Hardware-/Storage-Dateien) dienen, das Rolle, GPU-Klasse, Identität,
  `stateVersion` und gezielte Feature-Schalter wählt.

### 1.3 Zwei-Repository-Modell

Da die Engine öffentlichkeitsfähig bleiben muss und Nix Flakes gitignored Dateien
(`.gitignore`-Workarounds / `path:$PWD`) konzeptionell brechen, gilt strikt die
Trennung in zwei Git-Repositories:

| Repository | Sichtbarkeit | Inhalt & Verantwortung |
| --- | --- | --- |
| **`mediNix-core`** | 100 % öffentlich | Anonyme, zustands- und blechfreie NixOS-Engine (`50..59`), Rollen, Guardrails, anonyme Fixtures (`example.com`, RFC-5737-IPs). |
| **`mediNix-hosts`** | Privat | Voll versionierte Heimnetz-Konfiguration (`cluster.nix` mit Domain, LAN-IPs, SSH-Public-Keys; Host-Schalterbretter `hosts/q958` & `hosts/s740`; generische Deploy-App). |

---

## 2. Funktionale Anforderungen — WAS mediNix leisten muss (Lastenheft)

### 2.1 Rollenmodell (`medinix.role`)

Das System muss exakt vier klar abgegrenzte Rollen unterstützen:

| Rolle | Charakter | Verhalten |
| --- | --- | --- |
| `none` *(Default)* | Null Seiteneffekte | Das Importieren des Flake-Moduls darf ohne explizite Rollenwahl keinerlei NixOS-Optionen, Kernel-Parameter, Netzwerk-Units, Services oder Assertions verändern. |
| `minimal` | Gehärtete Basis-Maschine | NTS-Zeit, DoT-DNS, `nftables`, LAN-Hotplug, SSH-Hardening — ohne Medien- oder Kiosk-Dienste. |
| `server` | Voller Medien- & Infrastruktur-Stack | Ingress, Identity, Acquisition, Processing, Core-Medien, Exposition, Maintenance, Observability. |
| `player` | Schlanker Kiosk-Player | `cage` + `jellyfin-desktop --fullscreen --tv`, deklarative Input-Map, Cluster-Anbindung (Split-DNS), funktionierender S3-Suspend/Wakeup. |

### 2.2 Ziel-Hardware & Betriebsszenarien

- **Server-Referenz (`q958`, Fujitsu Esprimo Q958)**
  Coffee-Lake-Plattform (`intel-legacy`), verschlüsseltes Root (`LUKS` +
  `TPM2` / künftig `initrd-ssh`), persistentes `ext4`,
  QuickSync/VA-API-Transcoding, HDD-Spindown-Schutz.
- **Player-Referenz (`s740`, Fujitsu Futro S740)**
  Celeron J4105 / Gemini Lake (`intel-legacy`), Betrieb am TV über WLAN (ohne
  dauerhaftes LAN-Kabel), OSMC-Fernbedienung (`2017:1688`), echtes S3
  (`mem_sleep = deep`) mit USB-Wakeup und selbstheilendem WLAN-Reconnect nach
  Suspend oder Verbindungsverlust.
- **Universelles LAN-Hotplug**
  Das Abziehen und spätere Wiederanstecken eines Ethernet-Kabels darf auf keiner
  Maschine im gesamten Repository zu einer dauerhaft toten Netzwerkverbindung
  führen.

### 2.3 Betrieb & Wartbarkeit

- **Einheitliches Deployment:** Alle Hosts werden reproduzierbar über eine einzige
  App (`nix run .#deploy -- <host> [switch|test|boot]`) mit `medinix` +
  `--use-remote-sudo` ausgerollt (kein `root`-SSH, kein `--impure`).
- **Einfache SSH-Key-Rotation:** Alle SSH-Public-Keys liegen zentral an einer
  einzigen Stelle (`mediNix-hosts/cluster.nix`), sodass eine Rotation ohne
  Dateiduplikate über einen einzigen Deploy-Durchlauf erfolgt.
- **Deklarativer Secret-Bedarf:** Jeder Host meldet über sein aktiviertes
  Rollen-/Dienst-Set automatisch, welche versiegelten `.cred`-Dateien er benötigt
  (`medinix.secrets.required`).

---

## 3. Technische Spezifikation — WIE mediNix umgesetzt wird (Pflichtenheft)

### 3.1 Architektur- & Ordnungsrahmen

- **Dezimalrahmen (`ADR-0000`):** Strikte Domänen-Struktur in
  `5-medinix-core/` (`50-core` bis `59-guardrails`), maschinenlesbare
  `nixmeta`-Header, eindeutige Port-/UID-/GID-Ableitung.
- **GPU-Abstraktion (`502-host.nix` / `gpu.nix`):** Expliziter 5-Wege-Schalter
  (`none`, `intel-legacy`, `intel-modern`, `amd`, `nvidia`), der Treiber, VA-API
  (`LIBVA_DRIVER_NAME`) und Compute-Runtimes deterministisch zur Build-Zeit
  zuweist.

### 3.2 Netzwerk, Zeit & Verschlüsselung (Fail-Closed)

#### Zeit-Synchronisation (NTS-Only)

- `services.chrony.enable = true` + `enableNTS = true` +
  `authselectmode require` + `ntsdumpdir /var/lib/chrony` + `makestep 1.0 3`.
- Reine NTS-Upstreams (z. B. `ptbtime1..3.ptb.de`, `nts.netnod.se`,
  `time.cloudflare.com`).
- `UseNTP = false` in `[DHCPv4]` und `[DHCPv6]`.

#### DNS (DoT-Only)

- Auf Hosts ohne lokalen Resolver (`player`/`minimal`): `services.resolved` mit
  striktem `DNSOverTLS = "yes"`, leerem `FallbackDNS` und SNI-gepinnten
  DoT-Upstreams (Quad9 / Cloudflare).
- Auf dem Server (`515-blocky`): Loopback `127.0.0.1` auf Blocky mit
  ausschließlichen `tcp-tls:`-Upstreams.
- `UseDNS = false` und `UseDomains = false` in `[DHCPv4]` und `[DHCPv6]`.
- Kernel-Egress-Sperre in `nftables`:
  `oifname != "lo" meta l4proto { tcp, udp } th dport 53 reject`.

#### Firewall & LAN-Hotplug

- Ausschließlich `nftables` (`networking.nftables.enable = true`).
- `10-lan-hotplug`: `Type = "ether"`, `Kind = "!*"`,
  `ActivationPolicy = "up"`, `RequiredForOnline = "no"`,
  `ConfigureWithoutCarrier = false`, `IgnoreCarrierLoss = "3s"`,
  `SendRelease = false`, `RouteMetric = 100`.
- PCI-Ethernet-Runtime-PM-Sperre
  (`ATTR{class}=="0x020000"` → `power/control="on"`) sowie explizite
  DHCPv4/v6-Freigabe vor Subnetz-Filtern in `526-zonen.nix`.

### 3.3 Ingress, Identity, VPN & Secrets

- **Ingress (`51-ingress`):** Caddy als einzige WAN-Tür, Backends nur auf
  `127.0.0.1`, ACME via DNS-01, Grey-Cloud-Prinzip, Anchor-DNS (`wan`/`lan`),
  Pocket ID als OIDC-IdP und `oauth2-proxy` für Forward-Auth.
- **VPN (`52-security`):** WireGuard mit UID-basiertem `nftables`-Routing und
  Killswitch.
- **Secrets (`521-creds.nix`):** Ausschließlich `systemd-creds`
  (`LoadCredentialEncrypted`), keine Klartext-Dateien auf persistentem Storage,
  dynamisches Bedarfs-Manifest `medinix.secrets.required`.
- **SSH:** `PermitRootLogin = "no"`, `PasswordAuthentication = false`,
  `KbdInteractiveAuthentication = false`; für headless LUKS-Unlock auf dem
  Server `initrd-ssh` auf Port `2222` mit separatem Host-Key.

### 3.4 Player-Subsystem (`557-player.nix`) & Storage (`57-maintenance`)

- **Player:** `services.cage` + `jellyfin-desktop --fullscreen --tv`,
  selbsttragender Default-User `medinix`, nicht-destruktives Config-Seeding
  (erhält Login-Tokens), deklarativer Store-Symlink (`L+` mit vollem
  Nix-String-Context) für `inputMapFile`, kein pauschales Sleep-Masking.
- **Storage:** `ext4`, `smartd -n standby,q` zum Spindown-Erhalt,
  Atomic-Move zwischen NVMe-Cache und HDD-Archiv.

---

## 4. Strikte Nicht-Ziele & Verbots-Ratsche

> [!CAUTION]
> **Was mediNix NIEMALS enthalten darf.**
> Jeder Eintrag in dieser Tabelle muss **mechanisch** durch NixOS-Eval-Assertions,
> statische Guardrails (`592-architecture-guardrails.nix`),
> `BANNED_TECHNOLOGIES.md` und Negativ-Eval-Checks erzwungen werden — nicht nur
> durch Dokumentation.

| Bereich | Strikt verboten (Build-Fail / Ratsche) | Begründung |
| --- | --- | --- |
| **Zeit** | `systemd-timesyncd`, `ntpd`, `openntpd`, `FallbackNTP`, `pool.ntp.org`, `UseNTP = true`, `chrony` ohne NTS | Veraltet und unauthentifiziert (MITM-anfällig). |
| **DNS** | Klartext-DNS (Port 53 nach außen), `DNSOverTLS = "opportunistic"` / `"no"`, nicht-leeres `FallbackDNS`, `UseDNS = true` | Verhindert stilles Downgrade auf unverschlüsseltes DNS. |
| **Firewall** | Legacy-`iptables`, rohe `iptables`-Skripte | Ersetzt durch deklaratives `nftables`. |
| **Scheduler** | `cron`, `anacron`, `fcron`, `crontab` | Ersetzt durch `systemd.timers`. |
| **Container** | `docker`, `podman`, `oci-containers`, `docker-compose` | Zero-Container-Prinzip; native NixOS-Module. |
| **Secrets** | `agenix`, `sops-nix`, `sops`, Klartext-`passwordFile`/`tokenFile` | Einheitlicher `systemd-creds`-Standard. |
| **VPN / Netz** | `netns` / `PrivateNetwork` für VPN, `maroka-chan`, `tailscale` | Kein imperativer Namespace-Ballast, kein Drittanbieter-Mesh. |
| **Storage** | `hd-idle`, `zfs` im Core, `mergerfs` als Core-Default | `mergerfs` weckt alle HDDs; `zfs` ist Overkill; `smartd` schützt Spindown. |
| **Ingress / Auth** | `nginx`, `traefik`, `authelia` im Core | Konsolidiert auf Caddy + Pocket ID + `oauth2-proxy`. |
| **SSH** | `PermitRootLogin = "yes"` / `"prohibit-password"`, Passwort-Login | Striktes Least-Privilege (`medinix` + `sudo`). |
| **Core-Hygiene** | `m7c5.de`, `/home/moritz`, `q958`, `s740`, `path:$PWD`, gerätespezifische Treiber-Quirks in `50..58` | Öffentliches `mediNix-core` bleibt anonym und hardware-unabhängig. |
| **Betriebs-Regel** | Remote-/SSH-/Ping-Zugriffe durch KI-Agenten auf den produktiven Q958 (`GEMINI.md §10`) | Harte Sicherheitsgrenze für den Produktiv-Server. |

---

## 5. Qualitäts- & Abnahmekriterien (Poka-Yoke / CI-Gates)

Ein Commit gilt erst als abnahmefähig, wenn alle folgenden Gates grün sind:

1. **Zero-Side-Effect-Gate (`mediNix-zero-side-effects`)**
   Struktureller Vergleich gegen nacktes NixOS plus
   `options.*.files`-Provenance-Prüfung (0 Dateien aus `5-medinix-core` bei
   `role = "none"`).
2. **Architektur- & Hygiene-Gate (`decimal-framework` + `592-architecture-guardrails`)**
   Keine verbotenen Tokens, keine Host-Leaks in `50..58`, valide `nixmeta`-Header.
3. **Negativ-Eval-Gates (`mediNix-negative-*`)**
   Automatisierter Beweis im Flake-Check, dass `timesyncd`, `chrony` ohne NTS,
   Klartext-DNS, `DNSOverTLS = "opportunistic"` sowie verbotene Technologien
   (`docker`, `cron`, `tailscale`, `hd-idle`, `PermitRootLogin = "yes"`) hart an
   den Assertions abbrechen.
4. **Doppel-Repo-Build-Gate**
   `bash tools/verify.sh` grün in `mediNix-core` **und** grüne
   `toplevel`-Builds für `q958` und `s740` in `mediNix-hosts`.
5. **Live-Abnahme-Gate (Hardware)**
   Nachweis auf dem Zielsystem (`chronyc -N authdata` mit NTS,
   `resolvectl status` mit `+DNSOverTLS`, Port-53-Egress-Reject,
   LAN-Hotplug-Wiederanlauf, auf S740 zusätzlich WLAN-Reconnect und S3-Wakeup
   per Fernbedienung).

---

## 6. Explizite Abgrenzung: Spätere Ausbaustufe (Phase 3)

> [!NOTE]
> Bewusst **nicht** Teil der laufenden Grundhärtung, sondern als sauberer
> nächster Meilenstein geparkt.

- Autonomer USB-Installer (generisches ISO-Modul in `mediNix-core`,
  `disko.nix`, PCI-ID-GPU-Erkennung zur Installationszeit, pre-baked Closures
  aus `mediNix-hosts`).
- OpenSSH Host-CA (`@cert-authority`) gegen `known_hosts`-Warnungen bei
  Neuinstallationen.
- Versiegelung von `wireless.env` auf dem S740 über `.cred` +
  `tmpfs`-Oneshot sowie `apps.seed-secrets` (aufbauend auf
  `send-to-host/secrets.sh`).

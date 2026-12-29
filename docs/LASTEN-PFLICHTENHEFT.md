---
title: Lasten- & Pflichtenheft: mediNix
tags:
  - architektur
  - referenz
  - lastenheft
  - pflichtenheft
  - guardrails
status: active
---

# Lasten- & Pflichtenheft: mediNix

> **Referenzdokument** für `mediNix-core` und `mediNix-hosts`.
> Es bündelt Auftraggeber-Sicht (*Was & Wofür*) und Umsetzer-Sicht (*Wie & Womit*)
> in einem Dokument, weil beide Ebenen bei mediNix direkt ineinandergreifen.
>
> Einstieg ins Wiki: [[INDEX.md|INDEX]] · Aufgabenwege: [[NAVIGATION.md|NAVIGATION]] · Ordnungsregeln:
> [[CONVENTIONS.md|CONVENTIONS]] · Abnahmematrix: [[ACCEPTANCE-TESTS.md|ACCEPTANCE-TESTS]] · Begriffe:
> [[TERMINOLOGY.md|TERMINOLOGY]] · Anker: [[NIXOS-ANCHORS.md|NIXOS-ANCHORS]] · Lernpfad: [[ONBOARDING.md|ONBOARDING]]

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
   Siehe [[adr/ADR-53-ingestion.md|ADR-53-ingestion]], [[adr/ADR-54-processing.md|ADR-54-processing]], [[adr/ADR-55-core.md|ADR-55-core]],
   [[adr/ADR-56-exposition.md|ADR-56-exposition]], [[adr/ADR-57-maintenance.md|ADR-57-maintenance]], [[adr/ADR-58-observability.md|ADR-58-observability]],
   [[adr/ADR-51-access.md|ADR-51-access]], [[adr/ADR-52-security.md|ADR-52-security]] und [[arch/ARCH-50-architecture-blueprint.md|ARCH-50-architecture-blueprint]].
2. **Autonomer TV-Player (`player`)**
   Ersetzt einen proprietären Streaming-Stick (z. B. Amazon Fire TV) am
   Fernseher durch einen lautlosen, wartungsarmen Kiosk-Client mit
   Hardware-Dekodierung, Fernbedienungs-Steuerung und echtem S3-Deep-Sleep.
   Siehe [[adr/ADR-55-core.md|ADR-55-core]], [[adr/ADR-50-foundation.md|ADR-50-foundation]] und [[arch/ARCH-57-impermanence-storage.md|ARCH-57-impermanence-storage]].

### 1.2 Das „Schalterbrett“-Prinzip

> [!IMPORTANT]
> **Logik zentral, Host minimal.** — [[anchors/ssot-principle.md|Single Source of Truth]],
> [[anchors/dry.md|DRY]] und [[anchors/deep-modules.md|deep-modules]] als Architekturanker.

- **Zentrale Engine:** Sämtliche System-, Netzwerk-, Sicherheits- und Service-Logik
  lebt als parametrisierte, umschaltbare Engine in `mediNix-core`.
  Siehe [[adr/ADR-0003-architektur-manifest.md|ADR-0003-architektur-manifest]] (Architektur-Manifest),
  [[arch/ARCH-50-architecture-blueprint.md|ARCH-50-architecture-blueprint]] und [[MODULE-PAGES.md|MODULE-PAGES]].
- **Dünner Host-Wrapper:** Eine einzelne Maschine soll im Zielzustand nur noch als
  kompaktes „Schalterbrett“ (~20–30 Zeilen Konfiguration plus unvermeidliche
  Hardware-/Storage-Dateien) dienen, das Rolle, GPU-Klasse, Identität,
  `stateVersion` und gezielte Feature-Schalter wählt.
  Siehe [[HOST-PROFILES.md|HOST-PROFILES]], [[ADMIN-HANDOFF.md|ADMIN-HANDOFF]] und [[adr/ADR-0002-nixos-grundfunktionen.md|ADR-0002-nixos-grundfunktionen]].

### 1.3 Zwei-Repository-Modell

Da die Engine öffentlichkeitsfähig bleiben muss und Nix Flakes gitignored Dateien
(`.gitignore`-Workarounds / `path:$PWD`) konzeptionell brechen, gilt strikt die
Trennung in zwei Git-Repositories:

| Repository | Sichtbarkeit | Inhalt & Verantwortung |
| --- | --- | --- |
| **`mediNix-core`** | 100 % öffentlich | Anonyme, zustands- und blechfreie NixOS-Engine (`50..59`), Rollen, Guardrails, anonyme Fixtures (`example.com`, RFC-5737-IPs). |
| **`mediNix-hosts`** | Privat | Voll versionierte Heimnetz-Konfiguration (`cluster.nix` mit Domain, LAN-IPs, SSH-Public-Keys; Host-Schalterbretter `hosts/q958` & `hosts/s740`; generische Deploy-App). |

Vertiefung: [[HOST-PROFILES.md|HOST-PROFILES]] (Host-Rollen und Zwei-Repo-Modell),
[[adr/ADR-0001-source-repository-registry.md|ADR-0001-source-repository-registry]] (Quell-Repository-Registry),
[[adr/ADR-0003-architektur-manifest.md|ADR-0003-architektur-manifest]] (Tri-State-Host-Integration),
[[CONVENTIONS.md|CONVENTIONS]] (Ordnungsregeln des öffentlichen Repos),
[[UPSTREAM-SOURCES.md|UPSTREAM-SOURCES]] (Quellennachweise) und [[adr/ADR-019-community-flakes-benchmark.md|ADR-019-community-flakes-benchmark]].

---

## 2. Funktionale Anforderungen — WAS mediNix leisten muss (Lastenheft)

### 2.1 Rollenmodell (`medinix.role`)

Das System muss exakt fünf klar abgegrenzte Rollen unterstützen
([[HOST-PROFILES.md|HOST-PROFILES]]):

| Rolle | Charakter | Verhalten |
| --- | --- | --- |
| `none` *(Default)* | Null Seiteneffekte | Das Importieren des Flake-Moduls darf ohne explizite Rollenwahl keinerlei NixOS-Optionen, Kernel-Parameter, Netzwerk-Units, Services oder Assertions verändern. |
| `minimal` | Gehärtete Basis-Maschine | NTS-Zeit, DoT-DNS, `nftables`, LAN-Hotplug, SSH-Hardening — ohne Medien- oder Kiosk-Dienste. |
| `server` | Voller Medien- & Infrastruktur-Stack | Ingress, Identity, Acquisition, Processing, Core-Medien, Exposition, Maintenance, Observability; lokaler Collector-Fallback. |
| `player` | Schlanker Kiosk-Player | `Labwc`-Wayland-Kiosk (`560-player-kiosk`) mit App-Modulen `561-moonlight`, `562-youtube`, `563-fladder`, `564-moonfin`, Modus-Umschalter, LAN-only, Cluster-Anbindung (Split-DNS), funktionierender S3-Suspend/Wakeup. |
| `observer` | Reine Observability-Maschine (z. B. VPS) | Kein Medien-Stack; Host-Baseline + Netzwerk-Hotplug; zentrale Observability im Tier `lite` (VictoriaLogs/Metrics, ntfy, Gatus). |

Alle aktiven Rollen (`minimal`, `server`, `player`, `observer`) aktivieren
Host-Baseline, generisches Netzwerk-Hotplug und WLAN-Recovery per `mkDefault`;
das ist insbesondere für Maschinen außerhalb eines Rechenzentrums Pflicht.

Anker: [[adr/ADR-0003-architektur-manifest.md|ADR-0003-architektur-manifest]] (Tri-State `hostIntegration`),
[[adr/ADR-0002-nixos-grundfunktionen.md|ADR-0002-nixos-grundfunktionen]] (deklarativ, fail-closed),
[[adr/ADR-59-guardrails.md|ADR-59-guardrails]] (Assertions), [[anchors/defense-in-depth.md|defense-in-depth]] und
[[anchors/least-privilege.md|least-privilege]].

### 2.2 Ziel-Hardware & Betriebsszenarien

- **Server-Referenz (`q958`, Fujitsu Esprimo Q958)**
  Coffee-Lake-Plattform (`intel-legacy`), verschlüsseltes Root (`LUKS` +
  `TPM2` / künftig `initrd-ssh`), persistentes `ext4`,
  QuickSync/VA-API-Transcoding, HDD-Spindown-Schutz.
  Siehe [[audit/2026-12/q958-deployment-workflow-2026-12-01.md|q958-deployment-workflow-2026-12-01]],
  [[adr/ADR-57-maintenance.md|ADR-57-maintenance]] und [[arch/ARCH-57-impermanence-storage.md|ARCH-57-impermanence-storage]].
- **Player-Referenz (`s740`, Fujitsu Futro S740)**
  Celeron J4105 / Gemini Lake (`intel-legacy`), Betrieb am TV über WLAN (ohne
  dauerhaftes LAN-Kabel), OSMC-Fernbedienung (`2017:1688`), echtes S3
  (`mem_sleep = deep`) mit USB-Wakeup und selbstheilendem WLAN-Reconnect nach
  Suspend oder Verbindungsverlust.
  Siehe [[HOST-PROFILES.md|HOST-PROFILES]], [[adr/ADR-55-core.md|ADR-55-core]] und [[arch/ARCH-50-architecture-blueprint.md|ARCH-50-architecture-blueprint]].
- **Universelles LAN-Hotplug**
  Das Abziehen und spätere Wiederanstecken eines Ethernet-Kabels darf auf keiner
  Maschine im gesamten Repository zu einer dauerhaft toten Netzwerkverbindung
  führen.
  Siehe [[audit/2026-12/f2-firewall-option-semantik-2026-12-01.md|f2-firewall-option-semantik-2026-12-01]],
  [[adr/ADR-52-security.md|ADR-52-security]] und [[anchors/defense-in-depth.md|defense-in-depth]].

### 2.3 Betrieb & Wartbarkeit

- **Einheitliches Deployment:** Alle Hosts werden reproduzierbar über eine einzige
  App (`nix run .#deploy -- <host> [switch|test|boot]`) mit `medinix` +
  `--use-remote-sudo` ausgerollt (kein `root`-SSH, kein `--impure`).
  Siehe [[RUNBOOK.md|RUNBOOK]], [[ADMIN-HANDOFF.md|ADMIN-HANDOFF]],
  [[audit/2026-12/q958-deployment-workflow-2026-12-01.md|q958-deployment-workflow-2026-12-01]] und [[adr/ADR-0002-nixos-grundfunktionen.md|ADR-0002-nixos-grundfunktionen]].
- **Einfache SSH-Key-Rotation:** Alle SSH-Public-Keys liegen zentral an einer
  einzigen Stelle (`mediNix-hosts/cluster.nix`), sodass eine Rotation ohne
  Dateiduplikate über einen einzigen Deploy-Durchlauf erfolgt.
  Siehe [[anchors/ssot-principle.md|ssot-principle]], [[anchors/dry.md|dry]] und [[adr/ADR-52-security.md|ADR-52-security]].
- **Deklarativer Secret-Bedarf:** Jeder Host meldet über sein aktiviertes
  Rollen-/Dienst-Set automatisch, welche versiegelten `.cred`-Dateien er benötigt
  (`medinix.secrets.required`).
  Siehe [[adr/ADR-52-security.md|ADR-52-security]] und [[anchors/design-by-contract.md|design-by-contract]].

---

## 3. Technische Spezifikation — WIE mediNix umgesetzt wird (Pflichtenheft)

### 3.1 Architektur- & Ordnungsrahmen

- **Dezimalrahmen (`ADR-0000`):** Strikte Domänen-Struktur in
  `5-medinix-core/` (`50-foundation` bis `59-guardrails`), maschinenlesbare
  `nixmeta`-Header, eindeutige Port-/UID-/GID-Ableitung.
  Siehe [[adr/ADR-0000-dezimalrahmen-verfassung.md|ADR-0000-dezimalrahmen-verfassung]],
  [[adr/ADR-00-nixmeta-v3-header.md|ADR-00-nixmeta-v3-header]],
  [[adr/ADR-040-gerichtete-abhaengigkeiten.md|ADR-040-gerichtete-abhaengigkeiten]],
  [[arch/ARCH-0000-framework-appendix.md|ARCH-0000-framework-appendix]] und [[CONVENTIONS.md|CONVENTIONS]].
- **GPU-Abstraktion (`502-host.nix` / `gpu.nix`):** Expliziter 5-Wege-Schalter
  (`none`, `intel-legacy`, `intel-modern`, `amd`, `nvidia`), der Treiber, VA-API
  (`LIBVA_DRIVER_NAME`) und Compute-Runtimes deterministisch zur Build-Zeit
  zuweist.
  Siehe [[adr/ADR-0003-architektur-manifest.md|ADR-0003-architektur-manifest]],
  [[adr/ADR-50-foundation.md|ADR-50-foundation]] und [[HOST-PROFILES.md|HOST-PROFILES]].

### 3.2 Netzwerk, Zeit & Verschlüsselung (Fail-Closed)

Anker: [[adr/ADR-52-security.md|ADR-52-security]] (Host-Baseline, Secrets, VPN-Killswitch),
[[adr/ADR-51-access.md|ADR-51-access]] (Ingress, TLS, DNS, OIDC),
[[arch/ARCH-51-dns-and-ingress-strategy.md|ARCH-51-dns-and-ingress-strategy]] (Grey Cloud & Anchor-DNS),
[[arch/ARCH-51-closure-matrix.md|ARCH-51-closure-matrix]], [[arch/ARCH-51-invariant-registry.md|ARCH-51-invariant-registry]] und
[[adr/ADR-0011-uid-routing-vs-netns.md|ADR-0011-uid-routing-vs-netns]].

#### Zeit-Synchronisation (NTS-Only)

- `services.chrony.enable = true` + `enableNTS = true` +
  `authselectmode require` + `ntsdumpdir /var/lib/chrony` + `makestep 1.0 3`.
- Reine NTS-Upstreams (z. B. `ptbtime1..3.ptb.de`, `nts.netnod.se`,
  `time.cloudflare.com`).
- `UseNTP = false` in `[DHCPv4]` und `[DHCPv6]`.

Siehe [[adr/ADR-52-security.md|ADR-52-security]] und [[adr/ADR-50-foundation.md|ADR-50-foundation]].

#### DNS (DoT-Only)

- Auf Hosts ohne lokalen Resolver (`player`/`minimal`): `services.resolved` mit
  striktem `DNSOverTLS = "yes"`, leerem `FallbackDNS` und SNI-gepinnten
  DoT-Upstreams (Quad9 / Cloudflare).
- Auf dem Server (`515-blocky`): Loopback `127.0.0.1` auf Blocky mit
  ausschließlichen `tcp-tls:`-Upstreams.
- `UseDNS = false` und `UseDomains = false` in `[DHCPv4]` und `[DHCPv6]`.
- Kernel-Egress-Sperre in `nftables`:
  `oifname != "lo" meta l4proto { tcp, udp } th dport 53 reject`.

Siehe [[adr/ADR-51-access.md|ADR-51-access]], [[arch/ARCH-51-dns-and-ingress-strategy.md|ARCH-51-dns-and-ingress-strategy]],
[[arch/ARCH-51-access-architecture-model.md|ARCH-51-access-architecture-model]] und [[ingress-security-matrix.md|ingress-security-matrix]].

#### Firewall & LAN-Hotplug

- Ausschließlich `nftables` (`networking.nftables.enable = true`).
- `10-lan-hotplug`: `Type = "ether"`, `Kind = "!*"`,
  `ActivationPolicy = "up"`, `RequiredForOnline = "no"`,
  `ConfigureWithoutCarrier = false`, `IgnoreCarrierLoss = "3s"`,
  `SendRelease = false`, `RouteMetric = 100`.
- PCI-Ethernet-Runtime-PM-Sperre
  (`ATTR{class}=="0x020000"` → `power/control="on"`) sowie explizite
  DHCPv4/v6-Freigabe vor Subnetz-Filtern in `526-zonen.nix`.

Siehe [[adr/ADR-52-security.md|ADR-52-security]], [[audit/2026-12/f2-firewall-option-semantik-2026-12-01.md|f2-firewall-option-semantik-2026-12-01]],
[[adr/ADR-50-foundation.md|ADR-50-foundation]] und [[anchors/defensive-programming.md|defensive-programming]].

### 3.3 Ingress, Identity, VPN & Secrets

- **Ingress (`51-access`):** Caddy als einzige WAN-Tür, Backends nur auf
  `127.0.0.1`, ACME via DNS-01, Grey-Cloud-Prinzip, Anchor-DNS (`wan`/`lan`),
  Pocket ID als OIDC-IdP und `oauth2-proxy` für Forward-Auth.
  Siehe [[adr/ADR-51-access.md|ADR-51-access]], [[adr/ADR-56-exposition.md|ADR-56-exposition]],
  [[arch/ARCH-51-access-architecture-model.md|ARCH-51-access-architecture-model]],
  [[arch/ARCH-51-dns-and-ingress-strategy.md|ARCH-51-dns-and-ingress-strategy]] und [[ingress-security-matrix.md|ingress-security-matrix]].
- **VPN (`52-security`):** WireGuard mit UID-basiertem `nftables`-Routing und
  Killswitch.
  Siehe [[adr/ADR-52-security.md|ADR-52-security]], [[adr/ADR-0011-uid-routing-vs-netns.md|ADR-0011-uid-routing-vs-netns]] und
  [[anchors/bulkhead.md|bulkhead]].
- **Secrets (`521-creds.nix`):** Ausschließlich `systemd-creds`
  (`LoadCredentialEncrypted`), keine Klartext-Dateien auf persistentem Storage,
  dynamisches Bedarfs-Manifest `medinix.secrets.required`.
  Siehe [[adr/ADR-52-security.md|ADR-52-security]], [[adr/ADR-50-foundation.md|ADR-50-foundation]] und [[anchors/design-by-contract.md|design-by-contract]].
- **SSH:** `PermitRootLogin = "no"`, `PasswordAuthentication = false`,
  `KbdInteractiveAuthentication = false`; für headless LUKS-Unlock auf dem
  Server `initrd-ssh` auf Port `2222` mit separatem Host-Key.
  Siehe [[adr/ADR-52-security.md|ADR-52-security]] und [[anchors/least-privilege.md|least-privilege]].

### 3.4 Player-Subsystem (`56-player`) & Storage (`57-maintenance`)

- **Player:** LAN-only Wayland-Kiosk (Labwc) in `56-player/560-player-kiosk.nix`;
  App-Module `561-moonlight.nix` (Moonlight-Qt), `562-youtube.nix` (VacuumTube),
  `563-fladder.nix` (Fladder), `564-moonfin.nix` (Moonfin); Modus-Umschalter und
  Gamepad-Tastatur-Mapping liegen in der Kiosk-Basis.
  Selbsttragender Default-User `medinix`, PipeWire-Audio, Fladder-TV-Prefs
  nicht-destruktiv; der Host liefert nur flache Werte (`modes`, `initialMode`,
  `environment`, `remoteDevice`, `toggleKeyCodes`, `moonlight.*`). Kein
  WAN-Eintrag (Gate 519), keine Player-Logik mehr in `55-core`.
  Siehe [[adr/ADR-56-exposition.md|ADR-56-exposition]], [[adr/ADR-55-core.md|ADR-55-core]], [[adr/ADR-50-foundation.md|ADR-50-foundation]] und [[HOST-PROFILES.md|HOST-PROFILES]].
- **Storage:** `ext4`, `smartd -n standby,q` zum Spindown-Erhalt,
  Atomic-Move zwischen NVMe-Cache und HDD-Archiv.
  Siehe [[adr/ADR-57-maintenance.md|ADR-57-maintenance]], [[arch/ARCH-57-impermanence-storage.md|ARCH-57-impermanence-storage]],
  [[adr/ADR-54-processing.md|ADR-54-processing]] und [[anchors/separation-of-concerns.md|separation-of-concerns]].

---

## 4. Strikte Nicht-Ziele & Verbots-Ratsche

> [!CAUTION]
> **Was mediNix NIEMALS enthalten darf.**
> Jeder Eintrag in dieser Tabelle muss **mechanisch** durch NixOS-Eval-Assertions,
> statische Guardrails (`592-architecture-guardrails.nix`),
> `5-medinix-core/50-foundation/banned-ratchet.json` (SSoT), `BANNED_TECHNOLOGIES.md` und Negativ-Eval-Checks erzwungen werden — nicht nur
> durch Dokumentation.
> Siehe [[adr/ADR-59-guardrails.md|ADR-59-guardrails]], [[adr/ADR-0002-nixos-grundfunktionen.md|ADR-0002-nixos-grundfunktionen]],
> [[meta/antipatterns.md|antipatterns]] und [[adr/ADR-040-gerichtete-abhaengigkeiten.md|ADR-040-gerichtete-abhaengigkeiten]].

| Bereich | Strikt verboten (Build-Fail / Ratsche) | Begründung | Doku |
| --- | --- | --- | --- |
| **Zeit** | `systemd-timesyncd`, `ntpd`, `openntpd`, `FallbackNTP`, `pool.ntp.org`, `UseNTP = true`, `chrony` ohne NTS | Veraltet und unauthentifiziert (MITM-anfällig). | [[adr/ADR-52-security.md|ADR-52-security]] |
| **DNS** | Klartext-DNS (Port 53 nach außen), `DNSOverTLS = "opportunistic"` / `"no"`, nicht-leeres `FallbackDNS`, `UseDNS = true` | Verhindert stilles Downgrade auf unverschlüsseltes DNS. | [[arch/ARCH-51-dns-and-ingress-strategy.md|ARCH-51-dns-and-ingress-strategy]] · [[ingress-security-matrix.md|ingress-security-matrix]] |
| **Firewall** | Legacy-`iptables`, rohe `iptables`-Skripte | Ersetzt durch deklaratives `nftables`. | [[adr/ADR-52-security.md|ADR-52-security]] · [[adr/ADR-50-foundation.md|ADR-50-foundation]] |
| **Scheduler** | `cron`, `anacron`, `fcron`, `crontab` | Ersetzt durch `systemd.timers`. | [[adr/ADR-0002-nixos-grundfunktionen.md|ADR-0002-nixos-grundfunktionen]] |
| **Container** | `docker`, `podman`, `oci-containers`, `docker-compose` | Zero-Container-Prinzip; native NixOS-Module. | [[adr/ADR-0002-nixos-grundfunktionen.md|ADR-0002-nixos-grundfunktionen]] · [[adr/ADR-50-foundation.md|ADR-50-foundation]] |
| **Secrets** | `agenix`, `sops-nix`, `sops`, Klartext-`passwordFile`/`tokenFile` | Einheitlicher `systemd-creds`-Standard. | [[adr/ADR-52-security.md|ADR-52-security]] |
| **VPN / Netz** | `netns` / `PrivateNetwork` für VPN, `maroka-chan`, `tailscale` | Kein imperativer Namespace-Ballast, kein Drittanbieter-Mesh. | [[adr/ADR-0011-uid-routing-vs-netns.md|ADR-0011-uid-routing-vs-netns]] · [[adr/ADR-52-security.md|ADR-52-security]] |
| **Storage** | `hd-idle`, `zfs` im Core, `mergerfs` als Core-Default | `mergerfs` weckt alle HDDs; `zfs` ist Overkill; `smartd` schützt Spindown. | [[adr/ADR-57-maintenance.md|ADR-57-maintenance]] · [[arch/ARCH-57-impermanence-storage.md|ARCH-57-impermanence-storage]] |
| **Ingress / Auth** | `nginx`, `traefik`, `authelia` im Core | Konsolidiert auf Caddy + Pocket ID + `oauth2-proxy`. | [[adr/ADR-51-access.md|ADR-51-access]] · [[adr/ADR-56-exposition.md|ADR-56-exposition]] |
| **SSH** | `PermitRootLogin = "yes"` / `"prohibit-password"`, Passwort-Login | Striktes Least-Privilege (`medinix` + `sudo`). | [[adr/ADR-52-security.md|ADR-52-security]] · [[anchors/least-privilege.md|least-privilege]] |
| **Core-Hygiene** | `m7c5.de`, `/home/moritz`, `q958`, `s740`, `path:$PWD`, gerätespezifische Treiber-Quirks in `50..58` | Öffentliches `mediNix-core` bleibt anonym und hardware-unabhängig. | [[adr/ADR-0003-architektur-manifest.md|ADR-0003-architektur-manifest]] · [[CONVENTIONS.md|CONVENTIONS]] |
| **Betriebs-Regel** | Remote-/SSH-/Ping-Zugriffe durch KI-Agenten auf den produktiven Q958 (`GEMINI.md §10`) | Harte Sicherheitsgrenze für den Produktiv-Server. | [[AGENT-READINESS.md|AGENT-READINESS]] · [[RUNBOOK.md|RUNBOOK]] |

---

## 5. Qualitäts- & Abnahmekriterien (Poka-Yoke / CI-Gates)

Ein Commit gilt erst als abnahmefähig, wenn alle folgenden Gates grün sind
([[ACCEPTANCE-TESTS.md|ACCEPTANCE-TESTS]], [[anchors/poka-yoke.md|poka-yoke]], [[anchors/testing-pyramid.md|testing-pyramid]],
[[adr/ADR-0002-nixos-grundfunktionen.md|ADR-0002-nixos-grundfunktionen]], [[adr/ADR-040-gerichtete-abhaengigkeiten.md|ADR-040-gerichtete-abhaengigkeiten]]):

1. **Zero-Side-Effect-Gate (`mediNix-zero-side-effects`)**
   Struktureller Vergleich gegen nacktes NixOS plus
   `options.*.files`-Provenance-Prüfung (0 Dateien aus `5-medinix-core` bei
   `role = "none"`).
   Siehe [[ACCEPTANCE-TESTS.md|ACCEPTANCE-TESTS]], [[HOST-PROFILES.md|HOST-PROFILES]] und [[adr/ADR-0003-architektur-manifest.md|ADR-0003-architektur-manifest]].
2. **Architektur- & Hygiene-Gate (`decimal-framework` + `592-architecture-guardrails`)**
   Keine verbotenen Tokens, keine Host-Leaks in `50..58`, valide `nixmeta`-Header.
   Siehe [[adr/ADR-0000-dezimalrahmen-verfassung.md|ADR-0000-dezimalrahmen-verfassung]],
   [[adr/ADR-00-nixmeta-v3-header.md|ADR-00-nixmeta-v3-header]], [[adr/ADR-59-guardrails.md|ADR-59-guardrails]] und
   [[audit/2026-12/thinkcentre-m710q-wissens-audit-2026-12-01.md|thinkcentre-m710q-wissens-audit-2026-12-01]].
3. **Negativ-Eval-Gates (`mediNix-negative-*`)**
   Automatisierter Beweis im Flake-Check, dass `timesyncd`, `chrony` ohne NTS,
   Klartext-DNS, `DNSOverTLS = "opportunistic"` sowie verbotene Technologien
   (`docker`, `cron`, `tailscale`, `hd-idle`, `PermitRootLogin = "yes"`) hart an
   den Assertions abbrechen.
   Siehe [[adr/ADR-59-guardrails.md|ADR-59-guardrails]], [[adr/ADR-52-security.md|ADR-52-security]] und
   [[audit/2026-12/f2-firewall-option-semantik-2026-12-01.md|f2-firewall-option-semantik-2026-12-01]].
4. **Doppel-Repo-Build-Gate**
   `bash tools/verify.sh` grün in `mediNix-core` **und** grüne
   `toplevel`-Builds für `q958` und `s740` in `mediNix-hosts`.
   Siehe [[RUNBOOK.md|RUNBOOK]], [[NAVIGATION.md|NAVIGATION]] und [[HOST-PROFILES.md|HOST-PROFILES]].
5. **Live-Abnahme-Gate (Hardware)**
   Nachweis auf dem Zielsystem (`chronyc -N authdata` mit NTS,
   `resolvectl status` mit `+DNSOverTLS`, Port-53-Egress-Reject,
   LAN-Hotplug-Wiederanlauf, auf S740 zusätzlich WLAN-Reconnect und S3-Wakeup
   per Fernbedienung).
   Siehe [[ACCEPTANCE-TESTS.md|ACCEPTANCE-TESTS]], [[RUNBOOK.md|RUNBOOK]],
   [[audit/2026-12/q958-deployment-workflow-2026-12-01.md|q958-deployment-workflow-2026-12-01]] und [[AUDIT-LEDGER.md|AUDIT-LEDGER]].

---

## 6. Explizite Abgrenzung: Spätere Ausbaustufe (Phase 3)

> [!NOTE]
> Bewusst **nicht** Teil der laufenden Grundhärtung, sondern als sauberer
> nächster Meilenstein geparkt. Siehe [[meta/ROADMAP.md|ROADMAP]] und
> [[concepts/autonomer-installer-usb.md|autonomer-installer-usb]].

- Autonomer USB-Installer (generisches ISO-Modul in `mediNix-core`,
  `disko.nix`, PCI-ID-GPU-Erkennung zur Installationszeit, pre-baked Closures
  aus `mediNix-hosts`).
  Siehe [[concepts/autonomer-installer-usb.md|autonomer-installer-usb]], [[meta/ROADMAP.md|ROADMAP]] und [[arch/ARCH-57-impermanence-storage.md|ARCH-57-impermanence-storage]].
- OpenSSH Host-CA (`@cert-authority`) gegen `known_hosts`-Warnungen bei
  Neuinstallationen.
  Siehe [[adr/ADR-52-security.md|ADR-52-security]] und [[anchors/design-by-contract.md|design-by-contract]].
- Versiegelung von `wireless.env` auf dem S740 über `.cred` +
  `tmpfs`-Oneshot sowie `apps.seed-secrets` (aufbauend auf
  `send-to-host/secrets.sh`).
  Siehe [[adr/ADR-52-security.md|ADR-52-security]], [[adr/ADR-57-maintenance.md|ADR-57-maintenance]] und [[arch/ARCH-57-impermanence-storage.md|ARCH-57-impermanence-storage]].

---

## 7. Querverweise — Dokumentkarte

### Einstieg & Regeln

[[INDEX.md|INDEX]] · [[NAVIGATION.md|NAVIGATION]] · [[CONVENTIONS.md|CONVENTIONS]] · [[ONBOARDING.md|ONBOARDING]] ·
[[AGENT-READINESS.md|AGENT-READINESS]] · [[TERMINOLOGY.md|TERMINOLOGY]] · [[NIXOS-ANCHORS.md|NIXOS-ANCHORS]] ·
[[ACCEPTANCE-TESTS.md|ACCEPTANCE-TESTS]] · [[AUDIT-LEDGER.md|AUDIT-LEDGER]] · [[RUNBOOK.md|RUNBOOK]] ·
[[ADMIN-HANDOFF.md|ADMIN-HANDOFF]] · [[MODULE-PAGES.md|MODULE-PAGES]] · [[HOST-PROFILES.md|HOST-PROFILES]] ·
[[ingress-security-matrix.md|ingress-security-matrix]] · [[UPSTREAM-SOURCES.md|UPSTREAM-SOURCES]] · [[MCP-SETUP.md|MCP-SETUP]]

### Architecture Decision Records (ADR)

[[adr/ADR-0000-dezimalrahmen-verfassung.md|ADR-0000-dezimalrahmen-verfassung]] · [[adr/ADR-0001-source-repository-registry.md|ADR-0001-source-repository-registry]] ·
[[adr/ADR-0002-nixos-grundfunktionen.md|ADR-0002-nixos-grundfunktionen]] · [[adr/ADR-0003-architektur-manifest.md|ADR-0003-architektur-manifest]] ·
[[adr/ADR-00-nixmeta-v3-header.md|ADR-00-nixmeta-v3-header]] · [[adr/ADR-0010-api-vs-filesystem.md|ADR-0010-api-vs-filesystem]] ·
[[adr/ADR-0011-uid-routing-vs-netns.md|ADR-0011-uid-routing-vs-netns]] · [[adr/ADR-019-community-flakes-benchmark.md|ADR-019-community-flakes-benchmark]] ·
[[adr/ADR-040-gerichtete-abhaengigkeiten.md|ADR-040-gerichtete-abhaengigkeiten]] · [[adr/ADR-50-foundation.md|ADR-50-foundation]] · [[adr/ADR-51-access.md|ADR-51-access]] ·
[[adr/ADR-52-security.md|ADR-52-security]] · [[adr/ADR-53-ingestion.md|ADR-53-ingestion]] · [[adr/ADR-54-processing.md|ADR-54-processing]] ·
[[adr/ADR-55-core.md|ADR-55-core]] · [[adr/ADR-56-exposition.md|ADR-56-exposition]] · [[adr/ADR-57-maintenance.md|ADR-57-maintenance]] ·
[[adr/ADR-58-observability.md|ADR-58-observability]] · [[adr/ADR-59-guardrails.md|ADR-59-guardrails]]

### Architektur, Konzepte & Meta

[[arch/ARCH-0000-framework-appendix.md|ARCH-0000-framework-appendix]] · [[arch/ARCH-50-architecture-blueprint.md|ARCH-50-architecture-blueprint]] ·
[[arch/ARCH-51-closure-matrix.md|ARCH-51-closure-matrix]] · [[arch/ARCH-51-dns-and-ingress-strategy.md|ARCH-51-dns-and-ingress-strategy]] ·
[[arch/ARCH-51-access-architecture-model.md|ARCH-51-access-architecture-model]] · [[arch/ARCH-51-invariant-registry.md|ARCH-51-invariant-registry]] ·
[[arch/ARCH-57-impermanence-storage.md|ARCH-57-impermanence-storage]] · [[concepts/autonomer-installer-usb.md|autonomer-installer-usb]] ·
[[meta/ROADMAP.md|ROADMAP]] · [[meta/antipatterns.md|antipatterns]] · [[meta/KNOWLEDGE-JOURNEY.md|KNOWLEDGE-JOURNEY]] ·
[[meta/LEGACY-REPO-HARVEST.md|LEGACY-REPO-HARVEST]] · [[meta/nixmap-coverage.md|nixmap-coverage]]

### Audits (2026-12)

[[audit/2026-12/f2-firewall-option-semantik-2026-12-01.md|f2-firewall-option-semantik-2026-12-01]] ·
[[audit/2026-12/thinkcentre-m710q-wissens-audit-2026-12-01.md|thinkcentre-m710q-wissens-audit-2026-12-01]] ·
[[audit/2026-12/q958-deployment-workflow-2026-12-01.md|q958-deployment-workflow-2026-12-01]]

### Architektur- & Denk-Anker

[[anchors/poka-yoke.md|poka-yoke]] · [[anchors/least-privilege.md|least-privilege]] · [[anchors/defense-in-depth.md|defense-in-depth]] ·
[[anchors/ssot-principle.md|ssot-principle]] · [[anchors/dry.md|dry]] · [[anchors/yagni.md|yagni]] · [[anchors/separation-of-concerns.md|separation-of-concerns]] ·
[[anchors/design-by-contract.md|design-by-contract]] · [[anchors/deep-modules.md|deep-modules]] · [[anchors/bulkhead.md|bulkhead]] ·
[[anchors/defensive-programming.md|defensive-programming]] · [[anchors/testing-pyramid.md|testing-pyramid]] · [[anchors/twelve-factor-app.md|twelve-factor-app]] ·
[[anchors/docs-as-code.md|docs-as-code]] · [[anchors/iso-25010.md|iso-25010]] · [[anchors/site-reliability-engineering.md|site-reliability-engineering]] ·
[[anchors/chestertons-fence.md|chestertons-fence]] · [[anchors/mece.md|mece]] · [[anchors/pdca.md|pdca]] · [[anchors/mikado-method.md|mikado-method]] ·
[[anchors/strangler-fig.md|strangler-fig]] · [[anchors/unix-philosophy.md|unix-philosophy]] · [[anchors/gof-factory-method-pattern.md|gof-factory-method-pattern]] ·
[[anchors/gof-strategy-pattern.md|gof-strategy-pattern]] · [[anchors/gof-template-method-pattern.md|gof-template-method-pattern]] ·
[[anchors/adr-according-to-nygard.md|adr-according-to-nygard]] · [[anchors/madr.md|madr]] · [[anchors/andon.md|andon]] · [[anchors/genchi-genbutsu.md|genchi-genbutsu]] ·
[[anchors/diataxis-framework.md|diataxis-framework]]

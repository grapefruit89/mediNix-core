# mediNix-core — SCRATCHBOARD (zentrales schwarzes Brett)

> **Rolle:** Zentraler Einstieg für Projektziel, aktuellen Stand, offene Arbeit,
> Sicherheit und Grenzen. **Kein Ersatz** für die technischen Verträge, ADRs oder
> den Aufgaben-SSoT.
>
> **Pflicht-Reihenfolge für Agenten:** [AGENTS.md](AGENTS.md) → dieses Board →
> verlinkte Verträge/Spezifikationen → TODO-/Roadmap-Dokumente → Quellcode.
> Stand: 2026-12-21.

## 1. Projektziel

**mediNix-core** ist das zentrale, generische NixOS-Plattformmodul für Hosts im
mediNix-Verbund: Host-Baseline, deklarative Dienste (Ingress, Security, Medien,
Acquisition, Maintenance, Observability), Architektur- und Sicherheits-Assertions
sowie das generische Netzwerkverhalten (Hotplug, Failover, Recovery).

- **Core-Verantwortung:** Hardwareunabhängige Logik, Fail-Closed-Assertions,
  Vertragstests, Dienste/Units/Ports über den Dezimalrahmen, wiederverwendbare
  Sicherheits- und Betriebsregeln.
- **Nicht Core-Verantwortung:** Host-spezifische Hardware-/Standortparameter
  (Host-Dateien im externen Hosts-Repo), Zugangsdaten/Secrets, Host-Deployments
  und Remote-Eingriffe, physische Hardwaretests.
- **Leitprinzipien:** generisch statt host-spezifisch, systemd-first, Zero Docker,
  fail-closed, keine Inline-Secrets, keine parallelen Netzwerk- oder
  Recovery-Architekturen ohne belegten Bedarf.

## 2. Aktueller Zustand

### Verifiziert (Core)

- **Caddy-/Manifest-Umbau (Phase 2, 2026-12-21):** `5-medinix-core/50-foundation/registry.json`
  ist entfernt; jedes Dienstmodul deklariert seine Identität selbst in
  `medinix.manifest.<name>` (`num`, `unitName`, `transport`, `stateMode`,
  `realization`, `hardeningProfile`, Routing-/Auth-Felder). Caddy (`511`) kennt
  keine Dienstnamen mehr und rendert ausschließlich aus dem Manifest;
  `lib/framework.nix` leitet Identitäten (`port`, `uid`, `ip`, `stateDir`,
  `udsPath`) über `deriveIdentity`/`deriveService`/`deriveServices` ab.
  UDS-Dienste (u. a. Pocket ID, Navidrome, oauth2-proxy, ntfy) und die
  Arr-Factory deklarieren ihre Transportdaten selbst. Der Löschtest
  `checks.mediNix-negative-delete-jellyfin` belegt: Ohne
  `5-medinix-core/55-core/551-jellyfin.nix` verschwinden Manifest-Eintrag und
  Jellyfin aus dem gerenderten Caddyfile. Gates/Tools (`graph`, `nixmeta`,
  `systemd_hygiene`, `hostctl`, `medinix-cli`) und Doku/Karten sind auf die
  Manifest-SSOT umgestellt.
- **Netzwerkverfügbarkeit (Vertrag v3, 2026-12-16):** `5-medinix-core/50-foundation/500-host-baseline.nix`
  liefert generisches `systemd-networkd`-Hotplug (`Type=ether`/`Kind=!*` für LAN,
  `Type=wlan` für WLAN, keine festen Interface-Namen), Ethernet-Priorität für IPv4
  (Metrik 100) **und IPv6-RA** (Metrik 100) vor WLAN-Fallback (600), explizite
  statische LAN-Default-Route mit Metrik 100, `SendRelease=false` auf beiden
  DHCP-Pfaden, `DNSDefaultRoute=false`/`UseDNS=false`, DHCP-Allowlist-Erhalt,
  udev-Erkennung über `DEVTYPE=wlan` mit Power-Save aus/Link-Up, Resume-Hook und
  eine einzige gestufte Recovery (`networkd-dispatcher` +
  `medinix-wlan-recovery.service` + 30-s-Sicherheitsnetz-Timer als begründete
  Rueckfallebene; Stufen 1/2/3 nach 0/45/90 s, Backoff bis max. 600 s,
  Zwischenzustands-Grace 45 s fuer haengendes SCANNING/ASSOCIATING, Start/Neustart
  des Supplicant-Dienstes, Auth-Fehler-Vorrang vor Eskalation und Ruecksetzung
  des Eskalationszaehlers nach supprimierter Diagnose, Preflight-Diagnosen ohne
  Secret-Ausgabe).
- **Health-/Routing-Schicht im bestehenden Recovery-Dienst (2026-12-17, nicht
  deployt):** Keine neuen Daemons/Timer/Capabilities; Capability-Set bleibt
  `CAP_NET_ADMIN CAP_DAC_OVERRIDE`. Passive echte Kernel-Routen-Reconciliation
  (`ip -4/-6 route show`, Metrik 100/600, `networkctl reconfigure` mit
  `ip route`-Fallback), IPv4/IPv6 getrennt, interfacegebundene TCP-Probes per
  `curl --interface` auf je zwei unabhaengige konfigurierbare Ziele
  (`health.upstreamTargetsV4/V6`), Gateway-Neighbor-Check (`ip neigh get`),
  getrennte DNS-Diagnose (`getent`, beeinflusst nie Pfadgesundheit), kein
  ICMP/`CAP_NET_RAW`; Failover erst nach `failThreshold=2` Fehlproben mit
  gesundem Alternativpfad, Failback nach `successThreshold=2` Erfolgen,
  Cooldown `cooldownSec=120` gegen Flapping, letzter Pfad wird nie entfernt;
  temporaere Demotion als hoehere Default-Metrik (`DEMOTE_METRIC=1600`) mit
  Rueckfall auf erwartete Metrik (neue Route vor Entfernen der Temp-Route);
  Ereignissteuerung bleibt primaer, der 30-s-Sweep prueft Health/Routing/DNS
  jetzt in jedem Tick als Sicherheitsnetz.
- **Netzwerk-Vertragstests:** `tools/tests/wlan-recovery-contract.sh` prüft
  generierte Artefakte, Assertions, positive/negative Konfigurationen, statische
  LAN-Route, IPv4-/IPv6-Metriken, DNS-/DHCP-Optionen, Preflight-Diagnosen, Backoff,
  Reconnect, Zwischenzustands-Eskalation, Auth-Fehler-/Suppressionsregressionen,
  Rescue-/USB-Pfade, Secret-Leak-Schutz, statische Generic-Regeln sowie
  Health-/Routing-Vertrag (zwei unabhaengige TCP-Ziele je IP-Familie,
  Interface-Bindung, kein ICMP/`CAP_NET_RAW`, Gateway-/Upstream-Trennung,
  DNS-Separation, Metrik-/Routen-Reconciliation, Failover/Failback-Hysterese,
  Cooldown und Schutz des letzten Pfads). Stand:
  **120 PASS / 0 FAIL** (2026-12-17).
- **Fault-Injection/Fuzzing:** `tools/tests/network-fault-fuzz.py` fuehrt
  deterministische Szenarien gegen die tatsaechlich generierten Skripte aus
  (stateful Mock-Sysfs/wpa/systemd/DHCP/DNS/Routing mit getrennten IPv4-/IPv6-
  Routen; keine echte Netzwerkmanipulation, lauffaehig mit `--jobs`).
  Lauf 2026-12-17: Basis-Seed `20261216`, **500 Szenarien**, **500 PASS / 0 FAIL**
  (inklusive aller zuvor 64 reproduzierbar fehlschlagenden Seeds);
  `tools/tests/network-fuzz-failures.json` enthaelt keinen offenen Fehler-Seed
  mehr.
- **Assertions:** positive Standardkonfiguration, explizite Ausnahme
  `wlanRecovery.enable = false`, Host ohne WLAN-Konfiguration (z.B. Q958) sowie
  negative Fälle für NetworkManager, iwd, `useDHCP`, falsche Metriken,
  Allowlist-Überschreibung, feste Interface-Namen, deaktiviertes `systemd-networkd`,
  deaktivierte WLAN-Autoerkennung sowie Health-Fehlkonfigurationen (nur ein
  IPv4-Ziel, doppelte IPv6-Ziele, leerer DNS-Diagnosename).
- **Statische Architekturprüfung:** `5-medinix-core/59-guardrails/592-architecture-guardrails.nix`
  erzwingt Hardware-/Netzwerk-Agnostik der Core-Dateien (keine MAC-/USB-/IP-/
  Interface-Hardcodes) und schützt Host-Beispiele vor eigenen Netzwerk-Hacks;
  der Vertragstest prüft zusätzlich generierte Netzwerkartefakte und genau eine
  Recovery-Dienst-/Timer-Definition.
- **Verifikationsleiter:** `bash tools/verify.sh --full` umfasst alle Repo-Gates,
  `scratchboard`, `network-contract` und Flake-Checks; Stand **31/31 PASS**
  (2026-12-21, nach Caddy-/Manifest-Umbau; für die bewusste Registry-Löschung
  mit `ALLOW_DELETION=1` ausgeführt).
- **Unverändert übernommen:** bestehende Recovery-Architektur, systemd-networkd,
  wpa_supplicant, udev, networkd-dispatcher; keine neue Parallelarchitektur.

### Deployment-Abnahme (2026-12-17)

- **Core-Stand:** `673b24d2f0cd41f1fc3530ead715697a13df92f4`
  (`feat(network): sticky v3 health routing and failover safety net`) ist auf
  `origin/main` gepusht. Stand nach der Health-/Routing-/Vertrag-v3-Reparatur:
  `verify.sh --full` **29/29 PASS**; Vertragstest **120 PASS / 0 FAIL**;
  Fuzzer **500/500 PASS** (Seed `20261216`); Host-Builds mit aktualisiertem
  Hosts-Lock ohne Override **PASS**.
  Der Arbeitsbaum enthält zusätzlich weiterhin fremde/parallele Änderungen
  außerhalb dieses Netzwerk-Scopes (u.a. 51-/52-/53-Domänen sowie
  Pocket-ID-/CVE-/Banned-Ratchet-Anpassungen), die nicht überschrieben und
  nicht in den Netzwerk-Commit aufgenommen wurden.
- **Hosts-Lock:** `Nobara-PC: /home/moritz/repos/mediNix-hosts/flake.lock`
  steht auf `rev 673b24d2f0cd41f1fc3530ead715697a13df92f4`, `narHash`
  `sha256-XRWHTswrJ3k+ttE74lPwYM8ny2oAdLWJIhhKCfW/SwQ=`, `revCount 1042`
  (`ref refs/heads/main`, `url file:///home/moritz/repos/mediNix-core`).
  Der Lock ist im Hosts-Repo-Commit `e8e21d6`
  (`chore(lock): update mediNix-core to 673b24d`) auf `origin/main` gepusht.
  S740- und Q958-Builds erfolgten gegen diesen Lock ohne Override.
- **S740:** signierter `hostctl`-Deploy **PASS** (2026-12-17, Deadman
  bestätigt/entschärft); aktive Generation
  `/nix/store/250n1n0vw4zim9x6l2vj94fqfqpd801c-nixos-system-s740-27.05.20261129.e713fda`;
  vorherige Generation
  `/nix/store/61ak5abvngmyj55q467bga827v5dg5g2-nixos-system-s740-27.05.20261129.e713fda`
  bleibt als Rollback-Fallback; `stage-b`. Baseline nach Deploy: `eno1` mit
  Default-Route metric 100, `wlan0` mit Default-Route metric 600, IPv6-Default
  über `eno1` metric 100; Internet über `eno1` und `wlan0` je HTTP 200;
  `systemd-networkd`, `networkd-dispatcher`, `wpa_supplicant` und
  `medinix-wlan-recovery.timer` aktiv; keine failed Units (`wpa_cli` als
  `medinix` ohne Root-Recht nicht lesbar, Dienststatus `active/running`).
- **Q958:** signierter `hostctl`-Deploy **PASS** (2026-12-17, Deadman
  bestätigt/entschärft); aktive Generation
  `/nix/store/89rfp1z4xmrxc5qnhjfxsln3cr3vb4jc-nixos-system-q958-27.05.20261129.e713fda`;
  vorherige Generation
  `/nix/store/6lxk5jpxlmzw5kpackg2ik5p7ll580zi-nixos-system-q958-27.05.20261129.e713fda`
  bleibt als Rollback-Fallback; `stage-b`; kein WLAN-Fehlerbetrieb.
  Baseline nach Deploy: `eno1` `192.168.2.73/24`, statische Default-Route
  metric 100; Internet HTTP 200; keine failed Units.
- **Deployt (Vertrag v3 + Health/Routing, 2026-12-17):** Beide Hosts laufen auf
  den neuen Generationen; die physischen Abnahmetests auf S740 stehen noch aus
  (Abschnitt 3).

### Runtime-Abnahme (reale Geräte, Stand 2026-12-17; physische Tests der Vorversion 2026-12-16)

| Host | Test | Status | Nachweis / Grenze |
|---|---|---|---|
| S740 | Deployment-Baseline neue Generation (2026-12-17) | PASS | Zielgeneration aktiv, `stage-b`, `eno1` metric 100, `wlan0` metric 600, IPv6-Default `eno1` metric 100, Internet über beide Interfaces HTTP 200, keine failed Units |
| Q958 | Deployment-Baseline neue Generation (2026-12-17) | PASS | Zielgeneration aktiv, `stage-b`, `eno1` `192.168.2.73/24` statische Route metric 100, Internet HTTP 200, keine failed Units |
| S740 | Link-Down/Up-Recovery (nicht physisch) | PASS | Live-Recovery 2,51 s; Stufe 1/2 |
| S740 | Ethernet-Failover und Rückkehr (Link-Ebene) | PASS | Failover 32 ms; Rückkehr 7,5 s inkl. externem DHCP |
| S740 | USB-Stufe-3-Treiber-Unbind/Bind | PASS | 6,65 s; **kein** physischer USB-Hotplug |
| S740 | Realer Beacon-Loss/Reconnect | PASS | automatische Recovery ohne Handeingriff; schwaches Funksignal |
| S740 | Suspend/Resume | PASS | RTC-Wake, WLAN selbstständig nach ca. 64 s wieder `COMPLETED` |
| S740 | Reboot | PASS | neue Boot-ID, beide Links/IPs/Routen, Timer aktiv, keine failed Units |
| S740 | Ethernet-Kabel physisch entfernt (Test A) | PASS | Carrier-Verlust 21:40:32.361; WLAN-only-Route + Gateway/Internet 21:40:33.637 (+1,276 s); danach Schwachsignal-WLAN-Drop 21:40:42, selbstständige Wiederverbindung 21:42:04/05 |
| S740 | Ethernet-Kabel physisch eingesteckt (Test B) | PASS | Carrier 21:44:30.872; `eno1`-DHCP/Default-Route Metric 100 + Internet 21:44:34.715 (+3,843 s); `wlan0` blieb Metric 600 |
| S740 | Stabilität nach Rückkehr (Test C) | PASS | 21:45:38 und 21:48:14 beide Routen, Dienste/Sandbox OK, keine failed Units, kein Recovery-Zustand |
| S740 | Physisches WLAN-USB-Stick ziehen/stecken/erneut verbinden | **OPEN** | kein physischer Zugriff; Treiber-Bind ist kein Ersatz |
| Q958 | Statisches Netzwerk, kein WLAN-Fehlerbetrieb | PASS | `eno1` UP `192.168.2.73/24`, statische Route, DNS/Internet, Timer aktiv, Dienst `Result=success`, `wpa_supplicant` inaktiv, keine failed Units |
| Q958 | Physisches Ethernet-Kabel ziehen/stecken | **OPEN** | statischer Host ohne WLAN-Fallback; physischer Test noch offen |
| Q958 | Reboot | **OPEN** | nicht real durchgeführt (kein privilegierter Remote-Reboot-Weg) |
| Q958 | Suspend/Resume | **OPEN** | nicht real durchgeführt (S3 vorhanden, Root-/Konsolenzugriff nötig) |
| Q958 | WLAN-USB-Hotplug | **N/A** | keine WLAN-Hardware |
| S740 | Health-/Failover-/Failback mit echten TCP-/Gateway-/DNS-Zielen | **OPEN** | Deploy 2026-12-17 erfolgt; physischer Test mit realen Zielen noch offen (simuliert: Fuzzer 500/500, Vertragstest 120/120) |

**Nur geplant/ungetestet:** S740 WLAN-USB-Stick physisch, S740 Health-/Failover-
Abnahme mit realen Zielen, Q958-Reboot/Resume, Q958 physisches Ethernet-Kabel,
die in Abschnitt 3/4 genannten Sicherheits- und Deployment-Restpunkte.

## 3. Offene Arbeiten

> **Core-Aufgaben-SSoT:** `docs/archive/todo/tasks.json` (Abruf `medinix`).
> Dieses Board priorisiert und verlinkt; Sicherheits-/Deployment-Aufgaben der
> Hosts haben dort keinen Eintrag und werden hier als eigener Bereich geführt.
> Keine parallele TODO-Datei anlegen.

| Aufgabe | Priorität | Abhängigkeit | Abnahmekriterium |
|---|---|---|---|
| Physische WLAN-USB-Abnahme S740: USB-Stick physisch ziehen/stecken/neu verbinden | Hoch | physischer Zugang | `wlan0` erscheint/verschwindet automatisch; Wiederverbindung, DHCP, `wpa_state=COMPLETED`; keine failed Units; kein manueller Eingriff |
| Physische Vertrag-v3-/Health-Abnahme auf S740 nach Deploy 2026-12-17 | Hoch | physischer Zugang + Durchführung der angekündigten Kabel-/USB-/Reboot-/WLAN-Aktionen; Deploy auf S740/Q958 am 2026-12-17 erfolgt | physische Tests Kabel/Stick/Reboot/WLAN-Abbruch/Stabilität mit Dokumentation von Default-Routen, Metriken 100/600, Interface-Zuständen, wpa_supplicant-Status und Internet; Gateway/Upstream/DNS-Fälle gemäß separatem Go |
| Health-/Failover-/Failback-Verhalten mit realen Netzzielen auf S740 abnehmen | Mittel | separater Deploy-Go und physischer Zugang; im aktuellen Lauf nur simuliert (Fuzzer 500/500, Vertragstest 120/120) | reale Stoerung von Gateway/Upstream/DNS getrennt nachweisen: Failover erst nach 2 Fehlproben, Rueckkehr nach 2 Erfolgen/Cooldown, keine bleibende 1600-Metrik, letzter Pfad unangetastet, keine Failed Units |
| Q958 Reboot und Resume real testen (statisch, ohne WLAN) | Mittel | lokaler Root-/Konsolenzugriff oder Break-glass | nach Reboot/Resume `192.168.2.73/24`, statische Default-Route, Gateway erreichbar, Timer aktiv, kein WLAN-Recovery-Fehler, keine failed Units |
| Q958 physisches Ethernet-Kabel ziehen/stecken testen | Mittel | physischer Zugang; statischer Host ohne WLAN-Fallback | nach Einstecken selbstständig `eno1` UP, `192.168.2.73/24`, statische Route, Gateway erreichbar, keine failed Units |
| Q958 Legacy-Baum `/etc/nixos` inventarisieren und bereinigen | Hoch | lesende Inventur (inkl. `access/`, Break-glass-Bezug) ohne Secret-Ausgabe; Backup-Entscheidung | Inventarbericht; Backup root-only; Entfernung oder root-only Stilllegung; Q958-Netzwerk/Deploy weiter gesund |
| Signatur-Replay-Bewertung (Herkunft/Integrität ≠ Aktualität) | Mittel | Prüfung des vorhandenen `medinix-confirm-deploy`/Bestätigungswegs | dokumentierte Entscheidung, ob bestehende Kontrollen reichen; keine neue Anti-Replay-Infrastruktur ohne Bedarf |
| Weitere Core-Aufgaben | — | siehe `docs/archive/todo/tasks.json` | dortige Abnahmekriterien |

## 4. Sicherheit

### Bereits umgesetzt (Core / verifiziert)

- Fail-Closed-Netzwerk-Assertions und Vertragstests (siehe Abschnitt 2).
- Architektur-Guardrails gegen Docker/Podman/Containers, Netns, SQLite auf
  Cold-Tier, unsichere VPN-/Credential-Muster und host-spezifische Hardcodes.
- Keine Inline-Secrets; Credentials über systemd-Credentials/Secrets-Dateien;
  Recovery prüft Secret-Dateien nur auf Lesbarkeit und gibt keine Inhalte aus.
- Health-Probes bleiben innerhalb des bestehenden Capability-Sets
  (`CAP_NET_ADMIN`, `CAP_DAC_OVERRIDE`); keine `CAP_NET_RAW`-/ICMP-Pfade, keine
  neuen Daemons oder Timer, keine Firewall-/SSH-/Docker-/Caddy-Änderungen.
- Banned-Technologies-Ratsche als eine SSoT-JSON; Secret-Scan im Verify-Gate.

### Offene Sicherheits- und Deployment-Arbeiten (nicht in diesem Auftrag umsetzen)

- **Zentrale Build-Autorität auf dem Nobara Build-PC:** einzige Entwicklungs-,
  Build- und Freigabeinstanz; Hosts nur Laufzeit-/Deployment-Ziele.
- **Signierte Deployment-Artefakte:** Build-PC signiert Systempfade; Hosts prüfen
  vor Aktivierung; für Q958/S740 aktiv (`signedDeploy`, `s740-deploy-1`,
  `q958-deploy-1`); Hosts-Lock auf Core-Commit
  `673b24d2f0cd41f1fc3530ead715697a13df92f4` festgeschrieben (Hosts-Commit
  `e8e21d6`).
- **Einschränkung lokaler Host-Konfigurationsänderungen:** S740 und Q958 sind
  Stufe B (`stage-b`); Q958-Legacy-`/etc/nixos` bleibt bis zur Inventur offen.
- **sudo-/Deployment-Lockdown:** auf S740 und Q958 aktiv (nur drei Deploy-Wrapper,
  `trusted-users = [root]`, `require-sigs = true`, `max-jobs = 0`, kein Root-SSH).
- **Break-Glass- und Recovery-Konzept:** Deadman-Rollback und signierter
  Build-PC-Rückweg aktiv; Q958 hat root-only Break-glass-Hash; auf S740 ist der
  verwaiste Root-Hash deaktiviert (Hosts-Repo-Commit `f0e0b99`, mit Hosts-Commit
  `e8e21d6` am 2026-12-17 auf S740/Q958 deployt).
- **Q958 Legacy-`/etc/nixos`:** Altbestand untersuchen (inkl. `access/` und
  möglicher Break-glass-Daten), erst nach Inventur und Backup entscheiden.
- **S740 parallele Hosts-Änderung:** Commit `f0e0b99` (Root-Break-glass-Hash-
  Cleanup) war Bestandteil des am 2026-12-17 über Hosts-Commit `e8e21d6`
  deployten Stands; aktive Generation `250n1n0v…`.
- **Bekannte Grenzen von Signatur und Replay:** Signatur belegt Herkunft und
  Integrität, nicht Aktualität; alte signierte Generationen können je nach
  Ablage erneut aktivierbar sein; vollständiger Root-/Konsolenzugriff umgeht
  lokale Schutzmechanismen.

### Status externer Host-Arbeiten (Stand 2026-12-17, vor Bearbeitung neu prüfen)

- Q958: Signed-Deploy/Lockdown Stufe B live bestätigt; TPM2-versiegelter
  Deploy-Schlüssel im Hosts-Repo (`70742fb`); aktive Generation
  `89rfp1z4xmrxc5qnhjfxsln3cr3vb4jc-nixos-system-q958-27.05.20261129.e713fda`
  (vorherige `6lxk5jpx…` als Fallback); Hosts-Commit `e8e21d6` deployt.
- S740: Signed-Deploy/Lockdown Stufe B live (`stage-b`, Generation
  `250n1n0vw4zim9x6l2vj94fqfqpd801c-nixos-system-s740-27.05.20261129.e713fda`;
  vorherige `61ak5abvngmyj55q467bga827v5dg5g2…` als Fallback); Hosts-Commit
  `e8e21d6` inklusive `f0e0b99` deployt; physische Abnahme offen.

### Audits/Entscheidungen ausstehend

- Signatur-Replay-Bewertung (Abschnitt 3).
- Q958-`/etc/nixos`-Inventar und Bereinigung.
- Keine SSH-, sudo-, Firewall-, Docker-, Caddy-, Host-Passwort- oder
  Signaturschlüssel-Änderungen ohne separaten Auftrag und ausdrückliche Freigabe.

## 5. Entscheidungen und Grenzen

**Ein Agent darf im Rahmen seines Auftrags eigenständig bearbeiten:**

- Core-Nix-Module, Assertions, Vertragstests, Verify-Werkzeuge und zugehörige
  Dokumentation im Repository, solange bestehende funktionierende Lösungen
  wiederverwendet und lokale Prüfungen ausgeführt werden.
- Scratchboard pflegen (Erledigtes markieren, neue Befunde mit Beleg verlinken).
- Lokale Builds/Checks ohne Remote-Zugriff.

**Ausdrückliche vorherige Freigabe („Go“) benötigt:**

- Jede Host-Mutation: Deployment, `switch`/`safe-switch`, SSH-/Remote-Befehle,
  Reboot, Suspend, Host-Konfiguration.
- Änderungen an SSH, sudo-Rechten, Firewall, Docker, Caddy, Host-Passwörtern,
  Break-glass, Signaturschlüsseln oder Deployment-Vertrauensgrenzen.
- Aufnahme eines neuen Netzwerkmanagers (NetworkManager/iwd), einer zweiten
  Recovery-Implementierung oder neuer Watchdogs/Timer ohne belegten Defekt.
- Commits/Pushes außerhalb des ausdrücklich erteilten Umfangs; Secrets in
  Repository- oder Agentendateien sind immer verboten.

**Außerhalb eines Netzwerk-Auftrags liegen insbesondere:** physische Hardwaretests,
Q958-Reboot/Resume, Sicherheits-/Deployment-Umsetzung und alle Änderungen an
Host-Konfigurationen.

## 6. Dokumentationsnavigation

| Thema | Maßgeblicher Ort |
|---|---|
| Arbeitsregeln, Verifikationsleiter, Grenzen | [AGENTS.md](AGENTS.md) |
| Netzwerkvertrag Core (Hotplug, Failover, Recovery) | [5-medinix-core/50-foundation/500-host-baseline.nix](5-medinix-core/50-foundation/500-host-baseline.nix) |
| Netzwerk-Vertragstests | [tools/tests/wlan-recovery-contract.sh](tools/tests/wlan-recovery-contract.sh) |
| Lokale Verifikationsleiter | [tools/verify.sh](tools/verify.sh) |
| Netzwerkbeobachtung/Budgetprobe | [tools/tests/network-budget-check.sh](tools/tests/network-budget-check.sh) |
| Architektur-Guardrails | [5-medinix-core/59-guardrails/592-architecture-guardrails.nix](5-medinix-core/59-guardrails/592-architecture-guardrails.nix) |
| Architektur-Verfassung/ADRs | [docs/adr/ADR-0000-dezimalrahmen-verfassung.md](docs/adr/ADR-0000-dezimalrahmen-verfassung.md), [docs/adr/README.md](docs/adr/README.md) |
| Core-Aufgaben (SSoT) | [docs/archive/todo/tasks.json](docs/archive/todo/tasks.json) |
| Roadmap (nur Meilensteine) | [docs/meta/ROADMAP.md](docs/meta/ROADMAP.md) |
| Append-only Befundlog (Ideen/Befunde, R0) | [docs/meta/SCRATCHBOARD.md](docs/meta/SCRATCHBOARD.md) |
| Dokumentationseinstieg | [docs/INDEX.md](docs/INDEX.md), [docs/NAVIGATION.md](docs/NAVIGATION.md), [map.md](map.md) |
| Betrieb/Runbook und Abnahmematrix | [docs/RUNBOOK.md](docs/RUNBOOK.md), [docs/ACCEPTANCE-TESTS.md](docs/ACCEPTANCE-TESTS.md) |

## 7. Pflegevertrag

- Jeder Agent, der eine relevante Aufgabe abschließt oder einen neuen offenen
  Punkt entdeckt, aktualisiert **dieses** Board.
- Erledigte Punkte werden als erledigt markiert (nicht künstlich offen halten);
  neue Punkte nennen konkrete Aufgabe, Priorität, Abhängigkeit und Abnahme.
- Keine unbelegten PASS-Aussagen und keine vollständigen technischen Berichte
  hierher kopieren: auf die maßgeblichen Verträge, Tests und Detailpläne verlinken.
- Keine konkurrierenden TODO-/Roadmap-Systeme anlegen; `docs/archive/todo/tasks.json`
  bleibt der Aufgaben-SSoT, `docs/meta/ROADMAP.md` bleibt die Roadmap.
- Dieses Board steht in der Einstiegsreihenfolge **vor** TODO-Liste und Roadmap.

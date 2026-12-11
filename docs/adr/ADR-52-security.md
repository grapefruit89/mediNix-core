---
id: "ADR-52"
title: "Security: Host-Baseline, Secrets und VPN-Killswitch"
domain: 52
status: active
complexity: 3
last_reviewed: 2026-12-11
links:
  adr: ADR-0000, ADR-0011, ADR-5043, ADR-5050
supersedes: [ADR-520, ADR-521, ADR-526]
---

# ADR-52: Security: Host-Baseline, Secrets und VPN-Killswitch

> **Dekaden-ADR.** Diese Datei buendelt alle Entscheidungen der Dekade 52
> (`5-medinix-core/52-security/`). Die frueheren Einzel-ADRs sind als Abschnitte
> erhalten; ihre IDs bleiben ueber explizite Anker (`#adr-<nummer>`) auffindbar.
> Inhaltlich unveraendert — nur eine Gliederungsebene tiefer eingeordnet.

## Inhalt

- [ADR-520 — Host-Security-Baseline: nftables, SSH-Policy, PrivEsc-Audit](#adr-520)
- [ADR-521 — Secret-Management: systemd-creds statt sops](#adr-521)
- [ADR-526 — VPN-Killswitch: Policy-Routing statt Netns](#adr-526)

---

<a id="adr-520"></a>
## ADR-520 — Host-Security-Baseline: nftables, SSH-Policy, PrivEsc-Audit

### Kontext
Die Host-Sicherheits-Architektur (`52-security`, Organ 520) schützt das Basissystem vor unbefugter Privilegienerweiterung, Netzwerk-Eindringlingen und Fehlkonfigurationen. In der Historie gab es Tendenzen zu Sicherheitsillusionen („Security through Obscurity“ durch Verlegen des SSH-Ports auf High-Ports wie 53844 oder manuelle Ad-hoc `iptables`-Befehle). Diese ADR definiert die verbindliche, evidenzbasierte Baseline.

### Entscheidung

#### 1. PrivEsc-Härtung & Deklaratives Rechtemodell (**`least-privilege`**)
- **Kein sudo-Drift:** `security.sudo.enable` ist explizit deklariert; administrative Benutzer gehören ausschließlich über versionierte `extraGroups = [ "wheel" ]` zur Admin-Gruppe.
- **Minimale Pakete:** Keine Debug-, Trace- oder Compiler-Toolchains im globalen `environment.systemPackages` auf dem Produktionssystem.
- **Service-Isolation:** Alle Dienste erben standardmäßig `ProtectSystem = strict`, `NoNewPrivileges = true` und `PrivateTmp = true`.

#### 2. Native nftables Firewall ohne iptables-Altlasten (**`defense-in-depth`**)
- **Genau ein Paketfilter-Eigentümer: die Zonen-Tabelle `526-zonen.nix`.**
  `networking.firewall.enable` ist **ausgeschlossen** — `526:227` bricht den
  Build, sobald beide aktiv sind (zwei INPUT-Ketten mit eigener Policy; die
  ACCEPTs der einen würden von der anderen verworfen). Direkte
  `iptables`-Shell-Aufrufe bleiben verboten (Poka-Yoke-Ratsche).
  *Korrektur 2026-12-01:* Hier stand ursprünglich „ausschließliche Nutzung von
  `networking.firewall`". Das wurde durch 526 abgelöst; das ADR hinkte hinterher.
  Befund: `SCRATCHBOARD` `S-119`.
- **Default DROP:** Die INPUT-Kette hat `policy drop`; nur explizit deklarierte
  Ports und Quellen werden geöffnet.
- **Kernel-naher Schutz (L4 statt L7):**
  - **GeoIP-Filterung — BESCHLOSSEN, NICHT IMPLEMENTIERT** (`D-27-01` steht auf
    `decided`). Stand 2026-12-01: `rg 'geoip|maxmind|geolite' --glob '*.nix'`
    liefert **0 Treffer**. Der Entwurf: eigene, nicht deklarierte
    nftables-Tabelle mit Präfix-Sets, Entscheidung im Kernel
    (`prerouting priority -150`, `ct state new`), Datenaufbereitung im
    Userspace. Befund: `SCRATCHBOARD` `S-114`.
    **Bis zur Umsetzung ist dieser Absatz kein Nachweis für GeoIP-Schutz.**
  - **SYN-Flood & Port-80 Rate-Limiting:** L4-Ratenbegrenzung via nftables
    `meter flood-http` auf Port 80 (D-27-03). **Aktivierungsbedingung:**
    `medinix.hostIntegration.nftables = "managed"`. Bei `external` existiert die
    Regel **nicht**, obwohl `rateLimitPort80` auf `true` steht — der Guard
    `520:177` prüft die Eigentümerschaft, nicht die Option. Befund: F2.
  - **Port 443 ist nicht aus technischen Gründen ungedrosselt.** Die frühere
    Begründung („sonst leidet Medien-Streaming") ist **widerlegt**: ein Limit
    auf `ct state NEW` zählt nur Verbindungsaufbauten und berührt einen
    laufenden Stream nicht. Ein 443-Limit ist möglich; offen ist allein die
    Schwelle, nicht die Machbarkeit. Befund: `SCRATCHBOARD` `S-115`.

#### 3. Kanonische SSH-Port-Policy & Anti-Lockout (**`poka-yoke`**, **`fail-closed`**)
- **Kanonischer Port 22:** Der primäre OpenSSH-Daemon lauscht verbindlich auf Port 22. Das Verlegen auf High-Ports ist verboten (Build-Assertion `assertion = cfg.port == 22`). Obscurity schützt nicht vor Port-Scannern, bricht aber Standard-Tooling.
- **Anti-Lockout Rescue-Daemon (Port 2222):** Ein sekundärer, isolierter Notfall-Daemon (Dropbear / Stage-2) läuft auf Port 2222 als Out-of-Band-Rettungspfad.
- **Echte Härtung:**
  - PasswordAuthentication deaktiviert, rein Key-basierte Authentifizierung.
  - LAN- und VPN-Restriktion via `Match Address`.
- **Post-Quantum-Schlüsselaustausch (PQC / HNDL-Schutz):**
  - Empfehlung von `mlkem768x25519-sha256` (ab OpenSSH 9.9 verfügbar, ab 10.0 Standard), um aufgezeichneten Datenverkehr vor retrospektiver Entschlüsselung („Harvest Now, Decrypt Later“) zu schützen.

### Konsequenzen
- **Transparenz:** Einheitliche Portbelegung über alle Firewalls und Assertions hinweg (`ports: [22, 2222]`).
- **Resilienz:** Kein Aussperren bei SSH-Ausfall dank unabhängigem Rescue-Port.
- **Performance:** Kernel-nahes Verwerfen von Angriffs-Traffic ohne User-Space-Overhead.

---

<a id="adr-521"></a>
## ADR-521 — Secret-Management: systemd-creds statt sops

### Status: active
### Date: 2026-08-11
### Source: Claude-Index (gold_final.json, 520-security), Grok "sops --> systemd creds"

### Context
User runs a single-server homelab (Unraid + NixOS). All credentials are rotatable
(API keys, DB passwords). sops-nix was evaluated but rejected: the encryption
overhead and key-management complexity do not fit a single-node setup where
secrets are already rotatable and the threat model is "family uses it, no prod
data".

### Decision
Use native **systemd credentials** (`LoadCredential=`, `SetCredential=`) instead
of sops-nix. Secrets live in `/etc/nixos/credentials/` (mode 600, owned by root),
passed to services via `systemd.services.<name>.serviceConfig.LoadCredential`.
No external KMS, no GPG/age keyring.

> [!CAUTION]
> **ANWEISUNG FÜR HERMES / AGENTEN:**
> `sops-nix` ist in diesem Projekt **STRIKT VERBOTEN**. Versuche niemals, `sops-nix` Module oder Pakete in die Konfiguration einzubauen. 
> Das finale Zielbild für Secrets in `mediNix-core` ist die Nutzung von **Systemd Credentials, die kryptografisch durch ein physisches TPM (Trusted Platform Module) gesichert sind**. Sämtliche Implementierungen müssen auf `LoadCredential` basieren.

### Consequences
- ✅ No sops binary, no age/GPG key management
- ✅ systemd-native, fits ADR-5000 (no docker/legacy tech)
- ✅ Credentials isolated per-service, not world-readable
- ✅ TPM-Hardware-Absicherung (Zukünftiges Ausbauziel)

### Gold-Standard (from chat)
> "Mo's constraints mean sops-nix doesn't really fit his use case—since all
> credentials are rotatable and he's working with a single node."
> → systemd-credentials is the idiomatic NixOS-native choice.

### HNDL-Risiko und systemd-creds
`.cred`-Dateien sind hardwaregebunden (TPM2 + Host-Key), aber nicht Post-Quantum-kryptografisch abgesichert (PQC). Ein Angreifer, der `.cred`-Dateien heute im Rahmen eines Harvest-Now-Decrypt-Later (HNDL)-Angriffs kopiert, kann sie in 10–20 Jahren entschlüsseln, sobald TPM2-Schlüssel oder asymmetrische Verfahren durch Quantencomputer gebrochen werden.

**Gegenmaßnahmen und Härtung:**
1. **Keine Veröffentlichung:** `.cred`-Dateien dürfen NIEMALS in öffentliche Repositories gelangen (abgesichert via `.gitignore`, private Repos oder lokale Offsite-Backups).
2. **Regelmäßige Rotation:** Alle Secrets und API-Keys mindestens alle 12 Monate rotieren.
3. **Lebensdauer-Begrenzung:** Nutzung von `--not-after=` bei `systemd-creds encrypt` zur automatischen Entwertung veralteter Ciphertexte.

*Quellen:* Chat-1-Block 04 (Entscheidung `D-04-03`) und `blocks/04-credentials-systemd-creds.json`.

### Nachtrag (2026-11): Secret-Contract & Sealed Credentials Härtung

Gemäß der Konsolidierung aus `docs/concepts/secrets-systemd.md`:
1. **Übergabe-Contract (`LoadCredentialEncrypted`):**
   - mediNix-Dienste laden versiegelte Secrets ausschließlich via `LoadCredentialEncrypted = [ "<key-name>:${cfg.secrets.<name>}" ];`.
   - Der Pfad im Dateisystem ist deterministisch `/run/credentials/<unit-name>/<key-name>` (`0400`, owned by service UID).
   - Kein Klartext-Speichern im Nix-Store (`/nix/store` ist world-readable!).
2. **Trennung von Verantwortung:**
   - mediNix-core definiert, *welche* Credentials ein Dienst benötigt und wie systemd sie isoliert.
   - Der Host (bzw. Bereitstellungs-Mechanismus) ist dafür verantwortlich, versiegelte `.cred`-Dateien (mittels TPM2 oder Host-Key) abzulegen.

---

---

<a id="adr-526"></a>
## ADR-526 — VPN-Killswitch: Policy-Routing statt Netns

This document captures the architectural evolution and "lessons learned" during the development of the VPN kill-switch, particularly following the major Red-Team audit in August 2026.

### Objective ("Safety Magnet")
A Usenet downloader (SABnzbd) must be strictly bound to a WireGuard VPN (`wg0`).
*   **Fail-Closed:** If the VPN fails, no traffic is allowed to fall back to the regular internet interface (`eth0`).
*   **KISS (Keep It Simple, Stupid):** No third-party dependencies (flakes) and no over-engineered BPF complexity.
*   **Dendritic:** The kill-switch must not hardcode services. Services subscribe to the kill-switch via their UID.

---

### The Evolution: Why reject the alternatives?

#### 1. Network Namespaces (NetNS / The "NixFlix" Approach)
Theoretically the strongest isolation, as the interface only exists within the namespace.
*   **Problem 1 (Dependencies):** In NixOS, there is no native declarative way to build this elegantly without relying on third-party modules (like `github:Maroka-chan/VPN-Confinement`). We refuse to outsource critical security infrastructure to external flakes due to supply-chain and link-rot risks. Building it manually via bash scripts (`ip netns add`) massively violates the KISS principle.
*   **Problem 2 (skuid Loss):** When attempting to combine `netns` with host-side `skuid` routing, a critical networking limitation arises. When a packet leaves a Network Namespace and crosses into the host namespace via a `veth` pair, it loses its original socket UID (appearing as UID 0 / root on the host). This completely breaks any host-side `nftables` rules that try to filter based on the service's UID. While excellent for Torrenting (due to port forwarding needs), it is too complex for outbound-only HTTP traffic.

#### 2. The BPF Monster (`RestrictNetworkInterfaces`)
The previous `mediNix-core` approach used `RestrictNetworkInterfaces` (eBPF), complex RPDB scripts, and UDS socket blocking.
*   **Problem:** Completely over-engineered (300+ lines of code). `RestrictNetworkInterfaces` caused subtle boot race conditions with the WireGuard interface. Too many moving parts that could break silently.

#### 3. Simple "VPN-only" User (Only `meta skuid drop`)
Just a firewall rule dropping packets on `eth0`.
*   **Problem:** Weak, as the kernel might still attempt to route via the main table. No clean local routing policy.

---

### The Final Solution: Hardened Policy Routing (Variant 1)

Following a strict Red-Team audit, we opted for pure-Linux **Policy Routing** (`nftables` + `ip rule`). The central code resides in `52-security/526-vpn-killswitch.nix` and is consumed dendritically by services.

#### The 3 Pillars of the Architecture:

1. **Policy Routing via fwmark:**
   - We use exactly one dedicated routing table (e.g., `table 51820`).
   - `nftables` marks all egress packets originating from subscribed UIDs (e.g., SABnzbd).
   - This routing table contains a permanent blackhole route (`unreachable default metric 100`) and a VPN route (`default dev wg0 metric 10`).

2. **Absolute Fail-Closed Guarantee (No `ExecStop`):**
   - The systemd service configuring the routing table intentionally has **no `ExecStop`**.
   - The blackhole route is written into the kernel during boot and remains there permanently. A crash of the routing service does not result in a leak (Fail-Closed).
   - By using `before = [ "sabnzbd.service" ]`, we guarantee the routes are established before the service can send its first packet.

3. **DNS Isolation without Leaks:**
   - We inject a custom `resolv.conf` into the SABnzbd container using `BindReadOnlyPaths`, pointing exclusively to the VPN provider's DNS server.
   - Because `nftables` marks UDP port 53 for this UID, the DNS query is forcibly routed through the tunnel (or into the blackhole).
   - **Important Guardrail:** The `dnsServers` configuration must explicitly be set (not empty). If it were empty, `resolv.conf` would be empty, causing `glibc` to silently fall back to `127.0.0.1` and bypass the tunnel completely. An assertion enforces `dnsServers != []`.

### Prowlarr Emergency Brake (Warning!)
Prowlarr (the Indexer) must **never** be routed through the VPN, as Usenet/Torrent indexers aggressively block VPN IPs or flood them with CAPTCHAs. Thanks to the dendritic architecture, Prowlarr was simply unsubscribed in `536-prowlarr.nix`.

### Killswitch observability before change (merged from ADR-5260-killswitch-observability)

526 is the enforcement layer. Counters and 583 nft/ss checks exist to *measure* the chain before anyone edits marks or allow-lists.

Do not widen RFC1918/ULA/loopback allows into WAN. Do not treat 583 as a substitute for 526.

### Interface (mitdokumentiert 2026-10-16)

Das WireGuard-Interface selbst ist flake-verwaltet (Modul `52-security/525-vpn-interface.nix`,
Unit `wireguard-<ifName>`): der oeffentliche Schluessel kommt ueber die Option `publicKey`, das
Interface laeuft ohne eigene Konten, die Schluessel liegen im Credential-Store (ADR-521). Dieses
ADR ist damit der **eine** Ort fuer die VPN-Architektur - Modul 525 verweist hierher, statt ein
eigenes (fast identisches) ADR zu fuehren.

### Nachtrag (2026-11): Dual-Layer VPN Confinement & nftables Policy-Routing

Gemäß der Konsolidierung aus `docs/concepts/vpn-killswitch.md`:
1. **Dual-Layer Confinement:**
   - Layer 1 (Enforcement): `526-vpn-killswitch.nix` markiert Pakete der VPN-UIDs via nftables (`meta skuid 5410 mark set 0x5410`) und routet sie strikt über die VPN-Routing-Table (Table 5410).
   - Layer 2 (Hard Drop / Killswitch): Pakete mit dieser UID, die versuchen das Standard-Gateway oder Ethernet-Interfaces zu verlassen, werden verworfen (`drop`).
2. **Klarstellung zu BPF / NetNS:**
   - Die ursprüngliche historische Ablehnung („BPF-Monster") von 2026-08 bezog sich auf komplexe Custom-eBPF-Filterprogramme. Mit modernem `systemd` und `nftables` ist der UID-basierte nftables-Ansatz der kanonische Standard. Network Namespaces (`netns`) bleiben verboten, da sie Dateisystem- und IPC-Isolation künstlich erschweren.

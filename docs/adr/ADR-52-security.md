---
id: "ADR-52"
title: "Security: Host-Baseline, Secrets und VPN-Killswitch"
domain: 52
status: active
complexity: 3
last_reviewed: 2026-12-22
links:
  adr: ADR-0000, ADR-0011, ADR-50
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
## ADR-521 — Secret-Management: systemd-creds sealed-only (verbindlich)

### Status: active — binding decision
### Date: 2026-08-11 · Last decision review: 2026-12-22
### Source: Claude-Index (gold_final.json, 520-security), Grok "sops --> systemd creds", Voll-Audit + LLM-Konsultation 2026-12-22

### Context
User runs two independent NixOS hosts (server/player) without cluster,
Kubernetes or container orchestration; `mediNix-core` is host-agnostic and
receives site/secret material from the host repository. Secrets must not live
in Git, the Nix store, installer media or long-lived plaintext environment
files. All credentials are rotatable. `sops-nix` was rejected as anti-pattern
A-08 because its Git-ciphertext distribution model, age/GPG keyring and
activation layer add complexity without a matching requirement.

### Decision
Use native **systemd credentials sealed-only** (`systemd-creds` +
`LoadCredentialEncrypted`). This is the only canonical secret path for
`mediNix-core`:

- **Sealing on the target host:** `systemd-creds encrypt --name=<credential-id>`
  on the host that will decrypt; store blobs under
  `/var/lib/medinix/secrets/` (`*.encrypted`, `*.cred`) or
  `/etc/credstore.encrypted/`. `--name` must match the credential ID in
  `LoadCredentialEncrypted = [ "<id>:path" ]`.
- **Key binding:** Standard is `--with-key=host+tpm2` on hosts with TPM2; host
  key alone only where TPM2 is intentionally unavailable. The default `auto`
  of `hostctl` (see audit F-05) is not an explicit acceptance criterion. PCR
  policy is a deliberate operational choice; without `--tpm2-pcrs=` systemd
  binds to no PCR.
- **Consumption:** Services receive credentials via `LoadCredentialEncrypted`
  and read `%d`/`$CREDENTIALS_DIRECTORY`. No secrets in Nix values, unit
  `Environment=`, shell `argv`, `SetCredential`, `SetCredentialEncrypted`, or
  plaintext environment files.
- **Fail-closed contract:** `5-medinix-core/52-security/521-creds.nix` checks
  sealed paths, rejects media-root placement, forbids `SetCredential*` and
  legacy `tokenFile`/`passwordFile`, and enforces the API-key consumer matrix;
  negative tests live in `flake.nix`. `lib/creds.nix` is the path validator.
- **Host vs. core:** `mediNix-core` defines *which* credential a unit needs and
  how it is isolated; the host repository and sealing tooling own the blob.
- **Residual limits (accepted, tracked):** root/compromised unit can read
  decrypted memory; blobs are host-bound (TPM2 reset/board swap/host-key loss
  requires recovery escrow and re-sealing); systemd credential budget is about
  1 MB per unit; rotation and restore tests remain operational duties.
- **App-managed copies:** applications that persist credentials in their own
  DB/config (`config.xml`, SQLite, player tokens) are a documented residual
  exception (`5-medinix-core/52-security/README.md` §2.2). Their state dirs
  must be restricted, backed up encrypted, and rotated together with the
  canonical sealed blob.
- **Open hardening backlog:** Audit-Lücken F-01–F-05 (lanMesh-Mount,
  EnvironmentFiles, Speedport-Fallback, s740-WLAN-Slot, explizite
  `hostctl`-Key-Bindung) sind im Arbeitsbaum geschlossen. Offen bleiben die
  Betriebs-/Architekturgrenzen F-06 (Recovery-/Restore-Test extern) und F-07
  (App-DB-/Config-Kopien) gemäß
  `docs/audit/2026-12/credential-audit-2026-12-22.md`. Sie sind kein Grund,
  das Verfahren zu wechseln.

> [!CAUTION]
> **ANWEISUNG FÜR HERMES / AGENTEN:**
> `sops-nix` und `agenix` sind in diesem Projekt **STRIKT VERBOTEN**
> (Anti-Pattern A-08). Das finale Zielbild für Secrets in `mediNix-core` ist
> **Systemd Credentials, kryptografisch durch TPM2 und Host-Schlüssel
> gesichert, geladen ausschließlich über `LoadCredentialEncrypted`**.
> Keine neuen Secret-Blobs in Git, keine `SetCredential*`-Umgehungen.

### Consequences
- ✅ No sops binary, no age/GPG key management, no Ciphertext in Git/Store.
- ✅ systemd-native, fits ADR-5000 (no docker/legacy tech) and the
  host-agnostic core boundary.
- ✅ Credentials are isolated per service and only decrypted into the unit's
  credential mount when it starts.
- ✅ TPM2 + host-key binding is implemented via the sealing workflow; remaining
  work is explicitness (binding/PCR) and recovery, not a new technology.
- ⚠️ Host-bound blobs require recovery escrow outside the host; see F-06.
- ⚠️ App-DB copies and environment-file exceptions remain until hardened.

### LLM-Konsultation und endgültige Entscheidung (2026-12-22)
Vier unabhängige Modelle wurden im Debug-Browser mit dem Audit-Ergebnis
befragt (ChatGPT, DeepSeek, Gemini, Claude). **4/4 votierten für
`systemd-creds` sealed-only**; alle sahen die Restpunkte als Härtungs- und
Betriebsaufgaben, nicht als Technologiewechsel. Kernbedingungen:
Recovery außerhalb des Hosts testen, unversiegelte EnvironmentFiles und
Speedport-Fallback schließen, App-Kopien als Restgrenze isolieren, PCR-/Boot-
Policy bewusst festlegen, Rotation und 1-MB-Limit beachten.
Chat-Belege: ChatGPT `https://chatgpt.com/c/6b2a5a3b-2684-83eb-a89c-27a896abd597`,
DeepSeek `https://chat.deepseek.com/a/chat/s/8273715c-4d4d-4170-83a3-0765bb2791c8`,
Gemini `https://gemini.google.com/app/32b40015a938614a`,
Claude `https://claude.ai/chat/071bb63f-2c1d-3a01-9c2b-9278d1d0243d`.
Vollständige Auswertung: `docs/audit/2026-12/credential-audit-2026-12-22.md` §5.

**Wiedervorlage nur bei struktureller Architekturänderung:** verschlüsselte
Secret-Dateien in Git werden ausdrücklich erlaubt **und** es entsteht Bedarf an
zentraler/unbeaufsichtigter Verteilung, mehreren Empfängern/Admins oder
deterministischem Re-Keying. Ein weiterer Host oder fehlendes TPM genügt nicht.
Bis dahin ist die Grundsatzdebatte `systemd-creds` vs. `sops-nix`/`agenix`
abgeschlossen und wird nicht erneut aufgerollt.

### Gold-Standard (from chat)
> "Mo's constraints mean sops-nix doesn't really fit his use case—since all
> credentials are rotatable and he's working with a single node."
> → systemd-credentials is the idiomatic NixOS-native choice.

### HNDL-Risiko und systemd-creds
`.cred`/`.encrypted`-Dateien sind bei `host+tpm2` hardwaregebunden (TPM2 +
Host-Key), aber nicht Post-Quantum-kryptografisch abgesichert (PQC). Ein
Angreifer, der die Blobs heute im Rahmen eines Harvest-Now-Decrypt-Later
(HNDL)-Angriffs kopiert, könnte sie später entschlüsseln, sobald die
verwendeten Verfahren gebrochen sind.

**Gegenmaßnahmen und Härtung:**
1. **Keine Veröffentlichung:** Blobs dürfen NIEMALS in öffentliche
   Repositories gelangen.
2. **Regelmäßige Rotation:** Alle Secrets und API-Keys mindestens alle 12
   Monate rotieren.
3. **Lebensdauer-Begrenzung:** `--not-after=` beim Versiegeln prüfen, wo
   operationell tragbar.

*Quellen:* Chat-1-Block 04 (Entscheidung `D-04-03`), `blocks/04-credentials-systemd-creds.json`.

### Nachtrag (2026-12): umgesetzter Contract
Der frühere Ausbauziel-Status ist überholt. Umgesetzt und getestet:
`LoadCredentialEncrypted` für alle Dienst-Credentials, `%d`/`$CREDENTIALS_DIRECTORY`,
sealed-only-Prüfung in `521`/`lib/creds.nix`, Verbot von
`SetCredential`/`SetCredentialEncrypted`, Consumer-Matrix, Negativtests sowie
Dokumentation in `5-medinix-core/52-security/README.md` und
`docs/audit/2026-12/credential-audit-2026-12-22.md`.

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
   - Layer 1 (Enforcement): `526-vpn-killswitch.nix` markiert Pakete der VPN-UIDs via nftables (`meta skuid 5390 mark set 0x5390`) und routet sie strikt über die VPN-Routing-Table (Table 5390).
   - Layer 2 (Hard Drop / Killswitch): Pakete mit dieser UID, die versuchen das Standard-Gateway oder Ethernet-Interfaces zu verlassen, werden verworfen (`drop`).
2. **Klarstellung zu BPF / NetNS:**
   - Die ursprüngliche historische Ablehnung („BPF-Monster") von 2026-08 bezog sich auf komplexe Custom-eBPF-Filterprogramme. Mit modernem `systemd` und `nftables` ist der UID-basierte nftables-Ansatz der kanonische Standard. Network Namespaces (`netns`) bleiben verboten, da sie Dateisystem- und IPC-Isolation künstlich erschweren.

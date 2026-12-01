---
id: ADR-520
title: "Host-Security-Baseline: PrivEsc-Audit, native nftables Firewall & kanonische SSH-Port-Policy"
domain: 52
status: active
complexity: 3
last_reviewed: 2026-11-27
tags:
  - security
  - hardening
  - firewall
  - nftables
  - ssh
  - privesc
anchors:
  - least-privilege
  - defense-in-depth
  - fail-closed
  - poka-yoke
links:
  adr: ADR-0000 (Dezimalrahmen), ADR-0003 (Manifest), ADR-521 (Secrets), ADR-526 (VPN Killswitch)
supersedes: ["ADR-52-ssh-port-policy", "ADR-5200", "ADR-5210"]
---

# ADR-520: Host-Security-Baseline — PrivEsc-Audit, native nftables Firewall & kanonische SSH-Port-Policy

## Kontext
Die Host-Sicherheits-Architektur (`52-security`, Organ 520) schützt das Basissystem vor unbefugter Privilegienerweiterung, Netzwerk-Eindringlingen und Fehlkonfigurationen. In der Historie gab es Tendenzen zu Sicherheitsillusionen („Security through Obscurity“ durch Verlegen des SSH-Ports auf High-Ports wie 53844 oder manuelle Ad-hoc `iptables`-Befehle). Diese ADR definiert die verbindliche, evidenzbasierte Baseline.

## Entscheidung

### 1. PrivEsc-Härtung & Deklaratives Rechtemodell (**`least-privilege`**)
- **Kein sudo-Drift:** `security.sudo.enable` ist explizit deklariert; administrative Benutzer gehören ausschließlich über versionierte `extraGroups = [ "wheel" ]` zur Admin-Gruppe.
- **Minimale Pakete:** Keine Debug-, Trace- oder Compiler-Toolchains im globalen `environment.systemPackages` auf dem Produktionssystem.
- **Service-Isolation:** Alle Dienste erben standardmäßig `ProtectSystem = strict`, `NoNewPrivileges = true` und `PrivateTmp = true`.

### 2. Native nftables Firewall ohne iptables-Altlasten (**`defense-in-depth`**)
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

### 3. Kanonische SSH-Port-Policy & Anti-Lockout (**`poka-yoke`**, **`fail-closed`**)
- **Kanonischer Port 22:** Der primäre OpenSSH-Daemon lauscht verbindlich auf Port 22. Das Verlegen auf High-Ports ist verboten (Build-Assertion `assertion = cfg.port == 22`). Obscurity schützt nicht vor Port-Scannern, bricht aber Standard-Tooling.
- **Anti-Lockout Rescue-Daemon (Port 2222):** Ein sekundärer, isolierter Notfall-Daemon (Dropbear / Stage-2) läuft auf Port 2222 als Out-of-Band-Rettungspfad.
- **Echte Härtung:**
  - PasswordAuthentication deaktiviert, rein Key-basierte Authentifizierung.
  - LAN- und VPN-Restriktion via `Match Address`.
- **Post-Quantum-Schlüsselaustausch (PQC / HNDL-Schutz):**
  - Empfehlung von `mlkem768x25519-sha256` (ab OpenSSH 9.9 verfügbar, ab 10.0 Standard), um aufgezeichneten Datenverkehr vor retrospektiver Entschlüsselung („Harvest Now, Decrypt Later“) zu schützen.

## Konsequenzen
- **Transparenz:** Einheitliche Portbelegung über alle Firewalls und Assertions hinweg (`ports: [22, 2222]`).
- **Resilienz:** Kein Aussperren bei SSH-Ausfall dank unabhängigem Rescue-Port.
- **Performance:** Kernel-nahes Verwerfen von Angriffs-Traffic ohne User-Space-Overhead.

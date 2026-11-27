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
- **Ausschließliche Nutzung von `networking.firewall` mit nftables-Backend:** Direkte `iptables`-Shell-Aufrufe sind im mediNix-Umfeld strikt verboten (Poka-Yoke-Ratsche).
- **Default DROP auf WAN:** Nur explizit im NixOS-Modulbaum deklarierte Ports (`allowedTCPPorts`) werden geöffnet.
- **Kernel-naher Schutz (L4 statt L7):**
  - **GeoIP-Filterung:** Unerwünschter Länder-Traffic wird kernel-nah via nftables GeoIP-Sets verworfen, bevor TCP-Handshakes oder TLS-Parsing Ressourcen binden.
  - **SYN-Flood & Port-80 Rate-Limiting:** L4-Ratenbegrenzung via nftables `meter flood-http` auf Port 80; Port 443 bleibt ungedrosselt für legitimes Medien-Streaming.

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

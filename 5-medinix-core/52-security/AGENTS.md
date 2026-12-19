# LLM Wiki: `52-security`

> **Zweck:** Fundamentale Host-Sicherheit: sealed systemd-Credentials (521), Break-glass-User `media-admin` (520), `medinix.recommended.*`-Vorschläge und optional LUKS+TPM2 (520), WireGuard-Interface mit encrypted Private Key (525), fail-closed VPN-Confinement per skuid-Policy-Routing (526) sowie GeoIP-Allowlist (528). Additive Host-Integration — schreibt nichts bei `hostIntegration.* = external|off`.

**Bekannte Klemmen (an Code und Fremdmessung geprüft):**

- **Das Kernel-Rate-Limit deckt nur Port 80 ab.** `medinix.firewall.rateLimitPort80`
  (`520-core-security.nix:64-68`) rendert genau eine Regel auf `tcp dport 80`
  (`:176-189`) und **zusätzlich** nur bei `hostIntegration.nftables == "managed"`
  (`:177`) — bei `external` ist D-27-03 wirkungslos. Port 443 ist ungedrosselt.
  Grund und offener Prüfauftrag: `docs/meta/SCRATCHBOARD.md` `S-115`.
- **`526` und `ADR-52` §2 widersprechen sich beim Paketfilter-Owner.** `526` verbietet
  `networking.firewall.enable` per Assertion (`526-zonen.nix:226-234`) und baut eine
  eigene `table inet medinix_zonen`; `ADR-52:38-39` nennt `networking.firewall` mit
  nftables-Backend als einzigen Weg. Nicht eigenmächtig auflösen — Befund:
  `SCRATCHBOARD.md` `S-119`.
- **`516` deklariert keine CrowdSec-Whitelist.** LAN- und VPN-Clients sind nicht
  ausgenommen, die Ban-Dauer ist 168 h — ein Selbst-Ban ist damit möglich
  (`516-crowdsec.nix:148-151,161-173`). Befund: `SCRATCHBOARD.md` `S-116`.
- **GeoIP ist als opt-in umgesetzt (`528-geoip.nix`, `S-136`).** `D-27-01`/`ADR-52:41`
  beschreiben die Allowlist; die Tabelle `medinix_geoip` ist fail-open und wird nur bei
  `hostIntegration.nftables == "managed"` aktiv. Live-Aktivierung und `nft`-Beleg stehen
  noch aus (`S-136`).


<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->

> ⚙️ **Maschinell erzeugt** aus den NIXMETA-Headern der Module (`python3 tools/medinix-cli.py meta generate-docs`).
> **Nicht von Hand aendern** — handgepflegt ist nur der Teil **ueber** der Markierung; die Wahrheit steht in den unten verlinkten `.nix`-Dateien (`docs/CONVENTIONS.md` §1).

## Module Map

| ID | Modul-Datei | Status | Komplexitaet | Ports |
|---|---|---|---|---|
| `core-security` | [`520-core-security.nix`](520-core-security.nix) | active | -/5 | - |
| `creds` | [`521-creds.nix`](521-creds.nix) | active | -/5 | - |
| `creds-helper` | [`creds.nix`](creds.nix) | active | -/5 | - |
| `deploy-lockdown` | [`522-deploy-lockdown.nix`](522-deploy-lockdown.nix) | active | -/5 | - |
| `geoip` | [`528-geoip.nix`](528-geoip.nix) | active | -/5 | - |
| `ssh-guard` | [`527-ssh-guard.nix`](527-ssh-guard.nix) | active | -/5 | - |
| `vpn` | [`525-vpn.nix`](525-vpn.nix) | active | -/5 | - |
| `zonen` | [`526-zonen.nix`](526-zonen.nix) | draft | -/5 | - |

## Interne Abhaengigkeiten (Requires)

Die Module in diesem Ordner benoetigen folgende Bibliotheken/Dateien:


## Dependency Graph

```mermaid
graph TD
  core_security["core-security"]
  creds["creds"]
  creds_helper["creds-helper"]
  deploy_lockdown["deploy-lockdown"]
  geoip["geoip"]
  ssh_guard["ssh-guard"]
  vpn["vpn"]
  zonen["zonen"]
```


---
*Maschinell erzeugt durch `python3 tools/medinix-cli.py meta generate-docs` aus den NIXMETA-Headern der oben verlinkten `.nix`-Dateien. Handgepflegt ist nur der Teil ueber der AUTO-GENERATED-Markierung.*

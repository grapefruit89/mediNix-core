# LLM Wiki: `52-security`

> **Zweck:** Fundamentale Host-Sicherheit: sealed systemd-Credentials (521), Break-glass-User `media-admin` (520), `medinix.recommended.*`-Vorschläge und optional LUKS+TPM2 (520), WireGuard-Interface mit encrypted Private Key (525) sowie fail-closed VPN-Confinement per skuid-Policy-Routing (526). Additive Host-Integration — schreibt nichts bei `hostIntegration.* = external|off`.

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
- **Kein GeoIP im Code.** `D-27-01` (`decided`) und `ADR-52:41` beschreiben
  nftables-GeoIP-Sets; im Repo existiert keine Zeile dazu. Befund: `SCRATCHBOARD.md` `S-114`.


<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->

> ⚙️ **Maschinell erzeugt** aus den NIXMETA-Headern der Module (`python3 tools/medinix-cli.py meta generate-docs`).
> **Nicht von Hand aendern** — handgepflegt ist nur der Teil **ueber** der Markierung; die Wahrheit steht in den unten verlinkten `.nix`-Dateien (`docs/CONVENTIONS.md` §1).

## Module Map

| ID | Modul-Datei | Status | Komplexitaet | Ports |
|---|---|---|---|---|
| `520-core-security` | [`520-core-security.nix`](520-core-security.nix) | active | 3/5 | - |
| `521-creds` | [`521-creds.nix`](521-creds.nix) | active | 3/5 | - |
| `525-vpn` | [`525-vpn.nix`](525-vpn.nix) | active | 5/5 | - |
| `526-zonen` | [`526-zonen.nix`](526-zonen.nix) | draft | 3/5 | - |
| `527-ssh-guard` | [`527-ssh-guard.nix`](527-ssh-guard.nix) | active | 3/5 | - |
| `528-geoip` | [`528-geoip.nix`](528-geoip.nix) | active | 3/5 | - |
| `creds` | [`creds.nix`](creds.nix) | active | 1/5 | - |

## Interne Abhaengigkeiten (Requires)

Die Module in diesem Ordner benoetigen folgende Bibliotheken/Dateien:

- [`50-core/500-framework`](../50-core/500-framework.nix)
- [`50-core/502-host`](../50-core/502-host.nix)
- [`50-core/503-policies`](../50-core/503-policies.nix)
- [`52-security/520-core-security`](../52-security/520-core-security.nix)
- [`52-security/525-vpn`](../52-security/525-vpn.nix)
- [`52-security/526-zonen`](../52-security/526-zonen.nix)
- [`52-security/creds`](../52-security/creds.nix)

## Dependency Graph

```mermaid
graph TD
  520_core_security["520-core-security"] --> 500_framework["50-core/500-framework"]
  521_creds["521-creds"] --> creds["52-security/creds"]
  525_vpn["525-vpn"]
  526_zonen["526-zonen"] --> 500_framework["50-core/500-framework"]
  526_zonen["526-zonen"] --> 525_vpn["52-security/525-vpn"]
  527_ssh_guard["527-ssh-guard"] --> 520_core_security["52-security/520-core-security"]
  527_ssh_guard["527-ssh-guard"] --> 526_zonen["52-security/526-zonen"]
  528_geoip["528-geoip"] --> 502_host["50-core/502-host"]
  528_geoip["528-geoip"] --> 503_policies["50-core/503-policies"]
  528_geoip["528-geoip"] --> 526_zonen["52-security/526-zonen"]
  creds["creds"]
```


---
*Maschinell erzeugt durch `python3 tools/medinix-cli.py meta generate-docs` aus den NIXMETA-Headern der oben verlinkten `.nix`-Dateien. Handgepflegt ist nur der Teil ueber der AUTO-GENERATED-Markierung.*

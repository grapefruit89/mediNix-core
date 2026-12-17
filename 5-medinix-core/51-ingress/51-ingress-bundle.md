#BUNDLE-LLM v2
profile=full
root=51-ingress
files=16
included=16
excluded=1
lines=4345
bytes=186124
est_tokens=46535
content_mode=faithful

## MANIFEST
{"path":"AGENTS.md","lang":"markdown","role":"doc","bytes":9533,"lines":191,"tokens":2384,"src":"1-191","bundle":"72-262","inc":1,"title":"LLM Wiki: `51-ingress`"}
{"path":"README.md","lang":"markdown","role":"doc","bytes":24445,"lines":752,"tokens":6112,"src":"1-752","bundle":"267-1018","inc":1,"id":"51-ingress","title":"Ingress & Edge Domain"}
{"path":"_MAP.md","lang":"markdown","role":"map","bytes":8379,"lines":57,"tokens":2095,"src":"1-57","bundle":"1023-1079","inc":1,"title":"_MAP.md — 51-ingress"}
{"path":"510-ingress-SERVICE.md","lang":"markdown","role":"doc","bytes":10172,"lines":208,"tokens":2543,"src":"1-208","bundle":"1084-1291","inc":1,"title":"510 — Attach a service to Caddy, Pocket ID and the landing page"}
{"path":"511-caddy.nix","lang":"nix","role":"mod","status":"active","bytes":25296,"lines":631,"tokens":6324,"src":"1-631","bundle":"1296-1926","inc":1,"id":"caddy","title":"Caddy Chameleon Ingress — Manifest-driven Reverse Proxy (Dual-Mode & Split-Horizon)","provides":["caddy"],"requires":["framework","ingress-access","service-factory"],"uses":["ingress-access.nix"],"used_by":["516-crowdsec.nix","518-landingpage.nix","519-ingress-guardrails.nix"],"not_scanned":["../50-core/500-framework.nix","../50-core/service-factory.nix"],"unresolved":["framework","service-factory"]}
{"path":"512-pocket-id.nix","lang":"nix","role":"mod","status":"active","bytes":10918,"lines":258,"tokens":2730,"src":"1-258","bundle":"1931-2188","inc":1,"id":"pocket-id","title":"Pocket ID — self-hosted OIDC IdP (native systemd)","provides":["pocket-id"],"requires":["ingress-access","framework","service-factory"],"uses":["ingress-access.nix"],"not_scanned":["../50-core/500-framework.nix","../50-core/service-factory.nix"],"unresolved":["framework","service-factory"]}
{"path":"513-ddns.nix","lang":"nix","role":"mod","status":"active","bytes":19172,"lines":507,"tokens":4793,"src":"1-507","bundle":"2193-2699","inc":1,"id":"ddns","title":"Anchor DDNS — wan + lan A, wildcard/apex CNAME to wan (organ of 511)","provides":["ddns"],"requires":["service-factory","ingress-access"],"uses":["ingress-access.nix"],"used_by":["513-router-adapter-speedport.nix"],"not_scanned":["../50-core/500-framework.nix","../50-core/service-factory.nix"],"unresolved":["service-factory"]}
{"path":"513-router-adapter-speedport.nix","lang":"nix","role":"mod","status":"active","bytes":8831,"lines":213,"tokens":2208,"src":"1-213","bundle":"2704-2916","inc":1,"id":"router-adapter-speedport","title":"Speedport Smart 4 — Router-Adapter für 513-ddns","provides":["router-adapter-speedport"],"requires":["ddns"],"uses":["513-ddns.nix"]}
{"path":"514-acme.nix","lang":"nix","role":"mod","status":"active","bytes":5399,"lines":149,"tokens":1350,"src":"1-149","bundle":"2921-3069","inc":1,"id":"acme","title":"Flake-managed ACME (Lego) with Cloudflare DNS-01","provides":["acme"]}
{"path":"515-blocky.nix","lang":"nix","role":"mod","status":"active","bytes":8564,"lines":235,"tokens":2141,"src":"1-235","bundle":"3074-3308","inc":1,"id":"blocky","title":"Blocky — Split-DNS für LAN (ersetzt mDNS/Avahi)","provides":["blocky"],"requires":["framework","service-factory"],"not_scanned":["../50-core/500-framework.nix","../50-core/service-factory.nix"],"unresolved":["framework","service-factory"]}
{"path":"516-crowdsec.nix","lang":"nix","role":"mod","status":"active","bytes":11708,"lines":299,"tokens":2927,"src":"1-299","bundle":"3313-3611","inc":1,"id":"crowdsec","title":"CrowdSec — Edge-IPS (Engine + Firewall-Bouncer)","provides":["crowdsec"],"requires":["framework","ingress-access","service-factory","caddy"],"uses":["511-caddy.nix","ingress-access.nix"],"not_scanned":["../50-core/service-factory.nix"],"unresolved":["framework","service-factory"]}
{"path":"517-oauth2-proxy.nix","lang":"nix","role":"mod","status":"active","bytes":7345,"lines":200,"tokens":1837,"src":"1-200","bundle":"3616-3815","inc":1,"id":"oauth2-proxy","title":"oauth2-proxy — forward-auth bridge to the IdP (ADR-51)","provides":["oauth2-proxy"],"requires":["framework"],"not_scanned":["../50-core/500-framework.nix"],"unresolved":["framework"]}
{"path":"518-landingpage.nix","lang":"nix","role":"mod","status":"active","bytes":5696,"lines":172,"tokens":1424,"src":"1-172","bundle":"3820-3991","inc":1,"id":"landingpage","title":"Family icon page — HTML organ of 511","provides":["landingpage"],"requires":["caddy","ingress-access"],"uses":["511-caddy.nix","ingress-access.nix"]}
{"path":"519-ingress-guardrails.nix","lang":"nix","role":"mod","status":"active","bytes":4792,"lines":110,"tokens":1198,"src":"1-110","bundle":"3996-4105","inc":1,"id":"ingress-guardrails","title":"Ingress guardrails — keep the edge on the mediNix path (advisory, with an escape hatch)","provides":["ingress-guardrails"],"requires":["caddy"],"uses":["511-caddy.nix"]}
{"path":"ingress-access.nix","lang":"nix","role":"lib","status":"active","bytes":3982,"lines":97,"tokens":996,"src":"1-97","bundle":"4110-4206","inc":1,"id":"ingress-access","title":"Ein Produzent fuer die effektive vHost-Exposure (Vhost-Override gewinnt)","provides":["ingress-access","51-ingress/ingress-access"],"used_by":["511-caddy.nix","512-pocket-id.nix","513-ddns.nix","516-crowdsec.nix","518-landingpage.nix"]}
{"path":"ingress-snippet.md","lang":"markdown","role":"doc","bytes":21892,"lines":266,"tokens":5473,"src":"1-266","bundle":"4211-4476","inc":1,"title":"Ingress-Snippets aus der NotebookLM-Wissensbasis"}

## GRAPH
{"from":"511-caddy.nix","relation":"imports","raw":"../50-core/500-framework.nix","resolution":"not_scanned","lines":[30,32]}
{"from":"511-caddy.nix","relation":"imports","raw":"../50-core/service-factory.nix","resolution":"not_scanned","lines":[401]}
{"from":"511-caddy.nix","relation":"imports","raw":"./ingress-access.nix","resolution":"internal","lines":[31],"target":"ingress-access.nix"}
{"from":"511-caddy.nix","relation":"requires","raw":"framework","resolution":"unresolved","lines":[11]}
{"from":"511-caddy.nix","relation":"requires","raw":"ingress-access","resolution":"internal","lines":[11],"target":"ingress-access.nix"}
{"from":"511-caddy.nix","relation":"requires","raw":"service-factory","resolution":"unresolved","lines":[11]}
{"from":"512-pocket-id.nix","relation":"imports","raw":"../50-core/500-framework.nix","resolution":"not_scanned","lines":[53]}
{"from":"512-pocket-id.nix","relation":"imports","raw":"../50-core/service-factory.nix","resolution":"not_scanned","lines":[229]}
{"from":"512-pocket-id.nix","relation":"imports","raw":"./ingress-access.nix","resolution":"internal","lines":[54],"target":"ingress-access.nix"}
{"from":"512-pocket-id.nix","relation":"requires","raw":"framework","resolution":"unresolved","lines":[11]}
{"from":"512-pocket-id.nix","relation":"requires","raw":"ingress-access","resolution":"internal","lines":[11],"target":"ingress-access.nix"}
{"from":"512-pocket-id.nix","relation":"requires","raw":"service-factory","resolution":"unresolved","lines":[11]}
{"from":"513-ddns.nix","relation":"imports","raw":"../50-core/500-framework.nix","resolution":"not_scanned","lines":[31]}
{"from":"513-ddns.nix","relation":"imports","raw":"../50-core/service-factory.nix","resolution":"not_scanned","lines":[354,416]}
{"from":"513-ddns.nix","relation":"imports","raw":"./ingress-access.nix","resolution":"internal","lines":[37],"target":"ingress-access.nix"}
{"from":"513-ddns.nix","relation":"requires","raw":"ingress-access","resolution":"internal","lines":[9],"target":"ingress-access.nix"}
{"from":"513-ddns.nix","relation":"requires","raw":"service-factory","resolution":"unresolved","lines":[9]}
{"from":"513-router-adapter-speedport.nix","relation":"requires","raw":"ddns","resolution":"internal","lines":[4],"target":"513-ddns.nix"}
{"from":"515-blocky.nix","relation":"imports","raw":"../50-core/500-framework.nix","resolution":"not_scanned","lines":[39]}
{"from":"515-blocky.nix","relation":"imports","raw":"../50-core/service-factory.nix","resolution":"not_scanned","lines":[191]}
{"from":"515-blocky.nix","relation":"requires","raw":"framework","resolution":"unresolved","lines":[11]}
{"from":"515-blocky.nix","relation":"requires","raw":"service-factory","resolution":"unresolved","lines":[11]}
{"from":"516-crowdsec.nix","relation":"imports","raw":"../50-core/service-factory.nix","resolution":"not_scanned","lines":[198]}
{"from":"516-crowdsec.nix","relation":"imports","raw":"./ingress-access.nix","resolution":"internal","lines":[41],"target":"ingress-access.nix"}
{"from":"516-crowdsec.nix","relation":"requires","raw":"caddy","resolution":"internal","lines":[11],"target":"511-caddy.nix"}
{"from":"516-crowdsec.nix","relation":"requires","raw":"framework","resolution":"unresolved","lines":[11]}
{"from":"516-crowdsec.nix","relation":"requires","raw":"ingress-access","resolution":"internal","lines":[11],"target":"ingress-access.nix"}
{"from":"516-crowdsec.nix","relation":"requires","raw":"service-factory","resolution":"unresolved","lines":[11]}
{"from":"517-oauth2-proxy.nix","relation":"imports","raw":"../50-core/500-framework.nix","resolution":"not_scanned","lines":[36]}
{"from":"517-oauth2-proxy.nix","relation":"requires","raw":"framework","resolution":"unresolved","lines":[11]}
{"from":"518-landingpage.nix","relation":"imports","raw":"./ingress-access.nix","resolution":"internal","lines":[31],"target":"ingress-access.nix"}
{"from":"518-landingpage.nix","relation":"requires","raw":"caddy","resolution":"internal","lines":[9],"target":"511-caddy.nix"}
{"from":"518-landingpage.nix","relation":"requires","raw":"ingress-access","resolution":"internal","lines":[9],"target":"ingress-access.nix"}
{"from":"519-ingress-guardrails.nix","relation":"requires","raw":"caddy","resolution":"internal","lines":[9],"target":"511-caddy.nix"}

## EXCLUSIONS
{"reason":"bundle","path":"51-ingress-bundle.md","detail":"generated bundle"}

## FILES
@@FILE path="AGENTS.md" lang="markdown" role="doc" status="" lines=191 bytes=9533 src=1-191 bundle=72-262>>
````markdown
# LLM Wiki: `51-ingress`

Agentenorientierte Arbeitskarte. Menschliche Architektur-/Betriebsdoku: [`README.md`](README.md).

Alles **unterhalb der AUTO-GENERATED-Markierung** stammt aus den NIXMETA-Headern
(`python3 tools/medinix-cli.py meta generate-docs`) — **nie** von Hand ändern, sonst
wird `check-docs` rot. Dieser manuelle Teil bleibt erhalten (der Marker-String
darf im Text nicht wörtlich vorkommen, sonst schneidet der Generator dort ab).

**Rolle:** Edge-/Ingress-Domäne — die Zugangsschicht in die Dienste.

**Verantwortung:**
- HTTP(S)-Ingress und Caddy (511)
- Auth-/OIDC-Integration (512)
- DNS/DDNS (513)
- ACME/TLS (514)
- Split-DNS/Blocky ([515-blocky.nix](515-blocky.nix))
- CrowdSec-Bouncer ([516-crowdsec.nix](516-crowdsec.nix))
- OAuth2-Proxy Forward-Auth Gateway ([517-oauth2-proxy.nix](517-oauth2-proxy.nix))
- Landingpage ([518-landingpage.nix](518-landingpage.nix))
- Ingress-Guardrails und Ownership-Konflikte ([519-ingress-guardrails.nix](519-ingress-guardrails.nix))

**Nicht verantwortlich für:**
- Host-Firewall und Host-Security → `52-security`
- Service-Definitionen → jeweiliges Service-Modul
- Media-Daten/Storage → entsprechende Domäne

**Source of truth:**
- Service-/Vhost-Intent → `ingress.vhosts`
- Effektive Zugriffsgruppe + Caddy-Modus → `51-ingress/ingress-access.nix`
  (`accessGroupOf`, `isWan` = `public|stream|idp`, `caddyUnitOf`)
- Runtime-Identitäten → `50-core/500-framework.nix`
- Modulbeziehungen → NIXMETA-Header
- Caddy-Implementierung → `511-caddy.nix`
- Domain: `medinix.domain` ist ein **Alias** von `medinix.host.domain`
  (`50-core/502-host.nix:24`) — eine Quelle, drei Schreibweisen

**Arbeitsregel:**
- Änderungen an Ingress zuerst gegen den bestehenden Contract prüfen.
- Keine zweite Service-/Route-Inventarliste erzeugen.
- Keine Ownership implizit übernehmen.

## Was hier leicht schiefgeht (hart erarbeitet)

- **`accessGroup` hat EINEN Produzenten.** Die Auflösung lebt in
  `51-ingress/ingress-access.nix` (`accessGroupOf cfg n m`: Vhost-Override gewinnt,
  sonst das Manifest) und wird von `511` (Rendering), `513` (DNS), `515` (Blocky)
  und `518` (Tiles) importiert — nicht in 511 selbst. Nie beide Stellen
  pflegen; die Divergenz war ein stiller Auth-Bypass (F1/F2,
  `docs/ingress-security-matrix.md`).
- **`allowUnauthenticated` löst genauso auf** (`nullOr bool`, Vhost gewinnt).
  `null` = Manifest entscheidet, ein explizites `false` **widerruft** eine
  Manifest-Ack. Vorher war es ein ODER — eine geerbte Ack öffnete still
  (Review 2026-10-17, Finding 1).
- **Pocket-ID (512) kann kein forward-auth.** Sie ist OIDC-IdP **ohne**
  forward-auth-Endpoint. `auth.mode = "forward-auth"` nutzt das Modul
  [`517-oauth2-proxy.nix`](517-oauth2-proxy.nix) (Port 5170, ADR-51) als transparentes
  Forward-Auth-Gate vor Pocket-ID.
- **`localBypass` existiert nicht mehr.** Er war nie verdrahtet (0 Leser).
  `.lan` ist **nur** CIDR-gegated (`lanAbort`); WAN-`public` erzwingt `forward_auth`.
- **Split-DNS statt mDNS:** [`515-blocky.nix`](515-blocky.nix) löst `{name}.lan` und `{name}.{domain}`
  im Heimnetz per DNS (Port 53) auf; mDNS (`.local`/Avahi) ist vollständig ausgemustert.
- **`internal` ist mehr als `.lan`:** seit 2026-10-17 rendert `511` zusätzlich
  `{name}.{domain}` mit TLS + `lanAbort` (nur mit `tlsEnabled`) — ohne das ist der
  Passkey-Bootstrap von 512 nicht möglich (Review Finding 14).
- **TLS kommt nicht von Caddy.** `514-acme.nix` holt das Wildcard über
  NixOS-ACME/Lego (Cloudflare DNS-01); Caddy läuft `auto_https off` und liest
  `/var/lib/acme/{acmeHost}/{fullchain,key}.pem`.
- **Caddy-Admin-API nur über Unix-Socket** im RuntimeDirectory (RT-1):
  `admin unix//run/{caddy,caddy-media}/admin.sock` (`511:143-144`) —
  **nicht** `127.0.0.1:2019`.
- **Reihenfolge im `route { }`:** `${stripAuthHeaders}` → `${authBlock}`
  (`forward_auth`) → `${customConfig}` (`511:212-216`). Strip **vor**
  `forward_auth`, sonst sind Client-Header spoofbar
  (`checks.mediNix-ingress-header-strip`).
- **Der Strip gilt für JEDE Route** — er sitzt in `mkServiceBlock`, nicht im
  `authBlock`; sonst sind `.lan`, `stream`, `idp` und `allowUnauthenticated`
  spoofbar. Die Liste muss ein Superset der `copy_headers` sein
  (`checks.mediNix-ingress-header-strip-superset`).
- **`trustedCidrs` muss explizit gesetzt sein** — leer + aktive vhosts = Build-Fehler.
- **516 liest die Caddy-Unit über `ia.caddyUnitOf`** (`caddy.service` bei
  `global`, `caddy-media.service` bei `standalone`) — nie hartkodieren
  (Review Finding 13).
- **`idp` und `stream` sind WAN-offen ohne Ingress-Auth.** `idp` ist per
  Assertion dem IdP selbst vorbehalten; `stream` darf nur, wer es im Manifest
  deklariert — jede Abweichung braucht `medinix.ingress.streamAck = [ … ]`
  (Review Finding 20). `accessGroup` also nicht per Vhost „mal eben" umlegen.

## Prüfen

`AGENTS.md` ist **generiert**: nur der Teil über der Markierung ist handgepflegt.
`check-docs` läuft in **keiner** CI — eine veraltete Karte fällt dort nicht auf:

```bash
python3 tools/medinix-cli.py meta generate-docs   # nach NIXMETA-Header-Aenderungen
python3 tools/medinix-cli.py meta check-docs      # Gegenprobe
```

Mit `nix`: die CI nutzt die **flake-gepinnten** Tools, nicht die PATH-Versionen
(`PATH`-`nixfmt` kann neuer sein und anders umbrechen als der CI-Formatter):

```bash
FN=$(nix build --no-link --print-out-paths .#formatter.x86_64-linux)
$FN/bin/nixfmt --check 51-ingress/*.nix
nix build --no-link .#checks.x86_64-linux.mediNix-ingress-header-strip-superset  # ein einzelner Check
nix flake check                        # alles: 47 Checks inkl. VM-Smoke-Test (dauert)
```

Ohne `nix` bleibt nur die Python-Ebene:

```bash
python3 -B tools/medinix-cli.py gate manifest
python3 -B tools/medinix-cli.py gate sources
python3 -B tools/medinix-cli.py gate adrs
python3 -B tools/medinix-cli.py gate banned
python3 -B tools/medinix-cli.py gate idioms
```

Einzeln baubare Ingress-Checks (Rest siehe `nix flake check`):
`mediNix-caddy-single-owner`, `mediNix-ingress-header-strip`,
`mediNix-ingress-accessgroup-consistency`, `mediNix-landing-tiles`,
`mediNix-ddns-prune-fqdn`, `mediNix-ntfy-vhost-and-admin-socket`,
`mediNix-acme-positive`, `mediNix-negative-vhost-unresolved`,
`mediNix-negative-forward-auth-upstream`, `mediNix-negative-forward-auth-upstream-scheme`,
`mediNix-negative-ack-override-revokes`, `mediNix-negative-pocket-id-setup-vhost-override`,
`mediNix-negative-cidr-prefix-too-wide`, `mediNix-negative-cidr-injection`,
`mediNix-negative-crowdsec-bouncer`, `mediNix-negative-acme-domain`,
`mediNix-negative-landing-cidrs`.


<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->

> ⚙️ **Maschinell erzeugt** aus den NIXMETA-Headern der Module (`python3 tools/medinix-cli.py meta generate-docs`).
> **Nicht von Hand aendern** — handgepflegt ist nur der Teil **ueber** der Markierung; die Wahrheit steht in den unten verlinkten `.nix`-Dateien (`docs/CONVENTIONS.md` §1).

## Module Map

| ID | Modul-Datei | Status | Komplexitaet | Ports |
|---|---|---|---|---|
| `acme` | [`514-acme.nix`](514-acme.nix) | active | -/5 | - |
| `blocky` | [`515-blocky.nix`](515-blocky.nix) | active | -/5 | - |
| `caddy` | [`511-caddy.nix`](511-caddy.nix) | active | -/5 | - |
| `crowdsec` | [`516-crowdsec.nix`](516-crowdsec.nix) | active | -/5 | - |
| `ddns` | [`513-ddns.nix`](513-ddns.nix) | active | -/5 | - |
| `ingress-access` | [`ingress-access.nix`](ingress-access.nix) | active | 1/5 | - |
| `ingress-guardrails` | [`519-ingress-guardrails.nix`](519-ingress-guardrails.nix) | active | -/5 | - |
| `landingpage` | [`518-landingpage.nix`](518-landingpage.nix) | active | -/5 | - |
| `oauth2-proxy` | [`517-oauth2-proxy.nix`](517-oauth2-proxy.nix) | active | -/5 | - |
| `pocket-id` | [`512-pocket-id.nix`](512-pocket-id.nix) | active | -/5 | - |
| `router-adapter-speedport` | [`513-router-adapter-speedport.nix`](513-router-adapter-speedport.nix) | active | -/5 | - |

## Interne Abhaengigkeiten (Requires)

Die Module in diesem Ordner benoetigen folgende Bibliotheken/Dateien:

- `caddy`
- `ddns`
- `framework`
- `ingress-access`
- `service-factory`

## Dependency Graph

```mermaid
graph TD
  acme["acme"]
  blocky["blocky"] --> framework["framework"]
  blocky["blocky"] --> service_factory["service-factory"]
  caddy["caddy"] --> framework["framework"]
  caddy["caddy"] --> ingress_access["ingress-access"]
  caddy["caddy"] --> service_factory["service-factory"]
  crowdsec["crowdsec"] --> framework["framework"]
  crowdsec["crowdsec"] --> ingress_access["ingress-access"]
  crowdsec["crowdsec"] --> service_factory["service-factory"]
  crowdsec["crowdsec"] --> caddy["caddy"]
  ddns["ddns"] --> service_factory["service-factory"]
  ddns["ddns"] --> ingress_access["ingress-access"]
  ingress_access["ingress-access"]
  ingress_guardrails["ingress-guardrails"] --> caddy["caddy"]
  landingpage["landingpage"] --> caddy["caddy"]
  landingpage["landingpage"] --> ingress_access["ingress-access"]
  oauth2_proxy["oauth2-proxy"] --> framework["framework"]
  pocket_id["pocket-id"] --> ingress_access["ingress-access"]
  pocket_id["pocket-id"] --> framework["framework"]
  pocket_id["pocket-id"] --> service_factory["service-factory"]
  router_adapter_speedport["router-adapter-speedport"] --> ddns["ddns"]
```


---
*Maschinell erzeugt durch `python3 tools/medinix-cli.py meta generate-docs` aus den NIXMETA-Headern der oben verlinkten `.nix`-Dateien. Handgepflegt ist nur der Teil ueber der AUTO-GENERATED-Markierung.*
````

@@FILE path="README.md" lang="markdown" role="doc" status="" lines=752 bytes=24445 src=1-752 bundle=267-1018>>
````markdown
---
id: 51-ingress
title: Ingress & Edge Domain
description: Manages reverse proxies, DNS, certificates, Split-DNS (Blocky), and authentication boundaries.
aliases: [Ingress, Edge, Caddy]
tags: [architecture, medinix, ingress, caddy, dns, acme, oidc, security]
last_reviewed: 2026-11-26
---

# 51-ingress: Ingress & Edge Domain

The **Ingress Domain** is the front door of mediNix-core.

It owns the **access path into services**:

* reverse-proxy routing
* TLS termination
* DNS anchors
* Split-DNS (Blocky)
* authentication integration
* edge-level request filtering and protection

It does **not** own individual applications.

> **A service describes itself. Ingress organs consume that description.**

## Security boundary

The decimal domains have deliberately different responsibilities:

> **`51-ingress` = protect the door and control who gets through.**
> **`52-security` = protect the house itself.**

Therefore, edge-facing controls belong in `51-ingress`, including:

* access-group policy
* authentication boundaries
* access logging (filtered, since RT-3) as the substrate for forensics and the edge bouncer
* edge bouncer — CrowdSec (slot **516**, implemented): the engine reads the Caddy access logs from the journal, the firewall-bouncer enforces bans (fail2ban is legacy, 519/RT-3)
* edge request filtering
Host-level protection belongs in `52-security`, including:

* host firewall ownership
* secrets and credentials
* VPN confinement
* system-level security policy

The separation is architectural, not merely organizational.

---

## Scope and ownership rules

Ingress is deliberately **service-agnostic**.

No application-specific knowledge belongs in the generic ingress organs.

In particular:

* `511-caddy.nix` must not contain application-specific route knowledge.
* `513-ddns.nix` must not contain a second service inventory.
* `515-blocky.nix` must not contain application-specific policy.
* `518-landingpage.nix` must not maintain a preferred-service list or icon registry.
* application-specific knowledge remains in the corresponding service module.

For example, Seerr knowledge belongs in `55-core/554-seerr.nix`, not in 511 or 518.

A new service therefore follows this pattern:

```text
new service module
      │
      ├── service configuration
      └── ingress.vhosts.<name>
                │
                ├── 511 Caddy
                ├── 513 DNS
                ├── 515 Blocky (Split-DNS)
                └── 518 landing page
```

The ingress engine consumes the declaration; it does not become the owner of the service.

---

# How a service joins the edge

A service declares its own ingress metadata:

```nix
lib.mkIf cfg.enable {
  medinix.ingress.vhosts."seerr" = {
    accessGroup = reg.caddyClass;   # stream | internal | public | idp | none
    landing     = true;
    iconSvg     = ''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 96 96">…</svg>'';
  };
}
```

The important rule is:

> **The service declares what it is. Ingress decides how that declaration is materialized at the edge.**

## Contract fields

| Field                   | Declared by            | Consumed by                          |
| ----------------------- | ---------------------- | ------------------------------------ |
| `cfg.enable`            | service module         | that service's systemd configuration |
| `ingress.vhosts.<name>` | service module         | 511, 513, 515, 518                   |
| `accessGroup`           | service module         | 511                                  |
| `landing`               | service module         | 518                                  |
| `iconSvg`               | service module         | 518                                  |
| `dns.hostnames.<name>`  | host/DNS configuration | 511, 513, 518                        |

Application modules therefore do not edit Caddy configuration directly.

---

# Access groups

`accessGroup` is the service's ingress classification.

It is consumed by 511 to derive the appropriate access policy.

The value is **policy metadata**, not an application name.

Typical classes are:

```text
stream
internal
public
idp
none
```

The exact behavior is defined by the 511 ingress implementation and its assertions.

An empty or missing security boundary must not silently turn into an open route. Security-sensitive behavior is therefore driven by **explicit intent** and fail-closed assertions.

---

# Dependency model

There are two deliberately different graphs.

## 1. Compile-time module metadata

NIXMETA headers declare `requires` and `provides`.

```text
python3 tools/medinix-cli.py meta generate-docs
        │
        ▼
     AGENTS.md
```

The generated graph describes declared module/library relationships.

It is **not** a complete runtime data-flow graph.

Current examples:

| Module             | `requires`                            | `provides`                |
| ------------------ | ------------------------------------- | ------------------------- |
| 511-caddy          | `50-core/service-factory`, `50-core/registry` | routing / Caddy engine    |
| 512-pocket-id      | `50-core/service-factory`, `50-core/registry` | Pocket-ID / OIDC          |
| 513-ddns           | `50-core/service-factory`                 | DDNS (Anchor & Router Adapter) |
| 514-acme           | —                                     | ACME / TLS / certificates |
| 515-blocky         | `50-core/registry`                        | Split-DNS (Blocky)        |
| 518-landingpage    | `511-caddy`                           | landing HTML              |

Do **not** add artificial `requires` edges merely because one module consumes data generated by another at evaluation or runtime.

For example, 511 does not import 514 as a Nix module simply because 514 provides certificate material consumed by the resulting Caddy configuration.

If the compile-time dependency graph is intentionally changed, update the module header and regenerate `AGENTS.md`.

Never hand-edit the generated section of `AGENTS.md`.

---

## 2. Runtime/data-flow contract

The runtime relationship is better represented as:

```mermaid
graph TD
  SVC["service module<br/>enable + vhosts.*"] --> VH["medinix.ingress.vhosts"]


  REG["50-core/registry"] --> SVC
  REG --> C511["511-caddy"]
  REG --> C512["512-pocket-id"]
  REG --> C515["515-blocky"]


  FAC["50-core/service-factory"] --> C511
  FAC --> C512
  FAC --> C513["513-ddns"]


  VH --> C511
  VH --> C513
  VH --> C515
  VH --> C518["518-landingpage"]


  C514["514-acme<br/>ACME/TLS"] --> C511
  C518 -->|"landing.root"| C511
  C512 -->|"OIDC / auth integration"| C511


  C513 -.->|"separate credential scope"| CF["Cloudflare DNS"]
  C514 -.->|"separate credential scope"| CF
```

The important distinction is the credential boundary:

> **ACME and DDNS use separate Cloudflare credentials.**

There is no generic credential fallback between the two.

---

# Module boundaries

| Module  | Allowed to know                                            | Must not own                                           |
| ------- | ---------------------------------------------------------- | ------------------------------------------------------ |
| **511** | vhosts, access groups, domain, TLS material, auth contract | application knowledge, icons, DNS writes               |
| **512** | Pocket-ID process and its service configuration            | Caddyfile, ACME, DNS                                   |
| **513** | vhost names and DNS hostname values                        | application-specific inventories                       |
| **514** | `acmeHost`, ACME credential, certificate configuration     | Caddy ACME configuration, HTTP-01, DDNS token          |
| **515** | DNS resolving, upstream forwarders                         | Caddy, TLS, HTML                                       |
| **518** | `landing`, `iconSvg`, public host information              | preferred-service lists, icon maps, `/go/*`, JS, Caddy |

This separation is intentional.

If a module needs information outside its declared boundary, the preferred solution is to define an explicit contract rather than introduce an implicit cross-module dependency.

---

# 511 — Chameleon Caddy

`511-caddy.nix` is the edge engine.

It supports the three host-integration modes:

```text
auto
global
standalone
```

The mode determines how mediNix integrates with an existing Caddy installation.

The important ownership principle is:

> **`auto` detects; `global` integrates; `standalone` owns the Caddy service.**

What `global` takes over (Review 2026-10-17, Finding 7): `511` writes
`services.caddy.globalConfig` (`admin unix//run/caddy/admin.sock` and
`auto_https off`, because TLS is issued by 514/ACME), renders every vhost into
that instance and adjusts the unit (`OOMScoreAdjust`, `RuntimeDirectory` — both
`mkDefault`, so a host may override them). A host that serves its own sites from
the same global Caddy loses auto-HTTPS for those sites; `standalone` leaves the
global Caddy untouched.

The module generates Caddy configuration from one authoritative site/vhost representation rather than maintaining parallel hand-written route inventories.

The current security model is intentionally fail-closed:

* `trustedCidrs` defaults to an empty list.
* active ingress requires explicit trusted CIDRs.
* `.lan` vhosts are CIDR-gated only (`lanAbort`), no `forward_auth`; WAN exposure of `public` requires `forward_auth`.
* unauthenticated paths are explicitly named.
* public unauthenticated access requires explicit intent.
* forward-auth requires an explicit upstream.
* request-auth headers are stripped using request-header handling before authentication.
* authentication bypasses are not inferred from application defaults.

---

# Authentication contract

Ingress distinguishes the **identity provider** from the **forward-auth enforcement endpoint**.

Pocket-ID is an OIDC identity provider. It is therefore not silently treated as a generic `/oauth2/auth` forward-auth endpoint.

For:

```text
auth.mode = "forward-auth"
```

the configuration must provide an explicit `forwardAuthUpstream`.

Typical architecture:

```text
browser
   │
   ▼
 Caddy / 511
   │
   ├── public route
   │
   └── forward_auth
          │
          ▼
   explicit auth gateway
          │
          ▼
      identity / OIDC
          │
          ▼
       Pocket-ID
```

The important contract is:

> **OIDC provider ≠ forward-auth endpoint.**

An invalid or missing forward-auth upstream is an assertion failure, not a silent fallback.

---

# Addresses

The conceptual address model is:

```text
https://{name}.{domain}
    └── HTTPS ingress; policy derived from accessGroup


http://{name}.{domain}
    └── redirects to HTTPS when TLS is enabled


http://{name}.lan
    └── Split-DNS A record (515/blocky) — LAN-only Caddy site (.lan)
```

Blocky ([`515-blocky.nix`](515-blocky.nix)) acts as the internal Split-Horizon DNS resolver on Port 53,
resolving `{name}.lan` and `{name}.{domain}` directly to the server's LAN IP. mDNS (Avahi/`.local`)
has been fully decommissioned in favor of RFC-compliant unicast DNS resolution.

---

# TLS and DNS

## 513 — Cloudflare DNS

513 owns the DNS anchor mechanism.

Its job is deliberately simple:

```text
vhost declarations
       │
       ▼
DNS hostname set
       │
       ▼
Cloudflare DNS anchor/prune
```

It must not maintain a second list of applications.

The DNS credential is explicitly scoped to the DDNS operation.

## 514 — ACME

514 owns wildcard certificate issuance through DNS-01.

The ACME credential is separate from the DDNS credential.

The implementation uses systemd credentials and does not rely on the DDNS token as a fallback.

The `domain`/`acmeHost` relationship is validated so that a requested hostname cannot silently escape the intended certificate domain.

---

# 515 — Blocky (Split-DNS)

515 is the local Split-DNS resolver for the homelab LAN (port 53, uid 5150).

Its purpose is local DNS resolution:

```text
service.lan
```

maps to the LAN ingress path (Caddy).
* authorization
* WAN protection

The module only publishes eligible ingress names according to the declared service metadata.

---

# 518 — Landing page

518 owns the landing-page data model.

Services contribute:

```text
landing
iconSvg
```

The landing page does not maintain a second service inventory.

This is deliberate:

> **One vhost declaration, multiple consumers.**

The landing page therefore consumes the same service metadata that drives Caddy, DNS, and Blocky.

---

# 519 — Ingress guardrails

519 contains advisory/architectural assertions around the ingress boundary.

Examples include detection of competing ingress technologies or ownership conflicts such as:

```text
nginx
httpd
iptables
fail2ban
```

fail2ban **is** on this list: since 2026-10-15 CrowdSec (slot **516**) is
implemented and is the single edge bouncer (519, RT-3 aufgelöst). A second ban
engine would duplicate state. (Corrected 2026-10-17 — this paragraph claimed the
opposite, and the 519 option description carried the same stale text.)
The purpose is not to claim that mediNix can control every possible host configuration.

Instead, the guardrails make the intended ownership model explicit and provide a controlled escape hatch through:

```text
medinix.ingress.guardrails
```

---

# Decimal frame

| ID      | File                         | Role                                        |
| ------- | ---------------------------- | ------------------------------------------- |
| **510** | `510-ingress-SERVICE.md`     | How-to documentation; not a Nix module      |
| **511** | `511-caddy.nix`              | Chameleon Caddy edge engine                 |
| **512** | `512-pocket-id.nix`          | Explicitly enabled Pocket-ID / OIDC service |
| **513** | `513-ddns.nix`               | Dynamic DNS (Cloudflare & Router Adapter)   |
| **514** | `514-acme.nix`               | Wildcard DNS-01 certificate management      |
| **515** | `515-blocky.nix`             | Split-DNS resolver (Blocky, Port 53, UID 5150) |
| **516** | `516-crowdsec.nix`           | Edge-IPS: CrowdSec engine + firewall-bouncer |
| **517** | `517-oauth2-proxy.nix`       | Forward-auth bridge (oauth2-proxy -> Pocket ID) |
| **518** | `518-landingpage.nix`        | Generic landing-page data and rendering     |
| **519** | `519-ingress-guardrails.nix` | Ingress ownership/architecture guardrails   |

516 (CrowdSec) and 517 (oauth2-proxy, forward-auth, ADR-51, port/UID 5170) are
implemented and active. 517 is **oauth2-proxy**, not an "edge firewall" — the
earlier naming came from the pre-ADR-51 plan and contradicted
`510-ingress-SERVICE.md` (corrected 2026-10-17).

---

# Security-audit status

The ingress/security hardening work was performed as an explicit-intent audit.

The resulting changes covered, among other things:

* fail-closed trusted CIDR defaults
* disabled local authentication bypass by default
* explicit unauthenticated paths
* explicit public unauthenticated intent
* forward-auth upstream validation
* correct request-header stripping
* authentication behavior for internal *arr services
* separate ACME/DDNS credentials
* ACME domain validation
* landing-page trusted-CIDR enforcement (the `dashboard.lan` site; the WAN apex
  `https://{domain}` landing has NO CIDR abort — see the Landing section)
* VPN identity-chain assertions
* IPv6 killswitch assertions
* firewall ownership/activation assertions
* emergency-service allowlisting

The audit also identified real implementation bugs, including:

* broken Nix syntax in existing modules
* incorrect `header` vs `request_header` semantics
* an *arr authentication mismatch
* incorrect assumptions around the ACME option interface
* invalid Pocket-ID forward-auth fallback
* missing landing-page CIDR enforcement
* unsafe assumptions around unused function parameters during automated cleanup

These findings were fixed and independently re-checked.

One design issue remains intentionally open:

> **F7 — customConfig-only vhosts and how they should interact with a static
> flag remain an explicit design question.** (The name `hasStatic` used here
> earlier does **not** exist in any `.nix` file — it was a placeholder for a
> flag that has not been designed yet. Corrected 2026-10-17.)

It must not be silently converted into an implementation assumption.

---

# Verification status

**This block is a snapshot, not a promise.** It carries a date and a commit so it
can be re-checked instead of believed (CONVENTIONS §6: CI proof, not CI claim).

Last verified: **2026-09-24** (Review) — **stale as of 2026-10-17.**

```text
Local flake/evaluation       PASS   (2026-09-24)
Security checks              PASS   (2026-09-24)
Negative tests               PASS   (2026-09-24)
Smoke tests                  PASS   (2026-09-24)
Relevant system builds       PASS   (2026-09-24)
nixfmt                       PASS   (2026-09-24)
statix                       PASS   (2026-09-24)
deadnix                      PASS   (2026-09-24)
git diff --check             PASS   (2026-09-24)
GitHub CI Flake Check        FAIL   (2026-10-17, run 39030306072)
```

Why the Flake Check is red (measured, not guessed): every check — including all
`negative-*` fixtures and the ingress header-strip checks — **evaluated
successfully**; the run then died in the binary-cache step:

```text
error: unable to download 'http://127.0.0.1:37515/…narinfo': HTTP error 418
GitHub API error: TwirpErrorResponse { code: ResourceExhausted, msg: "rate limit exceeded" }
GitHub Actions Cache throttled Magic Nix Cache. Not trying to use it again on this run.
```

That is infrastructure (Actions cache / rate limit), not a code regression.
Re-verify with `gh run list` / `nix flake check` before trusting this table.

The repository state at that snapshot:

```text
main == origin/main          (2026-09-24)
working tree clean           (2026-09-24)
```

The verification boundary is important:

> **Build/evaluation success is not runtime success.**

The following runtime layer remains separately unverified until tested on the target machine:

```text
mediahost
 ├── systemd activation
 ├── service startup
 ├── firewall behavior
 ├── Caddy runtime
 ├── TLS/ACME
 ├── Cloudflare DNS
 ├── authentication
 ├── VPN confinement
 └── Split-DNS (Blocky)
```

Therefore this README does **not** claim that the complete ingress stack has been runtime-verified.

---

# Change discipline

Ingress changes follow the repository-wide change pipeline defined by:

```text
docs/agents/01-discipline/medinix-change-pipeline/SKILL.md
```

The relevant principle is:

> **Every automated rewrite is itself a code change.**

In particular:

```text
nixfmt
statix fix
deadnix --edit
```

must not be treated as inherently safe.

After an automated mutation:

1. inspect the diff size and scope
2. inspect deleted/added files
3. review semantic changes
4. run evaluation/build checks
5. run `git diff --check`
6. commit only after the resulting state is verified

### API-parameter rule

Unused parameters in ordinary Nix functions are not automatically dead code.

A parameter can be part of an API even when the function body does not reference it.

For example:

```nix
{ lib, port ? null, ... }:
```

may be intentionally supplied by callers.

Therefore `deadnix --edit` must not blindly remove such parameters.

This rule exists because a repository-wide automated cleanup previously removed API parameters from `packages/medinix-cli/cli.nix` and `50-core/service-factory.nix`, causing Nix evaluation to fail with unexpected arguments.

The incident is now documented as a concrete case study in the change pipeline.

### Statix W20

`repeated_keys` (W20) is disabled through the repository's `statix.toml` policy where the existing dotted-prefix style is intentional.

The policy avoids invasive restructuring merely to satisfy a stylistic lint rule.

---

# Current state versus planned work

## Implemented and verified

```text
511  Caddy ingress engine
512  Pocket-ID / OIDC service
513  Cloudflare DNS/DDNS
514  ACME DNS-01
515  Blocky (Split-DNS)
516  CrowdSec
517  oauth2-proxy (forward-auth)
518  Landing page
519  ingress guardrails


Security explicit-intent model
Credential separation
Auth contract assertions
VPN identity assertions
Firewall ownership assertions
Automated change pipeline
```

## Formerly planned (now implemented)

```text
516  CrowdSec (implemented — see the slot table above)
517  oauth2-proxy (forward-auth), ADR-51, port/UID 5170 (implemented — see the slot table above)
```

## Runtime verification still required

```text
mediahost deployment
systemd runtime behavior
Caddy live route matrix
ACME issuance/renewal
VPN killswitch behavior
firewall behavior
Split-DNS (Blocky) behavior
WAN/LAN/authentication matrix
```

---

# Relationship to the Unraid edge

The Unraid Caddy configuration and mediNix ingress solve a similar architectural problem but are **different implementations**.

The comparison should therefore be used as a requirements/reference matrix, not as a claim that the two systems are currently feature-identical.

| Concern                       | Unraid edge                              | mediNix                             |
| ----------------------------- | ---------------------------------------- | ----------------------------------- |
| Route inventory               | explicit route files + registry/map      | Nix service declarations + `vhosts` |
| Route generation              | Caddy configuration                      | generated by 511                    |
| WAN/LAN policy                | explicit edge policy                     | `accessGroup` + ingress assertions  |
| Authentication                | forward-auth integration                 | explicit forward-auth contract      |
| DNS                           | Cloudflare                               | 513                                 |
| Certificates                  | Cloudflare DNS-01                        | 514                                 |
| Deployment                    | explicit deploy/validation tooling       | Nix evaluation/build/activation     |
| Docker dependency             | optional/available in surrounding design | none                                |
| Runtime HTTP assertion matrix | implemented externally                   | not yet equivalent                  |
| Red-team mutation suite       | implemented externally                   | not yet equivalent                  |
| Wake-on-demand/Sablier        | optional                                 | not currently planned               |

The Unraid system should therefore not be described as proof that the Nix implementation is already at runtime parity.

Instead:

> **The Unraid edge is a security/architecture reference point. mediNix implements the applicable concepts through declarative Nix/systemd mechanisms. Feature parity is evaluated per control, not claimed globally.**

---

# Design principles

The ingress domain follows six rules:

1. **One service declaration.**
   No parallel application inventories.

2. **Explicit intent.**
   Security-sensitive behavior must be deliberately enabled.

3. **Fail closed.**
   Missing security configuration produces an assertion/error rather than silently weakening the boundary.

4. **Separate ownership.**
   DNS, certificates, authentication, Caddy, and host security have distinct owners.

5. **Data flow over imports.**
   Runtime/evaluation contracts are not artificially represented as Nix module imports.

6. **Verification is layered.**
   Source review, evaluation, build, CI, and runtime are separate evidence levels.

---

# Operational rule

When modifying `51-ingress`, do not ask:

> “Does this make Caddy work?”

Ask:

> **“Which domain contract changes, who owns that contract, and what evidence proves that the new behavior is correct?”**

That keeps the ingress layer small, composable, auditable, and compatible with the wider mediNix change pipeline.

- **516 CrowdSec** — Edge-IPS: Engine (journald-Acquisition der Caddy-Logs) +
  optionaler Firewall-Bouncer (nur bei `hostIntegration.nftables = "managed"`).
  Ersetzt fail2ban als einzigen Bann-Mechanismus am Rand.
````

@@FILE path="_MAP.md" lang="markdown" role="map" status="" lines=57 bytes=8379 src=1-57 bundle=1023-1079>>
```markdown
# _MAP.md — 51-ingress

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-51-ingress](../../docs/adr/ADR-51-ingress.md)

**Kurzrolle:** Ingress und Edge — Reverse Proxy, OIDC-Identität, DNS, Zertifikate und Schutz der Außengrenze.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [511-caddy.nix](511-caddy.nix) | caddy | mod | 630 | Caddy Chameleon Ingress — Manifest-driven Reverse Proxy (Dual-Mode & Split-Horizon) | caddy | [framework](../50-core/500-framework.nix), [ingress-access](ingress-access.nix), [service-factory](../50-core/service-factory.nix) | [516-crowdsec.nix](516-crowdsec.nix), [518-landingpage.nix](518-landingpage.nix), [519-ingress-guardrails.nix](519-ingress-guardrails.nix) |
| [512-pocket-id.nix](512-pocket-id.nix) | pocket-id | mod | 258 | Pocket ID — self-hosted OIDC IdP (native systemd) | pocket-id | [ingress-access](ingress-access.nix), [framework](../50-core/500-framework.nix), [service-factory](../50-core/service-factory.nix) | — |
| [513-ddns.nix](513-ddns.nix) | ddns | mod | 507 | Anchor DDNS — wan + lan A, wildcard/apex CNAME to wan (organ of 511) | ddns | [service-factory](../50-core/service-factory.nix), [ingress-access](ingress-access.nix), [framework](../50-core/500-framework.nix) | [513-router-adapter-speedport.nix](513-router-adapter-speedport.nix) |
| [513-router-adapter-speedport.nix](513-router-adapter-speedport.nix) | router-adapter-speedport | mod | 213 | Speedport Smart 4 — Router-Adapter für 513-ddns | router-adapter-speedport | [ddns](513-ddns.nix) | — |
| [514-acme.nix](514-acme.nix) | acme | mod | 149 | Flake-managed ACME (Lego) with Cloudflare DNS-01 | acme | — | — |
| [515-blocky.nix](515-blocky.nix) | blocky | mod | 235 | Blocky — Split-DNS für LAN (ersetzt mDNS/Avahi) | blocky | [framework](../50-core/500-framework.nix), [service-factory](../50-core/service-factory.nix) | — |
| [516-crowdsec.nix](516-crowdsec.nix) | crowdsec | mod | 299 | CrowdSec — Edge-IPS (Engine + Firewall-Bouncer) | crowdsec | [framework](../50-core/500-framework.nix), [ingress-access](ingress-access.nix), [service-factory](../50-core/service-factory.nix), [caddy](511-caddy.nix) | — |
| [517-oauth2-proxy.nix](517-oauth2-proxy.nix) | oauth2-proxy | mod | 200 | oauth2-proxy — forward-auth bridge to the IdP (ADR-51) | oauth2-proxy | [framework](../50-core/500-framework.nix) | — |
| [518-landingpage.nix](518-landingpage.nix) | landingpage | mod | 172 | Family icon page — HTML organ of 511 | landingpage | [caddy](511-caddy.nix), [ingress-access](ingress-access.nix) | — |
| [519-ingress-guardrails.nix](519-ingress-guardrails.nix) | ingress-guardrails | mod | 110 | Ingress guardrails — keep the edge on the mediNix path (advisory, with an escape hatch) | ingress-guardrails | [caddy](511-caddy.nix) | — |
| [ingress-access.nix](ingress-access.nix) | ingress-access | lib | 97 | Ein Produzent fuer die effektive vHost-Exposure (Vhost-Override gewinnt) | ingress-access, 51-ingress/ingress-access | — | [511-caddy.nix](511-caddy.nix), [512-pocket-id.nix](512-pocket-id.nix), [513-ddns.nix](513-ddns.nix) [+4](#volle-rücklinks--3-verbraucher) |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [511-caddy.nix](511-caddy.nix) | active | [design-by-contract](../../docs/anchors/design-by-contract.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [poka-yoke](../../docs/anchors/poka-yoke.md) | [caddyserver/caddy](https://github.com/caddyserver/caddy) · [releases](https://github.com/caddyserver/caddy/releases) · pkg:`caddy` | — |
| [512-pocket-id.nix](512-pocket-id.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [design-by-contract](../../docs/anchors/design-by-contract.md) | [pocket-id/pocket-id](https://github.com/pocket-id/pocket-id) · [releases](https://github.com/pocket-id/pocket-id/releases) · pkg:`pocket-id` | — |
| [513-ddns.nix](513-ddns.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [design-by-contract](../../docs/anchors/design-by-contract.md) | intern | — |
| [513-router-adapter-speedport.nix](513-router-adapter-speedport.nix) | active | [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [defensive-programming](../../docs/anchors/defensive-programming.md) | intern | — |
| [514-acme.nix](514-acme.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [design-by-contract](../../docs/anchors/design-by-contract.md) | intern | — |
| [515-blocky.nix](515-blocky.nix) | active | [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [poka-yoke](../../docs/anchors/poka-yoke.md) | [0xERR0R/blocky](https://github.com/0xERR0R/blocky) · [releases](https://github.com/0xERR0R/blocky/releases) · pkg:`blocky` | — |
| [516-crowdsec.nix](516-crowdsec.nix) | active | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [poka-yoke](../../docs/anchors/poka-yoke.md), [least-privilege](../../docs/anchors/least-privilege.md), [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md) | [crowdsecurity/crowdsec](https://github.com/crowdsecurity/crowdsec) · [releases](https://github.com/crowdsecurity/crowdsec/releases) · pkg:`crowdsec` | — |
| [517-oauth2-proxy.nix](517-oauth2-proxy.nix) | active | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [deep-modules](../../docs/anchors/deep-modules.md) | [oauth2-proxy/oauth2-proxy](https://github.com/oauth2-proxy/oauth2-proxy) · [releases](https://github.com/oauth2-proxy/oauth2-proxy/releases) · pkg:`oauth2-proxy` | — |
| [518-landingpage.nix](518-landingpage.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [least-privilege](../../docs/anchors/least-privilege.md), [gof-template-method-pattern](../../docs/anchors/gof-template-method-pattern.md) | intern | — |
| [519-ingress-guardrails.nix](519-ingress-guardrails.nix) | active | [poka-yoke](../../docs/anchors/poka-yoke.md), [design-by-contract](../../docs/anchors/design-by-contract.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | — |
| [ingress-access.nix](ingress-access.nix) | active | `single-source-of-truth`, [dry](../../docs/anchors/dry.md), [design-by-contract](../../docs/anchors/design-by-contract.md) | intern | [ADR-51](../../docs/adr/ADR-51-ingress.md) |

## Querverbindungen

- **Dekaden-ADR:** [ADR-51-ingress.md](../../docs/adr/ADR-51-ingress.md)
- **Ausgehende Dekaden:** [50-core](../50-core/_MAP.md)
- **Eingehende Dekaden:** [53-acquisition](../53-acquisition/_MAP.md) · [58-observability](../58-observability/_MAP.md)
- **Genutzte Pakete:** [packages/overlook](../../packages/overlook/default.nix)

### Volle Rücklinks (> 3 Verbraucher)

- [ingress-access.nix](ingress-access.nix): [511-caddy.nix](511-caddy.nix), [512-pocket-id.nix](512-pocket-id.nix), [513-ddns.nix](513-ddns.nix), [516-crowdsec.nix](516-crowdsec.nix), [518-landingpage.nix](518-landingpage.nix), [arr-factory.nix](../53-acquisition/arr-factory.nix), [581-ntfy.nix](../58-observability/581-ntfy.nix)

## Begleitdateien

- [510-ingress-SERVICE.md](510-ingress-SERVICE.md) (9.9K)
- [AGENTS.md](AGENTS.md) (9.3K)
- [README.md](README.md) (24K)
- [ingress-snippet.md](ingress-snippet.md) (21K)
```

@@FILE path="510-ingress-SERVICE.md" lang="markdown" role="doc" status="" lines=208 bytes=10172 src=1-208 bundle=1084-1291>>
````markdown
---
sections: [the-access-path-who-gets-in, checklist, vhost-that-is-the-whole-contract, sprite, accessgroup-detail, pocket-id-once-per-host, host-setup-once, what-makes-the-build-fail-fail-closed, anti-pattern, edge-bouncer-516, verify]
---
# 510 — Attach a service to Caddy, Pocket ID and the landing page

How-to for domain **51-ingress**. File id `510` is the service-attachment layer for the ingress modules in this domain.

[`511-caddy.nix`](511-caddy.nix), [`513-ddns.nix`](513-ddns.nix), [`515-blocky.nix`](515-blocky.nix) and [`518-landingpage.nix`](518-landingpage.nix) do not know program names. Everything a service needs lives in **its own** module plus one [`50-core/500-framework.nix`](../50-core/500-framework.nix) entry.

Template: [`simple.nix`](../../5-medinix-core/host-examples/simple.nix)

## The access path (who gets in)

`_1` owns the **whole** access path — the door *and* who gets through. The
concrete chain depends on `accessGroup`, the auth mode and the ownership model;
it is not a fixed pipeline.

```
WAN
  ↓
Caddy / [511](511-caddy.nix)
  ↓
forward_auth — only `public`  →  oauth2-proxy ([517](517-oauth2-proxy.nix))  →  Pocket ID ([512](512-pocket-id.nix))
  ↓
service
```

DNS, TLS/ACME, Split-DNS (Blocky) and the landing page are **separate ingress concerns**, not
steps in the request chain:

```
DNS (513) · TLS/ACME (514) · Split-DNS (515) · landing (518)
```

**Numbering rule:** the number is the service's **identity** (port/UID = num × 10),
**not** its position in a chain. The numbers stay stable. Current slots:
[`511` caddy](511-caddy.nix) · [`512` pocket-id](512-pocket-id.nix) · [`513` cloudflare-dns](513-ddns.nix) · [`514` acme](514-acme.nix) · [`515` blocky](515-blocky.nix) ·
[`516` crowdsec](516-crowdsec.nix) · [`517` oauth2-proxy](517-oauth2-proxy.nix) · [`518` landingpage](518-landingpage.nix) ·
[`519` guardrails](519-ingress-guardrails.nix). Port/UID of 517 = **5170** (num × 10).

Domain guardrails: **[`519-ingress-guardrails.nix`](519-ingress-guardrails.nix)** — advisory assertions (no nginx/httpd/iptables; Caddy +
firewall stay on; fail2ban is now Legacy — RT-3 aufgelöst, CrowdSec 516 ist der
Edge-Bouncer). Escape hatch: `medinix.ingress.guardrails`.
## Checklist

1. Add the service to `50-core/500-framework.nix` (`port`, `uid`, `stateDir`, `caddyClass`).
2. Copy a service module; add `enable` in the options module if it does not exist yet.
3. Inside `lib.mkIf cfg.enable`:
   - bind the process to `127.0.0.1:<port>`
   - set `medinix.ingress.vhosts."<name>".accessGroup`
4. On the host: `medinix.<name>.enable = true;`
5. **Do not** edit [`511-caddy.nix`](511-caddy.nix), [`513-ddns.nix`](513-ddns.nix), [`515-blocky.nix`](515-blocky.nix) or [`518-landingpage.nix`](518-landingpage.nix).

## vHost — that is the whole contract

```nix
medinix.ingress.vhosts."seerr" = {
  accessGroup = "public";   # stream | public | internal | idp | none
};
```

| `accessGroup` | Internet | Family tile |
| --- | --- | --- |
| `stream` | WAN, no Caddy SSO, fat media | yes |
| `public` | WAN, forward_auth when on | yes |
| `idp` | WAN login (Pocket-ID only) | no |
| `internal` / `none` | not WAN | no |

518 is only the renderer. `stream` or `public` on the service module is enough.
Per-vhost overrides that 518 actually reads: `ingress.vhosts."<name>".landing = false`
hides the tile, `.iconId = "<id>"` picks a sprite id, `.iconSvg = "<svg…>"` inlines
one. Without an override the manifest decides (`ui.showOnLanding`, default `true`).

### Per-vhost overrides — the rest of the contract

Declared in `default.nix` (`ingress.vhosts.<name>.*`), read where noted. Every
field is optional; an unset field lets the service manifest decide.

| Field | Type | Effect | Read by |
| --- | --- | --- | --- |
| `accessGroup` | enum (`stream`/`public`/`idp`/`internal`/`none`) | the class above; `idp` is reserved for the IdP, `stream` needs the manifest's own declaration or `ingress.streamAck` | 511, 513, 515, 518 via `51-ingress/ingress-access.nix` |
| `landing` | bool or `null` | `false` hides the tile for this host | 518 |
| `iconId` | str | sprite id, beats `manifest.<name>.ui.icon` and the service name | 518 |
| `iconSvg` | lines | inline SVG instead of the sprite (trusted operator input, not escaped) | 518 |
| `allowUnauthenticated` | bool or `null` | acknowledges a `public` vhost that gets no `forward_auth` | 511 (assertion) |
| `unauthenticatedPaths` | list of paths | auth bypass paths; a `public` vhost with any entry is a build error | 511 |
| `customConfig` | lines | raw Caddy directives appended to the site — the owner escape hatch | 511 |

## Sprite

Repo file: `50-core/icons.svg` (copy of logorepo `dist/icons.svg`).
Caddy URL: `/icons.svg`

```html
<use href="/icons.svg#{service}"></use>
```

The sprite id resolves as **`ingress.vhosts."<name>".iconId` → `manifest.<name>.ui.icon` → the vhost key** (in that order). `logos/sonarr.svg` is the source drawing, not the sprite. Do not `<use>` a jsDelivr URL (CORS). Do not open the GitHub blob page as an image.

## accessGroup detail

| Group | HTTPS `{name}.{domain}` | Auth | LAN (`{name}.lan`) |
| --- | --- | --- | --- |
| `stream` | yes, no compression | never | HTTP + CIDR abort |
| `internal` | yes, abort outside `trustedCidrs` | never | same abort |
| `public` | yes | `forward_auth` when enabled | CIDR abort |
| `idp` | yes, no abort | never | CIDR abort |
| `none` | no vhost | — | no vhost |

## Pocket ID — once per host

Pocket-ID is an **OIDC identity provider**, not the forward-auth endpoint.
`forward_auth` needs an explicit auth gateway upstream (oauth2-proxy,
ADR-51); Pocket-ID itself is **not** a valid `forwardAuthUpstream`.

```nix
medinix.pocketId.enable = true;
medinix.pocketId.exposure = "idp";
medinix.pocketId.setupCompleted = true;   # RT-2, siehe unten — Pflicht bei "idp"
medinix.ingress.auth.mode = "forward-auth";
medinix.ingress.auth.forwardAuthUpstream = "unix//run/oauth2-proxy/oauth2-proxy.sock";  # 517, Default (UDS)
medinix.authProxyPresent = true;
```

**Bootstrap-Reihenfolge (RT-2):** Pocket-ID öffnet `/setup`, **bis der erste
Account existiert** — der erste Besucher wird dabei der Admin. `exposure = "idp"`
ist deshalb erst nach der Ack `setupCompleted = true` erlaubt:

```
1. exposure = "internal"     # LAN-only, CIDR-Abort
2. {name}.{domain}/setup     # Admin + Passkey anlegen
3. setupCompleted = true
4. exposure = "idp"
```

- `forwardAuthUpstream` must be the **auth gateway** (517, oauth2-proxy), **not**
  Pocket ID. `forwardAuthUri` defaults to `/oauth2/auth`.
- **Bootstrap order (RT-2):** Pocket-ID serves `/setup` **until the first account
  exists** — and the first visitor becomes the admin. So `exposure = "idp"`
  requires the ack `setupCompleted = true`:
  `exposure = "internal"` → create admin + passkey at `{name}.{domain}/setup` →
  `setupCompleted = true` → `exposure = "idp"`.
- `medinix.authProxyPresent = true` is the **ack** that this upstream really
  exists. Without it, 511 refuses to build as soon as `auth.mode = "forward-auth"`
  is set — fail-closed instead of silently unauthenticated.

511 puts the auth wall only on `public`. `stream` stays App-Login.

## Host setup (once)

```nix
medinix.enable = true;
medinix.domain = "example.tld";
medinix.ingress.enable = true;
# MANDATORY as soon as any vhost or the landing page is on — 511 aborts
# otherwise ("no implicit trust of RFC1918/CGNAT"). Put your real LAN nets here.
medinix.ingress.trustedCidrs = [ "192.168.2.0/24" "10.0.0.0/8" ];
medinix.ingress.tls.acmeHost = "example.tld";
medinix.ingress.tls.acmeCredential = "/path/to/cf.cred";
```

`tls.mode` has three states: ACME via `tls.acmeHost` (the usual path), `"internal"`
(self-signed, LAN-only) and `"custom"` (your own cert paths). `"off"` (default)
serves WAN vhosts over **plain HTTP** — only for LAN-only/testing hosts.

## What makes the build fail (fail-closed)

511 refuses to render a half-secured ingress. A new service hits these **first** —
in this order:

| Assertion (511) | Trigger | Fix |
| --- | --- | --- |
| `trustedCidrs is empty but vhosts/landing are enabled` | no `ingress.trustedCidrs` | set your real LAN CIDR(s) |
| `public vhost(s) without authentication` | `accessGroup = "public"` while `auth.mode != "forward-auth"` | set `auth.mode = "forward-auth"`, or acknowledge with `allowUnauthenticated = true` |
| `public vhost(s) with unauthenticatedPaths (auth bypass)` | a path allowlist on a `public` vhost | drop the paths, use `accessGroup = "stream"`, or `allowUnauthenticated = true` |
| `declared but unresolvable` | `ingress.vhosts."foo"` without `medinix.foo.enable` | enable the service or drop the vhost entry |
| `trustedCidrs enthält Nicht-Private-Netze oder /0` | a public CIDR | private ranges only |
| `acmeCredential == dns.ddns.cloudflareTokenCredential` | one token for ACME **and** DDNS | issue two separate tokens (ADR-514/R11) |

`unauthenticatedPaths` is deliberately an **authentication bypass** list; it is
forbidden on `public` unless you also set `allowUnauthenticated = true`. The ack
is the point — a path allowlist alone is never enough.

## Anti-pattern

Do not write `services.caddy.virtualHosts` by hand. Register a vhost; 511 renders it.

## Edge-Bouncer (516)

`516` ist kein Caddy-Service: kein Port, kein vHost (`caddyClass = "none"`). Die
Engine liest die Access-Logs von `caddy-media` aus dem Journal und erzeugt
Ban-Entscheidungen; der Firewall-Bouncer setzt sie in nftables um — nur wenn
`medinix.hostIntegration.nftables = "managed"` (ADR-51-crowdsec,
`docs/ADMIN-HANDOFF.md`). `fail2ban` ist damit Legacy (519, RT-3 aufgelöst):
genau **ein** Edge-Bouncer.

## Verify

After `nixos-rebuild switch`:

```bash
systemctl status caddy-media          # or caddy.service in global mode
curl -sI https://seerr.example.tld | head -1     # 200/302, not connection refused
curl -sI https://seerr.example.tld | grep -i 'strict-transport-security'   # TLS on
dig +short seerr.example.tld          # wildcard *.{zone} -> wan.{zone} (513)
```

Without TLS (`tls.mode = "off"`) the vhost answers on `http://` only.
````

@@FILE path="511-caddy.nix" lang="nix" role="mod" status="active" lines=631 bytes=25296 src=1-631 bundle=1296-1926>>
```nix
# ---
# id: "caddy"
# num: 511
# title: "Caddy Chameleon Ingress — Manifest-driven Reverse Proxy (Dual-Mode & Split-Horizon)"
# status: active
# anchors: ["design-by-contract", "separation-of-concerns", "poka-yoke"]
# upstream: "github:caddyserver/caddy"
# changelog: "https://github.com/caddyserver/caddy/releases"
# version_source: "nixpkgs"
# provides: ["caddy"]
# requires: ["framework", "ingress-access", "service-factory"]
# package: "caddy"
# ---
# Catch-All *.${domain} rendert respond 404 (T-01). Wildcard-Check: Caddy matcht
# *.${domain} nur eine Label-Ebene tief — a.b.${domain} fällt nicht unter den
# Catch-All und wird von Caddy mit Default-404 abgewiesen.
# Verifikation: curl -H 'Host: a.b.${domain}' → 404.
{
  lib,
  pkgs,
  config,
  ...
}:

let
  cfg = config.medinix;
  ing = cfg.ingress;
  ingressActive = cfg.enable && ing.enable;
  domain = cfg.host.domain;
  df = import ../50-core/500-framework.nix { inherit lib; };
  ia = import ./ingress-access.nix { inherit lib; };
  registry = (import ../50-core/500-framework.nix { inherit lib; }).services;

  # Global (Host-Caddy) oder standalone (caddy-media)? Die Logik lebt in
  # 51-ingress/ingress-access.nix, weil 516 daraus die Journal-Unit ableitet.
  useGlobal = ia.useGlobalOf ing.mode config.services.caddy.enable;

  # EIN Produzent für die Exposure — jetzt wirklich geteilt: die Aufloesung lebt
  # in 51-ingress/ingress-access.nix und wird von 511 (Rendering), 513 (DNS) und 518
  # (Tiles) importiert. Vorher stand sie nur hier, waehrend 513/518 das Manifest
  # direkt lasen — der Override divergierte still (F2: LAN-Client spooft
  # Host-Header und kommt ohne Login rein; 513 publizierte sogar fuer
  # accessGroup = "none" einen Record).
  accessGroupOf = ia.accessGroupOf cfg;

  # Ack fuer einen bewusst unauthentifizierten public-vHost. Aufloesung wie
  # `accessGroup` und `landing`: der Vhost-Override GEWINNT, `null` = das
  # Manifest entscheidet.
  # Vorher war es ein ODER aus Manifest und Vhost. Das war monoton in die
  # falsche Richtung: eine Manifest-Ack liess sich vom Host nicht widerrufen
  # (`vhosts.<n>.allowUnauthenticated = false` war ein No-op), eine geerbte Ack
  # oeffnete also still. Jetzt gilt: eine verlorene Ack bricht den Build
  # (fail-closed), ein explizites `false` widerruft das Manifest. Ref: Review 2026-10-17.
  allowUnauthenticatedOf =
    n: m:
    let
      override = cfg.ingress.vhosts.${n}.allowUnauthenticated or null;
    in
    if override != null then override else (m.allowUnauthenticated or false);

  enabledServices = lib.filterAttrs (n: m: m.enable && accessGroupOf n m != "none") (
    config.medinix.manifest or { }
  );

  # Enabled public vhosts that would be WAN-reachable without forward_auth and
  # without an explicit acknowledgement (see assertion below).
  publicWithoutAuth = lib.filterAttrs (
    n: m: accessGroupOf n m == "public" && !allowUnauthenticatedOf n m
  ) enabledServices;

  vhostBypassPathsOf =
    n: m: lib.unique ((m.unauthenticatedPaths or [ ]) ++ (ing.vhosts.${n}.unauthenticatedPaths or [ ]));

  unauthenticatedPathsOf =
    n: m: lib.unique ((ing.auth.unauthenticatedPaths or [ ]) ++ (vhostBypassPathsOf n m));

  # Enabled public vhosts that carry an auth-bypass path list.
  publicBypassPaths = lib.filterAttrs (
    n: m:
    accessGroupOf n m == "public" && (vhostBypassPathsOf n m) != [ ] && !allowUnauthenticatedOf n m
  ) enabledServices;

  # Declared-but-unresolvable vhosts in ingress.vhosts (RT-5/F7 loud instead of silently dead)
  unresolvedVhosts = lib.filter (n: !(enabledServices ? ${n})) (
    lib.attrNames (
      lib.filterAttrs (n: _: accessGroupOf n (config.medinix.manifest.${n} or { }) != "none") (
        cfg.ingress.vhosts or { }
      )
    )
  );

  inherit (ing) trustedCidrs;
  trustedCidrsStr = builtins.concatStringsSep " " trustedCidrs;

  # Definition in 51-ingress/ingress-access.nix (Duplikat mit 518 aufgeloest).
  tlsEnabled = ia.tlsEnabledOf ing;

  tlsDirective =
    if ing.tls.acmeHost != null then
      "tls /var/lib/acme/${ing.tls.acmeHost}/fullchain.pem /var/lib/acme/${ing.tls.acmeHost}/key.pem"
    else if ing.tls.mode == "custom" then
      "tls ${ing.tls.certFile} ${ing.tls.keyFile}"
    else if ing.tls.mode == "internal" then
      "tls internal"
    else
      "";

  securityHeaders = ''
    header {
      Strict-Transport-Security "max-age=63072000; includeSubDomains"
      X-Content-Type-Options "nosniff"
      X-Frame-Options "SAMEORIGIN"
      Referrer-Policy "strict-origin-when-cross-origin"
      Permissions-Policy "geolocation=(), microphone=(), camera=()"
      -Server
    }
  '';

  # request_header: Strip client-supplied identity headers on EVERY route.
  # R19: die Liste MUSS ein Superset von copy_headers sein — Caddy reicht sonst
  # ALLE uebrigen Client-Header an den Upstream durch, und ein Dienst, der z. B.
  # X-Forwarded-User oder X-WEBAUTH-USER vertraut, waere aus dem WAN spoofbar.
  # Der Check mediNix-ingress-header-strip-superset haelt beide Listen gleich.
  #
  # Scope: der Strip steht seit Review 2026-10-17 am ANFANG jedes `route`-Blocks
  # (direkt nach dem optionalen lanAbort), nicht mehr nur im `authBlock`. Vorher
  # bekamen stream/idp/.lan und public+allowUnauthenticated KEINEN Strip — ein
  # Dienst, der dort einem Identitaets-Header vertraut (genau das
  # Bedrohungsmodell unten), war aus dem WAN spoofbar. Die Reihenfolge
  # request_header < forward_auth bleibt erhalten (Check
  # mediNix-ingress-header-strip prueft sie per Zeilennummer).
  stripAuthHeaders = lib.concatMapStrings (h: "request_header -${h}\n") [
    "Remote-User"
    "Remote-Email"
    "Remote-Groups"
    "X-Auth-Request-User"
    "X-Auth-Request-Email"
    "X-Auth-Request-Groups"
    "X-Auth-Request-Preferred-Username"
    "X-Auth-Request-Access-Token"
    "X-Forwarded-User"
    "X-Forwarded-Email"
    "X-Forwarded-Groups"
    "X-Forwarded-Preferred-Username"
    "X-Forwarded-Access-Token"
    "X-Remote-User"
    "X-WEBAUTH-USER"
    "Proxy-Authorization"
  ];

  lanAbort = lib.optionalString (trustedCidrs != [ ]) ''
    @blocked not remote_ip ${trustedCidrsStr}
    abort @blocked
  '';

  adminEndpoint =
    if useGlobal then "admin unix//run/caddy/admin.sock" else "admin unix//run/caddy-media/admin.sock";

  globalOptions = ''
    ${adminEndpoint}
    auto_https off
  '';

  accessLogBlock = ''
    log {
      output stdout
      format filter {
        wrap json
        fields {
          request>uri regexp "\?.*" "?"
          request>headers>Authorization delete
          request>headers>Cookie delete
        }
      }
    }
  '';

  # Einheitlicher Handler-Generator für alle Service-Typen
  mkServiceBlock =
    name: m:
    {
      isLocal ? false,
    }:
    let
      isStream = accessGroupOf name m == "stream";
      # Auth-Entflechtung (ADR-51): needsAuth greift AUSSCHLIESSLICH bei
      # accessGroup == "public" (ohne allowUnauthenticated). `stream` (Jellyfin,
      # Audiobookshelf, Navidrome) wird NIEMALS mit forward_auth gewrappt.
      # .lan ist kein Trust-Boundary, wird aber nur per CIDR (lanAbort) gegated.
      # kein localBypass-Schalter mehr (war nie verdrahtet, siehe docs/ingress-security-matrix.md R3).
      needsAuth =
        !isLocal
        && (ing.auth.mode == "forward-auth")
        && (accessGroupOf name m == "public")
        && !allowUnauthenticatedOf name m;
      skipPaths = unauthenticatedPathsOf name m;
      skipMatcher = lib.optionalString (needsAuth && skipPaths != [ ]) ''
        @needAuth not path ${lib.concatStringsSep " " skipPaths}
      '';
      authBlock = lib.optionalString needsAuth ''
        ${skipMatcher}
        # forward_auth upstream: unix//run/oauth2-proxy/oauth2-proxy.sock (UDS) or http://...
        forward_auth ${lib.optionalString (skipPaths != [ ]) "@needAuth "}${ing.auth.forwardAuthUpstream} {
          uri ${ing.auth.forwardAuthUri}
          copy_headers Remote-User Remote-Email Remote-Groups \
                       X-Auth-Request-User X-Auth-Request-Email
        }
      '';
      # ADR-51: der Login-/Callback-Endpunkt des Auth-Proxy muss VOR jedem
      # `forward_auth` erreichbar sein, sonst kann der Browser nie einloggen
      # (Deadlock: ohne Login kein /oauth2/*, ohne /oauth2/* kein Login).
      # Caddy sortiert `handle` vor `route` ein; der Pfad wird NICHT gestrippt -
      # oauth2-proxy erwartet seinen eigenen `proxyPrefix` (/oauth2).
      # Overlook: /apple-touch-icon.png ohne Auth fuer iOS-Homescreen-Bookmarks;
      # alle anderen Pfade bleiben strikt hinter route { lanAbort; authBlock; }.
      overlookIconBlock = lib.optionalString (name == "overlook") ''
        handle /apple-touch-icon.png {
          reverse_proxy ${upstream}
        }
      '';
      oauth2Block = lib.optionalString (needsAuth && ing.auth.forwardAuthUpstream != "") ''
        handle /oauth2/* {
          reverse_proxy ${ing.auth.forwardAuthUpstream}
        }
      '';
      transportOpts =
        if isStream then
          ''
            flush_interval -1
            stream_close_delay 5m
            transport http {
              dial_timeout 5s
              response_header_timeout 30s
              read_timeout 300s
              write_timeout 300s
            }
          ''
        else
          ''
            transport http {
              dial_timeout 5s
              response_header_timeout 60s
            }
          '';
      customConfig = m.customConfig or "";
      svc = registry.${name} or { };
      upstream =
        if (svc.uds_socket or false) then
          "unix/${svc.uds_path}"
        else
          "http://${svc.ip or m.ip}:${toString m.port}";
    in
    ''
      ${lib.optionalString (!isStream) "encode zstd gzip"}
      ${oauth2Block}
      ${overlookIconBlock}
      handle {
        route {
          ${lib.optionalString isLocal lanAbort}
          ${stripAuthHeaders}
          ${authBlock}
          ${customConfig}
          reverse_proxy ${upstream} {
            header_up X-Real-IP {client_ip}
            ${transportOpts}
          }
        }
      }
    '';

  mkSite = name: body: {
    inherit name;
    body = body + "\n" + accessLogBlock;
  };

  publicNames =
    n: lib.unique ([ n ] ++ lib.optional (cfg.dns.hostnames ? ${n}) cfg.dns.hostnames.${n});

  # 1. Lokale VHosts: JEDER aktive Dienst bekommt unverschlüsseltes http://${name}.lan
  lanSites = lib.mapAttrsToList (
    name: meta: mkSite "http://${name}.lan" (mkServiceBlock name meta { isLocal = true; })
  ) enabledServices;

  # 2. Externe WAN-VHosts: public, stream und idp.
  wanServices = lib.filterAttrs (n: m: ia.isWan (accessGroupOf n m)) enabledServices;

  # 2b. `internal`: KEIN WAN-Dienst, aber ein TLS-Hostname mit CIDR-Abort.
  # Vorher blieb `internal` rein auf `.lan` — damit war der dokumentierte
  # Pocket-ID-Bootstrap unmoeglich: Passkey-Registrierung braucht einen Secure
  # Context, und `http://pocket-id.lan` ist keiner (510-ingress-SERVICE.md und
  # 512-pocket-id.nix versprechen beide HTTPS auf {name}.{domain} + Abort).
  # Der Guard in 512 (setupCompleted) haette den Admin sonst in eine Sackgasse
  # geschickt. `mkServiceBlock … { isLocal = true; }` liefert genau das:
  # lanAbort (trustedCidrs) statt forward_auth, kein Strip-Bypass.
  # Nur mit tlsEnabled — ohne TLS gibt es keinen Secure Context, dann bleibt
  # `internal` bewusst auf `.lan`. Ref: Review 2026-10-17, Finding 14.
  internalServices = lib.filterAttrs (n: m: accessGroupOf n m == "internal") enabledServices;

  internalSites = lib.optionals (domain != null && tlsEnabled) (
    lib.concatLists (
      lib.mapAttrsToList (
        n: m:
        lib.concatMap (hostName: [
          (mkSite "http://${hostName}.${domain}" "redir https://{host}{uri} permanent")
          (mkSite "${hostName}.${domain}" ''
            ${tlsDirective}
            ${securityHeaders}
            ${mkServiceBlock n m { isLocal = true; }}
          '')
        ]) (publicNames n)
      ) internalServices
    )
  );

  wanSites = lib.optionals (domain != null) (
    lib.concatLists (
      lib.mapAttrsToList (
        n: m:
        lib.concatMap (
          hostName:
          if tlsEnabled then
            [
              (mkSite "http://${hostName}.${domain}" "redir https://{host}{uri} permanent")
              (mkSite "${hostName}.${domain}" ''
                ${tlsDirective}
                ${securityHeaders}
                ${mkServiceBlock n m { isLocal = false; }}
              '')
            ]
          else
            [
              (mkSite "http://${hostName}.${domain}" (mkServiceBlock n m { isLocal = false; }))
            ]
        ) (publicNames n)
      ) wanServices
    )
  );

  # 3. Landingpage & Dashboard (Split-Horizon)
  landingOn = ing.landing.enable && ing.landing.root != null;
  landingLanRoot = if ing.landing.lanRoot != null then ing.landing.lanRoot else ing.landing.root;

  landingFiles = lib.optionalString landingOn ''
    root * ${toString ing.landing.root}
    file_server
  '';

  landingLanFiles = lib.optionalString landingOn ''
    root * ${toString landingLanRoot}
    file_server
  '';

  landingSites = lib.optionals landingOn (
    [ (mkSite "http://dashboard.lan" "${lanAbort}\n${landingLanFiles}") ]
    # WAN-Apex-Landing nur auf ausdruecklichen Wunsch (Review Finding 10): sie ist
    # unauthentifiziert und ohne CIDR-Abort und listet jeden stream-/public-Dienst
    # mit Hostnamen. `dashboard.lan` oben (LAN, lanAbort) bleibt unabhaengig davon.
    ++ lib.optionals (ing.landing.wanPublic && domain != null && tlsEnabled) [
      (mkSite "http://${domain}" "redir https://{host}{uri} permanent")
      (mkSite domain ''
        ${tlsDirective}
        ${securityHeaders}
        ${landingFiles}
      '')
    ]
    ++ lib.optionals (ing.landing.wanPublic && domain != null && !tlsEnabled) [
      (mkSite "http://${domain}" landingFiles)
    ]
  );

  # 4. Catch-All Abort für unbekannte WAN-Subdomains
  catchAllSites = lib.optionals (domain != null) (
    [ (mkSite "http://*.${domain}" ''respond "Get off my lawn" 404'') ]
    ++ lib.optionals tlsEnabled [
      (mkSite "*.${domain}" ''
        ${tlsDirective}
        respond "Get off my lawn" 404
      '')
    ]
  );

  allSites = lanSites ++ wanSites ++ internalSites ++ landingSites ++ catchAllSites;

  siteNameCounts = lib.foldl' (acc: e: acc // { ${e.name} = (acc.${e.name} or 0) + 1; }) { } allSites;
  duplicateSiteNames = lib.sort builtins.lessThan (
    lib.attrNames (lib.filterAttrs (_: c: c > 1) siteNameCounts)
  );

  caddyConfigStr = ''
    {
      ${globalOptions}
    }

  ''
  + lib.concatMapStrings (e: ''
    ${e.name} {
      ${e.body}
    }
  '') allSites;

  caddyStandalone = (import ../50-core/service-factory.nix { inherit lib config pkgs; }) {
    name = "caddy-media";
    inherit (df.derive "caddy-media" 511) uid; # 5110 — aus der SSoT abgeleitet
    # KEIN mediaGroup: ADR-0000 §4 ist explizit — "Edge ingress (511) and
    # identity (512) never receive GID 5000". 511 serviert keine Medienablage:
    # der Landing-Root kommt aus 518 (pkgs.runCommand -> Nix-Store-Pfad, fuer
    # alle lesbar), alles andere geht per reverse_proxy an den Dienst. Vorher
    # stand hier mediaGroup = true mit einem Kommentar, der §4 als Begruendung
    # zitierte, obwohl §4 genau das verbietet (Review 2026-10-17, Finding 6).
    execStart = "${pkgs.caddy}/bin/caddy run --config /etc/caddy-media/Caddyfile";
    stateDir = "/var/lib/caddy-media";
    profile = "network";
    # CPU/IO/Memory stehen in 50-core/503-policies.nix (SSoT). Hier nur, was NICHT
    # zur Memory-/Ressourcen-Policy gehoert.
    extraConfig = {
      Type = lib.mkDefault "notify";
      # Kein WatchdogSec: Caddy 2.11 sendet READY=1/RELOADING=1/STOPPING=1 über
      # NOTIFY_SOCKET, aber keine WATCHDOG=1-Keepalives (WatchdogSec würde zu
      # periodischen SIGABRT-Restarts führen).
      # Plain statt mkDefault, damit profiles.network (mkDefault "on-failure"/"5s")
      # sauber überschrieben wird ohne Priority-1000-Kollision.
      Restart = "always";
      RestartSec = "2s";
      LimitNOFILE = lib.mkDefault 1048576;
      RuntimeDirectoryMode = "0700";
      ExecReload = "${pkgs.caddy}/bin/caddy reload --config /etc/caddy-media/Caddyfile --adapter caddyfile --address unix//run/caddy-media/admin.sock --force";
    };
  };
in
lib.mkMerge [
  (lib.mkIf ingressActive {
    assertions = [
      {
        assertion = lib.versionAtLeast pkgs.caddy.version "2.11.1";
        message = "[mediNix/511] Caddy >= 2.11.1 required (CVE-2026-27586 mTLS fail-open, CVE-2026-27585 glob matcher bypass); found ${pkgs.caddy.version}.";
      }
      {
        assertion = !(cfg.ingress.tls.acmeHost != null && cfg.ingress.tls.certFile != null);
        message = "[mediNix] Do not set both acmeHost and certFile.";
      }
      {
        assertion =
          cfg.ingress.tls.mode != "custom"
          || (cfg.ingress.tls.certFile != null && cfg.ingress.tls.keyFile != null);
        message = "[mediNix] Custom TLS needs certFile and keyFile.";
      }
      {
        assertion =
          cfg.ingress.auth.mode != "forward-auth"
          || (cfg.authProxyPresent && cfg.ingress.auth.forwardAuthUpstream != "");
        message = ''
          [mediNix] auth.mode = "forward-auth" needs an explicit forward-auth
          upstream (oauth2-proxy, ADR-51) via
          authProxyPresent = true + ingress.auth.forwardAuthUpstream.
          Pocket-ID is an OIDC provider and has NO forward-auth endpoint, so it
          is NOT a valid upstream.
        '';
      }
      {
        assertion = ing.mode != "global" || config.services.caddy.enable;
        message = "[mediNix] ingress.mode = global requires services.caddy.enable.";
      }
      {
        assertion = duplicateSiteNames == [ ];
        message = "[mediNix] Duplicate Caddy site hostnames: ${lib.concatStringsSep ", " duplicateSiteNames}";
      }
      {
        assertion = unresolvedVhosts == [ ];
        message = ''
          [mediNix] ingress.vhosts declares hostnames whose service enable
          flag cannot be resolved: ${lib.concatStringsSep ", " unresolvedVhosts}.
        '';
      }
      {
        # Den Zeichensatz + `/0` + fuehrende Nullen erzwingt bereits der Optionstyp
        # (default.nix). Hier bleibt die SEMANTIK: privates Netz UND sinnvolle
        # Prefix-Grenzen. Vorher pruefte nur ein Praefix-Match (`10\.` …) plus
        # `hasSuffix "/0"` — `10.0.0.0/1` kam damit durch, und `lanAbort`
        # (`not remote_ip …`) haette halb IPv4 in Richtung WAN geoeffnet.
        # Ref: Review 2026-10-17, Finding 4; ausgelagert nach 51-ingress/ingress-access.nix (D-14-02).
        assertion = lib.all ia.isPrivateCidr trustedCidrs;
        message = "[mediNix/511] trustedCidrs enthält Nicht-Private-Netze oder einen zu weiten Prefix (z. B. /1) — Gefahr der WAN-Freischaltung.";
      }
      {
        assertion = cfg.ingress.auth.mode == "forward-auth" || publicWithoutAuth == { };
        message = "[mediNix] public vhost(s) without authentication: ${lib.concatStringsSep ", " (lib.attrNames publicWithoutAuth)}. Set ingress.auth.mode = \"forward-auth\", or acknowledge each with allowUnauthenticated = true.";
      }
      {
        assertion = publicBypassPaths == { };
        message = "[mediNix] public vhost(s) with unauthenticatedPaths (auth bypass): ${lib.concatStringsSep ", " (lib.attrNames publicBypassPaths)}. Remove the paths, switch to accessGroup = \"stream\", or set allowUnauthenticated = true.";
      }
      {
        assertion = (enabledServices == { } && !landingOn) || trustedCidrs != [ ];
        message = "[mediNix] ingress.trustedCidrs is empty but vhosts/landing are enabled. Set your real LAN CIDR(s) — no implicit trust of RFC1918/CGNAT.";
      }
      {
        # S-05 Superset-Invariante: Jeder deklarierte vHost-Bypass in ingress.vhosts.<n> muss in der wirksamen skipPaths-Menge enthalten sein
        assertion = lib.all (
          n:
          let
            vhostBypass = ing.vhosts.${n}.unauthenticatedPaths or [ ];
            m = config.medinix.manifest.${n} or { };
          in
          lib.all (p: lib.elem p (unauthenticatedPathsOf n m)) vhostBypass
        ) (lib.attrNames (ing.vhosts or { }));
        message = "[mediNix/511] S-05 Superset-Invariante verletzt: Ein deklarierter Pfad in ingress.vhosts.<n>.unauthenticatedPaths ist nicht in den wirksamen SkipPaths enthalten!";
      }
      {
        # UDS-Ratsche: Kein Dienst mit uds_socket = true darf jemals über TCP geroutet werden!
        assertion = lib.all (
          n:
          let
            m = enabledServices.${n};
            svcEntry = registry.${n} or { };
            up =
              if (svcEntry.uds_socket or false) then
                "unix/${svcEntry.uds_path}"
              else
                "http://${svcEntry.ip}:${toString m.port}";
          in
          !(svcEntry.uds_socket or false) || lib.hasPrefix "unix/" up
        ) (lib.attrNames enabledServices);
        message = "[mediNix/511] UDS-Ratsche verletzt: Ein als reiner Unix-Domain-Socket deklarierter Dienst (uds_socket = true) wird über TCP geroutet!";
      }
    ]
    ++ (
      let
        # Finding 20 (Review 2026-10-17): `idp` und `stream` sind WAN-offen OHNE
        # Ingress-Auth. `idp` gehoert dem IdP selbst; `stream` nur Diensten, deren
        # Manifest-Eintrag stream deklariert - jede Abweichung braucht die
        # ausdrueckliche Ack `ingress.streamAck`. Geprueft wird die WIRKSAME
        # Zugriffsgruppe (Vhost-Override gewinnt), ueber Manifest UND vhosts.
        names = lib.unique (
          lib.attrNames (config.medinix.manifest or { }) ++ lib.attrNames (cfg.ingress.vhosts or { })
        );
        groupOf = n: accessGroupOf n (config.medinix.manifest.${n} or { });
        declaredOf = n: config.medinix.manifest.${n}.accessGroup or "none";
        idpNames = lib.filter (n: groupOf n == "idp") names;
        unackedStream = lib.filter (
          n: groupOf n == "stream" && declaredOf n != "stream" && !(lib.elem n ing.streamAck)
        ) names;
      in
      [
        {
          assertion = lib.all (n: n == "pocket-id") idpNames;
          message = "[mediNix] accessGroup = \"idp\" is reserved for the IdP itself: ${lib.concatStringsSep ", " idpNames}. Use \"stream\" (app login) or \"public\" + forward_auth.";
        }
        {
          assertion = unackedStream == [ ];
          message = "[mediNix] accessGroup = \"stream\" deviates from the manifest declaration for: ${lib.concatStringsSep ", " unackedStream}. stream is WAN-visible without ingress auth - acknowledge with medinix.ingress.streamAck = [ \"<service>\" ].";
        }
      ]
    );

    services.caddy.globalConfig = lib.mkIf useGlobal globalOptions;

    services.caddy.virtualHosts = lib.mkIf useGlobal (
      lib.listToAttrs (
        map (e: {
          inherit (e) name;
          value = {
            extraConfig = e.body;
          };
        }) allSites
      )
    );

    # Finding 7 (Review 2026-10-17): im Global-Modus haengen wir uns an die
    # HOST-Caddy. Was der Host ueberschreiben koennen muss, steht auf mkDefault.
    # `RuntimeDirectory` bleibt hart: unser Admin-Endpoint zeigt auf
    # `unix//run/caddy/admin.sock` (siehe `adminEndpoint` oben) - biegt der Host
    # das um, laeuft der Socket ins Leere. `auto_https off` in der globalConfig
    # ist ebenfalls funktional (TLS kommt aus 514/ACME), siehe `ingress.mode`.
    systemd.services.caddy = lib.mkIf useGlobal {
      serviceConfig = {
        Type = lib.mkDefault "notify";
        LimitNOFILE = lib.mkDefault 1048576;
        OOMScoreAdjust = lib.mkDefault (-900);
        RuntimeDirectory = "caddy";
        RuntimeDirectoryMode = lib.mkDefault "0700";
      };
    };

    environment.etc."caddy-media/Caddyfile" = lib.mkIf (!useGlobal) {
      text = caddyConfigStr;
    };

    networking.firewall.allowedTCPPorts =
      lib.mkIf (!useGlobal && cfg.hostIntegration.firewall == "managed")
        (
          if tlsEnabled then
            [
              80
              443
            ]
          else
            [ 80 ]
        );
    networking.firewall.allowedUDPPorts = lib.mkIf (
      !useGlobal && cfg.hostIntegration.firewall == "managed" && tlsEnabled
    ) [ 443 ];
  })

  (lib.mkIf (ingressActive && !useGlobal) caddyStandalone)
  (lib.mkIf (ingressActive && !useGlobal) {
    systemd.services.caddy-media.reloadTriggers = [
      config.environment.etc."caddy-media/Caddyfile".source
    ];
  })

  (lib.mkIf (ingressActive && ing.tls.acmeHost != null) {
    users.groups.caddy = { };
    security.acme.certs.${ing.tls.acmeHost}.reloadServices =
      if useGlobal then [ "caddy.service" ] else [ "caddy-media.service" ];
  })

  (lib.mkIf (ingressActive && !useGlobal && ing.tls.acmeHost != null) {
    users.users.caddy-media.extraGroups = [ "caddy" ];
  })

  # Caddy-User (global = caddy, standalone = caddy-media) in alle UDS-Service-Gruppen
  (lib.mkIf ingressActive (
    let
      caddyUser = if useGlobal then "caddy" else "caddy-media";
      udsServices = lib.filterAttrs (_: svc: svc.uds_socket or false) registry;
    in
    {
      users.users.${caddyUser}.extraGroups = lib.mkAfter (lib.attrNames udsServices);
    }
  ))
]
```

@@FILE path="512-pocket-id.nix" lang="nix" role="mod" status="active" lines=258 bytes=10918 src=1-258 bundle=1931-2188>>
```nix
# ---
# id: "pocket-id"
# num: 512
# title: "Pocket ID — self-hosted OIDC IdP (native systemd)"
# status: active
# anchors: ["least-privilege", "separation-of-concerns", "defense-in-depth", "design-by-contract"]
# upstream: "github:pocket-id/pocket-id"
# changelog: "https://github.com/pocket-id/pocket-id/releases"
# version_source: "nixpkgs"
# provides: ["pocket-id"]
# requires: ["ingress-access", "framework", "service-factory"]
# package: "pocket-id"
# ---
# 51-ingress/512-pocket-id.nix — Pocket ID OIDC IdP
# ADR-51: Pocket ID = OIDC Provider (512, Port 5120, UID 5120).
#
# Contract with 511 (ADR-5110 / master plan 2026-09-01):
#   512 delivers: process + 127.0.0.1:port + optional ingress.vhosts entry.
#   511 delivers: TLS, templates, forward_auth, abort, .lan, catch-all.
#   512 never writes services.caddy.* / Caddyfiles / ACME / DNS.
#
# Activation is explicit:
#   medinix.pocketId.enable = true
# Silent "forward-auth => start Pocket-ID" is gone. That collided with 511:
#   forward-auth is legal with an external auth proxy and Pocket-ID off.
# Local IdP path: pocketId.enable = true, forwardAuthUpstream empty
#   → 511 renders NO forward_auth at all (there is no local proxy). Pocket-ID is
#     an OIDC OP and has NO forward-auth endpoint, so it can never be the
#     upstream — 511 asserts exactly that. (This comment claimed
#     "511 targets 127.0.0.1:<pocket-id-port>" until 2026-10-17.)
# External path: authProxyPresent + non-empty forwardAuthUpstream (517, port 5170)
#   → 512 stays off unless explicitly enabled.
#
# Exposure (browser vs. Caddy):
#   Caddy forward_auth talks to the AUTH PROXY, never to Pocket-ID itself:
#   517 oauth2-proxy on 127.0.0.1:5170 (5120 is Pocket-ID's own OIDC port).
#   The login UI / OIDC redirect needs a hostname the *browser* can reach.
#   Default accessGroup=idp: HTTPS on the wildcard, no forward_auth (deadlock),
#   no CIDR abort. Override via medinix.ingress.vhosts."pocket-id".accessGroup:
#     "idp"      — WAN login (default, mkDefault)
#     "internal" — only trustedCidrs
#     "none"     — no vhost at all (forward_auth to loopback still works)
{
  lib,
  pkgs,
  config,
  ...
}:

let
  cfg = config.medinix;
  ing = cfg.ingress;
  svc = (import ../50-core/500-framework.nix { inherit lib; }).services."pocket-id";
  ia = import ./ingress-access.nix { inherit lib; };

  externalAuth = (cfg.authProxyPresent or false) && ((ing.auth.forwardAuthUpstream or "") != "");

  # Effektive Exposure von pocket-id. 511/513/515/518 loesen die Zugriffsgruppe
  # ueber 51-ingress/ingress-access.nix auf (Vhost-Override gewinnt, sonst Manifest).
  # Die Guards unten MUESSEN dieselbe Groesse lesen: vorher prueften sie
  # `pocketId.exposure` (die deklarierte Policy) — ein Host-Override
  # `ingress.vhosts."pocket-id".accessGroup = "idp"` bei
  # `pocketId.exposure = "internal"` oeffnete /setup damit still im WAN.
  # Ref: Review 2026-10-17, Finding 2.
  effectiveExposure = ia.accessGroupOf cfg "pocket-id" (config.medinix.manifest."pocket-id" or { });

  # Port aus dem forward-auth-Upstream ziehen. Der Vergleich muss Schema
  # (`http://`), `localhost` und Trailing-Slash tolerieren — vorher stand hier
  # ein exakter String-Vergleich gegen "127.0.0.1:5120", und genau das
  # dokumentierte Format (http://127.0.0.1:5170, 510-ingress-SERVICE.md) kam
  # daran vorbei. Ref: Review 2026-10-17, Finding 3.
  upstreamPort = lib.last (
    lib.splitString ":" (
      lib.removeSuffix "/" (
        lib.removePrefix "https://" (lib.removePrefix "http://" ing.auth.forwardAuthUpstream)
      )
    )
  );

  # No more implicit enable from auth.mode. Fail-closed, matches 511.
  active = cfg.pocketId.enable;
  encCred = cfg.pocketId.encryptionKeyCredential or null;
  encCredSet = encCred != null && encCred != "";

in
{
  options.medinix.pocketId.exposure = lib.mkOption {
    type = lib.types.enum [
      "idp"
      "internal"
      "none"
    ];
    default = "idp";
    description = ''
      How 511 publishes pocket-id when the service is enabled.

      - idp: public hostname, no forward_auth, no LAN-abort (browser login / OIDC).
      - internal: same hostname, abort outside ingress.trustedCidrs.
      - none: do not register an ingress vhost. Caddy may still reach
        127.0.0.1:<port> for forward_auth; users cannot open the IdP in a browser
        via {name}.{domain} or {name}.lan.

      This option only writes medinix.ingress.vhosts."pocket-id".accessGroup
      as mkDefault. A host-level vhosts."pocket-id".accessGroup wins.
    '';
  };

  # RT-2 (first-run race) — dieselbe Sperre wie 552/553, hier fuer den IdP
  # selbst: Pocket-ID oeffnet /setup BIS der erste Account existiert, und der
  # erste Besucher wird dabei der Admin ("if its the first user after a initial
  # setup, it will be the admin user", upstream Issue #1275). Pocket-ID ist der
  # IdP hinter forward_auth — eine Uebernahme ist damit eine Uebernahme des
  # ganzen Stacks, nicht nur einer App.
  options.medinix.pocketId.setupCompleted = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Ack, dass der erste Pocket-ID-Admin (mit Passkey) angelegt ist.
      Bootstrap-Reihenfolge:
        1. exposure = "internal"  (LAN-only, CIDR-Abort)
        2. {name}.{domain}/setup im Browser oeffnen, Admin + Passkey anlegen
        3. setupCompleted = true
        4. exposure = "idp"
    '';
  };

  config = lib.mkMerge [
    {
      medinix.manifest.pocket-id = {
        enable = active;
        num = 512;
        accessGroup = cfg.pocketId.exposure;
        ui = {
          title = "Pocket ID";
          description = "OIDC Identity Provider";
          icon = "pocket-id";
          group = "Security";
          showOnLanding = cfg.pocketId.exposure == "idp";
        };
        monitoring = {
          enable = active;
          type = "http";
          healthPath = "/";
          expectedStatus = 200;
        };
        ops = {
          priority = "high";
          ramBudget = "256M";
          notes = "OIDC Identity Provider.";
        };
        sources = {
          upstream = "https://pocketid.org/docs/";
          repo = "https://github.com/pocket-id/pocket-id";
          nixos = "https://search.nixos.org/options?query=services.pocket-id";
        };
      };
    }

    (lib.mkIf (cfg.enable && active) {
      assertions = [
        {
          assertion = encCredSet;
          message = ''
            [mediNix/512] pocketId.enable = true requires medinix.pocketId.encryptionKeyCredential.
            Set it to a sealed systemd-creds blob for ENCRYPTION_KEY (ADR-52), e.g.:
              echo -n "$(openssl rand -base64 32)" | sudo systemd-creds encrypt --name=encryption-key --with-key=tpm2+host - /var/lib/medinix/secrets/encryption-key.encrypted
            Pocket-ID v2 refuses to start without ENCRYPTION_KEY; plaintext values in settings/store are forbidden.
          '';
        }
        {
          assertion =
            !(
              ing.auth.mode == "forward-auth"
              && externalAuth
              && cfg.pocketId.enable
              && upstreamPort == toString svc.port
            );
          message = ''
            [mediNix] Pocket-ID is enabled and authProxyPresent points forwardAuthUpstream
            (port ${upstreamPort}) back at 127.0.0.1:${toString svc.port}. Pick one owner:
            local Pocket-ID (no local forward-auth proxy) or an external proxy
            (different upstream port). Scheme/trailing slash are tolerated here.
            Ref: ADR-51 / 51-ingress contracts.authentication
          '';
        }
        {
          assertion = cfg.pocketId.exposure != "idp" || ing.enable;
          message = ''
            [mediNix] pocketId.exposure = "idp" publishes pocket-id.{domain} through 511,
            but ingress is disabled. Either enable medinix.ingress or set
            pocketId.exposure = "none" (loopback-only IdP).
          '';
        }
        {
          # Der Guard prueft die WIRKSAME Exposure (`effectiveExposure`), nicht
          # `pocketId.exposure`. Vorher umging ein Host-Override
          # (`ingress.vhosts."pocket-id".accessGroup = "idp"` bei
          # `exposure = "internal"`) den Guard vollstaendig: /setup war im WAN
          # offen, der erste Besucher wurde IdP-Admin.
          # `isWan` deckt public/stream/idp — jede WAN-Klasse zaehlt hier.
          # Ref: Review 2026-10-17, Finding 2.
          assertion = !(ia.isWan effectiveExposure) || cfg.pocketId.setupCompleted;
          message = ''
            [mediNix] pocket-id is WAN-exposed (effective accessGroup =
            "${effectiveExposure}", declared exposure = "${cfg.pocketId.exposure}"),
            but the first-run /setup page is still OPEN — the first visitor becomes
            the IdP admin, and with it the admin of every forward_auth service.

            Bootstrap: set exposure = "internal" (LAN-only + CIDR abort), create the
            admin + passkey at {name}.{domain}/setup, then set
            pocketId.setupCompleted = true and switch exposure back to "idp".

            Ref: ADR-51 / RT-2 (same guard as 552/553).
          '';
        }
      ];

      services.pocket-id = {
        enable = true;
        settings = {
          UNIX_SOCKET = svc.uds_path;
          UNIX_SOCKET_MODE = "0660";
          TRUST_PROXY = true;
        };
        user = "pocket-id";
      };

      # Hardening: network profile. Loopback-only — Caddy is the only WAN face.
      systemd.services.pocket-id = (import ../50-core/service-factory.nix { inherit lib config pkgs; }) {
        name = "pocket-id";
        ownsAccount = false; # users.users.pocket-id besitzt die Engine (UPG)
        inherit (svc) stateDir;
        profile = "network";
        hardeningOnly = true;
        extraConfig = {
          RuntimeDirectory = "pocket-id";
          RuntimeDirectoryMode = "0770";
          # UMask kommt vom Upstream-Modul (0077) - Dateien bleiben streng.
          # Den Socket gibt UNIX_SOCKET_MODE = "0660" fuer Gruppe caddy frei.
          StateDirectoryMode = "0700";
          RestrictNetworkInterfaces = [ "lo" ];
          ReadWritePaths = [ svc.stateDir ];
          LoadCredentialEncrypted = lib.optional encCredSet "encryption-key:${encCred}";
          Environment = lib.optional encCredSet "ENCRYPTION_KEY_FILE=%d/encryption-key";
        };
      };
    })
  ];
}

# Gold-Standard (ADR-51):
# - Pocket ID is the OIDC IdP; 511 decides if/when a forward_auth upstream exists
#   (Pocket-ID itself is never one)
# - Port 5120 is loopback-only; no TLS/DNS/Caddyfile logic in this file
# - enable is explicit; forward-auth no longer implies a local IdP
# - vhost class idp = deadlock shield; exposure is a declared policy
# - UPG: Primaergruppe = pocket-id (UID/GID 5120); media (GID 5000) nur als
#   supplementary group. users.users.pocket-id besitzt die Engine.
```

@@FILE path="513-ddns.nix" lang="nix" role="mod" status="active" lines=507 bytes=19172 src=1-507 bundle=2193-2699>>
```nix
# ---
# id: "ddns"
# num: 513
# title: "Anchor DDNS — wan + lan A, wildcard/apex CNAME to wan (organ of 511)"
# status: active
# anchors: ["least-privilege", "defense-in-depth", "separation-of-concerns", "design-by-contract"]
# upstream: "intern"
# provides: ["ddns"]
# requires: ["service-factory", "ingress-access"]
# ---
# Orchestrator. Spricht NUR mit dem DNS-Provider (Cloudflare) und dem
# Router-Adapter (über medinix._internal.ddns.routerScripts).
# Weiß nichts über Speedport, OpenWrt oder Fritzbox — das ist im Adapter.
#
# Zwei Services:
#   cloudflare-ddns.service           → check (alle ddns.interval, idempotent)
#   cloudflare-ddns-reconnect.service → reconnect (05:00, EIN Reconnect, kein Retry)
#
# Login-Budget Speedport: 1 (reconnect) + N (checks) — kein Polling, keine
# Retry-Schleife im Orchestrator. Adapter macht alles in EINER Login-Session.
{
  lib,
  pkgs,
  config,
  ...
}:

let
  cfg = config.medinix;
  ddns = cfg.dns.ddns;
  df = import ../50-core/500-framework.nix { inherit lib; };
  cfStateDir = "/var/lib/cloudflare-ddns";
  cfUid = (df.derive "cloudflare-ddns" 513).uid; # 5130
  domain = if cfg.host.domain != null then cfg.host.domain else cfg.domain;
  zone = if ddns.zone != null then ddns.zone else domain;

  ia = import ./ingress-access.nix { inherit lib; };
  manifest = config.medinix.manifest or { };

  wanManifestLabels = lib.attrNames (
    lib.filterAttrs (n: m: m.enable && ia.isWan (ia.accessGroupOf cfg n m)) manifest
  );
  wanVhostLabels = lib.filter (n: ia.isWan (ia.accessGroupOf cfg n (manifest.${n} or { }))) (
    lib.attrNames (cfg.ingress.vhosts or { })
  );
  aliases = cfg.dns.hostnames or { };
  ownedLabels = lib.unique (wanManifestLabels ++ wanVhostLabels ++ lib.attrValues aliases);

  reservedLabels = [
    "wan"
    "lan"
    "*"
    "@"
  ];

  isProtectedLabel =
    n:
    n == ""
    || builtins.elem n reservedLabels
    || (zone != null && n == zone)
    || lib.hasPrefix "_acme-challenge" n;

  pruneNames = lib.filter (n: !isProtectedLabel n) ownedLabels;
  pruneFqdns = lib.optionals (domain != null) (map (n: "${n}.${domain}") pruneNames);
  pruneNamesStr = builtins.concatStringsSep " " pruneFqdns;

  credPath = ddns.cloudflareTokenCredential or null;

  # Vom Router-Adapter bereitgestellte Skripte (siehe 513-router-adapter-speedport.nix).
  # Leer = kein Router-Adapter konfiguriert → check nutzt externen Fallback.
  routerScripts = config.medinix._internal.ddns.routerScripts;
  hasReconnect = routerScripts ? reconnect;

  # ── Der gemeinsame Script-Generator ─────────────────────────────────────
  # Parametrisiert nach "check" oder "reconnect".
  # Generiert den Unit-Script-String inline, damit NixOS Tests den Payload
  # direkt auf c.systemd.services.cloudflare-ddns.script greppen können.
  mkDdnsScript = action: ''
    set -euo pipefail
    ACTION="${action}"

    # ── 1. IP vom Adapter holen ────────────────────────────────────────────
    if [ "$ACTION" = "reconnect" ]; then
      ${
        if hasReconnect then
          ''
            if ! WAN_IP=$("${routerScripts.reconnect}"); then
              echo "FATAL: router-adapter reconnect failed" >&2
              exit 1
            fi
          ''
        else
          ''
            echo "FATAL: reconnect requested but no router adapter configured" >&2
            exit 1
          ''
      }
    else
      ${
        if routerScripts ? check then
          ''
            if ! WAN_IP=$("${routerScripts.check}"); then
              echo "FATAL: router-adapter check failed" >&2
              exit 1
            fi
          ''
        else if ddns.wanIp.provider == "command" then
          ''
            ${ddns.wanIp.command or ""}
            if [ -z "''${WAN_IP:-}" ]; then
              echo "FATAL: custom command did not set WAN_IP" >&2
              exit 1
            fi
          ''
        else
          ''
            # Fallback: externe IP-Ermittlung
            WAN_IP=""
            for url in https://ifconfig.me https://api.ipify.org; do
              candidate=$(curl -s4 --fail-with-body "$url" || true)
              if printf '%s' "$candidate" | grep -Eq '^[0-9]{1,3}(\.[0-9]{1,3}){3}$'; then
                WAN_IP="$candidate"
                break
              fi
            done
            if [ -z "$WAN_IP" ]; then
              echo "FATAL: no WAN IP from external providers" >&2
              exit 1
            fi
          ''
      }
    fi

    # ── 2. IP validieren (doppelt — Adapter hat schon validiert) ────────────
    if ! printf '%s' "$WAN_IP" | grep -Eq '^(25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])(\.(25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])){3}$'; then
      echo "FATAL: invalid IPv4: '$WAN_IP'" >&2
      exit 1
    fi
    case "$WAN_IP" in
      0.*|10.*|127.*|169.254.*|192.168.*|172.1[6-9].*|172.2[0-9].*|172.3[01].*)
        echo "FATAL: non-public IPv4: $WAN_IP" >&2
        exit 1
        ;;
    esac

    # ── 2b. Gegenprobe: gemeldete IP vs. beobachtete oeffentliche IP ────────
    # Ersetzt die Stale-History-Pruefung aus Nix-Grok (dort: ddclient's
    # updates.json) ohne deren Cache: mediNix liest keinen Verlauf, sondern
    # vergleicht den GEMELDETEN Wert mit einem unabhaengigen Beobachter. Drift
    # wird dadurch laut (OnFailure -> ntfy), statt still einen falschen
    # A-Record zu schreiben — der Fall, den ein Router-Cache erzeugt.
    # Kein Beobachter erreichbar = nur Warnung: ein Netzproblem darf den Sync
    # nicht blockieren. Abschaltbar ueber dns.ddns.wanIp.verify = false.
    if [ "${if ddns.wanIp.verify then "1" else "0"}" = "1" ]; then
      OBSERVED=""
      for url in https://ifconfig.me/ip https://api.ipify.org; do
        candidate=$(curl -s4 --fail-with-body --max-time 10 "$url" || true)
        if printf '%s' "$candidate" | grep -Eq '^(25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])(\.(25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])){3}$'; then
          OBSERVED="$candidate"
          break
        fi
      done
      if [ -z "$OBSERVED" ]; then
        echo "WARN: verify aktiv, aber kein Beobachter erreichbar — Gegenprobe uebersprungen" >&2
      elif [ "$OBSERVED" != "$WAN_IP" ]; then
        echo "FATAL: IP-Drift — Adapter meldet $WAN_IP, beobachtet $OBSERVED. Kein DNS-Schreibvorgang." >&2
        exit 1
      else
        echo "Gegenprobe OK: $WAN_IP == beobachtet"
      fi
    fi

    echo "Adapter $ACTION delivered WAN_IP=$WAN_IP"

    # ── 3. Cloudflare-Update ────────────────────────────────────────────────
    ZONE="${zone}"
    PRUNE_NAMES="${pruneNamesStr}"
    STATE_FILE="${cfStateDir}/state.json"
    SCHEMA="anchor-v1"

    if [ -z "''${CREDENTIALS_DIRECTORY:-}" ] || [ ! -f "$CREDENTIALS_DIRECTORY/cf-ddns-token" ]; then
      echo "FATAL: sealed cf-ddns-token missing." >&2
      exit 1
    fi
    TOKEN_FILE="$CREDENTIALS_DIRECTORY/cf-ddns-token"

    if grep -q "^CF_DNS_API_TOKEN=" "$TOKEN_FILE"; then
      TOKEN=$(grep "^CF_DNS_API_TOKEN=" "$TOKEN_FILE" | cut -d'=' -f2-)
    elif grep -q "^CF_API_TOKEN=" "$TOKEN_FILE"; then
      TOKEN=$(grep "^CF_API_TOKEN=" "$TOKEN_FILE" | cut -d'=' -f2-)
    else
      TOKEN=$(cat "$TOKEN_FILE")
    fi

    (umask 077; printf '%s' "$TOKEN" > "$RUNTIME_DIRECTORY/cf-token")
    AUTH=(--variable token@"$RUNTIME_DIRECTORY/cf-token" --expand-header "Authorization: Bearer {{token:trim}}")
    unset TOKEN

    ZONE_ID=$(curl -s --fail-with-body "''${AUTH[@]}" -X GET "https://api.cloudflare.com/client/v4/zones?name=$ZONE" \
      -H "Content-Type: application/json" | jq -e -r 'if .success then .result[0].id else empty end')

    if [ "$ZONE_ID" = "null" ] || [ -z "$ZONE_ID" ]; then
      echo "FATAL: Could not find Zone ID for $ZONE." >&2
      exit 1
    fi

    cf() {
      local method="$1" url="$2" data="''${3:-}"
      if [ -n "$data" ]; then
        curl -s --fail-with-body "''${AUTH[@]}" -X "$method" "$url" \
          -H "Content-Type: application/json" \
          --data "$data"
      else
        curl -s --fail-with-body "''${AUTH[@]}" -X "$method" "$url" \
          -H "Content-Type: application/json"
      fi
    }

    update_record() {
      local record_name="$1"
      local rtype="$2"
      local content="$3"
      local proxied="false"

      echo "Ensuring $record_name $rtype -> $content"

      local search_types="A AAAA CNAME"
      for stype in $search_types; do
        if [ "$stype" = "$rtype" ]; then continue; fi
        local records
        records=$(cf GET "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records?name=$record_name&type=$stype")
        if echo "$records" | jq -e '.success' > /dev/null; then
          for id in $(echo "$records" | jq -r '.result[] | select(.comment == "managed-by=mediNix-core/513") | .id'); do
            echo "  Deleting conflicting $stype $id"
            cf DELETE "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records/$id" > /dev/null
          done
        fi
      done

      local record_info
      record_info=$(cf GET "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records?name=$record_name&type=$rtype")
      local record_id current_content current_proxied
      record_id=$(echo "$record_info" | jq -r '.result[0].id // empty')
      current_content=$(echo "$record_info" | jq -r '.result[0].content // empty')
      current_proxied=$(echo "$record_info" | jq -r '.result[0].proxied // false')

      local payload
      payload=$(jq -n \
        --arg type "$rtype" \
        --arg name "$record_name" \
        --arg content "$content" \
        --argjson proxied "$proxied" \
        '{type:$type,name:$name,content:$content,ttl:1,proxied:$proxied,comment:"managed-by=mediNix-core/513"}')

      if [ -z "$record_id" ]; then
        echo "  Creating..."
        echo "$payload" | jq -c . >/dev/null
        cf POST "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records" "$payload" | jq -e '.success' > /dev/null
      elif [ "$current_content" != "$content" ] || [ "$current_proxied" != "false" ]; then
        echo "  Updating ($current_content proxied=$current_proxied)..."
        cf PUT "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records/$record_id" "$payload" | jq -e '.success' > /dev/null
      else
        echo "  Already correct."
      fi
    }

    prune_label() {
      local record_name="$1"
      local stype id records
      for stype in A AAAA CNAME; do
        records=$(cf GET "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records?name=$record_name&type=$stype")
        if ! echo "$records" | jq -e '.success' > /dev/null; then
          continue
        fi
        for id in $(echo "$records" | jq -r '.result[] | select(.comment == "managed-by=mediNix-core/513") | .id'); do
          echo "  Pruning leftover $stype $record_name ($id)"
          cf DELETE "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records/$id" > /dev/null
        done
        local foreign
        foreign=$(echo "$records" | jq -r '[.result[] | select(.comment != "managed-by=mediNix-core/513")] | length')
        if [ "''${foreign:-0}" != "0" ]; then
          echo "  Kept $foreign foreign $stype record(s) at $record_name - not ours, not touched" >&2
        fi
      done
    }

    update_record "wan.$ZONE" "A" "$WAN_IP"
    update_record "*.$ZONE" "CNAME" "wan.$ZONE"
    update_record "$ZONE" "CNAME" "wan.$ZONE"
    for n in $PRUNE_NAMES; do
      [ -z "$n" ] && continue
      prune_label "$n"
    done

    jq -n --arg wan "$WAN_IP" --arg schema "$SCHEMA" \
      '{wan:$wan,schema:$schema}' > "$STATE_FILE"

    echo "DDNS anchor sync completed (schema $SCHEMA)."
  '';

in
{
  options.medinix._internal.ddns.routerScripts = lib.mkOption {
    type = lib.types.attrsOf lib.types.path;
    default = { };
    internal = true;
    description = ''
      Vom Router-Adapter (z. B. 513-router-adapter-speedport.nix) bereitgestellte
      Skripte. Schlüssel "check" und "reconnect". Leer = kein Router-Adapter.
    '';
  };

  config = lib.mkIf (cfg.enable && cfg.dns.mode == "standalone" && ddns.enable) {

    assertions = [
      {
        assertion = credPath != null;
        message = ''
          [mediNix/513] DDNS is on but no dedicated Cloudflare credential was set.
          Set dns.ddns.cloudflareTokenCredential (its OWN token, NOT the ACME one).
          dns.ddns.tokenFile is not accepted. Ref: ADR-51.
        '';
      }
      {
        assertion = (ddns.tokenFile or null) == null;
        message = ''
          [mediNix/513] dns.ddns.tokenFile is rejected. Seal the token with
          systemd-creds and point acmeCredential / cloudflareTokenCredential
          at the .cred blob.
        '';
      }
      {
        assertion = zone != null;
        message = ''
          [mediNix/513] DDNS is enabled but neither dns.ddns.zone nor medinix.domain is set.
          Ref: ADR-51
        '';
      }
      {
        assertion = ddns.wanIp.provider != "command" || ddns.wanIp.command != null;
        message = "[mediNix/513] wanIp.provider = \"command\" requires wanIp.command != null.";
      }
      {
        assertion = ddns.wanIp.provider != "speedport" || hasReconnect;
        message = ''
          [mediNix/513] wanIp.provider = "speedport", aber kein Router-Adapter
          aktiv. Bitte 513-router-adapter-speedport.nix importieren.
        '';
      }
    ];

    # ── Drift-Check (alle ddns.interval) ──────────────────────────────────
    systemd.services.cloudflare-ddns = lib.mkMerge [
      ((import ../50-core/service-factory.nix { inherit lib config pkgs; }) {
        name = "cloudflare-ddns";
        uid = cfUid;
        profile = "network";
        stateDir = cfStateDir;
        hardeningOnly = true;
        extraConfig = {
          Type = "oneshot";
          RuntimeDirectoryMode = "0700";
          NoExecPaths = [ "/" ];
          ExecPaths = [ "/nix/store" ];
        }
        //
          lib.optionalAttrs
            (
              (credPath != null)
              || (ddns.wanIp.provider == "speedport" && ddns.wanIp.speedportPasswordCredential != null)
            )
            {
              LoadCredentialEncrypted =
                (lib.optional (credPath != null) "cf-ddns-token:${credPath}")
                ++ (lib.optional (
                  ddns.wanIp.provider == "speedport" && ddns.wanIp.speedportPasswordCredential != null
                ) "speedport-password:${ddns.wanIp.speedportPasswordCredential}");
            }
        //
          lib.optionalAttrs (ddns.wanIp.provider == "speedport" && ddns.wanIp.speedportPasswordFile != null)
            {
              LoadCredential = [ "speedport-password:${ddns.wanIp.speedportPasswordFile}" ];
            };
      })
      {
        description = "mediNix 513 DDNS — drift check";
        wantedBy = [ "multi-user.target" ];
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];

        path = [
          pkgs.curl
          pkgs.jq
          pkgs.iproute2
          pkgs.gawk
          pkgs.gnugrep
        ];

        script = mkDdnsScript "check";

        unitConfig = {
          OnFailure = [ "alert-ntfy@%p.service" ];
        };

        serviceConfig = {
          # BEWUSST kein Restart: verhindert Lockout/Retry-Sturm bei Router- oder CF-Ausfall.
          # Fehlschlag → ntfy (OnFailure). Der naechste Intervall-Timer prueft erneut.
          Restart = "no";
        };
      }
    ];

    # ── Zwangstrennung (05:00, nur mit Router-Adapter) ────────────────────
    systemd.services.cloudflare-ddns-reconnect = lib.mkIf hasReconnect (
      lib.mkMerge [
        ((import ../50-core/service-factory.nix { inherit lib config pkgs; }) {
          name = "cloudflare-ddns-reconnect";
          uid = cfUid;
          profile = "network";
          stateDir = cfStateDir;
          hardeningOnly = true;
          extraConfig = {
            Type = "oneshot";
            RuntimeDirectoryMode = "0700";
            NoExecPaths = [ "/" ];
            ExecPaths = [ "/nix/store" ];
            # Kein Parallel-Check — sonst zwei CF-Calls mit evtl. verschiedenen IPs.
            Conflicts = [ "cloudflare-ddns.service" ];
          }
          // lib.optionalAttrs ((credPath != null) || (ddns.wanIp.speedportPasswordCredential != null)) {
            LoadCredentialEncrypted =
              (lib.optional (credPath != null) "cf-ddns-token:${credPath}")
              ++ (lib.optional (
                ddns.wanIp.speedportPasswordCredential != null
              ) "speedport-password:${ddns.wanIp.speedportPasswordCredential}");
          }
          // lib.optionalAttrs (ddns.wanIp.speedportPasswordFile != null) {
            LoadCredential = [ "speedport-password:${ddns.wanIp.speedportPasswordFile}" ];
          };
        })
        {
          description = "mediNix 513 DDNS — forced reconnect at 05:00";
          wantedBy = [ ]; # nur per Timer
          after = [ "network-online.target" ];
          wants = [ "network-online.target" ];

          path = [
            pkgs.curl
            pkgs.jq
            pkgs.iproute2
            pkgs.gawk
            pkgs.gnugrep
          ];

          script = mkDdnsScript "reconnect";

          unitConfig = {
            OnFailure = [ "alert-ntfy@%p.service" ];
          };

          serviceConfig = {
            # BEWUSST kein Restart: verhindert Doppel-Reconnect bei CF-Fehler.
            # Fehlschlag → ntfy (OnFailure). 4h-Check zieht IP später nach.
            Restart = "no";
            TimeoutStartSec = "180s";
          };
        }
      ]
    );

    # ── Timer ─────────────────────────────────────────────────────────────
    systemd.timers.cloudflare-ddns = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnUnitActiveSec = ddns.interval;
        OnBootSec = "5m";
        Persistent = true;
      };
    };

    systemd.timers.cloudflare-ddns-reconnect = lib.mkIf hasReconnect {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = ddns.reconnect.time;
        Persistent = false; # NICHT nachholen
        AccuracySec = "1s";
      };
    };

    # ── User/Group/StateDir ──────────────────────────────────────────────
    users.groups.cloudflare-ddns = {
      gid = cfUid;
    };
    users.users.cloudflare-ddns = {
      uid = cfUid;
      group = "cloudflare-ddns";
      isSystemUser = true;
      home = cfStateDir;
      createHome = true;
    };

    medinix.factoryUnits."cloudflare-ddns" = {
      uid = cfUid;
      stateDir = cfStateDir;
    };
  };
}
```

@@FILE path="513-router-adapter-speedport.nix" lang="nix" role="mod" status="active" lines=213 bytes=8831 src=1-213 bundle=2704-2916>>
```nix
# ---
# id: "router-adapter-speedport"
# num: 513
# title: "Speedport Smart 4 — Router-Adapter für 513-ddns"
# status: active
# anchors: ["separation-of-concerns", "defensive-programming"]
# upstream: "intern"
# provides: ["router-adapter-speedport"]
# requires: ["ddns"]
# ---
# Reiner Hardware-Übersetzer. Weiß NICHTS über Cloudflare, DNS-Records oder
# Timer — das ist Aufgabe von 513-ddns.nix.
#
# Vertrag:
#   routerScripts.check     → stdout = aktuelle WAN-IPv4, exit 0/1
#   routerScripts.reconnect → stdout = neue WAN-IPv4, exit 0/1
#
# Beide Aktionen laufen in EINER Login-Session via speedport-api.
# Kein Dauerpolling, keine Retry-Schleife mit neuen Logins.
# Login-Budget: 1 pro Aufruf.
#
# Reconnect-Ablauf (EIN Login):
#   sp.login() → alte IP + Uptime lesen → try: sp.reconnect()
#   → 25s asyncio.sleep (15s Reset + 10s Puffer)
#   → bis zu 3× Status-Read (gleiche Session, KEIN neuer Login)
#   → Erfolg = new_up > old_up und gültige IPv4 → neue IP auf stdout
#   → new_up < old_up → FATAL
#   → new_ip == old_ip bei new_up > old_up → WARN, trotzdem exit 0 mit IP
#   → Fehlschlag = exit 1 → OnFailure → alert-ntfy
{
  lib,
  pkgs,
  config,
  ...
}:

let
  cfg = config.medinix;
  ddns = cfg.dns.ddns;

  # speedport-api 0.6.0 komplett inline gebaut (kein separates Helfer-Modul mehr)
  speedportPkg = pkgs.python312Packages.buildPythonPackage rec {
    pname = "speedport-api";
    version = "0.6.0";
    pyproject = true;
    src = pkgs.fetchPypi {
      inherit pname version;
      hash = "sha256-QVewcFQeSfhSNHE++jEVI9ZWTew5hfl9Un47//oIx6c=";
    };
    build-system = [ pkgs.python312Packages.setuptools ];
    propagatedBuildInputs = [
      pkgs.python312Packages.aiohttp
      pkgs.python312Packages.pycryptodome
    ];
    doCheck = false;
  };

  pythonEnv = pkgs.python312.withPackages (_: [ speedportPkg ]);

  speedportClient = pkgs.writeText "speedport-client.py" ''
    import asyncio
    import sys
    from pathlib import Path
    import aiohttp
    from speedport import Speedport
    from speedport.exceptions import LoginPausedError, LoginException

    async def main():
        if len(sys.argv) != 4:
            print("usage: speedport-adapter <check|reconnect> <host> <pw-file>", file=sys.stderr)
            sys.exit(2)

        action, router, pw_file = sys.argv[1], sys.argv[2], Path(sys.argv[3])
        try:
            pw = pw_file.read_text().strip()
        except Exception as e:
            print(f"FATAL: cannot read password file {pw_file}: {e}", file=sys.stderr)
            sys.exit(1)

        sp = Speedport(router, pw, pause_time=0)
        try:
            await asyncio.wait_for(sp.create(), timeout=20.0)
        except asyncio.TimeoutError:
            print(f"FATAL: Speedport connection timeout (Router {router} nicht erreichbar nach 20s)", file=sys.stderr)
            sys.exit(1)
        except (aiohttp.ClientError, ConnectionError, OSError) as e:
            print(f"FATAL: Speedport unreachable ({type(e).__name__}): {e}", file=sys.stderr)
            sys.exit(1)

        try:
            try:
                await asyncio.wait_for(sp.login(), timeout=15.0)
            except asyncio.TimeoutError:
                print(f"FATAL: Speedport connection timeout beim Login (15s)", file=sys.stderr)
                sys.exit(1)
            except LoginPausedError as e:
                print(f"FATAL: Speedport Login gesperrt (pause_time aktiv): {e}", file=sys.stderr)
                sys.exit(1)
            except LoginException as e:
                print(f"FATAL: Speedport Login fehlgeschlagen: {e}", file=sys.stderr)
                sys.exit(2)
            except (aiohttp.ClientError, ConnectionError, OSError) as e:
                print(f"FATAL: Speedport unreachable beim Login ({type(e).__name__}): {e}", file=sys.stderr)
                sys.exit(1)

            # Workaround gegen suppress(LoginPausedError): direkt sp.api.get_ip_data()
            sp._ip_data = await sp.api.get_ip_data()
            await sp.update_status()

            if action == "check":
                ip = sp.public_ip_v4
                if not ip or ip.startswith("0."):
                    print(f"FATAL: empty or invalid WAN-IPv4 from Speedport: '{ip}'", file=sys.stderr)
                    sys.exit(1)
                print(ip)
                return 0

            if action == "reconnect":
                old_ip = sp.public_ip_v4
                old_up = sp.inet_uptime
                print(f"Status vor Reconnect: WAN-IPv4={old_ip}, Uptime={old_up}", file=sys.stderr)

                print("Sende Reconnect-Befehl (Connect.json)...", file=sys.stderr)
                try:
                    await sp.reconnect()
                except Exception as e:
                    print(f"FATAL: Reconnect-Befehl fehlgeschlagen: {e}", file=sys.stderr)
                    sys.exit(1)

                print("Warte 25s Puffer fuer Leitungs-Reset...", file=sys.stderr)
                await asyncio.sleep(25)

                for attempt in range(1, 4):
                    try:
                        sp._ip_data = await sp.api.get_ip_data()
                        await sp.update_status()
                        new_ip = sp.public_ip_v4
                        new_up = sp.inet_uptime

                        if new_up > old_up:
                            if not new_ip or new_ip.startswith("0."):
                                print(f"Versuch {attempt}/3: Uptime erneuert ({new_up}), aber IP noch ungültig/leer ({new_ip}), warte 20s...", file=sys.stderr)
                            else:
                                if new_ip == old_ip:
                                    print(f"WARN: Reconnect erfolgreich (Uptime geaendert {old_up} -> {new_up}), aber ISP vergab gleiche IP: {new_ip}", file=sys.stderr)
                                else:
                                    print(f"Reconnect erfolgreich bestaetigt: neue IP={new_ip}, Uptime={new_up} (vorher {old_up})", file=sys.stderr)
                                print(new_ip)
                                return 0
                        elif new_up < old_up:
                            print(f"FATAL: new_up < old_up ({new_up} < {old_up}) - Uptime Dateninkonsistenz!", file=sys.stderr)
                            sys.exit(1)
                        else:
                            print(f"Versuch {attempt}/3: Uptime noch unveraendert ({new_up}), warte 20s...", file=sys.stderr)
                    except Exception as e:
                        print(f"Versuch {attempt}/3: Ausnahme beim Status-Lesen: {type(e).__name__}: {e}", file=sys.stderr)

                    if attempt < 3:
                        await asyncio.sleep(20)

                print("FATAL: Reconnect konnte innerhalb des Zeitfensters nicht bestaetigt werden.", file=sys.stderr)
                sys.exit(1)

            print(f"Unbekannte Aktion: {action}", file=sys.stderr)
            sys.exit(2)
        finally:
            await sp.close()

    asyncio.run(main())
  '';

  readPw = ''
    if [ -n "''${CREDENTIALS_DIRECTORY:-}" ] && [ -r "$CREDENTIALS_DIRECTORY/speedport-password" ]; then
      PW_FILE="$CREDENTIALS_DIRECTORY/speedport-password"
    elif [ -n "''${SPEEDPORT_PASSWORD_FILE:-}" ] && [ -r "$SPEEDPORT_PASSWORD_FILE" ]; then
      PW_FILE="$SPEEDPORT_PASSWORD_FILE"
    else
      echo "FATAL: speedport password not found (neither in credentials directory nor SPEEDPORT_PASSWORD_FILE)" >&2
      exit 1
    fi
  '';

in
{
  config =
    lib.mkIf
      (cfg.enable && cfg.dns.mode == "standalone" && ddns.enable && ddns.wanIp.provider == "speedport")
      {
        medinix._internal.ddns.routerScripts = {
          check = pkgs.writeShellScript "speedport-check" ''
            set -euo pipefail
            ${readPw}
            ROUTER="''${SPEEDPORT_HOST:-${if ddns.wanIp.routerIp != null then ddns.wanIp.routerIp else ""}}"
            if [ -z "$ROUTER" ]; then
              ROUTER=$(ip -4 route show default 2>/dev/null | awk 'NR==1 {print $3}')
            fi
            [ -n "$ROUTER" ] || { echo "FATAL: no router IP or default route" >&2; exit 1; }
            exec ${pythonEnv}/bin/python3 ${speedportClient} check "$ROUTER" "$PW_FILE"
          '';

          reconnect = pkgs.writeShellScript "speedport-reconnect" ''
            set -euo pipefail
            ${readPw}
            ROUTER="''${SPEEDPORT_HOST:-${if ddns.wanIp.routerIp != null then ddns.wanIp.routerIp else ""}}"
            if [ -z "$ROUTER" ]; then
              ROUTER=$(ip -4 route show default 2>/dev/null | awk 'NR==1 {print $3}')
            fi
            [ -n "$ROUTER" ] || { echo "FATAL: no router IP or default route" >&2; exit 1; }
            exec ${pythonEnv}/bin/python3 ${speedportClient} reconnect "$ROUTER" "$PW_FILE"
          '';
        };
      };
}
```

@@FILE path="514-acme.nix" lang="nix" role="mod" status="active" lines=149 bytes=5399 src=1-149 bundle=2921-3069>>
```nix
# ---
# id: "acme"
# num: 514
# title: "Flake-managed ACME (Lego) with Cloudflare DNS-01"
# status: active
# anchors: ["least-privilege", "defense-in-depth", "separation-of-concerns", "design-by-contract"]
# upstream: "intern"
# provides: ["acme"]
# ---
# ACME uses its OWN Cloudflare token (never the DDNS token). No tokenFile.
#   ingress.tls.acmeCredential
# Scope: Zone:DNS:Edit on exactly this zone (TXT _acme-challenge). Keep it
# separate from the DDNS token so a DDNS compromise cannot break TLS issuance.
{
  lib,
  config,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  ing = cfg.ingress;
  ddns = cfg.dns.ddns;
  acmeHost = ing.tls.acmeHost;

  # Nur noch das versiegelte Credential. Die frueher bevorzugte Klartext-Env-Datei
  # (`medinix.secrets.cloudflareEnvFile`, ein Nix-Store-Pfad) hatte VORRANG vor dem
  # sealed Token und widersprach damit ADR-0003 §4 ("No secrets in the Nix store").
  # Entfernt: Review 2026-10-17, Finding 9.
  credPath = ing.tls.acmeCredential or null;

  # Bewusst hartkodierter System-Service-Pfad statt
  # `security.acme.certs.<name>.credentialFiles`: das nixpkgs-Modul nutzt dort
  # plain `LoadCredential` (nicht LoadCredentialEncrypted) und nur _FILE/_PATH-Keys;
  # fuer versiegelte .cred-Blobs bleibt EnvironmentFile + LoadCredentialEncrypted.
  credRuntime = "/run/credentials/acme-${acmeHost}.service/cf-token";

  # Extra lego/Cloudflare tuning env. nixpkgs' cert option is `environmentFile`
  # (a path), NOT `environment` (a map) — and it would clash with our sealed
  # token EnvironmentFile below. So these vars live in their own env file (no
  # secrets). Replaces the former invalid `environment = { CLOUDFLARE_* }`.
  cfTuningEnv = pkgs.writeText "acme-cloudflare-tuning.env" ''
    CLOUDFLARE_POLLING_INTERVAL=10
    CLOUDFLARE_PROPAGATION_TIMEOUT=120
  '';

  contactMail = if (cfg.domain or null) != null then "admin@${cfg.domain}" else "admin@${acmeHost}";

in
lib.mkIf (cfg.enable && ing.enable && acmeHost != null) {
  users.groups.caddy = { };

  assertions = [
    {
      assertion = credPath != null;
      message = ''
        [mediNix] acmeHost is set but no dedicated ACME credential was provided.
        Set ingress.tls.acmeCredential (its OWN token, NOT the DDNS one).
        Ref: ADR-514.
      '';
    }
    {
      assertion =
        !(
          ddns.enable
          && (ddns.cloudflareTokenCredential or null) != null
          && ing.tls.acmeCredential == ddns.cloudflareTokenCredential
        );
      message = ''
        [mediNix] ACME and DDNS must use SEPARATE Cloudflare credentials.
        ingress.tls.acmeCredential == dns.ddns.cloudflareTokenCredential.
        Two tokens limit the blast radius. Ref: ADR-514 / ADR-51.
      '';
    }
    {
      assertion = (ddns.tokenFile or null) == null;
      message = "[mediNix] dns.ddns.tokenFile is rejected. Use a systemd credential.";
    }
    {
      # F6: the wildcard cert *.{acmeHost} must actually cover the vHosts
      # rendered as {name}.{domain}.
      assertion =
        cfg.domain == null
        || cfg.domain == ing.tls.acmeHost
        || lib.hasSuffix ".${ing.tls.acmeHost}" cfg.domain;
      message = ''
        [mediNix] tls.acmeHost = "${ing.tls.acmeHost}" does not cover
        domain = "${cfg.domain}". The vHosts are {name}.{domain}, so the cert
        needs *.{domain} (added as a SAN when domain != acmeHost) or a domain
        that is a subdomain of acmeHost. Use domain == acmeHost or a subdomain
        of acmeHost.
      '';
    }
    {
      assertion = lib.all (
        name:
        let
          kt = (config.security.acme.certs.${name} or { }).keyType or null;
        in
        kt != null && kt != "ec256" && kt != "rsa2048"
      ) (builtins.attrNames (config.security.acme.certs or { }));
      message = ''
        [mediNix/514] security.acme.certs.<name>.keyType muss explizit stark gesetzt sein
        (mindestens ec384; weder ec256 noch rsa2048). PP-26-4956 / HNDL-Hygiene.
      '';
    }
  ];

  security.acme = {
    acceptTerms = true;
    defaults = {
      email = contactMail;
      group = "caddy";
      reloadServices = lib.mkDefault [ "caddy.service" ];
    };
    certs.${acmeHost} = {
      domain = acmeHost;
      keyType = "ec384";
      # `*.${acmeHost}` deckt genau EINE Label-Ebene. Ist `domain` ein Subdomain
      # von `acmeHost` (domain = home.example.com, acmeHost = example.com),
      # rendert 511 {name}.home.example.com — das deckt der Wildcard NICHT ab,
      # TLS bricht zur Laufzeit. Deshalb kommt `*.${domain}` als zusaetzliche SAN
      # dazu. 513 kennt dieselbe Ein-Label-Grenze (RT-8), 514 bisher nicht.
      # Ref: Review 2026-10-17, Finding 17.
      extraDomainNames = [
        "*.${acmeHost}"
      ]
      ++ lib.optional (cfg.domain != null && cfg.domain != acmeHost) "*.${cfg.domain}";
      dnsProvider = "cloudflare";
      # lego DNS resolver. (The former `environment = { CLOUDFLARE_* }` block
      # referenced security.acme.certs.<name>.environment, which does not exist
      # in nixpkgs — it broke the whole acmeHost evaluation.)
      dnsResolver = "1.1.1.1:53";
    };
  };

  systemd.services."acme-${acmeHost}" = {
    serviceConfig = {
      EnvironmentFile = [
        credRuntime
        cfTuningEnv
      ];
    }
    // lib.optionalAttrs (credPath != null) {
      LoadCredentialEncrypted = [ "cf-token:${credPath}" ];
    };
  };
}
```

@@FILE path="515-blocky.nix" lang="nix" role="mod" status="active" lines=235 bytes=8564 src=1-235 bundle=3074-3308>>
```nix
# ---
# id: "blocky"
# num: 515
# title: "Blocky — Split-DNS für LAN (ersetzt mDNS/Avahi)"
# status: "active"
# anchors: ["separation-of-concerns", "least-privilege", "defense-in-depth", "poka-yoke"]
# upstream: "github:0xERR0R/blocky"
# changelog: "https://github.com/0xERR0R/blocky/releases"
# version_source: "nixpkgs"
# provides: ["blocky"]
# requires: ["framework", "service-factory"]
# package: "blocky"
# ---
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  domain = cfg.host.domain;
  active = cfg.enable && (cfg.blocky.enable or true);

  # Chameleon wie in 511-caddy: mediNix entscheidet, ob es den DNS-Listener
  # BESITZT oder sich an einen bereits laufenden Blocky ANHAENGT. Der Host
  # sagt das ueber `medinix.blocky.mode`. Auto-Erkennung ueber
  # `services.blocky.enable` waere hier eine Rekursion, weil mediNix diese
  # Option selbst setzt - anders als Caddy, wo 511 `services.caddy.enable`
  # nie schreibt.
  #
  #   "managed"  = mediNix besitzt Blocky: Port, Upstreams, Blocklisten.
  #   "external" = Der Host betreibt Blocky bereits. mediNix fasst weder
  #                `enable` noch `ports` an und haengt nur customDNS an.
  managed = active && cfg.blocky.mode == "managed";
  external = active && cfg.blocky.mode == "external";

  reg = (import ../50-core/500-framework.nix { inherit lib; }).services.blocky;
  targetIp = cfg.host.lanIp or reg.ip;
  customMapping = {
    "lan" = targetIp;
  }
  // lib.optionalAttrs (domain != null) {
    "${domain}" = targetIp;
  };
in
{
  options.medinix.blocky = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Blocky Split-DNS für LAN (ersetzt mDNS/Avahi).";
    };
    mode = lib.mkOption {
      type = lib.types.enum [
        "managed"
        "external"
      ];
      default = "managed";
      description = ''
        Wer besitzt den DNS-Listener?

        "managed"  = mediNix konfiguriert Blocky vollstaendig (enable,
                     ports.dns = 0.0.0.0:53, Upstreams, Blocklisten).
        "external" = Ein Host-Blocky laeuft bereits (eigener Port, eigene
                     Upstreams, eigene Blocklisten). mediNix setzt weder
                     `enable` noch `ports` und haengt nur `customDNS` an -
                     ein Attrset, das sich Schluessel fuer Schluessel mergen
                     laesst.

        Auto-Erkennung gibt es bewusst nicht: mediNix setzt
        `services.blocky.enable` selbst, ein Test darauf waere eine Rekursion.
      '';
    };
    allowlistFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/etc/blocky/allowlist-ads.txt";
      description = ''
        Optionaler Host-Pfad zu einer Allowlist, die Blocky zusaetzlich zu den
        Denylists ausliefert (Gruppe "ads"). Bewusst `str` und nicht `path`:
        ein `path` muesste schon zur Evaluierungszeit existieren und wuerde
        `nix eval` auf einem fremden Rechner ohne die Datei brechen.

        Die Datei bleibt Eigentum des Hosts und wird zur Laufzeit editierbar
        gehalten - deshalb ist `/nix/store` als Ziel verboten (Assertion).
        Der Dienst bekommt sie als ReadOnlyPaths; ohne Eintrag bleibt
        ProtectHome des `network`-Profils unangetastet.
      '';
    };
  };

  config = lib.mkIf active {
    # Die Allowlist ist Host-Eigentum und muss zur Laufzeit editierbar bleiben.
    # Ein Pfad im Nix-Store waere nach dem naechsten Rebuild unsichtbar (neuer
    # Hash) und wuerde die Liste stillschweigend auf den Build-Stand einfrieren.
    assertions = lib.optionals (cfg.blocky.allowlistFile != null) [
      {
        assertion =
          lib.hasPrefix "/" cfg.blocky.allowlistFile
          && !(lib.hasPrefix "/nix/store/" cfg.blocky.allowlistFile);
        message = ''
          [mediNix/515-blocky] medinix.blocky.allowlistFile muss ein absoluter
          Host-Pfad sein und darf nicht im /nix/store liegen (dort ist die Datei
          nach dem naechsten Rebuild unveraenderbar). Gegeben:
          "${toString cfg.blocky.allowlistFile}".
        '';
      }
    ];

    medinix.manifest.blocky = {
      enable = true;
      num = 515;
      accessGroup = "none";
      hasDaemon = true;
      role = "split-dns";
      capabilities = [ "CAP_NET_BIND_SERVICE" ];
      ui = {
        title = "Blocky";
        description = "Split-DNS für LAN";
        icon = "blocky";
        group = "Security";
        showOnLanding = false;
      };
      monitoring = {
        enable = false;
      };
      ops = {
        priority = "high";
        ramBudget = "128M";
        notes = "Split-DNS Proxy für *.lan und *.${toString domain}.";
      };
      sources = {
        upstream = "https://0xerr0r.github.io/blocky/";
        repo = "https://github.com/0xerr0r/blocky";
        nixos = "https://search.nixos.org/options?query=services.blocky";
      };
    };

    services.blocky = lib.mkMerge [
      (lib.mkIf managed {
        enable = true;
        # Blocky prueft die generierte Konfiguration beim Bauen (blocky
        # `config test`) — ein Tippfehler in den Settings bricht den Rebuild,
        # statt erst zur Laufzeit den Resolver zu toeten.
        enableConfigCheck = true;
        settings = {
          ports = {
            dns = "0.0.0.0:53";
            http = "${reg.ip}:5150";
          };
          upstreams.groups.default = [
            "tcp-tls:1.1.1.1:853"
            "tcp-tls:1.0.0.1:853"
          ];
          customDNS = {
            customTTL = "1h";
            filterUnmappedTypes = true;
            mapping = customMapping;
          };
          blocking = {
            denylists = { };
            # Allowlist als eigene Gruppe "ads"; die Zuordnung in
            # clientGroupsBlock ist Pflicht, sonst liest Blocky sie nie.
            allowlists = lib.optionalAttrs (cfg.blocky.allowlistFile != null) {
              ads = [ cfg.blocky.allowlistFile ];
            };
            clientGroupsBlock = lib.optionalAttrs (cfg.blocky.allowlistFile != null) {
              default = [ "ads" ];
            };
          };
        };
      })

      # Chameleon-Anhang: Der Host besitzt den Listener. mediNix steuert nur
      # bei, was sich additiv mergen laesst - `customDNS` ist ein Attrset, also
      # Schluessel fuer Schluessel. Port, Upstreams und Blocklisten bleiben
      # unangetastet, weil sie Skalare bzw. konkurrierende Listen sind.
      (lib.mkIf external {
        settings.customDNS = {
          customTTL = "1h";
          filterUnmappedTypes = true;
          mapping = customMapping;
        };
      })
    ];

    systemd.services.blocky = lib.mkMerge [
      (lib.mkIf managed (
        (import ../50-core/service-factory.nix { inherit lib config pkgs; }) {
          name = "blocky";
          profile = "network";
          ownsAccount = false;
          hardeningOnly = true;
          extraConfig = {
            User = "blocky";
            Group = "blocky";
            # Upstream (nixpkgs blocky) setzt DynamicUser = true plain. mediNix
            # braucht die feste UID 5150 (ADR-0000 §4: UID = Port = Primär-GID,
            # UPG + Peer-Isolation), deshalb mkForce false. Siehe Todo 17.
            DynamicUser = lib.mkForce false;
            # S-07: DNS-Resolver lauscht auf Port 53 (UDP und TCP);
            # Metrik-/HTTP-Endpoint bindet an die abgeleitete Loopback-IP.
            SocketBindAllow = [
              "53"
              "ipv4:tcp:5150"
            ];
            # Kritische Infrastruktur: DNS darf unter Speicherdruck nie sterben
            Restart = lib.mkDefault "always";
            RestartSec = lib.mkDefault "5s";
            OOMScoreAdjust = lib.mkDefault (-900);
          }
          # ProtectHome = true steht im `network`-Profil. Eine Host-Allowlist
          # unter /home (oder /etc) muss die Unit deshalb ausdruecklich wieder
          # lesen duerfen — nur lesen, nie schreiben.
          // lib.optionalAttrs (cfg.blocky.allowlistFile != null) {
            ReadOnlyPaths = [ cfg.blocky.allowlistFile ];
          };
        }
      ))
      (lib.mkIf external {
        serviceConfig.SystemCallErrorNumber = lib.mkDefault "EPERM";
      })
    ];

    # Split-DNS erfordert erreichbaren Port 53 für LAN-Clients bei geführter Firewall
    networking.firewall.allowedTCPPorts = lib.mkIf (
      cfg.hostIntegration.firewall == "managed" && managed
    ) [ 53 ];
    networking.firewall.allowedUDPPorts = lib.mkIf (
      cfg.hostIntegration.firewall == "managed" && managed
    ) [ 53 ];
  };
}
```

@@FILE path="516-crowdsec.nix" lang="nix" role="mod" status="active" lines=299 bytes=11708 src=1-299 bundle=3313-3611>>
```nix
# ---
# id: "crowdsec"
# num: 516
# title: "CrowdSec — Edge-IPS (Engine + Firewall-Bouncer)"
# status: "active"
# anchors: ["defense-in-depth", "poka-yoke", "least-privilege", "site-reliability-engineering"]
# upstream: "github:crowdsecurity/crowdsec"
# changelog: "https://github.com/crowdsecurity/crowdsec/releases"
# version_source: "nixpkgs"
# provides: ["crowdsec"]
# requires: ["framework", "ingress-access", "service-factory", "caddy"]
# package: "crowdsec"
# ---
# 51-ingress/516-crowdsec.nix — CrowdSec Edge-IPS
# ADR-51: genau EIN Edge-Bouncer (ADR-0000 §3, _1 = Access).
#
# Was hier passiert:
#   Engine  (nativ: services.crowdsec) liest die Caddy-Access-Logs aus dem
#           journald (511 loggt JSON nach stdout → journald, kein Datei-Umbau)
#           und erzeugt Entscheidungen (Ban).
#   Bouncer (services.crowdsec-firewall-bouncer) setzt die Entscheidungen in
#           nftables um — NUR wenn der Host die Firewall verwaltet
#           (hostIntegration.nftables == "managed", Publish-Don't-Apply).
#
# Nicht hier: TLS/ACME (514), Caddyfile (511). 516 kennt keinen Port und
# keinen Caddy-vHost (caddyClass = "none").
#
# Vorher war der Rand OHNE Bouncer: 519 (RT-3) liess fail2ban bewusst
# ungeschoren, weil 516 nicht existierte. Mit diesem Modul greift RT-3.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  active = cfg.crowdsec.enable;
  managed = cfg.hostIntegration.nftables == "managed";
  ia = import ./ingress-access.nix { inherit lib; };
  internal = cfg.security.internalCidrs;

  # Caddy schreibt den Access-Log (JSON, Header gestrippt) nach stdout →
  # journald. Die Acquisition liest genau diese Unit — kein zusaetzliches
  # Datei-Log, keine Rotation, keine zweite Quelle.
  # Die Unit haengt am Modus: global laeuft der Host-Caddy (`caddy.service`),
  # standalone die eigene `caddy-media.service`. Vorher stand hier hartkodiert
  # `caddy-media.service` — im Global-Modus las CrowdSec damit ins Leere, ohne
  # Assertion und ohne Warnung (stiller Blindflug, kein Ban mehr).
  # Ref: Review 2026-10-17, Finding 13.
  caddyUnit = ia.caddyUnitOf cfg.ingress.mode config.services.caddy.enable;
in
{
  options.medinix.crowdsec = {
    enable = lib.mkEnableOption "CrowdSec Edge-IPS (Engine + optionaler Firewall-Bouncer)";

    bouncer = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Firewall-Bouncer aktivieren (setzt Entscheidungen in nftables um).
        Verlangt `medinix.hostIntegration.nftables = "managed"` — sonst bricht
        die Assertion ab (fail-closed), statt still nichts zu tun.
      '';
    };
  };

  config = lib.mkMerge [
    {
      # Dienst-Steckbrief: die Engine besitzt den Account (UID = GID = 5160,
      # UPG nach ADR-0000 §4). extraGroups systemd-journal: die Engine muss die
      # Journal-Eintraege von caddy-media lesen duerfen.
      medinix.manifest.crowdsec = {
        enable = active;
        num = 516;
        accessGroup = "none";
        hasDaemon = true;
        extraGroups = [ "systemd-journal" ];
        ui = {
          title = "CrowdSec";
          description = "Edge-IPS (Caddy-Access-Logs)";
          icon = "crowdsec";
          group = "Security";
          showOnLanding = false;
        };
        monitoring = {
          enable = false; # keine HTTP-Schnittstelle nach aussen
        };
        ops = {
          priority = "high";
          ramBudget = "256M";
          notes = "Liest caddy-media aus dem Journal; Ban-Entscheidungen gehen an den Firewall-Bouncer.";
        };
        sources = {
          upstream = "https://docs.crowdsec.net/docs/data_sources/intro";
          repo = "https://github.com/crowdsecurity/crowdsec";
          nixos = "https://search.nixos.org/options?query=services.crowdsec";
        };
      };
    }

    (lib.mkIf active {
      assertions = [
        {
          # Ohne ingress.enable existiert keine Caddy-Unit — die Engine liefe
          # ohne Datenquelle und bannte nichts (fail-open durch Stille).
          # Ref: Review 2026-10-17, Finding 13.
          assertion = cfg.ingress.enable;
          message = ''
            [mediNix/516] CrowdSec ist aktiv, aber medinix.ingress ist aus.
            Die Engine liest ihre Daten ausschliesslich aus den Caddy-Access-Logs
            (Unit ${caddyUnit}) — ohne Ingress gibt es keine Quelle und keine Bans.
            Entweder medinix.ingress.enable = true setzen oder
            medinix.crowdsec.enable = false.
          '';
        }
        {
          assertion = !(cfg.crowdsec.bouncer && !managed);
          message = ''
            [mediNix/516] CrowdSec Firewall-Bouncer ist aktiv (medinix.crowdsec.bouncer = true),
            aber der Host verwaltet die Firewall nicht (medinix.hostIntegration.nftables =
            "${cfg.hostIntegration.nftables}", erwartet "managed").

            Der Bouncer schreibt in nftables - das ist Host-Hoheit (Publish-Don't-Apply,
            ADR-0000). Zwei Wege:
              a) Host uebernimmt die Firewall:  medinix.hostIntegration.nftables = "managed";
              b) nur die Engine betreiben:       medinix.crowdsec.bouncer = false;
                 (die Host-Pflicht steht dann in docs/ADMIN-HANDOFF.md)
          '';
        }
      ];

      # ── Engine (nativ) ────────────────────────────────────────────────
      services.crowdsec = {
        enable = true;
        # Collection = Caddy-Parser + base-http-scenarios (Hub: crowdsecurity/caddy) + http-probing.
        hub.collections = [
          "crowdsecurity/caddy"
          "crowdsecurity/http-probing"
        ];
        settings = {
          acquisitions = [
            {
              source = "journalctl";
              journalctl_filter = [ "_SYSTEMD_UNIT=${caddyUnit}" ];
              labels.type = "caddy";
            }
          ];
          # Interne Netze werden nie gebannt (Nutzer-Vorgabe 2026-12-11,
          # Vorbild Unraid: Parser-Whitelist in s02-enrich). Der Treffer
          # verwirft die Logzeile, BEVOR ein Szenario sie sieht — es entsteht
          # weder Alert noch Decision. Abgedeckt: Loopback, RFC1918,
          # Link-Local, IPv6-ULA und CGNAT (dort liegt das WireGuard-Netz
          # 100.64.0.0/10, siehe medinix.vpn.address).
          parsers.s02Enrich = [
            {
              name = "mediNix/whitelist-internal";
              description = "RFC1918, Loopback, Link-Local, ULA und VPN: den Betreiber nie aussperren";
              whitelist = {
                reason = "mediNix internal networks (LAN, VPN, host)";
                ip = [ "::1" ];
                cidr = [
                  "127.0.0.0/8"
                  "10.0.0.0/8"
                  "172.16.0.0/12"
                  "192.168.0.0/16"
                  "169.254.0.0/16"
                  "100.64.0.0/10"
                  "fc00::/7"
                  "fe80::/10"
                ]
                ++ cfg.vpn.address;
              };
            }
          ];

          # Ohne Profil reagiert CrowdSec auf KEINE Entscheidung (Modulwarnung).
          profiles = [
            {
              name = "default.yaml";
              filters = [ "Alert.Remediation == true && Alert.GetScope() == \"Ip\"" ];
              decisions = [
                {
                  type = "ban";
                  duration = "168h";
                }
              ];
              on_success = "break";
            }
          ];
        };
      };

      # Hardening-Injektion (kein Account: den besitzt die Engine, s. Manifest).
      # Kein RestrictNetworkInterfaces: die Engine laedt Hub-Szenarien und
      # Konsens-Daten aus dem Internet.
      systemd.services.crowdsec = (import ../50-core/service-factory.nix { inherit lib config pkgs; }) {
        name = "crowdsec";
        profile = "network";
        ownsAccount = false;
        hardeningOnly = true;
        extraConfig = {
          ReadWritePaths = [ "/var/lib/crowdsec" ];
          ProtectControlGroups = "strict";
          ProtectHostname = "true:${config.services.crowdsec.name}";
          ProtectKernelLogs = false;
          # S-07: CrowdSec LAPI lauscht auf Port 8080
          SocketBindAllow = [ "ipv4:tcp:8080" ];
        };
      };

      # ── Firewall-Bouncer (nur mit Host-Verwaltung) ────────────────────
      services.crowdsec-firewall-bouncer = lib.mkIf (cfg.crowdsec.bouncer && managed) {
        enable = true;
        # Die Tabelle definiert dieses Modul selbst (siehe unten): der Bouncer
        # pflegt nur noch das Set. Grund: die Ban-Regel braucht eine
        # Kernel-Ausnahme fuer interne Netze.
        createRulesets = false;
        settings.mode = "nftables";
        settings.nftables = {
          ipv4 = {
            table = "crowdsec";
            chain = "crowdsec-chain";
            set-only = true;
          };
          ipv6 = {
            table = "crowdsec6";
            chain = "crowdsec6-chain";
            set-only = true;
          };
        };
        registerBouncer.bouncerName = "mediNix-firewall-bouncer";
      };

      # ── Kernel-nahe Ausnahme: interne Quellen werden nie verworfen ────
      # Warum nicht im Zonen-Table (526): `accept` in einer Base-Chain ist
      # nicht final — ein `drop` in einer anderen Base-Chain gewinnt immer.
      # Und ein Set laesst sich in nftables nicht table-uebergreifend
      # referenzieren. Deshalb steht die Ban-Regel in DERSELBEN Tabelle wie
      # das Set, ergaenzt um `ip saddr != @medinix_internal`.
      #
      # Wirkung: selbst wenn CrowdSec eine Entscheidung fuer einen LAN-Client
      # erzeugt (Parser-Luecke, manueller Ban, neues Szenario), verwirft der
      # Kernel das Paket nicht. Die Engine-Whitelist (s02-enrich) bleibt die
      # erste Schicht; das hier ist die letzte.
      networking.nftables.tables.crowdsec = lib.mkIf (cfg.crowdsec.bouncer && managed) {
        family = "ip";
        content = ''
          set crowdsec-blacklists {
            type ipv4_addr
            flags timeout
          }

          set medinix_internal_v4 {
            type ipv4_addr
            flags interval
            elements = { ${lib.concatStringsSep ", " internal.v4} }
          }

          chain crowdsec-chain {
            type filter hook input priority filter; policy accept;
            ip saddr @crowdsec-blacklists ip saddr != @medinix_internal_v4 drop
          }
        '';
      };

      networking.nftables.tables.crowdsec6 = lib.mkIf (cfg.crowdsec.bouncer && managed) {
        family = "ip6";
        content = ''
          set crowdsec6-blacklists {
            type ipv6_addr
            flags timeout
          }

          set medinix_internal_v6 {
            type ipv6_addr
            flags interval
            elements = { ${lib.concatStringsSep ", " internal.v6} }
          }

          chain crowdsec6-chain {
            type filter hook input priority filter; policy accept;
            ip6 saddr @crowdsec6-blacklists ip6 saddr != @medinix_internal_v6 drop
          }
        '';
      };
    })
  ];
}

# Gold-Standard (ADR-51):
# - Genau EIN Edge-Bouncer; fail2ban ist damit Legacy (519 RT-3 greift)
# - Engine liest journald (511 loggt JSON nach stdout) — keine zweite Logquelle
# - Profile sind Pflicht: ohne sie reagiert CrowdSec nicht
# - Der Bouncer schreibt nur bei hostIntegration.nftables == "managed" in
#   nftables; sonst ist die Host-Pflicht in ADMIN-HANDOFF.md dokumentiert
# - UPG: Primaergruppe = crowdsec (UID/GID 5160); systemd-journal nur als
#   supplementary group im Manifest (extraGroups)
```

@@FILE path="517-oauth2-proxy.nix" lang="nix" role="mod" status="active" lines=200 bytes=7345 src=1-200 bundle=3616-3815>>
```nix
# ---
# id: "oauth2-proxy"
# num: 517
# title: "oauth2-proxy — forward-auth bridge to the IdP (ADR-51)"
# status: "active"
# anchors: ["defense-in-depth", "least-privilege", "separation-of-concerns", "deep-modules"]
# upstream: "github:oauth2-proxy/oauth2-proxy"
# changelog: "https://github.com/oauth2-proxy/oauth2-proxy/releases"
# version_source: "nixpkgs"
# provides: ["oauth2-proxy"]
# requires: ["framework"]
# package: "oauth2-proxy"
# ---
# 51-ingress/517-oauth2-proxy.nix — Forward-Auth-Bruecke (ADR-51)
#
# Rolle: Caddy (511) fragt diesen Proxy per `forward_auth`, der Proxy fragt das
# IdP (Pocket ID, 512) per OIDC. Kein eigener vhost: 511 reicht `/oauth2/*`
# jedes geschuetzten vhosts hierher durch.
#
# Vertrag mit 511:
#   517 liefert: Prozess auf 127.0.0.1:5170, `authProxyPresent = true` und den
#     Default-Upstream `http://127.0.0.1:5170`.
#   517 liefert NICHT: TLS, vhosts, DNS, Caddyfiles — das bleibt bei 511.
#
# Secrets sind versiegelt (ADR-52): der Klartext lebt nur im
# Credential-Verzeichnis der Unit (`%d`); der Store sieht nur Pfade.
{
  config,
  lib,
  ...
}:

let
  cfg = config.medinix;
  oa = cfg.oauth2Proxy;
  registry = (import ../50-core/500-framework.nix { inherit lib; }).services;
  svc = registry.oauth2-proxy;
in
{
  options.medinix.oauth2Proxy = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Forward-Auth-Proxy starten. Wer ihn einschaltet, verdrahtet 511
        mit: `authProxyPresent` wird wahr und
        `ingress.auth.forwardAuthUpstream` defaultet auf
        `unix//run/oauth2-proxy/oauth2-proxy.sock` (ADR-51).
      '';
    };
    oidcIssuerUrl = lib.mkOption {
      type = lib.types.str;
      default = "";
      example = "https://id.example.com";
      description = ''
        OIDC-Issuer, den der Browser erreicht (oeffentliche URL des IdP). Muss
        gesetzt sein, wenn `enable` true ist.
      '';
    };
    clientID = lib.mkOption {
      type = lib.types.str;
      default = "mediNix";
      description = ''
        OIDC-Client-ID, die beim Issuer registriert ist.
      '';
    };
    clientSecretCredential = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Pfad zum **versiegelten** Credential (systemd-Credential-Format,
        ADR-52) mit dem OIDC-Client-Secret. Wird als `LoadCredentialEncrypted`
        geladen und ueber `%d/client-secret` gelesen; nie als Klartext.
      '';
    };
    cookieSecretCredential = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Pfad zum **versiegelten** Credential (ADR-52) mit dem
        Cookie-Signing-Secret (32 Byte). Wird ueber `%d/cookie-secret` gelesen.
      '';
    };
  };

  config = lib.mkIf oa.enable {
    assertions = [
      {
        assertion = oa.oidcIssuerUrl != "";
        message = ''
          [mediNix/517] oauth2Proxy.enable = true, aber oidcIssuerUrl fehlt.
          Was: Der Auth-Proxy hat keinen OIDC-Issuer.
          Warum: Der Browser wird zum Issuer umgeleitet; ohne URL kein Login -
            also auch kein forward_auth fuer die geschuetzten Dienste.
          Wie: medinix.oauth2Proxy.oidcIssuerUrl = "https://<idp-host>" setzen.
        '';
      }
      {
        assertion = oa.clientSecretCredential != null && oa.cookieSecretCredential != null;
        message = ''
          [mediNix/517] oauth2Proxy.enable = true, aber die versiegelten
          Credential-Pfade fehlen.
          Was: clientSecretCredential und cookieSecretCredential muessen gesetzt sein.
          Warum: Secrets kommen nur versiegelt herein (ADR-52) - kein Klartext im
            Store und kein stiller Fallback auf ein leeres Secret.
          Wie: beide Optionen auf die vom Host erzeugten, versiegelten
            Credential-Dateien zeigen lassen.
        '';
      }
    ];

    services.oauth2-proxy = {
      enable = true;
      provider = "oidc";
      inherit (oa) clientID oidcIssuerUrl;
      httpAddress = "unix://${svc.uds_path}";
      # 511 setzt die X-Forwarded-*-Header; ohne reverseProxy verwirft der
      # Proxy sie, ohne setXauthrequest sieht der Dienst keinen Benutzer.
      reverseProxy = true;
      setXauthrequest = true;
      # Nutzlast kommt ueber das Credential-Verzeichnis (`%d`). Die
      # nixpkgs-Optionen clientSecretFile/cookie.secretFile bleiben bewusst
      # null: daraus baut das Modul ein UNVERSIEGELTES LoadCredential, das die
      # verschluesselte Datei nur kopieren wuerde.
      # Flacher Key "cookie-secret-file" statt `cookie = { secret-file = ...; }`:
      # das Modul merged extraConfig per flachem // und wuerde sonst den
      # gesamten cookie-Attrset (secure/httponly/expire/name/refresh) ersetzen.
      extraConfig = {
        client-secret-file = "%d/client-secret";
        "cookie-secret-file" = "%d/cookie-secret";
      };
    };

    systemd.services.oauth2-proxy.serviceConfig = {
      RuntimeDirectory = "oauth2-proxy";
      RuntimeDirectoryMode = "0770";
      UMask = "0007";
      StateDirectory = "oauth2-proxy";
      StateDirectoryMode = "0700";
      LoadCredentialEncrypted = [
        "client-secret:${oa.clientSecretCredential}"
        "cookie-secret:${oa.cookieSecretCredential}"
      ];
      # ADR-50-Baseline. Bewusst OHNE `RestrictNetworkInterfaces`: der Proxy
      # muss den Issuer erreichen koennen (Netz + DNS). Die Abschottung nach
      # aussen macht der Loopback-Listener plus 511 als einziges WAN-Gesicht.
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      NoNewPrivileges = true;
      CapabilityBoundingSet = [ "" ];
      # UDS-Ratsche: Reiner Unix Domain Socket, bind() auf TCP verboten
      SocketBindDeny = [ "any" ];
      # S-03: Dateisystem-Sandboxing (kein FUSE/MergerFS)
      RestrictFileSystems = [
        "@basic-api"
        "@common-block"
        "@temporary"
        "@anonymous"
      ];
    };

    # ADR-0000 / UPG: Manifest-Eintrag registrieren. Die Engine (501)
    # leitet daraus automatisch users.users.oauth2-proxy (UID 5170) und
    # users.groups.oauth2-proxy (GID 5170) ab.
    medinix.manifest.oauth2-proxy = {
      inherit (oa) enable;
      num = 517;
      accessGroup = "none";
      hasDaemon = true;
      role = "auth-proxy";
      ui = {
        title = "OAuth2-Proxy";
        description = "Forward-Auth-Brücke";
        icon = "oauth2-proxy";
        group = "Security";
        showOnLanding = false;
      };
      monitoring = {
        enable = false;
      };
      ops = {
        priority = "high";
        ramBudget = "128M";
        notes = "Forward-Auth-Proxy für Caddy (511) und Pocket-ID (512).";
      };
      sources = {
        upstream = "https://oauth2-proxy.github.io/oauth2-proxy/";
        repo = "https://github.com/oauth2-proxy/oauth2-proxy";
        nixos = "https://search.nixos.org/options?query=services.oauth2-proxy";
      };
    };

    # F19: kein manueller Spiegel mehr. Wer 517 einschaltet, hat einen
    # Auth-Proxy, und 511 zeigt automatisch auf ihn - beides mkDefault, der Host
    # kann (z. B. auf einen externen Proxy) ueberschreiben.
    medinix.authProxyPresent = lib.mkDefault true;
    medinix.ingress.auth.forwardAuthUpstream = lib.mkDefault "unix/${svc.uds_path}";
  };
}
```

@@FILE path="518-landingpage.nix" lang="nix" role="mod" status="active" lines=172 bytes=5696 src=1-172 bundle=3820-3991>>
```nix
# ---
# id: "landingpage"
# num: 518
# title: "Family icon page — HTML organ of 511"
# status: "active"
# anchors: ["ssot-principle", "least-privilege", "gof-template-method-pattern"]
# upstream: "intern"
# provides: ["landingpage"]
# requires: ["caddy", "ingress-access"]
# ---
# Renderer only. No program names. A vhost with accessGroup stream|public
# becomes a tile (resolved via 51-ingress/ingress-access.nix, same as 511/513).
# Per-vhost overrides it declares and reads: landing (hide), iconId, iconSvg.
# Sprite file: 50-core/icons.svg served as /icons.svg.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  # WAN-Tiles nur fuer stream|public — `idp` ist WAN-Login und bekommt bewusst
  # KEIN Family-Tile (anders als 511/513, die idp mitrendern/-publizieren).
  wanGroups = [
    "stream"
    "public"
  ];

  ia = import ./ingress-access.nix { inherit lib; };
  manifest = config.medinix.manifest or { };

  # Gleiche Aufloesung wie 511 (Rendering) und 513 (DNS): der Vhost-Override
  # gewinnt. Vorher las 518 das Manifest direkt — ein public-Override rendert in
  # 511 einen WAN-vHost, lieferte hier aber kein Tile.
  # Vhost-Override (landing) gewinnt, sonst das Manifest (ui.showOnLanding).
  # Vorher war `landing` deklariert, aber unbenutzt (Dead-Config).
  showOnLanding =
    n: m:
    let
      override = cfg.ingress.vhosts.${n}.landing or null;
    in
    if override != null then override else (m.ui.showOnLanding or true);
  groupOf = n: m: ia.accessGroupOf cfg n m;

  wanTiles = lib.filterAttrs (
    n: m: showOnLanding n m && lib.elem (groupOf n m) wanGroups && m.enable
  ) manifest;

  lanTiles = lib.filterAttrs (n: m: showOnLanding n m && groupOf n m != "none" && m.enable) manifest;

  wanNames = lib.sort builtins.lessThan (lib.attrNames wanTiles);
  lanNames = lib.sort builtins.lessThan (lib.attrNames lanTiles);

  publicHost = n: (cfg.dns.hostnames or { }).${n} or n;

  # Definition in 51-ingress/ingress-access.nix (Duplikat mit 511 aufgeloest).
  tlsEnabled = ia.tlsEnabledOf cfg.ingress;

  # H19: the link scheme follows the actual TLS state, not just `domain != null`.
  wanHrefFor =
    n:
    if cfg.domain != null && tlsEnabled then
      "https://${publicHost n}.${cfg.domain}"
    else if cfg.domain != null then
      "http://${publicHost n}.${cfg.domain}"
    else
      "http://${n}.lan";

  lanHrefFor = n: "http://${n}.lan";

  # Sprite-Id: Vhost-Override (iconId) > Manifest (ui.icon) > Service-Name.
  fragment =
    n: m:
    let
      vhostIcon = cfg.ingress.vhosts.${n}.iconId or "";
      manifestIcon = m.ui.icon or "";
    in
    if vhostIcon != "" then
      vhostIcon
    else if manifestIcon != "" then
      manifestIcon
    else
      n;

  # Attribut-Kontext: `n`, `title` und `id` kommen aus Manifest/Config und werden
  # HTML-escaped. `iconSvg` bleibt bewusst roh - Betreiber-SVG, gleiche
  # Vertrauensstufe wie die Datei selbst.
  # Ref: Review 2026-10-17, Finding 26.
  mkTile =
    hrefFn: tilesAttr: n:
    let
      m = tilesAttr.${n};
      id = fragment n m;
      title = m.ui.title or n;
      inlineSvg = cfg.ingress.vhosts.${n}.iconSvg or "";
      icon = if inlineSvg != "" then inlineSvg else ''<use href="/icons.svg#${lib.escapeXML id}"></use>'';
    in
    ''
      <a class="srv" href="${hrefFn n}" aria-label="${lib.escapeXML n}" title="${lib.escapeXML title}">
        <svg class="icon" width="120" height="120" aria-hidden="true">
          ${icon}
        </svg>
      </a>
    '';

  wanTilesHtml = lib.concatMapStrings (mkTile wanHrefFor wanTiles) wanNames;
  lanTilesHtml = lib.concatMapStrings (mkTile lanHrefFor lanTiles) lanNames;

  mkIndexHtml = tilesHtml: ''
    <!DOCTYPE html>
    <html lang="de">
    <head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title></title>
    <meta name="robots" content="noindex, nofollow, noarchive, nosnippet">
    <meta name="referrer" content="no-referrer">
    <style>
    body { margin: 0; padding: 0; background: #000; display: flex; align-items: center; justify-content: center; min-height: 100vh; }
    .grid { display: flex; gap: 2rem; flex-wrap: wrap; justify-content: center; padding: 2rem; }
    .srv { width: 120px; height: 120px; border-radius: 14px; display: block; text-decoration: none; transition: transform 0.2s; }
    .srv:hover { transform: scale(1.05); }
    .icon { width: 120px; height: 120px; display: block; }
    </style>
    </head>
    <body>
    <div class="grid">
    ${tilesHtml}
    </div>
    </body>
    </html>
  '';

  wanIndexHtml = mkIndexHtml wanTilesHtml;
  lanIndexHtml = mkIndexHtml lanTilesHtml;

  # Repo copy lives at 50-core/icons.svg (logorepo dist/icons.svg).
  # Fetch pin until that file is in the tree; 518 still only copies it.
  iconsSvg =
    if builtins.pathExists ../50-core/icons.svg then
      ../50-core/icons.svg
    else
      pkgs.fetchurl {
        url = "https://cdn.jsdelivr.net/gh/grapefruit89/logorepo@7172697e434ff45ba9d2b2374e32919486cb545e/dist/icons.svg";
        hash = "sha256-qisWUumOeQ6NM/+UeIx04sP+DB0EMgjq9BZRcvMAfyg=";
      };

  landingRoot = pkgs.runCommand "medinix-landing" { } ''
    mkdir -p $out
    cat > $out/index.html <<'HTML'
    ${wanIndexHtml}
    HTML
    cp ${iconsSvg} $out/icons.svg
  '';

  lanLandingRoot = pkgs.runCommand "medinix-lan-landing" { } ''
    mkdir -p $out
    cat > $out/index.html <<'HTML'
    ${lanIndexHtml}
    HTML
    cp ${iconsSvg} $out/icons.svg
  '';

in
{
  config = lib.mkIf (cfg.enable && cfg.ingress.enable && cfg.ingress.landing.enable) {
    medinix.ingress.landing.root = landingRoot;
    medinix.ingress.landing.lanRoot = lanLandingRoot;
  };
}
```

@@FILE path="519-ingress-guardrails.nix" lang="nix" role="mod" status="active" lines=110 bytes=4792 src=1-110 bundle=3996-4105>>
```nix
# ---
# id: "ingress-guardrails"
# num: 519
# title: "Ingress guardrails — keep the edge on the mediNix path (advisory, with an escape hatch)"
# status: "active"
# anchors: ["poka-yoke", "design-by-contract", "defense-in-depth", "least-privilege"]
# upstream: "intern"
# provides: ["ingress-guardrails"]
# requires: ["caddy"]
# ---
# Local invariants of the ingress domain — the `_9` anchor at domain level.
#
# Philosophy: the edge has ONE engine (Caddy), ONE edge-bouncer and ONE
# packet filter (nftables). Generic "standard" stacks (nginx, apache,
# iptables) are treated as legacy here.
#
# RT-3 (2026-10-15 aufgeloest): 516 CrowdSec existiert jetzt (Engine liest die
# Caddy-Access-Logs aus dem journald, Bouncer setzt Bans in nftables). Damit ist
# fail2ban Legacy: EIN Edge-Bouncer pro Rand (ADR-51).
#
# These are build-time ASSERTIONS, not a bash gate. Each one carries its reason
# AND how to silence it — nobody should ever be stuck:
#   allow one name:   medinix.ingress.guardrails.allow = [ "nginx" ];
#   disable all:      medinix.ingress.guardrails.enable = false;
{ config, lib, ... }:

let
  cfg = config.medinix;
  g = cfg.ingress.guardrails;

  # Generic "standard" stacks we consider legacy on this edge.
  # name -> { enabled, why, instead }
  legacy = {
    nginx = {
      enabled = config.services.nginx.enable or false;
      why = "Caddy is the single ingress engine (ADR-51); a second proxy is redundant.";
      instead = "Caddy (511)";
    };
    httpd = {
      enabled = config.services.httpd.enable or false;
      why = "Caddy is the single ingress engine (ADR-51); Apache/httpd is redundant here.";
      instead = "Caddy (511)";
    };
    iptables = {
      # Vorher: `config.networking.useIPTables or false`. Diese Option existiert
      # in nixpkgs nicht (geprueft via search.nixos.org, unstable) — das `or`
      # machte die Assertion damit dauerhaft wahr und den Guard wirkungslos.
      # Jetzt auf die echte Groesse gestuetzt, aber NUR wenn mediNix die
      # Firewall fuehrt: im Modus "external" bleibt die Host-Firewall beim Host,
      # dort ist ein iptables-Backend legitim (kein Fehlalarm).
      # Ref: Review 2026-10-17, Finding 21.
      enabled =
        (config.medinix.hostIntegration.firewall or "managed") == "managed"
        && config.networking.firewall.backend == "iptables";
      why = "The stack filters packets with nftables natively (ADR-52).";
      instead = "nftables";
    };
    fail2ban = {
      enabled = config.services.fail2ban.enable or false;
      why = "CrowdSec (516) is the single edge bouncer; a second ban engine duplicates state.";
      instead = "CrowdSec (516)";
    };
  };
  legacyAssertions = lib.mapAttrsToList (n: v: {
    assertion = !(v.enabled && !(lib.elem n g.allow));
    message = ''
      [mediNix/519] "${n}" is enabled — we consider it LEGACY here and advise against it.
        Why:     ${v.why}
        Instead: ${v.instead}
        Really need it?   medinix.ingress.guardrails.allow = [ "${n}" ];
        Disable guardrails: medinix.ingress.guardrails.enable = false;
    '';
  }) legacy;

  # Things the ingress domain needs switched ON. Mode-aware: 511 can run the
  # global Caddy or its own standalone caddy-media unit (chameleon), and the
  # firewall may be managed here or by an external host firewall.
  #
  # Hier stand bis Review 2026-10-17 ein dritter Eintrag `caddy`. Er war
  # tautologisch: dieses Modul ist selbst an `ingress.enable` gebunden (unten),
  # und 511 erzeugt unter `ingress.enable` immer entweder die globale
  # Caddy-Config (dann erzwingt seine Assertion `services.caddy.enable`) oder
  # die standalone `caddy-media`-Unit. `k.on` konnte damit nie false sein —
  # eine Assertion, die nicht ausloesen kann, ist kein Guard, sondern Rauschen
  # (ADR-50: keine tautologischen Assertions).
  keepOn = [
    {
      name = "firewall";
      on =
        (config.networking.firewall.enable or false)
        || (config.networking.nftables.enable or false)
        || (config.medinix.hostIntegration.firewall or "managed") == "external";
      hint = "the packet filter (managed, nftables, or external)";
    }
  ];

  keepAssertions = lib.map (k: {
    # RT-8: selective escape hatch — a single `allow` entry silences exactly
    # one keepOn requirement; disabling ALL of 519 is no longer the only way.
    assertion = k.on || lib.elem k.name g.allow;
    message = ''
      [mediNix/519] ${k.name} is disabled — the ingress domain requires it (${k.hint}).
        Allow explicitly: medinix.ingress.guardrails.allow = [ "${k.name}" ];
        Disable guardrails: medinix.ingress.guardrails.enable = false;
    '';
  }) keepOn;
in
lib.mkIf (cfg.enable && cfg.ingress.enable && g.enable) {
  assertions = legacyAssertions ++ keepAssertions;
}
```

@@FILE path="ingress-access.nix" lang="nix" role="lib" status="active" lines=97 bytes=3982 src=1-97 bundle=4110-4206>>
```nix
# ---
# id: "ingress-access"
# title: "Ein Produzent fuer die effektive vHost-Exposure (Vhost-Override gewinnt)"
# domain: 51
# folder: 51-ingress
# status: active
# kind: library
# complexity: 1
# last_reviewed: 2026-11-03
# provides: ["ingress-access", "51-ingress/ingress-access"]
# requires: []
# links:
#   adr: ADR-51
# anchors: ["single-source-of-truth", "dry", "design-by-contract"]
# ---
# SSOT fuer die effektive `accessGroup` eines vHosts: der Vhost-Override
# (`ingress.vhosts.<name>.accessGroup`) gewinnt, sonst das Manifest.
#
# 511 (Rendering), 513 (DNS) und 518 (Tiles) importieren DIESE Funktion.
# Vorher lasen 513 und 518 das Manifest direkt, waehrend 511 schon aufloeste —
# der Override divergierte dadurch still:
#   accessGroup = "none"   -> 511 rendert keinen vHost, aber 513 publizierte
#                             trotzdem einen Cloudflare-Record (attrNames vhosts
#                             war ungefiltert) und 518 zeigte kein Tile.
#   accessGroup = "public" -> 511 rendert WAN + forward_auth, aber 513 legte
#                             keinen Record an und 518 zeigte kein Tile.
# Der Import ist eine reine Funktion (kein NixOS-Modul), daher keine Kante
# zwischen den Modulen.
{ lib }:
rec {
  accessGroupOf =
    cfg: n: m:
    let
      # `accessGroup` hat einen Default (null) — ein Vhost-Eintrag OHNE
      # accessGroup (z. B. nur `landing = true`) ist deshalb kein
      # "accessed but has no value defined"-Fehler mehr. `or` faengt diesen
      # Modulsystem-Fehler NICHT: die Option ist deklariert, nur ohne Wert.
      override = cfg.ingress.vhosts.${n}.accessGroup or null;
    in
    if override != null then override else (m.accessGroup or "none");

  # WAN-sichtbare Gruppen (511 Rendering, 513 DNS).
  wanGroups = [
    "public"
    "stream"
    "idp"
  ];

  isWan = g: lib.elem g wanGroups;

  # Laeuft 511 in der Host-Caddy (`global`) oder als eigene `caddy-media`-Unit
  # (`standalone`)? `auto` entscheidet anhand von `services.caddy.enable`.
  #
  # Diese Frage brauchen mehrere Module: 511 (Rendering), 516 (aus welcher Unit
  # liest CrowdSec die Access-Logs?) und 519 (Guardrails). Vorher stand die Logik
  # nur in 511, und 516 hatte `caddy-media.service` hartkodiert — im
  # Global-Modus las CrowdSec damit ins Leere (stiller Blindflug, keine
  # Assertion). `caddyEnabled` bleibt Parameter, damit diese Datei eine reine
  # Funktion ohne NixOS-Kante bleibt.
  # Ref: Review 2026-10-17, Finding 13.
  useGlobalOf =
    mode: caddyEnabled:
    if mode == "global" then
      true
    else if mode == "standalone" then
      false
    else
      caddyEnabled;

  # Unit-Name der Caddy-Instanz, aus der 516 die Access-Logs liest.
  caddyUnitOf =
    mode: caddyEnabled:
    if useGlobalOf mode caddyEnabled then "caddy.service" else "caddy-media.service";

  # Ist TLS ueberhaupt aktiv? `acmeHost` holt Zertifikate, `custom` bringt eigene
  # Dateien mit, `internal` braucht den Secure Context (Passkeys, Clipboard).
  # Eine Quelle fuer 511 (Rendering) und 518 (Link-Schema) statt zweier Kopien.
  # Ref: Review 2026-10-17, Finding 26.
  tlsEnabledOf =
    ing: ing.tls.acmeHost != null || ing.tls.mode == "custom" || ing.tls.mode == "internal";

  # Semantische CIDR-Validierung (D-14-02):
  # Prueft, ob ein gegebener CIDR-String syntaktisch und semantisch in private
  # IP-Bereiche faellt (RFC 1918, RFC 6598 CGNAT, RFC 4193 ULA, Loopback, Link-Local)
  # und weder zu weite Praefixe (v4 < /8, v6 < /7) noch fehlerhafte Grenzen enthaelt.
  isPrivateCidr =
    c:
    let
      prefix = lib.toInt (lib.last (lib.splitString "/" c));
      minPrefix = if lib.hasInfix ":" c then 7 else 8;
      maxPrefix = if lib.hasInfix ":" c then 128 else 32;
    in
    builtins.match "(10\\.|192\\.168\\.|172\\.(1[6-9]|2[0-9]|3[01])\\.|127\\.|169\\.254\\.|100\\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\\.|[fF][cCdD][0-9A-Fa-f]{2}:|[fF][eE]80:|::1/).*" c
    != null
    && prefix >= minPrefix
    && prefix <= maxPrefix;
}
```

@@FILE path="ingress-snippet.md" lang="markdown" role="doc" status="" lines=266 bytes=21892 src=1-266 bundle=4211-4476>>
````markdown
# Ingress-Snippets aus der NotebookLM-Wissensbasis

**Quelle:** NotebookLM `❄️NixOs Knowledge Base` (Stand der Quellen: März 2026, 274 Quellen, Schwerpunkt Caddy/NixOS-Wiki/Discourse/GitHub).
**Abgleich:** gegen `5-medinix-core/51-ingress/` (511–519, ingress-access) am 2026-12-16.
**Charakter:** Sammlung verwertbarer Konzepte/Fallstricke/Snippets. Nichts davon ist hier aktiv verdrahtet; Übernahme nur über den normalen Modul-Contract.

## Kurzfazit pro Programm

| Modul | Neues Wissen aus der KB? | Bewertung |
|---|---|---|
| 511-caddy | Ja: mTLS-Fail-open-Bug, `trusted_proxies`/Client-IP hinter Proxy, Plugin-Build, Tailscale-Cert | Fallstricke dokumentieren; aktueller Stack (direktes WAN/LAN, kein Proxy davor, kein mTLS) nicht betroffen |
| 512-pocket-id | Teilweise: Persistenz, Lockout-Risiko, `ENCRYPTION_KEY` | Persistenz/StateDirectory und Setup-Guard bereits vorhanden; Betriebsregeln (2 Keys, Monitoring) als Notiz |
| 513-ddns / 514-acme | Nein | KB hat kein konkretes Cloudflare-DDNS-/Lego-Beispiel; Repo ist strenger (getrennte Tokens, systemd-Credentials) |
| 515-blocky | Konzeptionell: Filterung in DNS-Schicht statt nftables | Repo nutzt bereits `customDNS`; kein Split-DNS-Beispiel in der KB |
| 516-crowdsec | Nein | Keine Quelle in der KB |
| 517-oauth2-proxy | Kleiner Fallstrick: `keyFile`-Option in nixpkgs | Repo bindet Secrets bereits über `%d`-Credential-Pfade ein |
| 518-landingpage | Nein | Nur alte persönliche `homepage_BUNDLED.md`, kein Programmwissen |
| Allgemein | sops-nix/Impermanence/Dendritic-Pattern | sops-nix in Repo verboten (A-08); „Dendritic“ der KB meint flake-parts, nicht ADR-0000 §16 |

---

## 511 Caddy

### 1. mTLS-Fail-open (nixpkgs #494681) — relevant, falls mTLS je eingeführt wird

- **Befund:** Bei Caddy 2.10.2 (nixos-25.11 und unstable) startet Caddy bei fehlender oder kaputter Client-CA-Datei ohne Fehler und akzeptiert dann **jedes** Client-Zertifikat einer systemvertrauten CA. Die Trust-Grenze fällt still aus.
- **Fix:** Caddy >= 2.11.1.
- **Quelle:** https://github.com/NixOS/nixpkgs/issues/494681
- **Konsequenz für 511:** Kein mTLS im aktuellen Stack. Vor Einführung: Version pinnen (>= 2.11.1), CA-Datei als Existenz-/Parse-Check in der Unit bzw. Config-Assertion erzwingen (fail-closed), dedizierte Client-CA + CRL/OCSP oder kurze Zertifikats-TTL, SAN/Hostname prüfen.

### 2. Client-IP hinter Proxy (`trusted_proxies` / `client_ip_headers`)

- Hinter `cloudflared` oder einem anderen Proxy sieht Caddy sonst nur die Proxy-IP; Rate-Limit/Geo/IP-Matcher greifen nicht, und `X-Forwarded-For`/`Cf-Connecting-Ip` sind spoofbar.
- Global (bzw. `extraConfig`):
  ```caddyfile
  trusted_proxies static 127.0.0.1
  # oder: trusted_proxies static private_ranges
  # Cloudflare-Direktpeers: explizite CF-Ranges oder Plugin caddy-cloudflare-ip
  # Tailscale-Peers: 100.64.0.0/10
  ```
  Die Direktive verlangt das Quellmodul (`static` bzw. `http.ip_sources`).
- Für Header wie `Cf-Connecting-Ip` zusätzlich `servers.client_ip_headers` konfigurieren (nixpkgs/opnsense-Kontext: https://github.com/opnsense/plugins/issues/4517).
- Logging/Matcher: `{client_ip}` nutzen; `{remote_ip}` protokolliert weiter die Proxy-IP. `remote_ip`-/`client_ip`-Matcher funktionieren nur mit aufgelöstem Trust.
- **Abgleich 511:** Repo setzt mit `@blocked not remote_ip <trustedCidrs>` auf direkte Peers und loggt `{client_ip}`. Sobald ein Proxy (Cloudflare Tunnel, Tailscale) davor tritt, muss `trusted_proxies` + `client_ip_headers` mitgepflegt werden, sonst kippt `lanAbort`.

### 3. Plugins im NixOS-Paket

- Das Standard-`pkgs.caddy` enthält **keine** Drittanbieter-Plugins (`caddy-dns/cloudflare`, `caddy-cloudflare-ip`, `caddy-tailscale`).
- Deklarativ nur über `pkgs.caddy.withPlugins` mit festem SHA-256-Hash (Supply-Chain-Pinning):
  ```nix
  # Nur Beispiel, nicht in 511 aktiv:
  packages = [
    (pkgs.caddy.withPlugins {
      plugins = [ "github.com/WeidiDeng/caddy-cloudflare-ip@<version>" ];
      hash = "sha256-…";
    })
  ];
  ```
- Aktuell nutzt 511 Vanilla-Caddy; ACME läuft über Lego/514, daher kein DNS-Plugin nötig.

### 4. Tailscale-Zertifikate (nur falls Tailscale-Integration kommt)

- `services.tailscale.permitCertUid = "caddy";` nötig, da Caddy unprivilegiert läuft und sonst keinen Zugriff auf den Tailscale-Cert-Socket hat.
- `caddy-tailscale`-Plugin gilt als experimentell und kann die Caddy-Unit beim `nixos-rebuild` hängen lassen (Timeout, manueller Restart nötig).
- `tailscale_auth`-Provider funktioniert nur für user-owned Devices, nicht für getaggte Geräte.
- Quellen: https://tailscale.com/docs/integrations/web-servers/caddy/caddy-certificates · https://github.com/tailscale/caddy-tailscale

### 5. Bewährtes aus der KB, das 511 bereits umsetzt

- `auto_https off` + explizite TLS-Direktive (Repo: 511/514).
- `forward_auth` gegen oauth2-proxy, Header-Strip vor Auth (Repo: `stripAuthHeaders`).
- `reverse_proxy` mit `header_up X-Real-IP {client_ip}` / `X-Forwarded-For` / `X-Forwarded-Proto/Host` (Repo: 511).
- `handle_errors`/Catch-all und `.local` ohne Auth aber CIDR-gated (Repo: `lanAbort`, catch-all).

---

## 512 Pocket-ID

- **Persistenz ist Pflicht:** `/var/lib/pocket-id` (SQLite) muss über `StateDirectory`/Persistenz erhalten bleiben, sonst sind nach Reboot alle Passkeys weg. Repo: `StateDirectory`, `StateDirectoryMode = "0700"`, `ReadWritePaths = [ svc.stateDir ]` — bereits erfüllt.
- **Lockout-Risiko:** Pocket-ID kennt keine Passwörter; fällt der IdP aus, sind alle forward_auth-Dienste zu. Empfehlungen der KB: mindestens zwei Hardware-Keys (Haupt + Backup) registrieren, IdP-Health separat überwachen.
- **Upstream-Hinweis:** `ENCRYPTION_KEY` (Vorbereitung auf Breaking Change) und `TRUSTED_PLATFORM` (Gin) tauchen in `.env.example`/CLI-Doku auf. Prüfen, ob `services.pocket-id.settings` diese Werte env-seitig benötigt; nicht ungeprüft setzen.
- **Nicht neu:** Passkey-only, Setup-Admin-Dilemma — Repo hat dafür bereits `pocketId.setupCompleted`-Assertion (Review 2026-10-17, Finding 2).

---

## 515 Blocky

- Blocky ist zustandslos (keine DB), beherrscht Custom DNS, Conditional Forwarding, DoH/DoT, DNSSEC.
- **Layer-Regel aus der KB:** Domain-Filterung gehört in den DNS-Resolver (Blocky, L7), nicht in `nftables` (L3/4), weil Domains dort nur einmal aufgelöst werden und bei IP-Wechsel/Boot ohne Netz versagen.
- KB enthält **kein** konkretes Split-DNS-Beispiel für Blocky (Split-DNS dort nur Tailscale/AdGuard). `customDNS` + `clientGroupsBlock` im Repo (515) sind bereits weiter.
- Denylist-/Allowlist-Muster (`denylists`, `allowlists`, `clientGroupsBlock`) sind bekannt; kein Snippet mit Mehrwert.

---

## 517 oauth2-proxy

- **Fallstrick (NixOS-Modul):** Secrets laufen im nixpkgs-Modul nicht über `EnvironmentFile`, sondern über `services.oauth2-proxy.keyFile` (historischer Stand der KB-Quelle). Repo umgeht das bereits sauber über `%d/client-secret` und `%d/cookie-secret` in den `settings` plus systemd-Credentials — beim Modul-Upgrade darauf achten, dass die nixpkgs-Optionen nicht mit `mkDefault` kollidieren.
- Sonst keine Konfigurationsbeispiele/Fallstricke in der KB.

---

## 513 DDNS / 514 ACME / 516 CrowdSec / 518 Landingpage

- **DDNS/ACME:** Die KB enthält nur generische Cloudflare-Token-Hinweise (ACME DNS-01), keine konkreten DDNS-Skripte oder Lego-Tuning-Werte. Der Repo-Stand (separate Tokens für DDNS und ACME, `credRuntime`-Pfad, Assertions gegen gemeinsamen Token) ist strenger als alles in der KB.
- **CrowdSec:** Keine Quelle mit technischem Inhalt (nur Randnotizen/OPNsense-Issue-Titel). Kein Import möglich.
- **Landingpage:** Kein Programmwissen, nur alte persönliche `homepage_BUNDLED.md`.

---

## Allgemein (nicht 51-spezifisch, aber aus dem Abgleich)

- **sops-nix / agenix / Impermanence** dominieren die KB; für mediNix ist sops-nix per Anti-Pattern A-08 verworfen, Secrets laufen über `systemd-creds` (521).
- **„Dendritic Pattern“** meint in der KB flake-parts-Modulkomposition; das ist **nicht** die dendritic-Struktur aus ADR-0000 §16.
- Nützliche generelle Merkregeln, falls systemd-Credentials angefasst werden:
  - `SetCredential=` landet in der Unit (D-Bus-sichtbar) — nur für unkritische Defaults.
  - `LoadCredential=` + `SetCredential=` mit gleicher ID: Pfad-Fehler fällt still auf den Default zurück (fail-open vermeiden).
  - `%d`/`$CREDENTIALS_DIRECTORY` statt hartem `/run/credentials/<unit>` (User-Units, DynamicUser).
  - `systemd-creds`-Limit ~1 MB gesamt pro Service; `--tpm2-pcrs=7+14` statt Default PCR 7 für Boot-Integrität (Repo nutzt `--with-key=tpm2+host`; PCR-Bindung bei Gelegenheit prüfen).

---

# Upstream- & nixpkgs-Audit 2026-12-16 (read-only)

**Gepinnte Basis:** `flake.lock` nixpkgs `e713fda5ec9fad59317d86214b1ee646a11896ea` (lastModified 2026-11-29).
**Geprüfte Pakete in diesem nixpkgs:** `pocket-id` 2.19.3, `caddy` 2.11.9, `lego` 5.6.0, `oauth2-proxy` 7.15.6.
**Upstream-Stand:** Pocket-ID v3.2.0 (Docs aktuell; nixpkgs pinnt noch v2.19.3), Caddy v2.11.9 (GitHub latest).

## 1. `512-pocket-id.nix`

### Ist-Stand Repo
- `512-pocket-id.nix:207-213`: `services.pocket-id.settings = { UNIX_SOCKET = svc.uds_path; TRUST_PROXY = true; }` — **kein `ENCRYPTION_KEY`**, keine `credentials`, keine `environmentFile`.
- `512-pocket-id.nix:224-231`: `RuntimeDirectoryMode = "0770"`, `UMask = lib.mkForce "0007"` gegen nixpkgs-Default `0077`.
- `512-pocket-id.nix:99` (Description) und `:19` (Kommentar): `{name}.local` statt `.lan`.

### Upstream-/nixpkgs-Befund
- **Pocket-ID v2.0.0 Migration Guide** (https://pocket-id.org/docs/setup/major-releases/migrate-v2):
  - `ENCRYPTION_KEY` ist **mandatory** (mindestens 16 Zeichen).
  - `KEYS_STORAGE` und `KEYS_PATH` **entfernt** (JWKs immer in der DB).
  - `DB_PROVIDER` **entfernt** (DB-Typ wird aus `DB_CONNECTION_STRING` erkannt).
  - `LDAP_ATTRIBUTE_ADMIN_GROUP` → `LDAP_ADMIN_GROUP_NAME`.
- **nixpkgs-Modul** (`nixos/modules/services/security/pocket-id.nix` in gepinntem nixpkgs):
  - Optionen: `environmentFile` (path, default `/dev/null`), `credentials` (attrsOf path, Beispiel `ENCRYPTION_KEY = "/run/secrets/pocket-id/encryption-key"`), `settings`, `dataDir`, `user`, `group`.
  - `credentials` mappt `<VAR>` auf `LoadCredential = [ "<VAR>_FILE:<path>" ]` und der Start-Script macht `export <VAR>="$(systemd-creds cat <VAR>_FILE)"`. Es nutzt **`LoadCredential` (nicht `LoadCredentialEncrypted`)** — ein versiegelter `.cred`-Blob würde damit roh/verschlüsselt an Pocket-ID gehen. Für sealed Credentials also nicht direkt verwenden.
  - Modul warnt bei `settings.ENCRYPTION_KEY` (Klartext im Store) und bei `DB_PROVIDER`/`KEYS_PATH`/`KEYS_STORAGE`/`LDAP_ATTRIBUTE_ADMIN_GROUP` (deprecated, v2-Migration).
  - Modul setzt `UMask = "0077"` fest in `serviceConfig`.
- **Upstream-Env-Doku** (https://pocket-id.org/docs/configuration/environment-variables):
  - `ENCRYPTION_KEY`: Default none, **required**; `ENCRYPTION_KEY_FILE` wird als Pfad gelesen (Hinweis aktuell v3-Doku: „read as is, trailing newline included“ — Blob ohne Newline erzeugen; für v2 gilt `ENCRYPTION_KEY_FILE` seit PR #682).
  - `UNIX_SOCKET_MODE`: existiert (Commit `7677a3d` / PR #661, 2025-06-18, vor v2.0.0) und setzt die Socket-Rechte explizit (z. B. `0660`).
- **Upstream v3:** v3.2.0 ist aktuell; v3-Umstieg hat weitere Breaking Changes (`DB_CONNECTION_STRING` zeigt auf Ordner; Upgrade-Tool wird beim ersten Start von GitHub geladen, Offline-Fallback nötig; `AUTO_CREATE_OIDC_CLIENT_SECRET`→`AUTO_CREATE_CLIENT_SECRET`). nixpkgs pinnt noch v2.19.3 → erst relevant beim nixpkgs-Update.

### Risiko
- `ENCRYPTION_KEY` fehlt: **BLOCKER** (v2 startet ohne Key nicht).
- `UMask = lib.mkForce "0007"`: **MITTEL/INFO** — unnötig breit (Gruppe erhält Schreibrechte auf alle neu erzeugten Dateien); der `0077`-Default des Moduls ist besser. Für den Caddy-Zugriff auf den Socket reicht `UNIX_SOCKET_MODE = "0660"` (Caddy ist Mitglied der Gruppe `pocket-id` über 511 `extraGroups`).

### Fix-Vorschlag (minimal, sealed-only)
1. Neue Option z. B. `medinix.pocketId.encryptionKeyCredential` (`lib.types.nullOr lib.types.str`, default `null`) in `5-medinix-core/default.nix:291-294`; Assertion in 512: bei `enable && active` muss sie gesetzt sein (analog 514 `credPath != null`). Blob: `systemd-creds encrypt --name=encryption-key --with-key=tpm2+host` aus `openssl rand -base64 32` **ohne** Trailing-Newline.
2. In `512-pocket-id.nix`:
```nix
services.pocket-id.settings = {
  UNIX_SOCKET = svc.uds_path;
  UNIX_SOCKET_MODE = "0660";
  TRUST_PROXY = true;
};
# im service-factory-extraConfig:
extraConfig = {
  RuntimeDirectory = "pocket-id";
  RuntimeDirectoryMode = "0770";
  StateDirectoryMode = "0700";
  RestrictNetworkInterfaces = [ "lo" ];
  ReadWritePaths = [ svc.stateDir ];
  LoadCredentialEncrypted = [ "encryption-key:${cfg.pocketId.encryptionKeyCredential}" ];
  Environment = [ "ENCRYPTION_KEY_FILE=%d/encryption-key" ];
  # UMask = lib.mkForce "0007" entfernen -> Modul-Default 0077
};
```
`%d` in `Environment=` ist in systemd dokumentiert unterstützt (systemd `docs/CREDENTIALS.md`); `services.pocket-id.credentials` bewusst **nicht** nutzen (nutzt unverschlüsseltes `LoadCredential` + `systemd-creds cat`). Ein `notMedia`-Check in 521 wäre konsistent.

## 2. `511-caddy.nix`

### Ist-Stand Repo
- `511-caddy.nix:409`: `pkgs.caddy` (Vanilla, gepinnte nixpkgs-Version 2.11.9).
- Keine `client_auth`-Definition in 511.
- `511-caddy.nix:157-160`: `globalOptions = admin … auto_https off` — **kein `trusted_proxies`/`client_ip_headers`**.
- `511-caddy.nix:149-151`: `lanAbort` nutzt `@blocked not remote_ip …` (direkte Peers).

### Upstream-/nixpkgs-Befund
- Gepinntes nixpkgs: `pkgs/by-name/ca/caddy/package.nix:18` → `version = "2.11.9"`. GitHub latest release: v2.11.9 (2026-11-05).
- **CVE-2026-27586** (GHSA-hffm-g8v7-wrv7): mTLS-Fail-open in `ClientAuthentication.provision()`, betroffen `< 2.11.1`, gefixt `2.11.1`. https://github.com/advisories/GHSA-hffm-g8v7-wrv7
- **CVE-2026-27585** (GHSA-4xrr-hq4w-6vf4): Backslash/Glob-Bypass im `try_files`-File-Matcher. GitHub-Advisory nennt betroffen `< 2.11.0` / patched `2.11.0`; NVD/GitLab nennen patched `2.11.1`. In beiden Fällen ist 2.11.9 abgedeckt. https://github.com/caddyserver/caddy/security/advisories/GHSA-4xrr-hq4w-6vf4
- **2.11.8/2.11.9:** v2.11.9 (2026-11-05) fixt Regression aus 2.11.8 und macht **widersprüchliche `client_auth`-Definitionen beim Mergen von TLS-Policies zum Caddyfile-Fehler** (PR #8306) statt still die erste zu behalten. Repo hat keine `client_auth` → kein Impact.
- **`trusted_proxies`/`trusted_proxies_unix`/`client_ip_headers`** (https://caddyserver.com/docs/caddyfile/options):
  - Default: keine Proxies vertraut; `{client_ip}` = direkte Remote-IP; `remote_ip`-Matcher/CIDR-Abort bleibt auf der direkten Verbindung.
  - Hinter Proxy nötig: `trusted_proxies static …` (bzw. `trusted_proxies_unix` für UDS-Front-Proxy), `trusted_proxies_strict` (rechts-nach-links-Parsing für Cloudflare/HAProxy), `client_ip_headers Cf-Connecting-IP X-Forwarded-For` (nur zusammen mit `trusted_proxies` wirksam). Zusätzlich `client_ip`-Matcher statt `remote_ip` für `lanAbort` verwenden, sobald ein Proxy vorgeschaltet ist.

### Risiko
- CVE-Status: **OK** (2.11.9 >= 2.11.1; 2.11.1-Fix enthalten).
- Breaking Change `client_auth`: **OK** (nicht verwendet).
- Aktueller Direktbetrieb ohne Proxy: **OK** — nichts ändern.

### Fix-Vorschlag
- Keine Aktion für Version/Trust nötig; optional `assertion = lib.versionAtLeast pkgs.caddy.version "2.11.1";` in 511 als Downgrade-Schutz (nur Info).
- Doku/Notiz für späteren Proxy (nicht jetzt einbauen): Snippet in `globalOptions` bzw. `servers {}`:
```caddyfile
servers {
  trusted_proxies static 127.0.0.1   # cloudflared lokal; Tailscale 100.64.0.0/10; Cloudflare-Ranges separat
  trusted_proxies_strict
  client_ip_headers Cf-Connecting-IP X-Forwarded-For
  # trusted_proxies_unix             # wenn Front-Proxy über UDS verbindet
}
```
und `lanAbort` von `remote_ip` auf `client_ip` umstellen (sonst prüft der Matcher die Proxy-IP).

## 3. `514-acme.nix`

### Ist-Stand Repo
- `514-acme.nix:33`: `credRuntime = "/run/credentials/acme-${acmeHost}.service/cf-token"`.
- `514-acme.nix:136-142`: `EnvironmentFile = [ credRuntime cfTuningEnv ]`, `LoadCredentialEncrypted = [ "cf-token:${credPath}" ]`.
- `514-acme.nix:39-43`: `CLOUDFLARE_POLLING_INTERVAL=10`, `CLOUDFLARE_PROPAGATION_TIMEOUT=120`.
- `514-acme.nix:126-130`: `dnsProvider = "cloudflare"; dnsResolver = "1.1.1.1:53"`.

### Upstream-/nixpkgs-Befund
- Gepinntes nixpkgs: `lego` 5.6.0, `security.acme` Modul mit `environmentFile` (`nullOr path`) und **`credentialFiles`** (`attrsOf path`, Keys müssen auf `_FILE` oder `_PATH` enden; Implementierung: `Environment = "K=%d/K"`, `LoadCredential = "K:V"` — **plain `LoadCredential`, nicht encrypted**).
- systemd: `%d` ist in `Environment=` und `ExecStart=` durch Specifier-Expansion gültig (systemd `docs/CREDENTIALS.md`), aber **in `EnvironmentFile=` nicht** (Doku/Test: kein Specifier-Expansion in Pfad oder Dateiinhalt; Dateien werden aus dem Manager-Dateisystem gelesen). Hartkodierter `/run/credentials/<unit>`-Pfad ist für Systemdienste der dokumentierte Fallback; aktueller Pfad ist deterministisch, weil das nixpkgs-Unit `acme-${cert}` heißt.
- lego-Cloudflare-Doku (https://go-acme.github.io/lego/dns/cloudflare/): `CLOUDFLARE_DNS_API_TOKEN` ist Alias für `CF_DNS_API_TOKEN`; `_FILE`-Suffix wird unterstützt; `CLOUDFLARE_POLLING_INTERVAL` und `CLOUDFLARE_PROPAGATION_TIMEOUT` sind gültige Additional-Configuration-Variablen (v5.6.0).
- Content-Format des Blobs ist `CF_DNS_API_TOKEN=<token>` (`default.nix:720`); EnvironmentFile parst das als KEY=VALUE → gültig.

### Risiko
- **OK** — keine Änderung nötig. `credentialFiles` ist wegen plain `LoadCredential` kein Ersatz für den versiegelten `.cred`-Blob. `%d` in `EnvironmentFile` wäre ein Fehler (nicht expandiert).

### Fix-Vorschlag
- Keine Aktion. Optional Kommentar in 514, warum `credentialFiles` nicht verwendet wird. Falls später modernisiert: sealed Blob auf rohen Token (ohne Newline) umstellen und `Environment = [ "CF_DNS_API_TOKEN_FILE=%d/cf-token" ]` + `LoadCredentialEncrypted` nutzen — Formatwechsel für bestehende Hosts, daher aktuell nicht empfohlen.

## 4. `517-oauth2-proxy.nix`

### Ist-Stand Repo
- `517-oauth2-proxy.nix:112-131`: `services.oauth2-proxy` mit `httpAddress = "unix://${svc.uds_path}"` (`/run/oauth2-proxy/oauth2-proxy.sock`), `reverseProxy = true`, `setXauthrequest = true`; `extraConfig = { client-secret-file = "%d/client-secret"; cookie = { secret-file = "%d/cookie-secret"; }; }`.
- `517-oauth2-proxy.nix:133-142`: eigene `LoadCredentialEncrypted` für `client-secret`/`cookie-secret`; `trustedProxyIP` nicht gesetzt.

### Upstream-/nixpkgs-Befund
- Gepinntes nixpkgs: `oauth2-proxy` 7.15.6; Modul baut `allConfig = { … } // cfg.extraConfig` (flacher Merge!) und `mapConfig` macht daraus CLI-Flags; `clientSecretFile`/`cookie.secretFile` bleiben null → Modul erzeugt keine `LoadCredential`-Einträge; `extraConfig` überschreibt nur die genannten Keys, keine `mkDefault`-Kollision. `%d` in `ExecStart`-Flags wird von systemd expandiert.
- **Aber:** `extraConfig.cookie = { secret-file = …; }` ersetzt den kompletten `cookie`-Attrset des Moduls (Domain/secure/expire/name/refresh/httponly gehen verloren). Aktuell gleiche Werte wie oauth2-proxy-Defaults (`cookie-secure=true`, `cookie-httponly=true`, `expire=168h0m0s`, `name=_oauth2_proxy`; https://oauth2-proxy.github.io/oauth2-proxy/configuration/overview/), daher derzeit verhaltensgleich, aber still von Upstream-Defaults abhängig.
- Modul-Warnung `nixos/modules/services/security/oauth2-proxy.nix:632-637`: bei `reverseProxy = true` und leerem `trustedProxyIP` wird gewarnt, dass oauth2-proxy alle Quell-IPs für `X-Forwarded-*` vertraut (Backwards Compatibility). Bei UDS-only-Listener (Gruppe `oauth2-proxy`, `RuntimeDirectoryMode 0770`, `UMask 0007`) ist die Angriffsfläche auf lokale Prozesse mit Socket-Zugriff begrenzt; `trustedProxyIP` pauschal auf `127.0.0.1` zu setzen ist bei Unix-Sockets nicht verifiziert (Peer-IP-Semantik) und sollte nicht blind erfolgen.

### Risiko
- Kein Blocker; `extraConfig.cookie`-Überschreiben: **INFO** (zukünftige Drift), Modulwarnung: **INFO** (lokale UDS-Only-Exposition).

### Fix-Vorschlag (minimal)
- `extraConfig` auf Top-Level-Flag umstellen, damit der Modul-`cookie`-Block erhalten bleibt:
```nix
extraConfig = {
  client-secret-file = "%d/client-secret";
  "cookie-secret-file" = "%d/cookie-secret";  # gleicher CLI-Flag --cookie-secret-file, kein Attset-Ersetzen
};
```
- `LoadCredentialEncrypted` und `%d` unverändert lassen. `trustedProxyIP` erst setzen, wenn Upstream-Verhalten für Unix-Socket-Peers geprüft ist; sonst Warnung akzeptieren.

## 5. Doku-Drift

| Datei/Zeile | Ist | Soll/Fix |
|---|---|---|
| `README.md:453-463` | Slot-Tabelle endet bei 516 → 518; 517 fehlt | Zeile für **517** `oauth2-proxy` (forward-auth), ADR-51, Port/UID 5170 ergänzen |
| `README.md:465-474` | „Planned slots: 517 … bleibt planned“ | Remove/aktualisieren: 517 ist `active` (`status: active` in 517-oauth2-proxy.nix:4) |
| `README.md:668-675` | „Planned“ listet 516 (implemented) und 517 | Planned-Block bereinigen/entfernen |
| `510-ingress-SERVICE.md:121` | `forwardAuthUpstream = "http://127.0.0.1:5170";` | `medinix.ingress.auth.forwardAuthUpstream = "unix//run/oauth2-proxy/oauth2-proxy.sock";` (Default aus 517:197 mit `svc.uds_path = "/run/oauth2-proxy/oauth2-proxy.sock"`, 500-framework.nix:104/126) |
| `512-pocket-id.nix:99` | Description: `via {name}.{domain} or {name}.local.` | `.lan` statt `.local` (511 rendert `.lan`, z. B. `511-caddy.nix:278-280`) |
| `512-pocket-id.nix:19` | Kommentar: `511 delivers: … .local, catch-all.` | `.lan` statt `.local` |
````

# LLM Wiki: `51-access`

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
- Effektive Zugriffsgruppe + Caddy-Modus → `lib/ingress-access.nix`
  (`accessGroupOf`, `isWan` = `public|stream|idp`, `caddyUnitOf`)
- Runtime-Identitäten → `lib/framework.nix`
- Modulbeziehungen → NIXMETA-Header
- Caddy-Implementierung → `511-caddy.nix`
- Domain: `medinix.domain` ist ein **Alias** von `medinix.host.domain`
  (`50-foundation/502-host.nix:24`) — eine Quelle, drei Schreibweisen

**Arbeitsregel:**
- Änderungen an Ingress zuerst gegen den bestehenden Contract prüfen.
- Keine zweite Service-/Route-Inventarliste erzeugen.
- Keine Ownership implizit übernehmen.

## Was hier leicht schiefgeht (hart erarbeitet)

- **`accessGroup` hat EINEN Produzenten.** Die Auflösung lebt in
  `lib/ingress-access.nix` (`accessGroupOf cfg n m`: Vhost-Override gewinnt,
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
  Records kommen aus `routesOf` in `lib/ingress-access.nix`; **keine** Basis-Mappings
  `"lan"`/`"<domain>"` (Blocky behandelt die als Wildcard). `localRecords`-Kollisionen
  brechen den Build. `medinix.ingress.splitHorizon` (bool, Default `true`) schaltet die
  generierten Service-Records ab (nur `localRecords` bleiben).
- **Cloudflare (513) nur explizite WAN-Records:** `wan.<zone>` A-Anker plus CNAMEs für
  `routesOf`-Einträge mit `wanAllowed` (= 55-core mit Manifest-Freigabe plus die zentralen
  Edge-/IdP-Ausnahmen 511 Caddy / 512 Pocket ID aus `wan-policy.json`). Kein `*.domain`/Apex-CNAME,
  keine LAN-only-Namen. ACME (514) bleibt separat mit Wildcard-Zertifikat.
- **WAN braucht TLS+Domain:** `public`/`stream`/`idp` ohne aktives TLS oder ohne
  `medinix.host.domain` sind Eval-Fehler (511). `wanAllowed` ist ein explizites
  Manifest-Feld (Default `false`), keine reine Nummernbereichs-Prüfung.
- **WAN-Gate (519, #121/#125):** Nur `55-core` mit `wanAllowed = true` **und** WAN-Klasse im
  Manifest plus die in `wan-policy.json` benannten Ausnahmen `511`/`512` dürfen WAN-Einträge
  haben; alle anderen Dekaden (insbesondere `56-player`) sind LAN-only fail-closed. Jeder
  WAN-Dienst braucht Homepage-/Landing-Link (`ui.showOnLanding`), einen WAN-Allowlist-Eintrag
  und `pocketIdGroupRestricted = true` + `pocketIdGroups = [ "admins" ]`; befristete Ausnahmen
  brauchen Begründung + Ablaufdatum (`tools/checks/wan_policy.py`).
- **Host-eigene Auflösung:** `networking.extraHosts` (515) enthält alle generierten
  Namen, damit OIDC-Issuer/oauth2-proxy nicht von Blocky/Hairpin abhängen.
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
  Nur kanonische Privat-Netze (`isPrivateCidr`, 511-Assertion): RFC1918 als
  exaktes LAN-Subnetz, RFC6598 nur als enges WG-Peer-Subnetz (Prefix ≥ `/16`,
  pauschales `100.64.0.0/10` ist rot, #250); öffentliche/nicht-kanonische
  CIDRs und Loopback sind Build-Fehler. `lanAbort` blockt Loopback +
  `lanGateway` explizit, auch innerhalb eines vertrauten CIDR.
  `accessGroup = "none"` = gar kein Ingress (kein `.lan`, keine Route in
  513/515), nicht „LAN-only“ — das ist `internal`. Host-Werte: nix-private#20.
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
$FN/bin/nixfmt --check 51-access/*.nix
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
`mediNix-negative-cidr-public`, `mediNix-negative-cidr-cgnat-blanket`,
`mediNix-negative-cidr-noncanonical`, `mediNix-caddy-lan-wg-trusted`,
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
| `cloudflare-dns` | [`513-cloudflare-dns.nix`](513-cloudflare-dns.nix) | active | -/5 | - |
| `crowdsec` | [`516-crowdsec.nix`](516-crowdsec.nix) | active | -/5 | - |
| `ingress-guardrails` | [`519-ingress-guardrails.nix`](519-ingress-guardrails.nix) | active | -/5 | - |
| `oauth2-proxy` | [`517-oauth2-proxy.nix`](517-oauth2-proxy.nix) | active | -/5 | - |
| `pocket-id` | [`512-pocket-id.nix`](512-pocket-id.nix) | active | -/5 | - |

## Interne Abhaengigkeiten (Requires)

Die Module in diesem Ordner benoetigen folgende Bibliotheken/Dateien:

- `caddy`
- `framework`
- `ingress-access`
- `service-factory`

## Dependency Graph

```mermaid
graph TD
  acme["acme"]
  blocky["blocky"] --> framework["framework"]
  blocky["blocky"] --> ingress_access["ingress-access"]
  blocky["blocky"] --> service_factory["service-factory"]
  caddy["caddy"] --> framework["framework"]
  caddy["caddy"] --> ingress_access["ingress-access"]
  caddy["caddy"] --> service_factory["service-factory"]
  cloudflare_dns["cloudflare-dns"] --> service_factory["service-factory"]
  cloudflare_dns["cloudflare-dns"] --> ingress_access["ingress-access"]
  crowdsec["crowdsec"] --> framework["framework"]
  crowdsec["crowdsec"] --> ingress_access["ingress-access"]
  crowdsec["crowdsec"] --> service_factory["service-factory"]
  crowdsec["crowdsec"] --> caddy["caddy"]
  ingress_guardrails["ingress-guardrails"] --> caddy["caddy"]
  oauth2_proxy["oauth2-proxy"] --> framework["framework"]
  pocket_id["pocket-id"] --> ingress_access["ingress-access"]
  pocket_id["pocket-id"] --> framework["framework"]
  pocket_id["pocket-id"] --> service_factory["service-factory"]
```


---
*Maschinell erzeugt durch `python3 tools/medinix-cli.py meta generate-docs` aus den NIXMETA-Headern der oben verlinkten `.nix`-Dateien. Handgepflegt ist nur der Teil ueber der AUTO-GENERATED-Markierung.*

---
id: "ADR-51"
title: "Ingress: Reverse Proxy, TLS, DNS, OIDC und Landingpage"
domain: 51
status: active
complexity: 3
last_reviewed: 2026-12-11
links:
  adr: ADR-0000, ADR-0003, ADR-52, ADR-50
supersedes: [ADR-511, ADR-512, ADR-513, ADR-515, ADR-516, ADR-517, ADR-518]
---

# ADR-51: Ingress: Reverse Proxy, TLS, DNS, OIDC und Landingpage

> **Dekaden-ADR.** Diese Datei buendelt alle Entscheidungen der Dekade 51
> (`5-medinix-core/51-access/`). Die frueheren Einzel-ADRs sind als Abschnitte
> erhalten; ihre IDs bleiben ueber explizite Anker (`#adr-<nummer>`) auffindbar.
> Inhaltlich unveraendert — nur eine Gliederungsebene tiefer eingeordnet.

## Inhalt

- [ADR-511 — Caddy als Chamäleon-Ingress (managed/external/off)](#adr-511)
- [ADR-512 — Pocket ID als OIDC-Provider](#adr-512)
- [ADR-513 — DNS & TLS: Direct A-Records, Lego DNS-01 und Token-Isolation](#adr-513)
- [ADR-515 — Blocky als Split-DNS im Ingress](#adr-515)
- [ADR-516 — CrowdSec als einziger Edge-Bouncer](#adr-516)
- [ADR-517 — Auth-Flow: OIDC, Forward-Auth und die Ausnahmen](#adr-517)
- [ADR-518 — Landingpage als Honeypot (entfernt, ersetzt durch #249)](#adr-518)

---

<a id="adr-511"></a>
## ADR-511 — Caddy als Chamäleon-Ingress (managed/external/off)

- **Module:** `51-access/511-caddy.nix`
- **Port / UID:** 5110 / 5110 · group `caddy` for Lego files (not a catch-all media GID on the daemon)
- **Related:** ADR-512, ADR-513, ADR-514, ADR-518, ADR-551, ADR-552

### Context

One HTTP edge for every registered vhost. Stock `pkgs.caddy`. Certificates come from 514 (Lego DNS-01) or from `tls.mode = custom|internal`. Caddy must not speak ACME.

### Decision (what 511 actually does)

1. **Chameleon.** `ingress.mode`: `auto` reads `services.caddy.enable` and never writes it; `global` injects `virtualHosts`; `standalone` runs `caddy-media` from `/etc/caddy-media/Caddyfile`. Same `allSites` list in both modes.
2. **Sites from `ingress.vhosts` only.** A name is live when the matching `medinix.<name>.enable` is on, the registry has a port, and `accessGroup != none`. 511 does not contain a program list.
3. **Templates & Transport Timeouts.**
   - `stream` (Jellyfin, Audiobookshelf): no `encode` (preserves HTTP 206 Byte-Range streaming and avoids buffering), `flush_interval -1`, `stream_close_delay 5m` (prevents stream/WebSocket cuts across reloads or pause/chunk gaps), and `transport http` with `dial_timeout 5s`, `response_header_timeout 30s`, `read_timeout 300s`, `write_timeout 300s`.
   - `internal` (abort outside `trustedCidrs`), `public` (`encode zstd gzip` + optional `forward_auth`), `idp` (`encode zstd gzip`, no auth, no abort): non-stream routes enforce `transport http` circuit-breaker timeouts (`dial_timeout 5s`, `response_header_timeout 60s`) against hanging backends.
4. **Names.** `https://{name}.{domain}` and optional `dns.hostnames` alias on the wildcard cert. `http://{name}.{domain}` redirects when TLS is on. `http://{name}.lan` is HTTP only — no TLS, no `forward_auth`, CIDR-gated via `lanAbort`.
5. **Apex Redirect (#249).** `518-landingpage.nix` and `http://dashboard.lan` were removed; when a domain and IdP target are available, 511 redirects the bare domain apex (`http(s)://{domain}`) to Pocket ID "My apps" (`medinix.ingress.apexRedirect`).
6. **Auth ratchet.** The auth mode of every 55-core service is frozen per service in `519 frozenCoreAuth`: 552 Audiobookshelf, 555 ReadMeABook, 556 DroppedNeedle = `oidc-native`/`stream`; 551 Jellyfin = `oidc-plugin`/`stream`; 553 Navidrome, 554 Seerr = `forward-auth`/`public`. Manifest/vhost/customConfig reinterpretation, double auth (`public`/`forward_auth` on native/plugin) and proxy bypass (`stream` on Navidrome/Seerr) fail eval. A new 55 service without a frozen entry fails eval.
7. **Auth Decoupling.** `forward-auth` needs an explicit `forwardAuthUpstream` (oauth2-proxy, ADR-517) + `authProxyPresent = true`. Applied **exclusively** to `accessGroup == "public"` (unless `allowUnauthenticated = true`). Navidrome ist `public` hinter `forward_auth` + ExtAuth-Header (kein natives OIDC, siehe #553). `skipPaths` honored. `stream` services (Jellyfin, Audiobookshelf, ReadMeABook, DroppedNeedle) are **never** wrapped with `forward_auth` because native OIDC/app auth would break or double-login. IdP vhost stays `idp` so login cannot deadlock.
8. **TLS files and TLS target values (#165).** `fullchain.pem` + `key.pem` under `/var/lib/acme/{acmeHost}/`. `auto_https off`. Reload target is `caddy.service` or `caddy-media.service`. This point is the canonical record of the TLS target values; `tools/checks/caddy_headers.py` (local gate, no external scanner) enforces them against the declared/generated Caddy configuration (`511-caddy.nix` + `lib/caddy-render.nix`) with negative tests. Sources: Caddy `tls` directive documentation (default minimum `tls1.2`, maximum `tls1.3`; supported curves incl. the post-quantum hybrid, https://caddy.guide/docs/caddyfile/directives/tls) and the Mozilla Server Side TLS intermediate profile (TLS 1.2+1.3, ECDHE AEAD ciphers only).
   - **Protocols:** exactly `protocols tls1.2 tls1.3`, pinned in the renderer (`tlsOptions`) for every TLS vhost. Nothing below TLS 1.2; dropping TLS 1.3 is equally a target-value violation. Pinning (instead of inheriting) makes an upstream default change loud instead of silent.
   - **Ciphers:** exactly the six TLS 1.2 ECDHE AEAD suites `TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256`, `TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256`, `TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384`, `TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384`, `TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256`, `TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256` (Mozilla intermediate set; both ECDSA and RSA authentication stay possible). Legacy block/stream ciphers are excluded. TLS 1.3 suites are not configurable in Go/Caddy and stay at the strong upstream set.
   - **Curves/groups:** deliberately **not** pinned. Caddy's default group list (post-quantum hybrid `x25519mlkem768`, `x25519`, `secp256r1` on current Caddy) must keep evolving with upstream instead of being frozen by mediNix. The gate only guards the override path: any `curves` line must keep `x25519mlkem768` + `x25519` and stay within {`x25519mlkem768`, `x25519`, `secp384r1`, `secp521r1`} (no P-256 override, banned-ratchet `crypto-p256-curve`).
   - **Certificates/ACME:** only declared paths — ACME files issued by 514 (Lego DNS-01, `keyType = "ec384"`, renewal pinned there; Caddy itself never speaks ACME, `auto_https off`), `custom` only with both `certFile` and `keyFile` (mutually exclusive with `acmeHost`, 511 assertions), or the explicitly declared `internal` mode (`auto_https disable_redirects`, LAN/secure-context use). On-demand issuance, forced automation, Caddy-side key generation and TLS secret logging are forbidden subdirectives in the gate. WAN classes without active TLS fail evaluation (511 assertion); WAN exposure itself stays limited to 55-core plus the 511/512 edge/IdP exceptions.
   - **Documented exceptions:** no core CSP header (services bring their own CSP; a blanket core header would break them, #68), `.lan` names stay HTTP-only and CIDR-gated (point 4), and curves stay unpinned as decided above. Anything else deviating from these values is a gate failure, not a silent exception.
9. **One owner per hostname.** Duplicate site labels fail eval.
10. **Systemd Pacing & Readiness.** Standalone `caddy-media` runs with `Type = "notify"` (`READY=1` via `NOTIFY_SOCKET`), `Restart = "always"`, `RestartSec = "2s"`, and `LimitNOFILE = 1048576` (global `caddy` inherits upstream `Type = "notify"` and `LimitNOFILE = 1048576` as `mkDefault`).

### Not in this module

- Avahi / mDNS policy (515)
- Cloudflare records (513)
- Lego issuance (514)
- Per-app icons (service modules → 518)
- Caddy DNS plugins, CrowdSec, rate-limit builds

### Rejected (old ADR-51 text & pitfalls)

- Caddy does DNS-01 itself — no, 514 does.
- Forward-auth on every service (or on `stream`) — no, only `public`.
- fail2ban inside Caddy — not implemented.
- Systemd `WatchdogSec` on Caddy — rejected: Caddy 2.11 sends `READY=1`/`RELOADING=1`/`STOPPING=1` over `NOTIFY_SOCKET`, **not** `WATCHDOG=1` keepalives; setting `WatchdogSec` causes periodic `SIGABRT` restart loops.

---

<a id="adr-512"></a>
## ADR-512 — Pocket ID als OIDC-Provider

**Why.** Need an IdP on the box without Authelia/Keycloak. Pocket ID is small and systemd-native.

**How.** `512-pocket-id.nix` starts `services.pocket-id` on the Unix socket `/run/pocket-id/pocket-id.sock` (UID 5120, no TCP listener). It does not write Caddy, ACME, or DNS. 511 is the only publisher.

**Enable.** `medinix.pocketId.enable = true`. Forward-auth does **not** auto-start this unit (that broke 511 when an external proxy was used).

**Exposure.** `pocketId.exposure` sets the manifest accessGroup: `idp` (browser login, no forward_auth, no CIDR abort; `/api/admin/*` only from private ranges, K-02 #225), `internal` (trustedCidrs only), `none` (no vhost; the IdP is not browser-reachable and is never a forward_auth upstream — 511 talks only to 517).

**First-run guard (RT-2).** Pocket-ID serves `/setup` until the first account exists, and the first created user becomes the admin (first-admin behaviour, upstream initial-setup docs). Since Pocket-ID is the IdP behind `forward_auth`, effective WAN exposure therefore requires the explicit ack `pocketId.setupCompleted = true`. Bootstrap order: `internal` → create admin + passkey → `setupCompleted = true` → `idp`. Same guard as 552/553.

**Auth wiring lives in 511.** Pocket-ID is an OIDC provider without a forward-auth endpoint and is never the `forwardAuthUpstream`; that is 517 oauth2-proxy (UDS) when present. Empty `forwardAuthUpstream` + this unit on → no local forward_auth at all. External proxy → `authProxyPresent` + explicit upstream, this unit stays off unless explicitly enabled.

**Rejected.** Authelia. Three older ADRs (`lightweight-identity`, `oidc-auth-pocketid-authelia`, `pocket-id-oidc-module`) said the same thing twice and kept Authelia as a ghost option.

---

<a id="adr-513"></a>
## ADR-513 — DNS & TLS: explizite WAN-Records, Lego DNS-01 und Token-Isolation

### Kontext
Für den sicheren Zugriff auf Homelab-Dienste über vollqualifizierte Hostnamen (`*.example.com`) sind zwei externe Schnittstellen zu Cloudflare erforderlich:
1. **Namensauflösung (DDNS):** Bekanntgabe der dynamischen öffentlichen IP des Routers für eingehende WAN-Verbindungen.
2. **TLS-Verschlüsselung (ACME):** Ausstellung gültiger Zertifikate (inklusive Wildcard `*.example.com`) ohne offenen Port 80.

### Entscheidung

#### 1. Explizite WAN-Records (Gray Cloud / No Proxy) (**`separation-of-concerns`**)
- Cloudflare fungiert **ausschließlich als autoritativer DNS-Server** (graue Wolke / Proxy disabled).
- 513 veroeffentlicht nur den DDNS-Anker `wan.<zone>` (A) und explizite CNAMEs
  fuer die WAN-Allowlist (`routesOf` + `wanAllowed`: 551-556 und pocket-id).
  **Kein Wildcard-CNAME `*.domain`, kein Apex-CNAME**; LAN-only-Namen und
  `.lan` bleiben oeffentlich unsichtbar.
- Alte `managed-by=mediNix-core/513`-A/AAAA/CNAME-Records werden mit Dry-Run-Liste
  und Loeschlimit (max. 20) aufgeraeumt; `_acme-challenge`-TXT bleiben unberuehrt.
- Das Wildcard-Zertifikat aus 514 deckt weiterhin alle `<dienst>.<domain>`-VHosts
  (auch LAN-only) — Zertifikatsdeckung ist unabhaengig von oeffentlicher DNS-Sichtbarkeit.
- **Vorteile:**
  - Keine Cloudflare-Bandbreitenbeschränkungen oder ToS-Konflikte bei hochbitratigem Video-Streaming (Jellyfin).
  - Maximale LAN-Übertragungsrate ohne Hairpin-Traffic über externe CDN-Knoten.

#### 2. TLS-Ausstellung via Lego & Cloudflare DNS-01 (**`defense-in-depth`**)
- Die Zertifikatsausstellung erfolgt über **Lego** (NixOS ACME-Stack) mittels **Cloudflare DNS-01 Challenge**.
- DNS-01 ist das einzige Verfahren, das Wildcard-Zertifikate ausstellt, ohne Port 80 am Router ins Internet exponieren zu müssen.
- Auslieferung als Unit-Template `acme-<host>`, gehärtet über das systemd `network`-Profil.

#### 3. Strikte Token-Trennung (**`least-privilege`**)
- **Zwei unabhängige Tokens:** DDNS (`513-cloudflare-dns`) und ACME (`514-acme`) nutzen ausnahmslos **getrennte Cloudflare API-Tokens**.
- **Minimaler Scope:** Der ACME-Token besitzt ausschließlich Rechte für `Zone:DNS:Edit` auf die TXT-Records (`_acme-challenge`). Ein Kompromiss des DDNS-Updates kann niemals die Zertifikatsausstellung kompromittieren.

#### 4. Keine Klartext-Secrets im Nix-Store (**`fail-closed`**)
- **Kein `tokenFile`:** Die API-Tokens werden zur Laufzeit ausschließlich als **sealed Credentials** (`LoadCredentialEncrypted`, ADR-521) in den Service injiziert.
- Secret-freie Umgebungsvariablen (DNS-Resolver-Einstellungen, TTLs) werden sauber von sensiblen Tokens getrennt.

### Konsequenzen
- **Sicherheit:** Minimaler Blast-Radius durch separierte Tokens; null Secrets im world-readable Nix-Store.
- **Wartbarkeit:** Ein Zonen-Token deckt alle Wildcard-Vhosts ab; neue Dienste erfordern keine neuen TLS-Zertifikatsanforderungen.

---

<a id="adr-515"></a>
## ADR-515 — Blocky als Split-DNS im Ingress

### Status: accepted (2026-10-25)
### Supersedes: ADR-515-mdns-avahi-aliases (historisch)

### Context
- WAN-Dienste (`caddyClass` `stream`/`public`) sind ueber `{service}.{domain}` erreichbar. Aus dem LAN muss derselbe Name aufloesbar sein, sonst entsteht Hairpin-NAT (Paket geht zum Router und zurueck).
- Bis 2026-10-25 loeste mDNS/Avahi `{service}.local` auf (`51-access/515-mdns.nix`). Das deckte nur `.local` ab, oeffnete UDP/5353 gemaess nixpkgs-Default auf allen Interfaces (Review 2026-10-17, Finding 8) und war nicht deckungsgleich mit den oeffentlichen Namen.
- Split-DNS war zuvor ausdruecklich Host-Sache (`ADR-51-split-dns-note`). Diese Note ist durch die folgende Entscheidung ueberholt.

### Decision
- mediNix betreibt **Blocky** als DNS-Resolver im Ingress: `51-access/515-blocky.nix`, Registry `blocky = mkNoPortWithUnit "blocky" 515 "network" "none" "blocky"` (kein TCP-App-Port, Unit vorhanden; HTTP-API auf `127.0.0.1:5150`).
- DNS lauscht auf `0.0.0.0:53`; Upstream ist DoH (`https://1.1.1.1/dns-query`).
- `customDNS.mapping` wird aus `lib/ingress-access.nix::routesOf` erzeugt (dieselbe Quelle wie 511/513/518): explizite Records fuer `<dienst>.lan`, `<dienst>.<domain>` und Aliasse, Ziel ist die Host-LAN-IP (`medinix.host.lanIp`, sonst Registry-IP), `customTTL 5m`, `filterUnmappedTypes = true`. **Keine Basis-Mappings `"lan"`/`"<domain>"`** (Blockys `customDNS` wuerde sie als Wildcard fuer alle Subdomains beantworten).
- `medinix.ingress.splitHorizon` (bool, Default `true`) schaltet die generierten Blocky-Service-Records ein/aus; `false` liefert nur `blocky.localRecords`. Ein oeffentlicher Wildcard-Fallback wird nie erzeugt.
- `blocky.localRecords` werden ergaenzt, eine Kollision mit generierten Namen bricht den Build. Alle generierten Namen stehen zusaetzlich in `networking.extraHosts`, damit Host-Prozesse (OIDC-Issuer, oauth2-proxy) nicht von Blocky/Hairpin abhaengen.
- mDNS/Avahi und das Modul `515-mdns` entfallen; UDP/5353 wird nicht mehr geoeffnet.

### Consequences
- ✔ Ein Namensraum (`{service}.{domain}`) statt zweier (`*.local` + oeffentlich).
- ✔ Kein mDNS-Broadcast und kein offener UDP/5353 mehr.
- ⚠ DNS wird zur kritischen Abhaengigkeit: faellt Blocky aus, ist die Namensaufloesung gestoert (Fallback: Router-DNS).
- ⚠ Clients muessen den Host als Resolver nutzen (DHCP/Router-Konfiguration, Host-Sache).
- ⚠ Das `customDNS`-Mapping muss die LAN-IP des Hosts (`medinix.host.lanIp`) verwenden, nicht `127.0.0.1`; sonst zeigt der Record fuer LAN-Clients auf sie selbst. Die Host-Domain kommt aus `medinix.host.domain` und bleibt Host-Sache.

### Verification
- `dig @<host> <service>.<domain>` und `dig @<host> example.org` (Mapping vs. Forward).
- `ss -lunp | grep :5353` → kein Avahi-Listener.
- `curl -s http://127.0.0.1:5150/api/blocking/status` (Blocky-HTTP-API erreichbar).
- Registry: `grep -n "blocky =" /home/moritz/repos/mediNix-core/50-foundation/registry.nix`.

### Related
- ADR-511 (Caddy Ingress), ADR-513 (Cloudflare DNS), ADR-514 (ACME)
- ADR-51-split-dns-note (deprecated, Host-Sicht)

---

<a id="adr-516"></a>
## ADR-516 — CrowdSec als einziger Edge-Bouncer

### Kontext

Der Ingress-Domäne fehlte ein Bouncer: `519` liess `fail2ban` bewusst unangetastet
(RT-3), weil `516` nicht existierte — der Rand hatte damit **keinen** aktiven
Bann-Mechanismus. Die Caddy-Access-Logs (511) existieren bereits als JSON im
journald.

### Entscheidung

1. **Genau ein Edge-Bouncer:** CrowdSec (**516**) ersetzt fail2ban. fail2ban gilt
   ab jetzt als Legacy (519, Legacy-Liste).
2. **Logquelle ist journald** — kein zweites Datei-Log, keine Rotation, keine
   doppelte Quelle. Acquisition: `_SYSTEMD_UNIT=caddy-media.service`,
   `labels.type = caddy`; Hub-Collection `crowdsecurity/caddy`
   (= Caddy-Parser + `base-http-scenarios`).
3. **Profile sind Pflicht.** Ohne Profil reagiert CrowdSec auf keine Entscheidung;
   `516` definiert deshalb ein Minimal-Profil (Ban, 4h) fuer `Alert.GetScope() == "Ip"`.
4. **Der Bouncer schreibt nftables nur bei Host-Verwaltung.** Er ist nur aktiv,
   wenn `medinix.hostIntegration.nftables = "managed"`; sonst bricht eine
   Assertion ab (fail-closed, „Publish-Don't-Apply"). Die Host-Pflicht steht in
   `docs/ADMIN-HANDOFF.md`.
5. **Regel-Teilung:** `503`/`520` liefern ausschliesslich die **Basis**-Firewall;
   Ban-Regeln kommen ausschliesslich aus `createRulesets` des Bouncers — eine
   Verantwortlichkeit pro Regelart.
6. **UPG:** Der Account `crowdsec` (UID = GID = **5160**) gehört der Engine;
   `systemd-journal` kommt ausschliesslich als `extraGroups` dazu
   (ADR-0000 §4: `media` nie als Primärgruppe, hier nicht einmal nötig).

### Konsequenzen

- Der Rand hat erstmals einen wirksamen Bann-Mechanismus (Engine + Bouncer).
- Ein zweiter Bann-Mechanismus (fail2ban) ist per Guardrail verboten.
- Ohne Hub-Netz beim ersten Start installiert `cscli` die Collection nicht —
  Logs werden dann nicht ausgewertet (beobachtbar ueber `cscli collections list`).
- Bei `hostIntegration.nftables != "managed"` muss der Host die Durchsetzung
  uebernehmen; die Entscheidung ist im Build erzwungen.

---

<a id="adr-517"></a>
## ADR-517 — Auth-Flow: OIDC, Forward-Auth und die Ausnahmen

### Status: active
### Date: 2026-10-17
### Source: `51-access/511-caddy.nix` (`forward_auth`), `51-access/512-pocket-id.nix` (OIDC-IdP), nixpkgs `services.oauth2-proxy`
### Related: ADR-512 (Pocket ID), ADR-521 (Secrets), ADR-0000 (Dezimalrahmen)

### Kontext
Pocket ID (512) ist ein **OIDC-Provider ohne forward-auth-Endpoint** (`511` erzwingt
das per Assertion). Für ein Login *vor* einer App braucht Caddy einen **Auth-Proxy**.
Zugleich haben nicht alle Dienste ein eigenes OIDC.

### Entscheidung

**Verbindliche Auth-Kette für WAN-Dienste (Priorität, fail-closed):**
1. natives OIDC der App gegen Pocket ID (kein Caddy-`forward_auth`) —
   `552` Audiobookshelf, `555` ReadMeABook, `556` DroppedNeedle;
2. OIDC-Plugin/Erweiterung — `551` Jellyfin (SSO-Auth-Plugin);
3. Caddy-`forward_auth` via oauth2-proxy (517) nur als Notlösung — *arr,
   SABnzbd, ntfy, Gatus; `553` Navidrome via ExtAuth-Header;
   `553` Navidrome, `554` Seerr. Keine Stufe 4: App-Login-Ausnahme/`allowUnauthenticated` verboten (Nutzer-Gesetz 2027-01-01), kein 55-Dienst ohne Pocket ID; 519 erzwingt die Rangfolge per Assertion.

`accessGroup` (`stream`/`public`) ist Routing, keine Aussage über OIDC-Fähigkeit.
`555` ReadMeABook und `556` DroppedNeedle **haben natives OIDC** (Upstream-Doku
in den Modulköpfen); niemals als „kein OIDC“ = `allowUnauthenticated`/blind
`forward_auth` behandeln.

1. **Dienste MIT nativem OIDC → Pocket ID (app-nativ, kein Proxy):**
   Audiobookshelf (552), ReadMeABook (555), DroppedNeedle (556) und Jellyfin
   (551, via SSO-Plugin). Alle bleiben `accessGroup = "stream"` (kein
   `forward_auth`); die App authentifiziert selbst gegen Pocket ID.
   - **552:** `authActiveAuthMethods = ["openid"]`, in der ABS-DB belegt.
   - **555 ReadMeABook:** natives OIDC (Upstream-Doku
     `documentation/backend/services/auth.md`: „OIDC Authentication … Status:
     Implemented“, Config-Keys `oidc.*`; Callback
     `{PUBLIC_URL}/api/auth/oidc/callback`). 555 setzt `PUBLIC_URL` aus der
     Host-Domain; Issuer/Client/Secret werden in ReadMeABook (Admin > Settings
     > Auth) gesetzt. **Nicht** `allowUnauthenticated` — die Assertion in 555
     verbietet es.
   - **556 DroppedNeedle:** natives OIDC (Upstream-Doku
     `docs/accounts-and-sign-in.md`: „Any OpenID Connect provider works …
     Pocket ID“; Settings > Sign-in and access > Single sign-on; Callback
     `/api/v3/auth/oidc/callback`). 556 setzt `TRUSTED_PROXY_IPS` und
     `ALLOW_PASSWORD_LOGIN=false` (Break-glass `allowPasswordLogin = true`).
     **Nicht** `allowUnauthenticated` — die Assertion in 556 verbietet es.
   **Navidrome (553) gehört NICHT hierher** — Korrektur 2026-12-01: die App hat
   kein natives OIDC. Upstream ist `navidrome/navidrome#858` als `not_planned`
   geschlossen (2025-08-06). 553 nutzt deshalb den dokumentierten ExtAuth-Weg:
   `accessGroup = "public"` → Caddy `forward_auth` (Pocket ID) → Header
   `X-Auth-Request-User` → Navidrome `ExtAuth` mit
   `ND_EXTAUTH_TRUSTEDSOURCES = "@"` (nur Caddy-Unix-Socket). Subsonic-Clients
   brauchen einen proxyfaehigen Zugang oder bleiben LAN-only; kein
   unauthentifizierter `/rest/*`-Bypass. Befund: `SCRATCHBOARD` `S-120`.
2. **Dienste OHNE OIDC → Caddy `forward_auth` → oauth2-proxy → Pocket ID:**
   Sonarr/Radarr/Readarr/Lidarr/Prowlarr (532–536), SABnzbd (539),
   ntfy (581), Gatus (582).
3. **Seerr (554) hat kein natives OIDC und kein Plugin:**
   554 bleibt `public` **ohne** `allowUnauthenticated`, Stufe-3-Notfall hinter oauth2-proxy-`forward_auth` gegen Pocket ID; sein eigener
   Mehrbenutzer-Login (Nutzerentscheidung 2026-12-20). Jellyfin (551) ist
   dagegen `stream` mit nativem OIDC per SSO-Plugin (Punkt 1), kein „eigenes
   Login“-Sonderfall.

### Proxy-Wahl: oauth2-proxy (tinyauth geblacklistet, caddy-security verworfen)

| Kriterium | oauth2-proxy 7.15.5 (MIT) | tinyauth 5.2.0 | caddy-security (Plugin) |
|---|---|---|---|
| Status | **gewaehlt** | **geblacklistet** (`50-foundation/BANNED_TECHNOLOGIES.md`: **kein Passkey-Support**) | verworfen |
| Extra-Daemon | 1 (nixpkgs-Modul `services.oauth2-proxy`) | 1 | 0 |
| Caddy-Umbau | **keiner** — `511` spricht `forward_auth` schon | keiner | **eigener Caddy-Build** (`pkgs.caddy.withPlugins` — in nixpkgs vorhanden, aber FOD + Hash-Pflege + Rebuild je Update) |
| Passkeys | ja (OIDC gegen Pocket ID) | **nein** | ja |
| Lizenz | MIT | AGPL-3.0 | — |
| Lizenzen | MIT | AGPL-3.0 | — |

**Entschieden: oauth2-proxy** — geringste bewegliche Teile am kritischsten Bauteil
(Ingress): ein kleiner Daemon aus nixpkgs, **kein** Caddy-Rebuild, `511` ist bereits
kompatibel (`authProxyPresent` + `forwardAuthUpstream` + `forwardAuthUri`).

### Konsequenzen / nötige Änderungen

- **Neu `51-access/517-oauth2-proxy.nix`** (UDS-only auf
  `unix:///run/oauth2-proxy/oauth2-proxy.sock`, `accessGroup = "none"`,
  Port/UID 5170 nach ADR-0000): `services.oauth2-proxy` mit `provider = "oidc"`,
  `oidcIssuerUrl` = Pocket-ID, Client-ID + **versiegelte** Credentials
  (`clientSecretCredential`/`cookieSecretCredential` mit `--name=client-secret`
  bzw. `--name=cookie-secret`, gelesen aus `%d/client-secret` und
  `%d/cookie-secret`, ADR-521), PKCE `S256`, `setXauthrequest = true`,
  `reverseProxy = true`, expliziter `trustedProxyIP` statt Trust-all.
- **`511` muss `/oauth2/*` auf jedem geschützten vhost an den Proxy routen** —
  sonst ist der Browser-Callback (`/oauth2/start`, `/oauth2/callback`) nicht
  erreichbar und `forward_auth` kann nie einloggen. Das ist der eigentliche
  fehlende Baustein.
- **Host-Config** aktiviert: `medinix.oauth2Proxy.enable = true` und die zwei
  versiegelten Credential-Pfade (`clientSecretCredential`,
  `cookieSecretCredential`, jeweils absoluter Pfad-String wegen Store-Schutz).
  `oidcIssuerUrl` muss eine `https://`-URL sein (Assertion); leere
  `emailDomains`-Eintraege werden abgelehnt. `medinix.authProxyPresent = true` sowie
  `ingress.auth.forwardAuthUpstream = "unix//run/oauth2-proxy/oauth2-proxy.sock"`
  setzt 517 per `mkDefault`; `forwardAuthUri = "/oauth2/auth"` bleibt an 511.
- **554 Seerr:** `forward-auth` (public hinter oauth2-proxy gegen Pocket ID, kein natives OIDC).
- **551 Jellyfin:** bleibt `stream` — natives OIDC per SSO-Plugin.
- **552/555/556:** OIDC-Client in Pocket ID registrieren; die App-Settings setzt
  der Host (552/555/556 haben natives OIDC; 553 nutzt ExtAuth per Header).

### Offen
- Callback-Hostname/Pfad: oauth2-proxy nutzt `proxyPrefix = "/oauth2"` **auf dem
  jeweiligen vhost** (kein eigener öffentlicher vhost nötig).
- Ob 552/553 eigene OIDC-Options bekommen oder der Host die App-Settings setzt.

### Umsetzung (2026-10-17)

Beide Teile sind gebaut (Review 51-access, Finding 19):

- **511 reicht `/oauth2/*` durch** (`handle /oauth2/* { reverse_proxy
  <forwardAuthUpstream> }` vor der `route`, Pfad ungestrippt). Gilt für externe
  wie für den lokalen Proxy. Beweis: der gerenderte Caddyfile aus
  `checks.mediNix-ingress-header-strip` enthält das `handle` vor der `route`.
- **`51-access/517-oauth2-proxy.nix`** existiert: UDS-only auf
  `/run/oauth2-proxy/oauth2-proxy.sock` (UID 5170, kein TCP-Listener),
  `provider = "oidc"`, PKCE `S256`, `setXauthrequest`/`reverseProxy` gesetzt,
  `accessGroup`-Klasse bleibt am jeweiligen Dienst (kein eigener vhost).
- **Kein manueller Spiegel mehr:** `medinix.authProxyPresent` und
  `ingress.auth.forwardAuthUpstream` werden von 517 per `mkDefault` gesetzt -
  der Host schaltet nur `medinix.oauth2Proxy.enable` und die zwei versiegelten
  Credentials (`clientSecretCredential`, `cookieSecretCredential`, ADR-521).
- Registry: `oauth2-proxy = mkService "oauth2-proxy" 517 "network" "none"` —
  Port und UID kommen aus der einen Formel (ADR-0000), nichts hartkodiert.
- Negativ-Fixtures nageln es fest: `mediNix-negative-oauth2-issuer`,
  `mediNix-negative-oauth2-issuer-http`, `mediNix-negative-oauth2-secrets`,
  `mediNix-negative-oauth2-email-domains` und
  `mediNix-negative-oauth2-email-blank`; `mediNix-oauth2-proxy-upg` pinnt
  UPG/User/Group/kein DynamicUser/Restart/`network-online.target` und die
  `%d`-Credential-Pfade im ExecStart.

**Weiterhin offen:** Punkt 2 dieser ADR (Sonarr/Radarr/Readarr/Lidarr/Prowlarr
und ntfy/Gatus hinter den Proxy) heißt für den Host aktiv
`accessGroup = "public"` setzen — die Registry führt diese Dienste als
`internal`, und 511 rendert `forward_auth` nur für `public`. Punkt 3 ist
umgesetzt: `554` Seerr ist Stufe-3-Notfall `public` hinter oauth2-proxy (kein natives OIDC, keine App-Login-Ausnahme); `555`/`556` sind dagegen `stream` mit nativem OIDC.

---

<a id="adr-518"></a>
## ADR-518 — Landingpage als Honeypot (superseded / removed by #249)

> **Status (2026-12-29, #249):** Removed. `518-landingpage.nix`, `http://dashboard.lan`,
> and `medinix.ingress.landing.*` were deleted. App discovery moved to Pocket ID
> "My apps", with a host-agnostic domain-apex redirect (`medinix.ingress.apexRedirect`)
> in `511-caddy.nix` / `lib/caddy-render.nix`. All WAN-exposed `55-core` services
> (`551`–`556`) are guest-visible (`pocketIdGroupRestricted = false`, `pocketIdGroups = [ ]`).
> This anchor stays for historical references.

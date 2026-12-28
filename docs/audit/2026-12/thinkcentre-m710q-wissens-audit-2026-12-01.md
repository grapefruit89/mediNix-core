---
title: Wissens-Audit M710q → mediNix-core (2026-12-01)
status: active
---
# Wissens-Audit M710q → mediNix-core (2026-12-01)

> **Audit-Status (Issue #80):** abgeschlossen, Wissens-Migration dokumentiert; Quelle bleibt Vault, Ziel ist Code/Doku im Repo. Archiv-Ort nach `docs/CONVENTIONS.md` (`docs/audit/<jahr-monat>/` ist das einzige Archiv fuer Ausgemustertes); nicht als aktive Wahrheit lesen.


> **Auftrag:** Wissens-Audit des Vault-Bestands `Nobara-PC: /home/moritz/Obsidian/Linux/thinkcentre-m710q`
> gegen die kanonische Entwicklungsquelle `Nobara-PC: /home/moritz/repos/mediNix-core`
> und kontrollierte, belegte Dokumentations-Synchronisation.
>
> **Rollen:** QUELLE = `Nobara-PC: /home/moritz/Obsidian/Linux/thinkcentre-m710q` (nur gelesen, unverändert).
> ZIEL = `Nobara-PC: /home/moritz/repos/mediNix-core` (nur ergänzt).
> q958 wurde nicht berührt. Keine Commits, keine Builds.
>
> **Grundsatz:** Wissen migrieren, nicht kopieren. Jede technische Aussage wurde gegen den
> aktuellen Code geprüft; die vier Ebenen **dokumentierte Absicht / implementierte Definition /
> aktivierte Konfiguration / nachgewiesene Laufzeitwirkung** bleiben getrennt.

---

## 1. Umfang

### 1.1 Untersucht (Quelle)

| Datei | Rolle im Audit |
|---|---|
| `Nobara-PC: /home/moritz/Obsidian/Linux/thinkcentre-m710q/AGENTS.md` | Invarianten, Wrapper-Zwang, Array-Schutz |
| `Nobara-PC: /home/moritz/Obsidian/Linux/thinkcentre-m710q/map.md` | Task-to-File-Matrix, harte Systemgrenzen |
| `Nobara-PC: /home/moritz/Obsidian/Linux/thinkcentre-m710q/RUNBOOK.md` | 5 Betriebsrezepte (Caddy-Gate, Routecheck, Container, Fehler, Platten) |
| `Nobara-PC: /home/moritz/Obsidian/Linux/thinkcentre-m710q/_dienste.md` | Live-Setcard: 18 laufende Container |
| `Nobara-PC: /home/moritz/Obsidian/Linux/thinkcentre-m710q/_netzwerk.md` | Interfaces, Ports, Docker-Bridges |
| `Nobara-PC: /home/moritz/Obsidian/Linux/thinkcentre-m710q/_hardware.md` | M710q, i5-7400T, 15,5 GiB, 6 Datenträger |
| `Nobara-PC: /home/moritz/Obsidian/Linux/thinkcentre-m710q/_system.md` | Unraid 7.4, Kernel 6.18.60, Array 94–96 % |
| `Nobara-PC: /home/moritz/Obsidian/Linux/thinkcentre-m710q/netzwerk/2026-11-30-edge-firewall-rate-limit-und-crowdsec.md` | **Kern-Dokument**: Kernel-Rate-Limit, Whitelists, CrowdSec-Bilanz, `rp_filter` |
| `Nobara-PC: /home/moritz/Obsidian/Linux/thinkcentre-m710q/system/scratchboard-unraid.md` | Caddy-Stand, CrowdSec-Ersatzmatrix, Protokoll-Politik |
| `Nobara-PC: /home/moritz/Obsidian/Linux/thinkcentre-m710q/dienste/navidrome-sso-und-oidc-architektur.md` | **Kern-Dokument**: Navidrome ohne OIDC, ExtAuth-Vorfall (CVSS 9.8) |
| `Nobara-PC: /home/moritz/Obsidian/Linux/thinkcentre-m710q/dienste/caddy/security-invariants.md` | Master-ADR/Lastenheft, 6 Architekturziele (teilweise gelesen) |
| `Nobara-PC: /home/moritz/Obsidian/Linux/thinkcentre-m710q/netzwerk/auth-stack-und-wan-routen.md` | nur Überschriften-Scan (11 Abschnitte) |
| `Nobara-PC: /home/moritz/Obsidian/Linux/thinkcentre-m710q/system/secrets-matrix-und-rotation.md` | nur Überschriften-Scan (17 Secrets, Rotation) |

### 1.2 Untersucht (Ziel)

`AGENTS.md`, `map.md`, `docs/INDEX.md`, `docs/NAVIGATION.md`, `docs/RUNBOOK.md`,
`docs/meta/SCRATCHBOARD.md`, `docs/meta/decisions.json`, `docs/ingress-security-matrix.md`,
`docs/adr/ADR-51/517/520`, `52-security/520-core-security.nix`, `52-security/526-zonen.nix`,
`51-ingress/511-caddy.nix` (gezielt), `51-ingress/514-acme.nix`, `51-ingress/516-crowdsec.nix`,
`51-ingress/519-ingress-guardrails.nix`, `50-foundation/500-host-baseline.nix`,
`50-foundation/memory-policy.nix` (teilweise), `55-playback/552-audiobookshelf.nix`,
`55-playback/553-navidrome.nix` (gezielt), `50-foundation/BANNED_TECHNOLOGIES.md` (§Caddy-Plugins),
`50-foundation/registry.nix` (`mkUdsService`), `docs/agents/02-medinix-core/.../caddy-plugins.md`.

### 1.3 Nicht untersucht — und warum

- **`historie/` (6 Dateien), `tools/`-Beschreibungen, `dienste/`-Einzeldokus zu HA, Homepage,
  Beszel, Syncthing, Jellyfin-Audit**: kein Architektur-Transfer erwartet; die Themen sind
  entweder Host-spezifisch (Container-XML, Dashboard-Widgets) oder in mediNix durch eigene
  ADRs abgedeckt. Ein Nachlauf lohnt nur bei konkretem Bedarf.
- **`dienste/caddy/runbook.md` (36 kB), `standards/`, `tools/`**: Unraid-Deploy-Gate-Interna
  (`route-matrix.sh`, Snippets). Nicht übertragbar — mediNix hat mit `nix` + `verify.sh` einen
  anderen Änderungspfad. Gelesen wurden nur die Invarianten-Schnittstellen.
- **`netzwerk/audit-m7c5-de.md` (36 kB), `Split Horizon DNS.txt` (47 kB)** und
  `system/tower_fs_manifest.md`: Wert wäre überwiegend Host-Zustand (`192.168.2.250`, `m7c5.de`,
  Docker-Bridges). Kategorie 6, kein Transfer.
- **Live-Messung auf Unraid/q958**: nicht möglich bzw. verboten. Wo eine Aussage nur durch
  Host-Messung entscheidbar wäre, steht sie in §7 als offener Punkt, nicht als Fakt.
- **`nix`-Evaluierung** (`nix eval`, `nft -c`): durch die Auftragsgrenzen ausgeschlossen
  (keine Builds). Folge: nftables-Übertragungen sind als `ungeprüft` markiert.

---

## 2. Bereits synchron

Diese Punkte waren zum Prüfzeitpunkt bereits korrekt und vollständig dokumentiert — keine
Änderung nötig, keine Dublette erzeugt.

| # | Wissen | Beleg im Ziel | Beleg in der Quelle |
|---|---|---|---|
| 1 | **`rp_filter = 2` ist LOOSE, nicht strict** — korrekt für Docker-Bridges/VPN mit asymmetrischem Routing | `docs/meta/SCRATCHBOARD.md` `S-105`; `docs/ingress-security-matrix.md:36` (R13); `52-security/520-core-security.nix:152-153`; `50-foundation/502-host.nix:95-96` | `.../thinkcentre-m710q/netzwerk/2026-11-30-…md:103-107` |
| 2 | **Vertrauen durch Pfad, nicht durch Adresse** (Interface-gebundene Zonen, Default-Deny) | `S-108`; `52-security/526-zonen.nix:24-38,253-317` | `.../thinkcentre-m710q/system/scratchboard-unraid.md` U-6; `.../netzwerk/2026-11-30-…md` §2 |
| 3 | **Sonderadress-Set inkl. CGNAT `100.64/10` und Link-Local `169.254/16`, Bogons bleiben gedroppt** | `S-104`; `526-zonen.nix:179-206` (`vpnForbiddenSources`, bewusst ohne `10/8`/`172.16/12`/`100.64/10`/`198.18/15`) | `.../netzwerk/2026-11-30-…md:26-45` |
| 4 | **Caddy 2.11.9 auf beiden Seiten, `roll_compression zstd` aktiv, `url_pattern` + Idle-Timeouts offen** | `S-107`, `S-109` | `.../thinkcentre-m710q/system/scratchboard-unraid.md` §2; `.../netzwerk/2026-11-30-…md` §5 |
| 5 | **Header-Strip vor `forward_auth`, auf JEDER Route** (die Gegenmaßnahme zum späteren Navidrome-Vorfall) | `docs/ingress-security-matrix.md:30` (R7), `:52` (F1); `51-ingress/511-caddy.nix:128-150` | `.../thinkcentre-m710q/dienste/navidrome-sso-und-oidc-architektur.md:79-84` |

**Bemerkenswert:** Die Unraid-Härtung gegen den `Remote-User`-Takeover (`request_header
-X-Auth-Request-*`) und mediNix' F1-Fix sind unabhängig voneinander zur selben Maßnahme
gekommen. Das ist eine echte Bestätigung der mediNix-Regel, kein Zufall.

---

## 3. Fehlendes Wissen

Kategorie 3 = im Ziel nicht vorhanden, aber relevant und belegt übertragbar.
Alle Punkte sind im Scratchboard erfasst (R0), nicht direkt in die Fachdokumente gepatcht.

| # | Fehlendes Wissen | Warum relevant | Zielort |
|---|---|---|---|
| 1 | **Kernel-Rate-Limit auf Port 443 mit gemessener Schwelle**: 200 neue Verbindungen/s pro Quell-IP, Burst 400; Test 400 parallele Requests → 329 verworfen, HTTPS blieb erreichbar (302). | mediNix drosselt **nur** Port 80 (`520-core-security.nix:176-189`) und nur bei `hostIntegration.nftables = managed`. Eine gemessene, verträgliche 443-Schwelle existiert im Repo nirgends. | `S-113`, `S-115` |
| 2 | **CrowdSec ohne Whitelist ⇒ Selbst-Ban möglich.** `516` setzt nur zwei Collections und bannt 168 h; keine Ausnahme für Loopback/LAN/VPN. | Das Unraid-Lastenheft führt „Unmöglichkeit des Selbst-Bans" als oberstes Ziel; für mediNix fehlt die Entsprechung vollständig. | `S-116` |
| 3 | **L7-Bouncer als dritte Option** (Bouncer im Caddy-Prozess). Er schreibt kein nftables und braucht deshalb kein `hostIntegration.nftables = managed` — genau die Bedingung, an der der Firewall-Bouncer auf q958 scheitert. Kosten: `withPlugins`-Hash-TOFU. | `ADR-51` und `516` kennen nur den Firewall-Bouncer; die Entscheidung ist damit unvollständig, obwohl die Alternative produktiv läuft. | `S-117` |
| 4 | **UDS verliert die Client-IP** ⇒ pro-Client-Rate-Limiting und Identitäts-Logging sind dort unmöglich. | Vier Dienste nutzen `mkUdsService` (`registry.nix:61,73,85,97`); die Folge steht nirgends, die Entscheidungsregel fehlt. | `S-118` |
| 5 | **`Remote-User`/`ExtAuth`-Invariante**: Header-Vertrauen entscheidet über Admin-Rechte; auf Unraid war die Kombination „API-Pfad ohne SSO + global weitergereichter Header" ein CVSS-9.8-Takeover. | mediNix hat den Strip, aber keine Regel, die das *Setzen* des Headers hinter einem unauthentifizierten Pfad verbietet. | `S-121` |

---

## 4. Widersprüche

Jeder Widerspruch nennt beide Quellen, welche Seite technisch besser belegt ist und was offen
bleibt. **Keiner wurde eigenmächtig aufgelöst.**

### W-1 · Navidrome: „natives OIDC" vs. kein OIDC im Upstream

- **Ziel:** `Nobara-PC: /home/moritz/repos/mediNix-core/docs/adr/ADR-51-ingress.md:26-27`
  — „Dienste MIT nativem OIDC → Pocket ID … Audiobookshelf (552), **Navidrome (553)**. …
  die App authentifiziert selbst gegen Pocket ID."
- **Quelle:** `Nobara-PC: /home/moritz/Obsidian/Linux/thinkcentre-m710q/dienste/navidrome-sso-und-oidc-architektur.md:15-27`
  — Quelltext-Audit (`conf/configuration.go`, Navidrome 0.64.2): **0 Treffer** auf
  `oidc`/`openid`/`oauth`/`saml`/`ldap`; Feature-Request #858 `not_planned`.
- **Live-Beleg (2026-12-01):** GitHub API `repos/navidrome/navidrome/issues/858` →
  `state: closed`, `state_reason: "not_planned"`, `closed_at: 2025-08-06`, 103 Reaktionen.
- **Besser belegt:** die Quelle. Es ist eine Upstream-Aussage über Programmverhalten, und die
  ist live nachgeprüft. Das ADR ist eine Absichtserklärung ohne Implementierung im Modul
  (`553-navidrome.nix` enthält 0 Treffer für `oidc`/`openid`) — Code und ADR-Text sagen also
  Verschiedenes.
- **Konsequenz:** `accessGroup = "stream"` bedeutet bei Navidrome **App-Passwort im WAN**, nicht
  SSO. Wer das ADR liest, hält die Instanz für SSO-geschützt.
- **Offen:** ADR-51 §1 korrigieren; danach entscheiden, ob Navidrome `stream` bleibt (dann ist
  das Passwort die einzige Wand) — eine vorgeschaltete `forward_auth` ist keine Option, sie
  bricht die Subsonic-Clients unter `/rest/*` (Quelle §2.1).

### W-2 · `ADR-52` §2: GeoIP-Filterung als Baseline vs. 0 Zeilen Code

- **Ziel:** `Nobara-PC: /home/moritz/repos/mediNix-core/docs/adr/ADR-52-security.md:41`
  — „GeoIP-Filterung: Unerwünschter Länder-Traffic wird kernel-nah via nftables GeoIP-Sets
  verworfen." Dazu `docs/meta/decisions.json:594-600` (`D-27-01`, `status: decided`).
- **Code:** Messung 2026-12-01: `grep -rni 'geoip\|maxmind\|geoblock' --include=*.nix .` →
  **0 Treffer**. Es gibt weder Regel noch Länder-Datenquelle.
- **Besser belegt:** der Code. Er ist die implementierte Definition; das ADR beschreibt eine
  Absicht im Präsens.
- **Offen:** ADR auf „geplant, nicht umgesetzt" korrigieren **oder** `D-27-01` umsetzen
  (Datenquelle, Pflege-Termin, `nft -c`-Beleg). Diese Entscheidung gehört dem Auftraggeber.

### W-3 · `ADR-52` §2 / `D-27-03`: „Port 443 bleibt ungedrosselt" vs. Messung

- **Ziel:** `ADR-52:42` — „Port 443 bleibt ungedrosselt für legitimes Medien-Streaming";
  `docs/meta/decisions.json:612-619` (`D-27-03`, `rationale`: „Port 443 bleibt ungedrosselt, um
  legitime Medien-Streams nicht zu drosseln").
- **Quelle:** `Nobara-PC: /home/moritz/Obsidian/Linux/thinkcentre-m710q/netzwerk/2026-11-30-…md:54-73` —
  Regel auf `ct state NEW` + `hashlimit` 200/s pro Quell-IP, Burst 400; Messung: 400 parallele
  Requests → **329 Pakete verworfen**, HTTPS antwortete weiter (302, TCP-Retry).
- **Besser belegt:** die Messung — und der Mechanismus ist der entscheidende Punkt: begrenzt
  wird die Rate **neuer Verbindungen**, ein laufender Stream ist **eine** bestehende Verbindung
  und wird von einem `ct state NEW`-Limit überhaupt nicht berührt. Die ADR-Begründung
  verwechselt Verbindungsrate mit Durchsatz.
- **Offen:** Ist `D-27-03` bewusst „nur Port 80", oder war 443 nur ungemessen? Die
  nftables-Übertragung (`ct state new` + `limit rate over`) ist im Repo **nicht** validiert —
  `nft -c` fehlt. Bis dahin bleibt die Zahl eine begründete Kandidatin, kein Beschluss.

### W-4 · `ADR-52` §2 vs. `526-zonen.nix`: welcher Paketfilter-Owner?

- **Ziel A:** `ADR-52:38-39` — „**Ausschließliche** Nutzung von `networking.firewall` mit
  nftables-Backend; direkte `iptables`-Aufrufe sind verboten."
- **Ziel B:** `52-security/526-zonen.nix:226-234` — Assertion **verbietet**
  `networking.firewall.enable` („sonst existieren ZWEI input-Ketten"); die Regeln entstehen
  stattdessen in `networking.nftables.tables.medinix_zonen` (`:253-317`).
- Zusätzlich akzeptiert `51-ingress/519-ingress-guardrails.nix:90-99` beide Wege als
  „firewall on" — der Wächter ist also bereits neutral, das ADR nicht.
- **Besser belegt:** der Code (`526` ist evaluiert und laut Auftragsstand auf q958 aktiv). Das
  ADR formuliert eine Regel, die der eigene Produktivpfad bricht.
- **Offen:** ADR-Satz auf „genau EIN Paketfilter-Owner: `networking.firewall` **oder**
  `networking.nftables.tables`" umschreiben (dann ist 526 regelkonform) oder 526 verwerfen.
  Beides ist eine Architekturentscheidung, keine Doku-Korrektur.

---

## 5. Veraltetes Wissen

| # | Was | Beleg | Korrektur |
|---|---|---|---|
| 1 | **Kernel-Rate-Limit-Schwelle 60/s (Burst 120)** als Ist-Stand | `Nobara-PC: /home/moritz/repos/mediNix-core/docs/meta/SCRATCHBOARD.md` `S-100` | Am 2026-11-30 auf **200/s, Burst 400** angehoben und mit dieser Schwelle erneut gemessen (`.../netzwerk/2026-11-30-…md:68-73`; `.../system/scratchboard-unraid.md` §5). Neu: `S-113` mit `ersetzt S-100`. Die alte Zeile bleibt nach Regel R2 lesbar stehen. |
| 2 | **„`rate_limit` nur in einem Snippet"** (eigene Fehlaussage, bereits korrigiert) | `S-101` | Bereits im Repo korrigiert — hier nur als Nachweis, dass die Unraid-Caddy-Schicht *weiter* war als die erste Annahme: `proxy_wan` limitiert Login 20/min und `/api/*` 600/min, `proxy_wan_sso` hat vier Blöcke. Keine neue Änderung nötig. |

Nicht veraltet, aber oft falsch erinnert: **`526-zonen.nix` steht im Modulstatus auf `draft`,
läuft aber produktiv.** Der Header (`:6`) ist die Quelle der Verwirrung, nicht das Verhalten.

---

## 6. Durchgeführte Synchronisation

Alle Änderungen sind Ergänzungen. Nichts wurde ersetzt, umbenannt oder gelöscht.
Reihenfolge nach Repo-Regel R0: **erst Scratchboard, dann Fachdokumente.**

### 6.1 `Nobara-PC: /home/moritz/repos/mediNix-core/docs/meta/SCRATCHBOARD.md` — 9 neue Zeilen (append-only)

| ID | Inhalt | Quelle | Begründung | Technische Validierung |
|---|---|---|---|---|
| `S-113` | Korrektur der Rate-Limit-Schwelle 60/s → 200/s (Burst 400), `ersetzt S-100` | `.../netzwerk/2026-11-30-…md:54-73`; `.../system/scratchboard-unraid.md` §5 | Zwei Repo-Stellen nannten die überholte Zahl; R2 verlangt eine neue Zeile statt Umschreiben | Zwei unabhängige Vault-Dokumente mit identischem Wert + Messtest |
| `S-114` | `D-27-01`/`ADR-52:41`: GeoIP beschlossen, nicht implementiert | `ADR-52:41`; `docs/meta/decisions.json:594-600` | Absicht ≠ Definition; sonst hält der nächste Agent GeoIP für vorhanden | `grep -rni 'geoip\|maxmind\|geoblock' --include=*.nix .` → 0 Treffer |
| `S-115` | `D-27-03`-Begründung hält gegen die Messung; NEW-Rate ≠ Stream | `ADR-52:42`; `decisions.json:612-619`; `520-core-security.nix:64-68,176-189` | Widerspruch sichtbar machen, nicht auflösen | Code-Stelle gelesen; Messung aus der Quelle; nftables-Übertragung als `ungeprüft` markiert |
| `S-116` | CrowdSec ohne Whitelist ⇒ Selbst-Ban möglich | `516-crowdsec.nix:148-151,161-173`; Lastenheft-Ziel 3 | Fehlendes Wissen mit Sicherheitsfolge | `grep -n 'whitelist' 516-crowdsec.nix` → 0 Treffer; Hub-Existenz der Collection `whitelists` belegt (Inhalt `ungeprüft`) |
| `S-117` | L7-Bouncer als dritte Option fehlt in `ADR-51` | `516-crowdsec.nix:128-141,196-203`; `BANNED_TECHNOLOGIES.md:101-118` | Entscheidung unvollständig; Option produktiv auf Unraid | Assertion + Bouncer-Block gelesen; Plugin-Kosten aus dem Repo selbst belegt |
| `S-118` | UDS verliert die Client-IP ⇒ kein pro-Client-Limit | `registry.nix:49,61,73,85,97`; `517-oauth2-proxy.nix:162` | Fehlende Entscheidungsregel bei vier UDS-Diensten | Aufrufer gezählt; `Client-IP` in `docs/` → kein Treffer |
| `S-119` | `ADR-52` §2 vs. `526` (Paketfilter-Owner) | `ADR-52:38-39`; `526-zonen.nix:226-234,253-317`; `519:90-99` | Zweite, unabhängige Unstimmigkeit im selben ADR | Assertion und Tabellenblock gelesen |
| `S-120` | Navidrome hat kein OIDC (`ADR-51` falsch), `stream` = App-Passwort | `ADR-51:26-27`; `553-navidrome.nix`; GitHub #858 | Falsche Doku erzeugt falsches Sicherheitsgefühl im WAN | GitHub-API live abgefragt (`state_reason: not_planned`); Modul-Grep 0 Treffer |
| `S-121` | `Remote-User`/`ExtAuth` hinter unauthentifiziertem Pfad = Admin-Takeover | `.../dienste/navidrome-sso-und-oidc-architektur.md:66-84`; `511-caddy.nix` (Strip); `ingress-security-matrix.md:30,52` | Ergänzt die vorhandene Strip-Regel um das Verbot, den Header zu setzen | Strip-Code + F1/R7 belegt; `553` setzt kein `ND_REVERSEPROXYUSERHEADER` (0 Treffer) |

### 6.2 `Nobara-PC: /home/moritz/repos/mediNix-core/52-security/AGENTS.md` — 4 Klemmen ergänzt

Handgepflegter Teil **über** der AUTO-GENERATED-Markierung (der Generator-Teil blieb unberührt).

| Änderung | Quelle | Begründung | Validierung |
|---|---|---|---|
| Neuer Block „Bekannte Klemmen" mit (a) Rate-Limit nur Port 80 und nur bei `managed`, (b) `ADR-52` §2 ↔ `526`-Widerspruch, (c) `516` ohne Whitelist, (d) kein GeoIP im Code | `520-core-security.nix:64-68,177`; `526-zonen.nix:226-234`; `516-crowdsec.nix:148-151`; `ADR-52:41` | Die Domänen-Karte ist der erste Ort, den ein Agent in `52-security` liest; die vier Fallen waren dort unsichtbar | Jede Zeile nennt `Datei:Zeile`; Verweise auf `S-114`…`S-119` |

### 6.3 `Nobara-PC: /home/moritz/repos/mediNix-core/55-playback/AGENTS.md` — 2 Klemmen ergänzt

| Änderung | Quelle | Begründung | Validierung |
|---|---|---|---|
| (a) Navidrome hat kein natives OIDC (`stream` = App-Passwort, `forward_auth` bricht `/rest/*`); (b) `ND_REVERSEPROXYUSERHEADER` nie hinter unauthentifiziertem Pfad | `.../navidrome-sso-und-oidc-architektur.md:15-27,50-62,66-84`; GitHub #858; `511-caddy.nix` (Strip) | Genau dieser Domäne gehört `553`; die Klemme verhindert den naheliegenden „SSO davor"-Reflex | Upstream-Status live abgefragt; `553`-Grep 0 Treffer für OIDC/Proxy-Header |

### 6.4 Neu: dieser Bericht

`Nobara-PC: /home/moritz/repos/mediNix-core/docs/audits/thinkcentre-m710q-wissens-audit-2026-12-01.md`
(Verzeichnis `docs/audits/` wurde dabei angelegt).

### 6.5 Was bewusst **nicht** synchronisiert wurde

| Nicht übernommen | Grund |
|---|---|
| iptables/ipset-Architektur, 78 Regeln, Geo-Set mit 6 Netzen | Kategorie 6: Unraid-Kernel-Pfad. mediNix entscheidet Pakete mit nftables; ein iptables-Rezept wäre eine zweite Wahrheit. Das *Prinzip* (Sonderadressen, Bogons droppen) ist in `S-104`/`526` schon da. |
| Container-Namen, Ports, `172.x`-Docker-Bridges, Appdata-Pfade | Kategorie 6: `Zero Docker` ist mediNix-Invariante. |
| `spindownDelay=120`, Array 94–96 %, Mover-Fenster, USB-Boot-Stick-Regeln | Kategorie 6: Host-Zustand des M710q. Für mediNix gilt Tiering über `57-maintenance/570-storage.nix`. |
| `who`-Tool, `sysmapctl`, `caddy-deploy`, `route-matrix.sh` | Kategorie 6: Werkzeuge des Unraid-Deploy-Gates. mediNix hat `medinix`-CLI + `verify.sh`. |
| Zahlen zu RAM/CPU/Bans (183 MiB, 4 Bans/Woche, 15.897 MiB) | Einzelmessung eines anderen Hosts; als *Größenordnung* im Scratchboard-Text erwähnt, nicht als mediNix-Budget. |
| Die 6 Lastenheft-Architekturziele als Regelwerk | Übernommen wurde nur Ziel 3 (Selbst-Ban) als Befund `S-116`. Die übrigen (9-Apps-WAN-Invariante, DE/AT/LT-Geo, 600-MB-Deckel) sind an Unraid-Hardware und Routing gebunden. |

---

## 7. Offene Entscheidungen

Diese Punkte brauchen den Auftraggeber. Sie sind im Scratchboard als `offen` geführt; keiner
wurde stillschweigend entschieden.

1. **`D-27-01` (GeoIP): korrigieren oder bauen?** `ADR-52` behauptet die Filterung, der Code
   hat sie nicht. Ohne Länder-Datenquelle und Pflege-Termin ist „bauen" kein Einzeiler.
   (`S-114`)
2. **`D-27-03` (Port 443): Begründung überprüfen.** Die Messung widerlegt das Argument, nicht
   die Absicht. Wenn 443 gedrosselt werden soll: Schwelle festlegen und `nft -c` belegen.
   (`S-115`)
3. **Paketfilter-Owner: `networking.firewall` oder `networking.nftables.tables`?**
   `ADR-52` §2 und `526` sagen heute Verschiedenes. (`S-119`)
4. **Navidrome-Auth: `stream` mit App-Passwort akzeptieren — oder anders?** Die Alternative
   `forward_auth` ist durch die Subsonic-Clients blockiert. Das ist eine bewusste
   Risikoentscheidung, keine Doku-Frage. (`S-120`)
5. **CrowdSec-Whitelist: jetzt einführen oder bewusst ohne leben?** Ein Selbst-Ban ist heute
   möglich (168 h). (`S-116`)
6. **`ADR-51`: dritte Bouncer-Option (L7) aufnehmen?** Sie löst die `managed`-Abhängigkeit,
   kostet aber den `withPlugins`-Hash-TOFU. Relevant für den q958-Autarkie-Preset. (`S-117`)
7. **Protokoll-Politik festschreiben** (UDS vs. TCP-Loopback, Verlust der Client-IP): eine
   Regel, kein Umbau. (`S-118`)
8. **`Remote-User`-Guardrail bauen?** Ein Negativ-Test in `flake.nix`, der die Kombination
   „Proxy-Header + unauthentifizierter Pfad" bricht, wäre billig — aber es ist ein neuer Check
   und damit eine Entscheidung, keine Doku. (`S-121`)

---

## 8. Abschlussbewertung

**Was der Bestand wert ist:** Der M710q-Vault ist kein Duplikat von mediNix-core, sondern eine
**zweite, unabhängige Messhistorie**. Sein Wert liegt nicht in Architektur (die ist bei mediNix
strenger und besser belegt), sondern in **Messwerten und Fehlermustern aus dem Produktivbetrieb**:
die 443-Schwelle mit Testzahl, die CrowdSec-Ersatzmatrix, der Navidrome-CVSS-Vorfall.

**Was die Prüfung ergeben hat:** Vier echte Widersprüche, alle im Ziel, nicht in der Quelle —
und drei davon in ADRs, also an den teuersten Stellen (dort, wo Agenten Autorität vermuten):

- zwei ADR-Aussagen ohne Implementierung (`GeoIP`, „443 ungedrosselt"),
- eine ADR-Aussage, die eine Architekturregel formuliert, die der eigene Produktivpfad bricht
  (Paketfilter-Owner),
- eine ADR-Aussage über Fremdsoftware, die der Upstream live widerlegt (Navidrome-OIDC).

Das Muster ist gleich: **dokumentierte Absicht wurde als implementierte Definition gelesen.**
Genau davor warnt `AGENTS.md` §5 („Deklariert ≠ wirkt") — die ADRs selbst halten sich nicht
daran.

**Was sicher synchronisiert wurde:** neun Scratchboard-Zeilen mit `Datei:Zeile`-Belegen und
sechs Klemmen in zwei Domänen-Karten. Nichts davon ist eine Verhaltensänderung; alles ist
nachprüfbar.

**Was bewusst offen blieb:** alle acht Entscheidungen aus §7. Sie sind keine Doku-Lücken,
sondern Architektur- und Risikoentscheidungen — sie gehören nicht in einen Audit-Bericht,
sondern zum Auftraggeber.

**Grenze dieses Audits:** Ohne Host-Zugriff und ohne `nix eval` bleibt jede nftables-Übertragung
`ungeprüft`. Der Bericht behauptet deshalb nirgends eine Laufzeitwirkung; er behauptet
Code-Stellen, Upstream-Zustände und fremde Messungen — und nennt jeweils, welche der vier
Ebenen gemeint ist.

---

## Kennzahlen

| Kennzahl | Wert |
|---|---|
| Untersuchte Dateien (Quelle) | **14** (12 vollständig, 2 nur Überschriften/teilweise) |
| Untersuchte Dateien (Ziel) | **21** |
| Externe Belege eingeholt | **3** (GitHub-API Issue #858; CrowdSec-Hub-Collection-Seite; `docs.crowdsec.net` → 404, verworfen) |
| Befunde **K1** bereits synchron | **5** |
| Befunde **K2** vorhanden, unvollständig | **1** (`ADR-51`-Aussage zu Audiobookshelf-OIDC ohne Deklaration in `552`) |
| Befunde **K3** fehlt, übertragbar | **5** (Kernel-443-Rate-Limit-Muster `S-113`/`S-115`, `S-116`, `S-117`, `S-118`, `S-121`) |
| Befunde **K4** Widerspruch | **4** (`W-1` Navidrome-OIDC, `W-2` GeoIP, `W-3` 443-Rate-Limit, `W-4` Paketfilter-Owner) |
| Befunde **K5** veraltet | **1** (Rate-Limit-Schwelle 60/s → 200/s; dieselbe Tatsache wie K3 #1, dort als *fehlendes Muster*, hier als *falsche Zahl*; plus 1 bereits korrigierte Eigenaussage `S-101`) |
| Befunde **K6** thinkcentre-m710q-spezifisch, nicht übertragbar | **6** (iptables/ipset-Pfad, Docker-Container, Array/Spindown, Deploy-Gate-Werkzeuge, Host-Messwerte, Lastenheft-Ziele 1/2/4/5/6) |
| Befunde **K7** unklar | **2** (ABS-OIDC-Fähigkeit upstream nicht geprüft; nftables-Übertragung der 200/s-Regel nicht validiert) |
| Durchgeführte Änderungen | **16 Ergänzungen in 4 Dateien**: 9 Scratchboard-Zeilen (`S-113`…`S-121`), 4 Klemmen in `52-security/AGENTS.md`, 2 Klemmen in `55-playback/AGENTS.md`, 1 neuer Bericht (`docs/audits/`). 3 Dateien geändert, 1 Verzeichnis + Datei angelegt. Nichts gelöscht, nichts ersetzt. |

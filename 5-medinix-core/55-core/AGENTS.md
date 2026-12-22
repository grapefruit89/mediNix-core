# LLM Wiki: `55-core`

> **Zweck:** Der Kern des Systems — Wiedergabe und Anfrage, paarweise.

**Semantic Anchors:**
- Architecture Role: `Core Domain` · `Consumer` · `Stateless Service` (Wiedergabe liest das Medienarchiv, Caches sind flüchtig)
- Data Boundary: `Separation of Concerns` · `Principle of Least Privilege` (strikte ReadOnlyPaths, isolierte UPGs)

Alles **unterhalb der AUTO-GENERATED-Markierung** stammt aus den NIXMETA-Headern
(`python3 tools/medinix-cli.py meta generate-docs`) — **nie** von Hand ändern, sonst
wird `check-docs` rot. Dieser manuelle Teil bleibt erhalten (den Marker-String
nicht wörtlich im Text nennen, sonst schneidet der Generator dort ab).

**Rolle:** Kern-Domäne (55x). Dekade 55 ist der Zweck des ganzen Systems: alles
andere (Ingress, Security, Acquisition, Processing, Maintenance, Observability,
Guardrails) liefert diesem Kern zu — Inhalte, Schutz, Infrastruktur, Wartung.

**Verantwortung — das 3×2-Modell (drei Paare aus Wiedergabe + Anfrage):**

| Paar | Wiedergabe | Anfrage | Medium |
|---|---|---|---|
| 1 | `551` Jellyfin | `554` Seerr | TV / Film |
| 2 | `552` Audiobookshelf | `555` ReadMeABook | Hörbuch |
| 3 | `553` Navidrome | `556` DroppedNeedle | Musik |

- Wiedergaben (`551`/`552`) sind Registry-Rolle `stream`: WAN-sichtbar **ohne** `forward_auth`, die App authentifiziert selbst (551/552 nativ per OIDC gegen Pocket ID). `553` Navidrome ist `public` + ExtAuth-Header hinter Caddy-`forward_auth` (Pocket ID).
- Anfragen (`554`/`555`/`556`) sind der Weg *in* den Kern: ein Nutzerwunsch wird zu einem Auftrag an die Acquisition. `555` ReadMeABook und `556` DroppedNeedle sind `stream` mit **nativem OIDC gegen Pocket ID**; nur `554` Seerr ist die akzeptierte Ausnahme ohne OIDC (`public` + `allowUnauthenticated`, eigener Seerr-Login).

**Auth-Kette (verbindlich, ADR-51) — jeder WAN-Dienst hinter Pocket ID (512):**

| Priorität | Mechanismus | Dienste | `accessGroup` |
|---|---|---|---|
| 1 | **Natives OIDC** gegen Pocket ID (kein Proxy) | `552` Audiobookshelf, `555` ReadMeABook, `556` DroppedNeedle | `stream` |
| 2 | **OIDC-Plugin/Erweiterung** | `551` Jellyfin (SSO-Auth-Plugin) | `stream` |
| 3 | **`forward_auth`** via oauth2-proxy (517, Notlösung) | *arr/SABnzbd/ntfy/Gatus, `553` Navidrome (ExtAuth-Header) | `public` |
| 4 | **App-Login-Ausnahme** (nur mit Ack, wenn 1–3 fehlen) | `554` Seerr (kein OIDC) | `public` + `allowUnauthenticated` |

`accessGroup` ist nur Routing, **keine** OIDC-Fähigkeitsaussage. `555`/`556` haben natives OIDC und dürfen niemals als „kein OIDC“ auf `allowUnauthenticated` oder pauschal `forward_auth` umgebaut werden.

**WAN-Invariante (519, verbindlich):** **Alle** Dienste in `55-core` (551–556) sind zu 100 % für WAN-Zugänglichkeit konzipiert. Manifest `wanAllowed = true` + WAN-`accessGroup` (`stream`/`public`) bleiben Pflicht; ein Host-Override auf `internal`/`none` bricht den Build. Eine LAN-only-Herabstufung ist ausschließlich während des modul-eigenen First-Run-Bootstraps (`setupCompleted = false` bei 552/553/555/556) zulässig — niemals dauerhaft und niemals für 551 Jellyfin oder 554 Seerr.
- **Paket-Doktrin:** `555`/`556` sind nicht in nixpkgs; ihre Module verlangen das Flake-Paket explizit und brechen ohne es den Build (kein stiller Fallback).
- Landing-Kacheln: die Module setzen `landing` + `iconSvg`/`iconId` selbst.
- **Player:** `557-player` (`medinix.player.*`) ist der blechfreie TV-Kiosk (Wayland `cage` + `jellyfin-desktop`), Rolle `player`; GPU-Familie, Decoder-Auswahl und Treiberumgebung kommen generisch aus `medinix.host.gpu.vendor` (`lib/gpu.nix`: VAAPI bei Intel/AMD, NVDEC bei NVIDIA, `copy`-Pfad fuer libmpv), Audio laeuft ueber PipeWire (ALSA/Pulse inkl. HDMI), der User-Manager startet per `linger` vor dem Kiosk.

**Nicht verantwortlich für:**
- Zugangskontrolle → `51-access`; die App-Logins bleiben bei den Diensten (ADR-51, `ADR-56`).
- Transcoding-/GPU-Hardware → `50-foundation`
- Beschaffung der Inhalte → `53-ingestion` (dort laufen Sonarr/Radarr/Prowlarr/SABnzbd)
- Speicherpfade/Tiering → `57-maintenance`

**Source of truth:**
- Port/UID/Rolle → `lib/framework.nix` (`551`–`556`)
- Kachel-Darstellung → `51-access/518-landingpage.nix` plus `ingress.vhosts.<name>.landing`/`iconId`/`iconSvg`
- Optionspfade: `medinix.jellyfin.*`, `medinix.audiobookshelf.*`, `medinix.navidrome.*`,
  `medinix.seerr.*` (**bewusst unverändert**, Vertrag mit der Host-Config),
  `medinix.readmeabook.*`, `medinix.droppedneedle.*`.

**Bekannte Klemmen:**
- **OIDC-FAKT (2026-12-20, nie wieder falsch annehmen):** `555` ReadMeABook und `556` DroppedNeedle haben **natives OIDC** und sind **Pocket-ID-faehig**. ReadMeABook: `documentation/backend/services/auth.md` („OIDC Authentication … Status: Implemented“, Config-Keys `oidc.*`, Callback `{PUBLIC_URL}/api/auth/oidc/callback`; 555 setzt `PUBLIC_URL`). DroppedNeedle: `docs/accounts-and-sign-in.md` („Any OpenID Connect provider works … Pocket ID“, Settings > Sign-in and access > Single sign-on, Callback `/api/v3/auth/oidc/callback`). Beide laufen als `stream` (App-OIDC, kein Caddy-`forward_auth`) und **niemals** mit `allowUnauthenticated`; die Assertions in 555/556 verbieten es. Nur `554` Seerr hat kein OIDC (akzeptierter eigener Login).
- `stream` ist WAN-offen ohne Ingress-Auth. 511 lässt es nur zu, wenn der Manifest-Eintrag `stream` deklariert **oder** der Dienst in `medinix.ingress.streamAck` steht (Review 2026-10-17, Finding 20) — ein Vhost-Override auf `stream` ist kein Freibrief.
- `idp` ist per Assertion dem IdP selbst vorbehalten.
- **Navidrome hat kein natives OIDC.** Upstream ist der Feature-Request `navidrome/navidrome#858` als `not_planned` geschlossen (2025-08-06); die App kennt nur ExtAuth per Header. `553` ist deshalb `public` hinter Caddy-`forward_auth` (Pocket ID); Caddy strippt Client-Identitaetsheader vor `forward_auth` und kopiert `X-Auth-Request-User`; Navidrome vertraut per `ND_EXTAUTH_TRUSTEDSOURCES = "@"` ausschliesslich dem Caddy-Unix-Socket. Subsonic-Clients brauchen weiterhin einen proxyfaehigen Weg oder bleiben LAN-only — kein unauthentifizierter `/rest/*`-Bypass.
- **`ND_REVERSEPROXYUSERHEADER`/`Remote-User` niemals hinter einem unauthentifizierten Pfad.** Auf Unraid war genau diese Kombination ein CVSS-9.8-Admin-Takeover (API-Pfad ohne SSO, Header global weitergereicht, Befund `S-121`). Der Header-Strip in `511` (`stripAuthHeaders`, F1/R7) ist die Gegenmaßnahme — nicht die Erlaubnis, den Header zu setzen.
- **`555`/`556` sind nicht in nixpkgs.** ReadMeABook verlangt PostgreSQL (`prisma/schema.prisma`) — das Modul aktiviert es **nicht**, es assertet nur ein sealed `databaseUrlCredential` mit `DATABASE_URL` (plus optionalem `configEncryptionKeyCredential`). DroppedNeedle braucht rustc 1.100 (nixpkgs: 1.99.1), daher `rust-overlay` **nur für dieses Paket**. Bau-Hürden und verworfene Wege stehen im jeweiligen Derivation-Header.
- **Die Anfrage-Module liegen ebenfalls in `55-core`.** Je Programm eine Datei: `554-seerr.nix`, `555-readmeabook.nix`, `556-droppedneedle.nix`; `55-core` trägt Wiedergabe (551–553) und Anfrage (554–556). `56-exposition` ist eine leere Reserve-Dekade ohne Module. `exposition` ist nur noch historischer Ordnername, nicht im Optionspfad.

**Kern vs. Zulieferer:**
Die sechs Dienste in `55-core` bilden den eigentlichen Kern des Systems. Alle anderen Dekaden existieren primär, um diesen Kern mit Inhalten, Sicherheit, Infrastruktur und Wartung zu versorgen. Das erklärt das bewusste architektonische Verhältnis: Der Kern bleibt kompakt und fokussiert, während die Zulieferer- und Wartungsdomänen breiter aufgestellt sind.


<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->

> ⚙️ **Maschinell erzeugt** aus den NIXMETA-Headern der Module (`python3 tools/medinix-cli.py meta generate-docs`).
> **Nicht von Hand aendern** — handgepflegt ist nur der Teil **ueber** der Markierung; die Wahrheit steht in den unten verlinkten `.nix`-Dateien (`docs/CONVENTIONS.md` §1).

## Module Map

| ID | Modul-Datei | Status | Komplexitaet | Ports |
|---|---|---|---|---|
| `audiobookshelf` | [`552-audiobookshelf.nix`](552-audiobookshelf.nix) | active | -/5 | - |
| `droppedneedle` | [`556-droppedneedle.nix`](556-droppedneedle.nix) | active | -/5 | - |
| `jellyfin` | [`551-jellyfin.nix`](551-jellyfin.nix) | active | -/5 | - |
| `moonlight` | [`558-moonlight.nix`](558-moonlight.nix) | active | -/5 | - |
| `navidrome` | [`553-navidrome.nix`](553-navidrome.nix) | active | -/5 | - |
| `player` | [`557-player.nix`](557-player.nix) | active | -/5 | - |
| `readmeabook` | [`555-readmeabook.nix`](555-readmeabook.nix) | active | -/5 | - |
| `seerr` | [`554-seerr.nix`](554-seerr.nix) | active | -/5 | - |

## Interne Abhaengigkeiten (Requires)

Die Module in diesem Ordner benoetigen folgende Bibliotheken/Dateien:

- `player`

## Dependency Graph

```mermaid
graph TD
  audiobookshelf["audiobookshelf"]
  droppedneedle["droppedneedle"]
  jellyfin["jellyfin"]
  moonlight["moonlight"] --> player["player"]
  navidrome["navidrome"]
  player["player"]
  readmeabook["readmeabook"]
  seerr["seerr"]
```


---
*Maschinell erzeugt durch `python3 tools/medinix-cli.py meta generate-docs` aus den NIXMETA-Headern der oben verlinkten `.nix`-Dateien. Handgepflegt ist nur der Teil ueber der AUTO-GENERATED-Markierung.*

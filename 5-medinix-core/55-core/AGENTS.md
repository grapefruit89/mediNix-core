# LLM Wiki: `55-core`

> **Zweck:** Der Kern des Systems — Wiedergabe und Anfrage, paarweise.

**Semantic Anchors:**
- Architecture Role: `Core Domain` · `Consumer` · `Stateless Service` (Wiedergabe liest das Medienarchiv, Caches sind flüchtig)
- Data Boundary: `Separation of Concerns` · `Principle of Least Privilege` (strikte ReadOnlyPaths, isolierte UPGs)

Alles **unterhalb der AUTO-GENERATED-Markierung** stammt aus den NIXMETA-Headern
(`python3 tools/medinix-meta.py generate-docs`) — **nie** von Hand ändern, sonst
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

- Wiedergaben (`551`/`552`/`553`) sind Registry-Rolle `stream`: WAN-sichtbar **ohne** `forward_auth`, die App authentifiziert selbst.
- Anfragen (`554`/`555`/`556`) sind der Weg *in* den Kern: ein Nutzerwunsch wird zu einem Auftrag an die Acquisition.
- **Paket-Doktrin:** `555`/`556` sind nicht in nixpkgs; ihre Module verlangen das Flake-Paket explizit und brechen ohne es den Build (kein stiller Fallback).
- Landing-Kacheln: die Module setzen `landing` + `iconSvg`/`iconId` selbst.

**Nicht verantwortlich für:**
- Zugangskontrolle → `51-ingress`; die App-Logins bleiben bei den Diensten (ADR-517, `ADR-554`).
- Transcoding-/GPU-Hardware → `50-core`
- Beschaffung der Inhalte → `53-acquisition` (dort laufen Sonarr/Radarr/Prowlarr/SABnzbd)
- Speicherpfade/Tiering → `57-maintenance`

**Source of truth:**
- Port/UID/Rolle → `50-core/registry.nix` (`551`–`556`)
- Kachel-Darstellung → `51-ingress/518-landingpage.nix` plus `ingress.vhosts.<name>.landing`/`iconId`/`iconSvg`
- Optionspfade: `medinix.jellyfin.*`, `medinix.audiobookshelf.*`, `medinix.navidrome.*`,
  `medinix.seerr.*` (**bewusst unverändert**, Vertrag mit der Host-Config),
  `medinix.readmeabook.*`, `medinix.droppedneedle.*`.

**Bekannte Klemmen:**
- `stream` ist WAN-offen ohne Ingress-Auth. 511 lässt es nur zu, wenn der Manifest-Eintrag `stream` deklariert **oder** der Dienst in `medinix.ingress.streamAck` steht (Review 2026-10-17, Finding 20) — ein Vhost-Override auf `stream` ist kein Freibrief.
- `idp` ist per Assertion dem IdP selbst vorbehalten.
- **Navidrome hat kein natives OIDC.** Upstream ist der Feature-Request `navidrome/navidrome#858` als `not_planned` geschlossen (2025-08-06); die App kennt nur die eigene Benutzer-DB plus `ExtAuth` (Header). Damit heißt `stream` bei `553` **App-Passwort im WAN**, nicht Pocket-ID-SSO — `ADR-517` §1 behauptet das Gegenteil (`SCRATCHBOARD.md` `S-120`). Eine vorgeschaltete `forward_auth` ist keine Lösung: sie bricht die Subsonic-Clients unter `/rest/*`.
- **`ND_REVERSEPROXYUSERHEADER`/`Remote-User` niemals hinter einem unauthentifizierten Pfad.** Auf Unraid war genau diese Kombination ein CVSS-9.8-Admin-Takeover (API-Pfad ohne SSO, Header global weitergereicht, Befund `S-121`). Der Header-Strip in `511` (`stripAuthHeaders`, F1/R7) ist die Gegenmaßnahme — nicht die Erlaubnis, den Header zu setzen.
- **`555`/`556` sind nicht in nixpkgs.** ReadMeABook verlangt PostgreSQL (`prisma/schema.prisma`) — das Modul aktiviert es **nicht**, es assertet nur eine `databaseUrlFile` mit `DATABASE_URL`. DroppedNeedle braucht rustc 1.100 (nixpkgs: 1.99.1), daher `rust-overlay` **nur für dieses Paket**. Bau-Hürden und verworfene Wege stehen im jeweiligen Derivation-Header.
- **`56-exposition` ist leer.** Der Ordner bleibt als Reserve; dort liegt kein Dienst und keine Identität. `exposition` existiert nur noch im Optionspfad von Seerr.

**Kern vs. Zulieferer:**
Die sechs Dienste in `55-core` bilden den eigentlichen Kern des Systems. Alle anderen Dekaden existieren primär, um diesen Kern mit Inhalten, Sicherheit, Infrastruktur und Wartung zu versorgen. Das erklärt das bewusste architektonische Verhältnis: Der Kern bleibt kompakt und fokussiert, während die Zulieferer- und Wartungsdomänen breiter aufgestellt sind.


<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->

> ⚙️ **Maschinell erzeugt** aus den NIXMETA-Headern der Module (`python3 tools/medinix-meta.py generate-docs`).
> **Nicht von Hand aendern** — handgepflegt ist nur der Teil **ueber** der Markierung; die Wahrheit steht in den unten verlinkten `.nix`-Dateien (`docs/CONVENTIONS.md` §1).

## Module Map

| ID | Modul-Datei | Status | Komplexitaet | Ports |
|---|---|---|---|---|
| `551-jellyfin` | [`551-jellyfin.nix`](551-jellyfin.nix) | active | 3/5 |  |
| `552-audiobookshelf` | [`552-audiobookshelf.nix`](552-audiobookshelf.nix) | active | 2/5 | - |
| `553-navidrome` | [`553-navidrome.nix`](553-navidrome.nix) | active | 2/5 | - |
| `554-seerr` | [`554-seerr.nix`](554-seerr.nix) | active | 2/5 | - |
| `555-readmeabook` | [`555-readmeabook.nix`](555-readmeabook.nix) | active | 4/5 |  |
| `556-droppedneedle` | [`556-droppedneedle.nix`](556-droppedneedle.nix) | active | 4/5 |  |

## Interne Abhaengigkeiten (Requires)

Die Module in diesem Ordner benoetigen folgende Bibliotheken/Dateien:

- [`50-core/gpu`](../50-core/gpu.nix)
- [`50-core/hardening-profiles`](../50-core/hardening-profiles.nix)
- [`50-core/memory-policy`](../50-core/memory-policy.nix)
- [`50-core/registry`](../50-core/registry.nix)
- [`50-core/service-factory`](../50-core/service-factory.nix)
- [`52-security/creds`](../52-security/creds.nix)

## Dependency Graph

```mermaid
graph TD
  551_jellyfin["551-jellyfin"] --> registry["50-core/registry"]
  551_jellyfin["551-jellyfin"] --> service_factory["50-core/service-factory"]
  551_jellyfin["551-jellyfin"] --> hardening_profiles["50-core/hardening-profiles"]
  551_jellyfin["551-jellyfin"] --> memory_policy["50-core/memory-policy"]
  551_jellyfin["551-jellyfin"] --> creds["52-security/creds"]
  551_jellyfin["551-jellyfin"] --> gpu["50-core/gpu"]
  552_audiobookshelf["552-audiobookshelf"] --> creds["52-security/creds"]
  552_audiobookshelf["552-audiobookshelf"] --> registry["50-core/registry"]
  552_audiobookshelf["552-audiobookshelf"] --> hardening_profiles["50-core/hardening-profiles"]
  552_audiobookshelf["552-audiobookshelf"] --> memory_policy["50-core/memory-policy"]
  553_navidrome["553-navidrome"] --> creds["52-security/creds"]
  553_navidrome["553-navidrome"] --> registry["50-core/registry"]
  553_navidrome["553-navidrome"] --> hardening_profiles["50-core/hardening-profiles"]
  553_navidrome["553-navidrome"] --> memory_policy["50-core/memory-policy"]
  554_seerr["554-seerr"]
  555_readmeabook["555-readmeabook"] --> registry["50-core/registry"]
  555_readmeabook["555-readmeabook"] --> hardening_profiles["50-core/hardening-profiles"]
  555_readmeabook["555-readmeabook"] --> memory_policy["50-core/memory-policy"]
  555_readmeabook["555-readmeabook"] --> creds["52-security/creds"]
  556_droppedneedle["556-droppedneedle"] --> registry["50-core/registry"]
  556_droppedneedle["556-droppedneedle"] --> hardening_profiles["50-core/hardening-profiles"]
  556_droppedneedle["556-droppedneedle"] --> memory_policy["50-core/memory-policy"]
  556_droppedneedle["556-droppedneedle"] --> creds["52-security/creds"]
```


---
*Maschinell erzeugt durch `python3 tools/medinix-meta.py generate-docs` aus den NIXMETA-Headern der oben verlinkten `.nix`-Dateien. Handgepflegt ist nur der Teil ueber der AUTO-GENERATED-Markierung.*

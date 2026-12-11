# LLM Wiki: `53-acquisition`

> **Zweck:** Beschaffung — Indexer-Anbindung und die *arr-Suite (Suche, Überwachung, Download-Auftrag).

**Semantic Anchors:**
- Domain Role: `Ingestion Pipeline` · `Producer` (Release discovery, RSS monitoring, download order generation)
- Configuration: `Twelve-Factor App` (Strict env-based service config)
- Privilege Model: `Principle of Least Privilege` (Isomorphic UPG isolation)
- Automation: `Poka-Yoke` · `Design by Contract` (epoll Event-Reactor, zero-sleep polling)

Alles **unterhalb der AUTO-GENERATED-Markierung** stammt aus den NIXMETA-Headern
(`python3 tools/medinix-cli.py meta generate-docs`) — **nie** von Hand ändern, sonst
wird `check-docs` rot. Dieser manuelle Teil bleibt erhalten (den Marker-String
nicht wörtlich im Text nennen, sonst schneidet der Generator dort ab).

> **ARCHITEKTUR-GESETZ (DENDRITISCHE STRUKTUR):** Dieses Repository folgt strikt dem dendritischen Prinzip **„Ein Programm = eine eigene Datei“** (`NNN-<programm>.nix`). Das Zusammenlegen mehrerer eigenständiger Dienste in Sammeldateien ist **verboten**. Einzige explizite Ausnahme: das untrennbare Arr-Kern-Trio (Sonarr/Radarr/Prowlarr) in `53-acquisition/531-core-arrs.nix`.

**Rolle:** Beschaffungsdomäne (Service-Nummern 53x). Jedes Programm hat seine eigene
Datei: `534-readarr.nix`, `535-lidarr.nix`; nur das Kern-Trio Sonarr/Radarr/Prowlarr
liegt gemeinsam in `531-core-arrs.nix`.

**Verantwortung:**
- `532` Sonarr (TV), `533` Radarr (Filme), `534` Readarr (Bücher), `535` Lidarr (Musik)
- `536` Prowlarr — Indexer-Hub für alle *arr
- Download-Kategorien (`tv`/`movies`/`books`/`music`) als Vertrag mit dem Downloader

**Nicht verantwortlich für:**
- Download selbst → `54-processing` (541 SABnzbd)
- Playback/Medienserver → `55-core`
- WAN-Zugang und Auth → `51-ingress`; die Registry führt diese Dienste als `internal`

**Source of truth:**
- Port/UID/Dienstnummer → `50-core/500-framework.nix` (Dezimalrahmen, ADR-0000)
- Kategorie je Dienst → `50-core/service-contract.nix` (`arr.category`), provisioniert in `53-acquisition/538-provisioning.nix`
- WAN-Freigabe heißt `ingress.vhosts.<name>.accessGroup = "public"` setzen — nicht das Modul ändern

**Bekannte Klemmen:**
- ADR-517 nennt Sonarr/Radarr/Readarr/Lidarr/Prowlarr als Kandidaten für `forward_auth`. Über das Modul allein passiert das **nicht**: die Registry-Rolle ist `internal`, und 511 rendert `forward_auth` nur für `accessGroup = "public"` (WAN). Wer sie hinter den Auth-Proxy stellen will, muss aktiv auf `public` stellen.


<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->

> ⚙️ **Maschinell erzeugt** aus den NIXMETA-Headern der Module (`python3 tools/medinix-cli.py meta generate-docs`).
> **Nicht von Hand aendern** — handgepflegt ist nur der Teil **ueber** der Markierung; die Wahrheit steht in den unten verlinkten `.nix`-Dateien (`docs/CONVENTIONS.md` §1).

## Module Map

| ID | Modul-Datei | Status | Komplexitaet | Ports |
|---|---|---|---|---|
| `531-core-arrs` | [`531-core-arrs.nix`](531-core-arrs.nix) | active | 3/5 | - |
| `534-readarr` | [`534-readarr.nix`](534-readarr.nix) | active | 3/5 |  |
| `535-lidarr` | [`535-lidarr.nix`](535-lidarr.nix) | active | 3/5 |  |
| `537-recyclarr` | [`537-recyclarr.nix`](537-recyclarr.nix) | active | 3/5 | - |
| `538-provisioning` | [`538-provisioning.nix`](538-provisioning.nix) | active | 3/5 | - |
| `arr-factory` | [`arr-factory.nix`](arr-factory.nix) | active | 3/5 | - |

## Interne Abhaengigkeiten (Requires)

Die Module in diesem Ordner benoetigen folgende Bibliotheken/Dateien:

- [`50-core/500-framework`](../50-core/500-framework.nix)
- [`50-core/503-policies`](../50-core/503-policies.nix)
- [`50-core/service-factory`](../50-core/service-factory.nix)
- [`51-ingress/ingress-access`](../51-ingress/ingress-access.nix)
- [`53-acquisition/arr-factory`](../53-acquisition/arr-factory.nix)

## Dependency Graph

```mermaid
graph TD
  531_core_arrs["531-core-arrs"] --> arr_factory["53-acquisition/arr-factory"]
  534_readarr["534-readarr"] --> arr_factory["53-acquisition/arr-factory"]
  535_lidarr["535-lidarr"] --> arr_factory["53-acquisition/arr-factory"]
  537_recyclarr["537-recyclarr"] --> 500_framework["50-core/500-framework"]
  538_provisioning["538-provisioning"]
  arr_factory["arr-factory"] --> 500_framework["50-core/500-framework"]
  arr_factory["arr-factory"] --> service_factory["50-core/service-factory"]
  arr_factory["arr-factory"] --> 503_policies["50-core/503-policies"]
  arr_factory["arr-factory"] --> ingress_access["51-ingress/ingress-access"]
```


---
*Maschinell erzeugt durch `python3 tools/medinix-cli.py meta generate-docs` aus den NIXMETA-Headern der oben verlinkten `.nix`-Dateien. Handgepflegt ist nur der Teil ueber der AUTO-GENERATED-Markierung.*

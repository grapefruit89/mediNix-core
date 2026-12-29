# LLM Wiki: `53-ingestion`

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

> **ARCHITEKTUR-GESETZ (DENDRITISCHE STRUKTUR):** Dieses Repository folgt strikt dem dendritischen Prinzip **„Ein Programm = eine eigene Datei“** (`NNN-<programm>.nix`). Das Zusammenlegen mehrerer eigenständiger Dienste in Sammeldateien ist **verboten**. Explizite Ausnahmen: das untrennbare Arr-Kern-Trio (Sonarr/Radarr/Prowlarr) in `53-ingestion/531-core-arrs.nix` und das Extended-Arr-Paar (Readarr/Lidarr) in `53-ingestion/534-extended-arrs.nix` (beide nur dünne Factories-Wrapper).

**Rolle:** Beschaffungsdomäne (Service-Nummern 53x). Jedes Programm hat seine eigene
Datei außer den beiden gebündelten Arr-Gruppen: Kern-Trio Sonarr/Radarr/Prowlarr
(`531-core-arrs.nix`) und Extended-Paar Readarr/Lidarr (`534-extended-arrs.nix`).

**Verantwortung:**
- `532` Sonarr (TV), `533` Radarr (Filme), `534` Readarr (Bücher), `535` Lidarr (Musik)
- `536` Prowlarr — Indexer-Hub für alle *arr
- Download-Kategorien (`tv`/`movies`/`books`/`music`) als Vertrag mit dem Downloader

**Nicht verantwortlich für:**
- Download selbst → `53-ingestion` (539 SABnzbd)
- Playback/Medienserver → `55-core`
- WAN-Zugang und Auth → `51-access`; die Registry führt diese Dienste als `internal`

**Source of truth:**
- Port/UID/Dienstnummer → `lib/framework.nix` (Dezimalrahmen, ADR-0000)
- Kategorie je Dienst → `lib/service-contract.nix` (`arr.category`), provisioniert in `53-ingestion/538-provisioning.nix`
- WAN-Freigabe heißt `ingress.vhosts.<name>.accessGroup = "public"` setzen — nicht das Modul ändern

**Bekannte Klemmen:**
- ADR-51 nennt Sonarr/Radarr/Readarr/Lidarr/Prowlarr als Kandidaten für `forward_auth`. Über das Modul allein passiert das **nicht**: die Registry-Rolle ist `internal`, und 511 rendert `forward_auth` nur für `accessGroup = "public"` (WAN). Wer sie hinter den Auth-Proxy stellen will, muss aktiv auf `public` stellen.


<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->

> ⚙️ **Maschinell erzeugt** aus den NIXMETA-Headern der Module (`python3 tools/medinix-cli.py meta generate-docs`).
> **Nicht von Hand aendern** — handgepflegt ist nur der Teil **ueber** der Markierung; die Wahrheit steht in den unten verlinkten `.nix`-Dateien (`docs/CONVENTIONS.md` §1).

## Module Map

| ID | Modul-Datei | Status | Komplexitaet | Ports |
|---|---|---|---|---|
| `core-arrs` | [`531-core-arrs.nix`](531-core-arrs.nix) | active | -/5 | - |
| `extended-arrs` | [`534-extended-arrs.nix`](534-extended-arrs.nix) | active | -/5 | - |
| `provisioning` | [`538-provisioning.nix`](538-provisioning.nix) | active | -/5 | - |
| `recyclarr` | [`537-recyclarr.nix`](537-recyclarr.nix) | active | -/5 | - |
| `sabnzbd` | [`539-sabnzbd.nix`](539-sabnzbd.nix) | active | -/5 | - |

## Interne Abhaengigkeiten (Requires)

Die Module in diesem Ordner benoetigen folgende Bibliotheken/Dateien:

- `arr-factory`
- `framework`

## Dependency Graph

```mermaid
graph TD
  core_arrs["core-arrs"] --> arr_factory["arr-factory"]
  extended_arrs["extended-arrs"] --> arr_factory["arr-factory"]
  provisioning["provisioning"]
  recyclarr["recyclarr"] --> framework["framework"]
  sabnzbd["sabnzbd"]
```


---
*Maschinell erzeugt durch `python3 tools/medinix-cli.py meta generate-docs` aus den NIXMETA-Headern der oben verlinkten `.nix`-Dateien. Handgepflegt ist nur der Teil ueber der AUTO-GENERATED-Markierung.*

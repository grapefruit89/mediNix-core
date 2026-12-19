# LLM Wiki: `54-processing`

> **Zweck:** Processing — Usenet-Download und das Verschieben von Medien zwischen Speicher-Tiers.

**Semantic Anchors:**
- Storage Architecture: `Staging & Tiering` (Fast NVMe staging to HDD cold storage)
- Network Isolation: `Bulkhead Pattern` · `Defense in Depth` (SABnzbd restricted to VPN killswitch namespace)
- Execution Pipeline: `Pipes and Filters Pattern` (Fetch → Verify → Unpack → Move)

Alles **unterhalb der AUTO-GENERATED-Markierung** stammt aus den NIXMETA-Headern
(`python3 tools/medinix-cli.py meta generate-docs`) — **nie** von Hand ändern, sonst
wird `check-docs` rot. Dieser manuelle Teil bleibt erhalten (den Marker-String
nicht wörtlich im Text nennen, sonst schneidet der Generator dort ab).

**Rolle:** Processing-/Logistikdomäne (54x).

**Verantwortung:**
- SABnzbd liegt seit dem Umzug in `53-ingestion/539-sabnzbd.nix` (Dekade 3 Ingestion)
- Ondemand-Mover — schiebt Medien von Tier B (SSD) nach Tier C (HDD), wenn der SSD-Platz knapp wird

**Nicht verantwortlich für:**
- Beschaffung/Job-Erzeugung → `53-ingestion` (die *arr setzen die Aufträge ab)
- Zielstruktur der Verzeichnisse/MergerFS → `57-maintenance`
- Backup → `57-maintenance` (Restic)

**Source of truth:**
- Port/UID → `lib/framework.nix`
- Kategoriename je Auftrag → `lib/service-contract.nix` (`arr.category`), Provisioning in `53-ingestion/538-provisioning.nix`
- Tiering-Pfade und Schwellen → das Mover-Modul selbst

**Bekannte Klemmen:**
- ADR-0003 §3: fehlt ein Mountpoint, muss der Mover *fail-closed* abbrechen — nicht stillschweigend aufs falsche Ziel schreiben.


<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->

> ⚙️ **Maschinell erzeugt** aus den NIXMETA-Headern der Module (`python3 tools/medinix-cli.py meta generate-docs`).
> **Nicht von Hand aendern** — handgepflegt ist nur der Teil **ueber** der Markierung; die Wahrheit steht in den unten verlinkten `.nix`-Dateien (`docs/CONVENTIONS.md` §1).

## Module Map

| ID | Modul-Datei | Status | Komplexitaet | Ports |
|---|---|---|---|---|
| `sabnzbd` | [`539-sabnzbd.nix`](../53-ingestion/539-sabnzbd.nix) | active | -/5 | - |

## Interne Abhaengigkeiten (Requires)

Die Module in diesem Ordner benoetigen folgende Bibliotheken/Dateien:


## Dependency Graph

```mermaid
graph TD
  sabnzbd["sabnzbd"]
```


---
*Maschinell erzeugt durch `python3 tools/medinix-cli.py meta generate-docs` aus den NIXMETA-Headern der oben verlinkten `.nix`-Dateien. Handgepflegt ist nur der Teil ueber der AUTO-GENERATED-Markierung.*

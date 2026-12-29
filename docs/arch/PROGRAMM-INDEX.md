---
title: Programm-Index
status: active
---

# Programm-Index

Alle installierten Programme an einem Ort: `docs/_PROGRAMME.json`.
Generierte Sicht, nie von Hand editieren (`_`-Praefix). Erzeugt von
`tools/checks/programm_index.py`, Drift-Gate per `--check`.
Gesteuert wird an der Quelle, nicht in der Sicht (#201).

## Felder und Eigentuemer

Kanonische Quelle ist `5-medinix-core/50-foundation/programm-register.json`
(`medinix-programm-register/v2`, #255a: `declared` = Vorgabe,
`ratchet` = monotone Baseline): Identitaet (`num`, `rolle`, `kategorie`),
Version (`minMajor`, `minVersion`, `pinnedVersion`), WAN-Politik und Quellen.
`kategorie` unterscheidet `main` (55-core: Jellyfin, Audiobookshelf, Navidrome,
Seerr, Readmeabook, DroppedNeedle) von `support` (alles ausserhalb 55-core).
Nix liest `num` und `wan` ueber `5-medinix-core/lib/programm-register.nix`
(`numOf`/`wanOf`); Header, Dateiname und Manifest sind gepruefte Spiegel.
Abgelehnte Kandidaten stehen getrennt append-only in
`5-medinix-core/50-foundation/bloat.json` (ohne Nummer/Version/Konfig).

| Feld | Eigentuemer |
|---|---|
| Programm, nixpkgs-Attribut, Mindestversion/Major, Modul | `5-medinix-core/50-foundation/programm-register.json` |
| Upstream-Repo, Dokumentation, API, NixOS-Referenz | `5-medinix-core/50-foundation/programm-register.json` (`programs.<slug>.declared.upstream/docs/api`) |
| Changelog, Context7, Security-URL, nixpkgs-URL, Lizenz, maschinenlesbar | `5-medinix-core/50-foundation/programm-register.json` (recherchierte Fakten, `stand`) |
| Systemd-Sicherheits-Score (Exposure 0–10, kleiner = besser) | `5-medinix-core/50-foundation/programm-register.json` (`programs.<slug>.ratchet.securityScores` je Unit, `ratchet.securitySystemUnits` für Nicht-Programm-Units; generiert via `tools/checks/systemd_security.py init`, Monotonie-Gate `tools/checks/version_ratchet.py`) |
| CVE-Policy-Status, WAN-Klasse, Audit-Quellen | `5-medinix-core/50-foundation/programm-register.json` (`ratchet.cve_politik`, `declared.wan`, `ratchet.cve_policy`) |
| Ist-Version | Schnappschuss im Programmregister (`ist_version_schnappschuss`), ehrlich als solcher markiert |
| Security-Baseline | Platzhalter `nicht-gemessen`, bis der NixOS-Security-Check misst und einfriert (#201) |

Fehlende Fakten stehen als `null` mit Grund in `fehlende_felder`.
Upstream-Informationen werden recherchiert, nicht generiert;
generiert wird nur die Sicht aus dem Register. GitHub-Standardrouten
(`/releases`, `/security/advisories`, `/releases.atom`) sind aus dem
verifizierten Repo abgeleitet.

## Beispiel-Eintrag (alle bedienbaren Felder)

```json
{
  "aktuellste_version": {
    "checked_at": "2026-12-28",
    "latest_version": "12.4",
    "major_hinterher": false,
    "pinned_version": "12.4",
    "published_at": "2026-10-26T21:30:17Z",
    "source": "github-release",
    "source_url": "https://github.com/jellyfin/jellyfin/releases/tag/v12.4",
    "status": "aktuell",
    "tag": "v12.4",
    "version_hinterher": false
  },
  "api": "https://api.jellyfin.org/",
  "changelog": "https://github.com/jellyfin/jellyfin/releases",
  "context7": {
    "library_id": "/websites/deepwiki_jellyfin_jellyfin",
    "url": "https://context7.com/websites/deepwiki_jellyfin_jellyfin"
  },
  "cve": {
    "policy_status": "mindestversion-ratsche",
    "quellen_global": [
      "NVD",
      "OSV",
      "GHSA",
      "NixOS-Security-Tracker"
    ],
    "security_url": "https://github.com/jellyfin/jellyfin/security/advisories",
    "wan": true,
    "wan_cvss_min_fail_closed": 7.0
  },
  "dokumentation": "https://jellyfin.org/docs/",
  "fehlende_felder": {
    "nixos_referenz": "Feld im Programmregister null (nicht recherchiert oder nicht vorhanden)"
  },
  "ist_version_schnappschuss": {
    "hinweis": "kuratierter Schnappschuss im Programmregister, kein Eval-Ergebnis",
    "nixpkgs_rev": "cdaea047fcab9e534ffff5011e32872ec500665d",
    "pinned_version": "12.4"
  },
  "kategorie": "main",
  "lizenz": "GPL-2.0",
  "maschinenlesbar": {
    "llms_txt": null,
    "openapi": "https://api.jellyfin.org/openapi/jellyfin-openapi-stable.json",
    "rss_atom": "https://github.com/jellyfin/jellyfin/releases.atom"
  },
  "mindestversion": {
    "min_major": "12",
    "min_version": "12.0",
    "quelle": "5-medinix-core/50-foundation/programm-register.json"
  },
  "modul": "5-medinix-core/55-core/551-jellyfin.nix",
  "module_num": null,
  "nixos_referenz": null,
  "nixpkgs": {
    "attribut": "jellyfin",
    "url": "https://search.nixos.org/packages?channel=unstable&query=jellyfin"
  },
  "notiz": "Context7 nur DeepWiki-Eintrag, kein offizielles /jellyfin/jellyfin gefunden.",
  "num": 551,
  "programm": "jellyfin",
  "rolle": "dienst",
  "security_baseline": {
    "checked_at": null,
    "grund": "NixOS-Security-Check noch nicht gemessen/eingefroren (#201)",
    "status": "nicht-gemessen"
  },
  "upstream_repo": "https://github.com/jellyfin/jellyfin",
  "wan": true
}
```

Maschinenlesbar/KI-freundlich heisst hier: `llms.txt` (nur
VictoriaMetrics hat eine verifizierte), OpenAPI-Spec (9 Programme),
Releases-Atom-Feed und GHSA-Advisory-Liste. Diese Felder sind die
Anker fuer Runbook-Karten bei Problemen: erst Advisory/Changelog
pruefen, dann OpenAPI/Context7, nie aus dem Gedaechtnis raten.

## Stand 2026-12-28

27 Programme, alle mit Repo, Changelog, Doku und Lizenz.
Context7 bei 20, OpenAPI bei 9, llms.txt bei 1. Fehlend ehrlich:
NixOS-Referenz 17, CVE-Policy 14, Context7 7, Security-URL 6,
API 5 (Clients ohne eigene API), nixpkgs-URL 3 (kein Paket:
droppedneedle, overlook, readmeabook).

Alarme aus der Recherche: Readarr retired/archiviert seit
2025-06-27. Exportarr im Maintenance-Mode. Audiobookshelf-Repo von
advplyr nach audiobookshelf/audiobookshelf umgezogen. Pocket-ID-Doku
ist pocket-id.org, Manifest pocketid.org ist Drift (Konflikt
ausgewiesen, Manifest gewinnt bis zur Bereinigung an der Quelle).

## Befehle

```bash
python3 tools/checks/programm_index.py --write
python3 tools/checks/programm_index.py --check
python3 -m unittest tools/tests/test_programm_index.py
```

## Reste

- Verdrahtung in `tools/verify.sh`, Gate-Registry und `map.md` ist erfolgt.
- Manifest-`sources` fuer Module ohne Eintrag nachziehen
  (Arr-Factory, Backup, Observability, Player), danach
  entfallen; die alte Quelldatei ist im Register aufgegangen.
- Security-Baseline einmal messen und einfrieren; Verschlechterung
  wird dann sofort rot (#201).
- Readarr-Ersatz und Exportarr-Fork als eigene Entscheidung.

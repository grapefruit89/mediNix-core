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

| Feld | Eigentuemer |
|---|---|
| Programm, nixpkgs-Attribut, Mindestversion/Major, Modul | `5-medinix-core/50-foundation/version-ratchet.json` |
| Upstream-Repo, Dokumentation, API, NixOS-Referenz | Manifest `sources.*` im Dienstmodul |
| Changelog, Context7, Security-URL, nixpkgs-URL | `tools/upstream-sources.json` |
| CVE-Policy-Status, WAN-Klasse, Audit-Quellen | `tools/checks/cve-policy.json` |
| Ist-Version | Schnappschuss in der Ratsche, ehrlich als solcher markiert |
| Security-Baseline | Platzhalter `nicht-gemessen`, bis der NixOS-Security-Check misst und einfriert (#201) |

Fehlende Fakten stehen als `null` mit Grund in `fehlende_felder`.
Keine Links werden geraten; ein `/releases` wird nicht aus der
Repo-URL abgeleitet.

## Stand bei Einfuehrung

27 Programme aus der Ratsche. Vollstaendig befuellt sind nur Caddy
und Pocket ID. Groesste Luecken: Changelog, Context7, Security-URL
und nixpkgs-URL fehlen bei je 25 Programmen, API bei 23,
Upstream-Repo und Dokumentation bei je 16 (Manifest-`sources`
fehlt dort, u. a. Arr-Factory und Quellen-Backlog). 14 Programme
stehen nicht in der CVE-Policy. Ein Konflikt ist ausgewiesen:
Pocket-ID-Dokumentation im Manifest gegen `upstream-sources.json`;
das Manifest gewinnt, bereinigt wird an der Quelle.

## Befehle

```bash
python3 tools/checks/programm_index.py --write
python3 tools/checks/programm_index.py --check
python3 -m unittest tools/tests/test_programm_index.py
```

## Reste

- Verdrahtung in `tools/verify.sh`, Gate-Registry und `map.md`
  erst nach Merge der Parallel-PRs, sonst Konflikte in genau
  diesen Dateien.
- Quellenfakten schrittweise ins Manifest ziehen (Pilot Caddy und
  Pocket ID, dann CVE-Dienste und Backlog), danach
  `tools/upstream-sources.json` als tote Schicht abbauen oder
  generieren.
- Security-Baseline einmal messen und einfrieren; Verschlechterung
  wird dann sofort rot (#201).

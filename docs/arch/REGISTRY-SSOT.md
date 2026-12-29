---
title: Registry als abgeleitete Sicht
status: active
type: architecture
summary: Manifest und Header bleiben SSOT, Registry/Route-Cards/Resolver werden generiert.
---

# Registry/SSOT (Refs #16 #130 #132 #105)

## Entscheidung

Keine kanonische `registry.json` als zweiter Wahrheitsort. SSOT bleibt
`medinix.manifest.<name>` im Dienstmodul plus nixmeta-Header (AGENTS.md §2).
Die Registry ist eine deterministisch generierte Sicht daraus
(`tools/checks/registry_ssot.py`), mit Input-Hash und GENERATED-Charakter.
Grundlage E2: zulässig, umkehrbar, kein Datenabfluss; trägt über Jahre, weil
Identität genau einmal deklariert bleibt. Register-Eintrag D10 steht seit #201 P1 als `proposed` in
`docs/agents/entscheidungsregeln.json` (Lebenszyklus-Gate
`tools/checks/landkarte.py`); `accepted` erst mit Luigis Bestaetigung.

## Namensräume (#16)

`project:<slug>`, `module:<slug>`, `package:<slug>` — Namenskollisionen wie
`droppedneedle` sind nur typisiert erlaubt. Projekte entstehen nur aus
`upstream: github:<owner>/<repo>` im Header, nichts wird geraten.
Verifikation ist höchstens `extracted`, Evidenz ist Datei plus Manifest.
Ports/UIDs/GIDs bleiben Ableitung in `lib/framework.nix`, nicht Registry.

## Route-Cards und Breadcrumb (#130)

`registry_ssot.py --cards`: je Dekade und Dienst Zweck/Titel, Rolle,
WAN/LAN-Klasse, Gate und Breadcrumb Projektziffer → Dekade → Dienst → Datei.
WAN-Klasse: 511/512 Edge-Ausnahme, 55-core WAN-Kandidat (Manifest entscheidet),
sonst LAN-only. Eine Frage wie „wer darf WAN, welches Gate“ ist damit aus der
Sicht beantwortbar, ohne zweite Liste.

## Anker, Resolver, Almanach (#132)

Anker `medinix:<dekade>/<dienst>`, `gesetz:dezimalrahmen`, Issue-Refs.
`--resolve <stichwort>` liefert exakte Einträge mit Pfad, `--almanach` die
eine Seite Dezimalrahmen mit Dekaden-Zahlen. Umbenennung ändert den Pfad im
Breadcrumb, nicht die Nummer.

## Manifest-Preview und Varianten (#105)

`--preview` erzeugt idempotent (sortiert, Input-Hash) den Dienst-Katalog mit
Varianten je Rolle. Konsumenten lesen die Preview statt Ordner zu durchsuchen;
Dienst ohne Manifest-Eintrag ist Drift und im `--check` rot.

## Programmregister als SSOT

`5-medinix-core/50-foundation/programm-register.json` ist die einzige
kuratierte Quelle fuer Programmfakten (Schema v2, #255a: `declared` =
Identitaet inkl. `num`, `kategorie` `main`/`support`, WAN, Quellen, `cve_id`;
`ratchet` = monotone Baseline aus Versionen, `securityScores`, CVE-Politik,
`lastMeasured`). Nix-Module lesen Nummern und WAN-Politik ueber
`5-medinix-core/lib/programm-register.nix` (declared-Sicht), Versionen ueber
`5-medinix-core/lib/version-ratchet.nix` (ratchet-Sicht); das Monotonie-Gate
`tools/checks/version_ratchet.py` vergleicht gegen `origin/main` (auch noch
gegen einen v1-Altstand) und macht jede Senkung rot. Die generierten
Sichten `docs/_PROGRAMME.json` und `tools/upstream-versions.json` werden nie
von Hand editiert. Gate: `tools/checks/programm_register.py` prueft Schema,
eindeutige Nummern, Nix-Spiegel (Header, Dateiname, Manifest) und die
getrennte Bloat-Liste `5-medinix-core/50-foundation/bloat.json`.

Messwerte bleiben ehrlich: `ratchet.lastMeasured` ist Pflichtfeld und
steht explizit `null`, solange ungemessen (offene Messung, WARN im
Ratchet-Gate; fehlendes Feld ist Schema-Verletzung und rot, veraltet
>90 Tage oder Zukunft ebenfalls rot). Ein Datum setzt nur
`tools/checks/systemd_security.py init` bei echter stack-eval-Messung
auf dem PC, nie ein Hand-Edit. `ratchet.securitySystemUnits` ist
bewusst die vollstaendige Eval-Flaeche ohne Programm-Zuordnung
(mediNix-Helfer plus NixOS-/Upstream-Units wie nftables/polkit/tmpfiles
inkl. example.com-ACME-Testunits der Eval-Konfiguration), ungefiltert,
weil Filtern die Ratsche fuer diese Units blind machen wuerde und
Loeschen per Monotonie-Gate rot ist. Neue Eval-Units (z. B.
`medinix-audit-cve.service`, `medinix-audit-security.service`) kommen
erst per `init`-Messlauf ins Register; `systemd_security.py check`
meldet sie bis Score 6.0 als WARN (noch nicht geratscht), darueber rot;
Scores werden nicht erfunden. `declared.cve_id` traegt `github`
(owner/repo) und optional eine OSV-Identitaet (`ecosystem`+`package`
oder `purl` mit `pkg:`-Praefix); github-only ist nicht OSV-matchbar
und wird als WARN ausgewiesen, ecosystem/purl werden nur recherchiert
eingetragen.

## Reste, bewusst gesplittet

- Verify-/Gate-Registry-Verdrahtung erledigt (Buendel 1, Refs #210):
  `registry_ssot --check` in `tools/verify.sh` (fast+full), Eintrag
  `governance.registry-ssot` in `tools/gate/registry.json`, Meta-Gate
  `governance.bundle1-meta`. map-Zaehler bleiben generiert auf main.
- Externe Projektfelder aus #16 (Lizenz, Docs, Security) nur nach verifizierter
  Recherche je Projekt, nicht geraten; `5-medinix-core/50-foundation/programm-register.json` traegt sie,
  `docs/_PROGRAMME.json` fuehrt sie mit `fehlende_felder` ehrlich zusammen.
- Tagesaktuelle Upstream-Versionen: `tools/upstream-versions.json` ist der
  generierte GitHub-Schnappschuss (`tools/checks/version_watch.py --update`),
  `docs/_PROGRAMME.json` zeigt je Programm `aktuellste_version` mit
  `major_hinterher`/`version_hinterher` gegen die gepinnte Version. Der
  GitHub-Actions-Waechter `.github/workflows/upstream-versions.yml` laeuft
  taeglich und oeffnet bei Aenderungen einen Aktualisierungs-PR.
- Generierte Dateien committen erst, wenn ein Konsument sie braucht; bis dahin
  erzeugt das Werkzeug die Sicht auf Abruf.

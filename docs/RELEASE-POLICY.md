---
title: Release-Policy (Gesetz)
status: active
type: specification
tags: [release, versionierung, calver, governance]
summary: "Release-Gesetz: Tags und Releases tragen das Kalenderdatum YY.MM.DD. Einzige maschinenlesbare SSoT ist release-policy.json."
anchors: [single-source-of-truth, policy-as-code]
updated: 2026-12-29
---

# Release-Policy (Gesetz)

## 1. Regel

- Jeder GitHub-Release und jeder Release-Tag heißt **`YY.MM.DD`** — das Kalenderdatum
  des Releases, Punkt-getrennt, ohne `v`-Präfix (Beispiel: `26.12.19`).
- Kein SemVer (`v1.2.3`), keine fortlaufende Nummer, keine willkürlichen Namen.
- Ein Tag ist unveränderlich: einmal veröffentlicht, wird er nicht verschoben.
  Korrekturen erscheinen unter dem Datum des neuen Releases.
- Release Notes folgen `.github/RELEASE_NOTES_TEMPLATE.md`.

## 2. Single Source of Truth

Die einzige maschinenlesbare Quelle ist `release-policy.json` im Repository-Wurzelverzeichnis:
Schema `schemaVersion`, Schema-Kennung `scheme`/`tagFormat`, Prüfmuster `tagPattern`,
Beispiel `example`, und der Verweis auf dieses Dokument (`law`).

Regelwerk, Werkzeuge und CI dürfen das Muster nicht kopieren: sie lesen
`release-policy.json`. Das Muster wird dort geändert, nicht in Workflows oder Skripten.

## 3. Anwendung

- Release anlegen: `gh release create 26.12.19 --title "26.12.19" -F <notes.md>`
  (Datum des Tages im Format `YY.MM.DD`).
- Prüfen: `python3 -B tools/checks/release_policy.py --tag 26.12.19`.
- Die Prüfung validiert zuerst die Policy-Datei selbst (Pflichtfelder, Regex) und
  danach den Tag gegen das Muster.


## 4. Kanalregel: kein Downgrade (#92)

Der Kanal bleibt `nixos-unstable`. Regel ist **kein Downgrade**: Ein Kanalwechsel
ist nur zulässig, solange kein Programm unter seine Major-Baseline fällt
(Versions-Ratsche). Ein pauschales Verbot einzelner Kanäle wie 26.11 gibt es
nicht; geprüft wird der Rückfall, nicht der Kanalname. Die maschinenlesbare
Quelle ist `release-policy.json` (`nixosChannel`, `channelPolicy`);
`tools/checks/release_policy.py` prüft Policy und Flake-Pin.

## 5. Verfassungs-Vorrang (#131)

Es gilt die Rangfolge Gesetz (`docs/gesetz/00-gesetz.md`) > Profil
(`docs/gesetz/05-profil.md`) > Prüfer (`tools/`) > Befund. Das Gate
`tools/checks/verfassung_gate.py` prüft diese Reihenfolge, alle relativen
Links und die im Gesetz vorhandenen Backtick-Pfade; Mutationstests belegen
Rot bei toten Backtick-Pfaden/Links, vertauschter Reihenfolge, fehlender
Schicht oder fehlendem Rang-Satz. Das Gesetz bleibt dafür unverändert.

## 6. Versions-Ratsche der Programme

Kein Programm rutscht unter seine aktuelle Major-Version zurück (Luigi
2026-12-27, Aufbau-Modus, keine Ausnahme). Einzige Quelle ist
`5-medinix-core/50-foundation/programm-register.json`; dieses Dokument kopiert
keine Werte. Neues Programm steigt mit seiner aktuellen Major-Version in die
Baseline ein und deklariert `packageVersion` im Manifest (oder
`assertionFor` aus `lib/version-ratchet.nix`). Baseline steigt nur: Senken
oder Löschen macht `tools/checks/version_ratchet.py` rot. Bricht ein neuer
Stand, wird vorwärts gefixt oder das Programm entfernt — Downgrade ist kein
Weg. CVE-Mindestversionen (#119) können über der Major-Grenze liegen; es gilt
das Maximum.

## 7. Lock-Update-Takt (#157)

Maschinenlesbare Quelle ist `lockUpdate` in `release-policy.json`; dieses
Kapitel beschreibt den Ablauf, kopiert aber keine zweiten Werte als Regel.

- **Takt:** wöchentlich ein Lock-Update-PR (Verantwortung: Luigi bzw. der
  beauftragte Agent; kein stiller Direkt-Commit auf `main`).
- `flake.lock` wird **nur im PR** geändert, nie von Hand editiert und nie mit
  erfundenen Hashes: ausschließlich `nix flake update` (ggf. gezielt
  `nix flake update <input>`) erzeugt den neuen Stand.
- Der PR enthält außer `flake.lock` nur die nötig gewordenen Anpassungen
  (z. B. umbenannte Optionen) und nennt die geänderten Inputs mit alter und
  neuer Revision aus dem Lock-Diff.
- **Gates vor Merge:** `bash tools/verify.sh --fast`, `bash tools/verify.sh
  --eval` und die Versions-Ratsche (`tools/checks/version_ratchet.py`, §6).
  Fällt ein Programm unter seine Major-Baseline, wird der PR rot und nicht
  gemergt — vorwärts fixen oder Update auslassen, nie downgraden.
- Kein Host-Deploy aus dem Lock-PR heraus; Deploy und Tag folgen §10.

## 8. Closure-Diff: nvd oder Bordmittel (#157)

Der Update-PR macht den Paket-Diff nachvollziehbar (alt → neu), statt nur
Revisions-Hashes zu zeigen. Bordmittel genügt, kein neues Pflichtwerkzeug:

```bash
# alte und neue System-Closure bauen (Host-Repo bzw. Fixture), dann:
nix store diff-closures /run/current-system ./result
# gleichwertig, falls vorhanden:
nvd diff /run/current-system ./result
```

Die Ausgabe (mindestens die Versionswechsel der Programme aus dem Register)
kommt als Abschnitt in die PR-Beschreibung. Ein Major-Rückfall ist dort
sichtbar und zusätzlich durch die Versions-Ratsche (§6) rot — der Diff ist
der Beleg, die Ratsche das Gate.

## 9. Rollback-Runbook (#157)

Drei Wege, in dieser Reihenfolge; der erste, der trägt, gewinnt:

1. **Generation im Boot-Menü:** Beim Start die vorherige NixOS-Generation
   wählen. Rettet auch, wenn das neue System nicht mehr sauber bootet.
   Danach Ursache klären, nicht einfach erneut deployen.
2. **`nixos-rebuild switch --rollback`:** Auf dem laufenden Host die
   vorherige Generation aktivieren und als Boot-Standard setzen, wenn das
   System noch erreichbar ist.
3. **`git revert` des Lock-/Config-Commits:** Den fehlerhaften Stand im Repo
   zurücknehmen (Revert-Commit im PR, kein History-Rewrite), Gates grün
   fahren und erst dann erneut deployen. So bleibt der Rückweg im Git
   nachvollziehbar.

Grenzen: Generationen rollen System und Konfiguration zurück, **keine Daten**
(`/var/lib`, Datenbanken) — dafür gilt Backup/Restore nach
[`RUNBOOK.md`](RUNBOOK.md) und [`EMERGENCY-RECOVERY.md`](EMERGENCY-RECOVERY.md).
Nach jedem Rollback: `systemctl --failed` und Journal prüfen, Befund und
gewählten Weg im Issue/PR dokumentieren. Der Host-Beweis (echter Rollback
auf Hardware) bleibt ein eigener, offener Nachweis in #157.

## 10. Tag erst nach Deploy (#157, #70)

Ein CalVer-Tag (§1) wird erst gesetzt, wenn der Stand auf einem Host
deployt und geprüft ist (keine failed Units, Kern-Dienste erreichbar) —
nicht schon beim Merge. Reihenfolge: Lock-PR (§7) → Merge → Deploy →
Prüfung → Tag/Release mit Notes nach `.github/RELEASE_NOTES_TEMPLATE.md`.
Maschinenlesbar: `lockUpdate.tagOnlyAfterDeploy` in `release-policy.json`.

## 11. Changelog und Doku-Site (#70)

- **Changelog ab jetzt** (Luigi-Entscheidung 2026-12-27): `CHANGELOG.md` im
  Repo-Root, maschinenlesbar als `changelog` in `release-policy.json`.
  Jeder PR trägt unter `## [Unreleased]` ein; beim Release wird der
  Abschnitt zum CalVer-Datum und in die GitHub-Notes übernommen (§10).
  Die ältere Aussage „kein lokales CHANGELOG“ ist damit ersetzt.
  `tools/checks/release_policy.py` macht es rot, wenn Unreleased fehlt,
  ein Abschnitt nicht dem CalVer-Muster folgt oder die Notes-Vorlage die
  Changelog-Quelle nicht mehr nennt.
- **Doku-Site:** `mkdocs.yml` generiert aus `docs/` — dieselben
  Markdown-Quellen, keine zweite Doku. Ein Publish-Workflow existiert
  bewusst noch nicht; er kommt erst, wenn ein Host/Leser die Site braucht
  (Rest in #70), statt jetzt einen schweren Prozess zu bauen.
- **CONTRIBUTING:** `CONTRIBUTING.md` ist der menschliche Einstieg und
  verweist auf den Einstiegspfad in `docs/ONBOARDING.md` (§0, #46).

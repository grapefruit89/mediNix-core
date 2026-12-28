---
title: Release-Policy (Gesetz)
status: active
type: specification
tags: [release, versionierung, calver, governance]
summary: "Release-Gesetz: Tags und Releases tragen das Kalenderdatum YY.MM.DD. Einzige maschinenlesbare SSoT ist release-policy.json."
anchors: [single-source-of-truth, policy-as-code]
updated: 2026-12-19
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

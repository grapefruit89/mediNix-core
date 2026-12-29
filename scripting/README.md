# scripting/ — zentrale Skript-Heimat (#248 Phase 2)

Ein Ordner, drei Teile, flach. Trennung nach **Ausführungsort**, nicht nach Sprache.
Nichts wird gelöscht: Stillgelegtes bleibt mit `status: retired|reference` im
`MANIFEST.tsv` stehen.

```text
scripting/
  runtime/   # läuft auf dem Zielhost (NixOS): systemd/Timer/ExecStartPre/Hooks,
             # Activation, Installer-nahe Runtime (505/509: eigene Pakete #243/#244)
  eval/      # läuft lokal auf Nobara/Workstation: Admin-CLI, Checks, Gates, Verify
  github/    # läuft nur in GitHub Actions (Workflows selbst bleiben in
             # .github/workflows/ — GitHub-Vorgabe; hierher nur CI-Skripte)
  MANIFEST.tsv
  README.md
```

## Regeln

- **Schwellwert:** Eingebettete Skripte **> 10 Zeilen** werden als echte Datei
  hierher extrahiert. 1–10 Zeilen triviale Verdrahtung dürfen im Nix-Wrapper
  bleiben.
- **Dateiname:** `<NNN>-<modul>-<zweck>.<ext>` — `NNN` ist die Inventur-ID ohne
  `S` (z. B. `S027` → `027-522-medinix-activate.sh`), damit jede Datei 1:1 auf
  `docs/audit/script-inventory-2026-12-29.tsv` und `MANIFEST.tsv` zeigt.
- **Kopf-Metadaten Pflicht** in jeder Datei: `origin` (Quellpfad + Zeilen),
  `purpose`, `invocation`, `contract` (Env/Args/Exit-Codes/State/Secrets),
  `used-by`, `issue`, `status`.
- **Nix-Modul = nur Wrapper:** Optionen/`mkIf`/systemd-Verdrahtung bleiben im
  Modul. Nix-Werte kommen als Env in das Skript, nie als Interpolation im
  Skripttext:

  ```nix
  text =
    ''
      export MEDINIX_FOO=${lib.escapeShellArg (toString cfg.foo)}
    ''
    + builtins.readFile ../../scripting/runtime/027-522-medinix-activate.sh;
  ```

  (Repo-Muster: `builtins.readFile` wie bisher bei `medinix-motd.sh` /
  `learn_remote.py`.) Aufrufer, Env, Args und Exit-Codes bleiben exakt gleich.
- **Keine Kopien:** Der Nix-String verschwindet aus dem Modul. Ein Skript, ein
  Ort. `github/`-Workflows rufen `eval/`-Skripte auf statt sie zu kopieren.
- **Fragment-Generatoren bleiben vorerst in Nix** (`status: in-nix` im
  MANIFEST, mit Grund): Skripte, deren Text per `lib.optionalString` /
  `lib.concatMapStringsSep` / `if … then ''…''` aus der Konfiguration
  *generiert* wird, lassen sich nicht verhaltensgleich per Env extrahieren.
  Sie brauchen einen datengetriebenen Umbau (Liste per Env + Schleife im
  Skript) — Phase 3, Skriptleiter/Skript-Veto.
- **Secrets:** Nie als Wert in Env/argv/Log. Nur Pfade (Credentials-Dateien)
  übergeben; der Wert wird im Skript aus `CREDENTIALS_DIRECTORY` gelesen.

## MANIFEST.tsv

Jede Inventur-Zeile > 10 Zeilen hat genau eine MANIFEST-Zeile:

| status | Bedeutung |
|---|---|
| `extracted` | liegt als Datei in `scripting/{runtime,eval,github}/` |
| `extracted-separat` | Parallelpaket 505 (#243) / 509 (#244), Koordinator führt zusammen |
| `in-nix` | bleibt begründet im Nix-Modul (Grund in `note`) |
| `reference` | bereits echte Datei außerhalb (tools/, packages/, .github/, Archiv); hier nur geführt, nicht verschoben |
| `retired` | stillgelegt, bleibt erhalten (aktuell: keine Zeile) |

Spalten: `id, status, category, path, origin, lines, language, purpose,
invocation_used_by, issue, note` (Tab-getrennt).

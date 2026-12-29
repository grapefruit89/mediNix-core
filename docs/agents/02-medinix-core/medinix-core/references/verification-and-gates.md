# Verifikation, Gates und Generatoren

## Pruef-Leiter

```bash
bash tools/verify.sh --fast      # Format + schnelle Gates (parallel)
bash tools/verify.sh --eval      # --fast + Kern-Eval (mediNix-stack-eval)
bash tools/verify.sh --full      # + alle Repo-Gates/Checks (no-build)
nix flake check                  # nur bei Flake-/Paket-/VM-Aenderungen
```

- Kein `--impure`, keine ungepinnten Quellen.
- Rotes Gate: Ursache beheben, nie umgehen oder Checks abschwaechen.
- `nix flake check --no-build` baut/fuehrt Format-/Lint-Checks nicht aus;
  deshalb ist die lokale Leiter (`verify.sh --full`) fuehrend.

## Gate-Namen

- `gate banned` — verbotene Technologien (`BANNED_TECHNOLOGIES.md`,
  `banned-ratchet.json`, append-only Ratsche)
- `gate manifest` — Registry → Manifest
- `gate sources` — Upstream-Quellen je Dienstmodul
- `gate adrs` — ADR-Form + `docs/adr/llm-index.json`
- `gate corridor` — Whitelist/Blacklist-Muster
- `gate idioms` — NixOS-Idiome, `gate polling`
- `gate dendritic` — ein Programm = eine Datei (Ausnahmen Arr-Trio und Extended-Arr-Paar)
- `gate nixmeta` — NIXMETA-v3-Header inkl. `kind`, `num` nur bei `module`
- `gate cockpit` — Budgets `AGENTS.md` (70 Z./650 W./6000 B) und `map.md`
  (100 Z./700 W./5500 B)
- `gate skills` — Skills unter `docs/agents/<kategorie>/<skill>/SKILL.md`
- `gate tasks` — `docs/archive/todo/tasks.json`
- `negative-*`, `mediNix-*` — Vertrags-/Assertionstests

Einzelaufruf: `python3 -B tools/medinix-cli.py gate <name>`.

## Generatoren / Spiegel

- Ordner-`AGENTS.md` und `_MAP.md`: `python3 -B tools/medinix-cli.py meta generate-docs`;
  Pruefung: `... meta check-docs`. Niemals von Hand editieren.
- `map.md`, `_MANIFEST.tsv`, `_QUELLEN.md`: `python3 -B tools/gesetz/karte.py --write`;
  Pruefung: `... karte.py --check`.
- Nixmeta-Header werden aus Modulen/Dateien gelesen; neue `.nix` brauchen den
  v3-Header (siehe `docs/adr/ADR-00-nixmeta-v3-header.md`).

## Neue Pruefregel

1. Regel mit klarer Fehlermeldung (Was/Warum/Wie) implementieren.
2. Positiver Pfad + Negativtest (absichtlich verletzen → rot).
3. Leere Eingabe darf nicht gruen sein.
4. Regel in `verify.sh`/CI verdrahten und Doku-Drift pruefen.

## Release-Policy

- Format: `YY.MM.DD` (z. B. `26.12.19`), kein `v`-Praefix, kein SemVer.
- SSoT: `release-policy.json`; Gesetz: `docs/RELEASE-POLICY.md`.
- Pruefung: `python3 -B tools/checks/release_policy.py --tag <tag>`.
- Release Notes: `.github/RELEASE_NOTES_TEMPLATE.md`.

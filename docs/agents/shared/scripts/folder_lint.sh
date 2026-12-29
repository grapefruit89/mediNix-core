#!/usr/bin/env bash
# folder_lint.sh — Ordner-Spam-Lint
#
# REGEL (docs/CONVENTIONS.md): Ein Ordner existiert erst ab >= 3 Dateien.
# AUSNAHMEN (dürfen < 3 Dateien, sind strukturell vorgeschrieben):
#   - NN- Domain-Ordner            (Decimal-Framework / ADR-0000, Auto-Import)
#   - Nix-Paketordner              (enthalten default.nix)
#   - Skill-Ordner                 (enthalten SKILL.md)
#   - tests | scripts | references | templates
#   - alles unter .agents/ | .github/ | .git/
#
# Nutzung:  bash docs/agents/shared/scripts/folder_lint.sh [repo-root]
# Exit: 0 = sauber, 1 = Verstoß gefunden (für CI).
set -u

base="$(realpath "${1:-.}")"
allow='^(tests|scripts|references|templates|evals|audit|Batches|\.agents|\.claude|\.git|__pycache__)$'
hits=0

while IFS= read -r d; do
  [ "$d" = "$base" ] && continue
  bn="$(basename "$d")"

  [[ "$bn" =~ ^[0-9]{2}- ]] && continue
  [[ "$bn" =~ $allow ]] && continue
  # docs/audit/<jahr-monat>/ ist Pflichtstruktur (CONVENTIONS §4) und ein Archiv,
  # kein Spam. Der Ordnername ist das Datum, nicht "audit" - deshalb Pfad-Regel.
  [[ "$d" == "$base"/docs/audit/* ]] && continue
  # todo/done/<datum>/ ist abgeschlossene Arbeit, also Archivstruktur wie oben.
  # Auch hier ist der Ordnername das Datum, nicht "done" - Pfad-Regel, nicht Basename.
  # Die Aufgabenbaeume liegen nach dem Archivumzug unter docs/archive/todo/done/;
  # dort sind `input/` (chat.json) und `index/` (topics.json) je eine Pipeline-Datei.
  [[ "$d" == */todo/done/* ]] && continue
  # docs/gesetz/ ist der kanonische, maschinell gepruefte Gesetzeskern
  # (00-gesetz.md, 05-profil.md) und kein Spam-Ordner.
  [[ "$d" == "$base"/docs/gesetz ]] && continue
  # docs/concepts/ sammelt thematische Einzelkonzepte (bewusst kleine Ablage).
  [[ "$d" == "$base"/docs/concepts ]] && continue
  # scripting/{github,eval}/ ist die #248-Taxonomie nach Ausfuehrungsort
  # (scripting/README.md): github/ bleibt leer, bis CI-Skripte aus
  # .github/scripts/ umziehen (MANIFEST S001, eigenes Paket); eval/ hat
  # aktuell nur das extrahierte 189-medinix-cli.sh, der Rest ist im
  # MANIFEST als reference/in-nix gefuehrt. Pfad-Regel, kein Basename.
  [[ "$d" == "$base"/scripting/github || "$d" == "$base"/scripting/eval ]] && continue
  [[ "$d" == */.agents/* || "$d" == */.claude/* || "$d" == */.github/* || "$d" == */.git/* ]] && continue
  [ -f "$d/default.nix" ] && continue
  [ -f "$d/SKILL.md" ] && continue

  # Symlinks zaehlen als Inhalt: Batches/ besteht absichtlich aus Verweisen.
  n=$(find "$d" -maxdepth 1 \( -type f -o -type l \) ! -name '.gitkeep' 2>/dev/null | wc -l)
  sub=$(find "$d" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l)
  if [ "$n" -lt 3 ] && [ "$sub" -eq 0 ]; then
    rel="${d#"$base"/}"
    echo "::warning file=$rel::Ordner mit $n Datei(en) — Regel verlangt >= 3 (oder eine Ausnahme)."
    echo "  ⚠ $n Datei(en): $rel"
    hits=$((hits + 1))
  fi
done < <(find "$base" -type d ! -path '*/.git/*' ! -path '*__pycache__*' 2>/dev/null)

echo "folder-lint: $hits verdächtige(r) Ordner"
[ "$hits" -eq 0 ]

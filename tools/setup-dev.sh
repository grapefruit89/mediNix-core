#!/usr/bin/env bash
# tool: setup-dev
# role: utility
# entry: bash tools/setup-dev.sh
# ---
# id: "setup-dev"
# title: "Einmal-Einrichtung nach dem Clone (Hooks + Skills)"
# domain: 50
# folder: "scripts"
# status: active
# kind: tooling
# complexity: 1
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-0000
# ---
# tools/setup-dev.sh — was ein frischer Clone einmal braucht, idempotent.
#
#   bash tools/setup-dev.sh              # Hooks + Skills (beides)
#   bash tools/setup-dev.sh --hooks      # nur pre-push Hook
#   bash tools/setup-dev.sh --skills     # nur Projekt-Skills verlinken
#   bash tools/setup-dev.sh --dry-run    # zeigen, nichts schreiben
#
# Hooks:  .git/hooks/pre-push -> tools/verify.sh --secrets-only
# Skills: docs/agents/<kat>/<skill>/ wird nach
#         ${OPENCODE_SKILLS_DIR:-$HOME/.config/opencode/skills}/<skill> verlinkt.
#         Relative Ziele, damit derselbe Checkout auch unter Termux gueltig ist.
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
TARGET_DIR="${OPENCODE_SKILLS_DIR:-$HOME/.config/opencode/skills}"
POLICY="$REPO_ROOT/tools/gate-policy.json"

DO_HOOKS=0
DO_SKILLS=0
DRY_RUN=0

for arg in "$@"; do
  case "$arg" in
    --hooks) DO_HOOKS=1 ;;
    --skills) DO_SKILLS=1 ;;
    --dry-run) DRY_RUN=1 ;;
    -h | --help)
      sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "Unbekannte Option: $arg" >&2
      exit 2
      ;;
  esac
done

# Ohne Flag: beides.
if [ "$DO_HOOKS" -eq 0 ] && [ "$DO_SKILLS" -eq 0 ]; then
  DO_HOOKS=1
  DO_SKILLS=1
fi

install_hooks() {
  local hook="$REPO_ROOT/.git/hooks/pre-push"
  if [ ! -d "$REPO_ROOT/.git" ]; then
    echo "FEHLER: kein Git-Repo unter $REPO_ROOT" >&2
    return 1
  fi
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "  [dry-run] pre-push -> tools/verify.sh --secrets-only"
    return 0
  fi
  cat > "$hook" <<EOF
#!/usr/bin/env bash
set -euo pipefail
exec "$REPO_ROOT/tools/verify.sh" --secrets-only
EOF
  chmod +x "$hook"
  echo "  pre-push Hook -> tools/verify.sh --secrets-only"
}

# Ausschluesse kommen aus tools/gate-policy.json -> skills_exclude.
mapfile -t SKILL_EXCLUDES < <(
  python3 -B -c 'import json,sys; print("\n".join(json.load(open(sys.argv[1], encoding="utf-8")).get("skills_exclude", [])))' "$POLICY"
)

# excluded <name>: 0 = steht auf der Ausschlussliste.
excluded() {
  local e
  for e in "${SKILL_EXCLUDES[@]}"; do
    [ "$e" = "$1" ] && return 0
  done
  return 1
}

rel() { realpath --relative-to="$TARGET_DIR" -- "$1"; }

link_skills() {
  [ -d "$TARGET_DIR" ] || {
    echo "FEHLER: Zielordner fehlt: $TARGET_DIR" >&2
    return 1
  }
  local linked=0 unchanged=0 pruned=0 conflicts=0 off=0
  local link target name dir skill

  # 1) Verwaiste oder ausgeschlossene Symlinks entfernen.
  for link in "$TARGET_DIR"/*; do
    [ -L "$link" ] || continue
    target="$(readlink -f -- "$link" 2>/dev/null || true)"
    case "$target" in
      "$REPO_ROOT"/docs/agents/*)
        name="$(basename -- "$link")"
        if [ ! -f "$target/SKILL.md" ]; then
          echo "  raus (verwaist): $name"
          [ "$DRY_RUN" -eq 1 ] || rm -- "$link"
          pruned=$((pruned + 1))
        elif excluded "$name"; then
          echo "  raus (ausgeschlossen): $name"
          [ "$DRY_RUN" -eq 1 ] || rm -- "$link"
          pruned=$((pruned + 1))
        fi
        ;;
    esac
  done

  # 2) Alle Projekt-Skills verlinken.
  while IFS= read -r skill; do
    dir="$(dirname -- "$skill")"
    name="$(basename -- "$dir")"
    link="$TARGET_DIR/$name"
    if excluded "$name"; then
      off=$((off + 1))
      continue
    fi
    if [ -L "$link" ]; then
      if [ "$(readlink -f -- "$link")" = "$dir" ]; then
        unchanged=$((unchanged + 1))
        continue
      fi
      echo "  aktualisiert: $name"
      [ "$DRY_RUN" -eq 1 ] || ln -sfn -- "$(rel "$dir")" "$link"
      linked=$((linked + 1))
      continue
    fi
    if [ -e "$link" ]; then
      echo "  KONFLIKT (echter Ordner, NICHT ueberschrieben): $name"
      conflicts=$((conflicts + 1))
      continue
    fi
    echo "  verlinkt: $name"
    [ "$DRY_RUN" -eq 1 ] || ln -s -- "$(rel "$dir")" "$link"
    linked=$((linked + 1))
  done < <(find "$REPO_ROOT/docs/agents" -mindepth 3 -maxdepth 3 -name SKILL.md | sort)

  echo "  Skills: verlinkt $linked, unveraendert $unchanged, ausgeschlossen $off, aufgeraeumt $pruned, Konflikte $conflicts"
  [ "$conflicts" -eq 0 ] || return 2
}

rc=0
if [ "$DO_HOOKS" -eq 1 ]; then
  install_hooks || rc=1
fi
if [ "$DO_SKILLS" -eq 1 ]; then
  link_skills || rc=$?
fi
[ "$DRY_RUN" -eq 1 ] && echo "(dry-run: nichts geschrieben)"
exit "$rc"

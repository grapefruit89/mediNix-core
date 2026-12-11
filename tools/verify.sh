#!/usr/bin/env bash
# ---
# id: "verify"
# title: "Volle lokale Pruef-Leiter (CI-paritaetisch)"
# domain: 50
# folder: "scripts"
# status: active
# kind: tooling
# complexity: 2
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-0000
# ---
# tools/verify.sh — die EINE lokale Leiter, die vor jedem Commit gruen sein muss.
#
# Warum es dieses Skript gibt (L-048, zweimal passiert):
#   2026-11-04 war die CI zweimal rot, obwohl lokal "alles gruen" war. Ursache war
#   beide Male eine unvollstaendige lokale Leiter:
#     1. `nix flake check --no-build` baut die Check-Derivations NICHT. `check-nixfmt`
#        lief nie -> 14 unformatierte Dateien fielen erst in der CI auf.
#     2. `tools/gen_service_map.py --check` stand gar nicht in der Leiter.
#   Dieses Skript sammelt beides ein und ist die Referenz fuer "gruen".
#
# Fallstrick, der hier festgehalten ist:
#   `nix fmt -- --check` OHNE Dateiliste ist auf Determinate Nix 3.23.2 / Nix 2.35.3
#   wirkungslos: nixfmt bekommt keine Dateien, liest stdin und bricht mit Exit 1 aus
#   dem falschen Grund ab. Deshalb wird die Dateiliste explizit uebergeben — genau
#   wie `checks.nixfmt-check` in flake.nix es tut.
#
# Aufruf:  bash tools/verify.sh                 # volle Leiter, inkl. Builds (~5-10 min)
#          bash tools/verify.sh --fast          # nur Auswertung, OHNE Builds — NICHT
#                                               # commit-faehig, nur fuer Zwischenstaende
#          bash tools/verify.sh --secrets-only  # nur der Secret-Scan (pre-push, CI)
set -uo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$ROOT" || exit 1

FAST=0
SECRETS_ONLY=0
for arg in "$@"; do
  case "$arg" in
    --fast) FAST=1 ;;
    --secrets-only) SECRETS_ONLY=1 ;;
    *) echo "Unbekannte Option: $arg" >&2; exit 2 ;;
  esac
done

fail=0
pass=0
failed_names=()

run() {
  local name="$1"; shift
  local out rc
  out="$("$@" 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ]; then
    printf '  \033[32mOK\033[0m    %s\n' "$name"
    pass=$((pass + 1))
  else
    printf '  \033[31mROT\033[0m   %s\n' "$name"
    printf '%s\n' "$out" | tail -15 | sed 's/^/        /'
    fail=$((fail + 1))
    failed_names+=("$name")
  fi
}

# Secret-Scan (frueher tools/verify-no-secrets.sh): keine Schluessel im Git-Index.
check_secrets() {
  local rc=0
  if git rev-parse --git-dir >/dev/null 2>&1; then
    if git grep -E 'passwordHash\s*=\s*"\$[a-zA-Z0-9]|privateKey\s*=\s*"[A-Za-z0-9+/]{40,}="|BEGIN\s+(RSA|OPENSSH|EC|PRIVATE)\s+KEY' \
      -- ':!*.example' ':!docs/*' ':!Batches/*' ':!tools/verify.sh' 2>/dev/null; then
      echo "FAIL: Ungeschuetzte Secrets / Private Keys in getrackten Dateien gefunden!"
      rc=1
    fi
  fi
  local f
  for f in secrets.env wg-medinix.conf .sops.yaml id_ed25519 id_rsa; do
    if git ls-files --error-unmatch "$f" >/dev/null 2>&1; then
      echo "FAIL: $f ist getrackt (muss zwingend gitignored bleiben)!"
      rc=1
    fi
  done
  [ "$rc" -eq 0 ] && echo "OK: Keine Secrets im Git-Index gefunden."
  return "$rc"
}

if [ "$SECRETS_ONLY" -eq 1 ]; then
  check_secrets
  exit $?
fi

echo "== Stufe 1: Nix-Formalie ============================================="
# docs/archive/ (inkl. Batches/) sind historische Stände/Symlinks - sonst formatiert nixfmt dieselbe Datei zweimal.
# Git-ignorierte Dateien (z. B. examples/q958/local.nix) sind lokale
# Overrides und gehoeren nicht in die Repo-Gates: sie haben keinen Header,
# keine Versionshistorie und duerfen abweichen. `git check-ignore` filtert sie.
mapfile -t nixfiles < <(find . -name '*.nix' -not -path './.git/*' -not -path './docs/archive/*' -not -path './Batches/*' | sort | while IFS= read -r f; do git check-ignore -q -- "$f" || printf '%s\n' "$f"; done)
printf '  (%d .nix-Dateien)\n' "${#nixfiles[@]}"
run "nixfmt --check" nix fmt -- --check "${nixfiles[@]}"

echo "== Stufe 2: Flake ===================================================="
if [ "$FAST" -eq 1 ]; then
  echo "  WARNUNG: --fast ueberspringt die Builds. Das ist NICHT commit-faehig:"
  echo "           check-nixfmt, statix, deadnix und die VM-Tests laufen dann nicht."
  run "nix flake check --no-build" nix flake check --no-build
else
  run "nix flake check (mit Builds)" nix flake check --print-build-logs
fi

echo "== Stufe 3: Repo-Gates ==============================================="
CLI=(python3 -B tools/medinix-cli.py gate)
run "nixmeta_check"             "${CLI[@]}" nixmeta
run "check_dendritic"           "${CLI[@]}" dendritic
run "check_skills"              "${CLI[@]}" skills
run "check_tasks"               "${CLI[@]}" tasks
run "check_adrs"                "${CLI[@]}" adrs
run "medinix-meta check-docs"   "${CLI[@]}" docs
run "check-nixmap"              "${CLI[@]}" nixmap
run "check_manifest_edge"       "${CLI[@]}" manifest
run "check_sources"             "${CLI[@]}" sources
run "check_corridor"            "${CLI[@]}" corridor
run "check_nixos_anchors"       "${CLI[@]}" anchors
run "check_banned_technologies" "${CLI[@]}" banned
run "check_no_polling"          "${CLI[@]}" polling
run "check_systemd_security"    "${CLI[@]}" systemd
run "nixos_idiom_audit --p0"    "${CLI[@]}" idioms
run "check_ai_cockpit"          "${CLI[@]}" cockpit
run "check_markdown_links"      "${CLI[@]}" links
run "verify_no_secrets"         check_secrets

echo
if [ "$fail" -eq 0 ]; then
  printf '\033[32mLeiter gruen: %d Pruefungen.\033[0m\n' "$pass"
  [ "$FAST" -eq 1 ] && echo "ABER: --fast war aktiv — vor dem Commit ohne --fast wiederholen."
  exit 0
fi
printf '\033[31mLeiter ROT: %d von %d Pruefungen fehlgeschlagen.\033[0m\n' "$fail" "$((pass + fail))"
printf '  Gescheitert: %s\n' "${failed_names[*]}"
exit 1

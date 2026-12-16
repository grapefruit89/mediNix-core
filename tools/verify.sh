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
# Aufruf:  bash tools/verify.sh                 # Standard: Format + Eval + Gates (~5-8 s)
#          bash tools/verify.sh --full          # kompletter `nix flake check` MIT Builds/VM-Tests
#                                               # (~5-10 min; nur bei Paket-/Flake-Aenderungen
#                                               # oder auf Zuruf)
#          bash tools/verify.sh --secrets-only  # nur der Secret-Scan (pre-push, CI)
#
# Warum der Standard NICHT `nix flake check --no-build` ruft: dieser Befehl
# evaluiert ALLE Checks (ueber 40 NixOS-Konfigurationen, negative Assertion-
# Fixtures, Beispiele). Auf einem 8-Kern-Rechner sind das kalt ~25 s — fuer
# eine Leiter, die vor jedem Commit laeuft, zu teuer. Der Standard evaluiert
# stattdessen die zwei repraesentativen Toplevel:
#   * checks.mediNix-stack-eval    — alle Dienste, Ports, Manifest, Units
#   * checks.mediNix-example-server / -player — anonyme Rollen-Integration
# Das faengt Modul-, Options- und Assertion-Fehler kalt in ~6 s. Die uebrigen
# Checks (negative Fixtures, einfache Beispiele, statix/deadnix-Derivations)
# laufen mit --full und in der CI.
set -uo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$ROOT" || exit 1

FULL=0
SECRETS_ONLY=0
for arg in "$@"; do
  case "$arg" in
    --full) FULL=1 ;;
    --fast) FULL=0 ;;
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

# Kein C/C++-Upstream-Quellcode, Header oder CMakeLists.txt im Repo (2026-12-14).
check_no_c_sources() {
  local hits
  hits="$(find 5-medinix-core -maxdepth 4 \( -name '*.c' -o -name '*.cpp' -o -name '*.h' -o -name '*.hpp' -o -name 'CMakeLists.txt' \) -print 2>/dev/null)"
  if [ -n "$hits" ]; then
    echo "FAIL: C/C++-Quellcode, Header oder CMakeLists.txt in 5-medinix-core gefunden:"
    printf '%s\n' "$hits"
    return 1
  fi
  echo "OK: Keine C/C++-Quellen, Header oder CMakeLists.txt in 5-medinix-core."
}

# Gesetz-Gate (ersetzt NIXMETA-v3-Header-Gate):
# Pflicht: Selbsttest, Ratschen und pruefer.py A0/A3/A4/A5/A9 ohne Findings und nicht ROT.
# Informativ (nicht blockierend): spaetere Migrationsphasen A1/A2/A6/A8/A11.
check_gesetz() {
  local rc=0 json
  echo "-- tools/gesetz/test_pruefer.py"
  PYTHONDONTWRITEBYTECODE=1 python3 tools/gesetz/test_pruefer.py || rc=1
  echo "-- tools/gesetz/ratschen.py"
  PYTHONDONTWRITEBYTECODE=1 python3 tools/gesetz/ratschen.py || rc=1
  echo "-- tools/gesetz/pruefer.py --bestand 5-medinix-core --json"
  json="$(PYTHONDONTWRITEBYTECODE=1 python3 tools/gesetz/pruefer.py --bestand 5-medinix-core --json 2>&1)" || true
  printf '%s' "$json" | PYTHONDONTWRITEBYTECODE=1 python3 -c '
import json, sys
raw = sys.stdin.read()
try:
    r = json.loads(raw)
except Exception as e:
    print(f"FAIL: pruefer.py lieferte kein gueltiges JSON: {e}")
    sys.exit(1)
arts = r.get("artikel", [])
if isinstance(arts, dict):
    arts = list(arts.values())
def norm(x):
    s = str(x).strip().upper()
    return s if s.startswith("A") else "A" + s
by = {norm(a.get("id")): a for a in arts}
req = ["A0", "A3", "A4", "A5", "A9"]
bad = 0
for aid in req:
    a = by.get(aid)
    if a is None:
        print(f"FAIL {aid}: Artikel fehlt im Pruefbericht")
        bad = 1
        continue
    st = a.get("status")
    f = a.get("findings") or []
    n = len(f) if isinstance(f, list) else 1
    print(f"PFLICHT {aid}: status={st} findings={n}")
    if st == "ROT" or n > 0:
        bad = 1
for aid in sorted(by):
    if aid in req:
        continue
    a = by[aid]
    f = a.get("findings") or []
    n = len(f) if isinstance(f, list) else 1
    st_info = a.get("status")
    print(f"INFO    {aid}: status={st_info} findings={n} (nicht blockierend)")
sys.exit(1 if bad else 0)
' || rc=1
  return "$rc"
}

if [ "$SECRETS_ONLY" -eq 1 ]; then
  check_secrets
  exit $?
fi

echo "== Stufe 1: Nix-Formalie ============================================="
# docs/archive/ (inkl. Batches/) sind historische Stände/Symlinks - sonst formatiert nixfmt dieselbe Datei zweimal.
# Git-ignorierte lokale Host-Dateien sind lokale
# Overrides und gehoeren nicht in die Repo-Gates: sie haben keinen Header,
# keine Versionshistorie und duerfen abweichen. `git check-ignore` filtert sie.
mapfile -t nixfiles < <(find . -name '*.nix' -not -path './.git/*' -not -path './docs/archive/*' -not -path './Batches/*' -not -path './tools/gesetz/*' | sort | while IFS= read -r f; do git check-ignore -q -- "$f" || printf '%s\n' "$f"; done)
printf '  (%d .nix-Dateien)\n' "${#nixfiles[@]}"
run "nixfmt --check" nix fmt -- --check "${nixfiles[@]}"

echo "== Stufe 2: Flake ===================================================="

# Zwei repraesentative Toplevel statt aller Checks (siehe Kopf). `drvPath`
# erzwingt die vollstaendige Auswertung inklusive aller Assertions.
eval_representative() {
  local attr rc=0
  for attr in mediNix-stack-eval mediNix-example-server mediNix-example-player mediNix-zero-side-effects; do
    if ! nix eval --raw ".#checks.x86_64-linux.$attr.drvPath" >/dev/null 2>&1; then
      echo "Eval fehlgeschlagen: checks.$attr"
      nix eval --raw ".#checks.x86_64-linux.$attr.drvPath" 2>&1 | tail -12
      rc=1
    fi
  done
  return "$rc"
}

if [ "$FULL" -eq 1 ]; then
  run "nix flake check (mit Builds)" nix flake check --print-build-logs
else
  echo "  (schnell: stack + server/player; alle Checks/Builds nur mit --full)"
  run "flake-eval (stack + server + player)" eval_representative
fi

echo "== Stufe 3: Repo-Gates ==============================================="
CLI=(python3 -B tools/medinix-cli.py gate)
run "gesetz"             check_gesetz
run "dendritic"           "${CLI[@]}" dendritic
run "skills"              "${CLI[@]}" skills
run "tasks"               "${CLI[@]}" tasks
run "adrs"                "${CLI[@]}" adrs
run "meta check-docs"           "${CLI[@]}" docs
run "nixmap"              "${CLI[@]}" nixmap
run "manifest"       "${CLI[@]}" manifest
run "sources"             "${CLI[@]}" sources
run "corridor"            "${CLI[@]}" corridor
run "anchors"       "${CLI[@]}" anchors
run "banned" "${CLI[@]}" banned
run "no-c-sources" check_no_c_sources
run "polling"          "${CLI[@]}" polling
run "systemd"    "${CLI[@]}" systemd
run "idioms --p0"    "${CLI[@]}" idioms
run "cockpit"          "${CLI[@]}" cockpit
run "links"      "${CLI[@]}" links
run "secrets"         check_secrets

echo
if [ "$fail" -eq 0 ]; then
  printf '\033[32mLeiter gruen: %d Pruefungen.\033[0m\n' "$pass"
  [ "$FULL" -eq 0 ] && echo "Hinweis: ohne --full (keine Paket-/VM-Builds). Bei flake-/Paket-Aenderungen: bash tools/verify.sh --full"
  exit 0
fi
printf '\033[31mLeiter ROT: %d von %d Pruefungen fehlgeschlagen.\033[0m\n' "$fail" "$((pass + fail))"
printf '  Gescheitert: %s\n' "${failed_names[*]}"
exit 1

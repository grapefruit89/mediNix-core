#!/usr/bin/env bash
# tool: verify
# role: gate
# entry: bash tools/verify.sh
# shellcheck disable=SC2329  # Check-Funktionen werden indirekt ueber run "<name>" <fn> aufgerufen.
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
# Aufruf:  bash tools/verify.sh                 # Standard: --fast (Format + Gates, ~1-2 s)
#          bash tools/verify.sh --fast          # nur schnelle Gates (parallel, keine NixOS-Eval)
#          bash tools/verify.sh --eval          # --fast + Kern-Target mediNix-stack-eval
#          bash tools/verify.sh --full          # alle Repo-Gates + Flake-Checks (no-build;
#                                               #   Paket-/VM-Builds: nix flake check)
#          bash tools/verify.sh --secrets-only  # nur der Secret-Scan (pre-push, CI)
#          bash tools/verify.sh --secrets-history  # zusaetzlich gesamte Git-Historie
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

MODE="fast"
SECRETS_ONLY=0
SECRETS_HISTORY=0
for arg in "$@"; do
  case "$arg" in
    --full) MODE="full" ;;
    --fast) MODE="fast" ;;
    --eval) MODE="eval" ;;
    --secrets-only) SECRETS_ONLY=1 ;;
    --secrets-history) SECRETS_ONLY=1; SECRETS_HISTORY=1 ;;
    *) echo "Unbekannte Option: $arg" >&2; exit 2 ;;
  esac
done

fail=0
pass=0
failed_names=()
JOB_NAMES=()
RUN_TMP="$(mktemp -d)" || exit 1
trap 'rm -rf -- "$RUN_TMP"' EXIT

# Serialer Einzellauf (Altbestand; nur noch fuer Einzelpruefungen ausserhalb der Leiter).
run_serial() {
  local name="$1"; shift
  local out rc
  out="$("$@" 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ]; then
    printf '  \033[32mOK\033[0m    %s\n' "$name"
    if printf '%s\n' "$out" | grep -q '^ORANGE:'; then
      while IFS= read -r line; do
        printf '        \033[38;5;208m%s\033[0m\n' "${line#ORANGE: }"
      done < <(printf '%s\n' "$out" | grep '^ORANGE:')
    fi
    pass=$((pass + 1))
  else
    printf '  \033[31mROT\033[0m   %s\n' "$name"
    printf '%s\n' "$out" | tail -15 | sed 's/^/        /'
    fail=$((fail + 1))
    failed_names+=("$name")
  fi
}

# Paralleler Job: laeuft im Hintergrund, Ausgabe/Exit-Code in RUN_TMP.
run() {
  local name="$1"; shift
  local idx=${#JOB_NAMES[@]}
  JOB_NAMES+=("$name")
  (
    local out rc
    out="$("$@" 2>&1)"; rc=$?
    printf '%s\n' "$out" > "$RUN_TMP/$idx.out"
    printf '%s' "$rc" > "$RUN_TMP/$idx.rc"
  ) &
}

collect_jobs() {
  wait
  local i name out rc
  for i in "${!JOB_NAMES[@]}"; do
    name="${JOB_NAMES[$i]}"
    rc=1
    [ -f "$RUN_TMP/$i.rc" ] && rc="$(cat "$RUN_TMP/$i.rc")"
    if [ "$rc" -eq 0 ]; then
      printf '  \033[32mOK\033[0m    %s\n' "$name"
      if [ -f "$RUN_TMP/$i.out" ] && grep -q '^AUDIT-WARNUNG:' "$RUN_TMP/$i.out"; then
        grep '^AUDIT-WARNUNG:' "$RUN_TMP/$i.out" | sed 's/^/        /'
      fi
      if [ -f "$RUN_TMP/$i.out" ] && grep -q '^ORANGE:' "$RUN_TMP/$i.out"; then
        while IFS= read -r line; do
          printf '        \033[38;5;208m%s\033[0m\n' "${line#ORANGE: }"
        done < <(grep '^ORANGE:' "$RUN_TMP/$i.out")
      fi
      pass=$((pass + 1))
    else
      printf '  \033[31mROT\033[0m   %s\n' "$name"
      [ -f "$RUN_TMP/$i.out" ] && tail -15 "$RUN_TMP/$i.out" | sed 's/^/        /'
      fail=$((fail + 1))
      failed_names+=("$name")
    fi
  done
  JOB_NAMES=()
}

finish() {
  echo
  if [ "$fail" -eq 0 ]; then
    printf '\033[32mLeiter gruen: %d Pruefungen.\033[0m\n' "$pass"
    exit 0
  fi
  printf '\033[31mLeiter ROT: %d von %d Pruefungen fehlgeschlagen.\033[0m\n' "$fail" "$((pass + fail))"
  printf '  Gescheitert: %s\n' "${failed_names[*]}"
  exit 1
}

# Secret-Scan (frueher tools/verify-no-secrets.sh): keine Schluessel im Git-Index,
# zusaetzlich gitleaks (Arbeitsbaum; mit --secrets-history die Git-Historie).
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
  local gl report mode
  if gl="$(resolve_lint_bin gitleaks)"; then
    mode="dir"
    [ "$SECRETS_HISTORY" -eq 1 ] && mode="git"
    report="$(mktemp)" || return 1
    if ! "$gl" "$mode" . --config .gitleaks.toml --no-banner --redact --exit-code 1 \
      --report-format json --report-path "$report" >/dev/null 2>&1; then
      echo "FAIL: gitleaks fand Secrets (${mode}; Werte redigiert):"
      python3 - "$report" <<'PY'
import json, sys
try:
    findings = json.load(open(sys.argv[1]))
except Exception:
    findings = []
for x in findings[:40]:
    commit = f" @{(x.get('Commit') or '')[:8]}" if x.get('Commit') else ""
    print(f"  {x.get('RuleID')} {x.get('File')}:{x.get('StartLine')}{commit}")
if len(findings) > 40:
    print(f"  ... {len(findings) - 40} weitere")
PY
      rc=1
    else
      echo "OK: gitleaks ${mode} sauber (.gitleaks.toml)."
    fi
    rm -f -- "$report"
  else
    echo "HINWEIS: gitleaks nicht verfuegbar (nur Basis-Regex-Scan aktiv)."
  fi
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

check_loss_guard() {
  PYTHONDONTWRITEBYTECODE=1 python3 tools/checks/loss_guard.py
}

check_wan_policy() {
  PYTHONDONTWRITEBYTECODE=1 python3 -B tools/checks/wan_policy.py --self-test
}

check_mkforce_inventory() {
  PYTHONDONTWRITEBYTECODE=1 python3 -B tools/checks/mkforce_inventory.py
}

check_caddy_headers() {
  PYTHONDONTWRITEBYTECODE=1 python3 -B tools/checks/caddy_headers.py
}

check_bearer_token() {
  # set -u pipefail without -e: a red gate must not be overwritten by the
  # test run's exit code (review #258).
  PYTHONDONTWRITEBYTECODE=1 python3 -B tools/checks/bearer_token_gate.py || return 1
  PYTHONDONTWRITEBYTECODE=1 python3 -B tools/tests/test_bearer_token_gate.py
}

check_systemd_hygiene() {
  PYTHONDONTWRITEBYTECODE=1 python3 tools/checks/systemd_hygiene.py --strict
}

check_gesetz_fast() {
  local json rc=0
  PYTHONDONTWRITEBYTECODE=1 python3 -B tools/gesetz/test_sektionen.py || rc=1
  PYTHONDONTWRITEBYTECODE=1 python3 -B tools/gesetz/sektionen.py --check --links || rc=1
  json="$(PYTHONDONTWRITEBYTECODE=1 python3 tools/gesetz/pruefer.py --bestand 5-medinix-core --json 2>&1)" || true
  printf '%s' "$json" | PYTHONDONTWRITEBYTECODE=1 python3 -c '
import json, pathlib, sys
raw = sys.stdin.read()
try:
    r = json.loads(raw)
except Exception as e:
    print(f"FAIL: pruefer.py lieferte kein gueltiges JSON: {e}")
    sys.exit(1)
try:
    baseline = set(json.loads(pathlib.Path("tools/gate-policy.json").read_text()).get("sections_baseline") or [])
except Exception:
    baseline = set()
arts = r.get("artikel", [])
if isinstance(arts, dict):
    arts = list(arts.values())
def norm(x):
    s = str(x).strip().upper()
    return s if s.startswith("A") else "A" + s
by = {norm(a.get("id")): a for a in arts}
req = ["A0", "A3", "A4", "A5", "A8", "A9"]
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
    if aid in ("A8", "A9"):
        offen = [x for x in f if x.get("file") not in baseline] if isinstance(f, list) else []
        print(f"PFLICHT {aid}: status={st} findings={n} ausserhalb_baseline={len(offen)}")
        if offen:
            bad = 1
        continue
    print(f"PFLICHT {aid}: status={st} findings={n}")
    if st == "ROT" or n > 0:
        bad = 1
sys.exit(1 if bad else 0)
' || rc=1
  return "$rc"
}

check_security_fast() {
  local rc=0
  PYTHONDONTWRITEBYTECODE=1 python3 -B tools/medinix-cli.py gate banned corridor polling systemd || rc=1
  check_secrets || rc=1
  return "$rc"
}

check_host_hygiene() {
  local rc=0 nix_results
  PYTHONDONTWRITEBYTECODE=1 python3 -B tools/checks/security.py hygiene || rc=1
  if ! PYTHONDONTWRITEBYTECODE=1 python3 -B tools/checks/security.py hygiene \
    --fixture tools/tests/fixtures/host-hygiene/comment-leak.txt \
    --as 5-medinix-core/52-security/526-zonen.nix >/dev/null 2>&1; then
    :
  else
    echo "FAIL: Negativ-Fixture comment-leak wurde nicht als Verstoss erkannt."
    rc=1
  fi
  if PYTHONDONTWRITEBYTECODE=1 python3 -B tools/checks/security.py hygiene \
    --fixture tools/tests/fixtures/host-hygiene/allowed-placeholders.txt \
    --as 5-medinix-core/52-security/526-zonen.nix >/dev/null 2>&1; then
    :
  else
    echo "FAIL: Positiv-Fixture allowed-placeholders wurde faelschlich abgelehnt."
    rc=1
  fi
  if command -v nix >/dev/null 2>&1; then
    nix_results="$(mktemp)"
    if ! nix eval --json -f tools/tests/host-hygiene-nix-results.nix > "$nix_results"; then
      rm -f -- "$nix_results"
      echo "FAIL: Nix-Auswertung der host-hygiene-Testfaelle fehlgeschlagen."
      return 1
    fi
    PYTHONDONTWRITEBYTECODE=1 python3 -B tools/checks/security.py hygiene \
      --cases tools/tests/host-hygiene-cases.json --nix-results "$nix_results" || rc=1
    rm -f -- "$nix_results"
  else
    PYTHONDONTWRITEBYTECODE=1 python3 -B tools/checks/security.py hygiene \
      --cases tools/tests/host-hygiene-cases.json || rc=1
  fi
  return "$rc"
}

check_version_ratchet() {
  PYTHONDONTWRITEBYTECODE=1 python3 -B tools/checks/version_ratchet.py || return 1
  PYTHONDONTWRITEBYTECODE=1 python3 -B tools/tests/test_version_ratchet.py
}

check_programm_versionen() {
  PYTHONDONTWRITEBYTECODE=1 python3 -B tools/checks/programm_register.py --check || return 1
  PYTHONDONTWRITEBYTECODE=1 python3 -B tools/checks/version_watch.py --check || return 1
  PYTHONDONTWRITEBYTECODE=1 python3 -B tools/checks/programm_index.py --check || return 1
  PYTHONDONTWRITEBYTECODE=1 python3 -B tools/tests/test_version_watch.py || return 1
  PYTHONDONTWRITEBYTECODE=1 python3 -B tools/tests/test_programm_index.py
}

check_banned_ratchet_tests() {
  local nix_results rc
  if command -v nix >/dev/null 2>&1; then
    nix_results="$(mktemp)"
    if ! nix eval --json -f tools/tests/banned-ratchet-nix-results.nix > "$nix_results"; then
      rm -f -- "$nix_results"
      echo "FAIL: Nix-Auswertung der banned-ratchet-Testfaelle fehlgeschlagen."
      return 1
    fi
    PYTHONDONTWRITEBYTECODE=1 python3 -B tools/tests/test_banned_ratchet.py --nix-results "$nix_results"
    rc=$?
    rm -f -- "$nix_results"
    return "$rc"
  fi
  PYTHONDONTWRITEBYTECODE=1 python3 -B tools/tests/test_banned_ratchet.py
}

collect_changed_nix() {
  {
    git diff --name-only --diff-filter=ACMR HEAD -- '*.nix' 2>/dev/null
    git ls-files --others --exclude-standard -- '*.nix' 2>/dev/null
  } | sort -u | while IFS= read -r f; do
    [ -n "$f" ] || continue
    case "$f" in
      tools/gesetz/*|docs/archive/*|Batches/*) continue ;;
    esac
    [ -f "$f" ] || continue
    if git rev-parse --git-dir >/dev/null 2>&1 && git check-ignore -q -- "$f"; then
      continue
    fi
    printf '%s\n' "$f"
  done
}

check_nixfmt_changed() {
  local files=()
  mapfile -t files < <(collect_changed_nix)
  if [ "${#files[@]}" -eq 0 ]; then
    echo "OK (0 geaenderte .nix)"
    return 0
  fi
  echo "${#files[@]} geaenderte .nix-Dateien"
  if command -v nixfmt >/dev/null 2>&1; then
    nixfmt --check "${files[@]}"
  else
    nix fmt -- --check "${files[@]}"
  fi
}

check_nix_parse_changed() {
  local files=() f rc=0
  mapfile -t files < <(collect_changed_nix)
  if [ "${#files[@]}" -eq 0 ]; then
    echo "OK (0 geaenderte .nix)"
    return 0
  fi
  for f in "${files[@]}"; do
    if ! nix-instantiate --parse "$f" >/dev/null; then
      echo "Parse-Fehler: $f"
      rc=1
    fi
  done
  [ "$rc" -eq 0 ] && echo "OK (${#files[@]} .nix geparst)"
  return "$rc"
}

check_nixfmt_full() {
  local files=()
  mapfile -t files < <(find . -name '*.nix' -not -path './.git/*' -not -path './docs/archive/*' -not -path './Batches/*' -not -path './tools/gesetz/*' | sort | while IFS= read -r f; do git check-ignore -q -- "$f" || printf '%s\n' "$f"; done)
  echo "${#files[@]} .nix-Dateien"
  if command -v nixfmt >/dev/null 2>&1; then
    nixfmt --check "${files[@]}"
  else
    nix fmt -- --check "${files[@]}"
  fi
}

check_structure_ratchet() {
  PYTHONDONTWRITEBYTECODE=1 python3 tools/checks/structure_ratchet.py check
}

check_repo_hygiene() {
  PYTHONDONTWRITEBYTECODE=1 python3 -B tools/checks/repo_hygiene.py || return 1
  PYTHONDONTWRITEBYTECODE=1 python3 -B tools/tests/test_repo_hygiene.py
}

eval_stack_eval() {
  nix eval --raw ".#checks.x86_64-linux.mediNix-stack-eval.drvPath" >/dev/null
}

check_flake_all() {
  if command -v nix-eval-jobs >/dev/null 2>&1; then
    nix-eval-jobs --workers "$(nproc)" --gc-roots-dir /tmp/medinix-eval-gc --flake .#checks.x86_64-linux
  else
    echo "HINWEIS: nix-eval-jobs nicht im PATH, Fallback auf nix flake check --no-build"
    nix flake check --no-build
  fi
}

# Gesetz-Gate (ersetzt NIXMETA-v3-Header-Gate):
# Pflicht: Selbsttest, Ratschen, Sektionsindex und pruefer.py A0/A3/A4/A5/A8/A9
# (A8/A9 mit schrumpfender sections_baseline in tools/gate-policy.json).
# Informativ (nicht blockierend): spaetere Migrationsphasen A1/A2/A6/A11.
check_gesetz() {
  local rc=0 json
  echo "-- tools/gesetz/test_pruefer.py"
  PYTHONDONTWRITEBYTECODE=1 python3 tools/gesetz/test_pruefer.py || rc=1
  echo "-- tools/gesetz/test_sektionen.py"
  PYTHONDONTWRITEBYTECODE=1 python3 tools/gesetz/test_sektionen.py || rc=1
  echo "-- tools/gesetz/sektionen.py --check --links"
  PYTHONDONTWRITEBYTECODE=1 python3 tools/gesetz/sektionen.py --check --links || rc=1
  echo "-- tools/gesetz/ratschen.py"
  PYTHONDONTWRITEBYTECODE=1 python3 tools/gesetz/ratschen.py || rc=1
  echo "-- tools/gesetz/pruefer.py --bestand 5-medinix-core --json"
  json="$(PYTHONDONTWRITEBYTECODE=1 python3 tools/gesetz/pruefer.py --bestand 5-medinix-core --json 2>&1)" || true
  printf '%s' "$json" | PYTHONDONTWRITEBYTECODE=1 python3 -c '
import json, pathlib, sys
raw = sys.stdin.read()
try:
    r = json.loads(raw)
except Exception as e:
    print(f"FAIL: pruefer.py lieferte kein gueltiges JSON: {e}")
    sys.exit(1)
try:
    baseline = set(json.loads(pathlib.Path("tools/gate-policy.json").read_text()).get("sections_baseline") or [])
except Exception:
    baseline = set()
arts = r.get("artikel", [])
if isinstance(arts, dict):
    arts = list(arts.values())
def norm(x):
    s = str(x).strip().upper()
    return s if s.startswith("A") else "A" + s
by = {norm(a.get("id")): a for a in arts}
req = ["A0", "A3", "A4", "A5", "A8", "A9"]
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
    if aid in ("A8", "A9"):
        offen = [x for x in f if x.get("file") not in baseline] if isinstance(f, list) else []
        print(f"PFLICHT {aid}: status={st} findings={n} ausserhalb_baseline={len(offen)}")
        if offen:
            bad = 1
        continue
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

resolve_lint_bin() {
  local name="$1" key cache bin out
  if command -v "$name" >/dev/null 2>&1; then
    command -v "$name"
    return 0
  fi
  key="$(sha256sum flake.lock 2>/dev/null | cut -c1-16)"
  [ -n "$key" ] || key="nohash"
  cache="${XDG_CACHE_HOME:-$HOME/.cache}/medinix-verify-bins/$key"
  bin="$cache/$name"
  if [ ! -x "$bin" ]; then
    mkdir -p "$cache" || return 1
    out="$(nix build --no-link --print-out-paths --extra-experimental-features "nix-command flakes" --inputs-from "path:$ROOT" "nixpkgs#$name" 2>/dev/null)" || return 1
    out="$(printf '%s\n' "$out" | tail -1)"
    [ -x "$out/bin/$name" ] || return 1
    ln -sfn "$out/bin/$name" "$bin" || return 1
  fi
  printf '%s\n' "$bin"
  return 0
}

if [ "$SECRETS_ONLY" -eq 1 ]; then
  check_secrets
  exit $?
fi

check_statix() {
  local bin out rc hits
  if ! bin="$(resolve_lint_bin statix)"; then
    echo "HINWEIS: statix nicht verfuegbar (Audit uebersprungen)."
    return 0
  fi
  out="$("$bin" check 5-medinix-core 2>&1)"; rc=$?
  hits="$(printf '%s\n' "$out" | grep -cE '^\[W[0-9]+\]|^Warning:' || true)"
  if [ "$hits" -eq 0 ]; then
    hits="$(printf '%s\n' "$out" | sed -n 's/.*Found \([0-9][0-9]*\) issues.*/\1/p' | tail -1)"
    [ -n "$hits" ] || hits="0"
  fi
  if [ "$rc" -ne 0 ] || [ "$hits" -gt 0 ]; then
    echo "FAIL: statix meldet ${hits} Treffer in 5-medinix-core/ (rc=$rc)."
    printf '%s\n' "$out" | head -20 | sed 's/^/  /'
    return 1
  fi
  echo "OK: statix 0 Treffer in 5-medinix-core/."
  return 0
}

check_deadnix() {
  local bin out rc hits
  if ! bin="$(resolve_lint_bin deadnix)"; then
    echo "HINWEIS: deadnix nicht verfuegbar (Audit uebersprungen)."
    return 0
  fi
  out="$("$bin" --fail 5-medinix-core 2>&1)"; rc=$?
  hits="$(printf '%s\n' "$out" | grep -cE ':[0-9]+:[0-9]+' || true)"
  if [ "$rc" -ne 0 ] || [ "$hits" -gt 0 ]; then
    echo "FAIL: deadnix meldet ${hits} Treffer in 5-medinix-core/ (rc=$rc)."
    printf '%s\n' "$out" | head -20 | sed 's/^/  /'
    return 1
  fi
  echo "OK: deadnix 0 Treffer in 5-medinix-core/."
  return 0
}

check_ruff() {
  local bin out rc hits diag
  if ! bin="$(resolve_lint_bin ruff)"; then
    echo "HINWEIS: ruff nicht verfuegbar (Audit uebersprungen)."
    return 0
  fi
  out="$("$bin" check tools/ packages/hostctl/ 2>&1)"; rc=$?
  diag="$(printf '%s\n' "$out" | grep -E '^[^:]+:[0-9]+:[0-9]+:' || true)"
  hits="$(printf '%s\n' "$diag" | grep -c . || true)"
  if [ "$hits" -eq 0 ]; then
    hits="$(printf '%s\n' "$out" | sed -n 's/.*Found \([0-9][0-9]*\) error.*/\1/p' | tail -1)"
    [ -n "$hits" ] || hits="0"
  fi
  if [ "$rc" -ne 0 ] || [ "$hits" -gt 0 ]; then
    echo "FAIL: ruff meldet ${hits} Treffer in tools/ packages/hostctl/ (rc=$rc)."
    printf '%s\n' "$out" | head -20 | sed 's/^/  /'
    return 1
  fi
  echo "OK: ruff 0 Treffer in tools/ packages/hostctl/."
  return 0
}

check_shellcheck() {
  local bin out rc hits diag files=()
  if ! bin="$(resolve_lint_bin shellcheck)"; then
    echo "HINWEIS: shellcheck nicht verfuegbar (Audit uebersprungen)."
    return 0
  fi
  shopt -s nullglob
  files=(tools/*.sh tools/gesetz/*.sh)
  shopt -u nullglob
  if [ "${#files[@]}" -eq 0 ]; then
    echo "OK: shellcheck 0 Treffer (0 Dateien)."
    return 0
  fi
  out="$("$bin" "${files[@]}" 2>&1)"; rc=$?
  diag="$(printf '%s\n' "$out" | grep -E '^In .* line [0-9]+:' || true)"
  hits="$(printf '%s\n' "$diag" | grep -c . || true)"
  if [ "$rc" -ne 0 ] || [ "$hits" -gt 0 ]; then
    echo "FAIL: shellcheck meldet ${hits} Treffer in tools/*.sh tools/gesetz/*.sh (rc=$rc)."
    if [ -n "$diag" ]; then
      printf '%s\n' "$diag" | head -20 | sed 's/^/  /'
    else
      printf '%s\n' "$out" | head -20 | sed 's/^/  /'
    fi
    return 1
  fi
  echo "OK: shellcheck 0 Treffer in tools/*.sh tools/gesetz/*.sh."
  return 0
}

check_systemd_security() {
  PYTHONDONTWRITEBYTECODE=1 python3 tools/checks/systemd_security.py check
}

check_systemd_verify() {
  PYTHONDONTWRITEBYTECODE=1 python3 tools/checks/systemd_security.py verify --strict
}

check_karte() {
  PYTHONDONTWRITEBYTECODE=1 python3 tools/gesetz/karte.py --check
}

check_scratchboard() {
  local f="$ROOT/SCRATCHBOARD.md"
  local heading sb_line tasks_line road_line
  if [ ! -f "$f" ]; then
    echo "SCRATCHBOARD.md fehlt im Repository-Root"
    return 1
  fi
  for heading in "Projektziel" "Aktueller Zustand" "Offene Arbeiten" "Sicherheit" "Entscheidungen und Grenzen" "Dokumentationsnavigation" "Pflegevertrag"; do
    if ! grep -Eq "^## .*${heading}" "$f"; then
      echo "SCRATCHBOARD.md: Abschnitt fehlt: ${heading}"
      return 1
    fi
  done
  if ! grep -q 'SCRATCHBOARD\.md' "$ROOT/AGENTS.md"; then
    echo "AGENTS.md verweist nicht auf SCRATCHBOARD.md"
    return 1
  fi
  sb_line="$(grep -n 'SCRATCHBOARD\.md' "$ROOT/AGENTS.md" | head -n1 | cut -d: -f1)"
  tasks_line="$(grep -n 'tasks\.json' "$ROOT/AGENTS.md" | head -n1 | cut -d: -f1)"
  road_line="$(grep -n 'ROADMAP\.md' "$ROOT/AGENTS.md" | head -n1 | cut -d: -f1)"
  if [ -n "$tasks_line" ] && { [ -z "$sb_line" ] || [ "$sb_line" -gt "$tasks_line" ]; }; then
    echo "AGENTS.md: SCRATCHBOARD.md muss vor tasks.json stehen"
    return 1
  fi
  if [ -n "$road_line" ] && { [ -z "$sb_line" ] || [ "$sb_line" -gt "$road_line" ]; }; then
    echo "AGENTS.md: SCRATCHBOARD.md muss vor ROADMAP.md stehen"
    return 1
  fi
  return 0
}

check_network_contract() {
  bash tools/tests/wlan-recovery-contract.sh
}

run_fast_stage() {
  echo "== Stufe 1: Fast-Gates (parallel) ==========================="
  run "loss_guard" check_loss_guard
  run "wan_policy" check_wan_policy
  run "map_counts" python3 -B tools/checks/map_counts.py
  run "landkarte" python3 -B tools/checks/landkarte.py --check
  run "network_fetch_gate" python3 -B tools/checks/network_fetch_gate.py
  run "workflow_policy" python3 -B tools/tests/test_workflow_policy.py
  run "ci_heavy_legs" python3 -B tools/tests/test_ci_heavy_legs.py
  run "eval_budget" python3 -B tools/tests/test_eval_budget.py
  run "determinism_gate" python3 -B tools/tests/test_determinism_gate.py
  run "rest182_gates" python3 -B tools/tests/test_rest182_gates.py
  run "agent_guard" python3 -B tools/tests/test_agent_guard.py
  run "docs_spiderweb" python3 -B tools/tests/test_docs_spiderweb.py
  run "registry_ssot" python3 -B tools/checks/registry_ssot.py --check
  run "bundle1_meta" python3 -B tools/tests/test_bundle1_meta.py
  run "mkforce_inventory" check_mkforce_inventory
  run "caddy_headers" check_caddy_headers
  run "bearer_token" check_bearer_token
  run "ingress_hardening" python3 -B tools/tests/test_ingress_hardening.py
  run "ingress_reste" python3 -B tools/tests/test_ingress_reste.py
run "vpn_killswitch" python3 -B tools/tests/test_vpn_killswitch.py
  run "verfassung_gate" python3 -B tools/tests/test_verfassung_gate.py
  run "vorrang_matrix" python3 -B tools/checks/vorrang_matrix.py
  run "cve_policy" python3 -B tools/checks/cve_policy.py
  run "bind_guard_probe" python3 -B tools/checks/bind_guard_probe.py
  run "impermanence_policy" python3 -B tools/tests/test_impermanence.py
  run "time_bootstrap" python3 -B tools/tests/test_time_bootstrap.py
  run "backup_policy" python3 -B tools/tests/test_backup_policy.py
  run "crowdsec_sharing" python3 -B tools/tests/test_crowdsec_sharing.py
  run "geoip_policy" python3 -B tools/tests/test_geoip.py
  run "channel_policy" python3 -B tools/tests/test_channel_policy.py
  run "systemd_hygiene" check_systemd_hygiene
  run "gesetz-fast" check_gesetz_fast
  run "nixmeta-kind" python3 -B tools/checks/nixmeta.py nixmeta
  run "security" check_security_fast
  run "hygiene" check_host_hygiene
  run "repo_hygiene" check_repo_hygiene
  run "banned-ratchet-tests" check_banned_ratchet_tests
  run "version-ratchet" check_version_ratchet
  run "programm-versionen" check_programm_versionen
  run "scratchboard" check_scratchboard
  run "network-contract" check_network_contract
  run "nixfmt-changed" check_nixfmt_changed
  run "nix-parse-changed" check_nix_parse_changed
  run "statix" check_statix
  run "deadnix" check_deadnix
  run "ruff" check_ruff
  run "shellcheck" check_shellcheck
  collect_jobs
}

if [ "$MODE" = "fast" ] || [ "$MODE" = "eval" ]; then
  run_fast_stage
  if [ "$MODE" = "eval" ]; then
    echo "== Stufe 2: Eval ============================================="
    run "eval mediNix-stack-eval" eval_stack_eval
    collect_jobs
  fi
  finish
fi

echo "== Stufe 1: Alle Repo-Gates (parallel) ======================="
CLI=(python3 -B tools/medinix-cli.py gate)
run "loss_guard" check_loss_guard
run "wan_policy" check_wan_policy
run "map_counts" python3 -B tools/checks/map_counts.py
run "landkarte" python3 -B tools/checks/landkarte.py --check
run "network_fetch_gate" python3 -B tools/checks/network_fetch_gate.py
run "workflow_policy" python3 -B tools/tests/test_workflow_policy.py
run "ci_heavy_legs" python3 -B tools/tests/test_ci_heavy_legs.py
run "eval_budget" python3 -B tools/tests/test_eval_budget.py
run "determinism_gate" python3 -B tools/tests/test_determinism_gate.py
  run "rest182_gates" python3 -B tools/tests/test_rest182_gates.py
  run "agent_guard" python3 -B tools/tests/test_agent_guard.py
run "docs_spiderweb" python3 -B tools/tests/test_docs_spiderweb.py
run "registry_ssot" python3 -B tools/checks/registry_ssot.py --check
run "bundle1_meta" python3 -B tools/tests/test_bundle1_meta.py
run "mkforce_inventory" check_mkforce_inventory
run "caddy_headers" check_caddy_headers
  run "bearer_token" check_bearer_token
  run "ingress_hardening" python3 -B tools/tests/test_ingress_hardening.py
  run "ingress_reste" python3 -B tools/tests/test_ingress_reste.py
run "vpn_killswitch" python3 -B tools/tests/test_vpn_killswitch.py
run "verfassung_gate" python3 -B tools/tests/test_verfassung_gate.py
  run "vorrang_matrix" python3 -B tools/checks/vorrang_matrix.py
  run "cve_policy" python3 -B tools/checks/cve_policy.py
  run "bind_guard_probe" python3 -B tools/checks/bind_guard_probe.py
run "impermanence_policy" python3 -B tools/tests/test_impermanence.py
run "time_bootstrap" python3 -B tools/tests/test_time_bootstrap.py
run "backup_policy" python3 -B tools/tests/test_backup_policy.py
run "crowdsec_sharing" python3 -B tools/tests/test_crowdsec_sharing.py
run "geoip_policy" python3 -B tools/tests/test_geoip.py
run "channel_policy" python3 -B tools/tests/test_channel_policy.py
run "systemd_hygiene" check_systemd_hygiene
run "scratchboard" check_scratchboard
run "network-contract" check_network_contract
run "nixfmt --check" check_nixfmt_full
run "gesetz" check_gesetz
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
run "hygiene" check_host_hygiene
run "repo_hygiene" check_repo_hygiene
run "banned-ratchet-tests" check_banned_ratchet_tests
run "version-ratchet" check_version_ratchet
run "programm-versionen" check_programm_versionen
run "no-c-sources" check_no_c_sources
run "polling"          "${CLI[@]}" polling
run "systemd"    "${CLI[@]}" systemd
run "idioms --p0"    "${CLI[@]}" idioms
run "cockpit"          "${CLI[@]}" cockpit
run "links"      "${CLI[@]}" links
run "secrets"         check_secrets
run "structure_ratchet" check_structure_ratchet
run "systemd_security" check_systemd_security
run "systemd_verify" check_systemd_verify
run "karte_check" check_karte
collect_jobs
echo "== Stufe 2: Flake-Checks (parallel) =========================="
run "flake-checks" check_flake_all
collect_jobs
finish

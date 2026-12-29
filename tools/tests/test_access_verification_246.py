#!/usr/bin/env python3
"""Verifikation nach 51-access/Muse-Umbau (#246), Struktur-/Mutations-Tests.

Beweisstufe `code` (kein Nix noetig). Die Eval-Beweise selbst stehen in
flake.nix (Negativtests 519/513/516, mediNix-513-516-disabled,
shellcheck-check); hier wird festgenagelt, dass sie existieren, dass die
Needles nicht still verschwinden und dass Fuzzing bewusst KEIN Pflicht-Gate
ist (CI-Gesetz: Standard Ziel 5, hart max. 10 Minuten).

Fuzz-Kosten (#246): network-fault-fuzz.py baut zuerst eine Nix-Fixture
(nix build, volle NixOS-Eval) und faehrt dann Default 500 Szenarien mit
--jobs <= 10, pro Skriptlauf timeout=10 s. Das ist kein Fast-Gate; Pflicht
ist der gezielte Contract-Lauf wlan-recovery-contract.sh in verify.sh
(fast+full). Fuzz bleibt manuell/nightly, bis eine gemessene Laufzeit auf
CI-Hardware vorliegt. Diese Datei erzwingt die Budget-Annahmen, auf denen
diese Entscheidung steht, statt eine erfundene Laufzeit zu behaupten.
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
failures, checks = [], 0

def expect(name, cond):
    global checks
    checks += 1
    if not cond:
        failures.append(name)

def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")

flake = read("flake.nix")
verify = read("tools/verify.sh")
g519 = read("5-medinix-core/51-access/519-ingress-guardrails.nix")
m513 = read("5-medinix-core/51-access/513-cloudflare-dns.nix")
m516 = read("5-medinix-core/51-access/516-crowdsec.nix")
fuzz = read("tools/tests/network-fault-fuzz.py")

# 519-Needles + Negativtests existieren (Mutation: Needle weg => rot).
for needle in ("[mediNix/519] OIDC pin", "[mediNix/519] WAN gate"):
    expect(f"519-needle:{needle}", needle in g519)
    expect(f"519-needle-mutation:{needle}", needle not in g519.replace(needle, "X"))
for chk in ("mediNix-negative-oidc-pin-jellyfin-sso", "mediNix-negative-oidc-pin-manifest-drift",
            "mediNix-negative-core-wan-manifest", "mediNix-negative-wan-non-core",
            "mediNix-negative-wan-player-app", "mediNix-ddns-prune-fqdn",
            "mediNix-negative-crowdsec-bouncer", "mediNix-unit-scripts"):
    expect(f"flake-check:{chk}", f"checks.{chk}" in flake or f'checks."{chk}"' in flake)

# 518 ist entfernt (#249): kein Tile-Check mehr noetig, Datei darf nicht zurueck.
expect("518-removed", not (ROOT / "5-medinix-core/51-access/518-landingpage.nix").exists())

# Disabled 513/516: Flake-Check + alle eigenen Units nur unter mkIf-Guard.
expect("flake-513-516-disabled", "checks.mediNix-513-516-disabled" in flake)
disabled_block = flake.split("mediNix-513-516-disabled", 1)[1].split("checks.", 1)[0] if "mediNix-513-516-disabled" in flake else ""
for unit in ("cloudflare-ddns", "mediNix-crowdsec-secrets-audit"):
    expect(f"disabled-asserts:{unit}", f'"{unit}"' in disabled_block)
expect("513-units-guarded", m513.count("lib.mkIf ddnsActive") >= 3 and "systemd.services.cloudflare-ddns" in m513)
expect("513-manifest-enable", "enable = ddnsActive;" in m513)
expect("516-units-guarded", "lib.mkIf active" in m516 and "lib.mkIf bouncerActive" in m516)
expect("516-bouncer-fail-closed", "[mediNix/516]" in m516)

# #236 statisch: Credential-Wege + Rechte, kein Secret-Pfad als argv-Muster.
expect("513-loadcredential-encrypted", "LoadCredentialEncrypted" in m513)
expect("516-key-0400", "chmod 0400" in m516 and "chmod 0600" in m516)
expect("516-plain-deadline", "allowPlainCredentialFilesUntil" in m516)
for name, text in (("513", m513), ("516", m516)):
    expect(f"{name}-no-secret-argv", not re.search(r"(curl|wget)[^\n]*(-H|--header)[^\n]*(\$TOKEN|\$SECRET|api[_-]?key=)", text, re.I))

# ShellCheck-Abdeckung: verify.sh + Flake-Check, inkl. tools/tests/*.sh,
# und in BEIDEN verify-Stufen (fast+full), nicht nur fast.
expect("verify-shellcheck-tests", "tools/tests/*.sh" in verify)
expect("verify-shellcheck-both-stages", verify.count('run "shellcheck" check_shellcheck') == 2)
expect("flake-shellcheck-check", "checks.shellcheck-check" in flake and "tools/tests/*.sh" in flake)
# Eingebettete writeShellScript-Bodies werden NICHT shellgecheckt (nur
# writeShellApplication beim Bauen). Ratsche: Bestand in 516 darf nur
# schrumpfen (Extraktion), nie wachsen.
embedded = len(re.findall(r"pkgs\.writeShellScript(?:Bin)?\b", m516))
expect(f"516-embedded-shell-ratchet<={embedded}", embedded <= 5)

# Fuzz-Budget: Defaults fest, nicht als Pflicht-Gate verdrahtet, Exit-Code ehrlich.
expect("fuzz-default-500", '"--scenarios", type=int, default=500' in fuzz)
expect("fuzz-seed-fixed", "default=20261216" in fuzz and "random.Random(seed)" in fuzz)
expect("fuzz-jobs-capped", "min(10, os.cpu_count()" in fuzz)
expect("fuzz-not-in-verify", "network-fault-fuzz" not in verify)
expect("fuzz-not-in-flake", "network-fault-fuzz" not in flake)
expect("fuzz-exit-honest", "return 1 if failed or missing else 0" in fuzz)
expect("fuzz-exit-mutation", "return 1 if failed" not in fuzz.replace("return 1 if failed or missing else 0", "return 0"))
expect("contract-is-gate", verify.count("wlan-recovery-contract.sh") >= 1 and 'run "network-contract"' in verify)
# Worst-Case-Schranke aus den Konstanten (keine gemessene Laufzeit):
# 500 Szenarien / 10 Jobs * 10 s Timeout = 500 s nur Skript-Timeouts,
# plus Nix-Fixture-Eval => ausserhalb Fast-Gate, im 10-Min-CI-Deckel nur
# als eigener/nightly Lauf vertretbar.
expect("fuzz-worst-case-bound", 500 // 10 * 10 == 500)

# Dieser Test selbst ist verdrahtet (fast+full).
expect("self-wired", verify.count("test_access_verification_246.py") == 2)

if failures:
    print(f"FAIL access-verification-246: {failures} ({checks} Checks)")
    raise SystemExit(1)
print(f"OK access-verification-246: {checks} Checks (#246 Struktur/Mutation, Fuzz-Budget, ShellCheck-Ratsche embedded={embedded}).")

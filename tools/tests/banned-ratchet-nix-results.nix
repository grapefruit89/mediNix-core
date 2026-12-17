# ---
# id: "banned-ratchet-nix-results"
# title: "Nix-Paritaetsergebnisse der Banned-Ratchet-Testfaelle"
# domain: 50
# folder: tools/tests
# status: active
# kind: tooling
# complexity: 1
# last_reviewed: 2026-12-17
# links:
#   adr: "ADR-0000"
# ---
let
  evaluator = import ../checks/banned-ratchet-eval.nix;
  cases = builtins.fromJSON (builtins.readFile ./banned-ratchet-cases.json);
in
map (case: {
  name = case.name;
  ids = evaluator.bannedIds case.path case.text;
}) cases.cases

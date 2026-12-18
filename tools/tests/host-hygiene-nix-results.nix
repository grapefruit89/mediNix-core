# ---
# id: "host-hygiene-nix-results"
# title: "Nix-Paritaetsergebnisse der Host-Hygiene-Testfaelle"
# domain: 50
# folder: tools/tests
# status: active
# kind: tooling
# complexity: 1
# last_reviewed: 2026-12-18
# links:
#   adr: "ADR-0000"
# ---
let
  evaluator = import ../checks/host-hygiene-eval.nix;
  cases = builtins.fromJSON (builtins.readFile ./host-hygiene-cases.json);
in
map (case: {
  name = case.name;
  ids = map (hit: hit.id) (evaluator.evaluateText case.path case.text);
}) cases.cases

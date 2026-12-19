# ---
# id: "host-hygiene-eval"
# title: "Host-Hygiene-SSoT-Auswertung fuer Nix"
# domain: 50
# folder: tools/checks
# status: active
# kind: tooling
# complexity: 2
# last_reviewed: 2026-12-18
# links:
#   adr: "ADR-0000"
# ---
# 1-SSoT-Auswertung von 5-medinix-core/50-foundation/host-hygiene-rules.json fuer 592.
# POSIX-ERE-Muster werden direkt per builtins.match ausgewertet; kein
# Kommentar-Stripping, damit Leaks in Kommentaren genauso hart greifen.
let
  policyPath = ../../5-medinix-core/50-foundation/host-hygiene-rules.json;
  policy = builtins.fromJSON (builtins.readFile policyPath);
  rules = policy.rules;
  allowlist = policy.allowlist;

  any = pred: list: builtins.foldl' (acc: item: acc || pred item) false list;
  splitLines = text: builtins.filter builtins.isString (builtins.split "\n" text);
  indexedLines =
    text:
    let
      lines = splitLines text;
    in
    builtins.genList (i: {
      line = i + 1;
      text = builtins.elemAt lines i;
    }) (builtins.length lines);

  inScope =
    rel:
    any (pattern: builtins.match pattern rel != null) policy.scope.include
    && !(any (pattern: builtins.match pattern rel != null) policy.scope.exclude);

  isAllowed =
    ruleId: rel: matched:
    any (
      entry:
      entry.rule == ruleId
      && builtins.match entry.path rel != null
      && builtins.match entry.match matched != null
    ) allowlist;

  evaluateText =
    rel: text:
    if !inScope rel then
      [ ]
    else
      let
        items = indexedLines text;
        matchesInLine =
          rule: line:
          let
            parts = builtins.split ("(" + rule.pattern + ")") line;
          in
          map (m: builtins.head m) (builtins.filter builtins.isList parts);
      in
      builtins.concatMap (
        rule:
        builtins.concatMap (
          item:
          builtins.concatMap (
            matched:
            if isAllowed rule.id rel matched then
              [ ]
            else
              [
                {
                  id = rule.id;
                  line = item.line;
                  match = matched;
                  reason = rule.reason;
                }
              ]
          ) (matchesInLine rule item.text)
        ) items
      ) rules;
in
{
  inherit
    policy
    rules
    allowlist
    inScope
    evaluateText
    ;
}

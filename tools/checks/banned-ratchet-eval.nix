# ---
# id: "banned-ratchet-eval"
# title: "Nix-Auswertung der 1-SSoT-Banned-Ratchet-Policy"
# domain: 50
# folder: tools/checks
# status: active
# kind: tooling
# complexity: 2
# last_reviewed: 2026-12-17
# links:
#   adr: "ADR-0000"
# ---
# 1-SSoT-Auswertung der banned-ratchet.json fuer Nix (592) und Paritaetstests.
# Gleiche Felder/Scopes/rawString-Semantik wie tools/checks/banned_ratchet.py;
# POSIX-ERE wird direkt von builtins.match ausgewertet.
let
  policyPath = ../../5-medinix-core/50-foundation/banned-ratchet.json;
  policy = builtins.fromJSON (builtins.readFile policyPath);
  entries = policy.entries;

  normalizePattern = pat: builtins.replaceStrings [ "\\t" "\\n" "\\r" ] [ "\t" "\n" "\r" ] pat;
  rules = map (entry: entry // { regex = ".*(" + normalizePattern entry.pattern + ").*"; }) entries;

  applies =
    rule: rel:
    if rule.scope == "all" then
      true
    else if rule.scope == "core" then
      builtins.match "^5-medinix-core/5[0-8]-.*" rel != null
    else if rule.scope == "nix" then
      builtins.match ".*\\.nix" rel != null
    else
      false;

  splitLines = text: builtins.filter builtins.isString (builtins.split "\n" text);
  countMatches = re: text: builtins.length (builtins.filter builtins.isList (builtins.split re text));

  isFullLineComment = line: builtins.match "[ \t]*#.*" line != null;
  isTextAssignStart =
    line:
    builtins.match ".*(^|[^A-Za-z0-9_])(message|description|help|warning|example)[ \t]*=[ \t]*''.*" line
    != null;

  reverseList = list: builtins.foldl' (acc: item: [ item ] ++ acc) [ ] list;

  stripQuoted =
    line:
    let
      parts = builtins.split "\"" line;
      step =
        acc: part:
        if builtins.isList part then
          acc // { inside = !acc.inside; }
        else if acc.inside then
          acc
        else
          acc // { text = acc.text + part; };
      result = builtins.foldl' step {
        inside = false;
        text = "";
      } parts;
    in
    result.text;

  blankTextAssignBlocks =
    text:
    let
      folded =
        builtins.foldl'
          (
            acc: line:
            let
              rawTokens = countMatches "''" line;
              startsText = !acc.inText && isTextAssignStart line;
            in
            if acc.inText then
              {
                inText = rawTokens < 1;
                rev = [ "" ] ++ acc.rev;
              }
            else if startsText then
              {
                inText = rawTokens < 2;
                rev = [ "" ] ++ acc.rev;
              }
            else
              {
                inherit (acc) inText;
                rev = [ line ] ++ acc.rev;
              }
          )
          {
            inText = false;
            rev = [ ];
          }
          (splitLines text);
    in
    reverseList folded.rev;

  preprocessLines =
    raw: text:
    map (
      line:
      if isFullLineComment line then
        ""
      else if raw then
        line
      else
        stripQuoted line
    ) (blankTextAssignBlocks text);

  evaluateRule =
    rule: lines:
    let
      indexed = builtins.genList (i: {
        line = i + 1;
        text = builtins.elemAt lines i;
      }) (builtins.length lines);
    in
    builtins.concatMap (
      item:
      if builtins.match rule.regex item.text != null then
        [
          {
            id = rule.id;
            line = item.line;
          }
        ]
      else
        [ ]
    ) indexed;

  evaluateText =
    rel: text:
    let
      applicable = builtins.filter (rule: applies rule rel) rules;
      codeLines = preprocessLines false text;
      rawLines = preprocessLines true text;
    in
    builtins.concatMap (
      rule: evaluateRule rule (if rule.rawString then rawLines else codeLines)
    ) applicable;

  bannedIds = rel: text: map (hit: hit.id) (evaluateText rel text);
in
{
  inherit
    policy
    entries
    rules
    applies
    evaluateText
    bannedIds
    ;
}

# `5-medinix-core/tools`

Werkzeuge, die nicht vom NixOS-Modulsystem geladen werden. Sie stehen
bewusst außerhalb der Dekadenordner und tragen im Header `kind: tool` sowie
kein `num`.

- [`repl.nix`](repl.nix) — Nix-REPL mit den gepinnten Flake-Inputs:
  `nix repl --file 5-medinix-core/tools/repl.nix`

Die zugehörigen Bibliotheken liegen unter `5-medinix-core/lib/`.

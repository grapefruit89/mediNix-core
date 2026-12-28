# Workflow-Supply-Chain

Alle `uses:`-Verweise in `.github/workflows/*.yml` sind auf volle 40-stellige
Commit-SHAs gepinnt und tragen einen Versionskommentar (z. B. `# v7.0.1`).

## Update-Weg

1. Dependabot (`.github/dependabot.yml`) prueft monatlich, max. 1 offener PR,
   Minor/Patch gruppiert, Majors einzeln, Auto-Rebase.
2. Bei einem Update: Release-Tag des Upstreams auf den vollen Commit-SHA
   aufloesen, `uses:`-Zeile mit `@<sha> # <tag>` ersetzen.
3. Verifikation: der PR muss Standard-CI (`flake-check`, inkl. `workflow_policy`
   und `ci_heavy_legs`) gruen durchlaufen; kein Merge mit Tag-Pin.
4. Kein Cache, kein Timeout-Anheben als Ersatz; die drei Full-Legs
   (`full (checks)`, `full (packages)`, `full (installer-img)`) werden vom
   `flake-check`-Gate fail-closed erzwungen.

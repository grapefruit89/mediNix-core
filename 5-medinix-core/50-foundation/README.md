# 50-foundation — Fundament

Engine, Host-Grundlagen und Rollen-Preset (`medinix.role`). Diese Domäne ist
kein Dienst; sie liefert den Dezimalrahmen (Port = UID = GID = Nummer × 10) und
die Bausteine, die alle anderen Dekaden konsumieren.

- `framework.nix` — SSoT Dezimalrahmen, Registry, Manifest-Schema
- `500-host-baseline.nix`, `502-host.nix`, `503-policies.nix` — Host-Baseline,
  Host-Optionen und Härtungs-Policies
- `501-decimal-engine.nix` — Identitäts-Injektion
- `504-roles.nix` — Rollen-Engine `medinix.role` (`none|minimal|server|player`)
- `508-cluster-contract.nix` — gemeinsamer Server-/Player-Cluster-Vertrag
- `506-smoke-tests.nix` — Tests neben dem Vertrag, den sie prüfen

Rollen, Flake-Module (`nixosModules.{default,minimal,server,player}`),
GPU-Erkennung und das Zwei-Repo-Modell (`mediNix-core` vs. privates
`mediNix-hosts` mit `cluster.nix` + `hosts/<name>/`) stehen kanonisch in
[`docs/HOST-PROFILES.md`](../../docs/HOST-PROFILES.md).

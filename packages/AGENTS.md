# packages/ — host-unabhängige Pakete

> **Geltung:** nur innerhalb `packages/`. Zentrale Regeln: [`../AGENTS.md`](../AGENTS.md).
> Repo-Skill: [`../docs/agents/02-medinix-core/medinix-core/SKILL.md`](../docs/agents/02-medinix-core/medinix-core/SKILL.md).

- **`hostctl/`** — Host-Steuerung, Diagnose, Deployment; enthält u. a. `usb.py`
  für den generischen USB-Installer.
- **`arr-provision/`** — Provisioning/Sync der *arr-Dienste inklusive Tests.
- **`medinix-cli/`** — CLI-/Runbook-Einstieg.
- **`medinix-ops/`** — statischer Go-Systemkleber (`buildGoModule`, stdlib-only);
  Grundstein für Stream-Guard, Baseline und Key-Lifecycle (Issue #20).
- Weitere Pakete: `geoip-allow`, `overlook`, `droppedneedle`, `readmeabook`,
  `learn-remote`.

Pakete bauen host-unabhängig über Nix/flake. Keine Hostnamen, LAN-IPs, Domains,
Gerätepfade oder Secrets im Paketcode; keine Upstream-Quellcodeanalyse. Tests nur
mit Dummy-Werten (`example.invalid`). Details zu Aufbau und Gates: Root-`AGENTS.md`
und `5-medinix-core/AGENTS.md`.

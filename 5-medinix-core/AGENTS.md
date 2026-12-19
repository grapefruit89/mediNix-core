# 5-medinix-core — Bereichs-AGENTS.md

> **Geltung:** nur innerhalb `5-medinix-core/`. Zentrale Regeln: [`../AGENTS.md`](../AGENTS.md).
> Repo-Skill: [`../docs/agents/02-medinix-core/medinix-core/SKILL.md`](../docs/agents/02-medinix-core/medinix-core/SKILL.md).

## Aufbau

- **`50-foundation/` … `59-guardrails/`** — die zehn Dekaden. Jede Dekade hat ein
  **generiertes** `AGENTS.md` mit lokaler Modul- und Abhängigkeitskarte
  (`python3 -B tools/medinix-cli.py meta generate-docs`; nicht von Hand editieren).
  - [50-foundation](50-foundation/AGENTS.md) · [51-ingress](51-ingress/AGENTS.md) ·
    [52-security](52-security/AGENTS.md) · [53-acquisition](53-acquisition/AGENTS.md) ·
    [54-processing](54-processing/AGENTS.md) · [55-core](55-core/AGENTS.md) ·
    [56-exposition](56-exposition/AGENTS.md) · [57-maintenance](57-maintenance/AGENTS.md) ·
    [58-observability](58-observability/AGENTS.md) · [59-guardrails](59-guardrails/AGENTS.md)
- **`lib/`** — gemeinsame Bibliotheken ohne Dienstnummer, u. a. `framework.nix`
  (Registry/Ableitung), `service-contract.nix`, `service-factory.nix`, `gpu.nix`.
- **`tools/`** — core-integrierte Werkzeuge/Prüfskripte; siehe [`tools/AGENTS.md`](tools/AGENTS.md).
- **`host-examples/`** — host-unabhängige Beispiel-/Fixture-Konfigurationen; nur Dummy-Werte.

## Kurzregeln (Details im Root)

- Registry: `50-foundation/registry.json`; abgeleitete Werte nur in `lib/framework.nix`
  (`deriveIdentity`/`deriveService`), nie in Modulen oder Guardrails.
- `kind`-Header (`module|library|tool|data|doc`); nur `kind: module` trägt `num`.
  Helfer nach `lib/`, Werkzeuge nach `tools/`.
- Keine Hostnamen, LAN-IPs, Domains, Hardware-/Gerätepfade oder Secrets im Core;
  fail-closed (`throw`/Assertions); Verifikation über `tools/verify.sh`.

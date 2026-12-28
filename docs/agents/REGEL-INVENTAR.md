---
title: Regel-Inventar Agenten-Skills (#184)
status: active
---
# Regel-Inventar Agenten-Skills (#184)

Regeln stehen nur an der kanonischen Quelle; Skills verweisen darauf.

| Regelbereich | Kanonische Quelle |
|---|---|
| Projektregeln | `AGENTS.md` |
| Entscheidungsregeln E1-E5 + Register | `docs/agents/entscheidungsregeln.json` |
| Issue-Verfahren | `docs/agents/ISSUE-PROTOCOL.md` |

## Skills

| Skill | Status |
|---|---|
| `01-discipline/medinix-change-pipeline` | aktiv |
| `01-discipline/medinix-feature-creep-audit` | aktiv |
| `01-discipline/medinix-governance` | aktiv |
| `01-discipline/medinix-implement-discipline` | aktiv |
| `02-medinix-core/medinix-conventions` | aktiv |
| `02-medinix-core/medinix-core` | aktiv |
| `02-medinix-core/medinix-dezimalrahmen` | aktiv |
| `02-medinix-core/medinix-module-author` | aktiv |
| `02-medinix-core/medinix-nix-idioms` | aktiv |
| `02-medinix-core/nixos-medinix-authoring` | aktiv |
| `02-medinix-core/nixos-mental-model` | aktiv |
| `02-medinix-core/nixos-service-discovery` | aktiv |
| `03-gates-audits/medinix-audit-suite` | aktiv |
| `03-gates-audits/medinix-build-gate` | aktiv |
| `03-gates-audits/medinix-debug-nix` | aktiv |
| `03-gates-audits/medinix-pre-commit` | aktiv |
| `03-gates-audits/nixos-idiom-audit` | aktiv |
| `03-gates-audits/nixos-llm-audit` | aktiv |
| `04-knowledge-vector/medinix-knowledge-extraction` | aktiv |
| `04-knowledge-vector/medinix-knowledge-pipeline` | aktiv |
| `04-knowledge-vector/nixos-chat-export-mining` | aktiv |
| `05-ops-deploy/hermes-session-checkpoint` | archiviert |
| `05-ops-deploy/nixos-safe-deployment` | aktiv |
| `05-ops-deploy/unraid-ssh-access` | archiviert |
| `05-ops-deploy/webhook-subscriptions` | aktiv |
| `06-kanban/kanban-orchestrator` | archiviert |
| `06-kanban/kanban-worker` | archiviert |
| `07-patterns-misc/nixos-dotnet-env-config` | aktiv |
| `07-patterns-misc/nixos-ecosystem` | aktiv |
| `07-patterns-misc/nixos-flake-ci` | aktiv |
| `07-patterns-misc/nixos-flake-patterns` | aktiv |
| `07-patterns-misc/nixos-llm-first-workflow` | aktiv |

`08-mcp-second-brain/CONCEPT.md` ist Konzept, kein Skill, und wird nicht geladen. Gate: `tools/checks/skill_rules.py` (Archiv-Markierung, Inventar-Vollstaendigkeit, keine toten shared-Verweise).

---
id: adr-index
title: Architecture decisions
lang: en
---

# ADRs — read `llm-index.json` first

This folder is for **decisions**, not chat exports.

1. Open [`llm-index.json`](llm-index.json). It lists canonical files and what to ignore.
2. Open **one** markdown per decade: `ADR-50-foundation.md` … `ADR-59-guardrails.md`.
3. The former per-service ADRs live inside their decade file as sections; their IDs
   (511, 551, 570, …) remain reachable as anchors (`#adr-511`).

## Structure

| File | Scope |
|---|---|
| `ADR-0000` … `ADR-00xx` | constitution, meta and foundation decisions (cross-cutting) |
| `ADR-50-foundation.md` … `ADR-59-guardrails.md` | one file per decade, merging the former service ADRs |
| `llm-index.json` | machine index: canonical files, `naming`, `start_here` |

A decade file carries a TOC, one `## ADR-<nummer> — <Titel>` section per former
decision and the unchanged original text (one heading level deeper).

## Language

English only from here. The constitution is `ADR-0000-dezimalrahmen-verfassung.md` (the former German twin was translated into it).

## Do not treat as ADRs

Reviews, harvest pipelines, and "we should use native services" one-liners. Those belong in `docs/learn/` or the root README.

## Honest classification (Refs #78)

- `ADR-00*`/`ADR-0*` single files: one decision each.
- `ADR-50` … `ADR-59`: architecture collections per decade, not single
  decisions. Each former decision stays addressable as `#adr-<nummer>`.
  Splitting them back into files would recreate the file sprawl the decade
  merge removed; the collection is the canonical form.
- `docs/meta/ADR-0000-v2-draft.md`: debate draft, **not** in force.
  Expiry: 2027-01-31 — adopt into the constitution, or delete the draft.
  Until then it must never be cited as a rule.
- `llm-index.json` is currently a hand-maintained index (generator and drift
  gate are still open, tracked as rest); update it in the same commit as any
  ADR addition, rename or status change.

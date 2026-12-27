# Register-Klassifikation (Refs #79)

Ein Register, ein Eigentümer, eine Pflegeart. Generierte Spiegel nie
handeditieren; handgepflegte Register mit Begründung.

| Register | Art | Eigentümer / Quelle | Pflege |
|---|---|---|---|
| `docs/meta/SCRATCHBOARD.md` | handgepflegt | Sichtung/Arbeitsstand | Begründung: Entscheidungen und Reste sind Prosa, keine Ableitung |
| `docs/gate-inventory.md` | generierbar (noch handgepflegt) | `tools/gate/registry.json` | Momentaufnahme; Generator + Drift-Gate fehlen noch -> Rest |
| `docs/NIXOS-ANCHORS.md` | handgepflegt | Upstream-Anker | Begründung: externe Fakten mit Bewertung |
| `docs/UPSTREAM-SOURCES.md` | handgepflegt | Quellen-SSOT | neue Quelle hier eintragen, sonst nirgends |
| `docs/TERMINOLOGY.md` | handgepflegt | Begriffe | Begründung: Definitionen sind Entscheidungen |
| `5-medinix-core/_MAP.md`, Dekaden-`_MAP.md`, `_MANIFEST.tsv` | generiert | `tools/gesetz/karte.py --write` | nie handeditieren |
| `docs/adr/llm-index.json` | Index (noch handgepflegt) | `docs/adr/` | gleicher Commit wie ADR-Änderung; Generator/Drift-Gate fehlen noch -> Rest |
| `docs/agents/entscheidungsregeln.json` | kanonisch | Regeln E1–E5 + Register D1–D9 | einzige Entscheidungsquelle |

Regel: Taucht derselbe Fakt in zwei Registern auf, gewinnt die Zeile
oben; die andere verweist nur. Source/Sink-Graph dockt an #56 an.

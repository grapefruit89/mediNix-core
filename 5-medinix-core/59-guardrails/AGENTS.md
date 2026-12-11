# LLM Wiki: `59-guardrails`

> **Zweck:** Domänenübergreifende Invarianten — die Assertions, die kein einzelnes Modul allein verantworten kann.

**Semantic Anchors:**
- Design Philosophy: `Shift-Left Security` · `Design by Contract` (Compile-time Nix evaluation assertions instead of runtime crashes)
- Invariant Enforcement: `Poka-Yoke` · `Fail-Closed` (Impermissible architectural combinations abort `nixos-rebuild` immediately)

Alles **unterhalb der AUTO-GENERATED-Markierung** stammt aus den NIXMETA-Headern
(`python3 tools/medinix-cli.py meta generate-docs`) — **nie** von Hand ändern, sonst
wird `check-docs` rot. Dieser manuelle Teil bleibt erhalten (den Marker-String
nicht wörtlich im Text nennen, sonst schneidet der Generator dort ab).

**Rolle:** Guardrail-Domäne (59x) — hier steht nur, was mehrere Domänen zugleich betrifft.

**Verantwortung:**
- `591` Cross-Domain-Assertions: fail-closed, der Build bricht statt zu warnen (ADR-0003 §3)

**Nicht verantwortlich für:**
- Assertions zu einem einzelnen Dienst — die stehen **inline** in ihrem Modul

**Source of truth:**
- jede Regel steht bei ihrem Gegenstand; dieser Ordner sammelt nur die domänenübergreifenden

**Bekannte Klemmen:**
- **Entschieden und angeglichen (2026-10-17, Finding 25):** Es gibt **kein** zentrales Assertion-Register (ADR-0003 §3). ADR-5043 beschreibt jetzt die geltende Praxis: Assertions inline beim geprüften Option, Message mit Was/Warum/Wie und Modul-Locator; cross-domain Garantien nur in `591-cross-domain.nix`. Historie: `590-registry.nix` existierte bis `533126e` (dort gelöscht, dort entstand 591).


<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->

> ⚙️ **Maschinell erzeugt** aus den NIXMETA-Headern der Module (`python3 tools/medinix-cli.py meta generate-docs`).
> **Nicht von Hand aendern** — handgepflegt ist nur der Teil **ueber** der Markierung; die Wahrheit steht in den unten verlinkten `.nix`-Dateien (`docs/CONVENTIONS.md` §1).

## Module Map

| ID | Modul-Datei | Status | Komplexitaet | Ports |
|---|---|---|---|---|
| `591-cross-domain` | [`591-cross-domain.nix`](591-cross-domain.nix) | active | 3/5 | - |
| `592-architecture-guardrails` | [`592-architecture-guardrails.nix`](592-architecture-guardrails.nix) | active | 2/5 | - |

## Interne Abhaengigkeiten (Requires)

Die Module in diesem Ordner benoetigen folgende Bibliotheken/Dateien:

- [`50-core/500-framework`](../50-core/500-framework.nix)
- `511-caddy`
- `526-vpn-killswitch`

## Dependency Graph

```mermaid
graph TD
  591_cross_domain["591-cross-domain"] --> 500_framework["50-core/500-framework"]
  591_cross_domain["591-cross-domain"] --> 526_vpn_killswitch["526-vpn-killswitch"]
  591_cross_domain["591-cross-domain"] --> 511_caddy["511-caddy"]
  592_architecture_guardrails["592-architecture-guardrails"] --> 500_framework["50-core/500-framework"]
```


---
*Maschinell erzeugt durch `python3 tools/medinix-cli.py meta generate-docs` aus den NIXMETA-Headern der oben verlinkten `.nix`-Dateien. Handgepflegt ist nur der Teil ueber der AUTO-GENERATED-Markierung.*

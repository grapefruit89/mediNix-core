---
title: Branch-Inventar — Momentaufnahme 2026-12-27
status: active
---
# Branch-Inventar — Momentaufnahme 2026-12-27

> **Momentaufnahme, keine Wahrheit.** Stand gegen `main` `04f9822`
> (Merge PR #142), geprueft 2026-12-27. Diese Datei ersetzt keine
> Live-Pruefung; vor jedem Loeschen Ancestry erneut pruefen.
> **Geloescht wurde nichts** — Loeschen braucht Luigis Freigabe.
> Offene PR-Branches sind nicht Teil dieser Liste:
> `feat/119-version-ratchet` (PR #140) und
> `dependabot/github_actions/github-actions-3477b08f4a` (PR #8).

## Klassifikation der 16 Branches ohne offenen PR

| Branch | Head | Klasse | Beleg | Empfehlung |
|---|---|---|---|---|
| `chore/67-secret-scanning-gate` | `e8d93c9` | gemergt | Ancestor von main, 0 ahead / 18 behind | loeschbar nach Freigabe |
| `deploy/41-core-fixes` | `28729dc` | gemergt | Ancestor, 0/1, PR #142 | loeschbar nach Freigabe |
| `docs/42-ipv4-only-513` | `7d087ef` | gemergt | Ancestor, 0/18 | loeschbar nach Freigabe |
| `feat/11-least-privilege-jellyfin-delete` | `b93c289` | gemergt | Ancestor, 0/29 | loeschbar nach Freigabe |
| `feat/121-125-wan-invariant` | `3efc109` | gemergt | Ancestor, 0/3, PR #141 | loeschbar nach Freigabe |
| `feat/513-ddns-batch-dry-run` | `1a59771` | gemergt | Ancestor, 0/43 | loeschbar nach Freigabe |
| `feat/593-bind-guard-optin` | `8e551a6` | gemergt | Ancestor, 0/37 | loeschbar nach Freigabe |
| `fix/116-pocket-id-v3-migration` | `0a531cb` | gemergt | Ancestor, 0/19 | loeschbar nach Freigabe |
| `fix/118-sabnzbd-hardening` | `016222f` | gemergt | Ancestor, 0/16 | loeschbar nach Freigabe |
| `fix/119-cve-min-version-gates` | `230aa68` | gemergt | Ancestor, 0/18 | loeschbar nach Freigabe |
| `fix/120-seerr-compat-gate` | `8ac044a` | gemergt | Ancestor, 0/18 | loeschbar nach Freigabe |
| `fix/43-verify-full-31` | `25b5b20` | gemergt | Ancestor, 0/24 | loeschbar nach Freigabe |
| `fix/513-ddns-pagination-patch-retry` | `bdbb40d` | gemergt | Ancestor, 0/45 | loeschbar nach Freigabe |
| `fix/max-quick-wins-116-118-120` | `3a34a2f` | gemergt | Ancestor, 0/20 | loeschbar nach Freigabe |
| `feat/player-labwc-kiosk` | `7661285` | ersetzt | 6 ahead / 19 behind, PR #133 geschlossen; Player-Logik durch PR #141 nach `56-player` (561/562) uebernommen | erst Diff gegen 561/562 sichten, dann loeschbar |
| `fix/528-geoip-monitoring` | `0939c3b` | ersetzt | 9 ahead / 28 behind; GeoIP- und Bind-Guard-Fixes durch PR #142 in main uebernommen, Rest ist alter Player-Stand | erst Rest-Diff sichten, dann loeschbar |

## Bilanz

16 Branches ohne offenen PR: 14 gemergt (Ancestor-Beleg), 2 ersetzt
mit Sichtungsrest, 0 unklar, 0 noch zu bearbeiten. Nach Luigis
Freigabe koennen die 14 gemergten sofort weg; die 2 ersetzten erst
nach Diff-Sichtung gegen main, damit kein Commit still verloren geht.

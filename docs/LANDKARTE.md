---
title: Landkarte
status: active
---

# Landkarte

Generiert aus `docs/agents/entscheidungsregeln.json`,
`docs/agents/invarianten.json` und
`tools/gate/registry.json`, nie von Hand editieren.
Input-Hash: `a12b253577235841`. Gate:
`tools/checks/landkarte.py --check` (#201 P1).

Jede Zahl hier ist aus ihrer SSO-Quelle gezaehlt,
keine ist von Hand gepflegt. Live-Zahlen (offene
Issues/PRs/Branches) stehen bewusst nicht in dieser
Datei: Sie kommen aus der GitHub-Live-Abfrage.
Meta #97 ist Zeiger hierher, kein Zahlen-Pflegeort.
Fortschritt wird netto berichtet (gemergt/geschlossen
gegen neu eroeffnet, blockierter Anteil benannt),
nicht als Rohzahl.

## Ebenen: SSO zu Sicht, eine Stufe

| Ebene | SSO-Eigentuemer | Abgeleitete Sicht |
|---|---|---|
| Verfassung/Gesetz | `docs/gesetz/`, `AGENTS.md` | `docs/VERFASSUNG.md` |
| Manifest | `medinix.manifest.*` | Route-Cards, Registry-Sicht |
| Entscheidungen | `docs/agents/entscheidungsregeln.json` | Register unten |
| Invarianten | `docs/agents/invarianten.json` | `docs/VERFASSUNG.md` |
| Gates | `tools/gate/registry.json` | `docs/gate-inventory.md` |
| Issues/Meta | GitHub-Live-Stand | Meta #97 als Zeiger |

## Entscheidungsregister: Lebenszyklus

Stand gezaehlt: 10 Eintraege (proposed=1, accepted=9, superseded=0); Mindest-Beweisstufen: code=0, ci=5, host=2, betrieb=3.

| ID | Status | Ersetzt durch | Beweis | Quellen |
|---|---|---|---|---|
| D1 | accepted | - | betrieb | #87, #88 |
| D2 | accepted | - | ci | #131 |
| D3 | accepted | - | ci | #92 |
| D4 | accepted | - | betrieb | #88 |
| D5 | accepted | - | betrieb | #91 |
| D6 | accepted | - | host | #59, #89 |
| D7 | accepted | - | host | #103 |
| D8 | accepted | - | ci | #148 |
| D9 | accepted | - | ci | #151 |
| D10 | proposed | - | ci | #16, #130, #132, #105, #201 |

Lebenszyklus-Regeln, vom Gate erzwungen:

- `proposed`: vorgeschlagen, noch nicht entschieden;
  schwebt nicht in PRs, steht hier im Register.
- `accepted`: entschieden und tragend.
- `superseded`: ersetzt; `superseded_by` muss auf
  einen existierenden Eintrag zeigen, nie auf sich
  selbst, Kette nie im Kreis.
- `proposed`/`accepted` haben `superseded_by: null`.
- Entscheidungstext und Grundlage stehen nur im
  Register (SSO), hier steht nur die Sicht.

## Invarianten und Gates, gezaehlt

- Invarianten: 12 (code=0, ci=10, host=1, betrieb=1); Ausnahmen mit Ablauf: 2.
- Verify-Jobs aus der Gate-Registry: fast=44, eval=45, full=60.
- Details: `docs/VERFASSUNG.md` (Invarianten),
  `docs/gate-inventory.md` (Gates).

## Beweisstufen

| Stufe | Bedeutung |
|---|---|
| code | im Repo gebaut, lokal geprueft |
| ci | in CI auf dem gemergten Stand gruen |
| host | auf dem Ziel-Host deployt und dort gemessen |
| betrieb | im laufenden Betrieb ueber Zeit bewiesen |

- `code != ci != host != betrieb`: Eine niedrigere
  Stufe beweist die hoehere nie.
- Geschlossen wird nur, wenn die Mindest-Beweisstufe
  des Issues/Eintrags erreicht und im Abschluss-
  kommentar mit Zahl/Link belegt ist.
- Jeder Bericht nennt seine Stufe (`Beweis: ci`),
  damit ein Code-Stand nie als Host-Beweis liest.

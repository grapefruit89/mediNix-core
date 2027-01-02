---
title: Orchestrator
status: active
---

# Orchestrator: ein Kern, Dekaden-Plugins, kein Daemon

Ein Einstieg für Entwickeln: `tools/orchestrator.py` entdeckt die Dekaden
50–59 aus dem Dateisystem, plant deterministisch Schritte und führt sie
sequenziell mit Laufzeitmessung aus. Er ersetzt nichts: `tools/verify.sh`
prüft weiter, `nix eval` evaluiert weiter, die Ratschen bleiben Gates.
Der Orchestrator orchestriert nur und meldet maschinenlesbar.

## Aufruf

```bash
python3 tools/orchestrator.py --dry-run --json   # Plan ohne Ausführung
python3 tools/orchestrator.py --decade 51 --json # eine Dekade
python3 tools/orchestrator.py --mode eval --json # Inventar + Eval
python3 tools/orchestrator.py --json             # Inventar + Eval + Verify
```

## Ordnung

| Ort | Verantwortung |
|---|---|
| Kern `tools/orchestrator.py` | Entdeckung, Plan, Ausführung, Zeitmessung, JSON-Bericht, Exit-Codes |
| Plugin je Dekade | Deklaration aus dem Dateisystem: Nummer, Name, Pfad, Modulzahl |
| `tools/verify.sh` | Prüf-Leiter, unverändert Eigentümer der Gates |
| `nix eval` | Eval des Stacks, wiederverwendbarer Schritt |

Regeln: kein Daemon, keine neue Abhängigkeit (nur Python-Stdlib), keine
handgepflegte Dekadenliste (Ableitung aus dem Dateisystem), deterministische
Reihenfolge, erster roter Schritt stoppt, unbekannte Dekade ist rot
(fail-closed), Bericht mit Schema-Version und Laufzeit je Schritt.

## Abgrenzung

Kein Deploy, kein Switch, kein Host-Zugriff, keine Secrets. Eval und Verify
sind lesend. Neue Dekaden-Schritte kommen als Plugin-Deklaration dazu, nicht
als neue Schicht. Verdrahtung in `verify.sh`/Registry ist bewusst nicht Teil
dieses PRs (Konfliktvermeidung), sondern Rest für den Merge-Lauf.

Refs #99, Refs #201, Refs #276, Refs #279.

# ISSUE-PROTOCOL

Verbindliches Protokoll für GitHub-Issues im mediNix-core-Repo.

## Zwei Räume

- **Scratch** = Beobachtung/Gedächtnis. Bleibt offen, auch wenn es nie umgesetzt wird.
- **TODO** = Bekenntnis mit Abnahme. Wird geschlossen, wenn die Abnahme erfüllt ist.
- **Pattern** = Meta-Ebene. Ab ≥5 Scratch-Items derselben `area` entsteht ein Muster mit einer globalen Lösung statt N Einzelfixes.
- **Learning** = dauerhafte Notiz für Verstandenes/Wissenslücken.

## Labels

| Label | Bedeutung |
|---|---|
| `kind:scratch` | Beobachtung, Frage, Idee |
| `kind:todo` | Umsetzungsauftrag mit Abnahme |
| `kind:pattern` | Muster-Review über mehrere Scratch-Items |
| `kind:learning` | Wissenslücke/Notiz |

| Area-Label | Bereich |
|---|---|
| `area:ip` | IP-/Loopback-Ableitung |
| `area:port` | Ports/Bind/Netz |
| `area:systemd` | systemd-Units/Sandbox |
| `area:nix` | NixOS-Module/Flakes |
| `area:security` | Sicherheit/Assertions |
| `area:doc` | Dokumentation |

Die Skizze hatte `area:learning` doppelt zu `kind:learning`; `area:learning` ist gestrichen.

## Pflicht

- Jedes neue Issue nutzt genau ein Template aus `.github/ISSUE_TEMPLATE/`. Freiform-Issues sind verboten.
- CLI-Weg:
  ```bash
  gh issue create --template scratch.md --title "[scratch] …" \
    --label "kind:scratch,area:ip" --body-file …
  ```
  Labels **explizit** mitgeben — die Template-Frontmatter allein reicht im CLI-Weg nicht.
- Dedupe vorher:
  ```bash
  gh issue list --label kind:scratch --state open --search "<stichwort>"
  ```
  Ähnliches Issue gefunden → kommentieren und Evidence/Related nachtragen, nicht neu anlegen.

## Rechte

- **Agent darf:** Scratch anlegen, Evidence/Related nachtragen, Pattern vorschlagen, kommentieren.
- **Nur Nutzer:** Scratch→TODO promoten, TODO/Scratch schließen, Pattern-Entscheidung treffen.

## Traceability

- TODO nennt `From: #N` (Herkunfts-Scratch/Pattern).
- Scratch nennt `resolved by TODO #Q`.
- Scratch bleibt auch nach dem Schließen als Herkunftsnachweis bestehen.

## Altbestand

- #7, #9, #11 und #12 sind vor dem Protokoll entstanden (Altformat).
- Nicht rückformatieren und nicht mit `kind:*` labeln; eine Migration erfolgt nur durch den Nutzer.

## Abgrenzung

- `docs/meta/SCRATCHBOARD.md` = Befundlog.
- GitHub-Scratchboard = `kind:scratch`-Issues.
- Root `SCRATCHBOARD.md` = Projektübersicht.
- Keine vierte Datei mit dem Namen SCRATCHBOARD anlegen.

## Guard (optional)

CI/`tools/checks` kann bei neu geöffneten Issues prüfen: genau ein `kind:*`, mindestens ein `area:*`, Pflichtabschnitte des Templates vorhanden. Nicht jetzt bauen — nur auf ausdrückliche Nutzer-Anweisung.

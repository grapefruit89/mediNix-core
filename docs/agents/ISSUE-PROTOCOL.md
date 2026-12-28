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

## Beweisstufen (#201 P1)

`code != ci != host != betrieb`: gebaut/lokal geprüft, in CI auf dem
gemergten Stand grün, auf dem Ziel-Host deployt und gemessen, im
laufenden Betrieb über Zeit bewiesen. Eine niedrigere Stufe beweist
die höhere nie.

- Jedes TODO nennt seine Mindest-Beweisstufe; geschlossen wird nur,
  wenn sie erreicht und im Abschlusskommentar mit Zahl/Link belegt
  ist (`Beweis: ci` bzw. `host`/`betrieb`).
- Jeder Bericht nennt seine Stufe, damit ein Code-Stand nie als
  Host- oder Betriebsbeweis liest (GeoIP-enforce, Offsite-Restore,
  Signal-Sharing-Deploy schließen nicht auf `code`/`ci`).
- Fortschritt netto berichten: gemergt/geschlossen gegen neu
  eröffnet, blockierter Anteil benannt — keine Rohzahl, keine
  Handzähler in Meta #97 oder Doku. Generierte Landkarte:
  `docs/LANDKARTE.md` (`tools/checks/landkarte.py --check`);
  Live-Zahlen nur per GitHub-Abfrage, Meta #97 ist Zeiger.
- Entscheidungen leben im Register
  (`docs/agents/entscheidungsregeln.json`) mit Status
  `proposed/accepted/superseded` + `superseded_by`; ein
  `proposed`-Eintrag schwebt nicht in einem PR.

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

# Wie man eine Fundstelle wiederfindet

> **Zweck:** Diese Ablage enthält geborgene Funde aus 6 Chat-Exporten (455 Anker, 2.055 Nachrichten).
> Hier steht, wie man von einem Fund zurück zur Originalstelle kommt — und wie man erkennt,
> was schon gesichtet ist.

## Die vier Dateien

| Datei | Rolle |
|---|---|
| `<NN>-<thema>.json` | **Die Blöcke.** Je Fundstelle ein Block: Entscheidung, Verwurf, Korrektur, offene Frage — mit `message_ids` als Rückweg. |
| `_NUGGETS.md` | Lesbare Liste aller Blöcke. **Generiert** aus den JSONs, nicht von Hand ändern. |
| `_CLUSTERS.md` | Cluster-Index: welche Nachrichtengruppen gesichtet wurden und was drinstand. |
| `_SEEN.json` | **Die Markierung.** Je Chat: welche Nachricht wie tief gelesen wurde, wohin das Wissen ging, und welche Anker noch offen sind. |
| `_find.py` | Werkzeug zum Nachschlagen (siehe unten). |

## Die IDs

Jede Nachricht hat in den Chunks die Form `<chatGroupId>_<n>`, z. B.
`6badf565-abf1-48d6-bfbf-27be3e10a757_433`.

- Die **Gruppen-ID** identifiziert den Chat (Kürzel = erste 8 Zeichen).
- Die **Zahl** ist die Position im Chat und steht so in jedem Block unter `message_ids`.

Die Chats:

| Kürzel | Chat | Nachrichten | Anker |
|---|---|---:|---:|
| `21528096` | Low-hanging-fruits | 404 | 86 |
| `85c7dde1` | NixHome-Audit | 191 | 26 |
| `48429a07` | Security-Audit | 168 | 34 |
| `6badf565` | Meinung-Implementierungsplan | 377 | 106 |
| `8ce5c23a` | Configuration-Critical | 440 | 130 |
| `6d472036` | Conceptual-Audit | 546 | 73 |

## Nachschlagen mit `_find.py`

```bash
cd /home/moritz/repos/mediNix-core/docs/archive/todo/blocks

# Eine Nachricht finden (Kürzel + Nummer) — zeigt Chunk, Rolle, zitierende Blöcke, Text
python3 _find.py 6badf565 433

# Ohne Kürzel: sucht in allen Chats (Nummern wiederholen sich!)
python3 _find.py 433

# Einen Block anzeigen
python3 _find.py --block 39

# Abdeckung: welche Anker sind noch offen?
python3 _find.py --status
```

## Ohne Werkzeug — der manuelle Weg

1. **Block lesen:** `blocks/39-notfallzugang-initrd.json` → Feld `source_chat` (Kürzel) und `message_ids`.
2. **Chat-Ordner:** `../_input/_chunks_v3/DeepSeek_<name>_<datum>/` (Name steht in `_SEEN.json` unter `chat_file`).
3. **Chunk bestimmen:** 25 Nachrichten je Datei, fortlaufend — `chunk-14.json` enthält z. B. 367–395.
   Oder direkt suchen: `rg -l '"<gruppen-id>_433"' ../_input/_chunks_v3/`
4. **Text lesen:** in der Chunk-Datei das Objekt mit `"id": "..._433"`.

## Was „gesichtet" heißt

`_SEEN.json` → `chats.<kürzel>.abdeckung`:

```json
{ "anker_gesamt": 34, "anker_gesichtet": 34, "anker_offen": [],
  "gesichtet": 45, "von": 168,
  "tiefe": "Kopf gelesen (175 Zeichen je Anker); Volltext bei den Block-Quellen" }
```

- `anker_offen` ist die **Arbeitsliste**. Leer = alle Anker-Nachrichten dieses Chats sind angeschaut.
- `tiefe` sagt, **wie** gelesen wurde. Ein Block aus `auszug` ist schwächer belegt als einer aus `volltext`.
- `gesichtet` zählt **alle** berührten Nachrichten, auch die ohne Optionsnamen im Umfeld (±2).

Je Eintrag: `msgs`, `status` (`volltext` / `auszug` / `anker`), `inhalt`, `ziel` (Blockdatei) — und bei
Nicht-Funden eine `bemerkung`, warum nichts daraus wurde (z. B. „überholt, im Repo vorhanden").

## Zwei Regeln, die aus Fehlern entstanden sind

1. **„Fertig" nur frisch gerechnet.** Am 2026-12-01 differierten zwei Anker-Messungen um 6 Nachrichten
   (einmal nur `assistant`, einmal alle Rollen) — zwei Chats galten dadurch zu früh als fertig.
   Deshalb steht die Regel auch in `_SEEN.json` unter `prozess`.
2. **Markierungen gehören nicht in die Rohdaten.** `_input/` ist gitignored (einzige Kopie) und die
   Chunks sind abgeleitet — sie würden beim nächsten `filter_and_chunk.py`-Lauf überschrieben.
   Die Markierung lebt deshalb hier, in Git, und überlebt ein Neu-Chunken.

#!/usr/bin/env python3
"""Fundstellen wiederfinden: message_id -> Chunk-Datei -> Text, und Block -> Quellen.

Aufrufe:
  python3 _find.py 390                 # Nachricht 390 suchen (in welchem Chat?)
  python3 _find.py 6badf565 390        # gezielt in einem Chat
  python3 _find.py --block 28          # Block 28 und seine Quellnachrichten
  python3 _find.py --status            # Abdeckung je Chat aus _SEEN.json
"""
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
TODO = HERE.parent
CHUNKS = TODO / "_input" / "_chunks_v3"
SEEN = HERE / "_SEEN.json"


def chats():
    return json.loads(SEEN.read_text(encoding="utf-8"))["chats"]


def chat_dir(prefix):
    for meta in chats().values():
        if meta["chat_group_id"].startswith(prefix):
            return CHUNKS / Path(meta["chat_file"]).name, meta
    return None, None


def find_message(prefix, number):
    d, meta = chat_dir(prefix) if prefix else (None, None)
    dirs = [d] if d else [p for p in CHUNKS.iterdir() if p.is_dir()]
    hits = []
    for chat in dirs:
        for chunk in sorted(chat.glob("chunk-*.json")):
            for msg in json.loads(chunk.read_text(encoding="utf-8")):
                if int(msg["id"].split("_")[-1]) == number:
                    text = "\n".join(c.get("content", "") for c in msg.get("contents", [])
                                     if isinstance(c, dict))
                    hits.append((chat.name, chunk.name, msg["id"], msg["role"], text))
    if not hits:
        print(f"msg {number}: nicht gefunden")
        return
    for chat, chunk, mid, role, text in hits:
        blocks = [p.stem for p in sorted(HERE.glob("*.json"))
                  if not p.name.startswith("_")
                  and number in json.loads(p.read_text(encoding="utf-8"))["message_ids"]]
        print(f"Datei   : {chat}/{chunk}")
        print(f"message : {mid}   ({role}, {len(text)} Zeichen)")
        print(f"Blöcke  : {', '.join(blocks) if blocks else '— kein Block (nur gesichtet)'}")
        print(f"Text    : {text[:400].replace(chr(10), ' ')}…")


def show_block(number):
    for p in sorted(HERE.glob(f"{number}-*.json")):
        d = json.loads(p.read_text(encoding="utf-8"))
        print(f"{p.name}\n  {d['title']}\n  Chat {d['source_chat']}, msg {d['message_ids']}")
        for k in ("decisions", "rejected", "corrections"):
            for x in d[k]:
                print(f"  {k[:4].upper()} — {x.get('statement') or x.get('idea') or x.get('to')}")
        return
    print(f"kein Block mit Nummer {number}")


def status():
    s = json.loads(SEEN.read_text(encoding="utf-8"))
    for k, c in s["chats"].items():
        a = c["abdeckung"]
        print(f"{k}  Anker {a['anker_gesichtet']}/{a['anker_gesamt']}  "
              f"markiert {a['gesichtet']}/{c['total_messages']}  offen={a['anker_offen']}")
    print(f"\n{s.get('prozess', '')}")


if __name__ == "__main__":
    args = sys.argv[1:]
    if not args:
        print(__doc__)
    elif args[0] == "--status":
        status()
    elif args[0] == "--block":
        show_block(args[1])
    elif len(args) == 1:
        find_message(None, int(args[0]))
    else:
        find_message(args[0], int(args[1]))

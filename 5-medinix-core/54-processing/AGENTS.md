# LLM Wiki: `54-processing`

> **Zweck:** Reservierte Processing-Dekade — derzeit leer, keine eigenen Module.
> SABnzbd liegt in `53-ingestion/539-sabnzbd.nix`, der Mover in `57-maintenance/570-storage.nix`.

**Status:** reserviert / derzeit leer.

**Rolle:** `processing` (Dekade 4, Anker `_4 processing`, Namensraum `medinix.processing.*`)
bleibt als Fachrolle reserviert. Dekaden ordnen Verantwortung, nicht Implementierungsart.

**Aktuell woanders:**
- Usenet-Download → [`53-ingestion/539-sabnzbd.nix`](../53-ingestion/539-sabnzbd.nix) (ADR-53)
- Storage-Tiering/Mover → [`57-maintenance/570-storage.nix`](../57-maintenance/570-storage.nix) (ADR-57)

**Nicht hier:** Skripte, CLIs oder Runtime-Werkzeuge ohne eigene Dienstidentität — die
liegen außerhalb des Dezimalbestands unter `scripting/{runtime,eval,github}/` mit
Manifest-Eigentümerbezug.

**Wenn hier ein Modul entsteht:** Nummer `541`–`549`, Anker `_4 processing`, Optionen
unter `medinix.processing.*` laut Profil; `_MAP.md` und der Abschnitt unten werden dann
von `tools/gesetz/karte.py` bzw. `tools/medinix-cli.py meta generate-docs` erzeugt.

<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->

> ⚙️ **Maschinell erzeugt** aus den NIXMETA-Headern der Module (`python3 tools/medinix-cli.py meta generate-docs`).
> **Nicht von Hand aendern** — handgepflegt ist nur der Teil **ueber** der Markierung; die Wahrheit steht in den unten verlinkten `.nix`-Dateien (`docs/CONVENTIONS.md` §1).

## Module Map

Derzeit keine eigenen Module in dieser Dekade.

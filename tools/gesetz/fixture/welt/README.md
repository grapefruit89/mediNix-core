# 5-medinix-core — der Bestand der neuen Welt

Dieser Ordner ist der **Prüfgegenstand** des Rahmens. Er wird nicht aus einem fremden
Repository kopiert, sondern nach `00-gesetz.md` **übersetzt**. Jede Datei trägt ihre
Nummer im Namen; aus ihr folgen Ordner, Port, UID und Loopback.

## Struktur

| Ordner | Rolle | Stand |
|---|---|---|
| `50-foundation/` | Ableitung, Registry | 2 Dateien |
| `51-ingress/` | Eingang (Proxy, OIDC, DNS) | 1 Datei |
| `52-security/` | Konten, Credentials, VPN, Zonen-Firewall | 4 Dateien |
| `53-ingestion/` | Eingang, Indexer, Quellen | 0 Dateien (leer) |
| `54-processing/` | Verarbeitung | 1 Datei |
| `55-core/` | Dienste, primäre Fachkonfiguration | 0 Dateien (leer) |
| `56-exposition/` | Ausgabe (Bind, UDS) | 1 Datei |
| `57-maintenance/` | Wartung, Backups | 1 Datei |
| `58-observability/` | Healthchecks, Exporter, Alerts | 0 Dateien (leer) |
| `59-guardrails/` | Assertions, Warnungen | 0 Dateien (leer) |

`_MAP.md` und `_QUELLEN.md` in diesem Ordner sind **generiert** (aus den Köpfen) — nicht von Hand bearbeiten.

Alle zehn Dekaden aus Profil §3 haben ihren Ordner. Vier davon sind noch leer — die
Dekaden `0` und `9` sind strukturell (keine Dienst-Identität), `3`, `5` und `8` warten auf
ihre Dienste.

## Regeln, die hier gelten

1. **Nur Ordner in der Wurzel.** Dateien liegen in genau einem Dekadenordner
   (Gesetz Art. 4 Abs. 4).
2. **Dokumente in Großbuchstaben** — wie diese Datei — gehören keiner Dekade und sind
   erlaubt. Sie erscheinen im Prüfer als **Hinweis**, nicht als Fehler.
3. **Kein Container, kein Unraid** (Gesetz §7, AGENTS Regel 9).
4. **Ein Kopf, eine Identität, eine Formelstelle.** Die Formel steht in
   `50-foundation/500-ableitung.nix` und nirgends sonst.

## Prüfen

```bash
python3 "/home/moritz/Schreibtisch/Nix OS Ground Truth/tools/pruefer.py" --mit-auswertung
```

Form (A0–A11) und Auswertbarkeit in einem Lauf. Exit 0 = grün, 1 = rot, 2 = offene
Freigabe.

Der Bestand ist der Beweis, dass das Gesetz trägt — nicht umgekehrt.

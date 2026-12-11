---
id: module-pages
title: Modulseiten — Vorlage und Regel
status: active
last_reviewed: 2026-12-11
---

# Modulseiten — wann eine Seite lohnt

# Module — eine Seite pro Dienst

Diese Ebene beantwortet **warum**, nicht **was**. Den Code liest man in der `.nix`-Datei;
hier steht, was man beim Ändern wissen muss und was nicht im Code steht.

## Abgrenzung (damit nichts doppelt gepflegt wird)

| Frage | Ort |
|---|---|
| Was macht der Dienst technisch? | `58-observability/582-gatus.nix` |
| Welche Rolle hat die Domäne? | `58-observability/AGENTS.md` — generiert aus den NIXMETA-Headern |
| Warum ist es so entschieden? | `docs/adr/ADR-58-observability.md` |
| Wie greifen die Schichten 50–59 ineinander? | `docs/arch/` |
| **Warum nicht der naheliegende Weg? Welche Fallstricke? Was hängt woran?** | **hier** |

## Wann eine Seite entsteht

Nicht für jede Datei. Eine Seite lohnt, wenn mindestens eines zutrifft:

- es gibt eine bewusste Abweichung von der naheliegenden Lösung
  (Beispiel: `services.gatus` wird nicht benutzt, siehe [`58-observability/README.md`](../5-medinix-core/58-observability/README.md)),
- eine Reihenfolge ist nicht egal (Manifest vor Endpunkt),
- ein Fehler ist still — der Build bleibt grün, aber der Dienst fehlt im Dashboard.

**Der Musterfall ist [`58-observability/README.md`](../5-medinix-core/58-observability/README.md).** 46 Module und 1 Seite ist der
richtige Anfang — nicht 46. Eine neue Seite entsteht erst, wenn ein Agent an dieser
Stelle nachweislich falsch abbiegt.

## Aufbau

Die Vorlage unten kopieren, sieben Abschnitte füllen, Datei nach der
Modul-ID benennen (`582-gatus.md`).

## Pflege

Der Index in [`INDEX.md`](INDEX.md) wird als SSoT gepflegt (Zero Derivation: Handarbeit ohne abgeleitete Generatoren).

---

## Vorlage

# <ID> — <Dienst>

**Datei:** `<pfad>.nix` · **Nummer:** <NNN> → Port/UID <NNN>0 · **ADR:** `ADR-<dekade>-<slug>.md`

## 1. Zweck

Ein Satz. Was wäre ohne den Dienst kaputt?

## 2. Warum nicht der naheliegende Weg

Welche Option oder welches Upstream-Modul wurde verworfen, und warum. Belegstelle als
`datei:zeile`. Wenn nichts verworfen wurde: „keine Abweichung" — und den Abschnitt kurz halten.

## 3. Architektur-Muster

Rolle im Rahmen (Manifest-Konsument, Ingress-Organ, Engine-Kunde …), Besitzverhältnisse
(`ownsAccount`), wie die Unit entsteht (Factory, eigener Block, `mkMerge`).

## 4. Fallstricke

| Fallstrick | Wirkung | Schutz |
|---|---|---|
| … | bricht still / bricht laut | Assertion `datei:zeile` / keiner (bewusst) |

## 5. Abhängigkeiten

Was das Modul liest, was es **nicht** liest. Gerichtet: Quelle → Ableitung
(ADR-040). Keine Gegenrichtung.

## 6. Prüfen

Die Befehle, mit denen man den Ist-Zustand belegt. Kein „sollte", kein „vermutlich".

```bash
systemctl show <unit> -p User -p DynamicUser -p StateDirectory
ss -ltnp | grep <port>
```

## 7. Offene Fragen

Was ungeprüft ist. Mit **ungeprüft** markieren und die Gegenprobe nennen, nicht raten.

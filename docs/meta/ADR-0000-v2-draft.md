---
id: "0000"
title: "Decimal Framework — the Constitution of the Numbering Scheme (v2.2 Debate Draft)"
domain: 00
status: draft
complexity: 2
last_reviewed: 2026-11-28
tags:
  - constitution
  - decimal-framework
  - numbering
  - upg
  - fractal-architecture
  - semantic-anchors
  - red-team-debate
links:
  adr: ADR-0000
  active: /home/moritz/repos/mediNix-core/docs/adr/ADR-0000-dezimalrahmen-verfassung.md
  anchors: /home/moritz/repos/mediNix-core/docs/anchors/README.md
---

> # ⚠ CONSTITUTION DRAFT (v2.2) — Das sichtbare Red-Teaming- & Brainstorming-Protokoll
> **Aktive Verfassung:** Bleibt 100 % unberührt in `Nobara-PC: /home/moritz/repos/mediNix-core/docs/adr/ADR-0000-dezimalrahmen-verfassung.md`.
> **Dieser Entwurf (v2.2):** Macht den architektonischen Kampf zwischen **DeepSeek (Idee/Fleiß)** und **Red-Team Gatekeeper (Falsifikation/Zerstörungsversuch)** direkt im Text sichtbar!
> Alle Kommentare sind als **Obsidian-Callouts** formatiert, damit sie in Obsidian sofort ins Auge springen.

# ADR-0000 (v2.2): The Decimal Framework

Ein Nummerierungsschema, das **auf jeder Ebene dasselbe bedeutet** — von der Systemwurzel über die Modulordner bis hinab in die internen Sektionen einer einzelnen `.nix`-Datei.

---

## 1. Two-Level Tree & Meaningful Isomorphism

```
Level 1 (Macro / Container)   2-stellig   00 · 10 · 20 · … · 90    Struktur, Domänen & Dekaden
Level 2 (Leaf / Module)       3-stellig   511 · 512 · … · 589      Konkrete Dienstmodule
Level 3 (Micro / File Block)  1-stellig   .0 · .1 · .2 · … · .9    Feste interne Modul-Kapitel
Derived (Runtime)             4-stellig   5110 · 5120 · … · 5890   Port / UID / UPG-GID (KEINE Ordnerebene!)
```

### §1.1 Ableitungsregel (deterministisch)

| Ebene | Ziffern | Bedeutung | Beispiel |
|---|---|---|---|
| Projekt | 1. Ziffer | Namespace / Projektraum (`5` = mediNix, `4` = Docs, `1` = devNIX) | `5` = mediNix |
| Slot-Ordner | 1.–2. Ziffer | **Zehnerstelle der Dienstnummer wählt den Ordner** | `511` → `51-ingress/` |
| Dienst | 3 Ziffern | eindeutige Dienstnummer im Slot | `511-caddy.nix` |
| Laufzeit | 4 Ziffern | `Dienstnummer × 10` | `5110` = Port / UID / GID |

> [!NOTE] 💡 DEEPSEEK-INTERPRETATION (Spielräume & Ideen)
> **These:** Die Ziffernfolge ist ein reiner mathematischer Adressraum. Jeder Entwickler und jeder Agent kann aus einer dreistelligen Zahl sofort den Ordner, den Port, die UID und die UPG ableiten, ohne Dokumentation zu lesen.

> [!CAUTION] 🚨 RED-TEAM FALSIFIKATION (Gatekeeper-Angriff R6 / R9)
> **Angriff 1 (Mathematischer Fehler):** DeepSeek hatte in v2.0 behauptet: *„1. Ziffer = Dekade (mittlere Wertschöpfung)“*. Das ist falsch! Die 1. Ziffer ist das **Projekt** (`5000` = mediNix Shared GID). 
> **Angriff 2 (Reale Kollision im Code):** Die Behauptung, die Zehnerstelle wähle eindeutig die Datei, bricht im aktuellen Code: `513-ddns.nix` und `513-router-adapter-speedport.nix` teilen sich dieselbe ID `513`!
> **Angriff 3 (Kapazitätsgrenze):** Bei 8 aktiven Dekaden (1..8) und 9 Diensten (1..9) existieren exakt **72 Slots pro Projekt** (648 global). Der höchste Port ist `9890` (sicher unter Linux 32768).

> [!TIP] 🛡️ SYNTHESE & SCHLICHTUNG
> Die Ziffernhierarchie bleibt strikt: **1. Ziffer = Projekt, 2. Ziffer = Dekade, 3. Ziffer = Dienst**. Die `513`-Dublette muss auf dem Scratchboard als Bug erfasst und auf `513` und `514` aufgeteilt werden.

---

### §1.3 Fraktales Ordnungsprinzip (Universelle Isomorphie)

1. **Makro-Ebene (Ordner `50`..`59`):** Ordnet das Repository entlang der funktionalen Kette von **Foundation (`.0`)** bis **Guardrails (`.9`)**.
2. **Mikro-Ebene (Datei-Sektionen `.0`..`.9`):** Jede einzelne `.nix`-Dienstdatei spiegelt dieselbe Dramaturgie wider. Wer eine Datei öffnet, findet dieselben 10 Funktionsbereiche in identischer Reihenfolge.

> [!NOTE] 💡 DEEPSEEK-INTERPRETATION (Die Buch-Metapher)
> Ein Modul soll sich lesen wie ein Buch: Einband (`.0`), Haustür (`.1`), Tresor (`.2`), Zulauf (`.3`), Vorbereitung (`.4`), Hauptprozess (`.5`), Schnittstellen (`.6`), Speicher (`.7`), Pulsmesser (`.8`), Notbremse (`.9`). Keine gewürfelten Seiten mehr!

> [!CAUTION] 🚨 RED-TEAM FALSIFIKATION (Gatekeeper-Angriff R1 / R2)
> **Angriff 1 (Kategoriefehler):** Makro-Slot 0 ist ein **Container** (Ordner mit 10+ Dateien). Mikro-Slot 0 ist ein **Concern** (Code-Abschnitt in einer Datei). Das ist mathematisch keine „Isomorphie“ (Bijektion), sondern eine **strukturelle Analogie**. Wer Isomorphie behauptet, baut auf einer philosophischen Lüge.
> **Angriff 2 (Kein MECE):** Security (`.2`), Observability (`.8`) und Guardrails (`.9`) sind **Querschnittsbelange** (Cross-cutting Concerns). Sie sind nicht trennscharf (MECE) sequenziell anordenbar.

> [!TIP] 🛡️ SYNTHESE & SCHLICHTUNG
> Wir senken den hochtrabenden Begriff „Isomorphie“ ab auf **„Fraktale Heuristik / Strukturelle Analogie“**. Wir bekennen uns ehrlich dazu: Das System besteht aus einem **Schutzrahmen** (`.0, .1, .2` und `.8, .9`) und einem inneren **Wertstrom** (`.3, .4, .5, .6, .7`).

---

## 2. Universal Functional 10-Slot Taxonomy (Kanonische Rollen)

| Slot | Kanonische Rolle | Universal Function | Echter Semantic Anchor (Katalog) | Makro (Ordner) | Mikro (Datei-Sektion) |
|:---:|---|---|---|---|---|
| **`.0`** | **Foundation** | Typen, Options-Vertrag, Registry, Baseline | `SSOT` · `Clean Architecture` | `50-core/` | **Vertrag:** nixmeta, Signatur, `let … in`, `options.*` |
| **`.1`** | **Access** | Erreichbarkeit: DNS, TLS/ACME, Reverse-Proxy, Auth | `GoF-Proxy` · `GoF-Facade` | `51-ingress/` | **Tür:** VHost, Port-Bindung, Caddy-Integration |
| **`.2`** | **Security** | Durchsetzung: Firewall, VPN, Credentials, Sandbox | `Defense in Depth` · `Least Privilege` · `STRIDE` | `52-security/` | **Tresor:** Hardening-Profil, `LoadCredentialEncrypted` |
| **`.3`** | **Ingestion** | Zulauf: Quellen, Scanner, Indexer, Seed-Daten | `Hexagonal Architecture (Adapters)` · `EIP` | `53-acquisition/` | **Zulauf:** Seed-Dateien, Config-Templates, Defaults |
| **`.4`** | **Processing** | Umformung: Build, Download, Mover, Pipelines | `Unix Philosophy` · `Twelve-Factor App` | `54-processing/` | **Vorbereitung:** `preStart`, Environment-Aufbereitung |
| **`.5`** | **Application** | Nutzlast: Der eigentliche Dienstprozess | `Domain-Driven Design (DDD)` | `55-playback/` | **Lauf:** `ExecStart`, Service-Definition, Unit-Kern |
| **`.6`** | **Exposition** | Endpunkte: UDS-Sockets, IPC, Shared Sockets | `Hexagonal Architecture (Ports)` · `Postel's Law` | `56-exposition/` | **Schnittstelle:** UDS `/run/…`, Inter-Dienst-Pfade |
| **`.7`** | **Lifecycle** | Verwahrung: Storage, Backup, Checkpoints, GC | `GoF-Memento Pattern` · `CAP Theorem` | `57-maintenance/` | **Speicher & Erhalt:** `StateDirectory`, Mounts, Backup |
| **`.8`** | **Observability** | Rückmeldung: Logs, Metriken, Healthchecks, Alarme | `Site Reliability Engineering (SRE)` · `Andon` | `58-observability/` | **Puls:** Health-Path, Gatus, Monitoring-Manifest |
| **`.9`** | **Guardrails** | Invarianten: Build-Abbruch, AST-Gates, Assertions | `Design by Contract` · `Poka-Yoke` · `Jidoka` | `59-guardrails/` | **Notbremse:** `assertions = [ ... ]` |

> [!NOTE] 💡 DEEPSEEK-INTERPRETATION (Kanonische Umbenennung)
> **Idee:** Um 100 % sprachliche Reinheit zu erreichen, sollten wir die 5 ungenauen Ordner umbenennen:
> `50-core` $\rightarrow$ `50-foundation`, `51-ingress` $\rightarrow$ `51-access`, `53-acquisition` $\rightarrow$ `53-ingestion`, `55-playback` $\rightarrow$ `55-application`, `57-maintenance` $\rightarrow$ `57-lifecycle`.

> [!CAUTION] 🚨 RED-TEAM FALSIFIKATION (Gatekeeper-Veto R7)
> **STOPP! KAMIKAZE-ANGRIFF!**
> Der Gatekeeper hat den physischen Explosions-Radius dieses Renames im echten Code gemessen:
> * Zerschlägt [`default.nix:80`](file:///home/moritz/repos/mediNix-core/default.nix#L80)
> * Zerschlägt **66 relative `import ../5X-*`-Pfade**
> * Zerschlägt [`flake.nix`](file:///home/moritz/repos/mediNix-core/flake.nix) an 9 Stellen
> * Zerschlägt **56 Modul-YAML-Header**
> * Zerschlägt **77 Stellen in CI-Skripten** und **61 Tasks** in `tasks.json`
> **Urteil:** *„Null Laufzeitgewinn, maximaler Zerstörungsradius. Verstoß gegen Chesterton's Fence und YAGNI.“*

> [!TIP] 🛡️ SYNTHESE & SCHLICHTUNG (Die Rettung: Rollenname ≠ Ordnername)
> Wir wenden die bewährte v1-Verfassungsregel an: **„Rollenname ≠ Ordnername“**.
> In der Architektur und im Kopf heißen die Rollen `Access`, `Foundation` und `Lifecycle`. 
> Auf der Linux-Festplatte bleiben die Ordner unverändert `50-core/`, `51-ingress/`, `57-maintenance/`. 
> Null kaputte Pfade, null Risiko, 100 % mentale Klarheit!

---

## 3. Die fraktale Modul-Dramaturgie (Mikro-Ebene im Code)

```nix
# ═══ .0 FOUNDATION ═══
# nixmeta-Header, Argumente, let ... in, options.medinix.<svc> Deklaration

# ═══ .1 ACCESS ═══
# VHost-Eintrag, Ingress-Bindung, Caddy-Regeln

# ═══ .2 SECURITY ═══
# Hardening-Profil, Capabilities, systemd-creds

# ═══ .3 INGESTION ═══
# Seed-Dateien, Config-Templates

# ═══ .4 PROCESSING ═══
# preStart-Skripte, EnvironmentFile

# ═══ .5 APPLICATION ═══
# ExecStart, eigentlicher Daemon-Start

# ═══ .6 EXPOSITION ═══
# UDS-Sockets (/run/...), IPC-Pfade

# ═══ .7 LIFECYCLE ═══
# StateDirectory, tmpfiles.rules, BindPaths, Backup-Hooks

# ═══ .8 OBSERVABILITY ═══
# Healthcheck-URL, Gatus, Metriken

# ═══ .9 GUARDRAILS ═══
# Fail-Closed Assertions
```

> [!NOTE] 💡 DEEPSEEK-INTERPRETATION (Die Leere-Kapitel-Invariante)
> **These:** Wenn ein Dienst keine Sockets oder keine Secrets hat, wird der Block nicht gelöscht, sondern bleibt als auskommentierte Syntax-Vorlage (`# LoadCredentialEncrypted = ...`) stehen. Das dient als eingebautes Cheat Sheet direkt im Code.

> [!CAUTION] 🚨 RED-TEAM FALSIFIKATION (Gatekeeper-Angriff R4 / R5)
> **Angriff 1 (Kognitiver Müll & Bloat):** Wenn wir Nicht-Daemons (wie `500-host-baseline.nix`, `518-landingpage.nix`, `519-guardrails.nix`) zwingen, alle 10 Kapitel mitzubringen, erzeugen wir **~450 Zeilen toten Textballast**. Das zerstört *Locality of Behaviour* und *KISS*.
> **Angriff 2 (Poka-Yoke-Theater):** Das Skript `tools/check_module_layout.py` existiert noch gar nicht! Eine Invariante im Gesetzestext zu behaupten, die von keinem Tool überwacht wird, ist reines Theater.

> [!TIP] 🛡️ SYNTHESE & SCHLICHTUNG
> 1. **Geltungsbereich schärfen:** Die 10-Kapitel-Pflicht gilt **ausschließlich für ausführbare Dienst-Module (Daemons)**, niemals für reine Konfigurations- oder Guardrail-Dateien!
> 2. **Erst bauen, dann proklamieren:** Die Regel wird erst zur Verfassungspflicht erhoben, wenn das Python-Prüfskript `check_module_layout.py` in `tools/` real existiert und in CI läuft.

---

## 4. Vollständige Rekapitulation der v1-Verfassungsgarantien

Um den vom Gatekeeper aufgedeckten Verlust von Verfassungsrechten zu heilen, gelten folgende Abschnitte aus ADR-0000 v1 unantastbar fort:

1. **Die 4 harten Engine-Invarianten:**
   * **I1:** $100 \le \text{num} \le 999$
   * **I2 (Keine Dekaden-Null-Daemons):** $\text{num} \bmod 10 \neq 0$
   * **I3 (Keine Foundation-Daemons):** $\lfloor\text{num}/10\rfloor \bmod 10 \neq 0$
   * **I4 (Keine Guardrail-Daemons):** $\lfloor\text{num}/10\rfloor \bmod 10 \neq 9$
2. **Die UPG-Formeln:**
   * $\text{Port} = \text{UID} = \text{Primary-GID} = \text{num} \times 10$
   * $\text{Shared-GID} = \lfloor\text{num}/100\rfloor \times 1000 = 5000$ (`media`)
3. **Die bewiesenen Schranken:**
   * Kollision zwischen `5000` und Dienst-UIDs ist mathematisch ausgeschlossen ($\text{UID}_{\min} = 5110 > 5000$).
   * Interne Ports liegen immer im Bereich $5110 \le \text{Port} \le 5890$ (niemals privilegiert $<1024$, niemals dynamisch $>32768$).
4. **Die Host-Boundary (§6):**
   * Strikte Isolation gegen Fremdsysteme (`nix-hermes`).
5. **Datei-Klassifikation (§14):**
   * Nicht-Modul-Dateien (Tools, ADRs, Metadaten) behalten ihre verfassungsmäßige Legitimation.

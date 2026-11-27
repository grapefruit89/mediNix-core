---
id: "ADR-571"
title: "SQLite als Standard-Datenbank-Architektur, NVMe-WAL-Tuning & MCP-Schnittstelle"
domain: 57
status: active
complexity: 2
last_reviewed: 2026-11-27
tags:
  - sqlite
  - storage
  - maintenance
  - tuning
  - mcp
anchors:
  - simplicity-first
  - deep-modules
  - least-privilege
  - defense-in-depth
  - site-reliability-engineering
links:
  adr: ADR-0000 (Dezimalrahmen), ADR-570 (Storage-Tiering)
---

# ADR-571: SQLite als Standard-Datenbank-Architektur, NVMe-WAL-Tuning & MCP-Schnittstelle

## Kontext
Im mediNix-Stack (Sonarr, Radarr, Prowlarr, SABnzbd, Pocket-ID, Navidrome) fallen persistente Status- und Bibliotheksdaten an. In Multi-Node- oder Enterprise-Setups wird hierfür häufig ein dedizierter PostgreSQL- oder MySQL-Daemon betrieben. In einem lokalen Single-Node-Homelab erzeugt dies jedoch unnötige Prozessgrenzen, Netzwerk-Sockets, Authentifizierungs-Overhead und RAM-Verbrauch.

Gleichzeitig neigen Standard-SQLite-Instanzen unter hoher I/O-Last (Bibliotheks-Scans, parallele Importer) im Standard-Rollback-Journal zu Concurrency-Problemen (`database is locked`) und Write-Amplification.

## Entscheidung

### 1. Embedded SQLite als alleinige Datenbank-Architektur (**`simplicity-first`**, **`deep-modules`**)
- **Keine separaten Datenbank-Daemons:** mediNix verzichtet ausnahmslos auf Netzwerk-Datenbanken (kein PostgreSQL, kein MySQL/MariaDB).
- **Prozessgebundener State:** SQLite-Datenbanken residieren direkt im jeweiligen systemd `StateDirectory` des Dienstes (`/var/lib/...`).
- **Sicherheits-Isolation (**`least-privilege`**):** Keine TCP-Ports, keine shared Sockets und kein geteilter Daemon-User. Der Dienst greift per Dateideskriptor ausschließlich auf seine eigene Datenbank zu.

### 2. NVMe-optimiertes WAL-Tuning & Dual-Timer (**`site-reliability-engineering`**, **`defense-in-depth`**)
Alle SQLite-Datenbanken auf Tier 1 (NVMe) werden über `57-maintenance/571-sqlite-wal.nix` mit standardisierten, hochperformanten PRAGMAs betrieben:
```sql
PRAGMA journal_mode = WAL;
PRAGMA synchronous = NORMAL;
PRAGMA cache_size = -64000;            -- 64 MB Cache
PRAGMA temp_store = MEMORY;
PRAGMA mmap_size = 536870912;          -- 512 MB Memory-Mapped I/O
PRAGMA journal_size_limit = 134217728; -- 128 MB WAL-Limit
PRAGMA wal_autocheckpoint = 2000;
PRAGMA busy_timeout = 10000;           -- 10 Sekunden Wartezeit bei Concurrency
```

Zur Vermeidung ausufernder WAL-Dateien gilt eine **Dual-Timer-Strategie**:
1. **Passiver Checkpoint (alle 45 Minuten):** `PRAGMA wal_checkpoint(PASSIVE);` — konsolidiert Transaktionen ohne Read/Write-Locks zu blockieren.
2. **Heavy Truncate & Optimize (täglich 04:00 Uhr):** `PRAGMA wal_checkpoint(TRUNCATE); PRAGMA optimize; PRAGMA ANALYZE;` — bereinigt fragmentierte Seiten und aktualisiert den Query-Planer.

### 3. Native MCP-Schnittstelle & Volltext-Suche
Für Wartungs-, LLM- und Analyse-Aufgaben wird als kanonischer MCP-Server `neverinfamous/db-mcp` (ehemals `sqlite-mcp-server`) herangezogen:
- Feste Integration von **FTS5** (Full-Text Search) und Vector-Erweiterungen (`sqlite-vec`), ohne manuelles Laden von shared libraries.
- Läuft als gehärtete native systemd-Unit (kein Docker).
- Ermöglicht Read-Only-Diagnosen und Volltextsuche über Mediendatenbanken ohne Unterbrechung der Produktivdienste.

## Konsequenzen
- **Vorteile:**
  - 4- bis 10-facher Schreibdurchsatz bei parallelen Bibliotheks-Scans, keine `database is locked`-Fehler mehr.
  - Sequentielle Schreibvorgänge im WAL schonen die NVMe-Lebensdauer.
  - Minimale Angriffsfläche: 0 offene Datenbank-Ports auf dem Host.
- **Invariante:**
  - WAL- und SHM-Dateien (`-wal`, `-shm`) müssen zwingend auf demselben nativen POSIX-Dateisystem wie die `.db` liegen (strikte Ablage auf Tier 1 NVMe, niemals über MergerFS-FUSE).

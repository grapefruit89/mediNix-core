---
id: "ADR-57"
title: "Maintenance: Storage, SQLite, Backup und Aufräumen"
domain: 57
status: active
complexity: 3
last_reviewed: 2026-12-11
links:
  adr: ADR-0000, ADR-0003
supersedes: [ADR-570, ADR-543, ADR-571, ADR-576, ADR-578]
---

# ADR-57: Maintenance: Storage, SQLite, Backup und Aufräumen

> **Dekaden-ADR.** Diese Datei buendelt alle Entscheidungen der Dekade 57
> (`5-medinix-core/57-maintenance/`). Die frueheren Einzel-ADRs sind als Abschnitte
> erhalten; ihre IDs bleiben ueber explizite Anker (`#adr-<nummer>`) auffindbar.
> Inhaltlich unveraendert — nur eine Gliederungsebene tiefer eingeordnet.

## Inhalt

- [ADR-570 — Storage-Tiering: 3-Tier-Modell, XFS-JBOD, MergerFS](#adr-570)
- [ADR-543 — Cold-Archive-Tiering: Piggyback-Mover](#adr-543)
- [ADR-571 — SQLite als Standard-Datenbank (NVMe-WAL)](#adr-571)
- [ADR-576 — Backup: Datenklassifizierung A/B/C und Restic](#adr-576)
- [ADR-578 — Drift Detection und Orphan Cleanup](#adr-578)

---

<a id="adr-570"></a>
## ADR-570 — Storage-Tiering: 3-Tier-Modell, XFS-JBOD, MergerFS

### Kontext
Zwei Ebenen: **physisch** (der Host mountet die Platten, `fileSystems."/mnt/hdd01"` …) und
**logisch** (die Medienablage, die alle Dienste gemeinsam nutzen: `mediaRoot`, `downloadDir`, `metadataDir`).

### Entscheidung

#### 1. Dateisystem & JBOD (Tier 3)
- **XFS** als Workhorse fuer mechanische Medienplatten: Extent-B-Trees fuer 2-70 GB sequentielle Dateien, O(1)-`statfs`, kein `resize2fs -M`-Bedarf.
- **Kein RAID, kein ZFS, kein btrfs-COW:** Stirbt eine Platte im JBOD, sind ausschliesslich deren ganze Dateien weg; MergerFS liefert nahtlos den Restbestand.
- **Verbindliche Host-Mount-Optionen (`recommended.mountOptions.hdd`):**
  - `noatime`: verhindert atime-Schreibzugriffe beim Lesen nach 24h (kein unnoetiges Plattenaufwecken).
  - `/dev/disk/by-label/...`: niemals flüchtige `/dev/sdX`-Namen.
  - `nofail` + `x-systemd.device-timeout=10s`: ein fehlendes JBOD-Laufwerk blockiert niemals den Boot.

#### 2. Geschaerftes 3-Tier-Modell (lebensdauer- statt geraetebasiert)
- **Tier 1 (NVMe — State):** OS, `/var/lib`, SQLite WAL, `metadataDir` (Jellyfin-Metadaten/Artwork mit `SaveArtworkIntoMovieFolders: false`, `*arr` MediaCover) -> **0 HDD-Wakes beim Browsen**.
- **Tier 2 (SATA SSD — Transient Scratch):** `downloadDir` (SABnzbd PAR2/Entpacken) + temporäres Staging vor Write-Batching.
- **Tier 3 (SATA HDD JBOD — Library):** Große MKVs (> 1-2 GB) **und statische Audiobooks** (`audiobooks` sind langlebige Bibliotheksdaten und gehoeren niemals in eine SSD-Drain-Zone).

#### 3. Vereinfachung `570-storage.nix` & Poka-Yoke
- **Zentraler Schalter `storage.mode`:** Explizite Umschaltung zwischen `"single-disk"` (`backends = {}`) und `"tiered"` (erfordert strikt `{ hot; cold; }`).
- **Poka-Yoke-Riegel gegen HDD-Wakes:** `storage.metadataDir` und `storage.downloadDir` duerfen niemals auf `backends.cold` (Tier 3) zeigen (Compile-Time-Assertion).
- **Runtime Pre-Flight Check:** `medinix-storage-preflight.service` prueft beim Booten ueber `/sys/block/.../queue/rotational`, ob Metadaten/Scratch versehentlich auf mechanischen HDDs gemountet sind.
- Verzeichnisse (`movies`, `series`, `books`, `audiobooks`, `music`) mit Modus **2775** (`SetGID`, Gruppe `media` GID 5000).

#### 4. MergerFS-Politik (`recommended.mountOptions.mergerfs`, ersetzt `cache_dirs`)
- `category.create=ff` (erste Branch = SSD zuerst; nicht `mfs`, sonst landen neue Downloads auf der schlafenden HDD).
- `moveonenospc=mfs`, `minfreespace=50G` (XFS B-Tree-Fragmentierung vermeiden).
- `cache.readdir=true`, `cache.entry=30`, `cache.negative_entry=30`, `cache.statfs=30`, `cache.symlinks=true`, `dropcacheonclose=true` ersetzen Userspace-`cache_dirs` im Kernel-Cache (ergänzt durch `EnableRealtimeMonitor: false` in Jellyfin und Ausschluss von `/mnt` in `updatedb`/`plocate`).
- **Caveat:** Out-of-Band-Verschiebungen des Movers (`B -> C`) invalidieren `cache.readdir` nicht sofort; im Mediabox-Betrieb unkritisch, da Jellyfin über Event-Push statt inotify auf dem Union-Tree aktualisiert wird.

#### 5. Spindown-Garantie & Deferred Deletion Queue (**`site-reliability-engineering`**, **`defense-in-depth`**)
- **Das Spindown-Dilemma:** Lösch- und Unlink-Operationen durch Dienste (z. B. Radarr/Sonarr bei Upgrade eines Medienfiles oder User-Löschung in Jellyfin) würden schlafende HDDs (Tier 3) für eine 10-Millisekunden-Metadaten-Operation aufwecken (Spindown-Zyklus unterbrochen, mechanischer Verschleiß).
- **Asynchrones Löschen via SSD-Queue (**`poka-yoke`**):**
  - Medien-Löschaufträge auf Tier 3 werden als Null-Byte-Marker (`.defer-delete-<hash>`) auf der schnellen Scratch-SSD (Tier 2) registriert.
  - Das physische `unlink` auf der mechanischen Festplatte erfolgt erst, wenn die Zielfestplatte durch einen regulären Lesezugriff ohnehin aktiv ist (`hdparm -C` meldet `active/idle`, nicht `standby`) oder gebündelt während des planmäßigen nächtlichen Mover-Laufs.
  - 100% HDD-Spindown-Garantie während des gesamten Tagesbetriebs.

### Konsequenzen
- Composition Boundary bleibt strikt gewahrt: der Host besitzt die physischen Mounts und die FUSE-Union, das Flake prueft Konsistenz und legt die Verzeichnisstruktur an.
- `cache.readdir`-Staleness nach Out-of-Band-Mover-Laeufen ist dokumentierter Trade-off.

---

<a id="adr-543"></a>
## ADR-543 — Cold-Archive-Tiering: Piggyback-Mover

**Nummern-Hinweis:** Der Mover lag urspruenglich in Dekade 54 (`543-mover.nix`). Der Code lebt heute in `5-medinix-core/57-maintenance/570-storage.nix`; die Entscheidung steht deshalb hier.

### Kontext
Der einzige legitime Grund für den Mover in einem Tiered-Setup ist **Write-Batching**: mehrere Importe am Tag bündeln und erst wegschreiben, wenn die Archiv-HDD ohnehin läuft und gerade nicht gestreamt wird. Ein naiver Mover weckt bei jedem Download-Event die HDD, zerreisst Releases in Einzeldateien (`.mkv` auf HDD, `.srt`/`.nfo` auf SSD) oder verursacht durch Vollgas-Writes Head-Thrashing während Jellyfin-Streams.

### Entscheidung
- **Strikte Video-Whitelist statt Junk-Transfer:** Der Mover (`543-mover.nix`) verschiebt ausschließlich große Videocontainer (`.mkv`, `.mp4`, `.avi`, `.m4v`, `.ts` mit `-size +100M`, konfigurierbar via `medinix.mover.minFileSize`) unter Beibehaltung der Verzeichnisstruktur. Klein- und Begleitdateien (`.nfo`, `.txt`, `.sfv`, `.srr`, `.jpg`, `.png`, `.log`, `.parts`, Samples `< 100M`) sowie **Audiobooks** (`moveAudiobooks = false` Default) verbleiben dauerhaft auf Tier-B (SSD); MergerFS vereint beide Tiers nahtlos in derselben Ordneransicht.
- **4-Gate-Pipeline (strikte Reihenfolge gegen unnötige HDD-Wakes):**
  1. **Gate 1 (Pfade & Mount-Schutz):** `stagingDir != archiveDir`, Ziel-Mountpoint != `/`, Ziel ist physischer Mount (`!= fuse.mergerfs`). 0 HDD-I/O.
  2. **Gate 2 (Füllstand & Vorrat auf SSD):** `free >= minFreeGb` oder keine Kandidaten auf SSD -> sofort `exit 0`. 0 HDD-I/O.
  3. **Gate 3 (Piggybacking via `hdparm -C`):** Bei `free >= criticalFreeGb` wird die HDD **niemals** geweckt; nur wenn `active/idle` gemeldet wird, geht es weiter. Erst unterhalb `criticalFreeGb` (Fail-Closed ENOSPC-Schutz) erfolgt ein geloggter `WAKE`.
  4. **Gate 4 (I/O-Contention / Playback-Schutz):** Prüft `/sys/block/<disk>/stat` (`in_flight > 0` oder Lese-Sektoren-Delta seit letztem Tick > `idleReadThresholdKb`). Dreht die HDD (`active/idle`), aber Jellyfin liest aktiv, verschiebt der Mover den Lauf auf das ruhige Spindown-/Pufferfenster nach dem Film.
- **I/O-Priorisierung:** `IOSchedulingClass = "idle"` (`ionice -c 3`) + `Nice = 19`, damit Lesezugriffe im Kernel-Scheduler jederzeit Vorrang haben.
- **Monotoner Piggyback-Ticker statt `PathChanged`:** `systemd.timers.mediNix-mover` (`OnUnitInactiveSec = piggybackInterval`, Default `5m`) ohne `cron` und ohne `systemd.path`-Sturm (`StartLimitBurst`-Ausfälle beim SABnzbd-Entpacken).

### Datenintegritaet & Poka-Yoke
- **Fail-Closed Optionen:** `stagingDir` und `archiveDir` haben `default = null` und Compile-Time-Assertions verbieten `backends.hot`/`.cold`-Wurzeln sowie Überlappung mit `storage.metadataDir`.
- **Atomares Veroeffentlichen außerhalb der Union:** Kopie mit `cp -a --reflink=auto` in `$ARCHIVE_MNT/.mover-tmp` (gleiches XFS, außerhalb des MergerFS-Branches), `sync -f` vor `mv -T`, erst danach `rm -rf` der Quelle.
- **Kein Subshell-Trap-Bug:** Iteration per Prozesssubstitution `< <(find ... | sort -z)`, sodass `trap cleanup EXIT INT TERM` die aktive Temp-Kopie im Parent sieht; Altlasten in `.mover-tmp` werden erst nach Passieren aller Gates abgeräumt (0 HDD-Wake).

### Konsequenzen
- Hauswirtschaft weckt die HDD im Normalbetrieb niemals (nur nutzerinitiierte Wiedergabe/Importe wecken; Ausnahme `criticalFreeGb`).
- Während laufender Jellyfin-Wiedergabe bleibt der Mover still; das ideale Fenster ist das Spindown-Verzögerungsfenster nach Filmende.

---

<a id="adr-571"></a>
## ADR-571 — SQLite als Standard-Datenbank (NVMe-WAL)

### Kontext
Im mediNix-Stack (Sonarr, Radarr, Prowlarr, SABnzbd, Pocket-ID, Navidrome) fallen persistente Status- und Bibliotheksdaten an. In Multi-Node- oder Enterprise-Setups wird hierfür häufig ein dedizierter PostgreSQL- oder MySQL-Daemon betrieben. In einem lokalen Single-Node-Homelab erzeugt dies jedoch unnötige Prozessgrenzen, Netzwerk-Sockets, Authentifizierungs-Overhead und RAM-Verbrauch.

Gleichzeitig neigen Standard-SQLite-Instanzen unter hoher I/O-Last (Bibliotheks-Scans, parallele Importer) im Standard-Rollback-Journal zu Concurrency-Problemen (`database is locked`) und Write-Amplification.

### Entscheidung

#### 1. Embedded SQLite als alleinige Datenbank-Architektur (**`simplicity-first`**, **`deep-modules`**)
- **Keine separaten Datenbank-Daemons:** mediNix verzichtet ausnahmslos auf Netzwerk-Datenbanken (kein PostgreSQL, kein MySQL/MariaDB).
- **Prozessgebundener State:** SQLite-Datenbanken residieren direkt im jeweiligen systemd `StateDirectory` des Dienstes (`/var/lib/...`).
- **Sicherheits-Isolation (**`least-privilege`**):** Keine TCP-Ports, keine shared Sockets und kein geteilter Daemon-User. Der Dienst greift per Dateideskriptor ausschließlich auf seine eigene Datenbank zu.

#### 2. NVMe-optimiertes WAL-Tuning & Dual-Timer (**`site-reliability-engineering`**, **`defense-in-depth`**)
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

#### 3. Native MCP-Schnittstelle & Volltext-Suche
Für Wartungs-, LLM- und Analyse-Aufgaben wird als kanonischer MCP-Server `neverinfamous/db-mcp` (ehemals `sqlite-mcp-server`) herangezogen:
- Feste Integration von **FTS5** (Full-Text Search) und Vector-Erweiterungen (`sqlite-vec`), ohne manuelles Laden von shared libraries.
- Läuft als gehärtete native systemd-Unit (kein Docker).
- Ermöglicht Read-Only-Diagnosen und Volltextsuche über Mediendatenbanken ohne Unterbrechung der Produktivdienste.

### Konsequenzen
- **Vorteile:**
  - 4- bis 10-facher Schreibdurchsatz bei parallelen Bibliotheks-Scans, keine `database is locked`-Fehler mehr.
  - Sequentielle Schreibvorgänge im WAL schonen die NVMe-Lebensdauer.
  - Minimale Angriffsfläche: 0 offene Datenbank-Ports auf dem Host.
- **Invariante:**
  - WAL- und SHM-Dateien (`-wal`, `-shm`) müssen zwingend auf demselben nativen POSIX-Dateisystem wie die `.db` liegen (strikte Ablage auf Tier 1 NVMe, niemals über MergerFS-FUSE).

---

<a id="adr-576"></a>
## ADR-576 — Backup: Datenklassifizierung A/B/C und Restic

### Status: active
### Date: 2026-08-28
### Supersedes: ADR-576-backup-strategy
### Source: Review zweier fast identischer Konzept-Dokumente (ChatGPT + Grok) zu
"Backup-Strategie nach Datenklassen", plus Grounding-Runde mit den realen
Rahmenbedingungen dieses Hosts (0 €/Monat Cloud-Budget, Koofr-Account bereits im
Einsatz, zweite externe Platte vorhanden).

### Warum dieses ADR zwei Teile hat

Der Nutzer hat ausdrücklich gebeten, sowohl das *allgemeine Wissen* aus der Recherche
festzuhalten als auch klar zu benennen, *welcher Teil davon* tatsächlich auf mediNix
angewendet wird. Beides in einem ADR zu vermischen wäre unehrlich gegenüber künftigen
Lesern (Mensch oder Agent) — deshalb ist Teil 1 Referenzwissen (gilt unabhängig von
diesem Repo), Teil 2 die konkrete Entscheidung für dieses System, Teil 3 explizit das,
was abgelehnt wurde und warum.

---

### Teil 1 — Allgemeines Wissen (Referenz, nicht mediNix-spezifisch)

**Begriff:** Das beschriebene A/B/C-Schema ist "Datenklassifizierung nach Kritikalität"
bzw. "Backup-Tiering" — Standardvokabular in ISO 27001, BSI-Grundschutz (CON.3) und
NIST SP 800-34, die im Kern dasselbe tun: Daten nach Schutzbedarf und
Wiederbeschaffungsaufwand in Klassen einteilen und je Klasse eine eigene RPO/RTO-Zielgröße
und Backup-Topologie festlegen.

**Verfeinerung der drei Grobklassen:**
- **A1** — unersetzlich, keine Quelle zur Wiederbeschaffung (Fotos, Dokumente,
  Passwort-Datenbank, private Kommunikation). Höchster Schutzbedarf, meist niedriges
  Volumen.
- **A2** — wichtig, aber mit Aufwand wiederbeschaffbar (Konfigurationen, Anwendungs-DBs,
  die man manuell neu aufbauen könnte, aber ungern würde).
- **B** — flüchtig, automatisch regenerierbar (Caches, Transcodes, temporäre Downloads).
  Kein Backup nötig.
- **C** — Mediendaten aus öffentlichen/käuflichen Quellen (Filme, Musik, Serien).
  Wiederbeschaffbar, aber mit Zeitaufwand — Backup ist eine Kostenfrage, keine
  Notwendigkeit.

**RPO/RTO:** Recovery Point Objective (wie viel Datenverlust ist tolerierbar) und
Recovery Time Objective (wie schnell muss wiederhergestellt sein) machen eine
Klassifizierung erst operational — ohne sie ist "A1 ist wichtig" nur eine Meinung, kein
Plan. Beide Werte sind pro Anwendungsfall verschieden: ein Firmenserver mit hoher
Schreibfrequenz braucht ein RPO von Minuten, ein privates Fotoarchiv, das sich kaum
ändert, braucht das nicht.

**3-2-1(-1-0)-Regel:** 3 Kopien der Daten, auf 2 verschiedenen Medientypen, davon 1 Kopie
offsite (räumlich getrennt). Die erweiterte Variante 3-2-1-1-0 ergänzt: 1 Kopie
offline/unveränderlich (Schutz vor Ransomware, die auch angeschlossene Backup-Ziele
verschlüsseln kann) und 0 Fehler bei regelmäßigen Restore-Tests (ein ungetestetes Backup
ist eine Vermutung, kein Backup).

**Werkzeuge:** restic und borg sind die zwei relevanten Open-Source-Optionen für
deduplizierte, verschlüsselte Backups. restic hat breitere Backend-Unterstützung (lokal,
SFTP, S3, und über `rclone:`-Repositories praktisch jeden Cloud-Anbieter inkl. WebDAV);
borg ist tendenziell effizienter beim Deduplizieren sehr ähnlicher großer Dateien, hat
aber ein engeres Backend-Set (lokal/SSH).

**Compliance-Rahmenwerke (DSGVO Art. 5/32/17, BSI-Grundschutz, NIS2, GoBD):** regeln
Aufbewahrungs- und Nachweispflichten für Unternehmen und Behörden — Löschfristen,
Dokumentationspflichten, Meldewege bei Datenverlust. Fachlich korrekt, aber Instrumente
für eine andere Zielgruppe.

---

### Teil 2 — Angewandt auf mediNix (die eigentliche Entscheidung)

**Erste Einordnung: was für Daten verwaltet dieses Repo überhaupt?**
mediNix ist ein Media-Server-Stack (Sonarr/Radarr/Prowlarr/Lidarr/Readarr, SABnzbd,
Jellyfin, Audiobookshelf, Navidrome). Es gibt hier keinen Foto-, Dokumenten- oder
Passwortmanager-Dienst — **Klasse A1 (Fotos/Dokumente/Passwort-DB) existiert im Scope
dieses Repos nicht** und wird hier deshalb auch nicht "gebackupt", weil es hier nichts
davon gibt. Das ist eine bewusste Scope-Feststellung, kein vergessener Punkt: falls
A1-Daten auf demselben Host liegen (z.B. ein separat verwalteter Foto-Ordner), gehört
deren Backup NICHT in dieses Flake, sondern in die Host-Konfiguration oder ein eigenes,
dafür angelegtes Modul.

Was mediNix tatsächlich hält:

| Daten | Klasse | Pfad(e) | Aktuelle Behandlung |
|---|---|---|---|
| *arr/Jellyfin/SABnzbd State (SQLite-DBs, API-Keys, Config) | A2 (wichtig, aber neu konfigurierbar) | `mediaStateDirs` (Registry-generiert) + `secrets.secretsDir` | restic, täglich 02:00, DB-Safety-Stop |
| Transcodes/Downloads/Incomplete | B (flüchtig) | `jellyfin-*/transcodes`, `sabnzbd-*/incomplete`, `.../Downloads` | kein Backup — explizit per `--exclude` ausgeschlossen |
| Filme/Serien/Musik/Bücher (Bibliothek) | C (wiederbeschaffbar) | `storage.mediaRoot/media/*` | kein Backup — korrekt nicht in `mediaStateDirs` enthalten |

**Konkrete Entscheidung (umgesetzt in `57-maintenance/576-backup.nix`, `default.nix`):**

1. **Ein Werkzeug: restic**, nicht restic+borg wie in ADR-576-backup-strategy vorgesehen. Medien
   (Klasse C) werden gar nicht gesichert, also gibt es auch keinen zweiten Job mit
   anderer Kadenz zu verwalten — das reduziert Komplexität, ohne etwas zu verlieren.
2. **3-2-1 statt nur einer Kopie:** Primär-Repository (`maintenance.backup.repository`,
   lokal bzw. zweite externe Platte, täglich, DB-Safety-Stop der neun Media-Dienste) plus
   ein neues, optionales Offsite-Repository (`maintenance.backup.offsite.*`), das per
   `restic copy --from-repo` NACH einem erfolgreichen Primär-Lauf repliziert — kein
   zweiter Service-Stop nötig, da bereits konsistente Snapshots kopiert werden. Ziel:
   Koofr (WebDAV, Account bereits vorhanden) via `rclone:koofr:...`-Repository-Syntax und
   `offsite.rcloneConfigFile`.
3. **0 €/Monat:** Kein Hetzner Storage Box, kein Backblaze B2, kein sonstiger bezahlter
   Cloud-Speicher. Koofr (Bestandsaccount) + zweite externe Platte statt Neuanschaffung.
4. **Passwort Fail-Closed über systemd-creds:** `passwordCredentialPath`
   (LoadCredentialEncrypted) ist jetzt der empfohlene Weg — exakt das Muster aus
   `52-security/525-vpn-interface.nix` (WireGuard-Key), erzeugt über das bereits
   vorhandene `medinix-seal-secret.sh`. Der alte `passwordFile`-Weg bleibt als
   "external"-Fallback bestehen (Tri-State: managed/vorher/host-eigen), damit
   bestehende Host-Configs nicht brechen — Default bleibt unverändert `passwordFile`,
   `passwordCredentialPath` ist opt-in.
5. **Integritätscheck:** neuer wöchentlicher Timer (`mediNix-backup-check`,
   `restic check` auf dem Primär-Repo) mit ntfy-Alarm bei Fehlschlag — vorher gab es gar
   keine automatische Verifikation, nur den (ungetesteten) Anspruch, dass Backups
   funktionieren.
6. **Restore-Tests bleiben manuell.** Das ist der einzige Teil von "0 Fehler bei
   Restore-Tests" (3-2-1-1-0), der hier NICHT automatisiert ist — ein automatischer
   Restore-Test in eine temporäre Umgebung ist ein größeres Stück Arbeit, das eine
   eigene, bewusste Entscheidung verdient statt nebenbei mitgezogen zu werden. Offener
   Punkt, siehe unten.

---

### Teil 3 — Explizit abgelehnt (und warum)

Diese Punkte kamen im Zuge eines "heb das aufs Profi-Niveau"-Prompts in einem der beiden
Ausgangsdokumente dazu und wurden bewusst NICHT übernommen — nicht aus Unwissenheit,
sondern weil sie an der Realität dieses Systems vorbeigehen:

| Vorschlag | Warum abgelehnt |
|---|---|
| RPO 15–60 Min für Klasse A1 | Wurde für Fotos vorgeschlagen, die der Nutzer selbst "fast statisch" nennt. Das ist eine Firmenserver-Anforderung, keine für ein privates Archiv. Und: A1 existiert in mediNix ohnehin nicht (s.o.). |
| Hetzner Storage Box / Backblaze B2 als Offsite | Direkter Widerspruch zu "für Cloud möchte ich im Monat nichts ausgeben". Koofr (Bestand) + zweite Platte erreichen dieselbe 3-2-1-Eigenschaft ohne laufende Kosten. |
| DSGVO Art. 5/32/17, BSI-Grundschutz, NIS2, GoBD | Compliance-Pflichten für Unternehmen/Behörden. Für ein privates Homelab nicht "professioneller", sondern falsch verortet — es gibt keine Aufsichtsbehörde, der dieses System Rechenschaft schuldet. |
| Neue Klasse D ("Archiv") | Für die genannte Größenordnung (persönliche Daten + ein paar Configs) braucht es keine vierte Tier-Stufe — das wäre Komplexität ohne Gegenwert. |
| Borg zusätzlich zu restic für Medien-Dedup (ADR-576-backup-strategy) | Medien (Klasse C) werden gar nicht gesichert — es gibt nichts zu dedupen. Ein zweites Backup-Tool nur für eine Datenklasse, die man ohnehin nicht sichert, wäre reiner Wartungsaufwand. |
| Bare-Metal-Recovery-Stick | Bereits in ADR-576-backup-strategy abgelehnt (Homelab, kein Prod-System) — Einschätzung bleibt gültig, hier bestätigt. |

**Das Muster dahinter:** Ein wiederholtes "mach das professioneller"-Prompt ohne neue
Fakten führt bei einem Sprachmodell tendenziell dazu, mehr Normen/Frameworks/Fachbegriffe
einzubauen, weil das nach mehr Substanz aussieht — nicht weil es bessere Entscheidungen
für den konkreten Fall produziert. Sprach-/Vokabular-Upgrade ist nicht dasselbe wie
Entscheidungs-Upgrade. Deshalb steht das hier explizit dokumentiert, nicht nur implizit
verworfen.

---

### Offene Punkte (bewusst nicht in diesem ADR gelöst)

1. **`579-backup-ssh.nix` (SSH-Pull-Backup, zweiter Mechanismus):** existierte bereits vor
   diesem ADR, unabhängig von restic. Eine Sicherheitslücke wurde in diesem Zuge behoben
   (Polkit-Regel war blanket `manage-units` für JEDE Unit — nicht nur die Media-Dienste —
   jetzt auf die neun Media-Services eingeschränkt, analog zu `mediaServices` in
   `576-backup.nix`). NICHT behoben: der Dump nach `/tmp/backup-dump` ist unverschlüsselt
   und hat keine sichtbare Aufräum-/Retention-Logik. Ob dieser Pfad überhaupt noch
   gebraucht wird (er dupliziert im Kern, was restic jetzt leistet, nur unverschlüsselt
   und ohne Versionierung) ist eine Entscheidung, die der Nutzer treffen sollte, bevor
   jemand das Modul weiter ändert oder löscht.
2. **Automatisierte Restore-Tests** fehlen (s. Teil 2, Punkt 6).
3. **`mediaServices`-Liste ist dupliziert** zwischen `576-backup.nix` und
   `579-backup-ssh.nix` (Polkit-Whitelist). Ein gemeinsamer Ort (`50-foundation/registry.nix`) wäre
   sauberer, wurde hier aber nicht angefasst, um den Diff auf das Notwendige zu begrenzen.
4. **Keine echte Nix-Evaluation möglich:** weder im Cloud-Workspace noch auf dem
   Zielgerät war `nix`/`nix-instantiate` verfügbar. Verifiziert wurde stattdessen: (a)
   Assertion-/Options-Zählung vor/nach dem Edit (keine Abnahme — `default.nix` +5
   `mkOption`, `576-backup.nix` +3 Assertions, `579-backup-ssh.nix` unverändert), (b)
   Klammer-/Anführungszeichen-Balance aller drei geänderten Dateien. Ein echter
   `nix flake check` bzw. `nixos-rebuild dry-build` auf einem Host mit Nix-Toolchain
   steht noch aus, bevor das als vollständig verifiziert gilt.

### Consequences

- ✅ Klarer Scope: A1 existiert in mediNix nicht, wird auch nicht so behandelt (kein
  falscher Sicherheitsanspruch).
- ✅ 3-2-1 tatsächlich erreichbar (Primär + Offsite via Koofr/zweite Platte), ohne
  laufende Kosten.
- ✅ Passwort-Handling Fail-Closed und konsistent mit dem Rest des Repos
  (systemd-creds statt Klartextdatei), rückwärtskompatibel (Default unverändert).
- ✅ Erstmals eine automatische Integritätsprüfung statt eines ungetesteten Anspruchs.
- ⚠️ Offsite-Replikation und `passwordCredentialPath` sind erst nutzbar, wenn der Host
  die konkreten Werte setzt (Repository-String, `.encrypted`-Datei via
  `medinix-seal-secret.sh`) — das Nix-Modul liefert nur die Struktur, keine
  Host-spezifischen Geheimnisse (ADR-5710-Prinzip).
- ⚠️ Zwei offene Punkte bei `579-backup-ssh.nix` bleiben bestehen (s. Offene Punkte, #1).

---

<a id="adr-578"></a>
## ADR-578 — Drift Detection und Orphan Cleanup

### Status: active
### Date: 2026-10-16
### Source: 57-maintenance/578-orphan-cleanup.nix
### Related: ADR-570 (Storage/Tiering), ADR-521 (Secrets), ADR-0000 (Dezimalrahmen)

### Decimalrahmen (ADR-0000 §4)
- Dienstnummer: **578** (57-maintenance, Slot 8)
- Kein eigener Listener: **systemd.path** `medinix-orphan-cleanup` (Boot, Systemwechsel, Aenderung unter `/var/lib/medinix`) statt periodischem Timer
- Ausführung als `User = root` (Zugriff auf `/var/lib/medinix`)

### Context
Jeder Dienst legt unter `/var/lib/medinix` Zustand ab. Wird ein Dienst entfernt
oder umbenannt, bleiben **verwaiste** Verzeichnisse zurück — sie kosten Platz und
tarnen echten Zustand. Das ist Drift zwischen Repo und Maschine.

### Decision
- Eine **ereignisgesteuerte** Pruefung (`systemd.path` + Boot) vergleicht die **bekannten**
  Verzeichnisse (aus Registry/Manifest) gegen den Ist-Bestand unter `/var/lib/medinix`
  und meldet Unbekanntes.
- **Ignorier-Liste** ist explizit: der Secrets-Ordner und die Crowdsec-Hashdatei
  werden **nie** angefasst.
- Entfernt wird nur, was **nicht** in der Bekannt-Liste steht (Whitelist-Logik,
  kein Blind-`find -delete`).

### Consequences
- ✅ Aufgeräumter State nach Dienst-Umbenennung/-Entfernung
- ✅ Secrets bleiben unberührt (harte Ignorier-Liste)
- ⚠️ Läuft als `root` → Skript bleibt minimal und rein löschend auf engem Pfad
- ⚠️ Die Bekannt-Liste muss vollständig bleiben, sonst gilt ein legitimer Ordner
  als verwaist (deshalb Whitelist statt Blacklist)

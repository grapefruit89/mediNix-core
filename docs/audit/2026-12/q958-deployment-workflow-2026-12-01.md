---
title: Q958 Deployment- und Rebuild-Workflow — Ist-Aufnahme, Risiken, Integrationsvarianten
status: active
---
# Q958 Deployment- und Rebuild-Workflow — Ist-Aufnahme, Risiken, Integrationsvarianten

> **Audit-Status (Issue #80):** abgeschlossen, Ist-Aufnahme 2026-12-01; durch signierten q958-Deploy 2026-12-27 ueberholt, nur noch Provenienz. Archiv-Ort nach `docs/CONVENTIONS.md` (`docs/audit/<jahr-monat>/` ist das einzige Archiv fuer Ausgemustertes); nicht als aktive Wahrheit lesen.


> **Auftrag:** vollständige Bestandsaufnahme und Reverse-Engineering des Q958-Deployment-Workflows.
> **Charakter:** reine Analyse. Es wurde nichts implementiert, nichts deployt, nichts committet.
> **q958 wurde nicht kontaktiert** (kein SSH, kein `ssh -n`, kein `rsync` gegen den Host). Alles über
> q958 Ausgesagte stammt aus Dateien und Dokumenten oder ist ausdrücklich als *abgeleitet* markiert.
> **Keine Nix-Evaluation** (`nix eval`, `nix build`, `nix flake check`) — Aussagen über Evaluations-
> verhalten sind deshalb als *abgeleitet* oder *offen* gekennzeichnet.
> Messzeitpunkt: 2026-12-01, Nobara-PC (`192.168.2.33`), read-only.

**Vier Ebenen, durchgängig markiert:**

| Marker | Bedeutung |
|---|---|
| **[IST]** | gemessener oder gelesener Zustand, mit Pfad und Zeile belegt |
| **[RISIKO]** | aus dem Ist-Zustand abgeleitete Folge — Mechanik, nicht Vermutung über Ursachen |
| **[VORSCHLAG]** | Architekturoption, nicht umgesetzt, nicht entschieden |
| **[OFFEN]** | Entscheidung liegt beim Auftraggeber; hier nur die Frage, keine Antwort |

**Beleg-Grenzen dieses Berichts:** Wo eine Aussage einen Lauf auf q958 erfordern würde, steht
„ungeprüft" mit dem Grund. Es wird keine Ursache behauptet, für die keine trennende Messung
vorliegt.

---

## 1. Vollständiger Ist-Ablauf

### 1.1 Einstiegspunkt

**[IST]** Der Desktop-Einstiegspunkt existiert genau einmal:

`/home/moritz/Schreibtisch/Q958-Rebuild.desktop`
(erreichbar auch als `/home/moritz/Desktop/Q958-Rebuild.desktop`, weil `/home/moritz/Desktop`
ein Symlink auf `/home/moritz/Schreibtisch` ist — `stat`: `lrwxrwxrwx … /home/moritz/Desktop -> /home/moritz/Schreibtisch`,
`XDG_DESKTOP_DIR="$HOME/Schreibtisch"` in `/home/moritz/.config/user-dirs.dirs:6`).

Inhalt vollständig (9 Zeilen):

```ini
[Desktop Entry]                                                            # Zeile 1
Name=Q958 Rebuild Switch                                                   # Zeile 2
GenericName=mediNix Deployment                                             # Zeile 3
Comment=Pull latest mediNix-core and execute nixos-rebuild switch on Q958  # Zeile 4
Exec=konsole --title "Q958 NixOS Rebuild" -e /home/moritz/.local/bin/q958-rebuild  # Zeile 5
Icon=system-reboot                                                         # Zeile 6
Terminal=false                                                             # Zeile 7
Type=Application                                                           # Zeile 8
Categories=System;Settings;                                                # Zeile 9
```

| Feld | Wert | Beleg |
|---|---|---|
| Dateiname | `Q958-Rebuild.desktop` | `ls -la` |
| Typ | **reguläre Datei**, 307 Bytes, `-rwxr-xr-x moritz:moritz`, mtime 26.11. 16:59 | `ls -la` |
| Symlink-Ziel | keins (kein Symlink) | `ls -la` zeigt `-rwxr-xr-x`, kein `l` |
| `Exec=` | `konsole --title "Q958 NixOS Rebuild" -e /home/moritz/.local/bin/q958-rebuild` | Zeile 5 |
| `Terminal=` | `false` (Konsole wird selbst gestartet) | Zeile 7 |
| `Path=` | **nicht gesetzt** (fehlt) | Zeilen 1–9 |
| `Icon=` | `system-reboot` | Zeile 6 |
| `Type=` | `Application` | Zeile 8 |

**[IST]** Im Anwendungsmenü ist dieser Eintrag **nicht** vorhanden. In
`/home/moritz/.local/share/applications/` liegt nur `q958-secrets.desktop` (362 Bytes), kein
`q958-rebuild.desktop`. Der Rebuild ist damit ausschließlich über das Desktop-Symbol erreichbar,
nicht über Kickoff/KRunner.

**[IST]** Es existiert ein zweiter, baugleicher Einstiegspunkt für Secrets:
`/home/moritz/.local/share/applications/q958-secrets.desktop:5` →
`Exec=konsole --title "Q958 Secret Manager" -e /home/moritz/.local/bin/q958-secrets`.
Dieser zeigt auf einen **toten Symlink** (siehe 3.4) — der einzige bisher existierende
„Launcher zeigt ins Repo"-Präzedenzfall ist heute kaputt.

### 1.2 Der Ablauf in echter Reihenfolge

Das Skript `/home/moritz/.local/bin/q958-rebuild` (53 Zeilen, 1692 Bytes, `-rwxr-xr-x moritz:moritz`,
mtime 26.11. 22:02) läuft in **drei Maschinen-/Rechte-Ebenen**: Nobara als `moritz`, q958 als
`medinix` über SSH, q958 als `root` über `sudo`.

| # | Schritt | Wo | Prozess / Recht | Liest | Schreibt / löscht | Beleg |
|---|---|---|---|---|---|---|
| 0 | Doppelklick auf Desktop-Symbol | Nobara | plasmashell → `konsole` | `.desktop` | — | `Q958-Rebuild.desktop:5` |
| 1 | Konsole startet Skript | Nobara | `bash`, User `moritz` | Skript | Terminal-Ausgabe | `:1` |
| 2 | `set -euo pipefail` aktiv | Nobara | bash | — | — | `:6` |
| 3 | Variablen setzen | Nobara | bash | — | — | `:8`, `:16`, `:17` |
| 4 | **Stufe 1:** Repo → Vault-Kopie spiegeln | Nobara | `rsync` als `moritz` | `/home/moritz/repos/mediNix-core/` | `/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/50-medinix/` **inkl. Löschungen** | `:20–26` |
| 5 | **Stufe 2:** Vault-Kopie → q958 Staging | Nobara → q958 | `rsync` über SSH als `medinix` | `…/nixos-config/` | `q958:/tmp/q958-stage/` **inkl. Löschungen** | `:29–32` |
| 6 | SSH-Sitzung, Remote-Block beginnt | q958 | `bash -c` als `medinix`, TTY erzwungen (`-t`) | — | — | `:34–35` |
| 7 | **Stufe 3:** Staging → `/etc/nixos` | q958 | `sudo rsync` als **root** | `/tmp/q958-stage/` | `/etc/nixos/` **inkl. Löschungen** | `:37` |
| 8 | Staging entfernen | q958 | `rm -rf` als `medinix` | — | `/tmp/q958-stage` | `:38` |
| 9 | Arbeitsverzeichnis wechseln | q958 | `cd` | — | — | `:39` |
| 10 | **Nix-Evaluation + Build + Aktivierung** | q958 | `sudo nixos-rebuild switch --flake .#q958` als **root** | `/etc/nixos/flake.nix`, `/etc/nixos/flake.lock`, `/etc/nixos/50-medinix/` | `/nix/store`, `/nix/var/nix/profiles/system-*`, Bootloader-Einträge, laufendes System | `:42` |
| 11 | **Nachgelagerte Bereinigung** | q958 | `sudo nix-collect-garbage --delete-older-than 7d` als **root** | Store, Profile | löscht Generationen + Closures älter 7 d | `:46` |
| 12 | Erfolgsmeldung | q958 | `echo` | — | — | `:48–49` |
| 13 | Rückgabe an Nobara | Nobara | `ssh` beendet, Exit-Code | — | — | `:50` |
| 14 | Warten auf Eingabe | Nobara | `read -r -p` | stdin | — | `:53` |

### 1.3 Trennung der Ebenen (verbindlich für die Bewertung)

| Ebene | Was passiert dort | Dateien |
|---|---|---|
| **lokal auf Nobara** | Spiegeln, Staging-Vorbereitung, Transport | Repo, Vault-Kopie |
| **auf q958, vor Nix** | Empfang, Rechte-Eskalation, Ersetzen von `/etc/nixos` | `/tmp/q958-stage`, `/etc/nixos` |
| **Nix-Evaluation** | Flake-Auswertung, Lock-Auflösung, Modul-Auto-Import, Ableitung | `/etc/nixos`, `/nix/store` (Eingaben) |
| **Systemaktivierung** | `switch-to-configuration`, Profilwechsel, Bootloader | `/nix/var/nix/profiles`, `/boot` |
| **nachgelagerte Bereinigung** | GC, Löschen alter Generationen | `/nix/store`, `/nix/var/nix/profiles` |

**[IST]** Schritt 10 vereint Evaluation, Build und Aktivierung in **einem** Kommando. Es gibt
keinen Zwischenschritt, an dem ein fehlerhaftes Ergebnis noch aufgehalten würde: bricht der Build,
ist `/etc/nixos` bereits ersetzt (Schritt 7 ist vorher passiert); gelingt der Switch, ist das System
sofort umgestellt (Schritt 11 löscht danach die alte Generation).

### 1.4 Die vier konkurrierenden Deploy-Pfade

**[IST]** Es existieren **vier** beschriebene oder vorhandene Wege, q958 zu bestücken. Nur einer
davon wird vom Desktop-Symbol aufgerufen.

| # | Pfad | Existiert | Wird vom Launcher benutzt | Quelle |
|---|---|---|---|---|
| 1 | `/home/moritz/.local/bin/q958-rebuild` | ja, 53 Z. | **ja** | `Q958-Rebuild.desktop:5` |
| 2 | `/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/deploy.sh` | ja, 16 Z. | nein | eigene Datei, `set -euo pipefail` |
| 3 | `/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/scripts/deploy.sh` | ja, 91 Z. | nein | „Weg C", mit Dead-Man + Health-Check |
| 4 | `rebuild-q958.sh` „auf Q958" | **nicht belegt** | nein | `/home/moritz/Obsidian/Linux/esprimo-q958/AGENTS.md:39`, `RUNBOOK.md:57–70` |

**[IST]** Pfad 2 ist eine verkürzte Kopie von Pfad 1 ohne Stufe 1 (kein Repo-Spiegel) und ohne GC:

```bash
rsync -avz --delete --exclude '.git' --exclude 'result*' "${SOURCE_DIR}/" "${TARGET}:/tmp/q958-stage/"   # :8–11
ssh "${TARGET}" "sudo rsync -a --delete /tmp/q958-stage/ /etc/nixos/ && rm -rf /tmp/q958-stage && sudo nixos-rebuild switch --flake /etc/nixos#q958"  # :14
```

**[IST]** Pfad 3 ist technisch der stärkste und wird von nichts aufgerufen:
`/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/scripts/deploy.sh`

- baut **lokal auf Nobara** (`:47–49`, `nix build … --override-input medinix "path:$MEDINIX" --no-link --print-out-paths`),
- importiert nur die Closure auf den Host (`:52–53`),
- prüft die Vollständigkeit (`:54`),
- stellt einen **Selbstmord-Timer** scharf (`:62–64`, `systemd-run --on-active=${GRACE}s --unit=nixos-autorevert … --rollback`),
- aktiviert und prüft (`:66–82`, inkl. `readlink -f /run/current-system = $OUT` und `NixOS (rescue)`-Eintrag),
- entschärft den Timer nur bei grünem Health-Check (`:84–90`).

**[RISIKO]** Damit ist der vom Desktop erreichbare Weg (1) der **einzige ohne Rollback-Mechanik**
und ohne lokale Vorabprüfung — obwohl ein besserer Weg im selben Baum liegt.

**[OFFEN]** Welcher der vier Wege der kanonische ist. Der Auftrag verbietet hier eine Entscheidung;
Fakt ist, dass drei von vier Wegen technisch divergieren (Staging, Prüfung, Rollback, GC).

---

## 2. Inventar aller beteiligten Dateien und Werkzeuge

### 2.1 Dateien auf Nobara

| Pfad | Typ | Größe / Zeilen | Rolle | versioniert? |
|---|---|---|---|---|
| `/home/moritz/Schreibtisch/Q958-Rebuild.desktop` | regulär, 0755 | 307 B / 9 Z. | Desktop-Einstieg | **nein** (liegt im Home, kein Repo) |
| `/home/moritz/.local/bin/q958-rebuild` | regulär, 0755 | 1692 B / **53 Z.** | eigentliches Deploy-Skript | **nein** (kein Repo, kein Symlink) |
| `/home/moritz/.ssh/config` | regulär, 0600 | 921 B / 44 Z. | Host-Alias `q958` | nein |
| `/home/moritz/.ssh/id_ed25519_nixos` | regulär, 0600 | 411 B | Deploy-Key (geteilt mit `nixos-live`) | nein |
| `/home/moritz/repos/mediNix-core/` | Git-Repo, `main` | 452 getrackte Dateien | kanonische Entwicklungsquelle | **ja**, HEAD `1db513a` |
| `/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/` | Verzeichnis im Vault-Repo | 475 getrackte Dateien, 40 MB | Host-Konfiguration | **ja**, Teil von `/home/moritz/Obsidian` (HEAD `116375f`) |
| `/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/50-medinix/` | Spiegel-Kopie des Repos | 438 getrackte Dateien, 40 MB | wird als Flake-Input benutzt | **ja** — im **Vault**-Repo |
| `/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/deploy.sh` | regulär, 0755 | 542 B / 16 Z. | Deploy-Pfad 2 | ja (Vault) |
| `/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/scripts/deploy.sh` | regulär, 0755 | 3816 B / 91 Z. | Deploy-Pfad 3 (Weg C) | ja (Vault) |
| `/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/scripts/check-access.sh` | regulär, 0755 | 1505 B / 55 Z. | Anker-Prüfung Zugangsschicht | ja (Vault) |
| `/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/access/access.sha256` | regulär | 189 B / 1 Z. | Soll-Hash über 6 Dateien | ja (Vault) |
| `/home/moritz/.local/bin/q958-secrets` | **Symlink** | → `…/mediNix-core/scripts/q958-secrets.sh` | Secrets-TUI | Ziel ist **toter Pfad** (3.4) |

### 2.2 Dateien auf q958 (nur aus Dokumenten/Dateien, nicht kontaktiert)

| Pfad | Rolle | Beleg-Quelle | Status |
|---|---|---|---|
| `/tmp/q958-stage/` | Zwischenablage der Stufe 3 | `q958-rebuild:32`, `:37`, `:38` | erzeugt/gelöscht pro Lauf |
| `/etc/nixos/` | Flake-Wurzel (`.#q958`) | `q958-rebuild:37`, `:39`, `:42` | wird vollständig ersetzt |
| `/etc/nixos/50-medinix/` | Flake-Input (`path:./50-medinix`) | `flake.nix:8` | aus Stufe 1/2/3 |
| `/etc/nixos/flake.lock` | Lock-Datei | `flake.lock` (Vault-Kopie) | mitübertragen |
| `/etc/nixos/scripts/deploy.sh` | Deploy-Skript **auf dem Host** | Stufe 2/3 übertragen `scripts/` | abgeleitet (kein SSH) |
| `/home/nixos/` | „Repo-Klon auf dem Host" | `RUNBOOK.md:23` | **ungeprüft** (kein SSH) |
| `rebuild-q958.sh` | Deploy-Skript auf Host | `AGENTS.md:39`, `RUNBOOK.md:57–70` | **Existenz nicht belegt**; `RUNBOOK.md:68–69` sagt selbst: Pfad unbekannt, „nicht raten" |

### 2.3 Aufgerufene Programme und ihre real verwendeten Optionen

| Programm | Aufruf im Skript | Optionen real | Zeile |
|---|---|---|---|
| `konsole` | `konsole --title "Q958 NixOS Rebuild" -e …` | `--title`, `-e` (**kein `--hold`**) | `.desktop:5` |
| `rsync` (Stufe 1) | `rsync -a --delete --exclude … SRC/ DST/` | `-a`, `--delete`, 5× `--exclude` | `:20–26` |
| `rsync` (Stufe 2) | `rsync -avz --delete --exclude … SRC/ host:/tmp/q958-stage/` | `-a`, `-v`, `-z`, `--delete`, 2× `--exclude` | `:29–32` |
| `ssh` | `ssh -t q958 "bash -c '…'"` | `-t` (TTY erzwingen), Alias `q958` | `:34` |
| `rsync` (Stufe 3) | `sudo rsync -a --delete /tmp/q958-stage/ /etc/nixos/` | `-a`, `--delete`, **keine Excludes** | `:37` |
| `rm` | `rm -rf /tmp/q958-stage` | `-rf` | `:38` |
| `nixos-rebuild` | `sudo nixos-rebuild switch --flake .#q958` | `switch`, `--flake .#q958` (**kein `--impure`**, kein `--no-update-lock-file`) | `:42` |
| `nix-collect-garbage` | `sudo nix-collect-garbage --delete-older-than 7d` | `--delete-older-than 7d` | `:46` |
| `sudo` | 3× | ohne `-E`, ohne `-H`, ohne `-n` | `:37`, `:42`, `:46` |

**[IST]** Kein einziges dieser Kommandoaufrufe hat eine Trockenlauf-Option, eine Prüfoption oder
eine Sicherung. Es gibt **kein** `--dry-run`, **kein** `--itemize-changes`, **kein** `--checksum`,
**kein** `--backup`, **kein** `--max-delete`, **kein** `--numeric-ids`, **kein** `--partial`,
**kein** `-c`.

---

## 3. Abhängigkeiten und Berechtigungen

### 3.1 Ausführbarkeit des Skripts

**[IST]** `/home/moritz/.local/bin/q958-rebuild` ist `-rwxr-xr-x moritz:moritz`. Das Home-Verzeichnis
ist `drwx------ moritz:moritz` (gemessen an `/home/moritz`), damit ist der `x`-Anteil für group/other
praktisch wirkungslos: **nur `moritz` kann das Skript ausführen**, und nur in einer Sitzung mit
Zugriff auf den SSH-Key (`0600`).

**[RISIKO]** Das Skript hängt an drei Dingen, die alle im Home liegen und nirgends versioniert sind:
dem Skript selbst, dem Desktop-Eintrag und dem SSH-Key. Ein `rm -rf ~/.local/bin`, ein neues
Notebook oder ein Neuaufsetzen von Nobara vernichtet den Deploy-Weg vollständig — ohne dass ein
Repo oder eine Doku das merkt.

### 3.2 SSH-Zugang

**[IST]** `/home/moritz/.ssh/config:22–29`:

```
Host q958 q958.local 192.168.2.73
    HostName 192.168.2.73
    User medinix
    Port 22
    IdentityFile ~/.ssh/id_ed25519_nixos
    StrictHostKeyChecking no
    UserKnownHostsFile /dev/null
    IdentitiesOnly yes
```

**[IST]** Der Key `id_ed25519_nixos` wird **auch** für `nixos-live` verwendet (`config:17`) — ein
Key, zwei Rollen (Installations-Stick und Produktivhost).

**[RISIKO] Host-Key-Prüfung ist abgeschaltet** (`StrictHostKeyChecking no`, `UserKnownHostsFile /dev/null`),
kombiniert mit passwordless sudo (3.3) und `rsync --delete` gegen `/etc/nixos`: Wer den
LAN-Verkehr oder die Namensauflösung von `q958`/`192.168.2.73` kontrolliert, bekommt root auf q958
und kann per `--delete` die Konfiguration ersetzen. Das ist keine Vermutung über einen Angreifer,
sondern die mechanische Folge der drei Optionen.

### 3.3 sudo auf q958 — belegt aus der deklarativen Konfiguration

**[IST]** Passwordless sudo ist **nicht** eine Annahme, sondern im Flake erzwungen:

- `/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/00-core/users.nix:26`
  → `security.sudo.wheelNeedsPassword = false;`
- `/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/00-core/users.nix:14`
  → `extraGroups = [ "wheel" "media" ];` (User `medinix`)
- `/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/90-guardrails/default.nix:20–23`
  → Assertion `config.security.sudo.wheelNeedsPassword == false`, Botschaft
  „Passwordless sudo is required to prevent lockout!" — der Build **bricht**, wenn es jemand abschaltet.

**[IST]** Dieselbe Datei verbietet Root-SSH (`:16–19`, Assertion auf `PermitRootLogin == "no"`,
passend zu `20-security/ssh.nix:8`) und erzwingt TTY-Autologin auf `medinix` (`:24–27`).

**[RISIKO]** `ssh q958` = sofort root, ohne Passwort, ohne Host-Key-Prüfung. Der Deploy-Weg ist damit
nicht nur ein Build-Weg, sondern ein vollständiger Root-Zugang, der an einem 411-Byte-Key im
Home-Verzeichnis hängt.

### 3.4 Der tote Präzedenzfall (empirischer Beleg für die Fragilität)

**[IST]** `/home/moritz/.local/bin/q958-secrets` ist ein Symlink auf
`/home/moritz/repos/mediNix-core/scripts/q958-secrets.sh`. Diesen Pfad gibt es **nicht**:
`/home/moritz/repos/mediNix-core/scripts/` existiert nicht (nur `tools/`).
`readlink -f` liefert leer, `test -e` schlägt fehl → **gebrochener Symlink**.

**[IST]** Ursache belegbar aus der Repo-Historie: Commit `1bb569a`
(„bring repo-root and tools into compliance with BLUEPRINT.md (Archetyp 3)") hat
`scripts/q958-secrets.sh` → `q958-secrets.sh` verschoben (`R099` im `git log --follow`).
Der Symlink im Home wurde nicht mitgezogen.

**[RISIKO]** Das ist der **direkte Gegenbeweis** zur Annahme „fester Symlink ins Repo ist stabil":
eine reine Struktur-Konvention (BLUEPRINT-Archetyp) hat den Launcher stillgelegt, ohne dass ein
Test, ein Commit-Hook oder ein Audit das gemerkt hätte. Der zugehörige Menüeintrag
`q958-secrets.desktop:5` startet heute eine leere Konsole, die sofort schließt.

**[RISIKO]** Dasselbe Muster droht für `q958-rebuild`, sobald es ins Repo wandert (Variante A):
Der Pfad im Home ist die einzige Referenz, und niemand prüft sie.

### 3.5 Abhängigkeiten des Ablaufs (was muss dafür funktionieren)

| Abhängigkeit | Notwendig für | Ausfallfolge |
|---|---|---|
| Nobara erreichbar, Home gemountet | alles | Skript startet nicht |
| `rsync`, `ssh`, `konsole` auf Nobara | Stufen 1–2, UI | Abbruch |
| `q958:22` erreichbar, Key gültig | Stufen 2–4 | Abbruch nach Stufe 1 (**Vault-Kopie ist dann schon verändert**) |
| `/home/moritz/Obsidian` beschreibbar | Stufe 1 | Abbruch |
| `sudo` ohne Passwort auf q958 | Stufen 3–5 | Abbruch (TTY ist da, Passwort gibt es nicht) |
| Netz zu `cache.nixos.org` / GitHub | Evaluation/Build | Build scheitert, `/etc/nixos` ist aber schon ersetzt |
| q958 bootet | alles | Launcher läuft **trotzdem** (siehe 7) |

**[IST]** Der Launcher selbst ist **nicht** von einer erfolgreichen Installation auf q958 abhängig:
Er ist eine lokale Datei, startet lokal eine Konsole und scheitert erst beim `ssh`. Die
Auftraggeber-Vorgabe („Launcher muss auch dann funktionieren, wenn q958 nicht bootet") ist für
den **heutigen** Zustand also erfüllt — mit der Einschränkung, dass er dann nur eine
Fehlermeldung ohne Haltefenster zeigt (5.1).

---

## 4. Datenfluss und Dateioperationen

### 4.1 Die drei rsync-Stufen im Vergleich

| | Stufe 1 (`:20–26`) | Stufe 2 (`:29–32`) | Stufe 3 (`:37`) |
|---|---|---|---|
| Quelle | `/home/moritz/repos/mediNix-core/` | `/home/moritz/Obsidian/…/nixos-config/` | `/tmp/q958-stage/` |
| Ziel | `…/nixos-config/50-medinix/` | `q958:/tmp/q958-stage/` | `/etc/nixos/` |
| Rechte | `moritz` | `medinix` über SSH | **`root`** |
| Flags | `-a --delete` | `-avz --delete` | `-a --delete` |
| Excludes | `.git`, `result*`, `.agents`, `.claude`, `host.nix` | `.git`, `result*` | **keine** |
| Löscht im Ziel | ja, außer Excludes | ja, außer Excludes | ja, **alles** Übrige |
| Netz | nein | ja (komprimiert) | nein |

### 4.2 `-a` einzeln aufgeschlüsselt

**[IST]** `-a` = `--archive` = `-rlptgoD`:

| Flag | Wirkung | konkrete Folge hier |
|---|---|---|
| `-r` | rekursiv | ganze Bäume, auch `docs/`, `tools/`, `packages/` |
| `-l` | Symlinks als Symlinks | `CLAUDE.md → AGENTS.md`, `GEMINI.md → AGENTS.md` bleiben Symlinks (3 Stück in `50-medinix/`) |
| `-p` | Permissions | `0755`-Skripte bleiben `0755`, `.directory` bleibt `0600` |
| `-t` | mtimes | Ziel bekommt die Zeit der Quelle; Quick-Check benutzt genau diese Zeit |
| `-g` | Gruppe | `moritz:users` (z. B. `flake.lock`) bleibt Gruppe `users` |
| `-o` | Owner | als `moritz` in Stufe 2 **wirkungslos** (nicht root); als root in Stufe 3 wirksam → numerische UID wird gesetzt |
| `-D` | `--devices --specials` | Geräteknoten/FIFOs/Sockets — hier irrelevant, aber vorhanden |

**Nicht** in `-a` enthalten und deshalb **nicht** übertragen: Hardlinks (`-H`), ACLs (`-A`),
xattrs (`-X`), Sparse-Dateien (`-S`).

**[RISIKO]** `-a` überträgt **Eigentümer numerisch**, wenn der Name im Ziel unbekannt ist.
Die Vault-Dateien gehören `moritz` (UID 1000) bzw. `moritz:users` (GID 100). Auf q958 ist `medinix`
der erste `isNormalUser` (`00-core/users.nix:11–12`) und damit UID 1000. Folge: `/etc/nixos` wird
nach Stufe 3 voraussichtlich `medinix`-eigen — also **ohne sudo beschreibbar**. Das ist aus den
Dateien abgeleitet (UID-Vergabe von NixOS + gemessene Ownership auf Nobara), nicht auf q958
gemessen; die Messung ist ohne SSH nicht möglich. Konsequenz, falls zutreffend: Drift in
`/etc/nixos` ist für den Deploy-User jederzeit ohne Rechte-Eskalation möglich, und `--delete`
räumt sie beim nächsten Lauf stillschweigend weg.

### 4.3 `--delete`: Semantik, nicht Absicht

**[IST]** `--delete` löscht im **Ziel** alles, was in der **Quelle** fehlt — mit zwei Ausnahmen:
(1) `--exclude`-Muster schützen auch im Ziel, (2) es gibt kein `--delete-excluded`.
Standardmäßig (`--delete-during`, rsync ≥ 3.0) passiert das **während** des Transfers, nicht davor
oder danach.

**Dateien, die NUR im Ziel liegen:**

| Stufe | Folge | Beleg |
|---|---|---|
| 1 | werden gelöscht, außer sie matchen einen Exclude | Trockenlauf unten |
| 2 | dito | `--exclude .git`, `result*` |
| 3 | werden **alle** gelöscht (keine Excludes) | `:37` |

**[IST] Trockenlauf Stufe 1** (`rsync -a --delete --dry-run --itemize-changes` mit exakt den
Excludes des Skripts, read-only) zeigt genau **zwei** Löschungen:

```
*deleting   _MANIFEST.tsv
*deleting   51-ingress/_MANIFEST.tsv
```

Das sind Vault-eigene Struktur-Dateien (`/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/50-medinix/_MANIFEST.tsv`
mit 4 Zeilen Inhalt, und die gleichnamige Datei in `51-ingress/`), die es im Repo nicht gibt.
`host.nix` wird **nicht** gelöscht, weil `--exclude host.nix` (`:25`) es schützt.

**[RISIKO]** Stufe 1 ist die gefährliche Stufe, nicht Stufe 3: Sie schreibt in den **Vault**, also in
ein Git-Repo, das die Kopie mitversioniert (438 getrackte Dateien unter `50-medinix/`, davon heute
123 untracked). Ein Lauf hinterlässt den Vault dirty und löscht Vault-Konventionen
(`_MANIFEST.tsv`), die das Repo nicht kennt. Der Vault ist damit **kein reines Wissensarchiv mehr**,
sondern ein Build-Artefakt.

**[RISIKO] Unbegrenzte Löschung:** Es gibt kein `--max-delete`. Zeigt `MEDINIX_REPO` (`:17`) ins
Leere — Tippfehler, nicht gemountetes Verzeichnis, Umbenennung —, löscht Stufe 1 den gesamten
gespiegelten Modulbaum in `50-medinix/` (alles außer den fünf Excludes), Stufe 2 überträgt den
Rest, Stufe 3 löscht den Modulbaum in `/etc/nixos`, und `nixos-rebuild` scheitert an einem
Flake ohne Module. Kein Precondition-Check prüft, ob die Quelle existiert, nicht leer ist oder
eine `flake.nix` enthält.

**[IST]** Symlinks: `-l` bewahrt sie als Symlink. `CLAUDE.md`/`GEMINI.md` zeigen relativ auf
`AGENTS.md` (`9` Bytes Ziel) — bleibt intakt, solange beide Dateien im selben Verzeichnis landen.

**[IST]** Nur-mtime-Unterschiede: Der Quick-Check ist **Größe + mtime** (kein `-c`). Der Trockenlauf
zeigt zahlreiche `>f..t......`-Zeilen (z. B. `50-foundation/AGENTS.md`, `51-ingress/AGENTS.md`) — Dateien,
deren Inhalt identisch ist, die aber **erneut übertragen** werden, weil die mtime abweicht. Das ist
verschwenderisch, aber harmlos.

**[RISIKO] Die Gegenrichtung ist der stille Fehler:** gleiche Größe **und** gleiche mtime bei
abweichendem Inhalt wird **nicht** erkannt (kein `--checksum`). Dann bleibt eine veraltete Datei
im Ziel liegen, ohne dass irgendeine Meldung entsteht. Ohne `--itemize-changes` ist das im
`-v`-Rauschen von Stufe 2 ohnehin nicht sichtbar.

### 4.4 Was tatsächlich mitwandert (gemessener Payload)

**[IST]** `du -sh …/nixos-config/` = **40 MB**, davon `50-medinix/` = **40 MB** und darin
`docs/` = **37 MB**, davon `docs/archive/todo/_input/` = **33 MB**.

**[IST]** `docs/archive/todo/_input/` enthält rohe LLM-Chat-Exporte
(`DeepSeek_52-Security-Chat-Analyse_20261026-0013.json`, …), ist per
`/home/moritz/repos/mediNix-core/.gitignore:61` (`docs/archive/todo/_input/`) ignoriert und hat
**0 getrackte Dateien** (`git ls-files … | wc -l` → `0`). rsync kennt `.gitignore` nicht — der
Inhalt wandert trotzdem mit, nach `/tmp/q958-stage/` und nach `/etc/nixos/`.

**[IST]** Weitere Nicht-Code-Nutzlast im selben Baum, alle im Trockenlauf als Transfer sichtbar:

| Datei | Größe | Versioniert? | Kommentar |
|---|---|---|---|
| `.agent-state.json` | 77 950 B | **ja** (im Repo getrackt) | Agenten-Zustand im Deployment |
| `tools/mcp_server.log` | 62 493 B | nein (`.gitignore:39` `*.log`) | Live-Log wird mitdeployt |
| `opencode.json` | 4 167 B | nein (`.gitignore:26`) | maschinenlokale Pfade |
| `.directory` | 85 B | nein (`.gitignore:45`) | Desktop-Metadaten |
| `tools/__pycache__/*.pyc` | ~1 Datei | nein (`.gitignore:29–30`) | Bytecode |
| `docs/audits/thinkcentre-m710q-wissens-audit-2026-12-01.md` | 24 706 B | nein (`docs/audits/` untracked) | fremder Audit-Bericht |

**[RISIKO]** Jeder Deploy überträgt ~40 MB, davon ~33 MB gitignorierte Scratch-Daten, und legt sie
in `/etc/nixos` ab. Da `medinix.url = "path:./50-medinix"` (`flake.nix:8`) ein **Pfad-Input** ist,
kopiert Nix diesen Baum bei der Auswertung in den Store. Ob Nix dabei auf getrackte Dateien
einschränkt, hängt davon ab, ob die Quelle ein Git-Arbeitsbaum ist — `/etc/nixos` bekommt aber
**kein** `.git` (Stufe 2 schließt es aus), ist also voraussichtlich keiner. Das ist **abgeleitet,
nicht gemessen** (keine Nix-Evaluation erlaubt, kein SSH). Konsequenz, falls zutreffend: pro Deploy
entsteht ein neuer ~40-MB-Storepfad, der bis zur GC liegen bleibt.

### 4.5 Auto-Import: Deployment heißt „alles importieren, was da ist"

**[IST]** `/home/moritz/repos/mediNix-core/default.nix:54–80` baut die Modulliste per `readDir`:
jedes Verzeichnis `^[0-9]{2}-.*` und darin jede Datei `^[0-9]{3}-.*\.nix$` (nicht mit `_` beginnend)
wird importiert.

**[RISIKO]** Die Semantik ist „Präsenz = Aktivierung". Eine halb übertragene Datei, ein versehentlich
liegendes `527-*.nix` aus einem Experiment, ein aus einem Archiv zurückgeholter Modulstand — alles
wird ohne Freigabe Teil der Konfiguration. Es gibt keine Manifest-basierte Positivliste; die
einzige Bremse sind die Assertions im Modul selbst.

### 4.6 Lock-Identität

**[IST]** `/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/flake.lock`:

- `nixpkgs` → `rev: e713fda5ec9fad59317d86214b1ee646a11896ea`, `narHash: sha256-OKvZpNQnLc24N/vuklyiHDYmFT4ZQRb5b3Rovh1/Hkg=` (`:38–53`)
- `medinix` → **nur** `"path": "./50-medinix"`, `"type": "path"` (`:21–37`) — **kein `narHash`, kein `rev`**
- `flake-utils` → `cd489559…` (`:7–14`), `systems` → `d36eeed…` (`:60–67`)

**[IST]** Das Repo-Lock (`/home/moritz/repos/mediNix-core/flake.lock`) steht auf demselben
nixpkgs-Rev `e713fda`.

**[RISIKO]** Der `medinix`-Eintrag pinnt **nichts**: Ein Pfad-Input ohne `narHash` akzeptiert jeden
Inhalt als „derselbe Lock". Die Reproduzierbarkeit der q958-Konfiguration reicht damit genau bis
zur nixpkgs-Revision; der gesamte mediNix-Anteil ist ungepinnt.

---

## 5. Fehler- und Abbruchverhalten

### 5.1 Zwei `set -euo pipefail`, zwei Wirkungskreise

**[IST]** `:6` gilt lokal auf Nobara für das ganze Skript. `:35` gilt **nur innerhalb** des
`bash -c`-Strings auf q958.

| Fehlerstelle | Was greift | Zustand danach |
|---|---|---|
| Stufe 1 scheitert (Platte voll, Rechte) | lokal `:6` | Vault-Kopie **teilweise verändert**, q958 unberührt |
| Stufe 2 scheitert (Netz weg) | lokal `:6` | Vault-Kopie vollständig gespiegelt, `/tmp/q958-stage` **teilweise** gefüllt, `/etc/nixos` unberührt |
| Stufe 3 scheitert | remote `:35` → Exit ≠ 0 → lokal `:6` | `/etc/nixos` **teilweise ersetzt**; `rm -rf` (`:38`) läuft nicht → Staging bleibt liegen |
| `nixos-rebuild` scheitert (Eval/Build) | remote `:35` | `/etc/nixos` **vollständig ersetzt und fehlerhaft**; laufendes System = alte Generation; Bootloader unverändert; **GC läuft nicht** (`:46` wird übersprungen) |
| `switch` gelingt, Aktivierung zerstört Netz/SSH | remote `:35` je nach Abbruch | `/etc/nixos` neu, **neue Generation ist Boot-Default**, kein Rollback-Automatismus, `ssh` bricht ab → lokales Skript endet |
| `nix-collect-garbage` scheitert | remote `:35` | System läuft, alte Generationen bleiben teilweise; Erfolgsmeldung `:48–49` erscheint nicht |

**[RISIKO] Kein Rückweg für `/etc/nixos`.** Es gibt keine Sicherung und kein `--backup`: Nach einem
gescheiterten Build steht in `/etc/nixos` eine Konfiguration, die nachweislich nicht baut. Der Host
läuft weiter (alte Generation), aber der nächste Deploy-Versuch startet von einem kaputten Stand,
und ein manueller `nixos-rebuild` auf dem Host würde ebenfalls scheitern. Die einzige Reparatur ist
ein erneuter Deploy mit korrigiertem Repo — also ein Weg, der einen funktionierenden SSH-Zugang
voraussetzt.

### 5.2 Der Fehler ist unsichtbar

**[IST]** `:53` (`read -r -p "Drücke Enter zum Schließen..."`) ist die **letzte** Zeile und wird bei
jedem Abbruch durch `set -e` **nicht erreicht**. Die Konsole startet mit
`konsole … -e` **ohne `--hold`** (`.desktop:5`; `konsole 26.08.3` kennt `--hold, --noclose` laut
`konsole --help`).

**[RISIKO]** Bei jedem Fehler schließt sich das Fenster sofort. Der Nutzer sieht für Millisekunden
eine Fehlermeldung und danach nichts — keine Exit-Nummer, kein Log, kein Hinweis, welcher der fünf
Schritte gescheitert ist. Das erklärt, warum das Skript keinen einzigen Fortschritts- oder
Fehlerpfad für den Bediener hat: `echo`-Zeilen sind die einzige Diagnose, und sie verschwinden.

### 5.3 Welche Generation wird aktiviert

**[IST]** `nixos-rebuild switch` (`:42`) setzt das Systemprofil auf die neu gebaute Generation und
macht sie zum **Boot-Default**; sie ist sofort aktiv. Es gibt keinen `test`- oder `boot`-Schritt
davor und keinen `dry-activate`.

**[RISIKO]** Die Aktivierung ist ungeprüft: kein Health-Check, kein Vergleich
`readlink -f /run/current-system`, keine Service-Prüfung. Ein Switch, der „erfolgreich" endet,
aber Jellyfin/Blocky/Caddy nicht startet, wird als Erfolg gemeldet (`:48–49`).

### 5.4 Ist die GC an der richtigen Stelle?

**[IST]** `:46` läuft **direkt nach** dem Switch, im selben `set -e`-Block, ohne Health-Check.
`--delete-older-than 7d` löscht alle Generationen (aller Profile) samt Closures, die älter als
7 Tage sind; die **laufende** Generation bleibt.

**[RISIKO] Das Fenster für Rollback ist nicht „7 Tage", sondern „die Generationen, die jünger als
7 Tage sind".** Wurde zuletzt vor mehr als 7 Tagen deployt, ist die **soeben ersetzte** Generation
älter als 7 Tage und wird Sekunden nach dem Switch gelöscht — der Deploy vernichtet seinen eigenen
Rückweg. Das ist die mechanische Folge der Reihenfolge, keine Vermutung.

**[RISIKO] Zwei widersprüchliche GC-Politiken:** deklarativ steht
`nix.gc = { automatic = true; dates = "weekly"; options = "--delete-older-than 14d"; }`
(`/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/00-core/nix.nix:7–11`), im Launcher
`--delete-older-than 7d` (`:46`). Bei jedem Deploy gewinnt die 7-Tage-Variante; die deklarative
14-Tage-Zusage gilt faktisch nie.

**[IST]** Die Rettungsleine ist die Rescue-Specialisation
(`/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/access/rescue.nix:22–42`,
`system.nixos.tags = [ "rescue" ]`, `medinix.enable = lib.mkForce false`). Sie erzeugt aus **derselben**
Generation einen zweiten Boot-Eintrag „NixOS (rescue)" ohne Workload.

**[RISIKO]** Die Rescue-Variante hilft beim **Booten**, nicht beim **Zurückrollen**: Sie ist ein
Ableger der aktuellen Generation. Ist die alte Generation von der GC gelöscht, gibt es nichts, wohin
zurückgerollt werden könnte — `RUNBOOK.md:51–52` („die alte Generation noch bootbar") gilt nur,
solange sie nicht weggeräumt wurde.

---

## 6. Sicherheits- und Reproduzierbarkeitsrisiken

### 6.1 Risikokatalog (jeweils Ist → Mechanik)

**R1 — Uncommitteter Arbeitsstand wird deployt. [IST]** `git -C /home/moritz/repos/mediNix-core status --porcelain`
zeigt 8 modifizierte Dateien und `?? docs/audits/`:

```
 M 50-foundation/500-host-baseline.nix
 M 52-security/520-core-security.nix
 M 52-security/AGENTS.md
 M 55-playback/AGENTS.md
 M docs/RUNBOOK.md
 M docs/adr/ADR-51-ingress.md
 M docs/adr/ADR-52-security.md
 M docs/meta/SCRATCHBOARD.md
?? docs/audits/
```

**[RISIKO]** `rsync` kopiert das **Arbeitsverzeichnis**, nicht Git-Objekte (`--exclude .git`, `:21`).
Der Trockenlauf bestätigt genau diese Dateien als Transfer
(`>f.st...... 50-foundation/500-host-baseline.nix`, `>f.st...... 52-security/520-core-security.nix`, …).
Ein unfertiger, nicht kompilierbarer oder widersprüchlicher Stand geht ohne Warnung nach q958.
**Es gibt keine Bedingung „nur committete Stände".**

**R2 — Keine Revisionskennung im System. [IST]** Weder `system.nixos.label` noch
`system.configurationRevision` noch `self.rev`/`self.shortRev` kommen im gesamten Host-Config-Baum
vor (`rg -n "nixos\.label|configurationRevision|shortRev" …` → **keine Treffer**).
`/home/moritz/repos/mediNix-core/50-foundation/500-host-baseline.nix:21` bindet zwar
`self = args.self or null`, verwendet es aber nicht für Label oder Revision.
`flake.nix:36–41` setzt nur `nixosModules.default`, ohne Revision durchzureichen.

**[RISIKO]** Auf q958 ist nicht ablesbar, welcher Repo-Stand läuft. Die Generation-Zahl
(`nixos-rebuild list-generations`) ist eine lokale Zählung, keine Quellidentität. Ein Vergleich
„läuft, was im Repo steht?" ist damit grundsätzlich unmöglich — nicht schwer, sondern unmöglich.

**R3 — Kein Vergleich zwischen Repo und Deployment. [IST]** Es gibt keinen Hash, keinen
`--checksum`, keinen `diff -r`, keine Nachprüfung nach dem Transfer. Das einzige
Integritätswerkzeug im ganzen Bild ist `access/access.sha256` (ein SHA256 über die **Konkatenation**
von 6 Zugangsdateien, `scripts/check-access.sh:29–31`) — zuständig nur für die Zugangsschicht, nicht
für den Modulbaum.

**[RISIKO]** Der Anker wird außerdem nur von `scripts/deploy.sh:44` aufgerufen, **nicht** von
`q958-rebuild`. Der vom Desktop erreichbare Weg prüft also gar nichts.

**R4 — Stufe 1 beschädigt den Vault. [IST]** Trockenlauf: `*deleting _MANIFEST.tsv`,
`*deleting 51-ingress/_MANIFEST.tsv`. Zusätzlich wird der Vault dirty geschrieben (438 getrackte
Dateien unter `50-medinix/`, 123 untracked).

**[RISIKO]** Der Vault ist Wissensarchiv **und** Build-Ziel **und** (über `/home/moritz/Obsidian`)
versionierte Kopie der Code-Wahrheit. Drei Rollen in einem Baum: eine Vault-Bereinigung kann den
Deploy-Payload ändern, ein Deploy kann die Vault-Struktur löschen. Beides ist unbeabsichtigt.

**R5 — Doppelte Quelle der Wahrheit, mit Drift. [IST]** `50-medinix/` ist im **Vault**-Repo
versioniert (438 Dateien), im **Code**-Repo ebenfalls (452 Dateien gesamt). Die Vault-Kopie hat
123 untracked Dateien — darunter das aktive `52-security/526-zonen.nix` (13 119 B, im Code-Repo
getrackt, im Vault nie committet).

**[RISIKO]** Zwei Repos behaupten, dieselben Dateien zu besitzen. Welcher Stand „gilt", entscheidet
nicht Git, sondern der zuletzt gelaufene rsync. `SCRATCHBOARD.md:131` (S-95) hat das als
„zwei Quellen, ein Ziel" notiert und die Regel „beide Locks gleich" formuliert — der Lock-Vergleich
ist heute tatsächlich gleich (`e713fda`), die Datei-Ebene ist es nicht.

**R6 — Kein `--max-delete`, keine Vorbedingung. [IST]** Siehe 4.3.

**[RISIKO]** Ein falscher `MEDINIX_REPO`-Wert (`:17`) zerstört den Modulbaum in Vault **und**
`/etc/nixos`. Es gibt keine Prüfung „Quelle existiert", „Quelle enthält `flake.nix`", „Quelle ist
ein Git-Repo", „Anzahl zu löschender Dateien < N".

**R7 — Kein Rollback im Launcher. [IST]** `scripts/deploy.sh:62–90` implementiert Dead-Man-Timer +
Health-Check + nur-dann-entschärfen. `q958-rebuild` enthält nichts davon (`:34–50`).

**[RISIKO]** Der einzige vom Desktop erreichbare Deploy-Weg ist der einzige ohne Rückweg. Die
Design-Notiz erwartet diese Eigenschaft ausdrücklich anders:
`/home/moritz/Obsidian/Linux/esprimo-q958/projekte/2026-11-30-zonen-firewall-design.md:167` —
„`q958-rebuild` → Generation N+1, **mit** Dead-Man im Vordergrund (10 min)". Das Skript hat keinen.
Die Doku beschreibt also ein Sicherheitsnetz, das im aufgerufenen Programm nicht existiert.

**R8 — Transport ohne Host-Authentisierung. [IST]** `.ssh/config:27–28`
(`StrictHostKeyChecking no`, `UserKnownHostsFile /dev/null`) + passwordless sudo
(`00-core/users.nix:26`).

**[RISIKO]** Siehe 3.2: MITM im LAN = root + `--delete` auf `/etc/nixos`. Zusätzlich wird derselbe
Key für `nixos-live` benutzt (`config:17`) — ein Installations-Stick mit identischem
Authentisierungsgewicht wie der Produktivhost.

**R9 — Fehlerunsichtbarkeit. [IST]** `:53` unerreichbar bei Fehler, `konsole -e` ohne `--hold`.

**[RISIKO]** Jeder Abbruch ist für den Bediener ein stummes Fenster. Es gibt keine Logdatei, keinen
Exit-Code-Ort, keine Zusammenfassung.

**R10 — 33 MB Scratch-Daten im Deploy-Payload. [IST]** Siehe 4.4.

**[RISIKO]** Roh-Chat-Exporte landen in `/etc/nixos` und (abgeleitet) im Store. Das ist
Datenhygiene **und** Store-Ballast, und es widerspricht der Aussage des Skripts in `:19`
(„100% lokal, 0% GitHub") insofern, als der Payload mehr enthält als Code.

**R11 — Die Impure-Frage ist ungeklärt, nicht beantwortet. [IST]** `RUNBOOK.md:30–31` behauptet,
`--impure` sei „bei dieser Konfiguration nötig". Das Skript ruft **ohne** `--impure` auf (`:42`).
Statische Suche nach echten Impurity-Quellen im Host-Config-Baum
(`builtins.getEnv|currentSystem|currentTime|storePath|readFile|readDir|<nixpkgs>`) → **keine
Treffer** außerhalb `50-medinix`; Treffer dort sind Doku-Strings und Default-Werte
(`/var/lib/…`), keine Evaluations-Impurity.

**[OFFEN]** Welche der beiden Aussagen gilt, ist ohne einen Lauf auf q958 nicht entscheidbar.
Widersprüchliche Doku ist hier selbst ein Risiko: Wer dem RUNBOOK folgt, deployt anders als der
Launcher.

**R12 — `--delete` in Stufe 3 kennt keine Ausnahmen. [IST]** `:37` hat keine Excludes, im Gegensatz
zu `:20–25` und `:29–31`.

**[RISIKO]** Alles, was in `/etc/nixos` liegt und nicht aus `/tmp/q958-stage` kommt, verschwindet —
inklusive eines möglichen `/etc/nixos/.git` und inklusive host-lokaler Werkzeuge. `RUNBOOK.md:57–70`
beschreibt ein `rebuild-q958.sh` „auf Q958" und sagt selbst, der Pfad sei unbekannt. Liegt es unter
`/etc/nixos`, löscht der nächste Deploy das Werkzeug, das den Deploy beschreibt. **Ungeprüft**
(kein SSH erlaubt) — aber die Mechanik ist eindeutig.

### 6.2 Was das für „Reproduzierbarkeit" bedeutet

| Frage | Antwort | Beleg |
|---|---|---|
| Ist der Build reproduzierbar? | **teilweise**: nixpkgs gepinnt, mediNix ungepinnt | `flake.lock:38–53` vs. `:21–37` |
| Ist der deployte Inhalt nachprüfbar? | **nein** | kein `--checksum`, kein Hash, kein Vergleich |
| Ist die Quelle benannt? | **nein** | kein `nixos.label`, kein `rev`, kein `.git` auf dem Host |
| Ist der Arbeitsstand sauber? | **nein** | 8 modifizierte + 1 untracked Pfad |
| Ist der Rückweg garantiert? | **nein** | GC `:46` nach Switch, ohne Health-Check |
| Ist der Vorgang atomar? | **nein** | drei sequenzielle rsync-Läufe mit `--delete-during` |

### 6.3 Audit-/Soll-Ist-Nachweise: wo sie entstehen müssten und was heute fehlt

| # | Nachweis | Erhebungsort | maschinenlesbar festhalten als | fehlt heute, weil |
|---|---|---|---|---|
| 1 | Quellrevision mediNix-core | Nobara, **vor** Stufe 1 | `git rev-parse HEAD` + `status --porcelain` (leer?) | Skript ruft kein git; `--exclude .git` (`:21`) wirft die Info weg |
| 2 | Host-Config-Revision | Nobara, **vor** Stufe 2 | `git -C /home/moritz/Obsidian rev-parse HEAD` (heute `116375f`) | wird nirgends gelesen |
| 3 | `flake.lock`-Identität | Nobara, **vor** Stufe 2 | `sha256sum flake.lock` + nixpkgs-`rev` | Lock wird nur übertragen, nie protokolliert; `medinix` ohne `narHash` |
| 4 | Hash des übertragenen Inhalts | Nobara **und** q958 | `rsync --checksum`-Vergleich oder `tar \| sha256sum` beider Bäume | kein `--checksum`, kein Nachlauf |
| 5 | Nix-Evaluationsresultat | q958 | `nix eval .#nixosConfigurations.q958.config.system.build.toplevel.drvPath` | `:42` baut direkt, ohne Zwischen-Output |
| 6 | Build-/Switch-Ergebnis | q958 | Exit-Code + `switch-to-configuration`-Log, getrennt | ein Kommando, ein Exit-Code, kein Log |
| 7 | aktive Systemgeneration | q958, **nach** Switch | `readlink -f /run/current-system` == gebauter Pfad | wird nicht geprüft (`scripts/deploy.sh:76` macht es, `q958-rebuild` nicht) |
| 8 | read-only Laufzeitmessungen | q958, **nach** Switch | `systemctl --failed`, `is-system-running`, Dienst-Proben | fehlt vollständig |
| 9 | Soll-Ist-Vergleich | Nobara (Soll) + q958 (Ist) | Diff zweier JSON-Berichte | kein Berichtsformat, keine Gegenstelle |
| 10 | maschinenlesbarer Bericht | Nobara, nach Rückkehr | z. B. `docs/audits/<datum>-q958.json` | existiert nicht; einzige Ausgabe ist `echo` in ein Fenster, das sich schließt |

**[VORSCHLAG]** Diese zehn Punkte sind genau die Schnittstelle für Variante D (7.4): ein
JSON-Bericht mit `source_rev`, `host_config_rev`, `lock_sha256`, `payload_sha256`, `drv_path`,
`switch_exit`, `active_system`, `checks[]`, `verdict`. Der Bericht darf **lesen und vergleichen**,
aber **nicht reparieren** (Vorgabe des Auftraggebers, Abschnitt 6 des Auftrags).

---

## 7. Möglichkeiten zur deklarativen Integration (A–D bewertet)

**Leitfrage des Auftraggebers:** *Der Launcher muss auch dann funktionieren, wenn q958 nicht bootet
oder seine Konfiguration fehlerhaft ist. Seine Existenz darf nicht von der Installation auf q958
abhängen.*

**[IST] Diese Eigenschaft ist eine reine Frage des Ablageorts.** Ein Launcher, der auf Nobara liegt
und lokal startet, erfüllt sie immer — unabhängig davon, ob q958 lebt. Ein Launcher, der als Datei
auf q958 läge (oder als Symlink auf ein q958-Mount), würde sie verletzen. Alle vier Varianten sind
daraufhin geprüft.

**Grundlage, die für alle Varianten gilt (nicht neu verhandelbar):**

| Rolle | Zuständigkeit |
|---|---|
| `/home/moritz/repos/mediNix-core` | kanonische Entwicklungsquelle |
| Host-Konfiguration q958 | bleibt im Vault-Baum |
| q958 | Deployment-Empfänger, read-only Prüfziel |
| Nobara | Entwicklungs- und Steuerungsrechner |

### 7.1 Variante A — Deployment-Skript versioniert in mediNix-core, auf Nobara per festem Symlink

**Was das konkret hieße:** `q958-rebuild` zieht nach `/home/moritz/repos/mediNix-core/tools/q958-rebuild`
(oder `tools/deploy/q958-rebuild`), `/home/moritz/.local/bin/q958-rebuild` wird ein Symlink dorthin.

| Kriterium | Bewertung |
|---|---|
| Launcher unabhängig von q958 | **ja** — Symlink und Ziel liegen beide auf Nobara |
| Versioniert / reviewbar | **ja** — Diff, `git log`, `tools/verify.sh` greifen |
| Aufwand | **niedrig** (1 Datei verschieben, 1 Symlink, 1 Doku-Zeile) |
| Risiko | **mittel-hoch** — genau das Muster, das bei `q958-secrets` **heute kaputt** ist (3.4) |

**[RISIKO]** Der Symlink ist eine unversionierte Zeile im Home, die auf einen versionierten Pfad
zeigt. Ändert sich der Pfad im Repo (BLUEPRINT-Archetyp, Umbenennung, `tools/` → `scripts/`), bricht
der Launcher — empirisch belegt, einmal bereits passiert. Ein Symlink prüft sich nicht selbst.

**[RISIKO]** Zusätzlich kollidiert ein versioniertes Deploy-Skript mit der Verfassung des Repos:
`/home/moritz/repos/mediNix-core/AGENTS.md` §1 sagt „**Kein Remote:** Zugriff auf Q958 oder externe
Hosts ist verboten (kein SSH/rsync/ping)". Ein Skript im Repo, das genau das tut, braucht eine
ausdrücklich begrenzte Ausnahme — sonst widerspricht das Repo sich selbst.

**Bewertung:** inhaltlich richtig, mechanisch fragil. Nur mit Selbstprüfung empfehlenswert (7.5).

### 7.2 Variante B — Desktop-Datei ebenfalls versioniert, per Symlink

**Was das konkret hieße:** `Q958-Rebuild.desktop` liegt im Repo, `~/Schreibtisch/Q958-Rebuild.desktop`
wird ein Symlink darauf.

| Kriterium | Bewertung |
|---|---|
| Launcher unabhängig von q958 | **ja** |
| Versioniert | **ja** |
| Aufwand | **sehr niedrig** |
| Risiko | **mittel** — doppelte Fragilität (Symlink **und** `.desktop`-Semantik) |

**[RISIKO] Plasma und Symlinks auf `.desktop`-Dateien:** Ob der Desktop eine verlinkte `.desktop`
startet, hängt von der Ausführungsumgebung ab (Trust-/`metadata::trusted`-Flag, `chmod +x`).
Ein Symlink erbt das Vertrauens-Flag nicht zuverlässig. Das ist ein Umgebungsdetail, das ich hier
**nicht gemessen** habe — es wäre vor der Umsetzung zu prüfen, nicht anzunehmen.

**[RISIKO]** Der `Exec=`-Pfad in der Datei zeigt weiterhin auf `/home/moritz/.local/bin/…`. Damit
hängen B und A an derselben zweiten Referenz: Datei versioniert, aber der Pfad darin ist wieder
unversioniert.

**Bewertung:** als Ergänzung sinnvoll, als alleinige Lösung nicht.

### 7.3 Variante C — NixOS-seitiges Audit-Werkzeug auf q958, deklarativ, fester Systempfad

**Was das konkret hieße:** ein Paket/Skript in der q958-Konfiguration
(`environment.systemPackages = [ … ]`), aufrufbar als `/run/current-system/sw/bin/<tool>`.

| Kriterium | Bewertung |
|---|---|
| Launcher unabhängig von q958 | **nein** — liegt auf q958, ist bei Bootfehler weg |
| Versioniert | **ja**, deklarativ im Flake |
| Aufwand | **hoch** (Nix-Paket, Modul, Option, Assertions, Test) |
| Risiko | **niedrig für Nobara**, **hoch für die Verfügbarkeit** |

**[IST] Was NixOS auf q958 deklarativ installieren kann — und was nicht:**
`environment.systemPackages` (Beispiel: `host.nix:94` → `pkgs.caddy`), systemd-Units, Timer,
tmpfiles, `/etc`-Dateien via `environment.etc`. Das alles wirkt **nur auf q958**.

**[IST] Was zwingend auf Nobara gepflegt werden muss:** das Desktop-Symbol, der Starter in
`~/.local/bin`, die Konsole, der SSH-Key, die Arbeitskopie des Repos. Diese Dinge liegen außerhalb
jeder NixOS-Konfiguration von q958.

**[IST] Kein Home-Manager vorhanden:** `rg -n "home-manager|homeManager"` liefert im
Host-Config-Baum **und** im Repo-Baum (`*.nix`) **keine Treffer**. `70-homeassistant/default.nix:9–12`
und `80-devnix/default.nix:9–12` sind leere Reservierungs-Slots (`imports = [];`), `00-core` importiert
nur `hardware-configuration`, `boot`, `users`, `locale`, `nix`. Es gibt also **keine** Mechanik, mit
der die q958-Konfiguration Dateien auf Nobara verwalten könnte — und sie soll es auch nicht.

**[RISIKO]** Ein Audit-Werkzeug, das nur auf q958 existiert, ist im Fehlerfall **nicht erreichbar** —
also genau dann nicht, wenn man es braucht. Es kann den Zustand „q958 bootet nicht" nicht bewerten.

**Bewertung:** als **zweite** Instanz (Ist-Erhebung auf dem Ziel) wertvoll, als **einzige** Instanz
unbrauchbar.

### 7.4 Variante D — gemeinsame Schnittstelle: maschinenlesbarer Bericht

**Was das konkret hieße:** Nobara erzeugt einen Soll-Bericht (`source_rev`, `lock_sha256`,
`payload_sha256`, `drv_path`), q958 erzeugt einen Ist-Bericht (`active_system`, `generation`,
`systemctl --failed`, Dienst-Proben), ein Vergleichswerkzeug bildet die Differenz. Beide Seiten
schreiben dasselbe JSON-Schema.

| Kriterium | Bewertung |
|---|---|
| Launcher unabhängig von q958 | **ja** (Sollerhebung lokal) |
| Versioniert | **ja** (Schema im Repo) |
| Aufwand | **mittel** (Schema + 2 Erheber + 1 Vergleich) |
| Risiko | **niedrig** — reine Leseoperationen, keine Schreibwirkung |

**[RISIKO]** Der Bericht ist nur so gut wie seine Erhebungsorte: Punkt 5/6/7/8 aus 6.3 brauchen
q958. Fällt q958 aus, bleibt der Soll-Bericht — und genau das ist die richtige Aussage („Soll steht
fest, Ist unbekannt").

**Bewertung:** die einzige Variante, die den Auftraggeber-Satz *und* die Audit-Anforderung
gleichzeitig erfüllt, ohne die Rollen zu verschieben.

### 7.5 Vergleichsmatrix

| | A Skript im Repo | B Desktop im Repo | C Audit auf q958 | D gemeinsamer Bericht |
|---|---|---|---|---|
| Launcher lebt bei q958-Ausfall | ja | ja | **nein** | ja |
| versioniert/reviewbar | ja | ja | ja | ja |
| überlebt Repo-Umstrukturierung | **nur mit Selbstprüfung** | nur mit Selbstprüfung | ja (deklarativ) | ja |
| Aufwand | niedrig | sehr niedrig | hoch | mittel |
| Risiko für Produktivhost | niedrig | niedrig | niedrig (aber Nutzen begrenzt) | niedrig |
| liefert Nachweis 1–4 (6.3) | teilweise | nein | nein | **ja** |
| liefert Nachweis 5–8 (6.3) | nein | nein | **ja** | **ja** |
| erfüllt „nicht automatisch reparieren" | ja | ja | ja | ja |

**[RISIKO] Kombination A+B ohne Selbstprüfung** reproduziert exakt den `q958-secrets`-Defekt:
zwei unversionierte Referenzen im Home, die auf versionierte Pfade zeigen, und niemand merkt es.
Der Unterschied zwischen „funktioniert" und „funktioniert heute" ist eine Prüfung.

---

## 8. Empfohlene Zielarchitektur

**[VORSCHLAG]** Die Empfehlung ist eine Kombination, keine Auswahl einer Einzelvariante. Sie hält
die vier Zuständigkeiten unverändert und macht die drei heute unsichtbaren Dinge (Quelle, Inhalt,
Ergebnis) sichtbar.

### 8.1 Bausteine

1. **Deploy-Skript versioniert (A), aber per Kopie installiert — nicht per Symlink.**
   Quelle: `/home/moritz/repos/mediNix-core/tools/deploy/q958-deploy` (Name bewusst neu, damit die
   bestehende Datei nicht stillschweigend ihre Bedeutung ändert). Installation nach
   `/home/moritz/.local/bin/q958-rebuild` per `install -m 0755` aus einem versionierten
   `deploy/install-launchers.sh`.
   **Begründung:** Die Kopie ist ein **stabiler Pfad**; ein Repo-Umbau kann sie nicht brechen. Der
   Installer prüft per SHA256, ob die installierte Kopie zur versionierten passt, und meldet
   Abweichung — das ist die Selbstprüfung, die A allein fehlt.

2. **Desktop-Datei versioniert (B), ebenfalls per Kopie installiert**, aus demselben Installer.
   `Exec=` zeigt auf den stabilen Pfad `/home/moritz/.local/bin/q958-rebuild` (nicht auf das Repo).
   `konsole` bekommt `--hold`, damit ein Fehler sichtbar bleibt.
   **Begründung:** Die `.desktop`-Datei ist dann reproduzierbar, ohne dass Plasma mit Symlink-Trust
   umgehen muss.

3. **Technische Basis: Weg C, nicht Weg A.** Also bauen **auf Nobara**, Closure importieren,
   Dead-Man scharf stellen, Health-Check, erst dann entschärfen — die Mechanik, die in
   `/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/scripts/deploy.sh:43–90` bereits
   existiert und erprobt ist.
   **Begründung:** Der Auftraggeber-Satz „Launcher muss funktionieren, wenn q958 nicht bootet" wird
   hier zur **stärkeren** Eigenschaft: Ein Evaluations- oder Build-Fehler berührt q958 **gar nicht**.
   Beim heutigen Weg wird `/etc/nixos` vor dem Build ersetzt (1.2, Schritt 7 vor 10).

4. **Kein Schreiben in den Vault (Stufe 1 entfällt).**
   `medinix.url = "path:./50-medinix"` wird durch einen Pfad auf die **Quelle** ersetzt
   (`--override-input medinix "path:/home/moritz/repos/mediNix-core"`, wie in
   `scripts/deploy.sh:48` bereits vorgesehen) oder die Spiegel-Kopie wird als **Build-Artefakt**
   deklariert und aus dem Vault-Git entfernt.
   **Begründung:** Beseitigt R4 und R5 in einem Schritt, ohne die Host-Config anzutasten.

5. **Audit-Werkzeug auf q958 (C) nur als Ist-Erheber**, deklarativ, read-only, ohne Repair-Recht.
   **Begründung:** Es ist die einzige Quelle für „was läuft wirklich", aber unerreichbar, wenn der
   Host nicht bootet — deshalb nicht die einzige Instanz.

6. **Gemeinsamer Bericht (D) als Vertrag.** Ein JSON-Schema im Repo, ein Soll-Erheber auf Nobara,
   ein Ist-Erheber auf q958, ein Vergleich ohne Schreibrecht.
   **Begründung:** Erfüllt alle zehn Nachweise aus 6.3 und macht „Soll steht, Ist unbekannt" zu einer
   ausdrückbaren Aussage.

### 8.2 Was die Zielarchitektur ausdrücklich **nicht** tut

- Sie verwaltet **keine** Dateien auf Nobara von q958 aus — das ist technisch nicht möglich
  (kein Home-Manager, siehe 7.3) und wäre eine Rollenverletzung.
- Sie repariert **keine** Abweichung automatisch. Der Vergleich meldet; der Mensch entscheidet.
- Sie entscheidet **nicht** über F2 / `hostIntegration.nftables` (9.1).
- Sie verschiebt die Host-Konfiguration **nicht** aus dem Vault.

### 8.3 Erwartete Wirkung je Risiko

| Risiko | Wirkung der Zielarchitektur |
|---|---|
| R1 uncommitteter Stand | **behoben** — Soll-Erheber verweigert dirty trees oder protokolliert sie sichtbar |
| R2 keine Revisionskennung | **behoben** — `system.nixos.label` aus `self.shortRev` + `configurationRevision`, plus Bericht |
| R3 kein Vergleich | **behoben** — `payload_sha256` auf beiden Seiten |
| R4 Vault-Beschädigung | **behoben** — Stufe 1 entfällt |
| R5 doppelte Wahrheit | **behoben** — nur noch eine Quelle |
| R6 unbegrenztes Löschen | **behoben** — kein `--delete` gegen `/etc/nixos`; Closure-Import statt Dateisync |
| R7 kein Rollback | **behoben** — Dead-Man + Health-Check aus Weg C |
| R8 Transport ohne Host-Auth | **offen** — eigene Entscheidung (9.4) |
| R9 Fehlerunsichtbarkeit | **behoben** — `--hold` + Logdatei + Bericht |
| R10 Scratch im Payload | **behoben** — Pfad-Input auf das Repo, `docs/` bleibt draußen |
| R11 Impure-Widerspruch | **geklärt durch Messung** im Soll-Erheber (`nix eval` protokolliert) |
| R12 `--delete` ohne Ausnahmen | **behoben** — entfällt mit dem Dateisync |

---

## 9. Offene Architekturentscheidungen

### 9.1 F2 / `hostIntegration.nftables` — **nicht entschieden, nicht entscheidbar hier**

**[IST]** `/home/moritz/repos/mediNix-core/default.nix:99–106` definiert
`hostIntegration.nftables` mit Default `"external"`. Die Host-Konfiguration setzt stattdessen
direkt `networking.nftables.enable = true;`
(`/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/50-medinix/host.nix:96`) und importiert
`52-security/526-zonen.nix` (13 119 B, im Repo getrackt).

**[IST]** `host.nix` ist **vom rsync ausgeschlossen** (`q958-rebuild:25`). Es existiert nur in der
Vault-Kopie (`ls /home/moritz/repos/mediNix-core/host.nix` → nicht vorhanden).

**[RISIKO]** Das Repo allein ist damit **kein vollständiger Reproduktionssatz** für q958: der
Host-Adapter, der nftables einschaltet und die Zonen-Firewall scharf macht, liegt außerhalb der
kanonischen Quelle. Wer nur das Repo hat, baut einen anderen Host.

**[OFFEN]** Ob die Host-Adapter-Datei in die kanonische Quelle gehört, ob `hostIntegration.nftables`
statt `networking.nftables.enable` benutzt werden soll, und wie die Exklusion dann aussieht.
Der Auftrag verbietet hier eine Antwort.

### 9.2 Weg A (Build auf dem Host) oder Weg C (Build auf Nobara)

**[OFFEN]** Der Auftraggeber-Satz („Launcher muss funktionieren, wenn q958 nicht bootet") ist bei
beiden erfüllt, weil der Launcher lokal liegt. Der **Unterschied** liegt woanders: Weg C berührt
q958 erst nach erfolgreichem Build, Weg A ersetzt zuerst `/etc/nixos`.

### 9.3 Bleibt die Host-Konfiguration im Vault-Baum?

**[OFFEN]** Der Auftrag sagt ja („bleibt im Vault-Baum"). Die Folge ist, dass der Vault ein
Git-Repo mit Code-Inhalt bleibt und der rsync aus dem Vault liest. Variante 8.1/4 löst das ohne
Umzug, indem nur die **Spiegel-Kopie** verschwindet.

### 9.4 Transport-Authentisierung

**[OFFEN]** `StrictHostKeyChecking no` + `UserKnownHostsFile /dev/null` (`config:27–28`) ist heute
bewusst gesetzt (der Host wurde mehrfach neu installiert). Ob es so bleibt, ist eine
Sicherheitsentscheidung, keine technische Notwendigkeit.

### 9.5 GC-Politik

**[OFFEN]** 7 Tage im Launcher (`:46`) gegen 14 Tage deklarativ (`00-core/nix.nix:10`). Welche Zahl
gilt, und ob die GC überhaupt im Deploy-Pfad laufen soll oder als eigener, geprüfter Schritt.

### 9.6 `rebuild-q958.sh`: existiert es?

**[OFFEN]** Es wird an zwei Stellen als kanonisch genannt (`AGENTS.md:39`, `RUNBOOK.md:57–70`),
liegt aber in keinem der beiden Bäume. `RUNBOOK.md:68–69` sagt selbst, der Pfad sei unbekannt und
man solle auf dem Host suchen. Solange das nicht geklärt ist, ist unklar, ob Stufe 3 (`:37`) beim
nächsten Lauf ein Werkzeug löscht.

### 9.7 Impure

**[OFFEN]** `RUNBOOK.md:30–31` („nötig") gegen `q958-rebuild:42` (nicht benutzt). Statisch fand sich
keine Impurity-Quelle. Die Auflösung braucht einen Lauf — und der ist hier verboten.

---

## 10. Migrationsplan in kleinen, überprüfbaren Schritten

**Regeln für diesen Plan:** jeder Schritt ist einzeln abnehmbar, keiner ist irreversibel, keiner
löscht etwas, jeder nennt seinen Nachweis. Schritte, die q958 berühren, sind als solche markiert
und brauchen eigenes Go.

### M0 — Entscheidungen einholen (nichts ändern)

Zu klären: 9.1, 9.2, 9.4, 9.5, 9.6. **Nachweis:** schriftliche Antworten.
Ohne M0 kein M1.

### M1 — Bestand einfrieren (nur lesen)

Ist-Zustand als Momentaufnahme festhalten: `sha256sum` über
`/home/moritz/.local/bin/q958-rebuild`, `/home/moritz/Schreibtisch/Q958-Rebuild.desktop`,
`/home/moritz/.ssh/config`, sowie `git -C /home/moritz/repos/mediNix-core rev-parse HEAD` und
`git -C /home/moritz/Obsidian rev-parse HEAD`.
**Nachweis:** eine Textdatei mit vier Hashes, zwei Revs, Datum. **Risiko:** null (nur lesen).

### M2 — Widersprüche auflösen, ohne Code zu ändern

Die drei belegten Doku-Widersprüche bereinigen (jeweils **eine** Quelle der Wahrheit):
`RUNBOOK.md:30–31` (impure) gegen `q958-rebuild:42`; `00-core/nix.nix:10` (14 d) gegen
`q958-rebuild:46` (7 d); `zonen-firewall-design.md:167` („mit Dead-Man") gegen den real
dead-man-freien Launcher.
**Nachweis:** Diff der Doku, der den Ist-Zustand beschreibt statt den Wunsch. **Risiko:** null.

### M3 — Soll-Erheber auf Nobara (read-only, ohne q958)

Ein Werkzeug, das **nur lokal** erhebt: Repo-Rev, Dirty-Status, Host-Config-Rev, `flake.lock`-Hash,
`nixpkgs`-Rev aus dem Lock, Anzahl zu übertragender Dateien, `payload_sha256` über den Baum.
Ausgabe: JSON nach `docs/audits/`.
**Nachweis:** ein JSON, das den heutigen Stand beschreibt. **Risiko:** null. **Berührt q958:** nein.

### M4 — Ist-Erheber auf q958 (read-only, deklarativ) — *braucht Go*

Als `environment.systemPackages`-Eintrag, der **nur liest**: `readlink -f /run/current-system`,
`nixos-rebuild list-generations --json`, `systemctl --failed --no-legend`, `is-system-running`,
Dienst-Proben. Kein Schreibrecht, kein Repair.
**Nachweis:** dasselbe JSON-Schema, gefüllt vom Host. **Risiko:** niedrig (nur lesen), aber es ist
ein Rebuild.

### M5 — Vergleichswerkzeug (nur Differenz, kein Repair)

Liest zwei JSON-Berichte, gibt `verdict: match|drift|unknown` aus und die abweichenden Felder.
**Nachweis:** ein Lauf gegen M3 + M4 mit `verdict: drift` (der heutige Zustand ist per Definition
Drift: keine Revisionskennung im System). **Risiko:** null.

### M6 — Deploy-Skript ins Repo, **installiert per Kopie**

`tools/deploy/q958-deploy` + `deploy/install-launchers.sh` (Kopie + SHA256-Selbstprüfung).
Der bestehende Launcher bleibt unverändert, bis M7 grün ist.
**Nachweis:** `install-launchers.sh --check` meldet „identisch"; `q958-rebuild` unverändert.
**Risiko:** niedrig, weil der laufende Pfad nicht angefasst wird.

### M7 — Umschalten auf den versionierten Pfad — *braucht Go*

`install-launchers.sh` schreibt `/home/moritz/.local/bin/q958-rebuild` neu (Kopie, `0755`) und die
`.desktop`-Datei (`--hold` ergänzt). Vorher: M6-Nachweis. Nachher: `--check` grün.
**Nachweis:** Hash-Vergleich installiert vs. versioniert; Desktop-Symbol startet und **hält** das
Fenster bei einem simulierten Fehler (z. B. unerreichbarer Host-Alias).
**Risiko:** mittel — der Deploy-Weg wird umgestellt; Rückweg = alte Kopie aus M1.

### M8 — Stufe 1 abschalten (Vault nicht mehr beschreiben)

Die Spiegelung `Repo → Vault/50-medinix` entfällt; der Flake-Input zeigt auf die Quelle
(`--override-input medinix "path:/home/moritz/repos/mediNix-core"`, Muster aus
`scripts/deploy.sh:48`).
**Nachweis:** `rsync --dry-run` gegen den Vault zeigt **keine** Änderung mehr; Vault `git status`
bleibt sauber; Trockenlauf der neuen Stufe 2 enthält keine Löschungen mehr.
**Risiko:** mittel — die Flake-Auswertung ändert ihre Eingabe; vorher `--dry-activate` (Weg C
`:56–60`).

### M9 — Rollback-Mechanik aus Weg C übernehmen — *braucht Go*

Dead-Man-Timer + Health-Check + „Timer nur bei Grün entschärfen" aus
`/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/scripts/deploy.sh:62–90` in den versionierten
Pfad übernehmen; GC **hinter** den Health-Check verschieben (heute `:46` davor).
**Nachweis:** ein Deploy mit absichtlich fehlschlagendem Health-Check rollt innerhalb der
Gnadenfrist zurück, ohne dass jemand eingreift. **Risiko:** hoch — das ist die einzige Änderung,
die im Fehlerfall selbsttätig das System umstellt; sie braucht einen Trockenlauf
(`--grace`) und eine Fensterzeit mit Anwesenheit.

### M10 — Altlasten benennen, nicht löschen

`/home/moritz/.local/bin/q958-secrets` (toter Symlink) und
`/home/moritz/.local/share/applications/q958-secrets.desktop` werden **gemeldet**, nicht entfernt
(Regel: gestoppt/kaputt ≠ löschen). Entscheidung beim Auftraggeber.
**Nachweis:** eine Zeile im Bericht. **Risiko:** null.

### Reihenfolge und Abhängigkeiten

```
M0 ──► M1 ──► M2 ──► M3 ──► M4 ──► M5
                        └────────────┴──► M6 ──► M7 ──► M8 ──► M9
                                                              M10 (jederzeit)
```

**Was dieser Plan bewusst nicht enthält:** keine Löschung, kein `git rm`, kein Entfernen der
Spiegel-Kopie aus dem Vault-Git (das wäre erst nach M8 und mit eigener Freigabe zu entscheiden),
keine Änderung an `host.nix`, keine Entscheidung zu F2.

---

## Anhang A — Belegverzeichnis (alle Messungen read-only, 2026-12-01)

| Beleg | Kommando | Ergebnis (Auszug) |
|---|---|---|
| A1 | `ls -la /home/moritz/.local/share/applications/` | kein `q958-rebuild.desktop`, nur `q958-secrets.desktop` |
| A2 | `ls -la /home/moritz/Desktop/` + `stat` | `Desktop → Schreibtisch` (Symlink), `Q958-Rebuild.desktop` 307 B, `-rwxr-xr-x` |
| A3 | `cat /home/moritz/.local/bin/q958-rebuild` | 53 Zeilen, Inhalt wie in 1.2 zitiert |
| A4 | `cat /home/moritz/.ssh/config` | Block `q958` Zeilen 22–29, `StrictHostKeyChecking no` |
| A5 | `git -C /home/moritz/repos/mediNix-core status --porcelain` | 8× ` M`, 1× `?? docs/audits/` |
| A6 | `git -C /home/moritz/Obsidian rev-parse HEAD` | `116375f834ac546e354bed615ca9d9ad3b8ed737` |
| A7 | `git ls-files …/50-medinix/ \| wc -l` | 438 (Vault) |
| A8 | `rsync -a --delete --dry-run --itemize-changes …` | `*deleting _MANIFEST.tsv`, `*deleting 51-ingress/_MANIFEST.tsv`, viele `>f..t`, `>f.st` |
| A9 | `du -sh …/nixos-config/50-medinix/` | 40 MB, davon `docs/archive/todo/_input` 33 MB |
| A10 | `git check-ignore -v docs/archive/todo/_input` | `.gitignore:61` |
| A11 | `git ls-files docs/archive/todo/_input \| wc -l` | 0 |
| A12 | `readlink -f /home/moritz/.local/bin/q958-secrets` | leer; `test -e` → NEIN (gebrochen) |
| A13 | `git log --follow --name-status -- q958-secrets.sh` | `R099 scripts/q958-secrets.sh → q958-secrets.sh` (Commit `1bb569a`) |
| A14 | `rg -n "nixos\.label\|configurationRevision\|shortRev" …/nixos-config/` | keine Treffer |
| A15 | `rg -n "home-manager\|homeManager" … (beide Bäume, *.nix)` | keine Treffer |
| A16 | `rg -n "builtins\.(getEnv\|currentSystem\|readFile…)\|<nixpkgs>" *.nix` | keine echten Treffer |
| A17 | `rsync -a --dry-run` Payload-Sicht | `tools/mcp_server.log`, `opencode.json`, `.directory`, `__pycache__`, `.agent-state.json` |
| A18 | `konsole --help \| grep hold` | `--hold, --noclose` vorhanden; `.desktop:5` nutzt es nicht |
| A19 | `cat …/flake.lock` | `medinix` nur `path`/`type`, kein `narHash` |
| A20 | `ls …/repos/mediNix-core/host.nix` | nicht vorhanden (nur in der Vault-Kopie) |

## Anhang B — Nicht durchgeführte Prüfungen (bewusst, laut Auftrag)

| Prüfung | Warum nicht | Was sie klären würde |
|---|---|---|
| `ssh q958 …` (Zustand, `/etc/nixos`, `rebuild-q958.sh`) | SSH verboten | Besitzverhältnisse in `/etc/nixos`, Existenz von `rebuild-q958.sh`, aktive Generation |
| `nix eval` / `nix flake check` | verboten | Impure-Frage (R11), `system.nixos.label`-Ist, Drv-Pfad |
| `nixos-rebuild --dry-activate` | verboten | ob die aktuelle Konfiguration überhaupt baut |
| `rsync` ohne `--dry-run` | verboten (Schreibwirkung) | — |
| `kubectl`/`systemctl` auf q958 | nicht zutreffend | — |

---

*Bericht erstellt 2026-12-01. Nur diese eine Datei wurde angelegt; sonst wurde nichts geändert,
nichts angelegt, nichts gelöscht, nichts committet, nichts deployt.*

`RECHERCHE-CALLS: 0 | EXTERN: 0` (ausschließlich lokale read-only-Inspektion; q958 nicht kontaktiert)

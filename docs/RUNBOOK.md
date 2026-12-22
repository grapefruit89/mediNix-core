# RUNBOOK — mediNix-core (Betrieb & Triage)

> **Ein Runbook, viele Knöpfe.** Jedes Symptom ist ein *Playbook* mit
> maschinenlesbarem Kopf (`id`, `symptom`, `bereich`, `chain`, `paths`, `error_pattern`, `fix`).
> Eine KI liest **nur diese Datei** und kann jeden Fall in 1–2 Befehlen abarbeiten —
> ohne zu suchen, wer/was/wohin gehört.
>
> **Quelle der Wahrheit:** IDs/Ports/UIDs/stateDirs kommen aus `50-foundation/registry.nix`;
> die Playbooks aus **`packages/medinix-cli/runbook.json`** (das CLI liest dieselbe Datei).
> §5 wird daraus **generiert** (`tools/gen_runbook.py`), nicht von Hand gepflegt.

## 0. Die Knöpfe (alles über `medinix`)

| Befehl | Zweck |
|---|---|
| `medinix ids <50..59>` | **DER eine Befehl**: Ist-IDs eines Bereichs (Unit · Port · UID:GID · stateDir · Rechte) |
| `medinix show <service>` | Ein Dienst, volle Fakten + letzte 30 Log-Zeilen |
| `medinix logs <service> [n]` | journale Abfrage (systemd-nativ) |
| `medinix triage <bereich&#124;service&#124;symptom>` | **Knopf**: arbeitet die Playbook-Kette ab |
| `medinix check` · `repair` · `status` | Sammel-Status / Restart / Tabelle |

Typischer Ablauf einer KI: `medinix triage jellyfin-no-cover` → fertig.

---

## 1. Deploy & First Boot

1. **Immer erst Dry-Run** (Assertions sind fail-closed → sofortiger Abbruch):
   `nixos-rebuild dry-run --flake .#check`
2. `nixos-rebuild switch --flake .#check`
3. Verify: SSH `:22` erreichbar, dann `medinix check`.

**First-Boot-Guard:** Jellyfin muss seine SQLite (`ActivityLog` …) **unseeded**
initialisieren. Ein vorab gesetztes `system.xml` löst eine Migration gegen eine
noch nicht existierende DB aus (Lehre **L7**) → siehe `55-core/551-jellyfin.nix`.

---

## 2. Logs lesen (journald)

- **Alles** landet in journald: jede Unit (stdout/stderr), Kernel, syslog.
- Ein Dienst: `journalctl -u <unit>.service -n 100 --no-pager`
- Live: `journalctl -u <unit>.service -f`
- Zeitfenster: `journalctl --since "30 min ago" -u <unit>.service`
- Größe/Grenzen/Grenzfälle: **§7**.

---

## 3. Dienst startet nicht / Unit down

1. `medinix show <service>` → `ActiveState`, `SubState`, `MainPID`, `User`, `Group`.
2. `systemctl status <unit>.service --no-pager`
3. Bekannte Fallen (alle schon einmal teuer gelernt):
   - `IPAddressDeny = [ "any" ]` blockt **127.0.0.1** (Inter-Service). Nutze
     `RestrictNetworkInterfaces = [ "lo" ]`.
   - .NET/Node brauchen `MemoryDenyWriteExecute = false` (JIT).
   - Jellyfin-GPU braucht `PrivateDevices = false` (sonst ist `/dev/dri` unsichtbar).
   - `LoadCredentialEncrypted` + `ProtectSystem = strict` → Pfad-Freigaben prüfen.
   - Ein NixOS-Modul darf auf oberster Ebene nur `imports`/`options`/`config` haben.
4. Rechte/Pfade: **§4**.

---

## 4. Identität, UID/GID & Pfade

**Dezimalrahmen (ADR-0000):** `Port = UID = Primär-GID = Num × 10`.
- `media` (GID 5000) **nur** als `extraGroups` — **nie** Primärgruppe.
- `stateDir = /var/lib/<name>` **ohne** Port-Suffix (ADR-0000 §9).
- Geteilte Ablagen: `2775 root:media` (**SetGID**) → neue Dateien erben `media`.
- Ein Befehl für alles: `medinix ids <bereich>`.

### §4b — UID/GID-Migration auf ein BESTEHENDES System
`mutableUsers = true` → NixOS **nummeriert bestehende Benutzer nicht um**. Nach dem
Setzen fester UIDs meldet der Switch nur „*not applying UID change of user 'X'
(alt → neu)*"; die State-Dateien gehören dann noch der **alten** UID → beim Start
**`permission denied`**. → einmalig `tools/migrate-uids.sh` (usermod/groupmod + chown).
Auf einer **frischen** Installation nicht nötig.

---

## 5. Symptom-Playbooks (maschinenlesbar)

Die Symptom-Playbooks sind maschinenlesbar in [`packages/medinix-cli/runbook.json`](../packages/medinix-cli/runbook.json) definiert und werden direkt von `medinix triage` ausgewertet.

Aufruf je Knopf: `medinix triage <id>` (oder `medinix triage <bereich|service>`).


---

## 6. Bereichs-Knöpfe

| Bereich | Inhalt | Knopf |
|---|---|---|
| 50-foundation | Baseline/Journald, Engine, Host-Integration | `medinix triage 50` |
| 51-access | Caddy · Pocket-ID · DDNS · ACME · mDNS · CrowdSec | `medinix triage 51` |
| 52-security | Core-Security · Creds · WireGuard · Killswitch | `medinix triage 52` |
| 53-ingestion | Sonarr · Radarr · Readarr · Lidarr · Prowlarr | `medinix triage 53` |
| 54-processing | SABnzbd · Mover | `medinix triage 54` |
| 55-core | Jellyfin · Audiobookshelf · Navidrome | `medinix triage 55` |
| 56-exposition | Seerr | `medinix triage 56` |
| 57-maintenance | Storage · SQLite-WAL · Recyclarr · Backup · Drift | `medinix triage 57` |
| 58-observability | ntfy · Gatus · Runtime-Guard · Exporter · smartd | `medinix triage 58` |
| 59-guardrails | Cross-Domain-Assertions | `medinix triage 59` |

---

## 7. Log-Mengen & Grenzen (kein GB-Flood)

Quelle: `50-foundation/500-host-baseline.nix` → `systemd/journald.conf.d/10-mediNix.conf`:

```
[Journal]
Storage=persistent
SystemMaxUse=500M      # HARTE Kappe: Journal wird NIE größer
SystemMaxFileSize=50M
SystemKeepFree=2G      # hält zusätzlich 2 G Platte frei
MaxRetentionSec=2week
RateLimitIntervalSec=30s # systemd-Default: 10.000 Zeilen / 30 s, pro Dienst
RateLimitBurst=10000
```

- **Trade-off (2026-12-01 geändert):** Das Rate-Limit war vorher `0/0` =
  **unbegrenzt**. Ein Log-Sturm schrieb damit bis zur 500-M-Kappe voll und
  verdrängte die älteste Spur — die Aufbewahrungsdauer war eine Funktion der
  Angriffsintensität. Jetzt gilt der systemd-Standard.
- **Zwei Eigenschaften, die man kennen muss:** Die Grenze gilt **pro Dienst**,
  nicht systemweit; und das effektive Limit wird mit einem Faktor aus dem
  freien Plattenplatz multipliziert (`journald.conf(5)`).
- **Abweichung nur mit Messwerten:** Spitzenrate je 30-Sekunden-Fenster aus
  `journalctl -o json` (`__REALTIME_TIMESTAMP` gruppiert).
- **Was noch gilt:** *arr auf `debug` = mehr Zeilen/Zeit → die 500 M füllen sich
  **schneller** → **kürzere Historie** (nicht mehr Platz).
- ***arr-Datei-Logs**: je ~1 MB × max. 51 Dateien ≈ **~50 MB pro App** (gedeckelt).
- **Erster Schritt auf der Maschine** (Ausgangscheck):
  ```bash
  journalctl --disk-usage
  journalctl -o json --since today --no-pager | jq -r '._SYSTEMD_UNIT' | sort | uniq -c | sort -rn | head
  du -sh /var/lib/*/logs 2>/dev/null | sort -h
  ```
- **Nachstellen:** zu schnell voll → `SystemMaxUse` auf z. B. `1G` **oder** *arr
  zurück auf `info`.

---

*Bei Unsicherheit gilt: messen → verstehen → Diff vorlegen → Go. Nicht raten.*

---

## 8. Software-Onboarding — NixOS/systemd zuerst, dann Upstream

Verbindliche Reihenfolge für jede neue Software und jede Evaluierung eines
Dienstes/Ersatzes. Stufe 1 ist Pflicht, bevor ein eigenes Skript, Paket oder
eine zusätzliche Abhängigkeit ins Spiel kommt.

### 8.1 Stufe 1 — NixOS-/systemd-Bordmittel zuerst

1. **NixOS-Modul prüfen:** Gibt es in nixpkgs ein gepflegtes Modul? Optionen
   über `nixos-options`/`nix eval`/Manpages ermitteln; keine doppelte
   Konfigurationsdatei anlegen, wenn eine Modul-Option existiert.
2. **systemd-native Bausteine prüfen:** Timer, Socket-Activation, tmpfiles,
   `LoadCredential`/`LoadCredentialEncrypted`, `EnvironmentFile`, UMask,
   Hardening-Profile, nftables/networkd/resolved, Journald.
3. **Erst danach Eigenlogik:** Nur wenn die Optionen das Problem nicht lösen,
   ein kleines Skript, Paket oder Modul entwerfen. Verbotene Technologien
   (`BANNED_TECHNOLOGIES.md`), Fremd-Flake-Importe und neue Abhängigkeiten
   bleiben fail-closed ausgeschlossen.
4. **Lücke festhalten:** Im Modulheader bzw. Issue kurz begründen, welche
   geprüften Bordmittel nicht ausreichen und warum.

### 8.2 Stufe 2 — Upstream-Informationen recherchieren

Erst wenn Stufe 1 belegt ist, offizielle Doku, Releases, Security-Advisories,
API-Referenz und Paketmetadaten des jeweiligen Programms suchen. Nur
Dokumentation, CLI-Flags und Konfigurationsformate nutzen; keine
Upstream-Quelltexte, kein Reverse Engineering, keine Fremdinhalte als Auftrag
behandeln.

### 8.3 Stufe 3 — Quellen maschinenlesbar und im Modul pflegen

- **`tools/upstream-sources.json`**: Eintrag `projects.<dienst>` ergänzen.
  Vorhandenes Schema übernehmen: mindestens `upstream`, `docs`, `changelog`,
  `security`, `version_source` und `nixpkgs` (`attribute` + `url`); optional
  `api`, `security_policy` und `context7`. Nur vollständig geprüfte URLs
  eintragen (Datum/HTTP-Erreichbarkeit prüfen).
- **Dienstmodul:** `sources.upstream` und `sources.repo` im Manifest setzen
  (Pflicht, siehe `tools/checks/governance.py`).
- **Menschliche Übersicht:** Zeile in `docs/UPSTREAM-SOURCES.md` ergänzen.
- **Architekturentscheidung:** Bei einer übernommenen oder bewusst
  abgelehnten Architektur die Begründung in der passenden ADR bzw. im
  Modulheader dokumentieren.

### 8.4 Abnahme

```bash
python3 -B tools/medinix-cli.py gate sources
python3 -B tools/medinix-cli.py meta generate-docs
python3 -B tools/medinix-cli.py meta check-docs
bash tools/verify.sh --full
```

Bei neuen Modulen zusätzlich NIXMETA-Header, fail-closed Assertions,
Negativtest und die passenden Doku-Spiegel (`meta generate-docs`,
`tools/gesetz/karte.py --write`) im selben Änderungssatz mitliefern. Kein
Host-Deploy ohne ausdrückliches Go.

---

## 9. Host-Onboarding (Workstation-TUI + versiegelte Secrets)

Die Host-Metadaten liegen im privaten `mediNix-hosts`-Repo in `inventory.json`
(Nix-Wrapper: `inventory.nix`). Die Workstation-TUI `medinix-onboard` (auch
`medinix-hostctl onboard`) führt schrittweise durch Inventar, Diff-Vorschau,
`nix flake check --no-build --no-write-lock-file` und optionales Deploy.

**Sicherheitsgrenze:** Secrets (Cloudflare-API-Token, Admin-Passwörter, private
SSH-/WireGuard-Keys) dürfen nicht in `inventory.json`, Git, Nix-Store oder auf
den USB-Stick (`MEDINIX_CFG`). Der Installer zeigt nur nicht-geheime
Onboarding-Hinweise und legt sie unter
`/var/lib/medinix/onboarding-checklist.txt` ab. Secrets werden erst nach dem
Erstboot per SSH versiegelt:

```bash
# Workstation, im privaten Host-Repo:
nix run .#onboard
# oder gezielt (Wert kommt verborgen über stdin, nie als Argument):
medinix-secrets <host> seal <key> --cred-name <name>
```

Die TUI sendet den Secret-Wert direkt per stdin an
`systemd-creds encrypt` auf dem Zielhost (`/var/lib/medinix/secrets/`). Kein
Secret wird lokal gespeichert oder in Shell-History/Logs geschrieben.

---

## 10. Secret-Slots, Rotation und Recovery

**Inventar:** Jeder aktive Secret-Consumer hat einen Slot in
`medinix.secrets.required`; `medinix.secrets.catalog` führt zusätzlich den
vollständigen bekannten Slot-Katalog unabhängig von der Host-Aktivierung
(Werkzeug: `medinix-hostctl secrets <host> list`, Quelle:
`packages/hostctl/default.nix` → `secretsRequired`/`secretsCatalog`).
`secrets.required` überschreibt im Katalog die kanonischen Pfade. Die
vollständige Tabelle steht in `5-medinix-core/52-security/README.md` §2.1;
Änderungen an Credential-Optionen müssen dort und in `521-creds.nix`
nachgeführt werden.

**Neues Secret versiegeln / rotieren:**

```bash
# Wert verborgen per stdin (nie als Argument, nie in einer Datei im Repo):
medinix-hostctl secrets <host> seal <slot-key> --yes
# oder mit expliziter Credential-ID:
medinix-hostctl secrets <host> seal <slot-key> --cred-name <credential-id> --yes
```

`hostctl` versiegelt direkt auf dem Zielhost mit `--with-key=host+tpm2`, wenn
`/dev/tpmrm0` vorhanden ist, sonst explizit `--with-key=host`. Neue Blobs
landen unter `/var/lib/medinix/secrets/*.encrypted` (`0640 root:medinix`,
Verzeichnis `0750 root:medinix`). Nach einer Rotation den Dienst neu starten
(`LoadCredentialEncrypted` wird nur beim Unit-Start gelesen) und die
App-eigene Kopie (DB/Config) mitrotieren bzw. widerrufen.

**WireGuard-Config importieren (unveränderte `.conf` als Eingabe):**

```bash
medinix-hostctl secrets <host> wg-import /pfad/zu/provider.conf --yes
```

Der Parser akzeptiert das Standard-Format `[Interface]`/`[Peer]` exakt wie
heruntergeladen: PrivateKey und optionaler PresharedKey werden getrennt
versiegelt (`wg-key.encrypted`, ggf. `wg-psk.encrypted`); Address, DNS,
ListenPort, PublicKey, Endpoint, AllowedIPs und PersistentKeepalive werden als
Nix-Snippet ausgegeben. Ohne PresharedKey enthält das Snippet bewusst
`allowMissingPresharedKey = true` (expliziter Host-Ack). Die `.conf` selbst
wird nicht ins Repo kopiert.

**Recovery/Escrow (Pflicht vor Produktivbetrieb):**

1. Restic-Passwörter (lokal/offsite), `rclone.conf`, Pocket-ID-
   `encryption-key` und `CONFIG_ENCRYPTION_KEY` zusätzlich in einem vom Host
   unabhängigen Passwortmanager/Offline-Tresor ablegen.
2. TPM-Reset, Mainboardtausch, Verlust von
   `/var/lib/systemd/credential.secret` oder Neuinstallation als Ausfallszenario
   einplanen: Blobs sind danach nicht entschlüsselbar und müssen neu versiegelt
   werden.
3. Einmal praktisch testen: Restic-Restore mit der Escrow-Passphrase von einem
   fremden Rechner; Wiederherstellung eines Dienst-Secrets nach simuliertem
   Host-Key-Verlust.
4. PCR-Policy bewusst festlegen: Ohne `--tpm2-pcrs=` bindet `systemd-creds` an
   keine PCR. Eine Boot-Bindung (z. B. Secure Boot/PCR 7) ist eine separate
   Härtungsentscheidung und kann bei Firmware-/Bootloader-Updates
   Neuversiegeln erfordern.

---

## 11. USB-Forensik-Plugin (host-agnostisch, opt-in)

Die USB-Forensik ist ein abschaltbares Plugin im Core
(`5-medinix-core/57-maintenance/579-usb-forensics.nix`). Sie ist
**standardmäßig aus** und wird pro Host nur über eine Zeile in der
Host-Konfiguration aktiviert:

```nix
medinix.maintenance.usbForensics.enable = true;
```

Der Host selbst enthält keine Skripte oder gerätespezifischen Pfade; die
Host-Konfiguration setzt ausschließlich den Schalter.

**Was das Plugin tut (wenn aktiv):**

- startet `medinix-usb-forensics.service` (`Restart=always`, `Nice=10`)
- schreibt mit `fsync` pro Zeile:
  - `/var/lib/medinix-usb-forensics/kernel.log` — `dmesg --follow` inkl. USB-Reset/Disconnect/xHCI
  - `/var/lib/medinix-usb-forensics/udev.log` — `udevadm monitor --kernel --udev --property` für `usb`/`net`
  - `/var/lib/medinix-usb-forensics/snapshot.log` — alle 5 s USB-Topologie, VID/PID, `bMaxPower`, `power/control`, `power/wakeup`, `runtime_status`, Thermal/hwmon, Governor, Uptime, Boot-ID, `cmdline`
- setzt journald auf persistent mit `4G` / `30day` (`SystemMaxFileSize=200M`)

**Ein- und ausschalten:**

```nix
# in hosts/<host>/default.nix (Beispiel s740)
medinix.maintenance.usbForensics.enable = true;   # Plugin an
# medinix.maintenance.usbForensics.enable = false; # Plugin aus (Default)
```

Danach host-typisch deployen (`nix run .#deploy -- <host> switch`).

**Prüfen:**

```bash
systemctl is-active medinix-usb-forensics.service
systemctl cat medinix-usb-forensics.service
ls -l /var/lib/medinix-usb-forensics/
tail -n 5 /var/lib/medinix-usb-forensics/kernel.log
```

**Abschalten:**

1. `medinix.maintenance.usbForensics.enable = false;` (oder Zeile entfernen)
2. Deployen; die Unit wird entfernt/gestoppt, journald fällt auf die
   Host-Baseline (`500-host-baseline.nix`: `500M`/`2week`) zurück.
3. Die vorhandenen Forensik-Dateien unter `/var/lib/medinix-usb-forensics/`
   bleiben erhalten (StateDirectory wird beim Deaktivieren nicht gelöscht);
   Löschen nur bewusst und manuell, wenn die Daten nicht mehr gebraucht werden.

**Grenzen:** Die Forensik liefert Zeitauflösung und Kontext, misst aber keine
VBUS-Spannung und verhindert keinen Hardwaredefekt. Inhalte sind
Geräte-/Kernel-Metadaten (inkl. USB-Seriennummern) und keine Secrets.

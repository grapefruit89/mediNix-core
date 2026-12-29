# Acquisition-Snippets aus der NotebookLM-Wissensbasis

**Quelle:** NotebookLM `❄️NixOs Knowledge Base` (Stand der Quellen: März 2026, 274 Quellen; u. a. nixarr, nixflix, *arr-Doku, TRaSH-/Self-Hosting-Quellen).
**Abgleich:** gegen `5-medinix-core/53-ingestion/` (531, 534, 535, arr-factory, 537, 538) am 2026-12-16.
**Charakter:** Konzept- und Fallstrick-Sammlung. Nichts davon ist hier verdrahtet; Übernahme nur über den Modul-Contract.

## Kurzfazit pro Programm

| Modul | Neues Wissen aus der KB? | Bewertung |
|---|---|---|
| 531-core-arrs / arr-factory | Teilweise: `.NET`-Hardening-Falle (`MemoryDenyWriteExecute`), RAM-Limits, UID/GID/Setgid-Muster, Persistenz/Log-Auslagerung | Repo hat Factory + `%d`/Key-Sync bereits; Hardening/RAM/Log-RAM-Disk als Prüfnotiz |
| 534-extended-arrs (Readarr/Lidarr) | Kaum: nur generische `.NET`/Persistenz-Punkte | Kein spezifischer Mehrwert |
| 537-recyclarr | **Explizite Lücke in der KB** — keine YAML-/Modul-Beispiele | Nichts zu importieren; Repo-Stand hält |
| 538-provisioning | Konzeptionell: nixflix-`postStart`-curl-Muster | Repo-Oneshot mit Flag-File ist robuster; Muster nur als Referenz |
| 54-processing (SABnzbd, Randbezug) | Ja: INI/Umask/Setgid/BindPaths/noexec-Patterns | Repo nutzt bereits UMask/InaccessiblePaths; `noexec`-Download-Partition als Option |

---

## Sonarr / Radarr / Prowlarr (531, arr-factory)

### 1. `.NET`-Hardening-Falle

- Sonarr/Radarr/Prowlarr/Lidarr/Readarr laufen als self-contained `.NET`-Binaries (Radarr ab v4, Sonarr v4) und **brauchen** `MemoryDenyWriteExecute = false;` — ein `MemoryDenyWriteExecute = true` bricht die Dienste (JIT).
- **Konsequenz:** Beim Service-Factory-Profil prüfen, ob `MemoryDenyWriteExecute` explizit `false` ist oder gar nicht gesetzt wird. Nie global auf `true` stellen.
- KB-Hinweis zu `.NET`-RAM: reserviert oft mehr als nötig; Begrenzung über `Slice = "background.slice"`, `MemoryHigh = "600M"` (triggert GC), `MemoryMax = "1G"`. Kein Muss, nur Option für kleine Hosts.

### 2. Datenbank

- Seit Sonarr v4 / Radarr v5 unterstützt Upstream PostgreSQL (nixflix optional); jeder Dienst braucht aber eigene DB und eigenen DB-User, gleicher Server möglich.
- **Abgleich Repo:** `50-foundation/BANNED_TECHNOLOGIES.md` verlangt SQLite+WAL, wo der Dienst es nativ unterstützt. PostgreSQL-Variante ist damit **kein** Übernahmekandidat, nur Hintergrundwissen.

### 3. Hardlinks, Atomic Moves, Rechte

- SABnzbd, die `*Arr`-Dienste und Jellyfin müssen auf demselben Mountpoint arbeiten, damit Hardlinks/Atomic Moves ohne doppelten Speicher funktionieren (KB-Beispiel: mergerfs `/mnt/storage` mit `category.create=ff`). Repo-ADR-57 entscheidet sich bewusst gegen mergerfs (Spindown), teilt aber die Anforderung „gleicher Pfadbaum“.
- Für Verschieben ohne `Permission Denied` bei 640-Dateien: feste UIDs/GIDs, gemeinsame Gruppe `media`, **Setgid-Bit 2775** auf Medien-/Download-Verzeichnissen per `systemd.tmpfiles.rules`. Repo: `UMask = "0002"` in arr-factory/539 und gemeinsame media-GID 5000 → Setgid auf Verzeichnissen prüfen falls Permission-Probleme auftreten.
- `ProtectSystem = "strict"` blockiert `curl`/`sh` im Service-Kontext — relevant für Provisionierungs-Skripte: die gehören in eine eigene Unit (Repo: 538), nicht in den App-Service.
- `/var/lib/<app>` muss persistent sein (Qualitätsprofile, Suchlisten); App-Logs können zur SSD-Schonung per `systemd.tmpfiles.rules` nach `/tmp` (RAM) ausgelagert werden. Repo: State-Persistenz vorhanden; Log-Auslagerung nur prüfen, falls SSD-Schreiblast ein Thema wird.

### 4. Prowlarr

- Synchronisiert Indexer zentral an Sonarr, Radarr, Lidarr, Readarr, Mylar3; unterstützt 24 native Usenet-Indexer, Newznab, 500+ Torrent-Tracker, Torznab, Cardigann-YAML, Proxy pro Indexer (SOCKS4/5, HTTP, Flaresolverr) und Release-Push an Downloader.
- **Keine** NixOS-spezifischen Indexer-Sync-Fallstricke in der KB. Repo-531/538 deckt das Provisioning bereits ab.

### 5. VPN-Fallstrick

- `nixarr` rät ausdrücklich davon ab, die `*Arr`-Dienste hinter ein VPN zu schalten (Rate-Limits). Repo: nur SABnzbd ist per VPN-Killswitch gebunden (525) — passt zur Empfehlung.

---

## 537 Recyclarr

- **Ausdrückliche Quellenlücke:** Die KB enthält **keine** Recyclarr-YAML-Beispiele, keine nixpkgs-Moduloptionen und keine Sync-Fallstricke zu Custom Formats/TRaSH-Guides.
- Einzige Berührung: nixflix folgt standardmäßig den TRaSH-Guides und hatte einen Breaking Change in der Recyclarr-Integration (`refactor recyclarr configuration #115`).
- **Kein Import möglich**; der deklarative Ansatz in 537 (Konfiguration + Credential-Pfade) bleibt führend.

---

## 538 API-Provisionierung (nixflix-`postStart`-Referenz)

Die KB belegt **kein** `postStart`-Muster direkt, beschreibt aber die nixflix-Logik: nach dem Start per `curl` gegen die lokale REST-API konfigurieren (Warten auf `/system/status`, dann `PUT /config/host` o. ä.), inkl. deutscher Sprachprofile. Als Referenz-Snippet (nicht übernehmen, siehe unten):

```nix
# Referenzmuster KB (nixflix-Idee), NICHT in 538 nachbauen:
systemd.services.radarr.postStart = lib.mkAfter ''
  until ${pkgs.curl}/bin/curl -s -f \
    "http://127.0.0.1:7878/api/v3/system/status" \
    -H "X-Api-Key: $(cat "$CREDENTIALS_DIRECTORY/radarr-api-key")" >/dev/null; do
    sleep 2
  done
  ${pkgs.curl}/bin/curl -X PUT "http://127.0.0.1:7878/api/v3/config/host" \
    -H "X-Api-Key: $(cat "$CREDENTIALS_DIRECTORY/radarr-api-key")" \
    -H "Content-Type: application/json" -d @config.json
'';
```

- **Fallstricke:** API-Key nie aus `$ENV`/Klartext, sondern aus `$CREDENTIALS_DIRECTORY`; `curl`/`jq` müssen im Unit-Pfad verfügbar sein (bei `ProtectSystem=strict` ggf. `ReadOnlyPaths`/Tool-Pfade); `postStart` läuft bei jedem Start erneut → Idempotenz nötig.
- **Abgleich Repo:** 538 macht das besser: eigener Oneshot `mediNix-provision` mit `ConditionPathExists = "!<flag>"`, `--debug`, Credential-Pfaden und einmaligem Lauf statt `postStart` pro Dienststart. Kein Umbau nötig; Snippet nur als Erklärung, warum der Oneshot-Ansatz gewählt ist.

---

## SABnzbd (Randbezug, 54-processing, aus derselben KB-Antwort)

- SABnzbd nutzt eine `.ini` **ohne** Env-Expansion; `api_key` und Usenet-Zugangsdaten stehen im Klartext → niemals ins `/nix/store`. Wegen schreibendem Zugriff auf die Config muss der Pfad beschreibbar sein oder Read-Only-Config + separates State-Verzeichnis kombiniert werden. Repo: Credential-/Config-Pfade über 521/539 vorhanden.
- Unter systemd wird `/etc/conf.d/sabnzbd` ignoriert; Netzwerk-Binding gehört in `sabnzbd.ini`. Repo setzt das über die Service-Konfiguration.
- **Isolation (KB-Muster netns):** eigener Network Namespace, nur Web-/API-Port per `veth` durchgereicht; `BindPaths` nur auf `incomplete`/`complete`, `InaccessiblePaths` für Medien und fremde States, Download-Partition mit `noexec`. Repo: UID+nftables-Killswitch + `InaccessiblePaths` (service-factory/539) statt netns; eine `noexec`-Option für die Download-Partition ist ein prüfbarer Härtegewinn, falls das Host-Mounting das zulässt (Skripte werden nach dem Download nicht ausgeführt).
- Rechte: UMask, gemeinsame Gruppe `media`, Setgid 2775 für Hardlinks — siehe oben.

---

## Allgemein

- Die KB deckt die *arr-Suite nur generisch ab (nixarr/nixflix-Erwähnungen, `.NET`-Fakten, Permissions); konkrete NixOS-Snippets für die einzelnen Dienste fehlen.
- Wertvollster konkreter Prüfpunkt: `MemoryDenyWriteExecute = false` für alle `.NET`-Arrs sicherstellen und Setgid/Rechte bei Hardlink-Problemen prüfen.

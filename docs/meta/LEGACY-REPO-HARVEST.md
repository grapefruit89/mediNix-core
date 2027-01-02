---
title: LEGACY-REPO-HARVEST — medienflake-taugliche Infrastruktur-Muster
status: historical
type: harvest
tags: [medinix, infrastruktur, muster, legacy, portierbar, abgearbeitet]
source_repos:
  - "github.com/grapefruit89/mynixos (HEAD 536929e, NMS v4.2, 2026-03-03)"
  - "github.com/grapefruit89/mynixos-v5 (HEAD 291f471, v7.1, 2026-05-20)"
summary: "Generische Infrastruktur-Muster aus den Legacy-Repos, die in einen reinen Medien-/Infrastruktur-Flake passen — ohne Host-Bezug und ohne Nicht-Medien-Dienste. Stand 2026-12-10: alle acht Punkte abgearbeitet (2 umgesetzt, 1 teilweise, 3 bereits vorhanden, 2 nicht anwendbar)."
---

# LEGACY-REPO-HARVEST — medienflake-taugliche Infrastruktur-Muster

> **Historisch (Issue #80, Stand 2026-12-27):** Alle Punkte abgearbeitet
> (siehe Abarbeitungsstand unten). Diese Datei ist Provenienz der Ernte,
> keine aktive Arbeitsliste; aktive Wahrheiten stehen in den verlinkten
> Modulen und in `docs/meta/antipatterns.md`.

> **Scope-Regel:** `mediNix-core` ist ein **Medien- & Infrastruktur-Flake (`50`–`59`)**.
> Diese Datei enthält deshalb **nur** generische, dienstunabhängige Muster.
> - Nicht-Medien-**Dienste** (Vaultwarden, Miniflux, Paperless, Readeck, Karakeep, Linkwarden,
>   n8n, Matrix, Valkey, Forgejo) liegen auf der Halde:
>   `Nobara-PC: /home/moritz/Obsidian/Nix Drama/LEGACY-APPS-HALDE.md`
> - **Host-/Hardware-Wissen**: `Nobara-PC: /home/moritz/Obsidian/Nix Drama/LEGACY-Q958-HARVEST.md`
> - **Verworfene Muster**: `mediNix-core/docs/meta/antipatterns.md` (`A-50` … `A-62` aus dieser Ernte,
>   `A-63` … `A-74` aus der v5-Ernte)

## Abarbeitungsstand (2026-12-10)

| Punkt | Ergebnis | Ort |
|---|---|---|
| `G1` Admin-Trigger | **umgesetzt** | `57-maintenance/578-admin-triggers.nix` |
| `G2` Tier-Grenze | **teilweise** (State-nicht-auf-Cold statt Namensliste) | `50-foundation/500-host-baseline.nix` |
| `G3` Egress pro Unit | bereits vorhanden | `50-foundation/hardening-profiles.nix` |
| `G4` `restartTriggers` | nicht übertragbar (Units werden generiert) | — |
| `G5` Log-Redaktion | nicht anwendbar (kein Log-Versand) | — |
| `G6` Appdata/Cache | bereits vorhanden | `576-backup.nix` + Fabrik (`offloadMediaCover`) |
| `G7` Restic-Ping | **umgesetzt** | `default.nix` + `576-backup.nix` |
| `G8` Jellyfin-XML | bereits vorhanden (idempotent) | `55-core/551-jellyfin.nix` |
| `G9` Landlock | teilweise (nur `RestrictFileSystems` im `network`-Profil) | `50-foundation/hardening-profiles.nix` |
| `G10` S3/Garage | kein Code nötig (`restic` spricht `s3:` nativ) | `576-backup.nix` Offsite-Pfad |
| `G11` `--read-data-subset` | **umgesetzt** | `576-backup.nix` + `default.nix` |

## Audit 2026-12-24 (#58) — dateiweiser Abgleich

Abgleich gegen mediNix-core `a7a49186`, Klassifikation über
Dateinamen/Pfade/Ernte-Doku/Antipatterns (Code, Skripte, CI und Tools
dateiweise; Doku nicht absatzweise bewiesen — ehrliche Grenze bleibt).

| Klasse | Dateien |
|---|---:|
| übernommen | 736 |
| verworfen / bereits offenes Issue (Antipattern oder #48–#57) | 228 |
| Halde (Obsidian/Q958/hosts) | 167 |
| verworfen | 20 |
| offen → Folgeissues | 25 |
| **gesamt** (mynixos 127, mynixos-v5 345, Nix-Grok 415, nix-workbench 289) | **1.176** |

Offene Punkte sind Issues, Regel für alle: nur übernehmen, was Sinn
macht, sonst begründet verwerfen — #59 Impermanence, #60 CVE-Gate,
#61 TPM2-Unlock gegen 521-creds, #62 Log-Pipeline/G5-Redaktion,
#63 PostgreSQL/Valkey, #64 Knowledge-DB, #65 HDD-Spinup-Monitor,
#66 Secrets-Rotation (SOPS-Dateien in öffentlichen Alt-Repos, keine
Werte hier). NixmitGROK ist gelöscht, kein Zugriff nötig (erledigt).
Bericht/TSV des Audits lagen nur lokal beim Agenten; diese Tabelle ist
die im Repo gesicherte Bilanz, die Datei-TSV bleibt Rest von #58.

> Die Abschnitte unten bleiben als **Begründung** stehen — nicht als To-do. Wer einen
> Punkt erneut aufgreift, liest zuerst den Statusblock: er sagt, warum er so ausging.

---

## G1 — Admin-Aktionen als systemd-oneshot statt Web-Panel


> **Status 2026-12-10 — UMGESETZT.** Produktiv in `57-maintenance/578-admin-triggers.nix`
> (`mediNix-admin-rebuild`, `mediNix-admin-gc`), Option `medinix.maintenance.adminTriggers`.
> Die Units tragen bewusst nur `Type/User/ExecStart/PrivateTmp/Journal/Timeout` —
> `ProtectSystem=strict` würde `nixos-rebuild` brechen (Header: `systemd_hardened: false`).
> Abweichung zur Vorlage: `--delete-older-than` statt `-d` (Rollback bleibt möglich).

**Problem im Legacy-Repo:** Ein Control-Panel (OliveTin) führte Shell-Kommandos aus, die per
`security.sudo.extraRules` mit `NOPASSWD` freigegeben waren — inklusive `nixos-rebuild`.

**Muster (`legacy/mynixos-v5/modules/core/admin-triggers.nix`):**

```nix
systemd.services = {
  "admin-rebuild" = {
    description = "NixOS System Rebuild (Switch)";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.nixos-rebuild}/bin/nixos-rebuild switch --flake /etc/nixos#nixhome";
      StandardOutput = "journal";
    };
  };
  "admin-gc" = {
    description = "NixOS Garbage Collection";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.nix}/bin/nix-collect-garbage -d";
    };
  };
};
```

Aufruf: `sudo systemctl start admin-rebuild`. Kein Panel, kein zusätzlicher Daemon, kein
`NOPASSWD`-Eintrag in `sudoers` — die Berechtigung ist die systemd-Policy selbst, und jeder Lauf
landet im Journal mit Start-/Endzeit.

**Warum medienflake-tauglich:** enthält keinen Dienstnamen und keinen Host-Pfad außer dem
Flake-Attribut in `ExecStart` (beim Portieren ersetzen). Ersetzt genau die Technologie, die
`BANNED_TECHNOLOGIES.md` über das DON'T-Register ausschließt.

**Portier-Hinweis:** `nix-collect-garbage -d` in einem Dienst ist scharf — es löscht **alle** alten
Generationen. Als Vorbild nur mit `--delete-older-than` übernehmen.

---

## G2 — Tier-Grenze als Assertion („kein Dienst schreibt auf das Kaltarchiv")

> **Status 2026-12-10 — TEILWEISE UMGESETZT, in korrigierter Form.**
> Die Vorlage („kein Dienst außer Mover schreibt auf Tier C") passt **nicht**: in mediNix
> liegt die Medienbibliothek selbst auf dem Cold-Tier, und *arr/Jellyfin schreiben dort
> legitim. Eine Ausnahme-Namensliste wäre genau `A-74`.
> Umgesetzt ist die belastbare Teilmenge: `50-foundation/500-host-baseline.nix` prüft jetzt
> zusätzlich, dass **kein StateDirectory auf `storage.backends.cold`** liegt
> (DB/WAL auf rotierender Platte). Die mediaRoot-Prüfung von vorher bleibt.
> Negativprobe belegt: Cold = `/var/lib` → Build bricht mit der neuen Meldung ab.

**Problem:** In einem Flake mit mehreren Speicherstufen weiß niemand, welcher Dienst heimlich auf die
Archivplatte schreibt. Ein `grep` findet das nur, wenn man danach sucht.

**Muster (`legacy/mynixos-v5/modules/core/storage-policy.nix:10-19,46-63`):**

```nix
let
  tierCExemptions = [ "storage-mover" "sabnzbd" "storage-init" /* … */ ];
  usesTierC = pathList: lib.any (p: lib.hasInfix paths.tierC (toString p)) pathList;

  unauthorized = lib.filterAttrs (name: svc:
    let cfgStrings = lib.flatten [
          (svc.serviceConfig.ReadWritePaths or [])
          (svc.serviceConfig.BindPaths or [])
          (svc.serviceConfig.BindReadOnlyPaths or [])
          (svc.serviceConfig.ExecStart or [])
          (svc.serviceConfig.EnvironmentFile or [])
        ];
    in !(lib.elem name tierCExemptions) && (usesTierC cfgStrings)
  ) config.systemd.services;
in {
  assertions = [{
    assertion = unauthorized == { };
    message = "Tiering-Verletzung: ${lib.concatStringsSep ", " (lib.attrNames unauthorized)}";
  }];
}
```

**Warum wertvoll:** dieselbe Mechanik wie die bestehende SQLite-Schutz-Invariante
(`50-foundation/500-host-baseline.nix:112-117`), nur generalisiert: **eine** Assertion deckt **alle**
Dienste ab, auch künftige. Der Fehler wird beim Build sichtbar, nicht erst beim Spindown-Zähler.

**Schwäche, die man beim Portieren beheben sollte:** die Ausnahme ist eine **Namensliste**
(`tierCExemptions`) — wird eine Unit umbenannt, kippt die Assertion stillschweigend in beide
Richtungen. Besser: Ausnahme als explizite Option am Dienst (`my.tier = "cold"`), nicht als String
im zentralen Array. Siehe `A-74`.

---

## G3 — Egress-Grenze pro Unit statt pro UID

> **Status 2026-12-10 — BEREITS VORHANDEN, nichts gebaut.** `50-foundation/hardening-profiles.nix`
> hat `networkPolicy.{loopback,internet,confined}` mit `IPAddressDeny/IPAddressAllow` und
> dokumentiert den eBPF-vs-Routing-Fallstrick (526) ausführlicher als die Vorlage.

**Problem:** Ein Dienst, der kompromittiert wird, darf nicht ins Internet telefonieren. Die
UID-Variante (nftables `meta skuid`) setzt voraus, dass jeder Dienst eine **eigene** UID hat.

**Muster (`legacy/mynixos-v5/modules/core/lib-helpers.nix:125-128`):**

```nix
IPAddressDeny  = "any";
IPAddressAllow =
  if network == "tailscale" then [ "100.64.0.0/10" "fd7a:115c:a1e0::/48" ]
  else if network == "full" then "any"
  else [ ];
```

Das ist cgroup-v2-Egress-Filterung: **kein** nftables, keine UID-Buchhaltung, wirkt auch für
`DynamicUser`-Dienste, die gar keine stabile UID haben.

**Warum medienflake-tauglich:** reine systemd-Option, kein Dienstbezug. Ergänzt das bestehende
UID-Routing (ADR-0011/ADR-52), ersetzt es nicht.

**Fallstricke:** `IPAddressAllow = "any"` ist der Default-Fall und damit wirkungslos; die Option
wirkt nur, wenn `IPAddressDeny` gesetzt ist. Und ein Dienst, der DNS braucht, muss seinen Resolver
ausdrücklich erlauben (Loopback), sonst bricht die Namensauflösung still.

---

## G4 — `restartTriggers` statt Timer für Konfigurationswechsel

> **Status 2026-12-10 — NICHT ÜBERTRAGBAR, dokumentiert statt gebaut.**
> `RestartTriggers=` wirkt auf **Store-Pfade**, die nicht Teil der Unit-Definition sind.
> In mediNix werden die Units vollständig generiert: ändert sich Paket oder Kommando,
> ändert sich die Unit, und systemd startet beim `switch` ohnehin neu. Ein Eintrag auf
> `ExecStart` wäre ein No-Op; ein Eintrag auf `/run/credentials/…` würde bei jedem Boot
> neu zünden. Für Secret-Rotation ist `LoadCredentialEncrypted` + bewusster Restart der
> richtige Weg — ein Timer wäre der falsche Hebel.

**Problem:** Ein Dienst läuft mit einem alten Secret oder einer alten Binary weiter, bis jemand
`systemctl restart` tippt. Ein Timer ist der falsche Hebel: er restartet auch ohne Änderung.

**Muster (mehrfach in v5: Vaultwarden, Miniflux, Paperless):**

```nix
systemd.services.<name>.restartTriggers = [
  config.services.<name>.package
  config.services.<name>.environmentFile   # oder adminCredentialsFile
];
```

systemd startet die Unit genau dann neu, wenn sich einer der referenzierten Store-Pfade ändert.
Bei Secret-Rotation und Paket-Updates ist das der deklarative Weg — ohne Cron, ohne Timer.

**Warum medienflake-tauglich:** reine systemd-Mechanik, ein Einzeiler, den jede Fabrik
(`service-factory.nix`) mitgeben kann.

**Vorbehalt:** `restartTriggers` restartet **hart**; bei einem Dienst mit langer Transkodierung
(Jellyfin) ist ein Neustart mitten im Stream ein Rückschritt. Dort bewusst weglassen.

---

## G5 — Log-Redaktion vor dem Versand (Idee, Werkzeug verboten)

> **Status 2026-12-10 — NICHT ANWENDBAR, dokumentiert statt gebaut.**
> Es gibt in mediNix **keinen Log-Versand**: `journald` bleibt lokal, Fremd-Logger sind
> verboten (BANNED §1). Ohne Versandweg gibt es keine Stelle, an der redigiert werden
> müsste. Die Regelsammlung bleibt als Referenz stehen, falls je ein Export dazukommt —
> dann ist die Redaktion Pflicht, nicht Option.

**Befund:** Das Legacy-Repo verschickte Logs per Vector weiter und maskierte sie vorher per Regex
(`legacy/mynixos-v5/modules/logging/vector-ram.nix:56-66`):

```text
/mnt/(media|hdd_pool)/[^\s]+        → [MEDIA_PATH]
Bearer\s+[A-Za-z0-9\-_\.]{20,}      → Bearer [REDACTED]
[0-9a-f]{8}-…-[0-9a-f]{12}          → [UUID_REDACTED]
("?api[_-]?key"?|"?token"?|"secret"?|"?password"?)\s*[=:]\s*\S+  → [CREDENTIAL_REDACTED]
```

**Was übernommen wird:** die **Regelsammlung** — Medienpfade, Bearer-Tokens, UUIDs,
`key=value`-Credential-Paare. Das ist Betriebswissen über die Form eigener Leaks.
**Was nicht übernommen wird:** Vector selbst. `BANNED_TECHNOLOGIES.md` schließt Third-Party-Logger
aus (journald), und `A-53` verbietet zusätzlich die Kombination `Storage=volatile` + Vector.

**Einsatzort in `mediNix-core`:** nicht als eigener Daemon, sondern (a) in `ExecStartPre`-Filtern
oder (b) als Redaktionsregel für `ntfy`-Alarme (581), damit Pfade nicht in Push-Nachrichten landen.

---

## G6 — Appdata/Cache-Trennung als Backup-Größenhebel

> **Status 2026-12-10 — BEREITS VORHANDEN, nichts gebaut.** `57-maintenance/576-backup.nix`
> schließt `transcodes`, `cache`, `Cache`, `incomplete`, `Downloads`, `logs` aus, und die
> Fabrik verlagert `MediaCover` per `BindPaths` aus dem State (`offloadMediaCover`).
> Ein zusätzlicher Ausschluss wäre geraten, nicht gemessen — deshalb keiner.

**Problem:** Ein Restic-Backup über `<state>/<dienst>` zieht die Cache-Verzeichnisse mit —
Thumbnails, Metadaten, Vorschaubilder. Das Backup wird groß, langsam und teuer, obwohl 90 % davon
nachbaubar sind.

**Muster (`legacy/nix-hermes/modules/30-storage.nix`, `Guides/GUIDE-appdata-cache-separation.md`):
zwei getrennte Klassen, zwei verschiedene Pfade:**

```text
Tier A (persist, gesichert)      Tier B (cache, NICHT gesichert)
<state>/<dienst>          vs.    <cache>/<dienst>
  DB, Config, Tokens               Thumbnails, Cover, transcodes, Vorschaubilder
  -> Restic-Pfad                   -> `--exclude-caches` / eigener Mount ohne Backup
```

Umsetzung: jeder Dienst bekommt **beide** Verzeichnisse (StateDirectory + CacheDirectory), und die
Backup-Pfadliste referenziert ausschließlich die State-Klasse.

**Warum medienflake-tauglich:** reine Pfad-Konvention, kein Dienstname, kein Host-Bezug. `mediNix`
trennt heute State gegen Medien (`mediaRoot`), aber **nicht** gegen Cache — Jellyfins
`/var/cache/jellyfin` und die Arr-Cover landen im Backup.

**Portier-Hinweis:** `services.restic.backups.<n>.exclude = [ "**/cache" ]` ist der billige
Sofortgewinn; die echte Trennung braucht `CacheDirectory` in der Fabrik.

---

## G7 — Restic mit Healthcheck-Ping (Dead-Man-Switch)

> **Status 2026-12-10 — UMGESETZT.** Option `medinix.maintenance.backup.healthcheckUrl`
> (`default.nix`, `null` = kein Ping) + Unit `mediNix-backup-healthcheck`, ausgelöst über
> `OnSuccess` von `restic-backups-mediNix` (zusammen mit dem Offsite-Copy, `lib.mkMerge`).
> Fail-Closed: `curl --fail` ohne `|| true` — ein stummer Ping ist derselbe Fehler wie ein
> fehlendes Backup. Eval-Probe: `OnSuccess = ["mediNix-backup-healthcheck.service"]`.

**Problem:** Ein Backup, das **nicht** läuft, meldet nichts. Restic meldet nur Fehlschläge, nicht
Abwesenheit.

**Muster:**

```nix
services.restic.backups.<name> = {
  healthcheckUrl = "https://hc-ping.com/<uuid>";   # Ping nach Erfolg
  backupPrepareCommand  = "systemctl stop <db>";   # konsistenter Schnappschuss
  backupCleanupCommand  = "systemctl start <db>";
  runCheck = true;
  checkOpts = [ "--with-cache" ];
  pruneOpts = [ "--keep-daily 7" "--keep-weekly 4" "--keep-monthly 6" ];
};
```

**Warum wertvoll:** `healthcheckUrl` schließt die Lücke „Backup-Timer seit drei Wochen stumm
ausgefallen". In `576-backup.nix` ist DB-safe Stop und Offsite vorhanden, ein Abwesenheits-Melder
fehlt.

**Warum medienflake-tauglich:** `healthcheckUrl` ist eine generische Restic-Option; der Zielendpunkt
(Healthchecks.io, eigener `ntfy`-Pfad, Gatus-Push) ist Konfiguration, nicht Code.

---

## G8 — Deklarative Jellyfin-Konfiguration (`encoding.xml`, `system.xml`)

> **Status 2026-12-10 — BEREITS VORHANDEN (und besser), nichts gebaut.**
> `55-core/551-jellyfin.nix` seedet `system.xml`, `network.xml`, `branding.xml`,
> `encoding.xml` und `sso-auth.xml` aus `55-core/data/` — **idempotent**
> (`if [ ! -f … ]`), statt sie bei jedem Start zu überschreiben, plus Assertions auf
> Transcode-Pfad im RAM und `<EnableThrottling>true</EnableThrottling>`.

**Problem:** HW-Transcode-Einstellungen, Pfade und Transcode-Threads werden per Web-UI gesetzt und
leben nur im State-Verzeichnis. Nach einer Neuinstallation oder einem Restore ist der Zustand weg.

**Muster (`legacy/nix-hermes/jellyfin_configs/*.xml` + `preStart`):**

```nix
encodingXml = pkgs.writeText "encoding.xml" ''<?xml version="1.0" encoding="utf-8"?>
  <EncodingOptions>
    <HardwareAccelerationType>qsv</HardwareAccelerationType>
    <EnableHardwareEncoding>true</EnableHardwareEncoding>
    <EnableDecodingColorDepth10Hevc>true</EnableDecodingColorDepth10Hevc>
    <!-- … -->
  </EncodingOptions>'';

systemd.services.jellyfin.preStart = ''
  install -Dm0640 ${encodingXml} <state>/jellyfin/config/encoding.xml
'';
```

**Warum wertvoll:** die QSV-Policy wird damit prüfbar und reproduzierbar; ein `grep` im Repo zeigt,
welcher Codec-Pfad aktiv ist. `551-jellyfin.nix` betreibt Tuning, aber die XML bleibt UI-Zustand.

**Vorbehalt:** `preStart` überschreibt bei **jedem** Start — Änderungen aus der UI sind damit
flüchtig. Das ist gewollt (deklarativ), muss aber im Modul dokumentiert sein, sonst sucht der
nächste Betreiber den Fehler in der UI.

---

## G9 — Landlock-LSM als zweite Sandbox-Ebene

> **Status 2026-12-10 — NICHT ERWEITERT, begründet.** `RestrictFileSystems` (Landlock)
> bleibt im `network`-Profil. Eine Ausweitung ohne pro-Dienst-Pfad-Audit würde FUSE
> (`/mnt/media`, Tier C) und die MediaCover-Bind-Pfade sperren — stiller Ausfall.

**Befund (`mynixos-knowledge-base/guides/GUIDE-Landlock-Isolation-Mastery.md`):** Landlock ist ein
unprivilegiertes LSM, mit dem ein Prozess seinen eigenen Dateisystem-Zugriff einschränkt — ohne Root,
ohne Namensraum. Damit lässt sich ein `DynamicUser`-Dienst enger binden, als reine Unix-Rechte es
können.

**Was davon in `mediNix-core` schon steckt:** systemd nutzt Landlock über
`RestrictFileSystems=` — im Profil `network` (Ingress/Security) bereits gesetzt
(`50-foundation/hardening-profiles.nix:185-190`, S-03). Eine zweite, eigene Landlock-Schicht wäre also
**kein neues Werkzeug**, sondern eine Erweiterung derselben Direktive auf weitere Profile.

**Warum sie hier trotzdem nicht flächendeckend eingebaut wird:**

- Ein FUSE-Mount (mergerfs/`/mnt/media`, Tier C) erscheint unter einem eigenen Dateisystem-Typ.
  `RestrictFileSystems` ohne `fuse` sperrt die Bibliothek für Jellyfin & *arr — die Dienste starten,
  aber lesen nichts. Das ist ein stiller Ausfall, kein lauter.
- `/var/lib/media-metadata` (MediaCover-Offload) und die Bind-Pfade der Fabrik kommen hinzu.
- Eine pauschale Liste in `base` würde damit genau die Dienste brechen, die den Flake ausmachen.

### Bestandsaufnahme FUSE-Nutzung je Profil (2026-12-10, gemessen)

Methode: Modulverbund mit aktivierten Medien-Diensten ausgewertet (`nix eval`), für jede Unit
`ReadWritePaths` / `ReadOnlyPaths` / `BindPaths` / `RestrictFileSystems` gegen
`storage.mediaRoot` und `storage.metadataDir` geprüft.

| Profil | Dienste (aktiv) | braucht `fuse` (`/mnt/media`) | braucht `metadataDir` | `RestrictFileSystems` heute |
|---|---|---|---|---|
| `dotnet` | sonarr, radarr, readarr, lidarr | **ja** | ja | — |
| `dotnet-gpu` | jellyfin | **ja** | ja | — |
| `nodejs` | audiobookshelf, navidrome | **ja** (navidrome nur media) | teilweise | — |
| `python` | sabnzbd | **ja** | nein | — |
| `network` | ntfy, caddy | nein | nein | **ja** (`@basic-api`, `@common-block`, `@temporary`, `@anonymous`) |
| `base` | kein Dienst mit Medienpfad | nein | nein | — |
| (kein Profil) | exportarr-* (585) | nein | nein | **ja** (gleiche Liste) |

**Ergebnis der Bestandsaufnahme:** `RestrictFileSystems` ist heute genau dort gesetzt, wo kein FUSE
gebraucht wird — das ist kein Zufall, sondern die Bedingung. Für die Medien-Profile müsste `fuse`
in die Liste, sonst startet der Dienst und liest nichts. Damit wäre der Gewinn auf „alles außer FUSE"
zusammengeschrumpft — bei realem Ausfallrisiko, wenn ein Pfad umzieht.

**Verdikt:** `RestrictFileSystems` bleibt dort, wo es belegt funktioniert (`network`). Ein
pro-Dienst-Pfad-Audit („welche Dateisystem-Typen braucht dieser Dienst wirklich?") ist Voraussetzung
für jede Erweiterung — ohne dieses Audit wäre es Raten mit Ausfallrisiko.

---

## G10 — S3-Objektstore als Offsite-Ziel für Restic

> **Status 2026-12-10 — KEIN CODE NÖTIG.** `offsite.repository` wird unverändert an restic
> durchgereicht; `s3:` funktioniert heute. Ein Garage-Modul wäre ein Nicht-Medien-Dienst
> → `LEGACY-APPS-HALDE.md`.

**Befund (`mynixos-knowledge-base/guides/GUIDE-S3-Object-Vault-Garage.md`):** Garage ist ein
Rust-S3-Server mit getrennten Metadaten-/Datenpfaden und eignet sich als zweiter Host oder als
Offsite-Ziel.

**Was davon in `mediNix-core` schon steckt:** `57-maintenance/576-backup.nix` reicht
`maintenance.backup.offsite.repository` unverändert an `restic` weiter. `restic` spricht `s3:`,
`sftp:`, `rclone:` und `rest:` nativ — ein S3-Ziel (Garage, MinIO, Cloud) funktioniert heute schon
**ohne eine Zeile Code**, inklusive `restic copy` und Offsite-Passwort-Credential.

**Was fehlt, ist kein Code, sondern Betrieb:** ein S3-Endpunkt braucht Zugangsdaten (Access-Key +
Secret-Key), und die dürfen nicht als Datei neben dem Repository-Passwort liegen. Der vorhandene
Weg ist `LoadCredentialEncrypted` — für S3 kämen `AWS_ACCESS_KEY_ID`/`AWS_SECRET_ACCESS_KEY` als
zweites Credential hinzu.

**Verdikt:** keine neue Option, kein neuer Dienst. Wer Garage will, betreibt es auf einem zweiten
Host und trägt `s3:http://<host>:3900/<bucket>` als `offsite.repository` ein. Ein Garage-Modul in
`mediNix-core` wäre ein Nicht-Medien-Dienst → Halde.

---

## G11 — `--read-data-subset` bei der Restic-Integritätsprüfung

> **Status 2026-12-10 — UMGESETZT.** Option `medinix.maintenance.backup.checkDataSubset`
> (Default `5%`, Assertion auf das restic-Format) + `check --read-data-subset=…` in
> `mediNix-backup-check`. Belegt am gebauten Skript und an einer Negativprobe
> (`5 prozent` → Build bricht ab).

**Befund (`mynixos-knowledge-base/guides/MASTER-CONFIG-RESTIC.md`):** `restic check` prüft ohne
Zusatz nur Metadaten und Struktur. Erst `--read-data-subset=N%` liest echte Datenblöcke und erkennt
stille Korruption (Bit-Rot, halb geschriebene Packs).

**Warum das zählt:** ein Backup, dessen Metadaten stimmen und dessen Daten unlesbar sind, meldet
„OK" — der Fehler fällt erst bei der Wiederherstellung auf, also im schlechtesten Moment.

**Was in `mediNix-core` fehlte:** `mediNix-backup-check` rief `restic check` ohne
`--read-data-subset`. Jetzt konfigurierbar über `maintenance.backup.checkDataSubset`
(Default `5%`), mit Assertion auf das Format (`<n>%` oder `<n>/<m>`).

---

## Was hier bewusst **nicht** steht

| Thema | Ort |
|---|---|
| Vaultwarden, Miniflux, Paperless, Readeck, Karakeep, Linkwarden, n8n, Matrix, Valkey, Forgejo | `Nix Drama/LEGACY-APPS-HALDE.md` |
| Kernel, zram, `/boot`, GPU, Impermanence, TPM, Firewall-Zonen | `Nix Drama/LEGACY-Q958-HARVEST.md` |
| `mkForce 0`, `sed`-SSH, `efibootmgr -B`, Klartext-Keys, `allow_anonymous`, tote Schalter | `docs/meta/antipatterns.md` (`A-50`–`A-74`) |
| Upstream-/Inspirations-Registry je Modul | bereits vorhanden: `docs/UPSTREAM-SOURCES.md`, `ADR-0001`, Feld `upstream_github`, Ratsche `tools/medinix-cli.py gate sources` |

## Gemessen (2026-12-10)

Beide zuvor offenen Punkte sind belegt — nicht per Annahme, sondern am erzeugten Artefakt.

### M1 — `IPAddressDeny` + `PrivateNetwork` tragen gemeinsam

- **Eval:** `mediNix-backup-check` (Profil `script`) liefert
  `PrivateNetwork = true`, `IPAddressDeny = ["any"]`, `IPAddressAllow = ["127.0.0.1","::1"]` —
  drei Direktiven, keine Kollision.
- **Gerenderte Unit** (`systemd.units."mediNix-backup-check.service".text`) enthält alle drei:
  `IPAddressAllow=` (2×), `IPAddressDeny=any`, `PrivateNetwork=true`.
- **`systemd-analyze verify`** auf der gerenderten Unit: **Exit 0** (einziger Hinweis:
  `StartLimitIntervalSec` in `[Service]` statt `[Unit]` — nixpkgs-Standard, nicht unser Feld).
- **`systemd-analyze security --offline`:** `✓ PrivateNetwork=` und
  `✗ IPAddressDeny=` (Allow-Liste nur localhost) werden beide erkannt, Gesamt-Exposure **0.8 SAFE**.

**Semantik:** In einem private network namespace existiert nur `lo`. Die Allow-Liste ist genau
`lo`-kompatibel — die Kombination ist also nicht widersprüchlich, sondern redundant-verstärkend:
`PrivateNetwork` entfernt die Interfaces, `IPAddressDeny` verhindert zusätzlich jede Adresse außer
Loopback, falls die Namespace-Konfiguration je aufgeweicht wird (Verteidigung in der Tiefe).

### M2 — `restartTriggers` ist überall verfügbar (und trotzdem hier nutzlos)

- **Pin:** nixpkgs `e713fda5ec9fad59317d86214b1ee646a11896ea` (aus `flake.lock`).
- **Eval-Probe:** `systemd.services.probe.restartTriggers = [ "/etc/probe.conf" ]` sowie eine
  Liste mit zwei Einträgen evaluieren fehlerfrei → die Option existiert auf **jedem**
  `systemd.services.<name>` (gemeinsames Service-Submodul, keine Sonderfälle).
- **Was nixpkgs daraus macht:** `X-Restart-Triggers=/nix/store/…-X-Restart-Triggers-probe` in
  `[Unit]` — ein **generierter Store-Pfad**, dessen Inhalt sich nur ändert, wenn sich die
  referenzierten Pfade (selbst Store-Pfade) ändern.

**Damit ist G4 endgültig entschieden:** die Option gibt es, sie hilft hier aber nicht. Bei
generierten Units ändert sich die Unit-Datei bei jeder relevanten Änderung ohnehin; ein
`restartTriggers` auf denselben Store-Pfad ist ein No-Op. Der Eintrag bleibt deshalb weg —
Begründung jetzt direkt im Code (`lib/service-factory.nix:155-162`).

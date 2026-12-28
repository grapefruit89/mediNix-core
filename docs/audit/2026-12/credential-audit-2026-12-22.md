---
title: Vollständiger Credential-Audit jenseits der API-Keys — 2026-12-22
status: active
---
# Vollständiger Credential-Audit jenseits der API-Keys — 2026-12-22

> **Audit-Status (Issue #80):** abgeschlossen, Luecken F-01 bis F-05 behoben (Status-Nachtrag im Bericht); aktive Nachweise in ADR-52-security verlinkt. Archiv-Ort nach `docs/CONVENTIONS.md` (`docs/audit/<jahr-monat>/` ist das einzige Archiv fuer Ausgemustertes); nicht als aktive Wahrheit lesen.


> **Auftrag:** Abschluss des Credential-Audits über API-Keys hinaus, Speicherung
> des Ergebnisses und Vorbereitung der dauerhaften Secret-Management-Entscheidung.
>
> **Charakter:** statische Code- und Konfigurationsprüfung. Keine Secrets gelesen
> oder ausgegeben, keine Live-Verbindung zu q958/s740, keine Commits, kein Push,
> kein Deployment.
>
> **Quellen:** `Nobara-PC: /home/moritz/repos/mediNix-core` (Arbeitsbaum,
> Stand 2026-12-22) und `Nobara-PC: /home/moritz/repos/mediNix-hosts`
> (`hosts/q958/default.nix`, `hosts/s740/default.nix`).
>
> **Status-Nachtrag 2026-12-22:** Die in §3/§6 beschriebenen Lücken F-01–F-05
> sind im Arbeitsbaum behoben; Umsetzung und Belege stehen in §8. Die Tabellen
> in §2 dokumentieren den Audit-Ausgangsstand.
>
> **Lesart:** `belegt` = im Code/der Host-Konfiguration gelesen; `offen` = im
> Betrieb nicht nachgewiesen oder als Restlücke dokumentiert. Die vier Ebenen
> Absicht / Definition / aktivierte Host-Konfiguration / Laufzeitwirkung bleiben
> getrennt.

## 1. Ergebnis in einem Absatz

`systemd-creds` sealed-only über `LoadCredentialEncrypted` ist der kanonische
und dauerhafte Weg (ADR-52 §ADR-521). Die nicht-API-Credentials sind weitgehend
erfasst: OAuth2-Proxy, Pocket-ID, Cloudflare DDNS/ACME, Restic/Rclone,
VictoriaLogs-TLS, Overlook, Jellyfin/Navidrome/SABnzbd sowie die
WireGuard-Haupt-Schnittstelle. **Nicht alles ist bereits versiegelt:** Es gibt
drei Code-Vertragslücken (EnvironmentFiles in `555`, optionale EnvironmentFiles
in `554`/`589`, Legacy-Speedport-Fallback in `513`), eine aktive Host-Ausnahme
(WLAN-PSK auf s740), eine nicht verdrahtete `lanMesh`-Credential-Bindung in
`500` sowie operative Restpunkte bei Recovery und PCR-/TPM-Bindung. Diese
Punkte sind Härtungs- und Betriebsaufgaben, **kein Grund für einen Wechsel des
Secret-Management-Verfahrens**.

LLM-Befragung vom 2026-12-22: **4/4 Modelle** (ChatGPT, DeepSeek, Gemini,
Claude) empfehlen `systemd-creds` für dieses Szenario. Details in §5 und
ADR-52 §ADR-521.

## 2. Inventar: Credentials jenseits der API-Keys

API-Keys selbst sind in `5-medinix-core/52-security/README.md` §2.1 und in der
Consumer-Matrix `5-medinix-core/52-security/521-creds.nix` erfasst; sie werden
hier nicht dupliziert.

| Bereich | Option / Quelle | Credential-ID | Consumer-Unit(s) | Bewertung |
| --- | --- | --- | --- | --- |
| Jellyfin-Admin-PW | `jellyfin.adminPasswordFile` oder `adminPasswordCredential` (`551-jellyfin.nix:70-76,297-320,718`) | `jellyfin-admin-pw` | `jellyfin.service`, Provisioner | `LoadCredentialEncrypted`; optional; App-DB-Ausnahme |
| Navidrome-Admin-PW | `navidrome.adminPasswordCredential` (`553-navidrome.nix:226-230`) | `nd-admin-pw` | `navidrome.service` | `LoadCredentialEncrypted`; optional; WAN-Guard verlangt Credential oder `setupCompleted` |
| SABnzbd-Serverlogin | `sabnzbd.serverCredentialFile` (`539-sabnzbd.nix:339-345`) | `mediNix-sabnzbd-server` | `sabnzbd.service` | `LoadCredentialEncrypted`; optional |
| WireGuard VPN | `vpn.privateKeyCredentialPath`, `vpn.peer.presharedKeyCredentialPath` (`525-vpn.nix:174-205`) | `wg-private-key`, `wg-preshared-key` | `wireguard-<if>.service` | sealed, Pfad/notMedia geprüft; PSK nur mit explizitem Ack optional |
| WireGuard LAN-Mesh | `network.lanMesh.privateKeyFile`, `peers[].presharedKeyFile` (`500-host-baseline.nix:698-710`, `521-creds.nix:52-68,423-428`) | vorgesehen `wg-private-key`, `wg-preshared-key` | `wireguard-<if>.service` | **Lücke F-01:** Pfade werden direkt an WireGuard gegeben, aber nicht per `LoadCredentialEncrypted` gemountet |
| Cloudflare DDNS | `dns.ddns.cloudflareTokenCredential` (`513-cloudflare-dns.nix:423-438,487-495`) | `cf-ddns-token` | `cloudflare-ddns.service`, `cloudflare-ddns-reconnect.service` | sealed; getrennt vom ACME-Token |
| Speedport-PW | `dns.ddns.wanIp.speedportPasswordCredential` **oder** `speedportPasswordFile` (`513-cloudflare-dns.nix:426-438,487-495`; `default.nix:1151-1160`) | `speedport-password` | `cloudflare-ddns*.service` | sealed-Variante vorhanden; **Lücke F-03:** Klartext-Fallback per `LoadCredential` weiter erlaubt |
| Cloudflare ACME | `ingress.tls.acmeCredential` (`514-acme.nix:59-79,141-148`) | `cf-token` | `acme-<host>.service` | sealed; `EnvironmentFile` enthält nur Runtime-Credential-Pfad + Tuning |
| Pocket-ID | `pocketId.encryptionKeyCredential` (`512-pocket-id.nix:173-180,255-256`) | `encryption-key` | `pocket-id.service` | sealed; Pflicht bei aktiver Instanz; `ENCRYPTION_KEY_FILE=%d/...` |
| OAuth2-Proxy | `oauth2Proxy.clientSecretCredential`, `cookieSecretCredential` (`517-oauth2-proxy.nix:131-145`) | `client-secret`, `cookie-secret` | `oauth2-proxy.service` | sealed; beide Pflicht bei aktivem Proxy |
| Restic lokal | `maintenance.backup.passwordCredentialPath` (`576-backup.nix:174-180,197-252`) | `restic-password` | `restic-backups-mediNix.service`, `mediNix-backup-check.service` | sealed; Legacy-`passwordFile` per Assertion verboten |
| Restic offsite | `maintenance.backup.offsite.passwordCredentialPath`, `rcloneConfigFile` (`576-backup.nix:230-245`) | `restic-password-offsite`, `rclone.conf` | `mediNix-backup-offsite-copy.service` | sealed; `RCLONE_CONFIG=%d/rclone.conf` |
| VictoriaLogs-TLS | feste Pfade in `580-victoria.nix:89-121,309-310` | `medinix-collector-tls-key`, `medinix-collector-tls-cert` | `victorialogs.service` | Key sealed mit `--with-key=host`; Public-Cert per plain `LoadCredential` (kein Secret) |
| Overlook | aktive Source-`credentialFile` (`589-overlook.nix:90-115,244-264,354-392`) | `overlook-<source>` bzw. `<app>-api-key` | `overlook.service` | sealed; Wrapper exportiert Werte in die Prozessumgebung |
| Host-Credentials | `medinix.host.credentials.*` (`default.nix:137-143`, `521-creds.nix:20-22`) | hostdefiniert | hostdefinierte Units | sealed-Pfad geprüft; kein In-Tree-Consumer |
| ReadMeABook | `readmeabook.databaseUrlFile` (`555-readmeabook.nix:84-94,270,317`) | keine Credential-ID | `readmeabook-migrate.service`, `readmeabook.service` | **Lücke F-02:** reguläre `EnvironmentFile` mit `DATABASE_URL` und optional `CONFIG_ENCRYPTION_KEY` |
| Seerr | `seerr.envFile` (`554-seerr.nix:51-54,150-152`); `secrets.seerrEnvFile` (`521-creds.nix:36,463`) | keine | `seerr.service` | **Lücke F-02:** optionale Klartext-EnvironmentFile; `secrets.seerrEnvFile` ist sealed geprüft, aber ohne In-Tree-Consumer |
| Overlook-Zusatz | `overlook.environmentFile` (`589-overlook.nix:299-305,387`) | keine | `overlook.service` | **Lücke F-02:** optionaler Klartext-Fallback |
| Root-Break-Glass | `rootHashedPasswordFile` (`522-deploy-lockdown.nix:168-172,210-226`) | keine | `users.users.root.hashedPasswordFile` | Hash-Datei unter `/var/lib/medinix/secrets/root.passwd.hash`; kein `systemd-creds`; auf q958 und s740 auf `null` gesetzt |
| WLAN-PSK (Host) | `hosts/s740/default.nix:77-81` | keine | `wpa_supplicant`/`iwd` / `networking.wireless` | **Lücke F-04 (aktiv):** `secretsFile = "/var/lib/medinix/wireless.env"` ist eine unversiegelte Datei |
| Installer-Bootstrap | `509-installer.nix:140-156,534-543,691-711` | keine | Installer-USB / Zielhost | `*.psk`, `github-token`, `cluster-join.key`; transient bzw. als Bootstrap-Ausnahme dokumentiert |
| Host-SSH-Keys | `networking`/OpenSSH-Standardpfade, initrd bindet denselben Host-Key (`hosts/q958/default.nix:216-244`) | keine | `sshd`, initrd-`sshd` | Host-Layer, nicht systemd-creds; Dateisystem-/Bootloader-Schutz |
| LUKS/TPM2 | optional `medinix.security.fde` (`520-core-security.nix:252-264`) | keine | Boot/initrd | Host-Layer-Keyslot, kein Payload-Credential; nicht Teil des systemd-creds-Vertrags |

## 3. Befunde

### F-01 — `lanMesh` ist als sealed deklariert, aber nicht als Credential verdrahtet (hoch, offen)

`521-creds.nix:52-68` prüft `network.lanMesh.privateKeyFile` und die Peer-PSKs
auf sealed Pfade und `notMedia`. `500-host-baseline.nix:698-710` reicht genau
diese Pfade aber direkt als `privateKeyFile`/`presharedKeyFile` an
`networking.wireguard.interfaces` weiter. Es gibt in `500` keinen
`LoadCredentialEncrypted`-Eintrag für die `wireguard-<if>.service`-Unit. Damit
widerspricht sich der Vertrag: Ein `.encrypted`-Pfad ist für WireGuard kein
lesbarer Klartextschlüssel; ein Klartextpfad wird von 521 abgelehnt. Kein
aktueller Host aktiviert `lanMesh` (q958/s740: nein). Vor Aktivierung muss die
Unit die Credentials laden und die WireGuard-Optionen auf die
`%d`/`/run/credentials/...`-Pfade zeigen; bis dahin ist die Funktion als
nicht einsatzbereit zu behandeln.

### F-02 — EnvironmentFiles als Secret-Pfad (hoch, offen)

Drei Module erlauben reguläre `EnvironmentFile`-Pfade, die Secrets enthalten
können:

- `555-readmeabook.nix:84-94`: `databaseUrlFile` enthält `DATABASE_URL` und
  optional `CONFIG_ENCRYPTION_KEY`; die Datei wird unverändert an beide Units
  gegeben. Es gibt keine sealed-Pfad-Prüfung und kein `LoadCredentialEncrypted`.
- `554-seerr.nix:51-54,150-152`: optionales `envFile` für Laufzeitvariablen.
- `589-overlook.nix:299-305,387`: optionales `environmentFile` als Fallback;
  der Standardweg (`sources.*.credentialFile`) bleibt sealed.

Keine dieser Optionen ist in `hosts/q958/default.nix` oder
`hosts/s740/default.nix` gesetzt. Der Vertrag ist dennoch offen: Sobald eine
Option auf einen Klartextpfad zeigt, liegt ein Secret unversiegelt auf Platte.
Empfehlung: Secrets aus `databaseUrlFile`/`CONFIG_ENCRYPTION_KEY` in sealed
Credentials überführen und per Start-Wrapper in `%d` auflösen; optionale
EnvironmentFiles als reine Nicht-Secret-Konfiguration deklarieren oder
fail-closed verbieten.

### F-03 — Legacy-Speedport-Passwortdatei (mittel, offen)

`513-cloudflare-dns.nix:436-438,494-495` bindet `speedportPasswordFile` per
plain `LoadCredential` ein. Das Beispiel in `default.nix:1159` nennt dagegen
eine `.encrypted`-Datei, die in diesem Pfad als Klartext missverstanden werden
kann. `521-creds.nix` verbietet `tokenFile` und `passwordFile`, aber nicht
`speedportPasswordFile`. Auf q958 ist der Speedport-Provider nicht aktiv
(`provider` bleibt Default `external`), dennoch sollte der Fallback zugunsten
von `speedportPasswordCredential` entfernt oder per Assertion abgelehnt werden.

### F-04 — Aktive Host-Ausnahme: WLAN-PSK auf s740 (hoch, offen)

`Nobara-PC: /home/moritz/repos/mediNix-hosts/hosts/s740/default.nix:77-81`
setzt:

- `networking.wireless.secretsFile = "/var/lib/medinix/wireless.env"`
- `networks."MagentaWLAN-UUU8".pskRaw = "ext:psk_home"`

Damit liegt der WLAN-PSK in einer unversiegelten Datei außerhalb des
systemd-creds-Vertrags. Das ist die einzige im Audit gefundene **aktive**
Klartext-Ausnahme auf einem Host. `systemd-creds` ist für
`wpa_supplicant` nicht ohne Wrapper/Unit-Änderung nutzbar; die Datei muss
mindestens `0600 root:root` sein und als bewusste Betriebsausnahme dokumentiert
oder über einen `LoadCredentialEncrypted`-Wrapper in `wpa_supplicant.service`
migriert werden.

### F-05 — Versiegelungsmodus und PCR-Bindung (mittel, offen)

`packages/hostctl/secrets.py:122-132` ruft `systemd-creds encrypt --name=...`
ohne `--with-key` auf. Der Systemd-Default ist `auto`: Auf einem Host mit TPM2
und persistentem `/var/lib/systemd` wird damit effektiv `host+tpm2` gebunden,
aber die Bindung ist nicht explizit erzwungen. Außerdem setzt der Aufruf kein
`--tpm2-pcrs`; laut `man systemd-creds` (systemd 259) wird ohne diese Option an
**keine** PCR gebunden. Für reproduzierbare Härtung sollte die Bindung explizit
dokumentiert und bei Bedarf (`--tpm2-pcrs=...`) gesetzt werden. Das ist eine
Betriebs-/Tooling-Härtung, keine Abkehr von systemd-creds.

### F-06 — Recovery und Rotation (mittel, offen)

`--with-key=host+tpm2` bindet an TPM2 **und** `/var/lib/systemd/credential.secret`.
TPM-Reset, Mainboardtausch, Verlust des Host-Keys oder eine Neuinstallation
machen die Blobs unbrauchbar (siehe auch `576-backup.nix:60-90`). Für
Restic-Passwörter, `rclone.conf`, Pocket-ID-`encryption-key` und
`CONFIG_ENCRYPTION_KEY` muss ein vom Host unabhängiger Recovery-Speicher
existieren; der Restore ist einmal praktisch zu testen. Rotation bleibt
erforderlich; nach einer Kompromittierung genügt Neuversiegeln nicht.

### F-07 — App-DB-/Config-Kopien (akzeptierte Restgrenze)

Sonarr, Radarr, Prowlarr, Lidarr, Readarr, SABnzbd, Seerr, Jellyfin,
Navidrome, Audiobookshelf, ReadMeABook, DroppedNeedle und der Jellyfin-Desktop-
Player speichern Zugangsdaten oder Tokens in ihrem eigenen State (Config,
SQLite/DB, Player-Profil). Das ist ohne App-Änderung oder Key-Proxy nicht
vollständig vermeidbar und bleibt als dokumentierte Ausnahme bestehen
(`README.md` §2.2). Konsequenz: State-Verzeichnisse nur für Dienst-UID lesbar,
Backups verschlüsseln (`576` sichert die State-Verzeichnisse mit), keine
Secrets in Logs/`argv`, Rotation berücksichtigt die App-Kopie.

### F-08 — Tote/legacy Optionen (niedrig, Aufräum-Backlog)

- `medinix.secrets.seerrEnvFile` und `medinix.secrets.navidromeOidcFile` werden
  in `521-creds.nix` auf sealed Pfade geprüft, haben aber keinen
  `LoadCredentialEncrypted`-Consumer in-tree. `577-hygiene.nix` prüft einige
  davon nur auf Existenz.
- `medinix.secrets.usenetEnvFile` (`default.nix:1540-1544`) hat keinen Leser.
- `medinix.host.credentials` wird nur validiert; die Einbindung in Units ist
  Host-Verantwortung.

Diese Optionen sind keine aktiven Lecks, aber irreführend, weil sie einen
fertigen sealed-Consumer suggerieren.

### F-09 — Kein Secret, aber erklärungsbedürftig: Gatus-Push-Token (niedrig)

`582-gatus.nix:270-279` nutzt den Default `"mediNix-dashboard-local"` als
Bearer-Token für die lokale Gatus-Push-API. Der Token steht bewusst im
Store-Skript (`582-gatus.nix:378`) und ist kein Secret, solange Gatus strikt
loopback bleibt. Bei externer Exposition muss er ersetzt und versiegelt werden.

## 4. Abgleich mit dem aktiven Host-Zustand

| Host | Relevante Aktivierung | Feststellung |
| --- | --- | --- |
| q958 | `vpn.enable = true`, `privateKeyCredentialPath = /var/lib/medinix/secrets/wg-key.encrypted`, `allowMissingPresharedKey = true` (`hosts/q958/default.nix:121-137`) | WG-Key sealed; PSK fehlt bewusst per Host-Ack (HNDL-Restrisiko). `victoria.logs.tls.enable = true` nutzt `580` mit host-gebundenem sealed Key. `rootHashedPasswordFile = null`. Keine `readmeabook`/`seerr`/`overlook.environmentFile`-Aktivierung; `acme`/`pocketId`/`oauth2Proxy` nicht aktiv. |
| s740 | `networking.wireless.secretsFile = /var/lib/medinix/wireless.env` (`hosts/s740/default.nix:77-81`) | **F-04 aktiv:** WLAN-PSK unversiegelt. `rootHashedPasswordFile = null`; keine weitere Core-Credential-Aktivierung gefunden. |

Die Live-Dateirechte und der tatsächliche Entschlüsselungs-/Restore-Erfolg
wurden in diesem Audit nicht gemessen (keine Remote-Verbindung); sie bleiben
Betriebsnachweis.

## 5. LLM-Konsultation vom 2026-12-22

Frage an vier Modelle im Debug-Browser (Chrome unstable, persistentes Profil;
keine Tonwiedergabe): Vergleich von `systemd-creds` sealed-only gegen
`sops-nix` und `agenix` für zwei NixOS-Hosts, Single-Node, systemd-first,
keine Secret-Blobs in Git/Store, `LoadCredentialEncrypted`, Vertrag in `521`.

| Modell | Chat | Votum | Kernbedingung |
| --- | --- | --- | --- |
| ChatGPT | `https://chatgpt.com/c/6b2a5a3b-2684-83eb-a89c-27a896abd597` | systemd-creds gewinnt dauerhaft | Recovery/TPM-Ausfall, unversiegelte EnvironmentFiles beseitigen, App-Kopien als Restgrenze akzeptieren, Rotation |
| DeepSeek | `https://chat.deepseek.com/a/chat/s/8273715c-4d4d-4170-83a3-0765bb2791c8` | systemd-creds gewinnt dauerhaft | Kein Git-Ciphertext/PKI; 1-MB-Limit, Root-Grenze und manueller Recovery-Prozess dokumentiert; EnvFiles pragmatisch schließen |
| Gemini | `https://gemini.google.com/app/32b40015a938614a` | systemd-creds gewinnt unter Bedingungen | EnvFiles/Speedport schließen, Recovery außerhalb des Hosts verankern, App-DB-Kopien isolieren |
| Claude | `https://claude.ai/chat/071bb63f-2c1d-3a01-9c2b-9278d1d0243d` | systemd-creds gewinnt | Recovery extern testen, PCR-/Boot-Schutz bewusst festlegen, EnvFiles migrieren; ADR erst nach Erledigung als „erfüllt“ markieren |

Gemeinsamer Tenor: **Kein Technologiewechsel.** Die verbleibenden Punkte sind
Härtung und Betrieb. `sops-nix`/`agenix` wären nur bei grundlegend geänderter
Architektur wieder ein Thema (verschlüsselte Secrets ausdrücklich in Git
erlaubt **und** zentrale/unbeaufsichtigte Verteilung, viele Empfänger oder
Multi-Admin-Re-Keying). Ein dritter Host oder fehlendes TPM allein genügt
nicht.

## 6. Abnahmekriterien für die Restpunkte

- [x] **F-01:** `lanMesh`-Credentials in `500` per `LoadCredentialEncrypted`
  mounten und `wireguard-<if>.service` verdrahten; Negativtest ergänzen.
- [x] **F-02:** `555`-`databaseUrlCredential`/`configEncryptionKeyCredential`
  auf sealed Credentials umgestellt; `554`/`589`-Env-Fallbacks entfernt.
- [x] **F-03:** `speedportPasswordFile` per Assertion abgelehnt und aus 513
  entfernt.
- [x] **F-04 (behoben):** s740-WLAN-PSK auf Slot `wireless-env` +
  `LoadCredentialEncrypted` umgestellt; am 2026-12-22 mit `host+tpm2`
  versiegelt, Entschlüsselung geprüft und Klartextdatei entfernt (Wert nicht
  gelesen).
- [x] **F-05:** `hostctl`-Versiegelung explizit auf `host+tpm2` (falls TPM)
  bzw. `host`; PCR-Policy dokumentiert; `security-wissensbasis.md` korrigiert.
- [ ] **F-06:** Runbook §10 ist vorhanden; praktischer Recovery-/Restore-Test
  (Restic/Offsite, Pocket-ID-Key, rclone) und externe Escrow stehen als
  Owner-/Betriebsnachweis aus.
- [ ] **F-07:** Dateirechte der App-State-Verzeichnisse prüfen und
  verschlüsselte Backups belegen.
- [x] **F-08/F-09:** `seerrEnvFile`/`usenetEnvFile` entfernt; Gatus bleibt
  loopback-only; `navidromeOidcFile` als Legacy markiert.

## 8. Umsetzung 2026-12-22 (Nachtrag)

Die im Audit gefundenen Code-Lücken F-01 bis F-05 sind im Arbeitsbaum
geschlossen:

- **F-01:** `500-host-baseline.nix` mountet lanMesh-PrivateKey und Peer-PSKs
  jetzt per `LoadCredentialEncrypted`; `521-creds.nix` führt alle Slots
  (`lanmesh-wg-private-key`, `lanmesh-wg-preshared-key-<i>`) in
  `secrets.required`; `592-architecture-guardrails.nix` prüft auch lanMesh auf
  `/run/credentials/`.
- **F-02:** `555-readmeabook.nix` nutzt sealed `databaseUrlCredential` und
  optional `configEncryptionKeyCredential` mit Start-Wrapper; `seerr.envFile`,
  `overlook.environmentFile` und `secrets.seerrEnvFile` sind entfernt.
- **F-03:** `513-cloudflare-dns.nix` hat keinen `LoadCredential`-Fallback
  mehr; `521-creds.nix` lehnt `speedportPasswordFile` fail-closed ab.
- **F-04:** `mediNix-hosts/hosts/s740/default.nix` nutzt
  `/run/credentials/wpa_supplicant.service/wireless-env`, `LoadCredentialEncrypted`
  und den Host-Slot `wireless-env` (`/var/lib/medinix/secrets/wireless.env.encrypted`).
  Der PSK wurde am 2026-12-22 mit `host+tpm2` versiegelt, die
  Entschlüsselung geprüft und die Klartextdatei entfernt.
- **F-05:** `packages/hostctl/secrets.py` nutzt explizit
  `--with-key=host+tpm2` bei `/dev/tpmrm0`, sonst `host`; `wg-import` parst
  die unveränderte WireGuard-`.conf` vollständig (inkl. optionalem
  `PresharedKey`) und gibt passende `medinix.vpn.*`-Optionen aus.
- **Inventar/Slots:** `secrets.required` enthält jetzt zusätzlich
  `navidrome-admin-pw`, `seerr-api-key`, `treasuremaps-apikey`,
  `readmeabook-database-url`, `readmeabook-config-encryption-key` und
  lanMesh-Peer-Slots. `medinix-hostctl secrets list` zeigt daraus das
  Inventar; Details in `5-medinix-core/52-security/README.md` §2.1.
- **Offen:** F-06 (praktischer Recovery-/Restore-Test, Escrow) und F-07
  (App-DB-Kopien) sind Betriebs-/Architekturgrenzen und im Runbook §10
  beschrieben.

## 7. Entscheidung

**Verbindlich:** `systemd-creds` sealed-only bleibt der einzige kanonische
Secret-Weg in `mediNix-core` (ADR-52 §ADR-521). Die oben genannten Punkte
ändern die Entscheidung nicht; sie werden als Härtungs-Backlog geführt und
nicht zum Anlass genommen, `sops-nix`, `agenix` oder einen externen
Secret-Manager erneut zu prüfen.

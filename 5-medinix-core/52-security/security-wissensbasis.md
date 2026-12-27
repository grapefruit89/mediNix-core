# Security-Wissensbasis aus der NotebookLM-Wissensbasis

> **Aufgeloest (Issue #76, Stand 2026-12-27):** Kein Snippet mehr, sondern
> die Wissensbasis der Dekade 52-security (520-528). Jeder Block unten hat ein Ziel:
> umgesetzt im genannten Modul, als Fallstrick-Notiz hier auffindbar oder
> begruendet verworfen (Kurzfazit-Tabelle pro Programm). Uebernahme in Code
> nur ueber den normalen Modul-Contract; neue Erkenntnisse hier mit
> Zielort eintragen statt neue Snippet-Dateien anzulegen.

**Quelle:** NotebookLM `❄️NixOs Knowledge Base` (Stand der Quellen: März 2026, 274 Quellen; Schwerpunkte systemd-Credentials, sops-nix, Secret-Injection, TPM2/LUKS, nftables, SSH).
**Abgleich:** gegen `5-medinix-core/52-security/` (520, 521/creds, 525, 526, 527, 528) am 2026-12-16.
**Charakter:** Konzept- und Fallstrick-Sammlung. Nichts davon ist hier verdrahtet; Übernahme nur über den Modul-Contract.

## Kurzfazit pro Programm

| Modul | Neues Wissen aus der KB? | Bewertung |
|---|---|---|
| 520-core-security | Teilweise: PCR-Bindung, LUKS/TPM2-Bypass, Lanzaboote, NBDE | Repo setzt `--tpm2-pcrs=0+2+7` beim Enroll; KB argumentiert für PCR 7+14 bzw. PCR 15 + verschlüsseltes `/var` → Prüfnotiz |
| 521-creds / creds.nix | Ja: systemd-creds-Fallstricke (D-Bus, 1-MB-Limit, PCR-Standard, `%d`, früh Boot) | Repo nutzt sealed-only-Prinzip korrekt; einige Betriebsregeln als Snippet wertvoll |
| 525-vpn | Konzeptionell: netns-Fallstricke, Tailscale/GRO, rp_filter | Repo verfolgt bewusst UID+nftables-Killswitch statt netns (ADR-0011); nur Merkregeln |
| 526-zonen | Teilweise: `meta skuid`, DNS vs. nftables, `checkRuleset` | Repo hat eigenes Zonen-/UID-Modell; KB-Patterns bereits reflektiert |
| 527-ssh-guard | Teilweise: SSH-Basics, `keyFiles`-Evaluierungsfalle, Host-Keys bei Impermanence | SSH-Policy im Repo schon strenger (Key-Typen, PasswordAuth-Assertion) |
| 528-geoip | Ja: Cloudflare/CDN-Falle bei Länder-Allowlist, Ladereihenfolge, Persistenz | Konkreter Prüfhinweis für 528 |

---

## 521 systemd-creds & Secret-Handling (Kernwissen der KB)

> Kontext: Die KB behandelt Secrets überwiegend mit **sops-nix/agenix**. Für mediNix ist sops-nix per Anti-Pattern A-08 verworfen; verwertbar sind die **systemd-creds-Betriebsregeln**.

### 1. Exposition und Fallstricke

- **`SetCredential=`** schreibt den Klartext in die Unit und ist über D-Bus-IPC für unprivilegierte Prozesse lesbar — nur für unkritische Werte (z. B. Public Keys).
- **`Environment=`** ist ebenfalls über D-Bus sichtbar und wird entlang des gesamten Prozessbaums vererbt (inkl. setuid/setgid-Binaries) — Secrets nie per Env.
- **Stiller Fallback:** Sind `LoadCredential=` und `SetCredential=` mit derselben ID gesetzt, wirkt `SetCredential=` als Default; schlägt das Laden des Pfades fehl, ist das **nicht fatal** (fail-open). Nur eine Quelle pro Credential-ID.
- **`ramfs` statt tmpfs:** Credentials liegen nicht swap-fähig im Speicher; Gesamtlimit derzeit **1 MB pro Service**.
- **Früher Boot/Generatoren:** Generatoren laufen vor dem Mount von `/var/`, wo `/var/lib/systemd/credential.secret` liegt. Für Generatoren nur `systemd-creds encrypt --with-key=auto-initrd` (TPM2-gebunden).
- **`LoadCredentialEncrypted=`** kann ohne TPM2-Modul mit `status=243/CREDENTIAL` fehlschlagen. Bei `PrivateDevices=` ergänzt systemd automatisch `/dev/tpmrm0` (`rw`) in `DeviceAllow=`.
- **Keine asymmetrische Krypto:** `systemd-creds` kann nicht auf einem Build-Host für einen anderen Zielhost vorverschlüsselt werden; auch `isNormalUser`-Passwörter lassen sich nicht im Aktivierungsskript setzen (Systemd startet erst danach).
- **Pfad-Specifier:** Hartes `/run/credentials/<unit>` bricht bei User-Units; `$CREDENTIALS_DIRECTORY` bzw. `%d/<id>` nutzen (ab systemd 252 auch in `ExecStartPre`). Repo: 521/creds + arr-factory + 517 nutzen bereits `%d`/`$CREDENTIALS_DIRECTORY` korrekt.

### 2. TPM2-PCR-Bindung

- Ohne `--tpm2-pcrs=` bindet `systemd-creds` an **keine** PCR (Vorgabe laut `man systemd-creds`, systemd 259; ältere Stände/KB nannten PCR 7). Der PCR-Satz muss daher bewusst gewählt und dokumentiert werden; für Schutz gegen Kernel-/Bootloader-Manipulation wird z. B. `--tpm2-pcrs=7+14` empfohlen. Teils wird **PCR 15** (Volume-Binding) verlangt, weil sonst ein Angreifer mit physischem Zugriff Metadaten kopieren oder denselben Kernel auf einem anderen Volume starten kann.
- `systemd-creds` teilt den Schlüssel zwischen TPM und `/var/lib/systemd/credential.secret`; `/var` sollte deshalb verschlüsselt sein.
- **Abgleich Repo:** 520 nutzt `systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=0+2+7`; 525/521 nutzen `--with-key=tpm2+host`. Prüfen, ob PCR-Set (7+14 / 15) und `/var`-Verschlüsselung zusammenpassen — keine automatische Änderung.

### 3. sops-nix-Fallstricke (nur als Store-Leak-Regeln relevant)

- String-Pfad (`sops.defaultSopsFile = "/root/.sops/..."`) gilt laut Issue #838 **nicht** als sicherer Weg gegen `/nix/store`-Kopien.
- `builtins.readFile`, Path-Interpolation (`"${./secret.txt}"`) und `hashedPassword` (statt `hashedPasswordFile`) schreiben Klartext/Hashes in den weltlesbaren Store bzw. Aktivierungsskripte.
- `authorizedKeys.keyFiles` liest zur Build-/Evaluationszeit; `/run/secrets/...` scheitert dort (besonders bei Remote-Evaluation).
- Repo: 521/creds erzwingt bereits Blob-Format unter `/var/lib/medinix/secrets` und verbietet Pfade unter dem Medien-Root.

---

## 525 VPN / WireGuard

- **netns-Confinement (KB-Muster):** `NetworkNamespacePath = "/var/run/netns/vpn_jail"` plus `veth`-Pair für Caddy-Zugriff. Fallstricke: `NetworkNamespacePath=` impliziert `PrivateMounts` und remountet `/sys`; in Per-User-Managern implizit `PrivateUsers` (`kernel.unprivileged_userns_clone` nötig); bei `security.lockKernelModules = true` muss `veth` per `boot.kernelModules` vorab geladen werden.
- **Repo-Entscheidung:** mediNix verwirft netns bewusst (ADR-0011) zugunsten von UID-basiertem nftables-Killswitch — KB bestätigt die Komplexität der netns-Falle, kein Wechsel nötig.
- **nixarr-Hinweis:** `*Arr`-Dienste nicht hinter VPN (Rate-Limiting); Repo schützt nur SABnzbd per VPN, das passt.
- **Tailscale/Overlay:** `rp_filter` kann Exit-Node/Subnet-Router-Traffic verwerfen → `networking.firewall.checkReversePath = "loose"` (Repo: `502-host.nix` setzt `rp_filter=2` bereits selbst). UDP-GRO auf dem WAN-Interface deaktivieren verbessert WireGuard-Durchsatz.

---

## 526 Zonen / 520 Firewall

- nftables lädt Regelsätze atomar; `networking.nftables.checkRuleset = true` prüft zur Build-Zeit und bricht `nixos-rebuild switch` bei Syntaxfehlern ab.
- UID-basiertes Egress-Filtering über `meta skuid <uid>` in `chain output` mit Beobachtungsphase (`log prefix "NFT-OUT: " counter accept`) und anschließender Whitelist — Repo nutzt `meta skuid` bereits im VPN-Mark/Killswitch.
- **Domain-Falle:** nftables arbeitet L3/4; Domains werden nur einmal aufgelöst (Boot ohne Netz / CDN-IP-Rotation → Loch oder Ausfall). Bei `systemd-resolved` erscheint ausgehender DNS-Traffic unter UID `systemd-resolve`, nicht der App-UID. Domain-Filterung gehört in Blocky (DNS).
- Zonen: KB kennt kein firewalld-artiges Zonen-Framework; dort wird mit `trustedInterfaces = [ "tailscale0" ]` und Interface-Binding gearbeitet. Repo-526 ist eigenständig.

---

## 527 SSH-Guard

- Basis-Härtung laut KB: `PasswordAuthentication = false`, Stream-Local-Forwarding aus; ein vergessenes `PasswordAuthentication = true` auf einem Non-Standard-Port bleibt Angriffsfläche.
- **Store-Regel:** öffentliche Keys in `authorizedKeys.keys` sind harmlos; private SSH-Keys im `/nix/store` = sofortige Kompromittierung. `authorizedKeys.keyFiles` wird zur Evaluationszeit gelesen (kein `/run/secrets`).
- **Impermanence/nixos-anywhere:** `--copy-host-keys` kopiert Host-Keys nach `/mnt/etc/ssh/`; persistiert man `/etc/ssh` komplett, fehlt beim Erstboot `sshd_config`. Lösung: `services.openssh.hostKeys.*.path` direkt nach `/persist/etc/ssh/...` oder `--extra-files`.
- FIDO2/U2F über `pam_u2f` oder PIV/PKCS11 möglich (PIV verlangt ohne ssh-agent bei jedem Login eine PIN). Repo erzwingt bereits `ssh-ed25519`/FIDO2-Key-Typen und prüft Passwort-Auth in 527.

---

## 528 GeoIP

- KB-Muster: `geoip-shell` (`friendly-bits`) als Oneshot-Service + wöchentlicher Timer, `geoip-shell configure -a DE,AT,CH -m allowlist -f nftables -4 -6` in `inet filter`.
- **Ladereihenfolge:** `/etc/nftables/geoip-shell.nft` muss über `networking.nftables.rulesetFile` **vor** den eigenen Regeln geladen werden; `/var/lib/geoip-shell` bei Impermanence persistieren.
- **Cloudflare-/CDN-Falle:** strikte Länder-Allowlist blockiert Cloudflare-/CDN-Edge-IPs außerhalb der erlaubten Länder, wenn keine vorgeschaltete Priority-Chain für Cloudflare-IPs existiert. Für 528 prüfen, ob öffentliche Ports hinter CDN/Proxy liegen; das Repo nutzt eigene Allowlist + interne Sets und `ports`-Assertion gegen 22.
- Repo: 528 generiert die Sets selbst (`packages/geoip-allow`) mit Timer — kein Import nötig; CDN-Hinweis als Doku-Ergänzung denkbar.

---

## 520 LUKS / TPM2 / Secure Boot

- **Lanzaboote:** `boot.lanzaboote.enable = true` + `boot.initrd.systemd.enable = true` + `systemd-boot` deaktiviert erzeugt signierte UKIs; bei Impermanence muss `/etc/secureboot` persistiert werden (sonst Signierschlüssel weg).
- **TPM2-Bypass-Risiko:** ohne PCR 15 (bzw. bei reiner PCR-7-Bindung) kann physischer Zugriff Metadaten kopieren oder denselben Kernel auf einem anderen Volume starten und den LUKS-Schlüssel auslesen. Empfehlung: PCR-15-Verifikation, `--tpm2-pcrs=7+14`, verschlüsseltes `/var`.
- **Bootstrap-Falle (disko + sops-nix):** `/run/secrets` existiert erst nach Systemaktivierung → `nixos-anywhere --disk-encryption-keys` oder temporäre Schlüsseldatei; eine unverschlüsselte Schlüsseldatei auf `/boot` (EFI) macht die Verschlüsselung wirkungslos.
- **NBDE:** `clevis`/`tang` als LAN-Alternative zur TPM-Bindung (nur als Option notiert, nicht im Repo).
- Sudo/Break-glass: KB liefert keine konkreten Snippets über die Repo-Policy hinaus (whitelisted `sudo` in 520).

---

## Allgemein

- KB-Schwerpunkt sops-nix/agenix/Impermanence ist für mediNix überwiegend nicht anwendbar (A-08, Deckung in 521); der Wert liegt in den systemd-creds- und TPM2-Fallstricken oben.
- Merkregel: jede `LoadCredential`-Quelle einzeln und fail-closed prüfen (kein Default-Fallback über `SetCredential`), Credential-Größe im 1-MB-Budget beachten, PCR-Set dokumentieren.

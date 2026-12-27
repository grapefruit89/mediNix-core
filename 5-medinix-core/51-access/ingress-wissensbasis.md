# Ingress-Wissensbasis aus der NotebookLM-Wissensbasis

> **Aufgeloest (Issue #76, Stand 2026-12-27):** Kein Snippet mehr, sondern
> die Wissensbasis der Dekade 51-access (511-519). Jeder Block unten hat ein Ziel:
> umgesetzt im genannten Modul, als Fallstrick-Notiz hier auffindbar oder
> begruendet verworfen (Kurzfazit-Tabelle pro Programm). Uebernahme in Code
> nur ueber den normalen Modul-Contract; neue Erkenntnisse hier mit
> Zielort eintragen statt neue Snippet-Dateien anzulegen.

**Quelle:** NotebookLM `❄️NixOs Knowledge Base` (Stand der Quellen: März 2026, 274 Quellen, Schwerpunkt Caddy/NixOS-Wiki/Discourse/GitHub).
**Abgleich:** gegen `5-medinix-core/51-access/` (511–519, ingress-access) am 2026-12-22 aktualisiert.
**Charakter:** Sammlung verwertbarer Konzepte/Fallstricke/Snippets. Nichts davon ist hier aktiv verdrahtet; Übernahme nur über den normalen Modul-Contract.

## Kurzfazit pro Programm

| Modul | Neues Wissen aus der KB? | Bewertung |
|---|---|---|
| 511-caddy | Ja: mTLS-Fail-open-Bug, `trusted_proxies`/Client-IP hinter Proxy, Plugin-Build, Tailscale-Cert | Fallstricke dokumentieren; aktueller Stack (direktes WAN/LAN, kein Proxy davor, kein mTLS) nicht betroffen |
| 512-pocket-id | Teilweise: Persistenz, Lockout-Risiko, `ENCRYPTION_KEY` | Persistenz/StateDirectory, Setup-Guard und sealed `ENCRYPTION_KEY` (`encryptionKeyCredential` → `ENCRYPTION_KEY_FILE`) sind umgesetzt; Betriebsregeln (2 Keys, Monitoring) als Notiz |
| 513-cloudflare-dns / 514-acme | Nein | KB hat kein konkretes Cloudflare-DDNS-/Lego-Beispiel; Repo ist strenger (getrennte Tokens, systemd-Credentials) |
| 515-blocky | Konzeptionell: Filterung in DNS-Schicht statt nftables | Repo nutzt bereits `customDNS`; kein Split-DNS-Beispiel in der KB |
| 516-crowdsec | Nein | Keine Quelle in der KB |
| 517-oauth2-proxy | Kleiner Fallstrick: `keyFile`-Option in nixpkgs | Repo bindet Secrets bereits über `%d`-Credential-Pfade ein |
| 518-landingpage | Nein | Nur alte persönliche `homepage_BUNDLED.md`, kein Programmwissen |
| Allgemein | sops-nix/Impermanence/Dendritic-Pattern | sops-nix in Repo verboten (A-08); „Dendritic“ der KB meint flake-parts, nicht ADR-0000 §16 |

---

## 511 Caddy

### 1. mTLS-Fail-open (nixpkgs #494681) — relevant, falls mTLS je eingeführt wird

- **Befund:** Bei Caddy 2.10.2 (nixos-25.11 und unstable) startet Caddy bei fehlender oder kaputter Client-CA-Datei ohne Fehler und akzeptiert dann **jedes** Client-Zertifikat einer systemvertrauten CA. Die Trust-Grenze fällt still aus.
- **Fix:** Caddy >= 2.11.1.
- **Quelle:** https://github.com/NixOS/nixpkgs/issues/494681
- **Konsequenz für 511:** Kein mTLS im aktuellen Stack. Vor Einführung: Version pinnen (>= 2.11.1), CA-Datei als Existenz-/Parse-Check in der Unit bzw. Config-Assertion erzwingen (fail-closed), dedizierte Client-CA + CRL/OCSP oder kurze Zertifikats-TTL, SAN/Hostname prüfen.

### 2. Client-IP hinter Proxy (`trusted_proxies` / `client_ip_headers`)

- Hinter `cloudflared` oder einem anderen Proxy sieht Caddy sonst nur die Proxy-IP; Rate-Limit/Geo/IP-Matcher greifen nicht, und `X-Forwarded-For`/`Cf-Connecting-Ip` sind spoofbar.
- Global (bzw. `extraConfig`):
  ```caddyfile
  trusted_proxies static 127.0.0.1
  # oder: trusted_proxies static private_ranges
  # Cloudflare-Direktpeers: explizite CF-Ranges oder Plugin caddy-cloudflare-ip
  # Tailscale-Peers: 100.64.0.0/10
  ```
  Die Direktive verlangt das Quellmodul (`static` bzw. `http.ip_sources`).
- Für Header wie `Cf-Connecting-Ip` zusätzlich `servers.client_ip_headers` konfigurieren (nixpkgs/opnsense-Kontext: https://github.com/opnsense/plugins/issues/4517).
- Logging/Matcher: `{client_ip}` nutzen; `{remote_ip}` protokolliert weiter die Proxy-IP. `remote_ip`-/`client_ip`-Matcher funktionieren nur mit aufgelöstem Trust.
- **Abgleich 511:** Repo setzt mit `@blocked not remote_ip <trustedCidrs>` auf direkte Peers und loggt `{client_ip}`. Sobald ein Proxy (Cloudflare Tunnel, Tailscale) davor tritt, muss `trusted_proxies` + `client_ip_headers` mitgepflegt werden, sonst kippt `lanAbort`.

### 3. Plugins im NixOS-Paket

- Das Standard-`pkgs.caddy` enthält **keine** Drittanbieter-Plugins (`caddy-dns/cloudflare`, `caddy-cloudflare-ip`, `caddy-tailscale`).
- Deklarativ nur über `pkgs.caddy.withPlugins` mit festem SHA-256-Hash (Supply-Chain-Pinning):
  ```nix
  # Nur Beispiel, nicht in 511 aktiv:
  packages = [
    (pkgs.caddy.withPlugins {
      plugins = [ "github.com/WeidiDeng/caddy-cloudflare-ip@<version>" ];
      hash = "sha256-…";
    })
  ];
  ```
- Aktuell nutzt 511 Vanilla-Caddy; ACME läuft über Lego/514, daher kein DNS-Plugin nötig.

### 4. Tailscale-Zertifikate (nur falls Tailscale-Integration kommt)

- `services.tailscale.permitCertUid = "caddy";` nötig, da Caddy unprivilegiert läuft und sonst keinen Zugriff auf den Tailscale-Cert-Socket hat.
- `caddy-tailscale`-Plugin gilt als experimentell und kann die Caddy-Unit beim `nixos-rebuild` hängen lassen (Timeout, manueller Restart nötig).
- `tailscale_auth`-Provider funktioniert nur für user-owned Devices, nicht für getaggte Geräte.
- Quellen: https://tailscale.com/docs/integrations/web-servers/caddy/caddy-certificates · https://github.com/tailscale/caddy-tailscale

### 5. Bewährtes aus der KB, das 511 bereits umsetzt

- `auto_https off` + explizite TLS-Direktive (Repo: 511/514).
- `forward_auth` gegen oauth2-proxy, Header-Strip vor Auth (Repo: `stripAuthHeaders`).
- `reverse_proxy` mit `header_up X-Real-IP {client_ip}` / `X-Forwarded-For` / `X-Forwarded-Proto/Host` (Repo: 511).
- Catch-all (`respond 404`) und `.lan`-Routen ohne Auth aber CIDR-gated (Repo: `lanAbort`; `handle_errors` ist **nicht** implementiert).

---

## 512 Pocket-ID

- **Persistenz ist Pflicht:** `/var/lib/pocket-id` (SQLite) muss über `StateDirectory`/Persistenz erhalten bleiben, sonst sind nach Reboot alle Passkeys weg. Repo: `StateDirectory`, `StateDirectoryMode = "0700"`, `ReadWritePaths = [ svc.stateDir ]` — bereits erfüllt.
- **Lockout-Risiko:** Pocket-ID kennt keine Passwörter; fällt der IdP aus, sind alle forward_auth-Dienste zu. Empfehlungen der KB: mindestens zwei Hardware-Keys (Haupt + Backup) registrieren, IdP-Health separat überwachen.
- **Upstream-Hinweis:** `ENCRYPTION_KEY` ist inzwischen über `medinix.pocketId.encryptionKeyCredential` (sealed via `LoadCredentialEncrypted`, `ENCRYPTION_KEY_FILE=%d/encryption-key`) umgesetzt; `TRUSTED_PLATFORM` bleibt ein offener Prüfpunkt.
- **Nicht neu:** Passkey-only, Setup-Admin-Dilemma — Repo hat dafür bereits `pocketId.setupCompleted`-Assertion (Review 2026-10-17, Finding 2).

---

## 515 Blocky

- Blocky ist zustandslos (keine DB), beherrscht Custom DNS, Conditional Forwarding, DoH/DoT, DNSSEC.
- **Layer-Regel aus der KB:** Domain-Filterung gehört in den DNS-Resolver (Blocky, L7), nicht in `nftables` (L3/4), weil Domains dort nur einmal aufgelöst werden und bei IP-Wechsel/Boot ohne Netz versagen.
- KB enthält **kein** konkretes Split-DNS-Beispiel für Blocky (Split-DNS dort nur Tailscale/AdGuard). `customDNS` + `clientGroupsBlock` im Repo (515) sind bereits weiter.
- Denylist-/Allowlist-Muster (`denylists`, `allowlists`, `clientGroupsBlock`) sind bekannt; kein Snippet mit Mehrwert.

---

## 517 oauth2-proxy

- **Fallstrick (NixOS-Modul):** Secrets laufen im nixpkgs-Modul nicht über `EnvironmentFile`, sondern über `services.oauth2-proxy.keyFile` (historischer Stand der KB-Quelle). Repo umgeht das bereits sauber über `%d/client-secret` und `%d/cookie-secret` in den `settings` plus systemd-Credentials — beim Modul-Upgrade darauf achten, dass die nixpkgs-Optionen nicht mit `mkDefault` kollidieren.
- Sonst keine Konfigurationsbeispiele/Fallstricke in der KB.

---

## 513 DDNS / 514 ACME / 516 CrowdSec / 518 Landingpage

- **DDNS/ACME:** Die KB enthält nur generische Cloudflare-Token-Hinweise (ACME DNS-01), keine konkreten DDNS-Skripte oder Lego-Tuning-Werte. Der Repo-Stand (separate Tokens für DDNS und ACME, `credRuntime`-Pfad, Assertions gegen gemeinsamen Token) ist strenger als alles in der KB.
- **CrowdSec:** Keine Quelle mit technischem Inhalt (nur Randnotizen/OPNsense-Issue-Titel). Kein Import möglich.
- **Landingpage:** Kein Programmwissen, nur alte persönliche `homepage_BUNDLED.md`.

---

## Allgemein (nicht 51-spezifisch, aber aus dem Abgleich)

- **sops-nix / agenix / Impermanence** dominieren die KB; für mediNix ist sops-nix per Anti-Pattern A-08 verworfen, Secrets laufen über `systemd-creds` (521).
- **„Dendritic Pattern“** meint in der KB flake-parts-Modulkomposition; das ist **nicht** die dendritic-Struktur aus ADR-0000 §16.
- Nützliche generelle Merkregeln, falls systemd-Credentials angefasst werden:
  - `SetCredential=` landet in der Unit (D-Bus-sichtbar) — nur für unkritische Defaults.
  - `LoadCredential=` + `SetCredential=` mit gleicher ID: Pfad-Fehler fällt still auf den Default zurück (fail-open vermeiden).
  - `%d`/`$CREDENTIALS_DIRECTORY` statt hartem `/run/credentials/<unit>` (User-Units, DynamicUser).
  - `systemd-creds`-Limit ~1 MB gesamt pro Service; `--tpm2-pcrs=7+14` statt Default PCR 7 für Boot-Integrität (Repo nutzt `--with-key=tpm2+host`; PCR-Bindung bei Gelegenheit prüfen).

---

# Upstream- & nixpkgs-Audit 2026-12-16 (read-only)

**Gepinnte Basis:** `flake.lock` nixpkgs `e713fda5ec9fad59317d86214b1ee646a11896ea` (lastModified 2026-11-29).
**Geprüfte Pakete in diesem nixpkgs:** `pocket-id` 2.19.3, `caddy` 2.11.9, `lego` 5.6.0, `oauth2-proxy` 7.15.6.
**Upstream-Stand:** Pocket-ID v3.2.0 (Docs aktuell; nixpkgs pinnt noch v2.19.3), Caddy v2.11.9 (GitHub latest).

## 1. `512-pocket-id.nix`

### Ist-Stand Repo (Nachtrag 2026-12-22)
- `512-pocket-id.nix`: `medinix.pocketId.encryptionKeyCredential` (`default.nix:282`), Assertion `encCredSet`; `services.pocket-id.settings = { UNIX_SOCKET = sockPath; UNIX_SOCKET_MODE = "0660"; TRUST_PROXY = true; ANALYTICS_DISABLED = true; VERSION_CHECK_DISABLED = true; LOG_JSON = true; }`.
- `512-pocket-id.nix`: `RuntimeDirectory = "pocket-id"`, `RuntimeDirectoryMode = "0770"`, `StateDirectoryMode = "0700"`, `RestrictNetworkInterfaces = [ "lo" ]`, `ReadWritePaths = [ meta.stateDir ]`, `LoadCredentialEncrypted = lib.optional encCredSet "encryption-key:${encCred}"`, `Environment = lib.optional encCredSet "ENCRYPTION_KEY_FILE=%d/encryption-key"`.
- `512-pocket-id.nix`: `UMask = lib.mkForce "0007"` ist **nicht** mehr gesetzt; es gilt der Upstream-Default `0077`. Monitoring: `healthPath = "/healthz"`, `expectedStatus = 204`.
- Kommentare/Description in `512-pocket-id.nix` nutzen `{name}.{domain}` und `{name}.lan` (nicht mehr `.local`).

### Upstream-/nixpkgs-Befund
- **Pocket-ID v2.0.0 Migration Guide** (https://pocket-id.org/docs/setup/major-releases/migrate-v2):
  - `ENCRYPTION_KEY` ist **mandatory** (mindestens 16 Zeichen).
  - `KEYS_STORAGE` und `KEYS_PATH` **entfernt** (JWKs immer in der DB).
  - `DB_PROVIDER` **entfernt** (DB-Typ wird aus `DB_CONNECTION_STRING` erkannt).
  - `LDAP_ATTRIBUTE_ADMIN_GROUP` → `LDAP_ADMIN_GROUP_NAME`.
- **nixpkgs-Modul** (`nixos/modules/services/security/pocket-id.nix` in gepinntem nixpkgs):
  - Optionen: `environmentFile` (path, default `/dev/null`), `credentials` (attrsOf path, Beispiel `ENCRYPTION_KEY = "/run/secrets/pocket-id/encryption-key"`), `settings`, `dataDir`, `user`, `group`.
  - `credentials` mappt `<VAR>` auf `LoadCredential = [ "<VAR>_FILE:<path>" ]` und der Start-Script macht `export <VAR>="$(systemd-creds cat <VAR>_FILE)"`. Es nutzt **`LoadCredential` (nicht `LoadCredentialEncrypted`)** — ein versiegelter `.cred`-Blob würde damit roh/verschlüsselt an Pocket-ID gehen. Für sealed Credentials also nicht direkt verwenden.
  - Modul warnt bei `settings.ENCRYPTION_KEY` (Klartext im Store) und bei `DB_PROVIDER`/`KEYS_PATH`/`KEYS_STORAGE`/`LDAP_ATTRIBUTE_ADMIN_GROUP` (deprecated, v2-Migration).
  - Modul setzt `UMask = "0077"` fest in `serviceConfig`.
- **Upstream-Env-Doku** (https://pocket-id.org/docs/configuration/environment-variables):
  - `ENCRYPTION_KEY`: Default none, **required**; `ENCRYPTION_KEY_FILE` wird als Pfad gelesen (Hinweis aktuell v3-Doku: „read as is, trailing newline included“ — Blob ohne Newline erzeugen; für v2 gilt `ENCRYPTION_KEY_FILE` seit PR #682).
  - `UNIX_SOCKET_MODE`: existiert (Commit `7677a3d` / PR #661, 2025-06-18, vor v2.0.0) und setzt die Socket-Rechte explizit (z. B. `0660`).
- **Upstream v3:** v3.3.0 ist aktuell; v3-Umstieg hat weitere Breaking Changes (`DB_CONNECTION_STRING` zeigt auf Ordner; Upgrade-Tool wird beim ersten Start von GitHub geladen, Offline-Fallback nötig; `AUTO_CREATE_OIDC_CLIENT_SECRET`→`AUTO_CREATE_CLIENT_SECRET`). Der nixpkgs-Stand liefert noch v2.19.3 → erst relevant beim nixpkgs-Update.

### Risiko
- `ENCRYPTION_KEY`: **erledigt** — die Assertion erzwingt `medinix.pocketId.encryptionKeyCredential` bei aktiver Instanz; der Blob wird sealed-only via `LoadCredentialEncrypted` geladen und als `ENCRYPTION_KEY_FILE=%d/encryption-key` bereitgestellt.
- `UMask = lib.mkForce "0007"`: **erledigt** — nicht mehr gesetzt; der Upstream-Default `0077` bleibt. Für den Caddy-Zugriff auf den Socket reicht `UNIX_SOCKET_MODE = "0660"` (Caddy ist Mitglied der Gruppe `pocket-id` über 511 `extraGroups`).

### Umsetzungsstand (sealed-only, 2026-12-22)
- Option `medinix.pocketId.encryptionKeyCredential` (`5-medinix-core/default.nix:282`); Assertion in `512-pocket-id.nix` bricht den Build, wenn `pocketId.enable = true` ohne Key.
- `LoadCredentialEncrypted = lib.optional encCredSet "encryption-key:${encCred}"` + `Environment = lib.optional encCredSet "ENCRYPTION_KEY_FILE=%d/encryption-key"`; `services.pocket-id.credentials` bewusst **nicht** genutzt (würde unverschlüsseltes `LoadCredential` + `systemd-creds cat` verwenden).
- `pocketId.encryptionKeyCredential` ist in `521-creds.nix` (`namedSecrets`) auf sealed-Path und `notMedia` geprüft.
- Zusätzlich gesetzt: `ANALYTICS_DISABLED`, `VERSION_CHECK_DISABLED`, `LOG_JSON`; Monitoring auf `/healthz` mit Status 204.

## 2. `511-caddy.nix`

### Ist-Stand Repo
- `511-caddy.nix:409`: `pkgs.caddy` (Vanilla, gepinnte nixpkgs-Version 2.11.9).
- Keine `client_auth`-Definition in 511.
- `511-caddy.nix:157-160`: `globalOptions = admin … auto_https off` — **kein `trusted_proxies`/`client_ip_headers`**.
- `511-caddy.nix:149-151`: `lanAbort` nutzt `@blocked not remote_ip …` (direkte Peers).

### Upstream-/nixpkgs-Befund
- Gepinntes nixpkgs: `pkgs/by-name/ca/caddy/package.nix:18` → `version = "2.11.9"`. GitHub latest release: v2.11.9 (2026-11-05).
- **CVE-2026-27586** (GHSA-hffm-g8v7-wrv7): mTLS-Fail-open in `ClientAuthentication.provision()`, betroffen `< 2.11.1`, gefixt `2.11.1`. https://github.com/advisories/GHSA-hffm-g8v7-wrv7
- **CVE-2026-27585** (GHSA-4xrr-hq4w-6vf4): Backslash/Glob-Bypass im `try_files`-File-Matcher. GitHub-Advisory nennt betroffen `< 2.11.0` / patched `2.11.0`; NVD/GitLab nennen patched `2.11.1`. In beiden Fällen ist 2.11.9 abgedeckt. https://github.com/caddyserver/caddy/security/advisories/GHSA-4xrr-hq4w-6vf4
- **2.11.8/2.11.9:** v2.11.9 (2026-11-05) fixt Regression aus 2.11.8 und macht **widersprüchliche `client_auth`-Definitionen beim Mergen von TLS-Policies zum Caddyfile-Fehler** (PR #8306) statt still die erste zu behalten. Repo hat keine `client_auth` → kein Impact.
- **`trusted_proxies`/`trusted_proxies_unix`/`client_ip_headers`** (https://caddyserver.com/docs/caddyfile/options):
  - Default: keine Proxies vertraut; `{client_ip}` = direkte Remote-IP; `remote_ip`-Matcher/CIDR-Abort bleibt auf der direkten Verbindung.
  - Hinter Proxy nötig: `trusted_proxies static …` (bzw. `trusted_proxies_unix` für UDS-Front-Proxy), `trusted_proxies_strict` (rechts-nach-links-Parsing für Cloudflare/HAProxy), `client_ip_headers Cf-Connecting-IP X-Forwarded-For` (nur zusammen mit `trusted_proxies` wirksam). Zusätzlich `client_ip`-Matcher statt `remote_ip` für `lanAbort` verwenden, sobald ein Proxy vorgeschaltet ist.

### Risiko
- CVE-Status: **OK** (2.11.9 >= 2.11.1; 2.11.1-Fix enthalten).
- Breaking Change `client_auth`: **OK** (nicht verwendet).
- Aktueller Direktbetrieb ohne Proxy: **OK** — nichts ändern.

### Fix-Vorschlag
- Keine Aktion für Version/Trust nötig; optional `assertion = lib.versionAtLeast pkgs.caddy.version "2.11.1";` in 511 als Downgrade-Schutz (nur Info).
- Doku/Notiz für späteren Proxy (nicht jetzt einbauen): Snippet in `globalOptions` bzw. `servers {}`:
```caddyfile
servers {
  trusted_proxies static 127.0.0.1   # cloudflared lokal; Tailscale 100.64.0.0/10; Cloudflare-Ranges separat
  trusted_proxies_strict
  client_ip_headers Cf-Connecting-IP X-Forwarded-For
  # trusted_proxies_unix             # wenn Front-Proxy über UDS verbindet
}
```
und `lanAbort` von `remote_ip` auf `client_ip` umstellen (sonst prüft der Matcher die Proxy-IP).

## 3. `514-acme.nix`

### Ist-Stand Repo
- `514-acme.nix:33`: `credRuntime = "/run/credentials/acme-${acmeHost}.service/cf-token"`.
- `514-acme.nix:136-142`: `EnvironmentFile = [ credRuntime cfTuningEnv ]`, `LoadCredentialEncrypted = [ "cf-token:${credPath}" ]`.
- `514-acme.nix:39-43`: `CLOUDFLARE_POLLING_INTERVAL=10`, `CLOUDFLARE_PROPAGATION_TIMEOUT=120`.
- `514-acme.nix:126-130`: `dnsProvider = "cloudflare"; dnsResolver = "1.1.1.1:53"`.

### Upstream-/nixpkgs-Befund
- Gepinntes nixpkgs: `lego` 5.6.0, `security.acme` Modul mit `environmentFile` (`nullOr path`) und **`credentialFiles`** (`attrsOf path`, Keys müssen auf `_FILE` oder `_PATH` enden; Implementierung: `Environment = "K=%d/K"`, `LoadCredential = "K:V"` — **plain `LoadCredential`, nicht encrypted**).
- systemd: `%d` ist in `Environment=` und `ExecStart=` durch Specifier-Expansion gültig (systemd `docs/CREDENTIALS.md`), aber **in `EnvironmentFile=` nicht** (Doku/Test: kein Specifier-Expansion in Pfad oder Dateiinhalt; Dateien werden aus dem Manager-Dateisystem gelesen). Hartkodierter `/run/credentials/<unit>`-Pfad ist für Systemdienste der dokumentierte Fallback; aktueller Pfad ist deterministisch, weil das nixpkgs-Unit `acme-${cert}` heißt.
- lego-Cloudflare-Doku (https://go-acme.github.io/lego/dns/cloudflare/): `CLOUDFLARE_DNS_API_TOKEN` ist Alias für `CF_DNS_API_TOKEN`; `_FILE`-Suffix wird unterstützt; `CLOUDFLARE_POLLING_INTERVAL` und `CLOUDFLARE_PROPAGATION_TIMEOUT` sind gültige Additional-Configuration-Variablen (v5.6.0).
- Content-Format des Blobs ist `CF_DNS_API_TOKEN=<token>` (`default.nix:720`); EnvironmentFile parst das als KEY=VALUE → gültig.

### Risiko
- **OK** — keine Änderung nötig. `credentialFiles` ist wegen plain `LoadCredential` kein Ersatz für den versiegelten `.cred`-Blob. `%d` in `EnvironmentFile` wäre ein Fehler (nicht expandiert).

### Fix-Vorschlag
- Keine Aktion. Optional Kommentar in 514, warum `credentialFiles` nicht verwendet wird. Falls später modernisiert: sealed Blob auf rohen Token (ohne Newline) umstellen und `Environment = [ "CF_DNS_API_TOKEN_FILE=%d/cf-token" ]` + `LoadCredentialEncrypted` nutzen — Formatwechsel für bestehende Hosts, daher aktuell nicht empfohlen.

## 4. `517-oauth2-proxy.nix`

### Ist-Stand Repo
- `517-oauth2-proxy.nix:112-131`: `services.oauth2-proxy` mit `httpAddress = "unix://${svc.uds_path}"` (`/run/oauth2-proxy/oauth2-proxy.sock`), `reverseProxy = true`, `setXauthrequest = true`; `extraConfig = { client-secret-file = "%d/client-secret"; cookie = { secret-file = "%d/cookie-secret"; }; }`.
- `517-oauth2-proxy.nix:133-142`: eigene `LoadCredentialEncrypted` für `client-secret`/`cookie-secret`; `trustedProxyIP` nicht gesetzt.

### Upstream-/nixpkgs-Befund
- Gepinntes nixpkgs: `oauth2-proxy` 7.15.6; Modul baut `allConfig = { … } // cfg.extraConfig` (flacher Merge!) und `mapConfig` macht daraus CLI-Flags; `clientSecretFile`/`cookie.secretFile` bleiben null → Modul erzeugt keine `LoadCredential`-Einträge; `extraConfig` überschreibt nur die genannten Keys, keine `mkDefault`-Kollision. `%d` in `ExecStart`-Flags wird von systemd expandiert.
- **Aber:** `extraConfig.cookie = { secret-file = …; }` ersetzt den kompletten `cookie`-Attrset des Moduls (Domain/secure/expire/name/refresh/httponly gehen verloren). Aktuell gleiche Werte wie oauth2-proxy-Defaults (`cookie-secure=true`, `cookie-httponly=true`, `expire=168h0m0s`, `name=_oauth2_proxy`; https://oauth2-proxy.github.io/oauth2-proxy/configuration/overview/), daher derzeit verhaltensgleich, aber still von Upstream-Defaults abhängig.
- Modul-Warnung `nixos/modules/services/security/oauth2-proxy.nix:632-637`: bei `reverseProxy = true` und leerem `trustedProxyIP` wird gewarnt, dass oauth2-proxy alle Quell-IPs für `X-Forwarded-*` vertraut (Backwards Compatibility). Bei UDS-only-Listener (Gruppe `oauth2-proxy`, `RuntimeDirectoryMode 0770`, `UMask 0007`) ist die Angriffsfläche auf lokale Prozesse mit Socket-Zugriff begrenzt; `trustedProxyIP` pauschal auf `127.0.0.1` zu setzen ist bei Unix-Sockets nicht verifiziert (Peer-IP-Semantik) und sollte nicht blind erfolgen.

### Risiko
- Kein Blocker; `extraConfig.cookie`-Überschreiben: **INFO** (zukünftige Drift), Modulwarnung: **INFO** (lokale UDS-Only-Exposition).

### Fix-Vorschlag (minimal)
- `extraConfig` auf Top-Level-Flag umstellen, damit der Modul-`cookie`-Block erhalten bleibt:
```nix
extraConfig = {
  client-secret-file = "%d/client-secret";
  "cookie-secret-file" = "%d/cookie-secret";  # gleicher CLI-Flag --cookie-secret-file, kein Attset-Ersetzen
};
```
- `LoadCredentialEncrypted` und `%d` unverändert lassen. `trustedProxyIP` erst setzen, wenn Upstream-Verhalten für Unix-Socket-Peers geprüft ist; sonst Warnung akzeptieren.

## 5. Doku-Drift

| Datei/Zeile | Ist | Soll/Fix |
|---|---|---|
| `README.md:453-463` | Slot-Tabelle endet bei 516 → 518; 517 fehlt | Zeile für **517** `oauth2-proxy` (forward-auth), ADR-51, Port/UID 5170 ergänzen |
| `README.md:465-474` | „Planned slots: 517 … bleibt planned“ | Remove/aktualisieren: 517 ist `active` (`status: active` in 517-oauth2-proxy.nix:4) |
| `README.md:668-675` | „Planned“ listet 516 (implemented) und 517 | Planned-Block bereinigen/entfernen |
| `510-ingress-SERVICE.md:121` | `forwardAuthUpstream = "http://127.0.0.1:5170";` | `medinix.ingress.auth.forwardAuthUpstream = "unix//run/oauth2-proxy/oauth2-proxy.sock";` (Default aus 517:197 mit `svc.uds_path = "/run/oauth2-proxy/oauth2-proxy.sock"`, framework.nix:104/126) |
| `512-pocket-id.nix:99` | Description: `via {name}.{domain} or {name}.local.` | `.lan` statt `.local` (511 rendert `.lan`, z. B. `511-caddy.nix:278-280`) |
| `512-pocket-id.nix:19` | Kommentar: `511 delivers: … .local, catch-all.` | `.lan` statt `.local` |

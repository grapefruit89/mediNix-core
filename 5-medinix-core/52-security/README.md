---
id: 52-security
title: Security Domain (Core, Credentials & VPN)
description: Foundational host security, sealed systemd credentials, break-glass access, WireGuard and fail-closed VPN confinement.
aliases: [Security, Hardening, Credentials, VPN]
tags: [architecture, medinix, security, systemd-creds, wireguard, nftables, policy-routing]
last_reviewed: 2026-12-22
---

# 52-security: Security & Hardening Domain

Additive host integration. Domain 52 does not force `networking.firewall.enable`, global default-drop, or `boot.kernel.sysctl`. Hosts opt in.

**Scope (KISS):** `_2` protects **the system itself** — secrets (521), VPN (525/526), **host** firewall, kernel hardening. The **edge defenses** (Geo-IP, CrowdSec, rate-limiting) belong to `51-access` (`_1`), because they govern *who gets in*. Mnemonic: *`_1` = the door + who gets through · `_2` = protect the house.*

Four modules. 528 and 529 were stubs; their leftovers live in 520. Do not recreate them.

## 1. Module map

| ID | Module | Responsibility |
| --- | --- | --- |
| **520** | [`520-core-security.nix`](520-core-security.nix) | GID 5000, optional `media-admin`, `medinix.recommended.*`, optional LUKS+TPM2 |
| **521** | [`521-creds.nix`](521-creds.nix) | Sealed-only `systemd-creds` policy at eval time |
| **525** | [`525-vpn.nix`](525-vpn.nix) | WireGuard interface, encrypted private key & policy-routing killswitch |

## 2. Credentials

```
encrypted blob on disk
        ↓
LoadCredentialEncrypted
        ↓
/run/credentials/<unit>/
        ↓
service reads at runtime
```

`lib/creds.nix` validates the path. `521` enforces it. Service modules declare their own `LoadCredentialEncrypted`.

Accepted names: `*.encrypted`, `*.cred`, `/etc/credstore.encrypted/…`.
Rejected: `dns.ddns.tokenFile`, `passwordFile`, anything under `storage.mediaRoot`, `secrets.autoGenerate`.
Store: `/var/lib/medinix/secrets/`.

### 2.1 Credential-Inventar (Stand 2026-12-22)

Inventar aller Credential-Pfade jenseits der API-Keys (Credential-ID → Unit). API-Key-Gruppen und `jellyfin-admin-pw` werden zusätzlich durch die Consumer-Matrix in `521-creds.nix` erzwungen; die übrigen sealed-Zeilen sind auf sealed-Pfad und `notMedia` geprüft, aber nicht per Consumer-Matrix eingeschränkt. `medinix.secrets.catalog` enthält den vollständigen bekannten Slot-Katalog unabhängig von der Host-Aktivierung; `medinix.secrets.required` enthält die auf dem jeweiligen Host tatsächlich benötigten Slots und überschreibt im Katalog die kanonischen Pfade. Vollständige Befunde, Host-Abgleich und Restlücken: [`docs/audit/2026-12/credential-audit-2026-12-22.md`](../../docs/audit/2026-12/credential-audit-2026-12-22.md).

| Credential-ID | Consumer-Unit(s) | Quelle / Option | Hinweis |
| --- | --- | --- | --- |
| `<app>-api-key` (`sonarr`, `radarr`, `prowlarr`, `lidarr`, `readarr`) | `<app>.service`, `mediNix-provision.service`, `recyclarr.service` (nur Sonarr/Radarr), `exportarr-<app>.service`, `overlook.service` | `secrets.<app>ApiKeyFile` → `<storeDir>/<app>-apikey.encrypted` | Consumer-Matrix in 521; App hält eigene DB-/Config-Kopie (App-DB-Ausnahme) |
| `<app>-apikey` (Provisioning-Kurzform) | `mediNix-provision.service` bzw. `mediNix-provision-seerr.service` | dieselben `secrets.<app>ApiKeyFile` | Nur für Provisioner; Matrix in 521 |
| `treasuremaps-apikey` | `mediNix-provision.service` | `secrets.treasureMapsApiKeyFile` | Matrix in 521 |
| `sabnzbd-api-key` | `sabnzbd.service`, `mediNix-provision.service`, `exportarr-sabnzbd.service`, `overlook.service` | `secrets.sabnzbdApiKeyFile` | Matrix in 521 |
| `seerr-api-key` | `seerr.service`, `overlook.service` | `secrets.seerrApiKeyFile` | Matrix in 521 |
| `jellyfin-admin-pw` | `jellyfin.service`, `mediNix-provision-jellyfin.service`, `mediNix-provision-seerr.service` | `jellyfin.adminPasswordCredential` oder `jellyfin.adminPasswordFile` | Matrix in 521; App-DB-Ausnahme |
| `nd-admin-pw` | `navidrome.service` | `navidrome.adminPasswordCredential` | Nur bei gesetztem Admin-Credential; Navidrome speichert Initialpasswort in eigener DB |
| `mediNix-sabnzbd-server` | `sabnzbd.service` | `sabnzbd.serverCredentialFile` | Optionaler Server-Login |
| `wg-private-key`, `wg-preshared-key` | `wireguard-<if>.service` (525) | `vpn.privateKeyCredentialPath`, `vpn.peer.presharedKeyCredentialPath` | Sealed via `LoadCredentialEncrypted`; PSK ist Pflicht außer explizitem Ack |
| `wg-private-key`, `wg-preshared-key-<i>` (lanMesh) | `wireguard-<if>.service` (500) | `network.lanMesh.privateKeyFile`, `network.lanMesh.peers[].presharedKeyFile` | sealed via `LoadCredentialEncrypted` (500/521); PSK je Peer Pflicht |
| `cf-ddns-token` | `cloudflare-ddns.service`, `cloudflare-ddns-reconnect.service` | `dns.ddns.cloudflareTokenCredential` | Eigener Token, getrennt von `cf-token` (514-Assertion) |
| `speedport-password` | `cloudflare-ddns.service`, `cloudflare-ddns-reconnect.service` | `dns.ddns.wanIp.speedportPasswordCredential` | sealed-only; `speedportPasswordFile` wird per 521-Assertion abgelehnt |
| `readmeabook-database-url` | `readmeabook.service`, `readmeabook-migrate.service` | `readmeabook.databaseUrlCredential` | sealed; Wrapper exportiert `DATABASE_URL` aus `%d` |
| `readmeabook-config-encryption-key` | `readmeabook.service`, `readmeabook-migrate.service` | `readmeabook.configEncryptionKeyCredential` | optional sealed; Wrapper exportiert `CONFIG_ENCRYPTION_KEY` aus `%d` |
| `cf-token` | `acme-<host>.service` | `ingress.tls.acmeCredential` | Eigener ACME-Token, getrennt vom DDNS-Token (514-Assertion) |
| `encryption-key` | `pocket-id.service` | `pocketId.encryptionKeyCredential` | `ENCRYPTION_KEY_FILE=%d/encryption-key`; bei aktiver Instanz Pflicht |
| `client-secret`, `cookie-secret` | `oauth2-proxy.service` | `oauth2Proxy.clientSecretCredential`, `cookieSecretCredential` | Beide Pflicht bei aktivem Proxy |
| `restic-password` | `restic-backups-mediNix.service`, `mediNix-backup-check.service` | `maintenance.backup.passwordCredentialPath` | Pflicht bei Backup |
| `restic-password-offsite` | `mediNix-backup-offsite-copy.service` | `maintenance.backup.offsite.passwordCredentialPath` | Pflicht bei Offsite-Backup |
| `rclone.conf` | `mediNix-backup-offsite-copy.service` | `maintenance.backup.offsite.rcloneConfigFile` | Optional |
| `medinix-collector-tls-key` | `victorialogs.service` | `/var/lib/medinix/secrets/medinix-collector-tls-key.encrypted` (580) | Key sealed mit `--with-key=host` (Host-Key, kein TPM2); Public TLS-Cert separat per `LoadCredential` (`medinix-collector-tls-cert`, kein Secret) |
| `overlook-<source>` bzw. `<app>-api-key` | `overlook.service` | Aktive Source-`credentialFile` (589), App-API-Keys wiederverwenden `<app>-api-key` | Dynamisch je aktiver Quelle; Wrapper exportiert Werte in Prozessumgebung; kein `environmentFile` mehr |
| `wireless-env` (Host s740) | `wpa_supplicant.service` | s740-Hostconfig: `networking.wireless.secretsFile` + `LoadCredentialEncrypted` | sealed Host-Slot `wireless-env`; Klartext-WLAN-Datei am 2026-12-22 versiegelt und entfernt |
| `host.credentials.*` | Host-definierte Units | `medinix.host.credentials` | 521 prüft sealed Pfad; Consumer ist Host-Verantwortung |

### 2.2 App-Datenbank-Ausnahme und Grenzen von `systemd-creds`

- **App-DB-Ausnahme:** Dienste wie Sonarr, Radarr, Seerr, Jellyfin und Navidrome speichern Provisioning-Keys oder Admin-Passwörter nach dem ersten Lauf in ihrer eigenen Datenbank bzw. Config (z. B. `config.xml`). Das lässt sich ohne App-Änderung oder Key-Proxy nicht entfernen; ein eigener Vault-Daemon/Key-Proxy ist bewusst verworfen (KISS, ADR-52). Kanonische Quelle bleibt der sealed Blob unter `/var/lib/medinix/secrets/`. Die App-Kopie ist eine dokumentierte Ausnahme und muss wie ein Secret behandelt werden (Dateirechte, verschlüsselte Backups, keine Weitergabe über `argv`/Logs). Eine App-Kompromittierung kann die App-eigene Kopie lesen.
- **Grenzen von `systemd-creds`:** Der Schutz gilt für den verschlüsselten Blob at rest (TPM2-/Host-Schlüssel) und die unit-genaue Bereitstellung über `$CREDENTIALS_DIRECTORY`. Er schützt **nicht** gegen Root, Inhaber des Host-Keys/TPM-Zugriffs, einen kompromittierten Dienst-UID oder Speicher-/Prozesszugriff: `LoadCredentialEncrypted` entschlüsselt in den Dienstspeicher, und `/var/lib/systemd/credential.secret` liegt auf dem Host. Blobs sind nicht zwischen Hosts übertragbar; Rotation bleibt erforderlich (ADR-52). Deshalb: keine Secrets in `Environment=`/Unit-Dateien, `LoadCredential` nur für nicht-geheime Materialien (z. B. Public-Cert), und `SetCredential`/`SetCredentialEncrypted` sind per 521-Assertion verboten.
- **Betriebsgrenzen:** systemd-Credentials eines Dienstes sind auf ca. 1 MB gesamt begrenzt; `%d`/`$CREDENTIALS_DIRECTORY` statt hartem `/run/credentials/<unit>` nutzen. `--with-key=host+tpm2` braucht Host-Key und TPM2; für Initrd/Generatoren ist `--with-key=auto-initrd` erforderlich. `--name=` muss der späteren Credential-ID in `LoadCredentialEncrypted` entsprechen. `hostctl` bindet jetzt explizit an `host+tpm2` (falls `/dev/tpmrm0`) bzw. `host`; PCR-Policy, Recovery bei TPM-/Host-Key-Verlust und Restore-Test bleiben dokumentierte Betriebsaufgaben.

### 2.3 Umgesetzte Härtung (Stand 2026-12-22)

Die früheren Audit-Lücken F-01 bis F-05 sind im Arbeitsbaum geschlossen; F-06/F-07 bleiben Betriebs-/Architekturgrenzen:

- **F-01 (behoben):** `lanMesh` (500) mountet PrivateKey und Peer-PSKs via `LoadCredentialEncrypted`; 521 erzwingt die Pfade und führt die Slots in `secrets.required`.
- **F-02 (behoben):** ReadMeABook nutzt sealed `databaseUrlCredential`/`configEncryptionKeyCredential` + Start-Wrapper; `seerr.envFile` und `overlook.environmentFile` sind entfernt.
- **F-03 (behoben):** `speedportPasswordFile` wird per 521-Assertion abgelehnt; nur `speedportPasswordCredential` bleibt.
- **F-04 (behoben):** s740 nutzt `wireless-env` aus `/run/credentials/wpa_supplicant.service/`; PSK am 2026-12-22 mit `host+tpm2` versiegelt, Entschlüsselung geprüft, Klartextdatei `/var/lib/medinix/wireless.env` entfernt.
- **F-05 (behoben):** `hostctl` nutzt explizites `--with-key=host+tpm2`/`host`; PCR-Policy ist dokumentiert (ohne `--tpm2-pcrs=` keine PCR-Bindung).
- **F-06 (offen, Betrieb):** Recovery-/Restore-Test und externe Escrow müssen einmal praktisch belegt werden; Runbook in `docs/RUNBOOK.md`.
- **F-07 (akzeptierte Restgrenze):** App-DB-/Config-Kopien bleiben; State-Rechte und verschlüsselte Backups sind Pflicht.
- **F-08 (teilweise bereinigt):** `seerrEnvFile`/`usenetEnvFile` entfernt; `navidromeOidcFile` bleibt als Legacy-Hygiene-Option markiert.

Details und Zeilenbelege im [Credential-Audit](../../docs/audit/2026-12/credential-audit-2026-12-22.md).

## 3. VPN

```
525 interface
        ↓
526 killswitch
        ├─ nftables mark by UID
        ├─ policy table
        └─ unreachable default if the VPN route is gone
```

526 is **not** "absolute isolation". Confined UIDs may still reach loopback, RFC1918/ULA, and the VPN iface. Everything else is drop. WAN without the tunnel is the thing that fails closed.

## 4. Break-glass

`media-admin` is SSH-key only. sudo is `systemctl restart <registry unit>` and `systemctl status * --no-pager`. No shell, no `nixos-rebuild`.

### 4.1 Initrd SSH — second break-glass path (decided 2026-12-01, implemented 2026-12-21)

`boot.initrd.network.ssh` starts an SSH server **before** the system boots, so a failing boot can be repaired and the LUKS passphrase entered without physical access.

- **Reachable without a firewall.** No nftables rule exists inside the initrd. While stage-1 runs, port 2222 is open to the whole LAN; only key authentication protects it. Accepted risk, decided by the operator on 2026-12-01 ("jeder im LAN ist okay").
- **Key-only.** `boot.initrd.network.ssh.authorizedKeys` uses the normal `medinix` login keys (same public keys as `users.users.medinix.openssh.authorizedKeys.keys`; decision 2026-12-21, no separate emergency client key).
- **Self-limiting.** The service is killed when stage-1 boot is finished; it does not persist.
- **Not Dropbear.** NixOS uses OpenSSH here and inherits the configuration from `services.openssh`. `systemd-sshd` does not exist (checked against systemd 259); `systemd-ssh-generator` only binds an already running sshd to AF_VSOCK/AF_UNIX and is useless on bare metal.
- **Normal host key:** the initrd maps `/etc/secrets/initrd/ssh_host_ed25519_key` to `/etc/ssh/ssh_host_ed25519_key` on the target at bootloader-install time, so initrd SSH uses the same host identity as the running system (decision 2026-12-21: no separate key material).
- **Static network:** `boot.kernelParams` supplies `ip=192.168.2.73::192.168.2.1:255.255.255.0:q958:eno1:off`; the `e1000e` module is in `boot.initrd.availableKernelModules`.

Provenance: `docs/archive/todo/blocks/39-notfallzugang-initrd.json`.

## 5. Declarative vs. imperative

**Declarative** (Nix values, reproducible):

- `users.groups.media.gid`, `users.users.media`
- `users.users.root.openssh.authorizedKeys.keys` (additive)
- `users.users.media-admin`, `security.sudo.extraConfig`
- `boot.initrd.luks.devices."root"` (systemd Stage 1 ist in 26.11 der einzige Pfad, #212)
- `networking.wireguard.interfaces.<if>` (525)
- `networking.nftables.tables.medinix_vpn_{mark,filter}` (526 — written only
  while `networking.nftables.enable`)
- `systemd.services.medinix-vpn-route` (526)
- `environment.etc."medinix-killswitch-resolv.conf"` (526)
- `medinix.recommended.*` (suggestion only — see the host interface)

**Imperative, deliberately** — the `ExecStart` of `medinix-vpn-route` (526):

```
ip rule add fwmark <mark> table <table> priority 1000
ip route replace unreachable default table <table> metric 100
ip route replace default dev <vpnIf> table <table> metric 10
```

That is **not** a setup script: it is `Type=oneshot` with `RemainAfterExit=true`,
so the state is re-established on every boot, and `ExecStart` verifies
fail-closed (`ip rule show | grep`). `networking.iproute2` is **not** an option
for this on unstable (only `rttablesExtraConfig` exists); a `systemd-networkd`
rewrite (`[RoutingPolicyRule]`/`[Route]`) is open.

Two deliberate couplings:

- `networking.firewall.checkReversePath = lib.mkDefault "loose"` (526) —
  WireGuard routing is asymmetric and breaks with `strict`. Overridable; a
  `mkForce "strict"` breaks the killswitch.
- `networking.nftables.tables.*` (526) — own namespace (`medinix_vpn_*`), written
  **only** while `networking.nftables.enable`, and asserted (see the matrix).

## 6. Host interface

| Field | Values | Producer | Consumer | 52 behaviour |
| --- | --- | --- | --- | --- |
| `hostIntegration.firewall` | `managed`/`external`/`off` | 500 | 520 (assertion) | `managed` ⟹ `networking.firewall.enable` or `networking.nftables.enable` |
| `hostIntegration.nftables` | `managed`/`external`/`off` | 500 | 520 (XOR assertion), 526 | `managed` ⟹ 503 sets `networking.nftables.enable`; 526 asserts `enable` — **not** `managed`, so an external host with its own nftables activation passes |
| `medinix.recommended.*` | free | 520 | 503 (`recommended.nftables`), host | 52 never writes `boot.kernel.sysctl`; the rest is an exported suggestion list |

**Forbidden in 52:** writing `boot.kernel.sysctl`, setting
`networking.firewall.enable` itself, touching Caddy/vhosts/ACME/DDNS/mDNS.

## 7. Fail-closed: assertion matrix

Every assertion is a **build break**, not a warning.

| Module | Assertion | Protects against |
| --- | --- | --- |
| 520 | `firewall = managed` ⟹ `firewall.enable &#124;&#124; nftables.enable` | managed claim without an active packet filter |
| 520 | `firewall = managed` **XOR** `nftables = managed` | two competing packet-filter owners |
| 520 | `em.enable` ⟹ `em.allowedServices != []` | break-glass user that may restart nothing |
| 520 | every `em.allowedServices` ∈ `registry.services` | typo in the break-glass list |
| 520 | `fde.enable` ⟹ `fde.rootUuid != null` | LUKS device without UUID = boot hang |
| 521 | generated `secretChecks`: `secrets.*File` sealed and not under `storage.mediaRoot` | plaintext secret in the store; API key inside the player write domain |
| 521 | `forbiddenCredentialSettingChecks`: no `SetCredential`/`SetCredentialEncrypted` in `systemd.services.*` | plaintext/ciphertext in unit or D-Bus, bypassing sealed blobs |
| 521 | `!secrets.autoGenerate` | plaintext key generation |
| 521 | `dns.ddns.tokenFile == null` | Cloudflare token in cleartext |
| 521 | backup/offsite: `passwordFile` empty and credential sealed | backup password in cleartext |
| 525 | `privateKeyCredentialPath != null` | WireGuard without a key (cryptic systemd failure) |
| 525 | `vpn.dns != []` | DNS leak via a cleartext resolv.conf |
| 525 | `vpn.peer.publicKey != ""` | peerless interface = up, but carries no traffic |
| 526 | `dnsServers != []`, `vpnInterface != ""` | killswitch without DNS / interface |
| 526 | every instance name ∈ `config.systemd.services` | killswitch for a non-existent unit |
| 526 | **R15:** `registry.uid == instance.uid == users.<unit-user>.uid` | killswitch targeting the wrong UID |
| 526 | **R16:** `ipv6 ∨ !networking.enableIPv6` | IPv6 escape from a confined UID |
| 526 | `checkReversePath != true` | asymmetric routing drops WireGuard packets |
| 526 | `networking.nftables.enable` | killswitch tables declared but never loaded |

## 8. Known findings

- **`unitUserOf` fallback (526):** without `serviceConfig.User` the helper falls
  back to the service name; for `DynamicUser = true` that user usually does not
  exist → R15 fires. Fail-closed, but the message does not name the cause.
- **`networking.iproute2`:** no option for `ip rule` / `ip route` with fwmark and
  `unreachable default` on unstable. The `Type=oneshot` service is the
  replacement; a `systemd-networkd` rewrite is open.
- **`medinix.recommended.sysctl`, `.mountOptions.staging`,
  `.firewall.checkReversePath`** are set by 520 but read by nobody in-tree — they
  are an exported host suggestion list (503 applies only `recommended.nftables`,
  never sysctl).

## 9. Threat model: GID 5000

`Group=media` plus `UMask=0002` is the library write domain. Compromised Sonarr can rewrite an mkv. It must not rewrite an API key. Secrets stay off `mediaRoot`. Players bind the library read-only; SAB writes only `mediaRoot/downloads`.

## 10. Host firewall

`hostIntegration.firewall = managed` lists 80/443. It does not enable the firewall. 520 asserts `networking.firewall.enable` or `networking.nftables.enable` when `managed` is set.

`medinix.recommended.sysctl` is a suggestion list. 520 does not write `boot.kernel.sysctl`.

## Agent rule

1. No plaintext secret path.
2. Validate with `lib/creds.nix`.
3. Use `LoadCredentialEncrypted`.
4. Do not silently widen 526 allow-rules into WAN.
5. Keep 525 and 526 separate.
6. Do not bring back 528/529.
7. When the module tree changes, update this file and `AGENTS.md`.
8. Secret-management decision is binding (ADR-52 §ADR-521): `systemd-creds` sealed-only; do not re-open the `sops-nix`/`agenix` comparison for this repo.

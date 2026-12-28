---
title: mediNix — Administrator Handoff & Host Integration
status: active
---
# mediNix — Administrator Handoff & Host Integration

> **Einstieg:** [ONBOARDING.md](ONBOARDING.md) §0 (5-Minuten-Pfad) → diese Host-Anbindung.

Das mediNix-Flake-Modul verwendet das "Publish-Don't-Apply"-Prinzip. Es diktiert keine globalen Systemeinstellungen wie Sysctls oder Firewalls ungefragt, sondern stellt sie als hochgradig optimierte Empfehlungen bereit, die du in deiner Host-Konfiguration bewusst importierst.

Für Kern-Komponenten (Reverse-Proxy, Firewall/nftables, Storage) bietet mediNix einen Tri-State-Schalter:
- `managed`: mediNix baut und konfiguriert die Komponente für dich.
- `external`: Der Host ist verantwortlich, mediNix hängt sich additiv an.
- `off`: Die Komponente ist vollständig deaktiviert.

## 1. Minimal-Integration (Kopieren in deine `configuration.nix`)

Füge diesen Block zu deiner Host-Konfiguration hinzu, um mediNix perfekt mit dem Host zu verheiraten:

```nix
{ config, lib, pkgs, ... }:
{
  # 1. mediNix aktivieren und Tri-States festlegen
  medinix.enable = true;
  medinix.hostIntegration = {
    reverseProxy = "managed";  # mediNix installiert und betreibt Caddy
    nftables     = "managed";  # mediNix aktiviert nftables und den Kill-Switch
    firewall     = "managed";  # mediNix öffnet Web-Ports (80/443)
    storage      = "external"; # Host regelt die mergerfs/ZFS Mounts
    vpn          = "managed";  # mediNix erstellt das wg0-Interface
  };

  # 2. Kernel & Härtungs-Empfehlungen übernehmen (KISS!)
  # Der Host wendet die von mediNix sorgfältig kalkulierten Sicherheits-Empfehlungen an:
  boot.kernel.sysctl = config.medinix.recommended.sysctl;
  
  # 3. Mount-Härtung (noexec/nosuid/nodev auf Download-Ordnern)
  # Wende die Empfehlungen auf deine manuell definierten fileSystems an:
  # fileSystems."/srv/media/staging".options = config.medinix.recommended.mountOptions.staging;

  # 4. Host liefert Fakten (Credentials & Co)
  # Der TPM-gesiegelte Cloudflare-Token (NICHT im Flake gespeichert!)
  # medinix.ingress.tls.acmeCredential = "/var/lib/credstore.encrypted/cf-acme.cred";
    #
    # LOGIN-ZUGANG (Pflicht - sonst bricht der BUILD ab; fail-closed, kein Lockout):
    # Die Engine setzt `users.mutableUsers = lib.mkDefault false`. Die nixpkgs-Assertion
    # verlangt root ODER einen wheel-User mit Passwort/Key. Der Host liefert den Key:
    # medinix.security.loginKeys = [ "ssh-ed25519 AAAAC3... admin@host" ];
    # Alternativ, wenn der Host Benutzer lokal/imperativ pflegt:
    # users.mutableUsers = true;   # ueberschreibt den mkDefault der Engine
}
```

## 2. Herausgelöste Einstellungen (ausmedinix-core_rausgeflogen)

Folgende globale Einstellungen wurden aus dem Kern-Flake entfernt und müssen nun vom Host gehandhabt oder explizit importiert werden:

1. **`networking.nftables.enable`**: Wurde aus dem Killswitch (`526-vpn-killswitch.nix`) entfernt. Wird jetzt über `hostIntegration.nftables = "managed"` automatisch gesetzt, andernfalls muss es in der `configuration.nix` des Hosts stehen.
2. **`services.caddy.enable`**: Wird jetzt über `hostIntegration.reverseProxy = "managed"` gesteuert.
3. **MergerFS Pools**: Wurden aus `570-storage.nix` hinter den `hostIntegration.storage = "managed"`-Schalter gelegt.
4. Alle Module greifen ab sofort auf den Namespace `medinix.*` statt `grapefruitMedia.*` zu.

## 3. Edge-Bouncer (CrowdSec 516)

mediNix betreibt die CrowdSec-Engine (liest die Caddy-Access-Logs aus dem journald).
Der **Firewall-Bouncer** setzt Bans in nftables um — das ist Host-Hoheit:

- `medinix.hostIntegration.nftables = "managed"` → mediNix aktiviert den Bouncer
  (`services.crowdsec-firewall-bouncer`, eigene nftables-Kette).
- `"external"` oder `"off"` → der Host muss den Bouncer selbst betreiben; sonst
  **läuft die Engine ohne Durchsetzung** (Logs werden analysiert, aber nichts
  gebannt). Dann zusätzlich `medinix.crowdsec.bouncer = false;` setzen — die
  Assertion in 516 erzwingt diese Entscheidung.

## UID-Band (D4, Issue #11)

`UID = num × 10` bleibt ohne Offset (Port = UID = Primär-GID). Das Dienstband
5110–5980 plus Shared-GID 5000 ist für mediNix-Dienste reserviert: Der Host
(`mediNix-hosts`) hält interaktive Benutzer außerhalb dieses Bandes. Der Core
assertet generisch gegen explizit gesetzte `users.users.*.uid` im Band
(`501-decimal-engine.nix`), kennt aber keine Host-Werte.

## Jellyfin-Löschen + Aufräumen (579, opt-in)

Jellyfin darf Medien über die Weboberfläche löschen. Dafür sind drei Teile nötig:

1. **Benutzer-Policy in Jellyfin** (Host-/Benutzerteil, nicht im Core):
   Dashboard → Users → eigener Benutzer → „Allow Media Deletion From“ nur für
   die gewünschten Bibliotheken aktivieren. Nicht für alle Benutzer.
2. **Webhook-Plugin in Jellyfin**: Plugin „Webhook“ installieren, Generic
   Destination auf `http://127.0.57.9:5790/` (abgeleitete Loopback-Adresse von
   579, kein Caddy-Vhost), Notification Type `ItemDeleted`, Header
   `X-Medinix-Secret: <Secret>`. Das Secret liegt versiegelt als Credential,
   nie im Klartext im Repo.
3. **Vermittler aktivieren** (Host-Config): `medinix.jellyfinDeleteSync.enable = true`
   plus `webhookSecretCredential` und je aktivem Ziel den passenden API-Key
   (`radarrApiKeyCredential`, `sonarrApiKeyCredential`,
   `seerrApiKeyCredential`) als `LoadCredentialEncrypted`-Pfade. Ohne
   Credentials bricht die Eval ab.

Ergebnis: Datei wird von Jellyfin gelöscht (Schreibrecht nur auf
Bibliotheksordner), Eintrag verschwindet aus Radarr/Sonarr und Seerr.
Keine Import-Ausschlussliste: Titel können jederzeit neu angefragt werden.
Episode löschen entfernt nur die Episode, Serie löschen die ganze Serie.


## Notfall-Recovery

Bei beschaedigtem Host/Dateisystem oder destruktivem Agenten-Befehl: [EMERGENCY-RECOVERY.md](EMERGENCY-RECOVERY.md) (Live-USB, Generationen retten, Bestand sichern).

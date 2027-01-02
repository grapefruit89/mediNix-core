# Dienst-Verdrahtung (generiert, #285/#117)

<!-- GENERIERT via tools/checks/dienst_verdrahtung.py --write; nicht handeditieren, Drift macht den Check rot. -->

Input-Hash: `3fdec068e6a0073c0be5c5bafc5f5df9f57dc8097cc92c529d14083a451f1530` · Eingaben: 24 Dateien (Register, Manifest-Module, Arr-Factory, Provisioning, Defaults).

Ableitung: Port=UID=Primaer-GID=Num*10 nur bei Transport tcp (framework.nix); UDS/none ohne Port. WAN nur 55-core plus Edge/IdP 511/512; Rest mTLS/intern mit scoped Keys. State-Default /var/lib/<unitName> (stateRoot ist Host-Option; 511 real /var/lib/caddy-media, Sonderfall in 511-caddy.nix).

## Sichtbare Defaults (lib/service-contract.nix)

transport=tcp · stateMode=stateful · realization=module · hardeningProfile=base · authMode=unspecified · allowUnauthenticated=false · needsSharedGroup=false · persist=true · wanAllowed=Register-wan sonst false. accessGroup ohne Default im Vertrag; fehlend = none (ingress-access).

## Matrix

| Dienst | Num | Dekade | Port | UID/GID | Transport | Route | Auth | WAN | State | Backup | Abhaengigkeiten |
|---|---|---|---|---|---|---|---|---|---|---|---|
| caddy | 511 | 51 | 5110 | 5110 | tcp | none | unspecified (Default) | WAN | /var/lib/caddy | ja (persist-Default) | — (keine Kette im Manifest deklariert) |
| pocket-id | 512 | 51 | — | 5120 | uds | cfg.pocketId.exposure | idp | WAN | /var/lib/pocket-id | ja (persist-Default) | — (keine Kette im Manifest deklariert) |
| cloudflare-dns | 513 | 51 | — | 5130 | none | none | unspecified (Default) · mTLS/intern | nein | — | — | — (keine Kette im Manifest deklariert) |
| blocky | 515 | 51 | — | 5150 | none | none | unspecified (Default) · mTLS/intern | nein | — | — | — (keine Kette im Manifest deklariert) |
| crowdsec | 516 | 51 | — | 5160 | none | none | unspecified (Default) · mTLS/intern | nein | /var/lib/crowdsec | ja (persist-Default) | — (keine Kette im Manifest deklariert) |
| oauth2-proxy | 517 | 51 | — | 5170 | uds | none | unspecified (Default) · mTLS/intern | nein | /var/lib/oauth2-proxy | ja (persist-Default) | — (keine Kette im Manifest deklariert) |
| geoip | 528 | 52 | — | 5280 | none | internal | unspecified (Default) · mTLS/intern | nein | — | — | — (keine Kette im Manifest deklariert) |
| sonarr | 532 | 53 | 5320 | 5320 | tcp | internal | unspecified (Default) · mTLS/intern | nein | /var/lib/sonarr | ja (persist-Default) | Prowlarr+SABnzbd+Provisioning (538) · API v3 (Factory-Default) |
| radarr | 533 | 53 | 5330 | 5330 | tcp | internal | unspecified (Default) · mTLS/intern | nein | /var/lib/radarr | ja (persist-Default) | Prowlarr+SABnzbd+Provisioning (538) · API v3 (Factory-Default) |
| readarr | 534 | 53 | 5340 | 5340 | tcp | internal | unspecified (Default) · mTLS/intern | nein | /var/lib/readarr | ja (persist-Default) | Prowlarr+SABnzbd+Provisioning (538) · API v1 |
| lidarr | 535 | 53 | 5350 | 5350 | tcp | internal | unspecified (Default) · mTLS/intern | nein | /var/lib/lidarr | ja (persist-Default) | Prowlarr+SABnzbd+Provisioning (538) · API v1 |
| prowlarr | 536 | 53 | 5360 | 5360 | tcp | internal | unspecified (Default) · mTLS/intern | nein | /var/lib/prowlarr | ja (persist-Default) | Media-Manager-Sync+Provisioning (538) · API v1 |
| recyclarr | 537 | 53 | — | 5370 | — (kein Manifest) | none (Default) | unspecified (Default) · mTLS/intern | nein | — | — | — (keine Kette im Manifest deklariert) |
| sabnzbd | 539 | 53 | 5390 | 5390 | tcp | internal | unspecified (Default) · mTLS/intern | nein | /var/lib/sabnzbd | ja (persist-Default) | — (keine Kette im Manifest deklariert) |
| jellyfin | 551 | 55 | 5510 | 5510 | tcp | stream | oidc-plugin · Pocket ID/Passkey | WAN | /var/lib/jellyfin | ja (persist-Default) | — (keine Kette im Manifest deklariert) |
| audiobookshelf | 552 | 55 | 5520 | 5520 | tcp | stream | oidc-native · Pocket ID/Passkey | WAN | /var/lib/audiobookshelf | ja (persist-Default) | — (keine Kette im Manifest deklariert) |
| navidrome | 553 | 55 | — | 5530 | uds | public | forward-auth · Pocket ID/Passkey | WAN | /var/lib/navidrome | ja (persist-Default) | — (keine Kette im Manifest deklariert) |
| seerr | 554 | 55 | 5540 | 5540 | tcp | public | app-login · WAN, App-Login-Ausnahme | WAN | /var/lib/seerr | ja (persist-Default) | — (keine Kette im Manifest deklariert) |
| readmeabook | 555 | 55 | 5550 | 5550 | tcp | stream | oidc-native · Pocket ID/Passkey | WAN | /var/lib/readmeabook | ja (persist-Default) | — (keine Kette im Manifest deklariert) |
| droppedneedle | 556 | 55 | 5560 | 5560 | tcp | stream | oidc-native · Pocket ID/Passkey | WAN | /var/lib/droppedneedle | ja (persist-Default) | — (keine Kette im Manifest deklariert) |
| moonlight | 561 | 56 | — | 5610 | — (kein Manifest) | none (Default) | unspecified (Default) · mTLS/intern | nein | — | — | — (keine Kette im Manifest deklariert) |
| jellyfin-delete-sync | 579 | 57 | 5790 | 5790 | tcp | none | unspecified (Default) · mTLS/intern | nein | — | — | — (keine Kette im Manifest deklariert) |
| ntfy | 581 | 58 | — | 5810 | uds | internal | unspecified (Default) · mTLS/intern | nein | /var/lib/ntfy | ja (persist-Default) | — (keine Kette im Manifest deklariert) |
| gatus | 582 | 58 | 5820 | 5820 | tcp | internal | unspecified (Default) · mTLS/intern | nein | /var/lib/gatus | ja (persist-Default) | — (keine Kette im Manifest deklariert) |
| victoriametrics | 588 | 58 | — | 5880 | — (kein Manifest) | none (Default) | unspecified (Default) · mTLS/intern | nein | — | — | — (keine Kette im Manifest deklariert) |
| overlook | 589 | 58 | 5890 | 5890 | tcp | internal | unspecified (Default) · mTLS/intern | nein | /var/lib/overlook | ja (persist-Default) | — (keine Kette im Manifest deklariert) |
| exportarr | — | — | — | — | — (kein Manifest) | none (Default) | unspecified (Default) · mTLS/intern | nein | — | — | — (keine Kette im Manifest deklariert) |
| fladder | — | — | — | — | — (kein Manifest) | none (Default) | unspecified (Default) · mTLS/intern | nein | — | — | — (keine Kette im Manifest deklariert) |
| rclone | — | — | — | — | — (kein Manifest) | none (Default) | unspecified (Default) · mTLS/intern | nein | — | — | — (keine Kette im Manifest deklariert) |
| restic | — | — | — | — | — (kein Manifest) | none (Default) | unspecified (Default) · mTLS/intern | nein | — | — | — (keine Kette im Manifest deklariert) |

## Provisioning-Kette (#117, Textbeweis)

| Punkt | Stand |
|---|---|
| Update-Mechanismus hart External (Factory-Default) | ja |
| .NET Diagnostic Port aus (DOTNET_EnableDiagnostics=0) | ja |
| Provisioning haengt an API-Ready-Targets (requires, fail-closed) | ja |
| Kein stilles || true in Factory/Provisioning | ja |
| AllowedHosts/TrustedNetworks aus Cluster abgeleitet (#117 offen) | FEHLT |

Offen (nicht in dieser Scheibe): AllowedHosts-Ableitung, Doctor Soll/Ist, Gate-Registrierung in verify.sh/Registry, Onboarding-Pilot neuer Dienst. s740 offline, kein Deploy-Beweis.

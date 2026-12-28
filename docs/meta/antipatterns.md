---
title: Anti-Pattern-Register (mediNix-core)
status: active
---
# Anti-Pattern-Register (mediNix-core)

> **Einzige aktive Quelle (Issue #75, Stand 2026-12-27).** Dieses Register
> (A-01 bis A-101, A-31 bleibt unbesetzt) ist die kanonische Wahrheit.
> Die Kopien unter `docs/archive/todo/antipatterns.md` (A-01 bis A-49) und
> `docs/archive/todo/done/2026-10-25_1bad3cc7_arch-vs-nixos/antipatterns.md`
> (A-01 bis A-30) sind Archiv-Snapshots, keine zweite Wahrheit; ihr Inhalt
> ist hier enthalten beziehungsweise durch die detaillierten Begruendungen
> unten ersetzt. Neue Anti-Pattern nur hier eintragen, naechste freie
> Nummer fortlaufend, keine Wiederverwendung.

> Aggregiert alle verworfenen Ideen und Anti-Patterns aus allen 27 Analyse-Blöcken.
> Dient als verbindlicher Warnkatalog für Entwickler und Coding-Agenten, um bekannte Sackgassen zu vermeiden.

> **Nachtrag 2026-12-10 — Legacy-Harvest (`A-50` … `A-62`):** Beim Abbau des Vorgänger-Repos
> `mynixos` (Archiv: `github.com/grapefruit89/mynixos`) sind Fehlmuster aufgetaucht, die in diesem
> Register noch fehlten. Sie sind **belegt im Originalcode** und hier nur als Warnung festgehalten —
> der Quelltext selbst ist gelöscht. Reihenfolge chronologisch; `A-31` bleibt unbesetzt.
> Quellenkürzel: `legacy/mynixos-v4/<pfad>`.

| ID | Verworfenes Muster / Idee | Warum verworfen (Begründung) | Quelle (Block) |
| :--- | :--- | :--- | :--- |
| `A-01` | Arch Linux als Basis für mediNix-core nutzen | Rolling Release ohne systemimmanente Rollbacks und imperative Konfiguration verletzen das Clean-Slate- und Reproduzierbarkeits-Prinzip von mediNix. | `01-arch-vs-nixos` |
| `A-02` | Ansible für mediNix-Host-Konfiguration einsetzen | Redundant und widerspricht der deklarativen NixOS-Architektur. | `01-arch-vs-nixos` |
| `A-03` | HTTP-Statuscode 666 ('get off my lawn') für Scanner ausgeben | Nicht RFC-9110-konform; bricht HTTP-Parser und Middleboxes und liefert ein unnötiges Signal. | `02-caddy-catch-all` |
| `A-04` | HTTP-Statuscode 403 (Forbidden) für unbekannte Subdomains nutzen | Verrät dem Angreifer, dass der Host existiert und die Ressource geschützt ist; lädt zu weiterem Scanning ein. | `02-caddy-catch-all` |
| `A-05` | tls internal (Caddy lokale Root-CA) für LAN-Subdomains | Erfordert manuelle Installation und Wartung von Root-Zertifikaten auf allen Heimnetz-Geräten (TVs, Handys), was vom Nutzer explizit abgelehnt wurde. | `02-caddy-catch-all` |
| `A-06` | App-Layer-Bouncer in Caddy (Caddy CrowdSec Bouncer Modul) statt nftables-Bouncer | Ein App-Layer-Bouncer bindet Caddy-Ressourcen für jeden Request; der nftables-Bouncer verwirft Pakete kernel-nah auf allen Ports (INPUT-Chain) ohne TCP-Handshake. | `03-crowdsec-scan-ban` |
| `A-07` | HTTP-Tarpit (endlessh-ähnlich) für scannende Web-Clients | Bindet offene Sockets und Dateideskriptoren im Webserver; CrowdSec sieht dabei keine Statuscodes für adaptive Bans. | `03-crowdsec-scan-ban` |
| `A-08` | sops-nix für Secret-Management in mediNix-core nutzen | Zu komplex, undurchsichtig, externe Abhängigkeit; systemd-creds ist schlanker, nativer und systemd-integriert (in ADR-52 strikt verboten). | `04-credentials-systemd-creds` |
| `A-09` | Eine gemeinsame Passwörter-Sammeldatei (`all-secrets.cred`) für alle Dienste nutzen | Verletzt das Prinzip der geringsten Rechte (Least Privilege); ein kompromittierter Einzel-Dienst könnte alle Secrets lesen. | `04-credentials-systemd-creds` |
| `A-10` | socat-UDS-Bridge vor Pocket ID schalten, um Unix Domain Sockets zu erzwingen | Over-Engineering; erzeugt zusätzliche Prozesse pro Service, während systemd-Hardening und Loopback-Isolation bereits ausreichen. | `04-credentials-systemd-creds` |
| `A-11` | mDNS behalten für Zero-Conf | Caddy serviert .local nicht; Avahi ist zusätzlicher Daemon mit Angriffsfläche; Blocky ist bereits im Stack und löst das gleiche Problem zentraler. | `05-mdns-vs-blocky` |
| `A-12` | .local in Caddy durch .lan ersetzen | Falsche Annahme: .lan ist bereits in Caddy gerendert. .local war nie in Caddy. Es gibt nichts zu ersetzen, nur zu entfernen. | `05-mdns-vs-blocky` |
| `A-13` | Bind auf LAN beschränken als Ersatz für DNS-Eintrag | Bind (Caddy lauscht nur auf LAN-IP) und DNS-Auflösung sind zwei getrennte Schichten. Bind verhindert Zugriff von außen, nicht die Namensauflösung. Beides wird gebraucht. | `05-mdns-vs-blocky` |
| `A-14` | TR-064 SOAP-Schnittstelle beim Speedport Smart 4 erzwingen | Speedport Smart 4 implementiert TR-064 nicht vollständig; führt zu fehlschlagenden SOAP-Requests. | `06-dns-wan-ip-provider` |
| `A-15` | Feste Router-IP 192.168.2.1 im NixOS-Modul hardcodieren | Verletzt das Portabilitäts- und SSoT-Prinzip; bricht sofort bei geändertem Subnetz. | `06-dns-wan-ip-provider` |
| `A-16` | RFC1918-IPs standardmäßig in öffentliche Cloudflare-DNS-Zone schreiben (publishLanRecord = true) | Leakt interne Netzwerk-Topologie öffentlich im Internet (Recon-Gold); interner Traffic gehört ins Split-DNS. | `06-dns-wan-ip-provider` |
| `A-17` | Agenix mit klassischen Ed25519-Schlüsseln auf GitHub nutzen | Anfällig für Harvest-Now-Decrypt-Later; Angreifer können Ciphertexte heute speichern und mit Quantencomputern in Zukunft brechen. | `07-pqc-hndl` |
| `A-18` | Warten auf reine PQC-Kryptografie vor dem Deployment | Reine PQC-Tools sind produktiv noch nicht verfügbar; hybride Verfahren und Hardware-Bindung (TPM2) bieten heute den maximal möglichen Schutz. | `07-pqc-hndl` |
| `A-19` | Imperative `iptables -A INPUT ...` Befehle zur schnellen Portöffnung nutzen | Widerspricht der deklarativen Reproduzierbarkeit von NixOS und wird in ADR-5210 explizit als Anti-Pattern verboten. | `08-firewall-nftables` |
| `A-20` | Permanentes REJECT statt DROP für unberechtigte Verbindungen | Verrät Scannern aktive Hosts und Port-Filterung; im Normalbetrieb ist stummes DROP die sicherere Wahl. | `08-firewall-nftables` |
| `A-21` | Eigene Kernel-Patches schreiben und Kernel selbst kompilieren | Zu hoher Wartungsaufwand, Verlust von Binärcaches, fragile Homelab-Wartung. | `09-kernel-hardening` |
| `A-22` | LKRG (Linux Kernel Runtime Guard) als Pflichtmodul erzwingen | Kann mit künftigen Kernel-Updates brechen und zu Boot-Hangs führen; für Consumer-Homelab zu instabil. | `09-kernel-hardening` |
| `A-23` | TLP und auto-cpufreq gleichzeitig aktivieren | Schließen sich gegenseitig aus; konkurrierende Daemons erzeugen Frequenz-Flackern und Instabilitäten. | `10-power-management` |
| `A-24` | i915.enable_psr und i915.enable_fbc manuell forcieren | Wird ab Intel Gen 8 automatisch vom Kernel geregelt; manuelles Erzwingen führt zu Instabilitäten. | `10-power-management` |
| `A-25` | Neuen Dezimalslot wie 513b oder Sub-Nummern für WAN-Provider einführen | Verletzt die strikte 3-stellige Ganzzahl-Konvention des Dezimalrahmens (ADR-0000). | `11-51-tree-struktur` |
| `A-26` | Credentials unverschlüsselt oder uneinheitlich über beliebige Unterordner verstreuen | Erhöht das Leak-Risiko drastisch und bricht die Nachvollziehbarkeit im Härtungsaudit. | `12-adr-dezimalrahmen` |
| `A-27` | Blindes Auto-Importieren aller beliebigen .nix-Dateien aus dem gesamten Repo-Baum | Führt zu Evaluationsfehlern, da pure Functions, Datensätze und Tests keine NixOS-Modul-Signatur haben. | `13-lib-vs-50-foundation` |
| `A-28` | Vollständiges Verschieben aller Bibliotheksfunktionen in NixOS-Optionswerte | Erzeugt signifikanten Overhead bei der Flake-Evaluation und birgt das Risiko zirkulärer Modul-Abhängigkeiten. | `13-lib-vs-50-foundation` |
| `A-29` | Monolithischen Chat-Dump in einem einzigen Schritt ohne Zwischenblöcke verarbeiten | Führt zu Token-Überlauf, Halluzinationen und Verlust kritischer Architektur-Details. | `14-config-review-51-access` |
| `A-30` | Interne TLS-Zertifikate über eigene CA anstatt ACME DNS-01 verteilen | Erfordert manuelle Installation von Root-Zertifikaten auf allen Mobilgeräten und Smart-TVs; Nutzer lehnte dies explizit ab. | `14-config-review-51-access` |
| `A-32` | Nixmap als vollständigen Ersatz für NixOS-Modulhandbuch und Flake-Dokumentation betrachten | Nixmap deckt primär elementare Sprachregeln und AST-Muster ab; Modulspezifika wie mkOption-Typen, submodule-Merge und Flake-Outputs müssen separat geprüft werden. | `15-nixmap-ast-audit` |
| `A-33` | Schwere Nix-Builds und QEMU-VM-Tests interaktiv im Vordergrund mit hohem Timeout blockierend ausführen | Blockiert Agenten-Sessions für 10–20 Minuten pro Lauf und führt zu Timeout-Abbrüchen; Hintergrund-Tasks oder no-build Checks sind vorzuziehen. | `16-agent-error-taxonomy` |
| `A-34` | Vollständigen QEMU-VM-Boot bei jedem interaktiven Edit-Schritt erzwingen | Blockiert die Agenten-Ausführung für bis zu 20 Minuten und verbraucht massiv CPU/Token ohne Mehrwert bei reinen Doku- oder Optionsänderungen. | `18-flake-architecture-ci` |
| `A-35` | Nixarr-Muster mit sops-nix und Network Namespaces für mediNix übernehmen | Verletzt die Kerninvariante Zero-Container und Banned Technologies (sops-nix verboten, Namespaces stören UDS). | `19-community-flakes-benchmark` |
| `A-36` | Agenten-Wissen rein aus dem Modellgedächtnis ohne statische Optionen-Validierung nutzen | Führt bei sich schnell ändernden nixpkgs-Optionen zwangsläufig zu Halluzinationen und Fehlbuilds. | `20-machine-readable-systemd-nixos` |
| `A-37` | Gatus-Monitoring-Endpunkte manuell und hardcodiert in 582-gatus.nix pflegen | Führt zu sofortiger Dokumentations- und Monitoring-Drift, wenn Dienste umbenannt oder deaktiviert werden. | `21-observability-automation` |
| `A-38` | 509-guardrails.nix als zusätzliche Assertion-Datei anlegen | Redundant zu 591-cross-domain.nix; fragmentiert die Guardrail-Logik. | `26-guardrail-591` |
| `A-39` | caddy-tarpit für Web-Scans einsetzen ('Wer scannt, fliegt raus') | Tarpit bindet Kernel-Sockets und Webserver-Ressourcen für bösartige Scans; Angreifer werden stattdessen sofort via CrowdSec + nftables kernel-nah auf Blocklist gesetzt. | `27-caddy-plugin-replacements` |
| `A-40` | caddy-defender für verzögerte Bot-Responses nutzen | Verzögerte Responses binden Ressourcen. Klare 404-Codes triggern CrowdSec schneller und deterministischer. | `27-caddy-plugin-replacements` |
| `A-41` | cerberus Caddy-Plugin zur Ratenbegrenzung kompilieren | Caddy-Plugin cerberus ist veraltet/unmaintained; nftables und CrowdSec auf Kernel-Ebene bieten robusteren Schutz ohne Caddy-Custom-Build-Risiken. | `27-caddy-plugin-replacements` |
| `A-42` | Verbot eines Trust-Anchors vor verifiziertem Ersatz im Feld | Ein etabliertes Secret-Verfahren darf niemals verboten werden, solange der Nachfolger (z. B. TPM-Unseal) auf der echten Hardware nicht lauffähig ist. | `archive/sops-nix` |
| `A-43` | Gemeinsames Secret-Verzeichnis (`/run/secrets`) für alle Dienste | Ein Sammelverzeichnis mit Gruppenberechtigung hebelt Least Privilege aus; Secrets gehören isoliert per-Unit (`$CREDENTIALS_DIRECTORY` 0400). | `archive/sops-nix` |
| `A-44` | Unverschlüsselter SSH-Host-Key auf Platte als Trust-Anchor | Wer die Festplatte liest, hat alle Host-Secrets; ein Secret-System muss Hardware-Bindung oder Passphrase erzwingen. | `archive/sops-nix` |
| `A-45` | Auto-Generierung von Trust-Anchors (`generateKey = true`) auf dem Ziel | Trust-Anchors müssen fail-loud reagieren; stilles Neuerzeugen maskiert Konfigurations- und Bereitstellungsfehler. | `archive/sops-nix` |
| `A-46` | Installationsmethode als Doktrin vorschreiben ohne Verlust-Rechnung | „Native-First für HA" verschweigt den totalen Verlust des Add-on- und Supervisor-Ökosystems; Architektur erfordert vollständige Trade-off-Bilanzen. | `archive/home-assistant` |
| `A-47` | Link-Sammlungen / Awesome-Lists als angebliche Architektur-Vorlagen ins Git-Archiv | Ungeprüfte URL-Listen verrotten in Monaten und bieten null Architekturentscheidung; verstopfen das Repo ohne Mehrwert. | `archive/home-assistant` |
| `A-48` | Mehrere Lookup-Pfade / Aliase als Kompatibilitätsstrategie | Drei Namen für einen Dienst bedeuten drei Fehlerquellen; genau ein kanonischer Name im SSoT, Aliase nur generiert. | `archive/mdns-avahi` |
| `A-49` | Leere Stub-Dateien mit `status: active` versehen | Statusfelder auf leeren Dateien oder TODO-Platzhaltern entwerten die maschinelle Governance des gesamten Repos. | `archive/stubs` |
| `A-50` | SSH-Rettungsfenster imperativ per `sed` auf `/etc/ssh/sshd_config` freischalten (`PasswordAuthentication yes` + `sleep 300` + `systemctl reload`) | Die Datei ist in NixOS generiert: der `sed` greift in einen vom Modul erzeugten Store-Pfad, wird beim nächsten `switch` überschrieben und ist nicht deklarativ prüfbar. `sleep` in einer Unit ist kein Zeitfenster, sondern ein Blindflug; bei Abbruch bleibt Passwort-Auth aktiv — also **Fail-Open**. Richtig: ein eigener, per `nixos-rebuild` geschalteter Zustand oder physischer Zugang. | `legacy/mynixos-v4/00-core/ssh-rescue.nix` |
| `A-51` | Locale/Zeitzone beim Boot per Geo-IP-Abfrage ermitteln (`http://ip-api.com/json`) | Netzabhängigkeit im Boot-Pfad, unverschlüsselte Fremdabfrage, nicht deterministisch. Ein reproduzierbarer Build darf sein Verhalten nicht von einem Drittanbieter-Endpunkt abhängig machen (Clean-Slate/Reproduzierbarkeit, A-01). | `legacy/mynixos-v4/00-core/auto-locale.nix` |
| `A-52` | EFI-Booteinträge in einem `system.activationScript` aufräumen (`efibootmgr -B` über alle Einträge, die nicht der grep-Heuristik entsprechen) | Greift fremden NVRAM an (Windows, zweite Distribution, Recovery-Stick). Die Heuristik ist eine Textsuche über `efibootmgr`-Ausgaben, nicht idempotent und ohne Rollback. Erfolgsfall „Bootmenu aufgeräumt", Fehlerfall „Booteintrag weg" — asymmetrisch. Gehört in ein manuelles Runbook mit Bestätigung, nie in einen Switch. | `legacy/mynixos-v4/00-core/system-stability.nix` |
| `A-53` | `journald` auf `Storage=volatile` stellen und `RateLimitIntervalSec=0` / `RateLimitBurst=0` setzen („für Debugging") | Ein Log-Sturm (Dienst in Fehlerschleife, SSH-Bruteforce) schreibt bis `SystemMaxUse` voll und verdrängt genau die Ereignisse, die man danach auswertet: die Aufbewahrungsdauer wird eine Funktion der Angriffsintensität. Ausführliche Begründung samt Messwerten in `50-foundation/500-host-baseline.nix:130-150`. | `legacy/mynixos-v4/00-core/logging.nix` |
| `A-54` | „Binary-Only"-Politik per `nix.settings.max-jobs = lib.mkForce 0` **und** einer Assertion auf genau diesen Wert | Die Assertion prüft, was der `mkForce` zwei Zeilen vorher selbst gesetzt hat — sie kann nie fehlschlagen und ist damit **kein Gate** (tautologisch). Zusätzlich: `max-jobs = 0` verbietet lokale Builds eigener Module und macht das Repo von fremden Caches abhängig. `mkForce` ist ohnehin verboten. | `legacy/mynixos-v4/90-policy/binary-only.nix` |
| `A-55` | Verbotene Dateisysteme per `boot.blacklistedKernelModules = [ "ext2" "ext3" "ntfs" ]` sperren | Die Modulnamen existieren so nicht: `ext2`/`ext3` werden vom `ext4`-Modul bedient, NTFS heißt `ntfs3` (bzw. `ntfs` im FUSE-Weg). Der Guard wirkt nur scheinbar und erzeugt ein falsches Sicherheitsgefühl. Richtig ist, den **tatsächlich geladenen** Modulnamen zu prüfen — Modulname ≠ Dateisystemname. | `legacy/mynixos-v4/90-policy/no-legacy.nix` |
| `A-56` | MQTT-Broker mit `allow_anonymous = true` und `acl = [ "pattern readwrite #" ]` auf Loopback betreiben | Loopback ist keine Vertrauensgrenze: jeder lokale Prozess — auch ein kompromittierter Dienst — darf lesen und schreiben. Das Muster `#` erlaubt zusätzlich alle Topics inklusive `$SYS`. Anonymous + Voll-ACL ist keine Konfiguration, sondern ein offenes Tor mit falscher Adresse. | `legacy/mynixos-v4/20-infrastructure/service-app-zigbee-stack.nix` |
| `A-57` | Verschlüsselungsschlüssel als Literal im Modul ablegen (`N8N_ENCRYPTION_KEY = "…"`) | Das Secret steht im Git, in jeder evaluierten Generation, in jedem Store-Pfad und in jedem Backup. Rotation erfordert einen Commit; die Historie ist unbereinigbar. Gleiche Klasse wie „Secrets in `argv`" — nur schlimmer, weil persistent. Richtig: `LoadCredentialEncrypted` (ADR-52). | `legacy/mynixos-v4/30-automation/service-app-n8n.nix` |
| `A-58` | Sicherheitsentscheidungen als `warnings` statt als Assertion formulieren (z. B. `public_registration = true` → nur Warnung) | Eine Warnung im Build-Log wird bei 200 Zeilen Ausgabe übersehen und blockiert nichts. Ein Gate mit Aus-Schalter ist kein Gate (ADR-50). Entweder der Zustand ist erlaubt, dann braucht er keine Warnung — oder er ist verboten, dann `throw`. | `legacy/mynixos-v4/10-gateway/pocket-id.nix` |
| `A-59` | Denselben Sysctl in zwei Modulen mit `lib.mkForce` setzen (`vm.swappiness = 180` im zram-Modul, `= 10` im Kernel-Modul) | Bei `mkForce` gewinnt der letzte Import — die Reihenfolge steht nirgends und ist beim Lesen einer Datei nicht erkennbar. Zusätzlich widersprechen sich die Werte fachlich: 180 ist nur mit zram richtig, 10 nur ohne. Ein Wert, zwei Wahrheiten. | `legacy/mynixos-v4/00-core/zram-swap.nix` ∩ `kernel-slim.nix` |
| `A-60` | Einen zweiten DNS-Resolver (AdGuard Home) parallel zu Blocky betreiben | Zwei Wahrheiten für dieselbe Zone: Split-DNS-Rewrites, Filterlisten und Cache-Statistiken werden doppelt gepflegt und driften. Blocky ist der SSoT (ADR-51); ein zweiter Resolver ist Redundanz ohne Redundanzgewinn, weil beide auf demselben Host liegen. | `legacy/mynixos-v4/10-gateway/adguardhome.nix` |
| `A-61` | Deklarative Config durch ein Laufzeit-JSON-Overlay ergänzen (`jq -s '.[0] * .[1]'` → `/run/…/config.json`) | Zwei Konfigurationsquellen: die Wahrheit steht teils im Git, teils in `/var/lib/…/user-config.json`. Drift ist unsichtbar, `nixos-rebuild` kann sie nicht zurücksetzen, und der ausgelieferte Zustand ist nicht mehr aus dem Flake ableitbar. Widerspricht „deklariert ≠ wirkt" und dem Impermanence-Gedanken. | `legacy/mynixos-v4/00-core/config-merger.nix` |
| `A-62` | Cloudflare Tunnel als zweiten Ingress-Weg neben Caddy betreiben | Zwei Eintrittstore für dieselbe Zone: Auth-Gate, Rate-Limits und Logging gelten pro Pfad unterschiedlich, und ein Bypass am Proxy vorbei ist eine Konfigurationsfrage statt einer Architekturentscheidung. mediNix hat **eine** WAN-Tür (511) plus ACME DNS-01 (514); ein Tunnel wäre eine zweite Datenplane. | `legacy/mynixos-v4/10-gateway/cloudflared-tunnel.nix` |
| `A-63` | Eine Option benutzen, die nirgends deklariert ist (`my.impermanence.directories` statt `my.persistence.directories`) | NixOS meldet den Fehler erst, wenn das Modul **aktiviert** wird — also im schlechtesten Moment (Media-Profil, Neuinstallation). Bei vier Aufrufstellen und einer Deklaration unter anderem Namen ist das kein Tippfehler, sondern ein fehlender Vertrag zwischen Fabrik und Persistenz-Modul. | `legacy/mynixos-v5/modules/40-media/*` vs. `core/impermanence.nix:44` |
| `A-64` | Zwei parallele Modulbäume für dieselben Dienste im selben Auto-Import (`modules/apps/` **und** `modules/40-media/`) | `recursiveImportDir` importiert beide; derselbe Dienst wird zweimal definiert, die Merge-Reihenfolge ist unsichtbar und niemand besitzt die Datei. Zusätzlich existierten Gatus doppelt und der Storage-Mover dreifach. Ein Auto-Import ohne Ausschlussliste importiert auch die Altlasten. | `legacy/mynixos-v5/modules/default.nix:22` |
| `A-65` | `security.lockKernelModules = true` setzen, während `boot.kernelModules` Module nachlädt — und einen `lockdownMode`-Schalter anbieten, den niemand liest | Der Lockdown verhindert `modprobe` zur Laufzeit (u. a. `wireguard`, `nftables`-Module) und bricht damit Funktionen, die das Repo selbst deklariert. Der Schalter suggeriert Wahlfreiheit, wird aber von keinem Modul konsultiert — eine Option ohne Leser ist keine Option. | `legacy/mynixos-v5/modules/core/kernel-hardening.nix:162,186`; `security/hardened-core.nix:13-20` |
| `A-66` | Fabrik-Defaults, die jede Dienst-Härtung überschreiben (`UMask = "0077"`, `MemoryMax = "1G"`, `PrivateUsers = true`, `RestrictNamespaces = true` für **alle** Dienste) | `UMask 0077` erzeugt 600er-Dateien, die die Mediengruppe nicht lesen kann — der Streamer scheitert mit „Permission denied", nicht mit einer Fehlermeldung über die Ursache. Ein globales `MemoryMax` killt .NET-Dienste mitten im Import (`memory-policy.nix` verbietet genau das). `PrivateUsers` bricht setuid-Helfer. Ein Default, der für den schwierigsten Fall passen muss, ist kein Default, sondern eine Falle. | `legacy/mynixos-v5/modules/core/lib-helpers.nix:73,110,129-130` |
| `A-67` | Mitigationen pauschal per Boot-Parameter erzwingen (`mitigations=auto,nosmt`, `ibt=off`, `pti=on`) | `nosmt` ist auf einer CPU ohne SMT (i3-9100: 4C/4T) wirkungslos und macht die Config unübertragbar; `ibt=off` schaltet eine aktive Mitigation ab, im Code mit `# TODO` markiert; `pti=on` erzwingt Performance-Verlust ohne Bedrohungslage. Härtung ohne Messung ist Glaube. | `legacy/mynixos-v5/modules/core/kernel-hardening.nix:167,170`; `hardware/q958/hardware-profile.nix:48` |
| `A-68` | `vm.mmap_rnd_bits = 32` als Härtung setzen | Der Default ist 28; 32 überschreitet den Bereich, den einzelne JIT-Compiler und Emulatoren erwarten, und erzeugt sporadische Abbrüche ohne erkennbare Ursache. Ein Härtungswert ohne Lasttest ist ein Lebenszeichen, kein Sicherheitsgewinn. | `legacy/mynixos-v5/modules/core/kernel-hardening.nix:153` |
| `A-69` | `kernel.unprivileged_userns_clone = 0` setzen (Debian-Patch-Sysctl) | Im nixpkgs-Kernel existiert der Schlüssel nicht; `systemd-sysctl` meldet den Fehlschlag und macht weiter. Ergebnis: das Repo **glaubt**, User-Namespaces seien gesperrt, tatsächlich ist nichts passiert. Richtig ist `user.max_user_namespaces`. Ein Guard, dessen Nichtexistenz niemanden stört, ist kein Guard. | `legacy/mynixos-v5/modules/core/kernel-hardening.nix:138` |
| `A-70` | Laptop-Powermanagement auf einem Headless-Server (`intel_pstate=passive`, `services.tlp`, `DISK_SPINDOWN_TIMEOUT_ON_AC`) | TLP ist für Akku-Geräte gebaut; `passive` nimmt dem Kernel die P-State-Kontrolle zugunsten eines Userspace-Daemons, der auf einem Server nichts zu regeln hat. Der Spindown-Timer gehört zur Storage-Doktrin (ADR-041), nicht ins CPU-Profil — sonst ändert ein Hardware-Austausch das Plattenverhalten. | `legacy/mynixos-v5/hardware/q958/hardware-profile.nix:50,79-93` |
| `A-71` | `boot.kernelPackages` in zwei Modulen definieren (`mkDefault linuxPackages_latest` vs. `linuxPackages`) | Der nicht-`mkDefault`-Wert gewinnt still; das Modul, das „latest" verspricht, ist wirkungslos, und beim Lesen der Datei sieht man nur die Absicht, nicht das Ergebnis. Zwei Wahrheiten für ein Attribut (vgl. A-48). | `legacy/mynixos-v5/modules/core/kernel-hardening.nix:45` vs. `hardware/q958/hardware-profile.nix:52` |
| `A-72` | Veraltete Paket-Aliase weiterverwenden (`vaapiIntel`) | Der Alias zeigt auf `intel-media-driver`; beide Namen nebeneinander erzeugen den Eindruck zweier Treiber und erschweren die Migration. Paketnamen sind Verträge mit dem Cache — ein Alias ist eine Schuld mit Fälligkeitsdatum. | `legacy/mynixos-v5/profiles/media-beast.nix:24` |
| `A-73` | Tote Schalter und tote Verweise als Governance-Attrappe (`my.system.onboardingComplete = false` nie gelesen; README verlinkt `docs/ANTIPATTERN.md`, das nicht existiert) | Ein Schalter, den kein Modul liest, ist ein Placebo; ein Link auf ein fehlendes Dokument ist ein Versprechen ohne Deckung. Beides führt dazu, dass ein Agent annimmt, es gäbe eine Sperre oder eine Regel — genau die Annahme, die dieses Register verhindern soll. | `legacy/mynixos-v5/configuration.nix:73`, `README.md:9` |
| `A-74` | Governance per Ausnahme-**Namensliste** statt per Option am Dienst (`tierCExemptions` als String-Array) | Wird eine Unit umbenannt, gilt sie stillschweigend als Verstoß (oder ein neuer Dienst erbt eine alte Ausnahme). Die Liste muss bei jeder Umbenennung mitgepflegt werden — ein Gate, das sich nicht selbst pflegt, verrottet. Richtig: die Ausnahme ist Teil des Dienst-Vertrags, nicht ein Eintrag in einer zentralen Liste. | `legacy/mynixos-v5/modules/core/storage-policy.nix:10-19` |
| `A-75` | Sicherheit an einen globalen Modusschalter hängen, der per Default **offen** startet (`my.mode = "development"` → `PermitRootLogin yes`, `PasswordAuthentication true`, Port 22, Root-Keys kopiert) | Ein Host, der den Schalter vergisst, liefert Root-Login per Passwort — und der Default ist genau dieser Zustand. Das ist die Umkehrung von Fail-Closed: der gefährliche Zustand ist der bequeme. Ein Sicherheitsgate, dessen „aus"-Stellung der Default ist, existiert nicht (ADR-50, BANNED „Fail-Open Defaults"). | `legacy/nix-hermes/Nix Files/modules/00-core.nix:49-53`, `20-security.nix:234-244` |
| `A-76` | Ein neues ADR reaktiviert ein Muster, das ein bestehendes Antipattern-Dokument desselben Repos verbietet — ohne `supersedes`-Vermerk | `ADR-24` führt den Modusschalter ein, `Guides/ANTIPATTERN-bastelmodus.md` erklärt ihn als `CVE-NIXH-001` für verboten. Beide Dokumente bleiben stehen, keines verweist auf das andere; das neuere Datum gewinnt still. Dokumente, die sich widersprechen, sind schlimmer als eines, das fehlt — der Agent liest das, was er zuerst findet. | `legacy/nix-hermes/ADR/ADR-24-system-mode-switch.md` vs. `Guides/ANTIPATTERN-bastelmodus.md` |
| `A-77` | Zwei Ban-Mechanismen gleichzeitig betreiben (`fail2ban` mit Caddy-Filter **und** `crowdsec-firewall-bouncer`) | Beide schreiben in dieselbe INPUT-Kette: doppelte Bans, doppelte Log-Auswertung, zwei Wahrheiten über „wer ist gesperrt". Wer einen Ban aufhebt, hebt ihn nur in einem der beiden auf. Genau **ein** Edge-Bouncer (ADR-51). | `legacy/nix-hermes/Nix Files/modules/20-security.nix:308-370` + `40-observability.nix:488-544` |
| `A-78` | Dokumentation beschreibt eine verbotene Technologie als Normalzustand („Docker Appdata Share" in einem Docker-freien Repo) | Wer dem Guide folgt, baut Pfade und Rechte nach, die im Code nirgends existieren. Doku ist ein Vertrag: sie darf keine ausgeschlossene Technologie als gegeben darstellen, sonst ist sie eine Anleitung zum Rückfall. | `legacy/nix-hermes/Guides/GUIDE-appdata-cache-separation.md:14` |
| `A-79` | Host-Identität im Default raten (`lanIP = "192.168.1.100"`, `ramGB = 32`, Zigbee-Socket auf die eigene LAN-IP) statt `null` + Assertion | Ein Default, der eine fremde Netznummer behauptet, erzeugt bei jeder Neuinstallation eine stille Fehlkonfiguration, die erst beim ersten Verbindungsversuch auffällt. Werte, die nur der Host kennt, gehören nicht in einen Default — sie gehören in eine Pflichtoption mit `throw`. | `legacy/nix-hermes/Nix Files/modules/00-core.nix:72-75` |
| `A-80` | `nixos-unstable` als einzige Quelle bei `system.stateVersion = "24.11"` | Unstable ohne Pin-Nachweis plus zwei Jahre alte `stateVersion`: es gibt keinen reproduzierbaren Bezugspunkt. Upgrades werden zur Lotterie, `stateVersion`-Migrationen bleiben unerledigt. | `legacy/nix-hermes/Nix Files/flake.nix:5`, `hosts/q958/configuration.nix:156` |
| `A-81` | Fremd-Flake als Root-NixOS-Modul importieren (`hermes-agent` direkt in `nixosConfigurations.modules`) | Ein externes Modul erhält volle Rechte: User anlegen, Services starten, Kernel-Optionen setzen. Es gibt keinen Audit-Pfad und keinen Pin-Kommentar. Lieferkette ist hier gleich Root. | `legacy/nix-hermes/Nix Files/flake.nix:17-20,41` |
| `A-82` | GC-Optionen setzen, die den GC aufheben (`keep-outputs = true` + `keep-derivations = true` bei `--delete-older-than 7d`) | Die Generations verschwinden, die Store-Objekte bleiben für immer — der Store wächst monoton, während das Log „7 Tage" behauptet. Zwei Ziele, die sich gegenseitig aufheben. | `legacy/nix-hermes/Nix Files/modules/00-core.nix:175-177,205-210` |
| `A-83` | `mkForce` auf globale Firmware-Schalter (`hardware.enableRedistributableFirmware = mkForce false` + `hardware.firmware = mkForce [linux-firmware]`) | Verhindert jede host-seitige Ergänzung (z. B. Firmware für eine nachgerüstete Karte) und macht die Absicht „nur i915" unsichtbar. Gleiche Klasse wie `A-59`, andere Baustelle. | `legacy/nix-hermes/Nix Files/modules/00-core.nix:151-154` |
| `A-84` | Migrierte Dokumentation ohne Migrationsprüfung (drei parallele „Verfassungen" `GEMINI.md` / `Guides/Gemini.md` / `ADR/Gemini.md`, ein „Gap Analysis"-Report, der nur Dateinamen zählt) | Drei Verfassungen bedeuten keine: es ist unklar, welche gilt. Ein Report ohne Befund erzeugt den Anschein von Governance. Gleiche Klasse wie `A-49` und `A-73` — Papier, das wie ein Gate aussieht. | `legacy/nix-hermes/GEMINI.md`, `Guides/Gemini.md`, `ADR/Gemini.md`, `repo_gap_analysis.md` |
| `A-85` | Beim Dokumentieren eines Leaks das Secret **erneut** veröffentlichen (der Befund zitiert den Schlüssel im Klartext) | Das Wissen über den Fehler wird zur zweiten Kopie des Fehlers: er wandert in Vault, Backup, Chat-Kontext und jede Volltextsuche. Ein Befund nennt die **Stelle** (`datei:zeile`) und die **Klasse**, nie den Wert. Rotieren ist Pflicht, Nacherzählen nicht. | `legacy/mynixos-knowledge-base/learnings/n8n-security-hardening.md` |
| `A-86` | Eine Wissensbasis beschreibt eine Architektur, die nie gebaut wurde (ZFS mit `zfs_arc_max` und `zfs snapshot` vor dem Mover) | In keinem der vier Repos existiert ZFS (ext4/mergerfs/LVM). Wer die Doku liest, partitioniert für ein Dateisystem, das es dort nie gab. Doku braucht denselben `status`-Pflegezwang wie Code — sonst ist sie eine Zeitbombe mit Quellenangabe. | `legacy/mynixos-knowledge-base/adr/storage-tiering-strategy.md:4,66-73` |
| `A-87` | Toter Pfadverweis als Wissensquelle (`mediNix/INDEX.md:40` → `Nix OS resteküche/patterns/`, Verzeichnis existiert nicht) | Der Verweis sagt „Fremdwissen liegt dort" — es liegt dort nicht. Ein Agent, der der Anweisung folgt, findet nichts und erfindet. Gleiche Klasse wie `A-73`, hier mit Archivfolgen. | `mediNix-core/docs/INDEX.md:40` |
| `A-89` | Disaster-Recovery-Secret **nur** als `LoadCredentialEncrypted`-Blob auf dem gesicherten Blech halten | Der Blob ist mit `/var/lib/systemd/credential.secret` (plus TPM2) versiegelt — beides liegt auf derselben NVMe, die gesichert wird. Stirbt sie oder wird die TPM2-Hierarchie zurückgesetzt, bootet der Host, kann aber das eigene Backup nicht entschlüsseln: aus einem vollständigen Repository werden Zufallsbytes. Das Passwort muss **vor** dem ersten Lauf extern liegen (Vaultwarden + Offline-Kopie) und von einem fremden Rechner gegen das Offsite-Repo geprobt sein. | `legacy/mynixos-v5/docs/reference/RISKS.md:7-11` · Instanz: `57-maintenance/576-backup.nix` |
| `A-90` | `sshd` socket-aktivieren (`services.openssh.startWhenNeeded = true`, `ssh.socket`) | Socket-Activation spart im Standby nichts, das der Host braucht, und kostet drei Dinge: keinen offenen Port als Messpunkt (ein Netzwerk-/Firewall-Fehler ist unsichtbar), einen Kaltstart pro Verbindung und eine Unit-Struktur, in der `systemctl status sshd` je nach Verbindung „inactive" oder „active" meldet. v5 hat ADR-011 (Socket-Activation als Default) wegen genau dieser Folgen zurückgenommen. | `legacy/mynixos-v5/docs/adr/ADR-012-Socket-Activation-Selection.md:16-29` |
| `A-91` | Monitoring/Agent durch fremdsprachige Sonderlinge ersetzen: `speedtest-tracker` (PHP) statt `Gatus` (Go), `agent-zero` (Python) statt nativer CLI-Tools | Jeder zusätzliche Laufzeitstapel (PHP-FPM, Python-Venv) ist ein eigener Paketbaum, Update-Strang und CVE-Fläche — für Aufgaben, die ein Go-Binary im bereits laufenden Stack oder ein Shell-Aufruf erledigt. Die Eject-Liste von v5 nennt die Ersetzung selbst; in `BANNED_TECHNOLOGIES.md` fehlten beide Instanzen. | `legacy/mynixos-v5/docs/adr/ADR-003-Ejected-Services.md:28-29` |
| `A-92` | Ein gemeinsames `netns` für alle Media-Dienste (`media-ns`) statt UID-basiertem Policy-Routing | Ein Namespace ist eine gemeinsame Netzgrenze: was ein Dienst darin sieht, sieht jeder. UID-Routing mit `fwmark` + Interface-Assertion trennt pro Dienst (SABnzbd nur `lo` + `wg0`, Jellyfin im LAN) und macht den Kill-Switch **beweisbar** — die Unit darf genau zwei Interfaces sehen, sonst schlägt die Assertion. Ein gemeinsames netns hebelt diese Prüfung aus. | `legacy/mynixos-v5/modules/services/media-network.nix:20`, `modules/apps/service-media-jellyfin.nix:74` |
| `A-93` | `ReadWritePaths` auf die Medienbibliothek für reine Wiedergabe-Dienste (Jellyfin, Audiobookshelf, Navidrome) | Wiedergabe heißt lesen. Schreibzugriff erlaubt Thumbnails, `.nfo`-Reste und Transcode-Müll im Kaltarchiv, hebt die Tier-C-Grenze (G2) auf und öffnet der Bibliothek denselben Schreibpfad, den ein verschlüsselnder Erpresser braucht. Die Bibliothek gehört als `BindReadOnlyPaths` an die Unit, schreibbar sind nur `stateDir`, `metadataDir` und ein RAM-Cache. | `legacy/mynixos-v5/modules/apps/service-app-audiobookshelf.nix:114-118` · Assertions: `551`, `552`, `553` |
| `A-95` | Externe Media-Flakes als Input (`nixarr`, `nixflix` und Verwandte) | Ein fremder Flake bringt eine eigene `nixpkgs`-Instanz, eigene Modulstruktur, eigene Pfad- und UID-Konventionen mit. Jeder Input-Bump ist damit ein Architekturwechsel gegen unseren Pin — und die doppelte Package-Quelle macht CVE-Nachverfolgung unmöglich. mediNix hat native Module (`53`/`54`/`55`) plus eigenen Provisioner im Repo. | `legacy/nix-grok/docs/guides/ANTIPATTERNS.md:44-47` |
| `A-96` | User-Agent-/`X-Emby-Authorization`-Regex als Jellyfin-Auth-Bypass | Ein String-Vergleich ist keine Authentifizierung: jeder Client setzt den Header frei. Zwei Auth-Wege bedeuten, dass einer der Bypass ist — und es ist immer der, den niemand testet. Das Gate gehört in Caddy (`oauth2-proxy`, 517) bzw. in das SSO-Plugin (551), nicht in einen Header-Filter. | `legacy/nix-grok/docs/guides/ANTIPATTERNS.md:78-81` |
| `A-97` | Logs auf tmpfs ohne Journal-Persistenz (bei Impermanence-Root) | Liegt `/var/log` im tmpfs, ist nach dem Reboot die Ursache des Reboots gelöscht — genau die Spur, die man braucht. mediNix schreibt `Storage=persistent` + `SystemMaxUse=500M` (`50-foundation/500-host-baseline.nix`); wer Impermanence einführt, muss `/var/log/journal` auf das persistente Tier binden, sonst verliert er die Fehlersuche. | `legacy/nix-grok/docs/guides/ANTIPATTERNS.md:68-71` |
| `A-98` | Secure Boot über Lanzaboote im Homelab | Lockout-Risiko bei UEFI-Firmware-Update oder fehlerhafter Schlüsselrotation; Recovery ohne physischen Zugang ist dann unmöglich. Der Gewinn gegenüber TPM2-verschlüsselter Platte ist gering (der Angreifer am Gerät gewinnt trotzdem Zugriff auf den entsperrten Zustand). Bewusst **verworfen**, nicht verboten. | `legacy/nix-grok/docs/guides/ANTIPATTERNS.md:114-118` |
| `A-99` | mTLS (Client-Zertifikate) für Admin-Interfaces | Eine zweite PKI im Browser: Ausstellung, Verteilung, Revocation und Ablaufüberwachung — für Interfaces, die per SSH-Tunnel oder VPN erreichbar sind. Kein Sicherheitsgewinn gegen Pocket-ID + VPN, aber ein neuer Fehlerpunkt beim Zertifikatsablauf (dann ist der Admin ausgesperrt). | `legacy/nix-grok/docs/guides/ANTIPATTERNS.md:126-130` |
| `A-100` | Import-From-Derivation (IFD) im Modulcode (`builtins.readFile (pkgs.x + "/…")`) | IFD baut während der **Evaluierung**. Damit werden `nix eval`, `nix flake check` und `nixos-rebuild dry-build` zu Build-Jobs, und jede reine Prüfung (unsere `verify.sh`-Gates) hängt an der Baubarkeit fremder Derivationen. Werte zur Eval-Zeit berechnen oder explizit `writeText`/`runCommand` in `config` setzen. | `legacy/nix-grok/docs/guides/ANTIPATTERNS.md:120-124` |
| `A-101` | Rescue-SSH auf demselben Port wie der Production-SSH | Ein zweiter Daemon auf demselben Port ist kein Rettungsweg, sondern ein zweiter Fehlerpunkt: Ist die Production-Unit kaputt (Config, Socket, Key, Firewall), ist der Rescue mit kaputt. Getrennter Port (Dropbear 2222) mit eigener Unit und eigener Key-Quelle — oder bewusst gar kein Rescue, dann aber mit physischem Zugang als dokumentiertem Plan B. | `legacy/nix-grok/docs/guides/ANTIPATTERNS.md:63-66` |
| `A-94` | Dienst an ein fremdes `.enable`-Flag koppeln (`seerr` an `radarr.enable`, `readmeabook` an `jellyfin.enable`) | Die Kopplung behauptet eine Abhängigkeit, die es nicht gibt: Seerr fragt per API an, es braucht keinen lokalen Radarr. Wer nur Seerr will, muss Radarr mitlaufen lassen; wer Radarr abschaltet, verliert still Seerr — und die Fehlersuche beginnt beim falschen Dienst. Kopplung nur über echte Laufzeitabhängigkeiten (`requires`, `after`) oder gar nicht. | `legacy/mynixos-v5/modules/apps/service-media-seerr.nix:41` |
| `A-88` | Vier parallele Provenienz-Register (`FINDINGS-REGISTRY.md`, `MASTER-SOURCES.md`, `sources.md`, dazu `nixmitgrok-docs/SPEC_REGISTRY.md` neben `docs/SPEC_REGISTRY.md`) | Dieselbe Quelle steht mehrfach mit unterschiedlichem Datum, niemand kann sagen, welches gilt. Ein Register ist nur dann eine Quelle, wenn es genau eines ist. | `legacy/mynixos-knowledge-base/` |

## Detaillierte Begründungen

## A-01: Arch Linux als Basis für mediNix-core nutzen
- **Warum verworfen:** Rolling Release ohne systemimmanente Rollbacks und imperative Konfiguration verletzen das Clean-Slate- und Reproduzierbarkeits-Prinzip von mediNix.
- **Quelle:** `01-arch-vs-nixos`

## A-02: Ansible für mediNix-Host-Konfiguration einsetzen
- **Warum verworfen:** Redundant und widerspricht der deklarativen NixOS-Architektur.
- **Quelle:** `01-arch-vs-nixos`

## A-03: HTTP-Statuscode 666 ('get off my lawn') für Scanner ausgeben
- **Warum verworfen:** Nicht RFC-9110-konform; bricht HTTP-Parser und Middleboxes und liefert ein unnötiges Signal.
- **Quelle:** `02-caddy-catch-all`

## A-04: HTTP-Statuscode 403 (Forbidden) für unbekannte Subdomains nutzen
- **Warum verworfen:** Verrät dem Angreifer, dass der Host existiert und die Ressource geschützt ist; lädt zu weiterem Scanning ein.
- **Quelle:** `02-caddy-catch-all`

## A-05: tls internal (Caddy lokale Root-CA) für LAN-Subdomains
- **Warum verworfen:** Erfordert manuelle Installation und Wartung von Root-Zertifikaten auf allen Heimnetz-Geräten (TVs, Handys), was vom Nutzer explizit abgelehnt wurde.
- **Quelle:** `02-caddy-catch-all`

## A-06: App-Layer-Bouncer in Caddy (Caddy CrowdSec Bouncer Modul) statt nftables-Bouncer
- **Warum verworfen:** Ein App-Layer-Bouncer bindet Caddy-Ressourcen für jeden Request; der nftables-Bouncer verwirft Pakete kernel-nah auf allen Ports (INPUT-Chain) ohne TCP-Handshake.
- **Quelle:** `03-crowdsec-scan-ban`

## A-07: HTTP-Tarpit (endlessh-ähnlich) für scannende Web-Clients
- **Warum verworfen:** Bindet offene Sockets und Dateideskriptoren im Webserver; CrowdSec sieht dabei keine Statuscodes für adaptive Bans.
- **Quelle:** `03-crowdsec-scan-ban`

## A-08: sops-nix für Secret-Management in mediNix-core nutzen
- **Warum verworfen:** Zu komplex, undurchsichtig, externe Abhängigkeit; systemd-creds ist schlanker, nativer und systemd-integriert (in ADR-52 strikt verboten).
- **Quelle:** `04-credentials-systemd-creds`

## A-09: Eine gemeinsame Passwörter-Sammeldatei (`all-secrets.cred`) für alle Dienste nutzen
- **Warum verworfen:** Verletzt das Prinzip der geringsten Rechte (Least Privilege); ein kompromittierter Einzel-Dienst könnte alle Secrets lesen.
- **Quelle:** `04-credentials-systemd-creds`

## A-10: socat-UDS-Bridge vor Pocket ID schalten, um Unix Domain Sockets zu erzwingen
- **Warum verworfen:** Over-Engineering; erzeugt zusätzliche Prozesse pro Service, während systemd-Hardening und Loopback-Isolation bereits ausreichen.
- **Quelle:** `04-credentials-systemd-creds`

## A-11: mDNS behalten für Zero-Conf
- **Warum verworfen:** Caddy serviert .local nicht; Avahi ist zusätzlicher Daemon mit Angriffsfläche; Blocky ist bereits im Stack und löst das gleiche Problem zentraler.
- **Quelle:** `05-mdns-vs-blocky`

## A-12: .local in Caddy durch .lan ersetzen
- **Warum verworfen:** Falsche Annahme: .lan ist bereits in Caddy gerendert. .local war nie in Caddy. Es gibt nichts zu ersetzen, nur zu entfernen.
- **Quelle:** `05-mdns-vs-blocky`

## A-13: Bind auf LAN beschränken als Ersatz für DNS-Eintrag
- **Warum verworfen:** Bind (Caddy lauscht nur auf LAN-IP) und DNS-Auflösung sind zwei getrennte Schichten. Bind verhindert Zugriff von außen, nicht die Namensauflösung. Beides wird gebraucht.
- **Quelle:** `05-mdns-vs-blocky`

## A-14: TR-064 SOAP-Schnittstelle beim Speedport Smart 4 erzwingen
- **Warum verworfen:** Speedport Smart 4 implementiert TR-064 nicht vollständig; führt zu fehlschlagenden SOAP-Requests.
- **Quelle:** `06-dns-wan-ip-provider`

## A-15: Feste Router-IP 192.168.2.1 im NixOS-Modul hardcodieren
- **Warum verworfen:** Verletzt das Portabilitäts- und SSoT-Prinzip; bricht sofort bei geändertem Subnetz.
- **Quelle:** `06-dns-wan-ip-provider`

## A-16: RFC1918-IPs standardmäßig in öffentliche Cloudflare-DNS-Zone schreiben (publishLanRecord = true)
- **Warum verworfen:** Leakt interne Netzwerk-Topologie öffentlich im Internet (Recon-Gold); interner Traffic gehört ins Split-DNS.
- **Quelle:** `06-dns-wan-ip-provider`

## A-17: Agenix mit klassischen Ed25519-Schlüsseln auf GitHub nutzen
- **Warum verworfen:** Anfällig für Harvest-Now-Decrypt-Later; Angreifer können Ciphertexte heute speichern und mit Quantencomputern in Zukunft brechen.
- **Quelle:** `07-pqc-hndl`

## A-18: Warten auf reine PQC-Kryptografie vor dem Deployment
- **Warum verworfen:** Reine PQC-Tools sind produktiv noch nicht verfügbar; hybride Verfahren und Hardware-Bindung (TPM2) bieten heute den maximal möglichen Schutz.
- **Quelle:** `07-pqc-hndl`

## A-19: Imperative `iptables -A INPUT ...` Befehle zur schnellen Portöffnung nutzen
- **Warum verworfen:** Widerspricht der deklarativen Reproduzierbarkeit von NixOS und wird in ADR-5210 explizit als Anti-Pattern verboten.
- **Quelle:** `08-firewall-nftables`

## A-20: Permanentes REJECT statt DROP für unberechtigte Verbindungen
- **Warum verworfen:** Verrät Scannern aktive Hosts und Port-Filterung; im Normalbetrieb ist stummes DROP die sicherere Wahl.
- **Quelle:** `08-firewall-nftables`

## A-21: Eigene Kernel-Patches schreiben und Kernel selbst kompilieren
- **Warum verworfen:** Zu hoher Wartungsaufwand, Verlust von Binärcaches, fragile Homelab-Wartung.
- **Quelle:** `09-kernel-hardening`

## A-22: LKRG (Linux Kernel Runtime Guard) als Pflichtmodul erzwingen
- **Warum verworfen:** Kann mit künftigen Kernel-Updates brechen und zu Boot-Hangs führen; für Consumer-Homelab zu instabil.
- **Quelle:** `09-kernel-hardening`

## A-23: TLP und auto-cpufreq gleichzeitig aktivieren
- **Warum verworfen:** Schließen sich gegenseitig aus; konkurrierende Daemons erzeugen Frequenz-Flackern und Instabilitäten.
- **Quelle:** `10-power-management`

## A-24: i915.enable_psr und i915.enable_fbc manuell forcieren
- **Warum verworfen:** Wird ab Intel Gen 8 automatisch vom Kernel geregelt; manuelles Erzwingen führt zu Instabilitäten.
- **Quelle:** `10-power-management`

## A-25: Neuen Dezimalslot wie 513b oder Sub-Nummern für WAN-Provider einführen
- **Warum verworfen:** Verletzt die strikte 3-stellige Ganzzahl-Konvention des Dezimalrahmens (ADR-0000).
- **Quelle:** `11-51-tree-struktur`

## A-26: Credentials unverschlüsselt oder uneinheitlich über beliebige Unterordner verstreuen
- **Warum verworfen:** Erhöht das Leak-Risiko drastisch und bricht die Nachvollziehbarkeit im Härtungsaudit.
- **Quelle:** `12-adr-dezimalrahmen`

## A-27: Blindes Auto-Importieren aller beliebigen .nix-Dateien aus dem gesamten Repo-Baum
- **Warum verworfen:** Führt zu Evaluationsfehlern, da pure Functions, Datensätze und Tests keine NixOS-Modul-Signatur haben.
- **Quelle:** `13-lib-vs-50-foundation`

## A-28: Vollständiges Verschieben aller Bibliotheksfunktionen in NixOS-Optionswerte
- **Warum verworfen:** Erzeugt signifikanten Overhead bei der Flake-Evaluation und birgt das Risiko zirkulärer Modul-Abhängigkeiten.
- **Quelle:** `13-lib-vs-50-foundation`

## A-29: Monolithischen Chat-Dump in einem einzigen Schritt ohne Zwischenblöcke verarbeiten
- **Warum verworfen:** Führt zu Token-Überlauf, Halluzinationen und Verlust kritischer Architektur-Details.
- **Quelle:** `14-config-review-51-access`

## A-30: Interne TLS-Zertifikate über eigene CA anstatt ACME DNS-01 verteilen
- **Warum verworfen:** Erfordert manuelle Installation von Root-Zertifikaten auf allen Mobilgeräten und Smart-TVs; Nutzer lehnte dies explizit ab.
- **Quelle:** `14-config-review-51-access`

## A-32: Nixmap als vollständigen Ersatz für NixOS-Modulhandbuch und Flake-Dokumentation betrachten
- **Warum verworfen:** Nixmap deckt primär elementare Sprachregeln und AST-Muster ab; Modulspezifika wie mkOption-Typen, submodule-Merge und Flake-Outputs müssen separat geprüft werden.
- **Quelle:** `15-nixmap-ast-audit`

## A-33: Schwere Nix-Builds und QEMU-VM-Tests interaktiv im Vordergrund mit hohem Timeout blockierend ausführen
- **Warum verworfen:** Blockiert Agenten-Sessions für 10–20 Minuten pro Lauf und führt zu Timeout-Abbrüchen; Hintergrund-Tasks oder no-build Checks sind vorzuziehen.
- **Quelle:** `16-agent-error-taxonomy`

## A-34: Vollständigen QEMU-VM-Boot bei jedem interaktiven Edit-Schritt erzwingen
- **Warum verworfen:** Blockiert die Agenten-Ausführung für bis zu 20 Minuten und verbraucht massiv CPU/Token ohne Mehrwert bei reinen Doku- oder Optionsänderungen.
- **Quelle:** `18-flake-architecture-ci`

## A-35: Nixarr-Muster mit sops-nix und Network Namespaces für mediNix übernehmen
- **Warum verworfen:** Verletzt die Kerninvariante Zero-Container und Banned Technologies (sops-nix verboten, Namespaces stören UDS).
- **Quelle:** `19-community-flakes-benchmark`

## A-36: Agenten-Wissen rein aus dem Modellgedächtnis ohne statische Optionen-Validierung nutzen
- **Warum verworfen:** Führt bei sich schnell ändernden nixpkgs-Optionen zwangsläufig zu Halluzinationen und Fehlbuilds.
- **Quelle:** `20-machine-readable-systemd-nixos`

## A-37: Gatus-Monitoring-Endpunkte manuell und hardcodiert in 582-gatus.nix pflegen
- **Warum verworfen:** Führt zu sofortiger Dokumentations- und Monitoring-Drift, wenn Dienste umbenannt oder deaktiviert werden.
- **Quelle:** `21-observability-automation`

## A-38: 509-guardrails.nix als zusätzliche Assertion-Datei anlegen
- **Warum verworfen:** Redundant zu 591-cross-domain.nix; fragmentiert die Guardrail-Logik.
- **Quelle:** `26-guardrail-591`

## A-39: caddy-tarpit für Web-Scans einsetzen ('Wer scannt, fliegt raus')
- **Warum verworfen:** Tarpit bindet Kernel-Sockets und Webserver-Ressourcen für bösartige Scans; Angreifer werden stattdessen sofort via CrowdSec + nftables kernel-nah auf Blocklist gesetzt.
- **Quelle:** `27-caddy-plugin-replacements`

## A-40: caddy-defender für verzögerte Bot-Responses nutzen
- **Warum verworfen:** Verzögerte Responses binden Ressourcen. Klare 404-Codes triggern CrowdSec schneller und deterministischer.
- **Quelle:** `27-caddy-plugin-replacements`

## A-41: cerberus Caddy-Plugin zur Ratenbegrenzung kompilieren
- **Warum verworfen:** Caddy-Plugin cerberus ist veraltet/unmaintained; nftables und CrowdSec auf Kernel-Ebene bieten robusteren Schutz ohne Caddy-Custom-Build-Risiken.
- **Quelle:** `27-caddy-plugin-replacements`

## A-42: Verbot eines Trust-Anchors vor verifiziertem Ersatz im Feld
- **Warum verworfen:** Ein etabliertes Secret-Verfahren darf niemals pauschal verboten werden, solange der Nachfolger (z. B. TPM-Unseal) auf der Zielhardware nicht verifiziert läuft.
- **Quelle:** `archive/sops-nix`

## A-43: Gemeinsames Secret-Verzeichnis (`/run/secrets`) für alle Dienste
- **Warum verworfen:** Ein Sammelverzeichnis mit Gruppenberechtigung hebelt Least Privilege aus; Secrets gehören isoliert per-Unit (`$CREDENTIALS_DIRECTORY` 0400).
- **Quelle:** `archive/sops-nix`

## A-44: Unverschlüsselter SSH-Host-Key auf Platte als Trust-Anchor
- **Warum verworfen:** Wer die Festplatte liest, hat alle Host-Secrets; ein Secret-System muss Hardware-Bindung oder Passphrase erzwingen.
- **Quelle:** `archive/sops-nix`

## A-45: Auto-Generierung von Trust-Anchors (`generateKey = true`) auf dem Ziel
- **Warum verworfen:** Trust-Anchors müssen fail-loud reagieren; stilles Neuerzeugen maskiert Konfigurations- und Bereitstellungsfehler.
- **Quelle:** `archive/sops-nix`

## A-46: Installationsmethode als Doktrin vorschreiben ohne Verlust-Rechnung
- **Warum verworfen:** „Native-First für HA" verschweigt den totalen Verlust des Add-on- und Supervisor-Ökosystems; Architektur erfordert vollständige Trade-off-Bilanzen.
- **Quelle:** `archive/home-assistant`

## A-47: Link-Sammlungen / Awesome-Lists als angebliche Architektur-Vorlagen ins Git-Archiv
- **Warum verworfen:** Ungeprüfte URL-Listen verrotten in Monaten und bieten null Architekturentscheidung; verstopfen das Repo ohne Mehrwert.
- **Quelle:** `archive/home-assistant`

## A-48: Mehrere Lookup-Pfade / Aliase als Kompatibilitätsstrategie
- **Warum verworfen:** Drei Namen für einen Dienst bedeuten drei Fehlerquellen; genau ein kanonischer Name im SSoT, Aliase nur generiert.
- **Quelle:** `archive/mdns-avahi`

## A-49: Leere Stub-Dateien mit `status: active` versehen
- **Warum verworfen:** Statusfelder auf leeren Dateien oder TODO-Platzhaltern entwerten die maschinenlesbare Governance des gesamten Repos.
- **Quelle:** `archive/stubs`

## A-50: SSH-Rettungsfenster imperativ per `sed` auf `/etc/ssh/sshd_config`
- **Warum verworfen:** Die Datei ist in NixOS generiert; der `sed` greift in einen vom Modul erzeugten Pfad, wird beim nächsten `switch` überschrieben und ist nicht deklarativ prüfbar. `sleep 300` in einer Unit ist kein Zeitfenster, sondern ein Blindflug — bricht der Lauf ab, bleibt Passwort-Auth aktiv (Fail-Open).
- **Quelle:** `legacy/mynixos-v4/00-core/ssh-rescue.nix`

## A-51: Locale/Zeitzone beim Boot per Geo-IP ermitteln
- **Warum verworfen:** Netzabhängigkeit im Boot-Pfad, unverschlüsselte Fremdabfrage, nicht deterministisch. Ein reproduzierbarer Build darf sein Verhalten nicht von einem Drittanbieter-Endpunkt abhängig machen.
- **Quelle:** `legacy/mynixos-v4/00-core/auto-locale.nix`

## A-52: EFI-Booteinträge per `activationScript` löschen
- **Warum verworfen:** Greift fremden NVRAM an (Windows, zweite Distribution, Recovery-Stick). Die Auswahl erfolgt per Textsuche über `efibootmgr`-Ausgaben, ist nicht idempotent und hat keinen Rollback. Asymmetrisch: Erfolg = „Menü aufgeräumt", Fehler = „Booteintrag weg".
- **Quelle:** `legacy/mynixos-v4/00-core/system-stability.nix`

## A-53: `journald` volatile + unbegrenztes Rate-Limit
- **Warum verworfen:** Ein Log-Sturm schreibt bis `SystemMaxUse` voll und verdrängt die Vorfallspur; die Aufbewahrungsdauer wird eine Funktion der Angriffsintensität. Messwerte und Gegenargument in `50-foundation/500-host-baseline.nix:130-150`.
- **Quelle:** `legacy/mynixos-v4/00-core/logging.nix`

## A-54: „Binary-Only" per `mkForce 0` plus Assertion auf den erzwungenen Wert
- **Warum verworfen:** Die Assertion prüft, was `mkForce` selbst gesetzt hat — tautologisch, kann nie fehlschlagen, ist kein Gate. Zusätzlich verbietet `max-jobs = 0` lokale Builds eigener Module.
- **Quelle:** `legacy/mynixos-v4/90-policy/binary-only.nix`

## A-55: Dateisysteme über nicht existierende Modulnamen blacklisten
- **Warum verworfen:** `ext2`/`ext3` werden vom `ext4`-Modul bedient, NTFS heißt `ntfs3`. Der Guard wirkt nur scheinbar. Modulname ≠ Dateisystemname.
- **Quelle:** `legacy/mynixos-v4/90-policy/no-legacy.nix`

## A-56: MQTT mit `allow_anonymous = true` und Voll-ACL auf Loopback
- **Warum verworfen:** Loopback ist keine Vertrauensgrenze; jeder lokale Prozess darf lesen und schreiben. `pattern readwrite #` erlaubt zusätzlich alle Topics inklusive `$SYS`.
- **Quelle:** `legacy/mynixos-v4/20-infrastructure/service-app-zigbee-stack.nix`

## A-57: Verschlüsselungsschlüssel als Literal im Modul
- **Warum verworfen:** Das Secret steht im Git, in jeder Generation, in jedem Store-Pfad und in jedem Backup; Rotation erfordert einen Commit. Richtig: `LoadCredentialEncrypted` (ADR-52).
- **Quelle:** `legacy/mynixos-v4/30-automation/service-app-n8n.nix`

## A-58: Sicherheitsentscheidung als `warnings` statt Assertion
- **Warum verworfen:** Eine Warnung im Build-Log blockiert nichts und wird übersehen. Ein Gate mit Aus-Schalter ist kein Gate (ADR-50).
- **Quelle:** `legacy/mynixos-v4/10-gateway/pocket-id.nix`

## A-59: Derselbe Sysctl mit `mkForce` in zwei Modulen
- **Warum verworfen:** Bei `mkForce` gewinnt der letzte Import — unsichtbare Reihenfolge. Zusätzlich widersprechen sich die Werte fachlich (swappiness 180 nur mit zram, 10 nur ohne).
- **Quelle:** `legacy/mynixos-v4/00-core/zram-swap.nix` ∩ `kernel-slim.nix`

## A-60: Zweiter DNS-Resolver parallel zu Blocky
- **Warum verworfen:** Zwei Wahrheiten für dieselbe Zone; Split-DNS-Rewrites und Filterlisten driften. Redundanz ohne Redundanzgewinn, weil beide auf demselben Host liegen (ADR-51).
- **Quelle:** `legacy/mynixos-v4/10-gateway/adguardhome.nix`

## A-61: Laufzeit-JSON-Overlay über deklarativer Config
- **Warum verworfen:** Zwei Konfigurationsquellen; die Wahrheit steht teils im Git, teils in `/var/lib/…/user-config.json`. Drift ist unsichtbar, `nixos-rebuild` kann sie nicht zurücksetzen.
- **Quelle:** `legacy/mynixos-v4/00-core/config-merger.nix`

## A-62: Cloudflare Tunnel als zweiter Ingress-Weg neben Caddy
- **Warum verworfen:** Zwei Eintrittstore für dieselbe Zone: Auth-Gate, Rate-Limits und Logging gelten pro Pfad unterschiedlich. mediNix hat eine WAN-Tür (511) plus ACME DNS-01 (514).
- **Quelle:** `legacy/mynixos-v4/10-gateway/cloudflared-tunnel.nix`

## A-63: Option benutzt, aber nie deklariert
- **Warum verworfen:** Der Fehler zeigt sich erst beim Aktivieren des Moduls — im schlechtesten Moment. Vier Aufrufstellen, eine Deklaration unter anderem Namen: fehlender Vertrag zwischen Fabrik und Persistenz-Modul.
- **Quelle:** `legacy/mynixos-v5/modules/40-media/*` vs. `core/impermanence.nix:44`

## A-64: Zwei parallele Modulbäume im selben Auto-Import
- **Warum verworfen:** `recursiveImportDir` importiert `apps/` und `40-media/` gemeinsam; derselbe Dienst wird zweimal definiert, Merge-Reihenfolge unsichtbar, kein Eigentümer. Gatus doppelt, Storage-Mover dreifach.
- **Quelle:** `legacy/mynixos-v5/modules/default.nix:22`

## A-65: `lockKernelModules` + nachladbare Module, mit ungenutztem Schalter
- **Warum verworfen:** Blockiert `modprobe` zur Laufzeit (u. a. `wireguard`) und bricht Funktionen, die das Repo selbst deklariert. `lockdownMode` wird von keinem Modul gelesen — Option ohne Leser.
- **Quelle:** `legacy/mynixos-v5/modules/core/kernel-hardening.nix:162,186`

## A-66: Fabrik-Defaults, die jede Dienst-Härtung überschreiben
- **Warum verworfen:** `UMask 0077` erzeugt 600er-Dateien, die die Mediengruppe nicht lesen kann; globales `MemoryMax` killt .NET-Dienste mitten im Import (vgl. `memory-policy.nix`); `PrivateUsers` bricht setuid-Helfer.
- **Quelle:** `legacy/mynixos-v5/modules/core/lib-helpers.nix:73,110,129-130`

## A-67: Mitigationen pauschal per Boot-Parameter
- **Warum verworfen:** `nosmt` ohne SMT-CPU wirkungslos; `ibt=off` schaltet eine Mitigation mit `# TODO` ab; `pti=on` erzwingt Performance-Verlust ohne Bedrohungslage.
- **Quelle:** `legacy/mynixos-v5/modules/core/kernel-hardening.nix:167,170`

## A-68: `vm.mmap_rnd_bits = 32`
- **Warum verworfen:** Default 28; 32 erzeugt sporadische Abbrüche in JIT-Compilern und Emulatoren ohne erkennbare Ursache.
- **Quelle:** `legacy/mynixos-v5/modules/core/kernel-hardening.nix:153`

## A-69: `kernel.unprivileged_userns_clone = 0`
- **Warum verworfen:** Debian-Patch-Sysctl; im nixpkgs-Kernel ohne Wirkung. Das Repo glaubt an eine Sperre, die nicht existiert. Richtig: `user.max_user_namespaces`.
- **Quelle:** `legacy/mynixos-v5/modules/core/kernel-hardening.nix:138`

## A-70: Laptop-Powermanagement auf Headless-Server
- **Warum verworfen:** TLP ist für Akku-Geräte; `intel_pstate=passive` nimmt dem Kernel die Kontrolle. Der Spindown-Timer gehört zur Storage-Doktrin, nicht ins CPU-Profil.
- **Quelle:** `legacy/mynixos-v5/hardware/q958/hardware-profile.nix:50,79-93`

## A-71: `boot.kernelPackages` doppelt definiert
- **Warum verworfen:** Der nicht-`mkDefault`-Wert gewinnt still; „latest" ist wirkungslos, sichtbar ist nur die Absicht.
- **Quelle:** `legacy/mynixos-v5/modules/core/kernel-hardening.nix:45` vs. `hardware-profile.nix:52`

## A-72: Veraltete Paket-Aliase weiterverwenden
- **Warum verworfen:** `vaapiIntel` zeigt auf `intel-media-driver`; zwei Namen erzeugen den Eindruck zweier Treiber und erschweren die Migration.
- **Quelle:** `legacy/mynixos-v5/profiles/media-beast.nix:24`

## A-73: Tote Schalter und tote Verweise als Governance-Attrappe
- **Warum verworfen:** `onboardingComplete` wird nie gelesen; die README verlinkt ein nicht existierendes `docs/ANTIPATTERN.md`. Beides erzeugt die Annahme, es gäbe eine Regel.
- **Quelle:** `legacy/mynixos-v5/configuration.nix:73`, `README.md:9`

## A-74: Governance per Ausnahme-Namensliste
- **Warum verworfen:** Eine Umbenennung macht einen Dienst still zum Verstoß (oder erbt eine alte Ausnahme). Ein Gate, das sich nicht selbst pflegt, verrottet. Richtig: Ausnahme als Option am Dienst.
- **Quelle:** `legacy/mynixos-v5/modules/core/storage-policy.nix:10-19`

## A-75: Sicherheit an einen Modusschalter mit offenem Default hängen
- **Warum verworfen:** Der gefährliche Zustand (`PermitRootLogin yes`, Passwort-Auth, Port 22) ist der Default; ein vergessener Schalter liefert Root-Login. Umkehrung von Fail-Closed (ADR-50).
- **Quelle:** `legacy/nix-hermes/Nix Files/modules/00-core.nix:49-53`, `20-security.nix:234-244`

## A-76: Neues ADR reaktiviert ein verbotenes Muster ohne `supersedes`
- **Warum verworfen:** `ADR-24` führt den Modusschalter ein, `Guides/ANTIPATTERN-bastelmodus.md` verbietet ihn als `CVE-NIXH-001`. Beide bleiben stehen, keines verweist auf das andere — der Agent liest, was er zuerst findet.
- **Quelle:** `legacy/nix-hermes/ADR/ADR-24-system-mode-switch.md` vs. `Guides/ANTIPATTERN-bastelmodus.md`

## A-77: Zwei Ban-Mechanismen gleichzeitig
- **Warum verworfen:** fail2ban und crowdsec-firewall-bouncer schreiben in dieselbe INPUT-Kette: doppelte Bans, zwei Wahrheiten über „wer ist gesperrt", Aufhebung nur halb wirksam. Genau ein Edge-Bouncer (ADR-51).
- **Quelle:** `legacy/nix-hermes/Nix Files/modules/20-security.nix:308-370` + `40-observability.nix:488-544`

## A-78: Doku beschreibt eine verbotene Technologie als Normalzustand
- **Warum verworfen:** „Docker Appdata Share" in einem Docker-freien Repo. Wer dem Guide folgt, baut Pfade nach, die im Code nicht existieren — eine Anleitung zum Rückfall.
- **Quelle:** `legacy/nix-hermes/Guides/GUIDE-appdata-cache-separation.md:14`

## A-79: Host-Identität im Default raten
- **Warum verworfen:** `lanIP = "192.168.1.100"`, `ramGB = 32` als Default erzeugen bei jeder Neuinstallation eine stille Fehlkonfiguration. Host-Werte gehören in eine Pflichtoption mit `throw`, nicht in einen Default.
- **Quelle:** `legacy/nix-hermes/Nix Files/modules/00-core.nix:72-75`

## A-80: `nixos-unstable` ohne Pin bei `stateVersion` von vor zwei Jahren
- **Warum verworfen:** Kein reproduzierbarer Bezugspunkt; Upgrades werden zur Lotterie, `stateVersion`-Migrationen bleiben liegen.
- **Quelle:** `legacy/nix-hermes/Nix Files/flake.nix:5`, `hosts/q958/configuration.nix:156`

## A-81: Fremd-Flake als Root-NixOS-Modul
- **Warum verworfen:** Ein externes Modul erhält volle Rechte (User, Services, Kernel-Optionen) ohne Audit-Pfad und ohne Pin-Kommentar. Lieferkette = Root.
- **Quelle:** `legacy/nix-hermes/Nix Files/flake.nix:17-20,41`

## A-82: GC-Optionen, die den GC aufheben
- **Warum verworfen:** `keep-outputs` + `keep-derivations` bei `--delete-older-than 7d`: Generations verschwinden, Store-Objekte bleiben für immer. Der Store wächst monoton, während das Log „7 Tage" behauptet.
- **Quelle:** `legacy/nix-hermes/Nix Files/modules/00-core.nix:175-177,205-210`

## A-83: `mkForce` auf globale Firmware-Schalter
- **Warum verworfen:** Verhindert host-seitige Ergänzung (Firmware für nachgerüstete Karte) und macht die Absicht „nur i915" unsichtbar. Gleiche Klasse wie `A-59`.
- **Quelle:** `legacy/nix-hermes/Nix Files/modules/00-core.nix:151-154`

## A-84: Migrierte Dokumentation ohne Migrationsprüfung
- **Warum verworfen:** Drei parallele „Verfassungen" (`GEMINI.md`, `Guides/Gemini.md`, `ADR/Gemini.md`) bedeuten keine; ein „Gap Analysis"-Report, der nur Dateinamen zählt, erzeugt den Anschein von Governance. Gleiche Klasse wie `A-49`/`A-73`.
- **Quelle:** `legacy/nix-hermes/GEMINI.md`, `Guides/Gemini.md`, `ADR/Gemini.md`, `repo_gap_analysis.md`



## A-85: Beim Dokumentieren eines Leaks das Secret erneut veröffentlichen
- **Warum verworfen:** Der Befund zitiert den Schlüssel im Klartext und wird damit zur zweiten Kopie des Fehlers — in Vault, Backup, Chat-Kontext und jeder Volltextsuche. Nenne Stelle (`datei:zeile`) und Klasse, nie den Wert. Rotation ist Pflicht.
- **Quelle:** `legacy/mynixos-knowledge-base/learnings/n8n-security-hardening.md`

## A-86: Wissensbasis beschreibt eine Architektur, die nie gebaut wurde
- **Warum verworfen:** ZFS (`zfs_arc_max`, `zfs snapshot` vor dem Mover) existiert in keinem der vier Repos; gebaut wurde ext4/mergerfs/LVM. Doku braucht denselben `status`-Pflegezwang wie Code.
- **Quelle:** `legacy/mynixos-knowledge-base/adr/storage-tiering-strategy.md:4,66-73`

## A-87: Toter Pfadverweis als Wissensquelle
- **Warum verworfen:** `INDEX.md:40` verweist auf `Nix OS resteküche/patterns/`, das nicht existiert. Ein Agent folgt der Anweisung, findet nichts und erfindet. Gleiche Klasse wie `A-73`.
- **Quelle:** `mediNix-core/docs/INDEX.md:40`

## A-88: Vier parallele Provenienz-Register
- **Warum verworfen:** Dieselbe Quelle steht mehrfach mit unterschiedlichem Datum; niemand kann sagen, welches gilt. Ein Register ist nur dann eine Quelle, wenn es genau eines ist.
- **Quelle:** `legacy/mynixos-knowledge-base/`

## A-89: Credential-Deadlock — Backup-Schlüssel liegt auf dem gesicherten Blech
- **Warum verworfen:** `LoadCredentialEncrypted=` ist die richtige Wahl für Betriebsgeheimnisse, aber keine Aufbewahrung für ein Disaster-Recovery-Secret. Der Blob ist an `/var/lib/systemd/credential.secret` und die TPM2-Hierarchie des Hosts gebunden; beides verschwindet mit der NVMe oder einem TPM-Reset. Das Backup bleibt formal intakt und ist praktisch unlesbar. Regel: das Restic-Passwort existiert **vor** dem ersten Lauf außerhalb des Hosts (Passwort-Manager + Offline-Kopie) und wird von einem fremden Rechner gegen das Offsite-Repo geprobt. Gleiche Klasse wie `A-08`/`A-26`, andere Schadensrichtung.
- **Quelle:** `legacy/mynixos-v5/docs/reference/RISKS.md:7-11` (`[C-03] SOPS-Deadlock bei Totalausfall von Tier A`)

## A-90: Socket-aktivierter SSH
- **Warum verworfen:** Ein Headless-Server braucht den laufenden Daemon als Messpunkt. Ohne offenen Port ist ein Netzwerk- oder Firewall-Fehler nicht mehr am lauschenden Socket zu erkennen, und `systemctl status` zeigt je nach Verbindung „inactive". v5 hat die eigene ADR-011 (Socket-Activation als Default) ausdrücklich zurückgenommen und SSH davon ausgenommen — die Lehre ist allgemeiner als der Anlass. Ersatz: `services.openssh.startWhenNeeded = false` (Default) plus die Host-Hygiene-Assertion in `50-foundation/500-host-baseline.nix:42-56`.
- **Quelle:** `legacy/mynixos-v5/docs/adr/ADR-012-Socket-Activation-Selection.md:16-29`

## A-91: Fremdsprachige Monitoring-/Agent-Tools statt des vorhandenen Stacks
- **Warum verworfen:** `speedtest-tracker` (PHP/Laravel) und `agent-zero` (Python) lösen Aufgaben, für die `Gatus` (Go, bereits im Stack) und native CLI-Aufrufe genügen. Zwei zusätzliche Laufzeitbäume bedeuten zwei Update-Stränge, zwei CVE-Flächen und zwei Speicherprofile — und sie widersprechen der Eject-Logik, die v5 selbst aufgeschrieben hat. Ergänzt in `50-foundation/BANNED_TECHNOLOGIES.md` §1.
- **Quelle:** `legacy/mynixos-v5/docs/adr/ADR-003-Ejected-Services.md:28-29`

## A-92: Ein gemeinsames `netns` für alle Media-Dienste
- **Warum verworfen:** `media-ns` macht aus acht Diensten eine Netzgrenze. Was ein Dienst darin erreicht, erreicht jeder; der VPN-Kill-Switch lässt sich nicht mehr pro Unit beweisen, weil die Interface-Assertion (`["lo" "wg0"]`) gegen einen gemeinsamen Namespace prüft, in dem alle Interfaces aller Dienste liegen. mediNix trennt stattdessen nach UID + `fwmark` und prüft die Interface-Liste pro Unit (`53-ingestion/539-sabnzbd.nix:181-197`). Gleiche Klasse wie `A-30` (Isolation durch Namen statt durch Rechte).
- **Quelle:** `legacy/mynixos-v5/modules/services/media-network.nix:20`, `modules/apps/service-media-jellyfin.nix:74`

## A-93: Schreibzugriff auf die Medienbibliothek für Wiedergabe-Dienste
- **Warum verworfen:** v5 gab Audiobookshelf `ReadWritePaths` auf `audiobookDir` und `podcastDir` (`service-app-audiobookshelf.nix:114-118`) — eine Bibliothek, die nur gelesen wird, ist damit beschreibbar. Das unterläuft die Tier-C-Grenze, erlaubt Tresor-verschlüsselnde Schreibzugriffe und macht „Backup der Bibliothek" zur Frage statt zur Gewissheit. mediNix hängt die Bibliothek als `BindReadOnlyPaths` an und prüft das per Assertion in `551`/`552`/`553`.
- **Quelle:** `legacy/mynixos-v5/modules/apps/service-app-audiobookshelf.nix:114-118`

## A-94: Dienst-Kopplung an fremde `.enable`-Flags
- **Warum verworfen:** `seerr` lief in v5 nur, wenn `radarr.enable` gesetzt war (`service-media-seerr.nix:41`), `readmeabook` nur mit `jellyfin.enable`. Beides sind API-Beziehungen, keine Laufzeitabhängigkeiten: fällt Radarr aus, funktioniert Seerr weiter (nur mit Fehlermeldung). Die Kopplung erzeugt falsche Startbedingungen und stille Ausfälle. Kopplung gehört ausschließlich an echte Abhängigkeiten (`requires`/`after` auf Units), nicht an Optionen fremder Module.
- **Quelle:** `legacy/mynixos-v5/modules/apps/service-media-seerr.nix:41`

## A-95: Externe Media-Flakes als Flake-Input
- **Warum verworfen:** Ein Media-Flake (`nixarr`, `nixflix`) liefert fertige *arr-Stacks als Input. Damit importiert man eine zweite `nixpkgs`-Instanz, eine fremde Modulstruktur und fremde Pfad-/UID-Konventionen in ein Repo, dessen Vertrag genau das Gegenteil ist (ADR-0000, Port=UID=Verzeichnis). Jeder Input-Bump ist ein Architekturwechsel; ein CVE im doppelt gepinnten Paketbaum hat zwei Wahrheiten. Ersatz: native Module + eigener Provisioner (`packages/arr-provision`, `53-ingestion/538-provisioning.nix`). Gleiche Klasse wie `A-02` (Ansible) und `A-27` (Blind-Import).
- **Quelle:** `legacy/nix-grok/docs/guides/ANTIPATTERNS.md:44-47`

## A-96: Auth-Bypass per User-Agent/`X-Emby-Authorization`
- **Warum verworfen:** Ein Regex auf einen Client-Header prüft eine Behauptung des Clients, nicht eine Identität. Jeder Angreifer setzt den Header. Wer zusätzlich zum echten Gate (Caddy `forward_auth` → Pocket-ID) einen zweiten Weg öffnet, hat am Ende nur noch den ungetesteten Weg. Für Jellyfin gilt: Auth entweder im SSO-Plugin (551 `sso.enable`) oder gar nicht — nie als Header-Filter.
- **Quelle:** `legacy/nix-grok/docs/guides/ANTIPATTERNS.md:78-81`

## A-97: Logs auf tmpfs ohne Journal-Persistenz
- **Warum verworfen:** Impermanence ist reizvoll (frischer Root bei jedem Boot), aber `/var/log/journal` im tmpfs löscht die Ursache jedes Reboots mit dem Reboot. mediNix setzt bereits `Storage=persistent`, `SystemMaxUse=500M`, `MaxRetentionSec=2week` (`50-foundation/500-host-baseline.nix`); wer je einen tmpfs-Root einführt, muss `/var/log/journal` auf das persistente Tier binden und die Retention dort begrenzen. Kein Widerspruch zu `A-11` — dort ging es um Namensauflösung.
- **Quelle:** `legacy/nix-grok/docs/guides/ANTIPATTERNS.md:68-71`

## A-98: Secure Boot über Lanzaboote im Homelab
- **Warum verworfen:** Lanzaboote signiert den Bootloader mit eigenem Schlüssel. Ein UEFI-Firmware-Update oder eine fehlerhafte Schlüsselrotation sperrt den Host aus, und Recovery ist ohne physischen Zugang nicht möglich — genau der Aussperrfall, den man mit TPM2-LUKS gerade vermeiden will. Der Sicherheitsgewinn gegenüber verschlüsselter Platte ist gering (wer am Gerät sitzt, sieht den entsperrten Zustand). Bewusst **verworfen**, nicht verboten: als Entscheidung dokumentiert, damit sie nicht alle zwei Jahre neu diskutiert wird.
- **Quelle:** `legacy/nix-grok/docs/guides/ANTIPATTERNS.md:114-118`

## A-99: mTLS für Admin-Interfaces
- **Warum verworfen:** Client-Zertifikate im Browser sind eine zweite PKI mit eigener Ausstellung, Verteilung, Revocation und Ablaufüberwachung. Läuft ein Zertifikat ab, ist der Admin ausgesperrt — der Fehlerfall ist teurer als der Angriff, den er verhindert. Admin-Zugang läuft über SSH-Tunnel/VPN (und die Weboberflächen über Pocket-ID); `Caddy private_admin`-Snippet für LAN-only-Vhosts genügt.
- **Quelle:** `legacy/nix-grok/docs/guides/ANTIPATTERNS.md:126-130`

## A-100: Import-From-Derivation im Modulcode
- **Warum verworfen:** `builtins.readFile (pkgs.something + "/datei")` baut eine Derivation, während Nix evaluiert. Damit werden `nix eval`, `nix flake check`, `nixos-rebuild dry-build` und jedes reine Prüf-Gate zu Build-Jobs — und ein Paket, das auf der CI-Plattform nicht baut, blockiert die Evaluierung des ganzen Hosts. Ersatz: Wert zur Evaluierungszeit in reinem Nix berechnen, oder die Datei explizit per `pkgs.writeText`/`runCommand` in `config` erzeugen. Gleiche Klasse wie `A-27` (Magic statt explizit).
- **Quelle:** `legacy/nix-grok/docs/guides/ANTIPATTERNS.md:120-124`

## A-101: Rescue-SSH auf dem Production-Port
- **Warum verworfen:** Ein zweiter sshd auf demselben Port ist kein Rettungsweg. Ist die Production-Unit defekt (Config, Socket, Key, Firewall-Regel), scheitert der Rescue aus demselben Grund. Ein Rettungsweg muss unabhängige Ressourcen nutzen: eigener Port (Dropbear 2222), eigene Unit, eigene Key-Quelle. Wer keinen zweiten Daemon will, braucht stattdessen einen dokumentierten physischen Plan B (Konsolenzugang) — nicht die Annahme, SSH werde schon gehen.
- **Quelle:** `legacy/nix-grok/docs/guides/ANTIPATTERNS.md:63-66`

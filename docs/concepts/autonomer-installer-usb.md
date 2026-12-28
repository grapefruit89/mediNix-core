---
title: Konzept: Autonomer mediNix-Installer-USB-Stick
status: active
---
# Konzept: Autonomer mediNix-Installer-USB-Stick

Stand: 2026-12-15 · Status: Ist-Analyse + Architekturentwurf (read-only erhoben, keine Umsetzung)
Quelle der Befunde: Lesezugriffe auf `/run/media/moritz/Q958RESCUE/`, `lsblk`, sowie gezielte Repo-Dateien in `/home/moritz/repos/mediNix-core/`.

> Hinweis zur Beleglage: Die geplanten Upstream-Doku-Abrufe (NixOS Manual, `disko`, `nixos-anywhere`) waren in dieser Runde durch die Laufzeit-Scope-Sperre blockiert (`Web-Abrufe sind gesperrt`). Alle Aussagen zu Upstream-Optionen sind daher als **Hypothese / vor Umsetzung per `nix eval` bzw. `--help` zu verifizieren** markiert, nicht als `belegt`.

---

## 1. Ist-Analyse `/run/media/moritz/Q958RESCUE/`

### 1.1 Datenträger und Partitionierung (`lsblk`)

| Gerät | Größe | Dateisystem | Label | Mountpoint |
| :--- | :--- | :--- | :--- | :--- |
| `sda` | 14,3 G | `iso9660` | `Q958RESCUE` | — |
| `sda1` | 1,4 G | `iso9660` | `Q958RESCUE` | `/run/media/moritz/Q958RESCUE` |
| `sda2` | 3 M | `vfat` | `EFIBOOT` | — (nicht eingebunden) |

**Befund:** Der Stick ist ein klassisches NixOS-ISO-Abbild (El-Torito/ISO9660, schreibgeschützt), das 14,3-GB-Gerät ist aber nur mit ca. 1,4 G + 3 M belegt. Es gibt **keine beschreibbare Daten-/Konfigurationspartition**; der Rest des Sticks (~12,9 G) ist unpartitioniert und ungenutzt. Ein nachträgliches Ablegen von `local.nix`, WLAN-Zugängen oder Rollenwahl auf dem Stick ist im Ist-Zustand nicht möglich, ohne das ISO-Layout zu ändern.

### 1.2 Inhalt des ISO9660-Dateisystems

| Pfad | Größe | Typ | Inhalt |
| :--- | :--- | :--- | :--- |
| `/run/media/moritz/Q958RESCUE/boot/efi.img` | 3,1 M | Datei | EFI-Boot-Image (FAT) |
| `/run/media/moritz/Q958RESCUE/boot/memtest.bin` | 165 K | Datei | Memtest86+ |
| `/run/media/moritz/Q958RESCUE/boot/nix/store/1fzwajz2…-linux-6.18.39/bzImage` | — | Kernel | Linux 6.18.39 |
| `/run/media/moritz/Q958RESCUE/boot/nix/store/nny53qf0…-initrd-linux-6.18.39/initrd` | — | Initrd | NixOS-Initrd |
| `/run/media/moritz/Q958RESCUE/EFI/BOOT/BOOTX64.EFI` | 1,1 M | UEFI-Binary | GRUB |
| `/run/media/moritz/Q958RESCUE/EFI/BOOT/refind_x64.efi` | 328 K | UEFI-Binary | rEFInd |
| `/run/media/moritz/Q958RESCUE/EFI/BOOT/grub.cfg` | 15 K | UEFI-Konfig | GRUB-Menü |
| `/run/media/moritz/Q958RESCUE/EFI/nixos-installer-image` | 0 | Marker | Suchmarker für GRUB (`search --file`) |
| `/run/media/moritz/Q958RESCUE/isolinux/` | 2,8 M | Verzeichnis | BIOS-Boot (Syslinux/vesamenu) |
| `/run/media/moritz/Q958RESCUE/isolinux/isolinux.cfg` | — | BIOS-Konfig | DEFAULT `boot`, `TIMEOUT 0` |
| `/run/media/moritz/Q958RESCUE/nix-store.squashfs` | 1,4 G | SquashFS | Vollständiger Nix-Store des Rescue-Systems (nicht entpackt) |
| `/run/media/moritz/Q958RESCUE/version.txt` | 0 | Datei | leer |

### 1.3 Bootloader-Einträge

**Systemkennung in beiden Menüs:** `init=/nix/store/3sp37p76…-nixos-system-q958-rescue-/init` — das ISO ist ein bereits gebautes, projektspezifisches Rescue-System (`q958-rescue`) aus der mediNix-Welt, kein Vanilla-`installation-cd-minimal`.

- **UEFI (`EFI/BOOT/grub.cfg`):**
  - `set timeout=0` — **kein Countdown**, sofortiger Start des Default-Eintrags.
  - Ein primärer `menuentry 'NixOS '` (Rescue-System, Kernel-Parameter: `nohibernate root=fstab loglevel=4 lsm=landlock,yama,bpf`).
  - Submenüs für NixOS-typische Quirks: `Options` (u. a. `copytoram`), `No modesetting` (`nomodeset`), `Debug Console Output` (`debug`), `Disable display-manager` (`systemd.mask=display-manager.service plymouth.enable=0`), vier Framebuffer-Rotationen, `Serial console=ttyS0,115200n8`.
  - Zusätzliche Einträge: `rEFInd`, `Memtest86+`, `Firmware Setup`, `Shutdown`.
  - **Kein Eintrag „Boot Local Disk“ / „Von lokaler Platte starten“** im UEFI-Menü. Bei eingelegtem Stick und UEFI-Boot-Reihenfolge vor interner Platte bootet also immer das Rescue-System; es gibt keinen sicheren Ausweg-Eintrag.
- **BIOS (`isolinux/isolinux.cfg`):**
  - `TIMEOUT 0`, `DEFAULT boot`, kein Menü-Wartezeitfenster.
  - Gleicher Kernel/Initrd/Init wie UEFI; nur ein `Options`-Untermenü mit `copytoram` und `nomodeset`. Keine Rollen-/Installationsauswahl, kein lokaler Boot-Eintrag.

### 1.4 Wiederverwendbar / Nicht wiederverwendbar

**Wiederverwendbar:**
- Das Bauverfahren als NixOS-`isoImage` inkl. Kernel 6.18.39, Initrd, GRUB-UEFI + isolinux/BIOS sowie `copytoram`-Option.
- `EFI/nixos-installer-image`-Marker und die GRUB-Suchlogik.
- Rescue-System selbst als Basis (enthält bereits nixpkgs-Werkzeuge; SquashFS-Größe 1,4 G zeigt den Platzbedarf eines vorgebauten Closures).
- Bei Variante A: die vorhandene Rescue-Konfiguration als Ausgangspunkt für Menü-Erweiterung und Countdown.

**Nicht wiederverwendbar / Lücken:**
- `TIMEOUT 0` + Default = Installer-Kernel: **Anti-Wipe-Gefahr** bei steckendem Stick (kein Timeout, kein lokaler Boot-Default).
- Keine beschreibbare Partition für Host-Parameter (`MEDINIX_CFG`) — jede IP/SSID-Änderung erzwingt Neu-Build + Neu-Flashen.
- Keine Rollen-/Host-Auswahl (`player` vs. `server`) im Bootmenü; das System ist fest auf `q958-rescue` zugeschnitten.
- Keine `disko`-Layouts, keine LUKS-Passphrasen-/Zielplatten-Abfrage, keine WLAN-Bootstrap-Datei.
- Kein Changelog/Versionskennung (`version.txt` leer).
- Nur 1,4 G von 14,3 G genutzt; ISO9660 ist read-only.

---

## 2. Machbarkeit & 3 Architektur-Varianten

Leitplanken aus dem Repo: `5-medinix-core/50-foundation/BANNED_TECHNOLOGIES.md` verbietet Docker/Podman/LXC, `sops-nix`/`agenix`, `iptables` (Whitelist: native `systemd`/`nftables`/`nixpkgs`, Secrets via `systemd-creds`/`LoadCredentialEncrypted`). Für den Installer heißt das: **keine Container-, keine sops/agenix-basierten Installer-Hacks**, sondern NixOS-Bordmittel (`installation-cd-minimal`/`isoImage`) + `disko` + `nixos-install` bzw. `nixos-anywhere`.

### Variante A — Custom NixOS-Installer-ISO als Flake-Output

**Idee:** Eigener Flake-Output (z. B. `nixosConfigurations.installer-iso` bzw. `packages.x86_64-linux.installer-iso`) auf Basis `installation-cd-minimal` (bzw. der vorhandenen Rescue-Konfiguration), gebaut mit `system.build.isoImage`. GRUB-/isolinux-Menü mit expliziten Einträgen:

| Menüeintrag | Kernel-Parameter / Wirkung |
| :--- | :--- |
| `Boot Local Disk (Default)` | First-boot-Eintrag mit Timeout (z. B. 10 s): GRUB `exit`/`chainloader` auf EFI-Fallback bzw. `BootNext`; bei BIOS `chain.c32`/lokale Platte. |
| `Install mediNix PLAYER` | `inst.role=player` → startet Skript/TUI mit festem Player-Layout (Single-Disk/eMMC, ext4, optional LUKS). |
| `Install mediNix SERVER` | `inst.role=server` → Q958-Layout: LUKS-Passphrase-Abfrage, OS-SSD getrennt von Daten-HDDs. |
| `Rescue Shell + SSH` | Bestehendes Rescue-System + `sshd` nur mit hinterlegtem Public Key. |

**Ablauf:** Boot-Eintrag setzt `inst.role` → Installer-System (NixOS) startet → `disko` wendet das Rollen-Layout an (Geräteauswahl + Bestätigung) → `nixos-install --flake …#<host>` installiert. Optional Offline-Closure im SquashFS via `isoImage.storeContents` / `system.extraDependencies`.

- **Vorteile:** Single Source of Truth im Flake (ein `nix build`), echte NixOS-Bordmittel, Menü sichtbar am Zielmonitor, keine Zusatzsoftware, passt direkt zu `medinix.role`.
- **Nachteile:** Neubau + Neu-Flashen für jede Änderung an Hostwerten, es sei denn man ergänzt Variante B; Image-Größe wächst mit vorgebautem Closure; `disko`-Layouts müssen je Rolle gepflegt werden; UEFI+BIOS-Doppelpflege (GRUB + isolinux).
- **Machbarkeit:** hoch (verwandte Konfiguration existiert bereits als `q958-rescue`-ISO). Die genaue `isoImage`-Optionsnamen (`isoImage.storeContents`, `system.extraDependencies`) sind vor Umsetzung per `nix eval` zu prüfen.

### Variante B — Hybrid-Stick (Boot-ISO + RW-Konfigurationspartition `MEDINIX_CFG`)

**Idee:** Stick mit zwei logischen Bereichen: (1) bootbares Installer-ISO (Variante A oder ein ISO-File per GRUB-Loopback) und (2) eine kleine beschreibbare FAT32- oder ext4-Partition mit Label `MEDINIX_CFG`. Darauf liegen **hostspezifische, nicht-geheime** Werte: `local.nix`-Auszug (Hostname, LAN-IP, Interface, Public Keys), WLAN-SSID (PSK separat, siehe Secrets-Gate), Rollen-Voreinstellung, Zielplatten-Präferenz. Der Installer liest `MEDINIX_CFG` beim Boot (`findfs LABEL=MEDINIX_CFG`) und übergibt sie als zusätzlichen Pfad an `nixos-install --flake` / generiert daraus ein temporäres `local.nix`.

**Umsetzungswege (Scout & Vendor First):**
- Bevorzugt: **zwei Partitionen im eigenen Image** (ISO9660 + FAT32 `MEDINIX_CFG`) über ein NixOS-Bordmittel wie `systemd-repart`/`make-disk-image`-Bausteine — kein Ventoy nötig. (Konkrete Bausteine per Doku/`nix eval` prüfen; Upstream-Abruf war gesperrt.)
- Alternativ: Ventoy als Vendor-Tool für Multi-ISO, **aber** Ventoy ist eine zusätzliche Angriffs-/Wartungsfläche und bringt eigene Bootmenüs; der Poka-Yoke-Vorteil eines eigenen GRUB-Menüs ginge teilweise verloren. Daher nur Rückfalloption, nicht Empfehlung.

- **Vorteile:** Ein Stick für alle Hosts; IP/SSID/Public-Key-Änderung ohne Neu-Build; klare Trennung Boot-Medium (read-only) und Konfiguration (RW); passt zu `local.nix`-Muster (`host-examples/*/local.nix.example`).
- **Nachteile:** Zweite Partition + Mount-/Validierungslogik im Installer; Gefahr, dass Secrets versehentlich auf die RW-Partition gelangen (muss durch Gate verhindert werden); Partitionierungsskripte müssen getestet werden; bei FAT32 keine Dateirechte → Public-Key-Dateien nur inhaltsbasiert prüfen.
- **Machbarkeit:** mittel-hoch; hängt davon ab, ob das ISO-Image-Layout ohne externe Tools zweite Partitionen erzeugen kann (sonst ein einmaliger Partitionierungsschritt nach dem Flashen).

### Variante C — Minimaler Auto-SSH-Bootstick + `nixos-anywhere` vom Nobara-PC

**Idee:** Kleiner Bootstick (NixOS `installation-cd-minimal` oder minimales `isoImage`), der beim Booten automatisch `sshd` mit einem fest hinterlegten **Public Key** startet (kein Passwort-Login) und auf dem Zielsystem wartet. Vom Nobara-PC aus wird mit **einem Befehl** `nixos-anywhere --flake .#<host> root@<ziel-ip>` (bzw. per `--target-host`/`--build-on-remote`) das System inkl. `disko`-Layout gepusht. Kein Tippen am Zielmonitor nötig, sofern Netzwerk per DHCP oder per Kernel-Parameter vorkonfiguriert ist.

- **Vorteile:** Kleinster Stick, keine Hostwerte im Image, Rollout vom Arbeitsplatz aus skriptbar, `nixos-anywhere` + `disko` sind genau dafür gedacht; ideal für Q958 (LAN, Server) und S740 (WLAN-Bootstrap muss aber gelöst werden).
- **Nachteile:** benötigt laufendes Netzwerk + SSH-Erreichbarkeit vor dem Rollout (bei WLAN am S740 ohne vorkonfigurierte Verbindung schwierig); Ziel-IP muss bekannt sein (DHCP-Lease/mDNS); kein Offline-Betrieb; für Q958 mit verschlüsselter Platte ist die LUKS-Passphrase-Eingabe bzw. `disko`-Credential-Handling zu klären; setzt Vertrauen in `sshd` im Installer (nur Public Key, temporär) voraus.
- **Machbarkeit:** hoch für Server/verkabelte Hosts, eingeschränkt für reine WLAN-Player ohne Netzwerk-Bootstrap.

### Vergleich (kompakt)

| Kriterium | A (Custom-ISO) | B (Hybrid + `MEDINIX_CFG`) | C (Auto-SSH + `nixos-anywhere`) |
| :--- | :--- | :--- | :--- |
| NixOS-Bordmittel / Vendor First | sehr gut (`isoImage`, `disko`) | sehr gut, ggf. + eigene Partition | sehr gut (`nixos-anywhere`, `disko`) |
| Ohne Tippen am Zielmonitor | teilweise (Menüwahl nötig) | teilweise (Menüwahl) | ja (vom Nobara-PC) |
| Offline-fähig | ja (mit Closure) | ja | nein |
| Hostwerte ändern ohne Neu-Build | nein | **ja** | ja (Flake am PC) |
| Anti-Wipe/Poka-Yoke | direkt im GRUB steuerbar | direkt im GRUB steuerbar | Bootstick hat kein Installationsmenü; Schutz durch Push-Freigabe |
| Aufwand/Wartung | mittel | mittel–hoch | niedrig–mittel |
| Eignung S740 (WLAN) | hoch | hoch | eingeschränkt (Netz nötig) |
| Eignung Q958 (LUKS, HDDs) | hoch | hoch | mittel (LUKS/Netz) |

---

## 3. Harte Sicherheits- & Praxis-Gates (Poka-Yoke)

### 3.1 Anti-Wipe-Schutz

1. **Default-Eintrag = lokale Platte, nicht Installer.** Im UEFI-GRUB zuerst `Boot Local Disk (Default)` mit `set default="0"` und `set timeout=10` (mindestens 10 s). Installer-Einträge nur per expliziter Pfeiltasten-Wahl + Enter. Bei BIOS analog `DEFAULT local` in `isolinux.cfg` mit `TIMEOUT 100` (Zehntelsekunden, vor Umsetzung prüfen).
2. **Lokaler Boot-Eintrag technisch umsetzen:** UEFI: `search --file /EFI/nixos-installer-image` nur für Installer; Default-Eintrag nutzt `exit` bzw. `chainloader` auf den nächsten Boot-Eintrag/`\EFI\BOOT\BOOTX64.EFI` der internen Platte oder Firmware-Boot-Order. BIOS: `chain.c32 hd0`. Voraussetzung: Boot-Reihenfolge des Zielgeräts lässt die interne Platte zu; falls Firmware den Stick immer zuerst bootet, verhindert der Default-Eintrag dennoch den Wipe, weil der Nutzer aktiv in den Installer-Eintrag wechseln muss.
3. **Explizite Ziel-Disk-Anzeige + Bestätigung:** Installer zeigt vor jedem `disko`-Lauf `lsblk -o NAME,SIZE,MODEL,SERIAL,FSTYPE,MOUNTPOINT`, markiert die gewählte Zielplatte rot und verlangt eine bewusste Bestätigung (z. B. Eingabe des Gerätenamens oder Auswahl aus Liste). Kein automatisches „erste Platte“.
4. **Q958-Daten-HDDs schützen:** `disko`-Layout für `server` adressiert ausschließlich die OS-SSD (per Modell/Seriennummer oder Größe + `by-id`), niemals „alle Datenträger“. Daten-HDDs werden nur gemountet, wenn explizit gewählt; vorher Größen-/Modell-Abgleich und Abbruch bei Abweichung. Zusätzlich: Wenn eine Platte bereits ein Dateisystem mit Daten trägt und nicht als Ziel bestätigt ist → harter Abbruch (`throw`/Exit).
5. **Bereits vorhandenes System erkennen:** Wenn auf der Zielplatte ein NixOS-System liegt (z. B. `/etc/NIXOS` oder `nixosGeneration`), zusätzliche Warnung + zweite Bestätigung. Ein Reboot mit steckendem Stick darf ohne Menüwahl nichts verändern — das ist der Kern des Poka-Yoke.

### 3.2 Server vs. Player Besonderheiten

- **Player (S740):**
  - Layout aus `5-medinix-core/host-examples/s740/hardware-configuration.nix.example`: `/` ext4, `/boot` vfat, Swap; Single-Disk/eMMC, `ahci`/`usb_storage`/`sd_mod` im Initrd. Kein LUKS erforderlich (optional; wenn LUKS, dann `cryptroot`-Passphrase beim Boot abfragen oder TPM2-Enrollment nach der Installation).
  - **WLAN-Bootstrap:** S740 hat ggf. kein LAN; Installer braucht entweder `MEDINIX_CFG` mit SSID (PSK via geschütztem Kanal) oder `wpa_supplicant`-Abfrage interaktiv. Für Offline-Installation ohne Netz genügt vorgebautes Closure; Netz nur für Updates/Flake-Fetch nötig.
  - Rollenmodul/-profil: `medinix.role = "player"` (oder Host-Profil `s740`) setzt player-spezifische Dienste/Storage; Installationslayout und Profil müssen konsistent sein.
- **Server (Q958):**
  - Layout aus `5-medinix-core/host-examples/q958/local.nix.example`: `/dev/mapper/cryptroot` (LUKS, `boot.initrd.luks.devices.cryptroot`), `/boot` vfat, `/` ext4; `q958Example.tiering.enable` und echte Disk-IDs werden aus `local.nix`/CFG bezogen.
  - **LUKS-Passphrase:** niemals im ISO; interaktive Eingabe im Installer (bzw. `disko`-Credential-Pfad über geschützte temporäre Datei, die nach `nixos-install` gelöscht wird). TPM2/`systemd-creds`-Enrollment erst nach Erstboot.
  - **OS-SSD vs. Daten-HDDs:** strikt getrennte Variablen im Layout; Daten-HDDs nie Ziel der Formatierung, nur optional als Daten-Mounts mit `nofail`. Tiering-/mergerfs-Pfad nur bei `q958Example.tiering.enable = true`.
  - `medinix.role = "server"` (bzw. `q958`) aktiviert Server-Rollenprofil; Hostwerte aus `local.nix`/CFG.

### 3.3 Secrets-Hygiene

**Darf ins ISO / auf den Stick:**
- Öffentliche Schlüssel (SSH-`authorized_keys`, WireGuard-Public-Keys), Hostnamen, LAN-IPs, Interfaces, DNS/Gateway, Domain/Trusted-CIDRs, GeoIP-Policy, nicht-geheime Rollen-/Modul-Konfiguration („blechfreie“ Rollen-Module: nur Struktur/Policy, keine Secrets).
- Optional WLAN-SSID (nicht der PSK) auf `MEDINIX_CFG`, wenn der Stick als vertrauenswürdig gilt; besser: SSID ohne PSK und PSK interaktiv abfragen.

**NIEMALS ins ISO / ungeschützt auf den Stick:**
- Private SSH-/WireGuard-Schlüssel, LUKS-Passphrasen, Admin-Passwort-Hashes (bzw. nur Platzhalter/`!` wie im Beispiel), WLAN-PSK, Jellyfin-Admin-Credentials (`/var/lib/credstore.encrypted/...`), VPN-Keys (`vpn.privateKeyCredentialPath`).

**Lösungen (Skizze, konform zur Banned-Liste — kein sops/agenix):**
- Secrets nur interaktiv beim Installieren abfragen und verschlüsselt auf dem Ziel ablegen (`systemd-creds encrypt` / `LoadCredentialEncrypted`, TPM2-Sealing nach Erstboot).
- Public-Key-basierter temporärer SSH-Zugang im Rescue-Modus; nach Installation `sshd`-Zugang über Host-Konfiguration erneuern.
- `MEDINIX_CFG` nur für nicht-geheime Werte; falls doch ein Geheimnis nötig ist, dieses per separatem Kanal (z. B. manuelle Eingabe oder `systemd-creds`-Blob, der erst auf dem Ziel entschlüsselt wird) zuführen. Stick nie als Secret-Speicher verwenden.
- Rechte auf `MEDINIX_CFG`-Inhalten validieren (Public Keys erkennen, private Key-Marker `BEGIN OPENSSH PRIVATE KEY` / `BEGIN PRIVATE KEY` ablehnen).

### 3.4 Offline-Autonomie vs. Netzwerk-Install

- **Platzbedarf:** Das vorhandene ISO belegt 1,4 G (SquashFS) für das Rescue-System; mit vorgebautem Installations- und Ziel-Closure (System + `disko` + nixpkgs-Pakete) ist realistisch mit mehreren GB zu rechnen. Der Stick hat 14,3 G, davon ~12,9 G frei — Platz ist grundsätzlich vorhanden, muss aber gemessen werden (Closure-Größe per `nix path-info -Sh` vor dem Bau).
- **Mechanik:** `isoImage.storeContents` (Liste von Store-Pfaden) bzw. `system.extraDependencies` nehmen vorgebaute Pfade ins ISO/SquashFS auf, sodass `nixos-install --flake` nicht ins Netz muss, sofern Flake-Quelle und alle Inputs lokal/gepinnt vorliegen. Das Flake selbst muss mit auf den Stick (oder als Store-Pfad eingebettet) und ohne `--refresh`/Netz-Zugriff auswertbar sein.
- **Machbarkeit:** Offline-Installation ist machbar, aber der Closure muss regelmäßig neu gebaut und die Stick-Größe überwacht werden. Für `server` mit LUKS/Daten-HDDs und `player` mit WLAN-Netzwerk braucht man zusätzlich entweder Offline-Closure oder Netzwerkzugang. Empfehlung: **Netzwerk-Install als Standard** (Flake vom Repo/PC per `nixos-anywhere` oder `nixos-install` mit lokalem Flake), **Offline-Closure als Optional-Build** für Notfall/kein-Netz.

---

## 4. Konkrete Empfehlung & Passung zu Phase 1 (`medinix.role = "player" | "server"`)

**Empfehlung: Kombination A + B als primärer Weg, C als ergänzender Push-Kanal für den Server/verkabelte Hosts.**

- **Variante A (Custom-ISO) als Basis:** Ein Flake-Output erzeugt das Installer-ISO mit GRUB-Menü (Default lokale Platte + 10 s Countdown, `Install mediNix PLAYER`, `Install mediNix SERVER`, `Rescue Shell + SSH`). Das Menü setzt `inst.role=player|server`; das Installer-Skript wendet das rollenspezifische `disko`-Layout an und ruft `nixos-install --flake .#<host>` auf. Damit ist die Rollenwahl explizit, sichtbar am Monitor und Poka-Yoke-konform.
- **Variante B (RW-Partition `MEDINIX_CFG`) ergänzt A:** Hostwerte (LAN-IP, Hostname, Interface, Public Keys, Zielplatten-Präferenz, optional SSID) liegen als nicht-geheime `local.nix`-Bausteine auf der RW-Partition. Der Installer liest sie beim Boot und generiert daraus die lokale Konfiguration. So muss der Stick für neue IPs/SSIDs nicht neu gebaut werden. Die RW-Partition wird beim Bau des Sticks angelegt (z. B. zweite Partition oder nachträglicher Partitionierungsschritt; genaue Bordmittel vor Umsetzung per NixOS-Doku/`nix eval` prüfen).
- **Variante C als Zusatz:** Für Q958/Server, der im LAN per DHCP oder fester IP erreichbar ist, bleibt `nixos-anywhere --flake .#q958 root@<ip>` vom Nobara-PC der schnellste und am wenigsten fehleranfällige Weg, wenn man nicht am Zielmonitor stehen will. Der minimale Auto-SSH-Stick kann derselbe Stick mit extra Menüeintrag `Network Install (SSH)` sein; das vermeidet ein separates Medium. Für den S740 mit WLAN ist A+B der zuverlässigere Weg.

**Anbindung an Phase 1 (`medinix.role = "player" | "server"`):**
- Im aktuellen Repo-Stand ist eine Option `medinix.role` in der`5-medinix-core`-Modulstruktur noch nicht auffindbar (geprüft per `rg`; vorhanden sind nur Service-`role`-Metadaten in `service-contract.nix`). Die Anbindung muss daher beim Einführen der Phase-1-Option sauber verdrahtet werden:
  1. **Rollenoption als Single Source:** `medinix.role = "player" | "server"` (mit Assertion/fail-closed wie im Repo üblich) steuert Dienst-/Profilauswahl. Der Installer setzt sie über `inst.role` → temporäres Modul in der installierten Konfiguration oder hostseitig in `local.nix`.
  2. **Installer-Menü ↔ Rolle:** Eintrag `Install mediNix PLAYER` setzt `inst.role=player` und wählt das Player-Disk-Layout (Single-Disk/eMMC, optional LUKS); `Install mediNix SERVER` setzt `inst.role=server` und wählt das Server-Layout (LUKS-OS-SSD, Daten-HDDs unangetastet).
  3. **Host-Profile vs. Rolle:** Die vorhandenen `nixosModules.q958`/`s740` (bzw. `hostProfiles`) und die neue Rolle müssen sich ergänzen: Rolle = funktionale Dienstauswahl, Host-Profil = Hardware-/Disk-/Netzwerkspezifika. `local.nix` bleibt die lokal gitignorierte Hostwert-Quelle (wie in `host-examples/q958/local.nix.example` beschrieben).
  4. **Flake-Outputs:** Neuer Output (z. B. `packages.x86_64-linux.installer-usb-iso` und optional `installer-cfg-partition`) neben `nixosConfigurations.s740`/`check`; Build über `nix build` in `tools/verify.sh`-Nähe oder separat, ohne `--impure` und ohne Remote-Zugriff.
  5. **Secret-Gates:** Rollenmodule „blechfrei“ halten (keine Secrets im Flake/ISO); LUKS-Passphrase und WLAN-PSK nur interaktiv bzw. über `systemd-creds`-Pfad auf dem Ziel. Damit bleibt die Banned-Technologies-Vorgabe (kein sops-nix/agenix, native systemd) eingehalten.

**Warum A+B die sauberste Lösung ist:** Weniger Wartungsaufwand als ein für jede Host-Änderung neu gebautes ISO (dank B), gleichzeitig maximale Sicherheit und Sichtbarkeit am Zielgerät (dank A mit lokalem Default-Boot und Bestätigungs-Gates), und C steht als optionaler Ein-Befehl-Rollout für den Server zur Verfügung, ohne die Architektur zu verzweigen.

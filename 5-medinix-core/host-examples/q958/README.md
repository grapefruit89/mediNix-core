# Q958 — Living Example

Referenz-Konfiguration für einen **Fujitsu Esprimo Q958** (i3-9100 Coffee Lake,
16 GB, UHD 630), destilliert aus `Nix Drama/` im Obsidian-Vault. Sie zeigt, wo
die Grenze zwischen Host und portablem Flake liegt — und dient gleichzeitig als
Prüfling: `nix flake check` baut sie bei jedem Gate-Lauf
(`checks."mediNix-example-q958"`), damit sie nicht still veraltet.

**Wird nicht von `mediNix-core` importiert.** Kopieren und anpassen.

## Dateien

| Datei | Inhalt |
|---|---|
| `default.nix` | Einstieg: bindet das Flake ein, setzt Host-Optionen, lädt `local.nix` falls vorhanden |
| `nixosModules.q958` | Referenzprofil aus `5-medinix-core/50-core/505-profile-q958.nix`: Tiering (2× SSD A/B + 2× HDD C), mergerfs-Union, Kernel-Parameter, sysctl, zram, SSH-Policy **mit 8 Assertions**, GPU-Familie `intel-legacy`, chrony+NTS, nix.gc, Avahi, fstrim, journald, Blocky |
| `local.nix.example` | Vorlage für die echten Werte (Disk-IDs, Domain, Keys, VPN) — nach `local.nix` kopieren |
| `local.nix` | **nicht versioniert** (`.gitignore`), nur auf dem Zielrechner |

## Benutzung

```bash
cd 5-medinix-core/host-examples/q958
cp local.nix.example local.nix
$EDITOR local.nix              # Disk-IDs, Domain, SSH-Key, LAN-CIDR
nixos-rebuild build --flake .  # erst bauen, dann switch
```

## GPU bestimmen

```bash
lspci -nn -d ::0300
# i3-9100 / UHD 630 = 8086:3e98 bzw. 8086:3e92 → intel-legacy (Gen 9)
# Gen 12+ (Xe) → intel-modern · 1002:* → amd · 10de:* → nvidia · keine GPU → none
```

Der Schalter ist rein deklarativ — kein `/sys`-Scan, kein `lspci` zur Eval-Zeit.
Für den Q958 ist `intel-legacy` gesetzt: `pkgs.intel-compute-runtime` (NEO)
unterstützt nur noch Gen 12+, auf Coffee Lake fällt HDR-Tone-Mapping sonst
**still** auf die CPU zurück (kein Logfehler). Der Legacy-Zweig setzt
`intel-compute-runtime-legacy1` plus `OCL_ICD_VENDORS` und `LIBVA_DRIVERS_PATH`.

Gegenprobe nach dem Switch: `clinfo -l` im Dienstkontext oder
`journalctl -u jellyfin | grep -i opencl` — erwartet wird ein NEO-Device, kein Clover.

## Architektur-Grenze

| Host besitzt | `mediNix-core` besitzt |
|---|---|
| BIOS/Kernel/Boot, initrd, LUKS-Unlock | Services, Ports/UIDs (Port = UID), Caddy |
| Disks, Mounts, mergerfs-Pools, Spindown | Härtungsprofile, Backups, Monitoring |
| GPU-Familie, sysctl, Modul-Blacklist | Registry, Manifest, Provisioning |
| SSH-Policy (Assertions hier) | Key-Politik (nur Ed25519), Key-Liste |

Verbotene „Diktator"-Muster (aus `host-invarianz-gast-vs-diktator.md`) stehen
bewusst nicht im Flake: globale Kernel-Blacklists, `assertion !docker.enable`,
NTS-Zeitserver, `autoUpgrade.allowReboot = false`.

## Was hier absichtlich offen bleibt

Diese Punkte sind im Vault **widersprüchlich oder unbelegt** — deshalb steht im
Profil (`505-profile-q958.nix`) ein Kommentar statt eines geratenen Wertes:

| Punkt | Warum offen |
|---|---|
| `i915.enable_guc` | Doku nennt 2 **und** 3; erst `dmesg \| grep -i guc` messen |
| `rp_filter` | Doku nennt 1 (strict) und 2 (loose, nötig für WG-Policy-Routing); mediNix setzt 2 |
| `vm.swappiness` | 180 (mit zram) vs. 10 — nicht verankert |
| `boot.kernelPackages` | `linux_latest` vs. `linuxPackages`; das Flake bleibt beim Default |
| mergerfs ja/nein | „Normalfall" vs. „optional" → Schalter `q958Example.mergerfs.enable` |
| Bootloader / disko / LUKS | braucht echte ESP-Größen und UUIDs (nicht im Vault) |
| SSH-Produktionsport | nirgends dokumentiert (nur initrd-Dropbear 2222) |

Echte Werte gehören in `local.nix`, nie ins Repo.

## Pool-Health

Sobald `/mnt/storage` als `fuse.mergerfs` deklariert ist, erkennt
`5-medinix-core/58-observability/582-gatus.nix` den Pool automatisch (aus `fileSystems` +
`medinix.storage`, keine Pfadliste) und prüft im 5-Minuten-Timer:
Pool gemountet? Alle Branches gemountet? Ergebnis geht per Push an einen
Gatus-`external-endpoint`; ein weggebrochener Branch alarmiert über ntfy,
statt still wie eine volle Platte auszusehen.

# Host-Vorlage (Blanko)

Kopiervorlage für einen **echten Zielhost** — bewusst nicht Teil der Default-Module
von `mediNix-core`. Nichts hier wird geladen, solange du die Dateien nicht in dein
Host-Repo kopierst.

**Enthält keine echten Daten:** keine IP-Adressen (nur der private Platzhalter
`10.0.0.0/24`, RFC 1918), keine Disk-UUIDs (`00000000-…`), keine Secrets, keine Keys.

## Was der Host liefert — und was nicht

| Der Host entscheidet | `mediNix-core` entscheidet |
|---|---|
| Disks, Dateisysteme, Mount-Optionen | Services, Ports, UIDs, State-Verzeichnisse |
| GPU-Familie (`medinix.host.gpu.vendor`) | Transcode-Pipeline, Härtung, DeviceAllow |
| LAN-CIDR, Hostname, Domain | Caddy, Zertifikate, Auth-Gate |
| SSH-Keys | Key-Politik (nur Ed25519), `PermitRootLogin`, Firewall |

## Kopieren

```bash
mkdir -p machines/<host>
cp examples/host-template/host.nix machines/<host>/default.nix
# REPLACE-ME-Markierungen ersetzen (GPU-Familie, Hostname, LAN, Keys), dann:
nixos-rebuild build --flake .
```

## GPU-Familie bestimmen

Die Angabe ist rein deklarativ — kein `/sys`-Scan, kein `lspci` zur Eval-Zeit. Ein
Host, der seine GPU nicht kennt, soll den Build brechen, statt still die falsche
Pipeline zu fahren. Am Installationsabend hilft:

```bash
lspci -nn -d ::0300        # Vendor:Device-ID der VGA-Controller
# 8086:3e92/3e98 (UHD 630, Gen 9) → intel-legacy   · 8086:46a6/9a49 (Xe) → intel-modern
# 1002:…  → amd            · 10de:…  → nvidia       · keine GPU → none
```

| `medinix.host.gpu.vendor` | Pakete | Wann |
|---|---|---|
| `none` | keine (`hardware.graphics.enable` wird abgeschaltet) | Headless, Transcoding per CPU |
| `intel-legacy` | `intel-media-driver`, `intel-compute-runtime-legacy1`, `vpl-gpu-rt`, `intel-vaapi-driver`, `libvdpau-va-gl` + `OCL_ICD_VENDORS`/`LIBVA_DRIVERS_PATH` | Intel **Gen 9–11** (Coffee Lake … Rocket Lake) |
| `intel-modern` | dieselben, aber `intel-compute-runtime` | Intel **Gen 12+** (Xe) |
| `amd` | `rocmPackages.clr.icd` (VA-API kommt aus Mesa) | AMD iGPU/dGPU |
| `nvidia` | `services.xserver.videoDrivers = ["nvidia"]`, `hardware.nvidia.open = true` | NVIDIA (NVENC) |

**Falle `hardware.nvidia.modesetting.enable`:** nixpkgs setzt den Default auf
`package.version >= 535` — und `hardware.nvidia.package` hat immer einen Wert. Der
Default ist damit auf jedem Host `true`, auch ohne NVIDIA-Karte. `5-medinix-core/50-core/gpu.nix`
wertet ihn deshalb **nicht** als Signal, sondern nur `videoDrivers`, Container-Toolkit
und Prime-/Datacenter-Funktionen (gemessen 2026-12-11: der naive Wert machte jeden Host
zu `nvidia`).

**Warum zwei Intel-Zweige:** `pkgs.intel-compute-runtime` (NEO) unterstützt abwärts nur
noch Gen 12+. Auf einer Gen-9-CPU (z. B. i3-9100) findet der OpenCL-ICD-Loader damit
keinen Vendor — VA-API-Transcoding läuft weiter, aber HDR-Tone-Mapping fällt still auf
die CPU zurück. Die Paketwahl ist deshalb **Host-Wissen**, dokumentiert in
`Nix Drama/LEGACY-Q958-HARVEST.md` §8.1, nicht im portablen Flake.

## Abgeleitet, nicht doppelt gesetzt

Der GPU-Schalter (`5-medinix-core/50-core/504-profile-blank.nix`) setzt
`medinix.hardware.accel` selbst und exakt: `none` / `intel-legacy` / `intel-modern` /
`amd` / `nvidia`. **Setze es nicht zusätzlich** in `host.nix` — zwei Definitionen
brechen den Build mit einer Typ-Kollision, und das ist Absicht: eine Quelle, kein
Nebeneinander.

Umgebungsvariablen (`LIBVA_DRIVER_NAME`, `OCL_ICD_VENDORS`, `LIBVA_DRIVERS_PATH`,
`VDPAU_DRIVER`) stehen **nur** im Vendor-Record von `5-medinix-core/50-core/gpu.nix`; `551-jellyfin.nix`
übernimmt sie automatisch. Eigene `systemd.services.jellyfin.environment`-Zuweisungen
im Host wären eine zweite Quelle — und bei abweichendem Pfad ein stiller Fehler.

Für die Intel-Zweige setzt das Profil `hardware.graphics.extraPackages` als **normale**
Liste (Priorität 100): sie gewinnt gegen den `mkDefault`-Beitrag aus
`551-jellyfin.nix`, statt sich mit ihm zu addieren — Legacy- und Modern-Runtime
gleichzeitig im ICD-Loader ist genau der Zustand, der auf Gen 9 den falschen Vendor
wählt. Kein `lib.mkForce`.

## Wird das Template geprüft?

Ja. `flake.nix` evaluiert es in jeder `nix flake check` (und damit in `tools/verify.sh`):

| Check | Prüft |
|---|---|
| `mediNix-example-host-template` | vollständiger Build der Vorlage (Default: `vendor = "none"`) |
| `mediNix-gpu-switch-matrix` | **alle fünf** Vendor-Zweige werden evaluiert (accel, Paketnamen, Treiber, `LIBVA_DRIVER_NAME`, `OCL_ICD_VENDORS`) — ohne Build, damit auch `legacy`/`nvidia` nicht still verrotten |
| `mediNix-gpu-detect` | prüft die reine **5-Wege-Erkennung** aus Host-Deklarationen (10 Fälle inkl. Präzedenz legacy1 > Intel-media-driver) |

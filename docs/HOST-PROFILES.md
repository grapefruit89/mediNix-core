# Host-Profile (opt-in)

`5-medinix-core/` ist ein selbsttragendes Modul: Dienste, Ports/UIDs, Härtung —
**und** zwei dokumentierte Host-Profile. Beide sind standardmäßig **aus**.
Ohne explizite Aktivierung setzt `nixosModules.default` **keinen einzigen
Host-Wert**: kein `fileSystems`, kein `boot.loader`, kein `boot.kernel.sysctl`,
kein `services.openssh`, kein `zramSwap`, kein `chrony`/`avahi`/`fstrim`.

[`5-medinix-core/host-examples/host-template.nix`](../5-medinix-core/host-examples/host-template.nix) ist die Kopiervorlage für
einen **echten Zielhost** — bewusst nicht Teil der Default-Module: nichts daraus wird
geladen, solange du die Datei nicht in dein Host-Repo kopierst.

**Enthält keine echten Daten:** keine IP-Adressen (nur der private Platzhalter
`10.0.0.0/24`, RFC 1918), keine Disk-UUIDs (`00000000-…`), keine Secrets, keine Keys.

Für einen komplett leeren Start ohne Q958-Bezug liegt daneben
[`5-medinix-core/host-examples/blank-local.nix.example`](../5-medinix-core/host-examples/blank-local.nix.example):
dieselbe Struktur, aber maschinenneutral (RFC-5737-Adressen, Null-UUIDs) und mit
optionalem WireGuard. Beide GeoIP-Beispiele aktivieren `DE`/`AT`/`LT` plus
Hosting-ASN-Filter; die Laenderliste ist Host-Policy, kein Flake-Default.

## Die zwei Profile

| Profil | Option | Datei | Für wen |
|---|---|---|---|
| `blankTemplate` | `medinix.hostProfiles.blankTemplate.enable` | `5-medinix-core/50-core/504-profile-blank.nix` | jeder neue Zielhost |
| `q958` | `medinix.hostProfiles.q958.enable` | `5-medinix-core/50-core/505-profile-q958.nix` | Fujitsu Esprimo Q958 (i3-9100, Coffee Lake) |

Höchstens **eines** darf aktiv sein; eine Assertion bricht den Build, wenn beide
`true` sind.

### `blankTemplate`

Host-Gerüst mit Platzhaltern, alles `lib.mkDefault`:

- Bootloader: `systemd-boot` + UEFI-Variablen
- Disks: `/mnt/ssd` (ext4, `noatime`,`nofail`) und `/mnt/hdd` (xfs) —
  **Platzhalter**, echte Geräte kommen aus der Host-Datei
- Storage-SSOT: `mediaRoot`, `metadataDir`, `backends.hot/cold`
- SSH-Policy: `PermitRootLogin = "prohibit-password"`, keine Passwörter,
  kein keyboard-interactive, `Restart=always`
- 5-Wege-GPU-Schalter (`medinix.host.gpu.vendor`, Default `none`)

### `q958`

Vollständiges Referenzprofil des realen Hosts (am 2026-12-10/11 per SSH
gemessen):

- `systemd-boot` mit `configurationLimit = 10`
- Single-SSD **oder** Tiering (`q958Example.tiering.enable`, Default `true`;
  die private `local.nix` setzt `false`), LUKS-Gerät `cryptroot` mit
  TPM-2-Auto-Unlock
- Firmware + Intel-Microcode, `kvm-intel`, nix-mineral-Kernelparameter,
  Sysctl-Härtung (`rp_filter` **nicht** doppelt: läuft über
  `networking.firewall.checkReversePath = "loose"`), IPv6 aus
- `zramSwap` (25 %, zstd), `chrony` mit NTS (timesyncd aus), `nix.gc`
  (weekly/14 d) + `experimental-features`, Avahi (nur Discovery), `fstrim`,
  journald-Limits (1 G), Blocky im Modus `external` (127.0.0.1:53)
- GPU: `intel-legacy` (Gen 9 braucht `intel-compute-runtime-legacy1`)
- SSH-Policy + Assertions (genau ein Key-Admin, keine Schatten-Accounts,
  kein Platzhalter-Key)

## Grenze: Profil ↔ Host

| Ort | Inhalt |
|---|---|
| Profil (`5-medinix-core/50-core/50[45]-…`) | was für diese Bauform gilt — **ohne** echte UUIDs, IPs, Keys |
| Host-Repo / `local.nix` | die echten Werte des Geräts: LUKS-UUID, ESP, LAN-IP, SSH-Keys, WireGuard-Peer |

`local.nix` liegt nie im Repo (siehe `.gitignore`) und gewinnt mit einer
**normalen** Zuweisung gegen jedes `lib.mkDefault` des Profils. `lib.mkForce`
ist in beiden Profilen verboten.

| Der Host entscheidet | `mediNix-core` entscheidet |
|---|---|
| Disks, Dateisysteme, Mount-Optionen | Services, Ports, UIDs, State-Verzeichnisse |
| GPU-Familie (`medinix.host.gpu.vendor`) | Transcode-Pipeline, Härtung, DeviceAllow |
| LAN-CIDR, Hostname, Domain | Caddy, Zertifikate, Auth-Gate |
| SSH-Keys | Key-Politik (nur Ed25519), `PermitRootLogin`, Firewall |

Zwei dokumentierte Ausnahmen (ebenfalls ohne Force):

- `boot.kernelParams` ist eine normale Liste, damit `local.nix` mit
  `lib.mkAfter` anhängen kann — ein `mkDefault` würde die Härtungsliste
  verdrängen.
- `kernel.kptr_restrict` nutzt `lib.mkOverride 500`, weil nixpkgs denselben
  Schlüssel per `mkDefault` auf `1` setzt; jede normale Host-Zuweisung
  (Priorität 100) gewinnt weiterhin.

## Verwendung

**A) Flake-Output (empfohlen für neue Hosts):**

```nix
{
  inputs.mediNix-core.url = "github:grapefruit89/mediNix-core";

  outputs = { self, nixpkgs, mediNix-core }: {
    nixosConfigurations.myhost = nixpkgs.lib.nixosSystem {
      modules = [
        mediNix-core.nixosModules.hostTemplate   # oder: nixosModules.q958
        {
          networking.hostName = "myhost";
          medinix.host.gpu.vendor = "intel-modern";
        }
      ];
    };
  };
}
```

**B) Blanko-Vorlage kopieren:**

```bash
mkdir -p machines/<host>
cp 5-medinix-core/host-examples/host-template.nix machines/<host>/default.nix
# REPLACE-ME-Markierungen ersetzen (GPU-Familie, Hostname, LAN, Keys), dann:
nixos-rebuild build --flake .
```

**C) Option direkt (wenn das Modul schon importiert ist):**

```nix
{
  imports = [ inputs.mediNix-core.nixosModules.default ];
  medinix = {
    enable = true;
    hostProfiles.q958.enable = true;
  };
}
```

Die Vorlagen unter `5-medinix-core/host-examples/` sind genau das: `5-medinix-core/host-examples/host-template.nix`
nutzt `nixosModules.hostTemplate`, `5-medinix-core/host-examples/q958/default.nix` nutzt
`nixosModules.q958`. Die früheren Bausteine (`5-medinix-core/host-examples/q958/hardware.nix`,
`host-services.nix`, beide `gpu.nix`) sind nach dem Umzug in die Profile
entfernt — ihr Inhalt lebt in `504`/`505`.

## GPU-Erkennung (5 Zustände, rein deklarativ)

`medinix.host.gpu.vendor` ist die einzige Quelle; `medinix.hardware.accel` wird
daraus abgeleitet und darf nicht zusätzlich gesetzt werden.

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
| `intel-legacy` | `intel-media-driver`, `intel-compute-runtime-legacy1`, `vpl-gpu-rt`, `intel-vaapi-driver`, `libvdpau-va-gl` + `OCL_ICD_VENDORS`/`LIBVA_DRIVERS_PATH` | Intel **Gen 9–11** (Coffee Lake … Rocket Lake), z. B. `8086:3e92` |
| `intel-modern` | dieselben, aber `intel-compute-runtime` | Intel **Gen 12+** (Xe, `8086:46a6`/`9a49`) |
| `amd` | `rocmPackages.clr.icd` (VA-API kommt aus Mesa) | AMD iGPU/dGPU (`1002:…`) |
| `nvidia` | `services.xserver.videoDrivers = ["nvidia"]`, `hardware.nvidia.open = true` | NVIDIA (`10de:…`, NVENC) |

Ohne explizite Wahl (`none`) setzt der Schalter nichts.

**Warum zwei Intel-Zweige:** `pkgs.intel-compute-runtime` (NEO) unterstützt abwärts
nur noch Gen 12+. Auf einer Gen-9-CPU (z. B. i3-9100) findet der OpenCL-ICD-Loader
damit keinen Vendor — VA-API-Transcoding läuft weiter, aber HDR-Tone-Mapping fällt
still auf die CPU zurück. Die Paketwahl ist deshalb **Host-Wissen**, dokumentiert in
`Nix Drama/LEGACY-Q958-HARVEST.md` §8.1, nicht im portablen Flake.

**Falle `hardware.nvidia.modesetting.enable`:** nixpkgs setzt den Default auf
`package.version >= 535` — und `hardware.nvidia.package` hat immer einen Wert. Der
Default ist damit auf jedem Host `true`, auch ohne NVIDIA-Karte. Die automatische
Erkennung in `5-medinix-core/50-core/gpu.nix` wertet ihn deshalb **nicht** als Signal,
sondern nur `videoDrivers`, Container-Toolkit und Prime-/Datacenter-Funktionen
(gemessen 2026-12-11: der naive Wert machte jeden Host zu `nvidia`).

## Abgeleitet, nicht doppelt gesetzt

Der GPU-Schalter (`5-medinix-core/50-core/504-profile-blank.nix`) setzt
`medinix.hardware.accel` selbst und exakt: `none` / `intel-legacy` / `intel-modern` /
`amd` / `nvidia`. **Setze es nicht zusätzlich** in `host.nix` — zwei Definitionen
brechen den Build mit einer Typ-Kollision, und das ist Absicht: eine Quelle, kein
Nebeneinander.

Umgebungsvariablen (`LIBVA_DRIVER_NAME`, `OCL_ICD_VENDORS`, `LIBVA_DRIVERS_PATH`,
`VDPAU_DRIVER`) stehen **nur** im Vendor-Record von `5-medinix-core/50-core/gpu.nix`;
`551-jellyfin.nix` übernimmt sie automatisch. Eigene
`systemd.services.jellyfin.environment`-Zuweisungen im Host wären eine zweite Quelle —
und bei abweichendem Pfad ein stiller Fehler.

Für die Intel-Zweige setzt das Profil `hardware.graphics.extraPackages` als **normale**
Liste (Priorität 100): sie gewinnt gegen den `mkDefault`-Beitrag aus
`551-jellyfin.nix`, statt sich mit ihm zu addieren — Legacy- und Modern-Runtime
gleichzeitig im ICD-Loader ist genau der Zustand, der auf Gen 9 den falschen Vendor
wählt. Kein `lib.mkForce`.

## Beweis der Neutralität

Ja. `flake.nix` evaluiert die Vorlage in jeder `nix flake check` (und damit in
`tools/verify.sh`):

| Check | Prüft |
|---|---|
| `mediNix-example-host-template` | vollständiger Build der Vorlage (Default: `vendor = "none"`) |
| `mediNix-example-q958` | vollständiger Build des Q958-Profils (Profil **aktiv**) |
| `mediNix-gpu-switch-matrix` | **alle fünf** Vendor-Zweige werden evaluiert (accel, Paketnamen, Treiber, `LIBVA_DRIVER_NAME`, `OCL_ICD_VENDORS`) — ohne Build, damit auch `legacy`/`nvidia` nicht still verrotten |
| `mediNix-gpu-detect` | prüft die reine **5-Wege-Erkennung** aus Host-Deklarationen (10 Fälle inkl. Präzedenz legacy1 > Intel-media-driver) |

- Ohne Profil bleibt `nixosModules.default` hostwertfrei — nachprüfbar über
  `nix eval` auf `config.fileSystems`, `config.boot.loader.*`,
  `config.zramSwap.enable`, `config.services.chrony.enable`.

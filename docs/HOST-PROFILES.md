# Host-Profile (opt-in)

`5-medinix-core/` ist ein selbsttragendes Modul: Dienste, Ports/UIDs, Härtung —
**und** zwei dokumentierte Host-Profile. Beide sind standardmäßig **aus**.
Ohne explizite Aktivierung setzt `nixosModules.default` **keinen einzigen
Host-Wert**: kein `fileSystems`, kein `boot.loader`, kein `boot.kernel.sysctl`,
kein `services.openssh`, kein `zramSwap`, kein `chrony`/`avahi`/`fstrim`.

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

**B) Option direkt (wenn das Modul schon importiert ist):**

```nix
{
  imports = [ inputs.mediNix-core.nixosModules.default ];
  medinix = {
    enable = true;
    hostProfiles.q958.enable = true;
  };
}
```

Die Vorlagen unter `examples/` sind genau das: `examples/host-template/host.nix`
nutzt `nixosModules.hostTemplate`, `examples/q958/default.nix` nutzt
`nixosModules.q958`. Die früheren Bausteine (`examples/q958/hardware.nix`,
`host-services.nix`, beide `gpu.nix`) sind nach dem Umzug in die Profile
entfernt — ihr Inhalt lebt in `504`/`505`.

## GPU-Erkennung (5 Zustände, rein deklarativ)

`medinix.host.gpu.vendor` ist die einzige Quelle; `medinix.hardware.accel` wird
daraus abgeleitet und darf nicht zusätzlich gesetzt werden.

| Wert | Wann (`lspci -nn -d ::0300`) | Wirkung |
|---|---|---|
| `none` | keine GPU / headless | keine Treiberpakete, `accel = "none"` |
| `intel-legacy` | Intel Gen 9…11 (z. B. `8086:3e92`, Coffee Lake) | `intel-compute-runtime-legacy1`, VDPAU-Brücke |
| `intel-modern` | Intel Gen 12+ (Xe, `8086:46a6`/`9a49`) | `intel-compute-runtime` |
| `amd` | `1002:…` | Mesa/VAAPI + `rocmPackages.clr.icd` |
| `nvidia` | `10de:…` | `videoDrivers = ["nvidia"]`, `hardware.nvidia.open` |

Ohne explizite Wahl (`none`) setzt der Schalter nichts.

**Falle:** `hardware.nvidia.modesetting.enable` ist **kein** Signal — nixpkgs
setzt den Default dynamisch auf `package.version >= 535`, also auf jedem Host
`true`. Die automatische Erkennung in `5-medinix-core/50-core/gpu.nix` nutzt
deshalb `videoDrivers`, Container-Toolkit und Prime-/Datacenter-Funktionen.

## Beweis der Neutralität

- `checks.mediNix-example-q958` und `checks.mediNix-example-host-template`
  bauen beide Profile **aktiv** durch (`nix flake check`).
- `checks.mediNix-gpu-detect` prüft die 5-Wege-Erkennung inklusive der
  `modesetting`-Falle.
- Ohne Profil bleibt `nixosModules.default` hostwertfrei — nachprüfbar über
  `nix eval` auf `config.fileSystems`, `config.boot.loader.*`,
  `config.zramSwap.enable`, `config.services.chrony.enable`.

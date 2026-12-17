# Host-Rollen und Zwei-Repo-Modell

`mediNix-core` ist host-agnostisch: Die Engine beschreibt Dienste, Ports/UIDs,
Härtung und Rollen-Presets — niemals konkrete Host-Werte (Disk-UUIDs, LAN-IPs,
SSH-Keys, MACs). Echte Host-Konfigurationen leben in einem privaten
Host-Repository (`mediNix-hosts`) oder in einer lokalen, nicht versionierten
Datei.

## Rollen (`medinix.role`)

`medinix.role` ist ein deklarativer Schalter mit vier Werten:

| Rolle | Flake-Modul | Wirkung (alles `lib.mkDefault`) |
|---|---|---|
| `none` (Default) | `nixosModules.default` | kein Effekt; bestehende Hosts bleiben unverändert |
| `minimal` | `nixosModules.minimal` | Host-Baseline + Netzwerk-Hotplug an, `medinix.enable = false` |
| `server` | `nixosModules.server` | Host-Baseline + Netzwerk-Hotplug + `medinix.enable = true` |
| `player` | `nixosModules.player` | Host-Baseline + Netzwerk-Hotplug + `medinix.player.enable = true` |

Ein expliziter Wert im Host-Wrapper gewinnt immer gegen das Rollen-Preset.
Die Rollen-Engine liegt in `5-medinix-core/50-core/504-roles.nix`.

## Zwei-Repo-Trennung

| Repository | Inhalt | Host-Werte? |
|---|---|---|
| `mediNix-core` (öffentlich) | Engine, Module, Rollen, anonyme Fixtures unter `5-medinix-core/host-examples/`, Doku | nein |
| `mediNix-hosts` (privat) | `flake.nix`, gepinntes `flake.lock`, `cluster.nix` mit gemeinsamen Cluster-Werten (Domain, Server-/Player-IP), `hosts/<name>/` je Gerät (`configuration.nix`, `local.nix`, Hardware) | ja |

Typische Struktur des privaten Host-Repos:

```text
mediNix-hosts/
  flake.nix
  flake.lock
  cluster.nix
  hosts/
    <host>/
      configuration.nix
      hardware-configuration.nix
      local.nix
```

`cluster.nix` hält den gemeinsamen Vertrag (siehe
`5-medinix-core/50-core/508-cluster-contract.nix`: `medinix.cluster.*`).
Jeder Host unter `hosts/<name>/` importiert genau eine Rolle
(`nixosModules.server`, `nixosModules.player` oder `nixosModules.minimal`)
und setzt die gerätespezifischen Werte.

Die Deploy-Härtung (`medinix.deployLockdown`) bleibt als flaches Root-Modul
`deploy-lockdown.nix` im Host-Repo; sie ist kein Rollen-Preset und wird nicht in
die host-agnostische Core-Engine gezogen.

## Verwendung

```nix
{
  inputs.mediNix-core.url = "github:grapefruit89/mediNix-core";

  outputs = { self, nixpkgs, mediNix-core }: {
    nixosConfigurations.myhost = nixpkgs.lib.nixosSystem {
      modules = [
        mediNix-core.nixosModules.server
        {
          networking.hostName = "myhost";
          medinix.domain = "example.com";
          medinix.host.gpu.vendor = "intel-modern";
          medinix.ingress = {
            enable = true;
            trustedCidrs = [ "10.0.0.0/24" ];
            tls.mode = "off";
          };
        }
      ];
    };
  };
}
```

Kopiervorlage für einen neuen Host ist
[`5-medinix-core/host-examples/host-template.nix`](../5-medinix-core/host-examples/host-template.nix).
Anonyme, rein synthetische Prüf-Fixtures (RFC 5737, `example.com`) sind
[`server.nix`](../5-medinix-core/host-examples/server.nix) und
[`player.nix`](../5-medinix-core/host-examples/player.nix); sie werden in
`flake.nix` und `tools/verify.sh` gebaut.

## GPU-Erkennung (5 Zustände, rein deklarativ)

`medinix.host.gpu.vendor` ist die einzige Quelle; `medinix.hardware.accel` wird
daraus abgeleitet und darf nicht zusätzlich gesetzt werden.

Die Angabe ist rein deklarativ — kein `/sys`-Scan, kein `lspci` zur Eval-Zeit.
Ein Host, der seine GPU nicht kennt, soll den Build brechen, statt still die
falsche Pipeline zu fahren:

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
| `amd` | `rocmPackages.clr.icd` (VA-API kommt aus Mesa) | AMD iGPU/dGPU (`1002:…`) |
| `nvidia` | `services.xserver.videoDrivers = ["nvidia"]`, `hardware.nvidia.open = true` | NVIDIA (`10de:…`, NVENC) |

Ohne explizite Wahl (`none`) setzt der Schalter nichts.

**Warum zwei Intel-Zweige:** `pkgs.intel-compute-runtime` (NEO) unterstützt abwärts
nur noch Gen 12+. Auf einer Gen-9-CPU findet der OpenCL-ICD-Loader damit keinen
Vendor — VA-API-Transcoding läuft weiter, aber HDR-Tone-Mapping fällt still auf
die CPU zurück. Die Paketwahl ist deshalb Host-Wissen, nicht Core-Default.

**Falle `hardware.nvidia.modesetting.enable`:** nixpkgs setzt den Default auf
`package.version >= 535` — und `hardware.nvidia.package` hat immer einen Wert.
Der Default ist damit auf jedem Host `true`, auch ohne NVIDIA-Karte. Die
Erkennung in `5-medinix-core/50-core/gpu.nix` wertet ihn deshalb nicht als Signal.

## Abgeleitet, nicht doppelt gesetzt

Der GPU-Schalter (`5-medinix-core/50-core/gpu.nix` / `502-host.nix`) setzt
`medinix.hardware.accel` selbst und exakt. Nicht zusätzlich in der Host-Datei
setzen — zwei Definitionen brechen den Build absichtlich (eine Quelle).

Umgebungsvariablen (`LIBVA_DRIVER_NAME`, `OCL_ICD_VENDORS`, `LIBVA_DRIVERS_PATH`,
`VDPAU_DRIVER`) stehen nur im Vendor-Record von `5-medinix-core/50-core/gpu.nix`;
`551-jellyfin.nix` übernimmt sie automatisch. Eigene
`systemd.services.jellyfin.environment`-Zuweisungen im Host wären eine zweite
Quelle — und bei abweichendem Pfad ein stiller Fehler.

## Beweis der Neutralität

`flake.nix` prüft die Rollen und Fixtures in jedem `nix flake check`:

| Check | Prüft |
|---|---|
| `mediNix-example-host-template` | vollständiger Build der Vorlage (`vendor = "none"`) |
| `mediNix-example-server` | vollständiger Build des anonymen Server-Fixtures |
| `mediNix-example-player` | vollständiger Build des anonymen Player-Fixtures |
| `mediNix-cluster-sync` | Server- und Player-Fixture deklarieren denselben Cluster-Vertrag |
| `mediNix-gpu-switch-matrix` | alle fünf Vendor-Zweige werden evaluiert |
| `mediNix-gpu-detect` | reine 5-Wege-Erkennung aus Host-Deklarationen |

Ohne Rolle bleibt `nixosModules.default` hostwertfrei.

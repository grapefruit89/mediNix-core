# `host-examples/` — Host-Anbindung, Rollen und Flake-Trennung

> Kurzfassung: `host-examples/` ist **keine zweite Core-Schicht**.
> Hier liegt die **dünne Anbindung** eines konkreten Hosts an das Flake:
> Wrapper, echte Host-Werte (lokal, gitignored), versionierte Vorlagen und
> Prüfbeispiele. Die Engine bleibt in `5-medinix-core/`; die Bauform eines
> Hosts steht in den Rollenprofilen unter `50-core/`.

## 1. Die drei Schichten

| Schicht | Ort | Aufgabe | Darf NICHT enthalten |
|---|---|---|---|
| **Engine / Dienste** | `5-medinix-core/` außerhalb `host-examples/` | Module, Optionen, Ports/UIDs, systemd-Units, Firewall-/Ingress-Mechanik | konkrete Host-IPs, MACs, USB-IDs, Interface-Namen oder Disk-UUIDs |
| **Rollenprofil** | `50-core/504-profile-blank.nix`, `505-profile-q958.nix`, `507-profile-s740.nix` | Host-*Form*: Boot, Platzhalter-Disks, SSH-Policy, GPU-Familie, Storage-Layout, Energie-Defaults. Nur bei `medinix.hostProfiles.<rolle>.enable = true` aktiv | echte Werte eines Geräts (UUIDs, Seriennummern, Keys, individuelle IPs) |
| **Host-Anbindung** | `host-examples/<host>/` | Wrapper importiert das Profil; `local.nix`/`hardware-configuration.nix` liefern die echten Werte; `.example` dokumentiert sie | Dienste-Policy, die eigentlich in ein Profil oder den Core gehört |

Eloquenter gemerkt:

- **Core** = *was* das System kann.
- **Rollenprofil** = *welche Bauform* dieser Host-Typ hat.
- **host-examples** = *welches konkrete Gerät* mit *welchen echten Werten*.

## 2. Flake-Trennung

`flake.nix` komponiert die Schichten, ohne Host-Werte in die Engine zu ziehen:

| Flake-Ausgabe | Zweck | Host-Werte? |
|---|---|---|
| `nixosModules.default` / `.mediNix` | reine Engine, importierbar in jedes Host-Repo | nein |
| `nixosModules.hostTemplate` | Engine + `hostProfiles.blankTemplate.enable = true` | nein (nur Profil-Defaults) |
| `nixosModules.q958` | Engine + `hostProfiles.q958.enable = true` | nein |
| `nixosModules.s740` | Engine + `hostProfiles.s740.enable = true` | nein |
| `nixosConfigurations.s740` | nur vorhanden, wenn `s740/local.nix` existiert (`path:`-Flake) | ja, aus `local.nix` |
| `checks.mediNix-example-*` | baut `simple`, `vpn`, `host-template`, `q958`, `s740` als Prüflinge | nur Platzhalter + synthetische Test-Keys |
| `apps.deploy-s740` | Deploy per `nix run "path:$PWD#deploy-s740"` | Ziele aus `s740/deploy-targets.json` (Fallback: `.json.example`) |

Wichtig: **Ein Host wird nicht dadurch „Core“**, dass er im selben Repo liegt.
Er wird erst durch den Wrapper in `host-examples/<host>/default.nix` zu einer
konkreten `nixosConfiguration`; die Rolle aktiviert nur den Profil-Schalter.

```text
flake.nix
  ├─ nixosModules.default ────────► 5-medinix-core/ (Engine)
  ├─ nixosModules.<rolle> ────────► Engine + hostProfiles.<rolle>.enable
  ├─ nixosConfigurations.s740 ────► host-examples/s740/default.nix
  │                                   ├─ nixosModules.s740
  │                                   ├─ local.nix              (gitignored)
  │                                   └─ hardware-configuration  (gitignored)
  └─ checks.mediNix-example-* ─────► host-examples/<beispiel>.nix
```

## 3. Was liegt hier konkret?

| Datei / Ordner | Typ | Bedeutung |
|---|---|---|
| `s740/default.nix` | Wrapper | Importiert `nixosModules.s740` + optionale `local.nix`/`hardware-configuration.nix` |
| `s740/local.nix` | echte Werte | Hostname, WLAN/LAN, MAC, DHCP-Allowlist, SSH-Keys, Cluster-IPs, udev-Quirks — **gitignored** |
| `s740/local.nix.example` | Vorlage | versionierte Dokumentation derselben Werte mit Platzhaltern |
| `s740/hardware-configuration.nix` | echte Werte | Disks, Boot, Kernel-Module — **gitignored** |
| `s740/hardware-configuration.nix.example` | Vorlage | Platzhalter-UUIDs |
| `s740/deploy-targets.json` | echte Werte | erreichbare Deploy-Adressen — **gitignored** |
| `s740/deploy-targets.json.example` | Vorlage | RFC-5737-Platzhalter |
| `s740/osmc-remote.json` | Host-Daten | Input-Map des konkreten Remotes |
| `q958/default.nix` | Wrapper | Importiert `nixosModules.q958` + optionale `local.nix` |
| `q958/local.nix` | echte Werte | reale IPs, Keys, VPN-Peer, Disks — **gitignored** |
| `q958/local.nix.example` | Vorlage | generische Werte (RFC 5737 / Null-UUIDs) |
| `host-template.nix` | Copy-Paste-Einstieg | neuer Host, importiert `nixosModules.hostTemplate`; REPLACE-Marker |
| `blank-local.nix.example` | Copy-Paste-Einstieg | generische `local.nix` ohne Modell/Region/Anbieter |
| `simple.nix` | Prüfbeispiel | minimaler Stack, wird als Check gebaut |
| `vpn-confinement.nix` | Prüfbeispiel | nftables + SABnzbd-Killswitch, wird als Check gebaut |
| `mergerfs-tiering.nix` | Host-Beispiel | MergerFS/ABC-Tiering; bewusst **kein** Check, weil host-seitig ohne mediNix-Modul |

## 4. Wer gewinnt bei Werten?

- Rollenprofile setzen überschreibbare Werte mit **`lib.mkDefault`**.
- `local.nix` setzt die echten Werte mit **normaler Zuweisung** und gewinnt.
- `lib.mkForce` ist in `local.nix` die Ausnahme, nicht die Regel.
- Höchstens **ein** Host-Profil darf aktiv sein (Assertion in `504`).
- `592-architecture-guardrails.nix` prüft zusätzlich:
  - `host-examples/` definiert keine eigenen `systemd.network.networks`,
    `networking.wireless.interfaces` oder `wpa_supplicant`-Dienste;
  - `50-core/` bleibt hardware- und netzwerkagnostisch (keine USB-/MAC-IDs,
    `192.168.*`-Adressen oder festen `eno1`/`eth0`/`wlan0`-Namen).

## 5. Typische Befehle

```bash
# Prüfling evaluieren/bauen (funktioniert ohne echte local.nix)
nix eval  "path:$PWD#checks.x86_64-linux.\"mediNix-example-s740\".drvPath"
nix build "path:$PWD#checks.x86_64-linux.\"mediNix-example-q958\""

# Echte s740-Konfiguration (nur mit vorhandener local.nix)
nix build "path:$PWD#nixosConfigurations.s740.config.system.build.toplevel"
nix run   "path:$PWD#deploy-s740"
```

## 6. Abgrenzung in einem Satz

**Core = Mechanik, Profil = Bauform, `local.nix` = Gerät, `host-examples` = die
Naht dazwischen.** Wer eine echte IP, MAC, UUID oder USB-ID im Core ablegt,
hat die Schichtgrenze verletzt; sie gehört in `host-examples/<host>/`.

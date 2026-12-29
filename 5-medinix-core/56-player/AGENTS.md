# LLM Wiki: `56-player`

> **Zweck:** LAN-only TV-Kiosk und Player-Apps (Fladder, Moonfin, Moonlight,
> YouTube/VacuumTube); konsumiert Medien aus `55-core`, nie im WAN.

**Semantic Anchors:**
- Role: `Consumer` · `Separation of Concerns` (Player getrennt von Server/Ingress)
- Boundary: `Least Privilege` · `LAN-only` (kein WAN-Eintrag, fail-closed durch Gate 519)

Alles **unterhalb der AUTO-GENERATED-Markierung** stammt aus den NIXMETA-Headern
(`python3 tools/medinix-cli.py meta generate-docs`) — **nie** von Hand ändern, sonst
wird `check-docs` rot. Dieser manuelle Teil bleibt erhalten (den Marker-String
nicht wörtlich im Text nennen, sonst schneidet der Generator dort ab).

**Rolle:** Player-Domäne (56x). `560-player-kiosk` ist die gemeinsame Wayland-Kiosk-Basis
(Labwc, Modusdatei, Dispatch-Interface `medinix.player.modeCommands`, Umschalter und
Gamepad-Tastatur-Mapping), die genau einen Modus als Single-App-Session auf tty1 startet.
Die Apps sind eigene Module: `561-moonlight`, `562-youtube`, `563-fladder`, `564-moonfin`.

**WAN-Grenze (verbindlich, #121/#125):** `56-player` ist strikt LAN-only.
Player-Apps (Fladder, Moonfin, Moonlight, YouTube) dürfen in keiner Dekade einen
WAN-Eintrag haben. Nur `55-core`-Dienste mit explizitem `wanAllowed = true` +
WAN-Klasse im Manifest sowie die zentral in
`51-access/wan-policy.json` benannten Ausnahmen `511` Caddy und `512` Pocket ID
dürfen WAN sein; `519-ingress-guardrails` bricht den Build sonst.

**Host-Vertrag:** Der Host setzt nur flache Werte (`modes`, `initialMode`,
`environment`, `remoteDevice`, `toggleKeyCodes`, `moonlight.*`). Die Apps
(Fladder, Moonfin-AppImage-Wrapper, Moonlight-Qt, VacuumTube), der Kiosk-Dienst
und die Fladder-TV-Prefs liegen im Core. `kioskCommand` bleibt Override.

**Nicht verantwortlich für:**
- Medienauslieferung, Anfragen, Auth → `55-core` und `51-access`
- Host-spezifische Geräte-IDs/Zugangsdaten → Host-Repo (`mediNix-hosts`)


<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->

> ⚙️ **Maschinell erzeugt** aus den NIXMETA-Headern der Module (`python3 tools/medinix-cli.py meta generate-docs`).
> **Nicht von Hand aendern** — handgepflegt ist nur der Teil **ueber** der Markierung; die Wahrheit steht in den unten verlinkten `.nix`-Dateien (`docs/CONVENTIONS.md` §1).

## Module Map

| ID | Modul-Datei | Status | Komplexitaet | Ports |
|---|---|---|---|---|
| `fladder` | [`563-fladder.nix`](563-fladder.nix) | active | -/5 | - |
| `moonfin` | [`564-moonfin.nix`](564-moonfin.nix) | active | -/5 | - |
| `moonlight` | [`561-moonlight.nix`](561-moonlight.nix) | active | -/5 | - |
| `player-kiosk` | [`560-player-kiosk.nix`](560-player-kiosk.nix) | active | -/5 | - |
| `youtube` | [`562-youtube.nix`](562-youtube.nix) | active | -/5 | - |

## Interne Abhaengigkeiten (Requires)

Die Module in diesem Ordner benoetigen folgende Bibliotheken/Dateien:

- `player`

## Dependency Graph

```mermaid
graph TD
  fladder["fladder"] --> player["player"]
  moonfin["moonfin"] --> player["player"]
  moonlight["moonlight"] --> player["player"]
  player_kiosk["player-kiosk"]
  youtube["youtube"] --> player["player"]
```


---
*Maschinell erzeugt durch `python3 tools/medinix-cli.py meta generate-docs` aus den NIXMETA-Headern der oben verlinkten `.nix`-Dateien. Handgepflegt ist nur der Teil ueber der AUTO-GENERATED-Markierung.*

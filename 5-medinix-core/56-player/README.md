---
id: 56-player
title: Player Domain (LAN-only)
description: LAN-only TV-Kiosk und Player-Apps (Fladder, Moonfin, Moonlight, YouTube); keine WAN-Exposition.
aliases: [Player, Kiosk, TV-Player, Fladder, Moonfin, Moonlight, VacuumTube]
tags: [architecture, medinix, player, kiosk, lan-only, fladder, moonfin, moonlight, youtube]
anchors: [separation-of-concerns, least-privilege, blast-radius]
---

# 56-player: Player Domain (LAN-only)

Die Dekade **56-player** enthält die komplette Player-Maschine für den
TV-Kiosk. Sie ist **strikt LAN-only**: Player-Apps (Fladder, Moonfin,
Moonlight, YouTube/VacuumTube) sind Konsumenten der Medien aus `55-core` und
werden nie ins WAN exponiert. Das WAN-Gate in
[`519-ingress-guardrails.nix`](../51-access/519-ingress-guardrails.nix)
erzwingt fail-closed, dass nur `55-core`-Dienste mit explizitem
`wanAllowed = true` (plus die zentral in
[`wan-policy.json`](../51-access/wan-policy.json) benannten Edge-/IdP-Ausnahmen
`511` Caddy und `512` Pocket ID) WAN-Einträge haben dürfen.

## Module

| Modul | Aufgabe |
| :--- | :--- |
| `560-player-kiosk` | Wayland-TV-Kiosk (Labwc auf tty1), Modusdatei, Dispatch-Interface (`medinix.player.modeCommands`), Modusliste/Umschalter (`medinix-player-input`), Gamepad-zu-Tastatur (`medinix-player-keymap`, evsieve), GPU-/PipeWire-Umgebung. |
| `561-moonlight` | Moonlight-Konfiguration (`medinix.player.moonlight.*`), Paket, Startkommando und Assertions. |
| `562-youtube` | YouTube/VacuumTube-Paket (`medinix.player.youtubePackage`) und Startkommando. |
| `563-fladder` | Fladder-Paket (`medinix.player.fladderPackage`), Version-Ratchet, TV-/Leanback-Prefs und Startkommando. |
| `564-moonfin` | Moonfin-AppImage/Wrapper, Paket (`medinix.player.moonfinPackage`) und Startkommando. |

## Host-Vertrag (dünn)

Der Host liefert nur wenige flache Werte:

```nix
medinix.player = {
  modes = [ "fladder" "moonfin" "moonlight" "youtube" ];
  initialMode = "fladder";
  environment = { LANG = "de_DE.UTF-8"; };
  moonlight = { enable = true; server = "192.0.2.10"; app = "Steam Big Picture"; };
  remoteDevice = "GamepadName";
  toggleKeyCodes = [ 316 ];
};
```

Der Kiosk startet die Apps aus Core-Mitteln (`pkgs.fladder`,
mitgelieferter Moonfin-AppImage-Wrapper, `pkgs.moonlight-qt`,
`pkgs.vacuum-tube`). Ein explizites `medinix.player.kioskCommand` bleibt als
Override möglich. Die Player-Rolle (`medinix.role = "player"` oder
`nixosModules.player`) aktiviert `medinix.player.enable` per `mkDefault`.

## Grenzen

- **Kein WAN:** 56-player ist nie in der WAN-Allowlist; ein `wanAllowed` oder
  eine WAN-`accessGroup` für einen Player-Dienst ist ein Eval-Fehler (`519`).
- **Keine Serverdienste:** Kein Caddy-vHost, kein OIDC-Client, kein
  Medien-Stack im Player; Wiedergabe und Anfragen leben in `55-core`.
- **Host-agnostisch:** Keine echten Hostnamen, Geräte-IDs oder Zugangsdaten im
  Core; individuelle Werte kommen über `medinix.player.*` aus dem Host-Repo.

## Historie

| Früher | Heute |
| :--- | :--- |
| `55-core/557-player.nix` (cage + jellyfin-desktop) und `55-core/558-moonlight.nix` | `56-player/560-player-kiosk.nix` plus App-Module `561-moonlight.nix`, `562-youtube.nix`, `563-fladder.nix`, `564-moonfin.nix`; Apps und Kiosk-Logik im Core, Host nur noch dünne Konfiguration. |
| `56-exposition` (leere Reserve nach Umzug der Anfrage-Apps nach `55-core`) | `56-player` (Rolle `player`); die Anfrage-Apps `554`–`556` bleiben in `55-core`. |

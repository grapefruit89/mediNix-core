---
title: Updates mit Healthcheck und Rollback (Stufe 1)
status: active
---

# Updates mit Healthcheck/Rollback — Stufe 1 zu Issue #93

## Entscheidung (kritisch, gegen die Issue-Vollversion)

Die Issue-Empfehlung (Host zieht `main` per `system.autoUpgrade`,
`operation = "boot"`, `allowReboot = true`, Auto-Rollback) wird **jetzt
nicht gebaut**. Gründe, aus bestehenden Gesetzen abgeleitet:

- `500-host-baseline.nix` verbietet `system.autoUpgrade.allowReboot = true`
  per Assertion („Unkontrollierte Reboots gefährden laufende Datenbank-
  und Transcode-Jobs“); `BANNED_TECHNOLOGIES.md` führt es als gebannt mit
  Ersatz „`allowReboot = false` + kontrollierte Wartung“. Ein Auto-Reboot
  ohne bewiesenen Boot-Healthcheck wäre ein Lockout-Risiko (neue
  Generation bricht sshd/Netz/Caddy/Pocket ID, Host headless ausgesperrt).
- Deploy-Art entscheidet die Host-Konfiguration außerhalb des Core
  (ONBOARDING); der Core darf keinen Pull-Mechanismus aufzwingen.
- Verzicht ausdrücklich: kein comin/deploy-rs/Colmena (neue Schicht),
  kein Rollback-Daemon, kein Go-Broker, Gatus ist Anzeige, nicht
  Bless-Autorität (abhängiger Dienst derselben Generation).

## Stufe 1 (dieser PR): Gate + Checkliste, kein Auto-Deploy

1. **Fail-closed-Gate** (`tools/tests/test_update_policy_93.py`): Der
   AllowReboot-Ban (Assertion in 500 + BANNED-Eintrag) muss existieren;
   kein Core-Modul darf `autoUpgrade.enable`/`allowReboot` auf `true`
   setzen. Wer den Ban aufheben will, muss ihn bewusst mit Begründung,
   Ratschen-Anpassung und Boot-Counting-Nachweis ersetzen — nicht
   stillschweigend umgehen.
2. **Manueller Update-Ablauf** (kontrollierte Wartung):
   - Vorher: State-Snapshot vor DB-Migrationen (Pflicht, kein
     „empfohlen“); Rollback nach Migration kann State zerstören.
   - Neue Generation als Boot-Generation stagen, nicht live `switch`
     bei kritischen Diensten.
   - Healthcheck nach Boot, lokal: SSH, Caddy, Pocket ID, Jellyfin/*arr,
     Mounts, journal-upload. Erst dann Generation als gut markieren.
   - Fehlschlag: genau **ein** Rollback (`nixos-rebuild switch
     --rollback` bzw. Boot-Menü), persistenter Loop-Marker unter
     `/var/lib`, danach stehen bleiben + Alarm (ntfy/Observer) —
     fail-closed, kein Flattern, kein zweiter Auto-Versuch.
3. **Sichtbarkeit bleibt schmal:** Der vorhandene Notify-Mechanismus
   (neue Version melden, kein Auto-Update) ist die richtige erste
   Stufe; er deployt nichts.

## Stufe 2 (eigene Entscheidung, nicht in diesem PR)

Erst wenn Boot-Counting (`boot.loader.systemd-boot.bootCounting`) +
Bless-Healthcheck auf einem Host bewiesen sind: Ban-Aufhebung als
eigene Entscheidung mit Reboot-Fenster, Automerge-Frage für reine
Lock-PRs und CI-Build des Toplevels. Reihenfolge zwingend:
Healthcheck/Boot-Sicherheitsnetz **vor** jedem Auto-Reboot.

## Host-Reste

Bootloader-Art je Host, Reboot-Fenster/-Takt, Automerge ja/nein,
Snapshot-Ziel/-Frische, ntfy-Erreichbarkeit im Schadensfall,
Generation-Alter/Health-Status als Doctor-Check (an Bestand andocken,
kein neues Modul).

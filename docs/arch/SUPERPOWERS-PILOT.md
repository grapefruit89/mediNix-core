---
title: Superpowers-Pilot (#108–#112)
status: active
---
# Superpowers-Pilot (#108–#112)

Karte: #108. Dieser Pilot aktiviert **nichts** auf einem Host. Er fixiert
kleine, reversible Regeln in `tools/checks/superpowers_pilot.py`, an denen
ein späterer Dienst-Pilot gemessen wird. Schwere Entscheidungen bleiben
geparkt, statt sie im Vorbeigehen zu treffen.

| Issue | Kraft | Ist-Stand | Pilot hier | Geparkt |
|---|---|---|---|---|
| #109 | Landlock | nur `RestrictFileSystems` im Profil, kein Landlock | Nur abgeleitete State-/Cache-Pfade erlaubt, `/` und Systempfade rot | Wrapper/systemd-Weg je Dienst, Kernel-Probe auf Host, Negativtest am echten Dienst |
| #110 | Cgroups/OOM | `503-policies.nix` kennt MemoryHigh/Max, CPUWeight, OOMScoreAdjust; oomd in Baseline | Vier Klassen critical/standard/batch/transcode, Rangfolge Transcoding zuerst, Caddy-Klasse zuletzt | Konkrete Werte je Host/Dienst, PSI-Alarm, oomd-Slices |
| #111 | Watchdog | Caddy `Type=notify`, kein flächiger Watchdog | WatchdogSec nur für sd_notify, Timer-Healthcheck als Polling verboten, StartLimit plus Alarm | Dienstliste mit sd_notify-Nachweis, Healthcheck-Sockets |
| #112 | IPv4/IPv6/DNS | DoT strikt in `500-host-baseline.nix`, Blocky lokal | Invarianten: DoT strikt, Split-DNS `home.arpa`, mDNS nur LAN, Rebinding-Schutz, IPv6-Firewall-Parität, kein Wildcard-Bind | IPv6-Topologie, Prefix-Delegation, DNSSEC-Upstream-Wahl, DANE/CAA |

## Akzeptanz

- `python3 -m unittest tools/tests/test_superpowers_pilot.py` grün.
- Kein Host-Rollout, keine neuen Timer, keine neuen Dienste.
- Nächster Schritt je Issue erst mit Host-Beweis oder Luigis Auswahl aus
  der Karte #108.

---
title: Logging-Inventar und Retention
status: active
---

# Logging-Inventar — zu Issue #124

Architektur (bereits gebaut, hier nur inventarisiert und gegated):
`journald` ist die einzige lokale Log-Senke
(`StandardOutput/Error = "journal"`, `SyslogIdentifier` = Unit-Name,
503-policies). Einziger Export ist natives `systemd-journal-upload`
Richtung VictoriaLogs `/insert/journald` (507-observability-baseline):
HTTPS mit Vertrauensanker, HTTP nur für explizites `127.0.0.1` auf
Server-/Observer-Rolle. Drittanbieter-Shipper (`vector`, `promtail`,
`loki`, `fluent-bit`) und `logrotate` sind gebannt
(BANNED_TECHNOLOGIES) — kein neuer Daemon, kein Container, keine Daten
verlassen das Haus, solange der Collector LAN/Loopback ist. Das Gate
`tools/tests/test_logging_coverage_124.py` erzwingt diese Invarianten
gegen 500/503/507 statt sie nur zu behaupten.

**Widerspruch ehrlich benannt:** 503-policies spricht von „HTTP/1.1 im
LAN“, 507 lässt HTTP nur auf Loopback zu. Fail-closed gilt 507; die
503-Formulierung ist als Folge-Korrektur zu schärfen (503 wird von
PR #263 sektioniert, deshalb hier nicht angefasst).

## Inventar (Quelle → Retention → Redaktion)

| Quelle | Senke/Export | Retention | Redaktion |
|---|---|---|---|
| systemd-Units (alle Dienste) | journald → journal-upload → VictoriaLogs | journald `min(2week, SystemMaxUse=500M)`, `SystemKeepFree=2G` (500) | Quell-Redaktion je Dienst |
| Caddy Access-JSON (511) | stdout/journald, CrowdSec (516) liest dieselbe Unit | wie oben | Header gestrippt, keine zweite Datei-Logquelle |
| VictoriaLogs (580, Observer) | lokaler Collector | Tier lite 7 Tage / standard 14 Tage (ADR-58) | — |
| auditd (588) | journald | wie oben | Kernel-Events, die journald nicht sieht |
| Datei-/SQLite-Logs einzelner Dienste | nur mit Eintrag hier | je Eintrag | je Eintrag; ohne Eintrag verboten |

Retention ehrlich: `MaxRetentionSec=2week` ist **keine Garantie** —
unter Log-Sturm unterschreitet der 500M-Cap die zwei Wochen
(`min(Zeit, Cap)`). VictoriaLogs 7/14 Tage ist die forensische
Untergrenze nur, wenn Upload und Collector wirklich laufen.

Redaktion ehrlich: Belegt ist nur Quell-Redaktion (z. B. Caddy-Header).
`systemd-journal-upload` versendet grundsätzlich das ganze Journal;
eine Feld-Filterung vor Upload existiert nicht. Deshalb: Secrets
gehören nie in Logs, und der Collector bleibt LAN/Loopback (Gate).

## Offene Lücken (nicht in diesem PR geschlossen)

- Soll-Ist-Check „0 ungemappte aktive Dienste, Ankunft im Stack“
  braucht Host-/Eval-Beweis, kein Doku-Gate.
- Stale-Ingest-/Dead-Man-Alarm (letztes Event älter X) für
  journal-upload/VictoriaLogs/CrowdSec: „tot“ ≠ „0 Vorfälle“.
  Andockpunkt Bestand (507/580/Gatus), kein neuer Daemon.
- Pocket-ID-SQLite-Audit und Cloudflare-Provider-Logs: Export-/
  Manual-Entscheid offen; Pocket-ID-Gruppeninvariante gehört in ein
  Access-Issue, nicht als Logging-Blocker hierher.
- 503-vs-507-HTTP-Formulierung schärfen (nach PR #263).

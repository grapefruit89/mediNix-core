---
id: "ADR-58"
title: "Observability: ntfy, Gatus und Watchdogs"
domain: 58
status: active
complexity: 3
last_reviewed: 2026-12-11
links:
  adr: ADR-0000, ADR-50
supersedes: [ADR-580]
---

# ADR-58: Observability: ntfy, Gatus und Watchdogs

> **Dekaden-ADR.** Diese Datei buendelt alle Entscheidungen der Dekade 58
> (`5-medinix-core/58-observability/`). Die frueheren Einzel-ADRs sind als Abschnitte
> erhalten; ihre IDs bleiben ueber explizite Anker (`#adr-<nummer>`) auffindbar.
> Inhaltlich unveraendert — nur eine Gliederungsebene tiefer eingeordnet.

## Inhalt

- [ADR-580 — Observability: Gatus, Exporter, Runtime-Guard](#adr-580)
- [ADR-589 — Overlook: Darstellen ist nicht Pruefen](#adr-589)

---

<a id="adr-580"></a>
## ADR-580 — Observability: Gatus, Exporter, Runtime-Guard

### Kontext
Die Observability-Domäne (`58-observability`) stellt die Überwachung, Metrikerfassung, Fehlererkennung und Alarmierung im laufenden Betrieb sicher. Ein mediNix-Server muss sich autonom überwachen, ohne spekulative externe Abhängigkeiten zu erzeugen oder durch Metrikabfragen Festplatten-Spindown-Zyklen zu unterbrechen.

### Entscheidung

#### 1. Gatus als Manifest-getriebenes Health-Dashboard (**`single-source-of-truth`**, **`site-reliability-engineering`**)
- **Manifest-Konsum (Dienst 582):** Gatus wird nicht manuell konfiguriert, sondern generiert seine Prüfpfade automatisch aus `medinix.manifest`. Jeder im Flake aktivierte Dienst erhält automatisch einen Health-Check.
- **UDS- und HTTP-Routing:** Dienste ohne TCP-Port (UDS-Sockets) werden über den internen Caddy-Reverse-Proxy mit Host-Header abgefragt.
- **Transparenz:** Visuelles Ampel-Dashboard für den schnellen Überblick über den Systemstatus.

#### 2. Prometheus-Exporter via Manifest (**`least-privilege`**)
- **Dienst 585:** Spezialisierte Metrik-Exporter (z. B. `exportarr` für Sonarr/Radarr sowie `node-exporter`) werden rein manifest-getrieben instantiiert.
- **Loopback-Only:** Alle Exporter-Ports binden strikt an `127.0.0.1` und sind extern nur über gesicherte Ingress-Routen erreichbar.

#### 3. Runtime-Guard — Stündlicher Integritätscheck (**`fail-loud`**)
- **Dienst 583:** Ein stündlicher systemd-Timer (`medinix-runtime-guard.timer`) validiert die vitale Systemintegrität zur Laufzeit:
  1. Ist die `nftables`-Regeltabelle aktiv und unmanipuliert?
  2. Steht der WireGuard-VPN-Tunnel und existiert kein Egress-Leak am Killswitch?
  3. Löst der lokale Split-Horizon-DNS (Blocky) autoritativ auf?
- **Fail-Loud:** Bei einer Abweichung crasht die Prüfung nicht still, sondern alarmiert sofort über das interne Benachrichtigungssystem.

#### 4. ntfy als internes Benachrichtigungs-Backend (**`defense-in-depth`**)
- **Dienst 581:** Lokales Push-Benachrichtigungs-Backend (`alert-ntfy@.service`), unabhängig von externen Cloud-Diensten (Telegram, Discord, Pushover).
- **Stateless Execution:** Läuft als gehärtete `DynamicUser = true`-Unit ohne eigene persistente Datenbank; Authentifizierung über TPM-versiegelte Credentials.

#### 5. Disk-Health: SMART-Überwachung mit Standby-Erhalt (**`poka-yoke`**)
- **Dienst 587:** Festplatten-Gesundheitsüberwachung über `smartd` mit strikter Einhaltung des HDD-Spindowns.
- **Standby-Erhalt (`-n standby,q`):** `smartd` wird angewiesen, schlafende Festplatten (Tier 3) **niemals** für einen zyklischen SMART-Statuscheck aufzuwecken. Abfragen erfolgen ausschließlich, wenn die jeweilige Platte durch Nutzerzugriffe ohnehin aktiv rotiert.
- **Power-Event-Logging:** Änderungen des Spindown-Zustands (`active` / `standby`) werden über systemd-Journal-Events korreliert.

### Konsequenzen
- **Ganzheitliche Diagnose:** Alle 5 Teilbereiche der Systemüberwachung greifen nahtlos ineinander.
- **Keine Spindown-Unterbrechung:** Weder Metriken noch SMART-Polling wecken ruhende Festplatten.
- **Autonomie:** Volle Alarmierungsfähigkeit auch bei getrennter Internetverbindung.

### Nachtrag 2026-12-21 — Observer-Rolle und Leistungsstufen

- `medinix.role = "observer"` ist ein reines Observability-Preset ohne
  Medien-Stack. Es aktiviert VictoriaLogs/VictoriaMetrics, ntfy und Gatus per
  `mkDefault` und setzt `medinix.observability.tier = "lite"`.
- `medinix.observability.tier` staffelt die zentrale Observability:
  `lite` (7 Tage Retention, 60 s Scrape-Intervall, Victoria-Speicherlimits,
  kein Overlook), `standard` (14 Tage, 30 s, Overlook erlaubt) und `full`
  (unveränderter Vollausbau). Die einzelnen Dienste bleiben opt-in; ein Host
  kann die Stufe explizit überschreiben.
- Zentrale Dienste hängen nicht mehr allein an `medinix.enable`, sondern an
  `medinix.observability.central.active`. Ohne
  `medinix.cluster.collectorHost` bleibt die Server-Rolle wie bisher lokaler
  Collector; mit gesetztem `collectorHost` senden Server und Player ihre Logs
  per HTTPS an den externen Collector, und der Server startet keine zentrale
  Victoria-Instanz mehr.
- Lokale Guards (`runtimeGuard`, `vpnSelftest`, `postBootWatchdog`,
  `diskHealth`, `auditPolicy`) bleiben Host-lokal; sie prüfen die laufende
  Maschine und werden nicht auf den zentralen Observer verschoben.
- Ein externer Collector ist nur über VPN oder ein eng begrenztes
  Firewall-/TLS-Profil erreichbar; Dashboards und Ingest-Ports bleiben
  intern/loopback-nah und werden nicht öffentlich exponiert.

---

<a id="adr-589"></a>
## ADR-589 — Overlook: Darstellen ist nicht Pruefen

**Status:** active · 2026-12-11

### Kontext

Der Flake hat mit Gatus eine **Pruef-Engine**: sie probt Endpunkte, bewertet
Bedingungen und alarmiert ueber ntfy. Was fehlt, ist die Sicht darueber hinaus —
offene Anfragen, App-Zustaende, fremde Quellen, die Gatus nicht kennt.

### Entscheidung

**Overlook (`589`) ist ein read-only Aggregator, kein zweites Monitoring.**

- Es liest vorhandene Quellen per GET (Gatus, App-APIs) und stellt sie auf
  einer Seite dar. Es fuehrt **keine** Pruefung aus, schreibt nichts, alarmiert
  nie und hat keine Datenbank.
- Es laeuft als `overlook` (UID/Port 5890), bindet nur `127.0.0.1` und ist im
  Manifest `internal` — es haelt Admin-Keys fuer die Arr-APIs und darf nie
  ins WAN.
- Quellen-Keys kommen als systemd-Credentials (`LoadCredentialEncrypted`,
  `sources.<name>.credentialFile`) und werden vom Start-Wrapper in
  Umgebungsvariablen aufgelöst; nie in der Konfigurationsdatei und nie im
  Browser. Ein unversiegelter `environmentFile`-Fallback existiert nicht mehr.
- Gatus **ueberwacht Overlook** (`monitoring.type = "http"`), nicht umgekehrt.
  Damit bleibt der Alarmpfad eindeutig: Gatus entscheidet, Overlook zeigt.

### Konsequenzen

- Zwei Oberflaechen, zwei Rollen — keine konkurrierenden Alarmwege.
- Ein kaputter Aggregator erzeugt einen roten Gatus-Check, aber keine
  Doppel-Alarme.
- Ohne Keys startet Overlook mit der Gatus-Quelle; weitere Quellen sind eine
  bewusste Host-Entscheidung.


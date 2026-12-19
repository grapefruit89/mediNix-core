---
id: 58-observability
title: Observability
description: Notifications and runtime checks. Detection, not enforcement.
domain: 58
status: active
last_reviewed: 2026-09-02
anchors: [site-reliability-engineering, andon, poka-yoke, heartbeat-pattern]
---

# 58-observability

Detection and notification. The security boundary is Caddy, 526, and systemd profiles.

## ⚓ Semantic Anchors

- **`Site Reliability Engineering (SRE)`:** SLI/SLO measurement through live metrics and synthetic HTTP probing.
- **`Andon`:** Direct notification pipeline (ntfy) alerting on degraded services before failure cascades occur.
- **`Poka-Yoke` / `Heartbeat Pattern`:** Periodic automated invariant testing (VPN leak selftest, runtime guards).

Three modules. There is no `582-crowdsec.nix`.

| ID | Module | Role |
| --- | --- | --- |
| **581** | [`581-ntfy.nix`](581-ntfy.nix) | Internal notification backend |
| **583** | [`583-runtime-guard.nix`](583-runtime-guard.nix) | Hourly runtime checks |
| **584** | [`584-post-boot-watchdog.nix`](584-post-boot-watchdog.nix) | One-shot failed-unit restart after boot |
| **587** | [`587-disk-health.nix`](587-disk-health.nix) | SMART disk health monitoring (smartd + spindown preservation) |

```
581 ntfy
   ▲
   │ alerts
583 runtime-guard  — VPN table, wildcard listeners, iface
584 post-boot      — registry units with ActiveState=failed
```

## 581 ntfy

Loopback bind, registry port, tmpfs state, `network` profile, `accessGroup = internal`.

`auth-default-access = read-write`. Auth is Caddy abort + trustedCidrs, not ntfy.
Assertion rejects `public` / `stream` / `idp`.

## 582 Gatus

### 1. Zweck

Ein Dashboard, das in einer Ansicht zeigt, ob die Dienste laufen. Ohne Gatus gibt es
keinen Ort für „läuft alles?" — nur `journalctl` pro Unit.

### 2. Warum nicht `services.gatus`

Zwei Gründe, beide im Quelltext belegt (`58-observability/582-gatus.nix:67-69`):

1. Das Upstream-Modul setzt `DynamicUser = true`. Das verletzt die gelockten Invarianten
   (`DynamicUser = false`, `UID = Port = 5820`).
2. Es bindet standardmäßig Port 8080 statt 5820 — der Dezimalrahmen wäre gebrochen.

Deshalb baut das Modul die Konfiguration selbst (`gatusConfig`) und die Unit über die
Factory. Das ist der Musterfall „Upstream-Modul passt nicht in den Rahmen": **eigener
Block statt `mkForce`**.

### 3. Architektur-Muster

**Manifest-Konsument.** Gatus kennt keine Dienste. Es liest `config.medinix.manifest`
und filtert (`582-gatus.nix:33-35`):

```
m.enable && m.monitoring.enable && m.monitoring.type != "none"
```

Daraus entstehen zwei Listen: HTTP (`[STATUS] == expectedStatus`, Intervall 30 s) und
TCP (`[CONNECTED] == true`). Alles andere wird ignoriert.

**Besitz:** `ownsAccount = false` (`582-gatus.nix:135`). `users.users.gatus`, die
UPG-Gruppe und das `StateDirectory` gehören der Engine (`50-foundation/501-decimal-engine.nix`),
nicht dem Modul.

**Unit-Entstehung:** Die Factory liefert ein ganzes Config-Fragment (`systemd.*` +
`medinix.*`). Deshalb wird sie als eigener Block in `mkMerge` gelegt und nicht
zugewiesen (`582-gatus.nix:127-142`).

**Selbstüberwachung ist aus:** `monitoring.enable = false` (`582-gatus.nix:105`), sonst
prüfte Gatus sich selbst und meldete beim eigenen Neustart einen Ausfall.

### 4. Fallstricke

| Fallstrick | Wirkung | Schutz |
|---|---|---|
| Dienst hat keinen oder einen falschen Manifest-Eintrag | fehlt im Dashboard, **Build bleibt grün** | keiner — bewusst: das Manifest ist die Quelle |
| `monitoring.type = "http"` ohne `healthPath` | Build bricht | Assertion in `lib/service-contract.nix:414-422` (fail-closed) |
| `monitoring.type = "none"` bei `enable = true` | Dienst wird nicht überwacht | gewollt für Gatus selbst |
| ICMP-Prüfungen | werden nicht generiert | bräuchten `CAP_NET_RAW` + `AmbientCapabilities` (`582-gatus.nix:131-132`) |
| ntfy aus | Endpunkte ohne `alerts` | `lib.optional (svc.ntfy.enable or false)` |

### 5. Abhängigkeiten

Liest: `50-foundation/registry.nix` (Port/UID/StateDir), `lib/service-factory.nix` (Unit),
`config.medinix.manifest` (Endpunkte), `config.medinix.ntfy` (Alarme, optional).

Liest **nicht**: die Dienste selbst. Gatus kennt nur, was im Manifest steht.

### 6. Prüfen

```bash
systemctl show gatus -p User -p DynamicUser -p StateDirectory
ss -ltnp | grep 5820
curl -sI http://127.0.0.1:5820/
```

Erwartet: `DynamicUser=no`, ein Listener auf 5820, HTTP-Antwort der Weboberfläche.
`User` und `StateDirectory` müssen zum Registry-Eintrag passen.

### 7. Offene Fragen

- **ungeprüft:** ob `585-exporters` die Gatus-Metriken (`metrics = true`) tatsächlich
  abholt. Gegenprobe: Exporter-Port abfragen und im Metrik-Text nach `gatus` suchen.
- **ungeprüft:** ob die JSON-API (`/api/v1/…`) in der ausgelieferten Gatus-Version
  denselben Pfad hat. Gegenprobe: `curl` gegen den Pfad, Statuscode prüfen.
- **ungeprüft:** ob `monitoring.healthPath` für alle aktiven HTTP-Dienste gesetzt ist.
  Die Assertion greift nur bei `type = "http"` **und** `enable`; ein Dienst mit
  `type = "none"` fällt still heraus.

## 583 runtime-guard

Hourly. Checks nftables VPN objects, `ss` for `0.0.0.0`/`::`/`*` on registry ports, VPN iface.
Fail → ntfy + exit 1.

Detection, not enforcement. The wall is 526. The unit has `CAP_NET_ADMIN` only to *read* nft.

## 584 post-boot watchdog

Once, 180s after boot. Restarts registry units only if `ActiveState=failed`. Not `inactive`. Not a continuous watchdog.

## 587 disk-health

Physical drive health monitoring using `smartd`.
- **Spindown preservation:** Uses `-n standby,q` to ensure smartd never spins up sleeping mechanical hard drives.
- **Alerting:** Calls `-M exec smartd-ntfy-alert` on disk failures (reallocated/pending sectors, errors) and forwards alerts directly to `581 ntfy` (`http://127.0.0.1:5810/alerts`).

## Agent notes

- Keep ntfy internal.
- Do not treat 583/584 as the VPN or firewall.
- No CrowdSec in this domain.
- Registry is the unit/port list.

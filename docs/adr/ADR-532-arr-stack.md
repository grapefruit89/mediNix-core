---
id: ADR-532
title: "Acquisition-Stack: Service-Isolation, deklaratives Recyclarr & Event-Provisioning"
domain: 53
status: active
complexity: 3
last_reviewed: 2026-11-27
tags:
  - acquisition
  - arr-stack
  - sonarr
  - radarr
  - prowlarr
  - recyclarr
  - provisioning
anchors:
  - single-source-of-truth
  - poka-yoke
  - site-reliability-engineering
  - least-privilege
  - defense-in-depth
links:
  adr: ADR-0000 (Dezimalrahmen), ADR-0010 (API vs Filesystem), ADR-521 (Secrets), ADR-570 (Storage)
supersedes: ["ADR-537", "ADR-538"]
---

# ADR-532: Acquisition-Stack — Service-Isolation, deklaratives Recyclarr & Event-Provisioning

## Kontext
Die Acquisition-Domäne (`53-acquisition`) bündelt alle Indexierungs- und Download-Automatisierungsdienste (Sonarr, Radarr, Prowlarr, Readarr, Lidarr). Die Herausforderung liegt im Dreiklang aus:
1. **Dienst-Isolation:** Jeder Dienst benötigt eigene UIDs/Ports und minimale Schreibrechte, muss aber Medien in eine gemeinsame Bibliotheksstruktur (`mediaRoot`, GID 5000) schreiben können.
2. **Qualitätsprofile & Formate:** Namensschemata und Custom Formats (TRaSH-Guides) dürfen nicht manuell in Web-GUIs gepflegt werden, um Konfigurationsdrift zu verhindern.
3. **API-Provisioning:** Viele Einstellungen (Download-Client-Anbindung, App-Registrierung in Prowlarr, SABnzbd-Kategorien) existieren nur in REST-APIs, nicht in Konfigurationsdateien.

## Entscheidung

### 1. Nativer Dienstbetrieb & UPG-Isolation (**`least-privilege`**, **`defense-in-depth`**)
- Jeder arr-Dienst läuft als nativer systemd-Dienst unter einer deterministischen UID (Isomorphismus: `UID = Port = Service-ID × 10`, z. B. Sonarr `5320`).
- Schreibzugriff auf die gemeinsame Medienbibliothek erfolgt ausschließlich über die primäre/sekundäre Gruppe `media` (GID 5000) mit `UMask = 0002` (bzw. `2775` SetGID auf den Zielordnern).
- Alle Dienste erben die gehärtete `profiles.stateful`-Baseline (`ProtectSystem = strict`, `ProtectHome = true`, `NoNewPrivileges = true`, isoliertes `StateDirectory`).
- API-Keys und Passwörter werden niemals in Config-Dateien geinlined, sondern zur Laufzeit via `systemd-creds` (`LoadCredentialEncrypted`) bereitgestellt.

### 2. Deklarativer Recyclarr-Sync (**`single-source-of-truth`**, **`poka-yoke`**)
- **Dienst 537 (`recyclarr`):** Qualitätsprofile, Release-Profile und Custom Formats werden **deklarativ im Git-Repository** gepflegt und über periodische systemd-Timer synchronisiert.
- **Upstream-Quelle:** Offizielle TRaSH-Guides (registriert nach ADR-0001).
- **Kein Klick-Drift:** Bei Neuinstallation oder Server-Wiederherstellung konvergieren alle arr-Instanzen automatisch auf den im Repository definierten Qualitätsstandard („Fernseher“, „Deutsch“, HEVC/AV1-Scores), ohne manuelle Klickarbeit.

### 3. Event-basiertes Oneshot-Provisioning (**`site-reliability-engineering`**)
- **Dienst 538 (`mediNix-provision`):** Die Vernetzung der Dienste (Sonarr/Radarr an Prowlarr, Download-Client-Keys, SABnzbd `[categories]`) erfolgt über ein zentrales Python-Tool (`arr-provision`).
- **Zero-Polling:** Anstelle von seriellen `sleep`-Warteschleifen nutzt `arr-provision` einen kernel- und journal-eventbasierten Readiness-Reaktor (`selectors.EpollSelector` + `journalctl --follow`), der sofort reagiert, sobald ein Dienst bereit ist.
- **Demarkationslinie (ADR-0010):** Keine direkten SQLite-Schreibzugriffe gegen laufende Dienste. Die Konfiguration erfolgt streng idempotent über die offiziellen REST-APIs.
- **Idempotenz:** Ein Flag-File (`/var/lib/mediNix-state/provisioned`) markiert den erfolgreichen Abschluss.

## Konsequenzen
- **Reproduzierbarkeit:** Der gesamte Acquisition-Stack fährt nach einem Deployment vollautomatisch hoch, bindet Indexer und Downloader ein und importiert Qualitätsprofile.
- **Sicherheit:** Keine Secrets im Nix-Store; minimale Rechte für jeden Einzelprozess.
- **Wartbarkeit:** Alle Acquisition-Module (`532` bis `538`) referenzieren diesen einheitlichen Architekturvertrag.

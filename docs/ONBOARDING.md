---
id: "ONBOARDING"
title: "mediNix-core — Architektur & Onboarding Guide"
domain: 50
status: active
complexity: 2
last_reviewed: 2026-12-29
tags:
  - architecture
  - onboarding
  - invariants
  - security
links:
  adr: ADR-0000
---

# mediNix-core — Architektur & Onboarding Guide

## 0. Einstieg in 5 Minuten

1. **Was ist mediNix?** Ein containerfreier, deklarativer NixOS-Media-Stack mit host-agnostischem Core: Architektur und Regeln stehen hier in den Abschnitten 1–7, die Site-/Hardware-Werte kommen aus dem Host-Wrapper.
2. **Wo steht was?** Aufgabe → Dateien: [NAVIGATION.md](NAVIGATION.md); Frage → Ort: [INDEX.md](INDEX.md); Gesetz/Profil: [gesetz/00-gesetz.md](gesetz/00-gesetz.md); Entscheidungen: [adr/llm-index.json](adr/llm-index.json); Projektstand: [SCRATCHBOARD.md](../SCRATCHBOARD.md).
3. **Im Notfall:** [RUNBOOK.md](RUNBOOK.md) §3/§5 und `medinix triage <bereich|service|symptom>`.
4. **Host anbinden:** [ADMIN-HANDOFF.md](ADMIN-HANDOFF.md) (Publish-Don't-Apply, Tri-State, minimale Host-Integration).

### Lesereihenfolge mit Zeitbudget (#46)

| Budget | Lesen | Danach kannst du |
|---|---|---|
| 5 Min | Dieser Abschnitt §0 + [`../README.md`](../README.md) Leitgedanken | Sagen, was mediNix ist und wo was steht |
| 30 Min | [`../AGENTS.md`](../AGENTS.md) + [`INDEX.md`](INDEX.md) + [`NAVIGATION.md`](NAVIGATION.md) | Eine Aufgabe dem richtigen Ort zuordnen, Regeln kennen |
| 2 Std | [`gesetz/00-gesetz.md`](gesetz/00-gesetz.md), [`adr/llm-index.json`](adr/llm-index.json), [`RELEASE-POLICY.md`](RELEASE-POLICY.md) | Entscheidungen begründen statt raten |
| Bei Bedarf | [`RUNBOOK.md`](RUNBOOK.md), [`EMERGENCY-RECOVERY.md`](EMERGENCY-RECOVERY.md), [`../CONTRIBUTING.md`](../CONTRIBUTING.md) | Betrieb, Notfall, erster PR |

Generierte Spiegel (`map.md`, `_MANIFEST.tsv`, `_MAP.md`, Ordner-`AGENTS.md`,
`NAVIGATION-INDEX.md`, `_`-Dateien) nie von Hand editieren — Quelle ändern
und generieren (siehe README „Repository-Struktur“).

### Erster sicherer PR (Verständnis-Beweis)

1. Kleines, reversibles Thema aus einem Issue wählen (Doku oder Gate),
   kein Architektur-/Security-Umbau als Erstling.
2. Vorher: `bash tools/verify.sh --fast` grün als Baseline notieren.
3. Änderung plus Test/Negativtest; `CHANGELOG.md` unter Unreleased
   eintragen; PR mit `Refs #<nr>` (kein automatisches Schließen).
4. Nachher: dieselben Gates grün, Diff klein, Rücknahme im PR genannt.
   Wer das einmal durch hat, kennt Einstieg, Gates und Review-Weg.

### Komplexitätsbudget

Neue Norm, neues Modul oder neue Schicht nur mit **Falsifikator** (welcher
Test/Gate wird rot, wenn die Regel bricht?) und **Einstiegs-Doku** (wo liest
ein Neuer das in der Lesereihenfolge oben?). Ohne beides ist es kein
Fortschritt, sondern Bus-Faktor-Schuld (#46). Vorhandene schmale
Mechanismen schlagen neue Abstraktion.

### Notfall zuerst

Host kaputt → [`EMERGENCY-RECOVERY.md`](EMERGENCY-RECOVERY.md);
Dienst down → [`RUNBOOK.md`](RUNBOOK.md) §3/§5;
schlechtes Update → Rollback in [`RELEASE-POLICY.md`](RELEASE-POLICY.md) §9;
Credential verloren → [`RUNBOOK.md`](RUNBOOK.md) §10.
Host-spezifische Pfade/Zugänge stehen nie hier, nur in der privaten
Host-Schicht.

Willkommen bei `mediNix-core`. Dieses Repository ist kein herkömmliches "Docker-Compose-Ersatzlager", sondern eine **containerfreie, deklarative, dendritisch organisierte Linux-Plattform**.

Bevor du Änderungen vornimmst oder neue Dienste anlegst, musst du die folgenden Grundgesetze verstehen. Verletzungen dieser Gesetze führen zu Compile-Time-Abbrüchen durch NixOS-Assertions.

---

## 1. Die Goldenen Gesetze (Invariante Architektur)

1. **Zero Containers:** 
   Wir nutzen weder Docker, Podman noch Container-Bridges. Dienste laufen als native systemd-Services mit strikten Härtungsprofilen (`ProtectSystem=strict`, `DynamicUser` oder dezimale UIDs, systemd-Sandboxing).
2. **Dezimalrahmen (Single Source of Truth):**
   Jeder Dienst besitzt eine deterministische Modul-ID `5xx`, deklariert als `num` im eigenen Dienstmodul (`medinix.manifest.<name>`, keine Registry-Datei):
   - `Port = UID = Modul-ID × 10` (z. B. Sonarr: ID 532 -> UID 5320 -> Port 5320).
   - Manuelle, willkürliche Portvergaben sind strikt verboten.
3. **Drop-a-File (Pub/Sub via Manifest):**
   Ein Dienst registriert sich über `config.medinix.manifest.<svc>`.
   Konsumenten (Caddy für Ingress, Gatus für Monitoring, VictoriaMetrics-Exporter, Landingpage) lesen **ausschließlich** das Manifest (`schemaVersion = 1`). Ein Dienst wird gelöscht, indem seine Datei entfernt wird – es bleiben keine Restkonfigurationen zurück.
4. **Keine Network Namespaces (`netns`):**
   Network Namespaces (`PrivateNetwork=true`, veth-Pairs) sind verboten (ADR-0011). VPN-Confinement erfolgt ausschließlich über UID-basiertes nftables-Routing (`meta skuid`).
5. **ADR-0010 (Boot-Seeds vs. REST-API):**
   - **Dateisystem / Seeds:** Nur für Boot-Infrastruktur (Ports, DB-Pragmas, Wizard-Bypässe wie `system.xml`).
   - **REST-API:** Für die Fachlogik (Bibliotheken, User, Root-Folders). Niemals direkte SQL-Eingriffe in laufende Datenbanken!

---

## 2. Der Host-Vertrag (`medinix.host.*`)

`mediNix-core` ist ein Service-Modul. Es schreibt dem Host weder Zeitzone, Tastaturlayout noch MOTD vor. 
Für die Außenanbindung verlangt es lediglich:

```nix
medinix.host = {
  domain = "example.invalid";      # Pflicht: Valide Unicast-Domain
  adminEmail = "admin@example.invalid";   # Pflicht: Valide E-Mail für ACME/Let's Encrypt
};
```

---

## 3. Das VPN-Confinement (SABnzbd & Usenet)

* **SABnzbd (UID 5390)** ist der **einzige** Dienst, der durch das WireGuard-VPN geroutet wird.
* Es gibt kein Torrenting und keine anderen VPN-Dienste im System.
* **Localhost-Bypass:** SABnzbd lauscht auf `127.0.0.1:5390`. Lokaler Traffic (`lo`) ist vom VPN ausgenommen, damit Sonarr/Radarr die API ungehindert steuern können.
* **Kernel-Routing:** `networking.firewall.checkReversePath` muss auf `"loose"` stehen, um asymmetrische Drops im WireGuard-Rückpfad zu verhindern.
* **DNS-Leak-Schutz:** SABnzbd erhält eine isolierte `resolv.conf`, die ausschließlich die VPN-DNS-Server nutzt.

---

## 4. Secrets einrichten (TPM2-Workflow)

Alle Secrets werden mit **TPM2 verschlüsselt** und als `.cred`-Dateien gespeichert.
Die `.cred`-Dateien können ins Git-Repo — sie sind ohne dieses spezifische TPM wertlos.

### Workflow
```bash
# 1. Secret als Plaintext vorbereiten (nur kurz, dann shredden)
echo "mein-secret-wert" > /tmp/secret.txt

# 2. Mit TPM verschlüsseln
systemd-creds encrypt --with-key=tpm2+host \
  /tmp/secret.txt \
  /var/lib/systemd/credential.d/mediNix-secret.cred

# 3. Plaintext sicher löschen
shred -u /tmp/secret.txt

# 4. In der Konfiguration referenzieren (nie den Klartext!)
```

### INV-SECRET (Build-Zeit-Garantie)
Kein Secret-Pfad darf im Nix-Store liegen (`/nix/store/...`). `591-cross-domain.nix` prüft das via `INV-SECRET`-Invariante. Ein Verstoß bricht den Build sofort ab.

---

## 5. Stateful Data & SQLite-Schutz (`/var/lib`)

NixOS-Generationen rollen ausschließlich `/nix/store`, `/etc` und Pakete zurück, niemals mutable Daten in `/var/lib`.

* **Lokaler Host-Speicher Pflicht:** Alle Datenbanken und Anwendungs-States (`/var/lib/${service}-${port}`) verbleiben strikt auf lokalem Host-Speicher (NVMe/SSD, ext4/Btrfs/ZFS). Das Auslagern von `/var/lib` auf NFS-, SMB- oder FUSE-Shares ist architektonisch untersagt (SQLite-Locking-Bugs).
* **Snapshotfähiges Dateisystem empfohlen:** Für produktive Hosts wird Btrfs (mit Subvolumes) oder ZFS (mit `compress=zstd`) empfohlen, um State vor Schema-Upgrades atomar zu sichern.
* **Keine Live-Rsync-Backups:** SQLite-Datenbanken dürfen im laufenden Betrieb niemals mit partiellem `rsync` kopiert werden, sondern über atomare Dateisystem-Snapshots (`btrbk`/`syncoid`) oder SQLite-Online-Dump-Hooks.

---

## 6. Service-Packaging-Hierarchie

1. **Primärstandard (Prio 1):** Alle Kern- und Mediendienste (Jellyfin, *arr, SABnzbd, Caddy, Gatus, Pocket ID) laufen ausnahmslos als native Nixpkgs-Pakete direkt unter systemd.
2. **Keine Container-Ausnahme:** Auch `virtualisation.oci-containers` ist verboten — eine Assertion in `500-host-baseline.nix` bricht die Eval, wenn dort Container deklariert sind. Ein Dienst ohne natives Paket wird als Nix-Paket gebaut oder nicht aufgenommen; es gibt keinen Container-Umweg.
3. **Docker & nspawn verboten:** Weder `virtualisation.docker.enable` noch `containers.<name>` sind in mediNix erlaubt.

---

## 7. GitOps-Architektur & Deployment-Entkopplung

`mediNix-core` ist ein portables Modul ohne feste Deployment-Zwänge:
* **Entkopplung:** Wie der Host deployt wird (Push via `nixos-rebuild --target-host` / `colmena` oder Pull via `comin`), entscheidet die Host-Konfiguration außerhalb dieses Repositories.
* **Fail-Closed vor dem Push:** Vor jedem Commit/Push muss der Code syntaktisch und per Flake-Check validiert sein.
* **CLI-Discovery:** Metadaten des gesamten Manifests können jederzeit per Flake-App abgefragt werden:
  ```bash
  nix run .#manifest-json | jq .
  ```

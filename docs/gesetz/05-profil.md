---
title: Profil des Dezimalrahmens
status: active
type: specification
projektname: "mediNix"
tags: [dezimalrahmen, profil, verordnung, parameter, nixos]
summary: "Profil zum Dezimalrahmen: die Werte, die das Gesetz (00-gesetz.md) offen lässt. Projektziffer, Dekaden-, Blatt- und Ordnernamen, Ableitung, Kopfschema, Ankergrammatik und Sektionszuordnung. Enthält Zahlen und Namen — deshalb steht es nicht im Gesetz."
sections:
  - "0. Zweck und Rang"
  - "1. Herkunft der Werte"
  - "2. Raum"
  - "3. Dekaden: Rolle und Ordner"
  - "4. Ableitung"
  - "5. Kopfschema"
  - "6. Ankergrammatik"
  - "7. Dateikategorien"
  - "8. Sektionszuordnung"
  - "9. Berechnete Werte"
  - "10. Freigabe"
anchors: [single-source-of-truth, data-over-code, design-by-contract]
updated: 2026-12-19
---

# Profil des Dezimalrahmens

## 0. Zweck und Rang

Dieses Profil füllt die Parameter, die `00-gesetz.md` nach Art. 11 verlangt. Es
enthält **nur Daten**: Zahlen, Namen, Tabellen, Muster. Es enthält **keine Regeln** —
jede Regel steht im Gesetz.

Das Profil ist nach Art. 11 Abs. 3 erst verbindlich, wenn §10 freigegeben ist. Bis dahin
ist es ein Vorschlag, und der Vollzug muss GELB melden.

---

## 1. Herkunft der Werte

Kein Wert ist zufällig. Jeder ist eine **Entscheidung dieser Ablage** und wird hier normativ:

| Wert | Herkunft | Normativ in |
|---|---|---|
| Projektziffer `5` | Dezimalidee, Entscheidung 2026-11-28 | §2 |
| Dekaden- und Blattmengen | Entscheidung 2026-11-30 | §2 |
| Rollennamen | Entscheidung 2026-11-30 | §3 |
| Ordnernamen | aus der Rolle abgeleitet | §3 |
| Ableitungsfaktor `10` | Dezimalidee, Entscheidung 2026-11-28 | §4 |
| Kopffelder | Entscheidung 2026-11-30 | §5 |
| Ankergrammatik | Entscheidung 2026-11-30 | §6 |
| Dateikategorien | Entscheidung 2026-11-30 | §7 |
| Sektionszuordnung | Entscheidung 2026-11-30 | §8 |

**Fremder Code ist keine Quelle.** Die Dezimalidee stammt aus einem externen ADR; normativ
wird sie erst durch dieses Profil. Jene Datei ist Anschauungsmaterial (siehe `QUELLEN.md`)
und wird weder gemessen noch als Vorlage kopiert.

## 2. Raum

```yaml
identitaetsquelle: "registry"  # einzige Deklarationsquelle der Dienstnummern (Art. 1 Abs. 4) — Header/Manifeste sind geprüfte Spiegel
projektziffern: [5]          # P — genau eine
dekaden:      [1,2,3,4,5,6,7,8]   # D — Identitätsträger
blaetter:     [1,2,3,4,5,6,7,8,9] # B
struktur_dekaden:  [0,9]      # D — strukturell: Ordner und Anker, keine Identitaet
struktur_blaetter: [0]        # B — Dekaden-Datei ohne Identitaet (520, 570)
```

Dekade 0 und 9 sind **strukturell**: Sie tragen Registry, Engine und Prüfungen, aber
keine Dienst-Identität. Sie stehen deshalb nicht in `dekaden`, wohl aber in
`dekadenrollen`.

---

## 3. Dekaden: Rolle und Ordner

Es gibt **einen** Namensraum: der Anker in der Datei trägt die **Rolle**, der Ordner trägt
denselben Namen mit der Dekadenziffer davor. Zwei Namen für dieselbe Dekade wären ein
zweites Vokabular und damit ein zweiter Ableitungsort (Art. 2 Abs. 2).

| D | Rolle (Anker) | Ordner |
|:---:|---|---|
| 0 | `foundation` | `50-foundation` |
| 1 | `access` | `51-access` |
| 2 | `security` | `52-security` |
| 3 | `ingestion` | `53-ingestion` |
| 4 | `processing` | `54-processing` |
| 5 | `core` | `55-core` |
| 6 | `player` | `56-player` |
| 7 | `maintenance` | `57-maintenance` |
| 8 | `observability` | `58-observability` |
| 9 | `guardrails` | `59-guardrails` |

Dekade 0 und 9 sind **strukturell**: Ordner und Anker, keine Dienst-Identität — kein Port,
keine UID. Ein Umbenennen eines Ordners ist damit eine **Datenänderung** in diesem Profil,
keine Gesetzesänderung.

**Konsequenz aus Art. 4:** Der Anker trägt die Rolle, der Ordner den Ordnernamen. Beide
kommen aus dieser Tabelle.

**Rollen, nicht Medien.** Dekaden ordnen fachliche Verantwortung, nicht Implementierungsart.
Eine Dekade darf vorübergehend leer/reserviert sein; `54-processing` ist derzeit ohne eigene
Module (SABnzbd in `53-ingestion`, Mover in `57-maintenance`). Ausführbare Artefakte ohne
eigene Dienstidentität (Skripte, CLIs, Runtime-Werkzeuge) gehören nicht in die Dekaden,
sondern außerhalb des Dezimalbestands unter `scripting/{runtime,eval,github}/` (Profil §7).

---

## 4. Ableitung — von der Nummer bis in die Sektion

Ausgangsbasis ist ADR-0000 §4. Die Kette hat fünf Schritte und endet nicht beim Prozess,
sondern beim Anker der Datei.

### 4.1 Die fünf Prozesswerte

| Größe | Formel | Beispiel `532` | Band | Herkunft |
|---|---|---|---|---|
| Port | `num × 10` | `5320` | `5xx0` | ADR §4 |
| UID | `num × 10` | `5320` | `5xx0` | ADR §4 |
| Primäre GID (UPG) | `num × 10` | `5320` | `5xx0` | ADR §4 |
| Gemeinsame Projekt-GID | `P × 1000` | `5000` | `P000` | ADR §4 |
| Loopback-Adresse | `127.0.(P·10+D).B` | `127.0.53.2` | – | **beschlossen** (Befund B-1) |

**Zur Loopback-Zeile.** `P` ist die Projektziffer, `D` die Dekade und `B` das Blatt der
dreistelligen Nummer. Die Adresse liegt im Loopback-`/24` der Dekade. Die Realisierung
ist transportabhängig: `tcp` bindet an Adresse und abgeleiteten Port, `uds` nutzt den
Socket `/run/${name}/${name}.sock`, `none` hat keinen Endpunkt. Die konkrete Umsetzung
steht in `5-medinix-core/lib/framework.nix` (`deriveIdentity`/`deriveService`).

### 4.2 Die drei Ablagewerte

| Größe | Formel | Beispiel `532` | Herkunft |
|---|---|---|---|
| Ordner | `ordnernamen[D]` | `53-ingestion` | Profil §3 |
| Datei | `<num>-<name>.nix` | `532-sonarr.nix` | Ist |
| Sektion | `# _<D> <rollen[D]>` | `# _3 ingestion` | Profil §6 |

### 4.3 Die Kette in einem Bild

```
num 532
 ├─ P = 5  →  gemeinsame GID  5000
 ├─ D = 3  →  Ordner          53-ingestion
 │           Sektion         # _3 ingestion
 │           IP              127.0.53.2
 └─ B = 2  →  Datei           532-sonarr.nix
             derivedPort     5320
             UID / UPG       5320
```

Dieselbe Ziffer `D` bestimmt **zwei** Dinge: den Ordner im Repository und die Sektion in
der Datei. Das ist die Dendritik — eine Verzweigung, dreimal angewandt.

### 4.4 Weitere abgeleitete Werte

```yaml
ableitungsfunktion: "deriveIdentity"  # der eine numerische Ort (Art. 2)
ableitungseingaben: ["name", "num", "projectDigit"]  # erlaubte Eingaben (Art. 2 Abs. 2)
ableitung:                            # Wert → (Eingaben, Vorschrift), Art. 2 Abs. 3
  derivedPort:  { eingaben: ["num"], vorschrift: "num * 10" }
  uid:          { eingaben: ["num"], vorschrift: "num * 10" }
  primaryGid:   { eingaben: ["num"], vorschrift: "num * 10" }
  sharedGid:    { eingaben: ["projectDigit"], vorschrift: "projectDigit * 1000" }
  ip:           { eingaben: ["num", "projectDigit"], vorschrift: "127.0.(P·10+D).B" }
  baseStateDir: { eingaben: ["name"], vorschrift: "/var/lib/${name}" }
  decadeIndex:  { eingaben: ["num"], vorschrift: "(num / 10) mod 10" }
  leafIndex:    { eingaben: ["num"], vorschrift: "num mod 10" }
  decadeName:   { eingaben: ["num"], vorschrift: "Tabelle decadeNames" }
  exporterPort: { eingaben: ["num"], vorschrift: "8000 + num" }
realisierung:                         # transport-/zustandsabhängige Sicht (deriveService)
  funktion: "deriveService"
  felder: [id, unitName, num, transport, stateMode, realization, port, stateDir, runtimeDir, udsPath, udsUrl, endpoint, uds_socket, uds_path, uds_url]
  port:     "tcp → derivedPort; uds|none → null"
  stateDir: "stateful → baseStateDir; stateless → null"
  endpoint: "tcp → {ip, port}; uds → /run/${name}/${name}.sock; none → null"
```

### 4.5 Weitere Ableitungsorte

Es gibt keinen zweiten numerischen Ort. Die Formel steht in
`5-medinix-core/lib/framework.nix` (`deriveIdentity`; `deriveService` ist die
transportabhängige Realisierung derselben Identität, kein zweiter Rechenort).
Ein zweiter Ort ist ein Verstoß — auch ein Options-Default, der die Rechnung wiederholt,
auch ein Ressourcen-Literal. A2 meldet ihn mit Datei und Zeile.

### 4.6 Vierter Schritt: Dekade → Gruppe

Die Dekade leitet nicht nur Ort und Sektion ab, sondern auch die **Gruppenmitgliedschaft**.

| Eingabe | Regel |
|---|---|
| `needsSharedGroup = true` im Manifest | Dienstkonto erhält `media` (GID `P × 1000`) als **Supplementary**gruppe |
| sonst | keine gemeinsame Gruppe (Least Privilege, D5) |

**Grenze:** Die gemeinsame GID ist **nie** Primärgruppe (UPG bleibt `num × 10`). Keine
Dekadenliste: Die Engine liest nur `needsSharedGroup` aus dem Manifest
(`501-decimal-engine.nix`, `requiresMediaGroup`).

### 4.7 Fünfter Schritt: Dekade → Anker des Identitätsträgers

Der Block, der die Dienstidentität ausmacht (Unit, Konto, Delegationsaufruf), trägt die
**Dekade des Dienstes** — die Zehnerstelle seiner Nummer. Er trägt nicht pauschal `_5`.

| Datei | `num` | Träger-Anker |
|---|---:|---|
| `5-medinix-core/51-access/511-caddy.nix` | 511 | `_1 access` |
| `5-medinix-core/53-ingestion/539-sabnzbd.nix` | 539 | `_3 ingestion` |
| `5-medinix-core/55-core/551-jellyfin.nix` | 551 | `_5 core` |

Daraus folgt: Eine Datei hat höchstens einen Trägeranker, der ihre eigene Dekade trägt.
Alle weiteren Anker sind Querschnitt (§8). **Sammelträger (Factory):** Eine Datei darf in
`provides` mehrere Dienstidentitäten führen (z. B. `531-core-arrs` für `sonarr`, `radarr`,
`prowlarr` oder `534-extended-arrs` für `readarr`, `lidarr`); jede Identität wird in genau
einer Datei beansprucht, die Nummern kommen aus der Registry.

---

## 5. Kopfschema

Pflichtfelder in jeder Datei (sechs; `num` zusätzlich bei `kind: module`):

| Feld | Form | Pflicht |
|---|---|:---:|
| `id` | String, kebab-case (`a-z0-9-`), Muster unten | ja |
| `kind` | `module` \| `library` \| `tool` \| `data` \| `doc` | ja |
| `num` | Ganzzahl 100–999 | bedingt |
| `title` | String, nicht leer | ja |
| `status` | `active` \| `draft` \| `archived` | ja |
| `anchors` | 1–4 Bezeichner aus `docs/anchors/` | ja |
| `upstream` | `github:<owner>/<repo>` \| `https://…` \| `intern` | ja |
| `changelog` | URL der Changelog-Seite (genau, nicht geraten) | bedingt |
| `version_source` | `nixpkgs` \| `github-release` \| `pypi` \| `other` | bedingt |
| `links` | Liste von URLs (`https://…`), 0–8, ohne Dubletten | nein |
| `provides` | Liste von Identitäten | nein |
| `requires` | Liste von Identitäten | nein |
| `package` | nixpkgs-Attribut, `^[A-Za-z0-9._-]+$` | nein |
| `unit_producer` | Identität (kebab-case) — Erzeuger der Unit, wenn nicht der Träger | nein |
| `account_producer` | Identität (kebab-case) — Erzeuger des Kontos, wenn nicht der Träger | nein |

**Die Muster sind hier die Quelle** — der Prüfer liest sie, er führt keine eigene Liste
(Art. 5 Abs. 2). Fehlt hier ein Muster, ist das Profil unvollständig und der abhängige Artikel meldet
GELB (Art. 10 Abs. 8).

```yaml
kopfmuster:
  id: '^[a-z0-9][a-z0-9-]*$'
  kind: '^(module|library|tool|data|doc)$'
  num: '^[1-9][0-9]{2}$'
  title: '^\S.*$'
  status: '^(active|draft|archived)$'
  upstream: '^(intern|github:[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+|https?://\S+)$'
  changelog: '^https?://\S+$'
  version_source: '^(nixpkgs|github-release|pypi|other)$'
  links: '^https?://\S+$'
  package: '^[A-Za-z0-9._-]+$'
  unit_producer: '^[a-z0-9][a-z0-9-]*$'
  account_producer: '^[a-z0-9][a-z0-9-]*$'
kopfzahlen:
  anchors: [1, 4]
  links: [0, 8]
changelog_formen: ["changelog.md", "changelog.rst", "changelog.txt", "changelog",
                   "changes.md", "changes", "news", "news.md", "release-notes", "releases"]
```

**Reihenfolge:** genau diese Tabelle, von oben nach unten. Unbekannte oder doppelte
Schlüssel sind ein Verstoß. Ein gesetzter optionaler Schlüssel braucht einen Wert; eine
leere Liste (`[]`) ist ein gültiger Wert („keine Einträge"), ein leerer String nicht.

**`version_source` — was der Wert steuert, nicht was das Programm ist:**

| Wert | Vergleichsmechanismus |
|---|---|
| `nixpkgs` | Version gegen das nixpkgs-Attribut `package`; ohne `package` gegen den NixOS-Release (`changelog`) |
| `github-release` | Version gegen den neuesten GitHub-Release/Tag von `upstream` |
| `pypi` | Version gegen PyPI (Mechanismus noch nicht gebaut) |
| `other` | kein automatischer Vergleich, nur die Quelle |

Die Werte benennen **nicht** die Sprache. `go` und `python` sind Implementierungen; ob die
Version aus nixpkgs, GitHub oder PyPI kommt, ist die prüfbare Frage. Beides in ein Feld zu
werfen wäre nicht messbar.

**Bedingt Pflicht:** `num` muss gesetzt sein, sobald `kind: module` ist; alle anderen `kind`-Werte tragen kein `num`. `changelog` **und** `version_source` müssen gesetzt sein, sobald `upstream` nicht `intern` ist.
`package` bleibt optional; es ist der nixpkgs-Attributname, wenn es genau eines gibt.
Die URL endet auf eine Changelog-Form: `CHANGELOG.md`, `CHANGELOG.rst`, `CHANGELOG.txt`, `CHANGELOG`,
`CHANGES.md`, `CHANGES`, `NEWS`, `NEWS.md`, `release-notes` oder `releases`.

**`anchors` sind semantische Hinweise**, kein Bestandteil der technischen Identität und keine
Sicherheitsgrenze: sie steuern kein Verhalten, sie aktivieren Wissen. Deshalb ist ein
unbekannter Anker GELB („nicht verifiziert") und kein Fehler.

**Upstream-Form:** `intern`, `github:<owner>/<repo>` oder `https://…`. Platzhalter
(`example.com`, `example.org`, `localhost`) sind ein Verstoß.

**Abgeleitet, nicht im Kopf:** `domain` und `folder` folgen aus `num` und dem Profil;
`_MAP.md` zeigt `Geaendert (mtime)` — das ist die **technische** Änderungszeit der Datei,
keine fachliche Prüfung. Ein fachliches Prüfdatum gibt es nicht. Die Nummer wird in der Registry (`identitaetsquelle`)
deklariert; Kopf, Dateiname und Manifest sind geprüfte Spiegel (Art. 1 Abs. 4–5) und werden
gegeneinander verglichen. Der Dateiname trägt sie als Namensbestandteil.

---

## 6. Ankergrammatik

```yaml
ankergrammatik: '^\s*#\s+_([0-9])\s+([a-z][a-z-]*)\s*$'
```

- Ziffer: `0`–`9`.
- Rollenname: aus §3, exakt, klein geschrieben.
- Der Anker steht allein auf seiner Zeile.
- Kein Anker im Gerüst (Art. 8 Abs. 5).

**Die neue Welt trägt den Anker ab der ersten Datei.** Es gibt keinen Bestand ohne Anker:
die Ankergrammatik ist Prüfgegenstand von A8, nicht ein Ziel für später.

**Gerüstgrenze (Art. 8 Abs. 9).** Die Grenze zwischen Gerüst und sektioniertem Körper
folgt aus der Funktion der Teile, nicht aus der Einrückung. Der Prüfer erkennt das
Konfigurations-Attributset unabhängig von der Formatierung; ist keines erkennbar, meldet
A8 **GELB** („Gerüst nicht erkennbar"), nicht GRÜN. `nixfmt` bleibt der Formatierer des
Bestands (an `521-creds.nix` geprüft).

**`let` und Sektionen (Art. 8 Abs. 8 und 9).** Das Gerüst darf `let`-Ausdrücke tragen;
deren Bindungen sind lokal und gehören keiner Sektion. Im sektionierten Körper ist ein
`let` unzulässig. Die Grenze bestimmt Art. 8 Abs. 9, nicht dieses Profil. Die Prüfung zählt
nur echte `let`-Token: Kommentare (`#`, `/* */`) und Stringinhalte (`"…"`, `''…''`) lösen
keinen Verstoß aus. **A9 prüft die Bindungen im Gerüst nicht** — das ist eine Grenze, keine
Zusage.

---

## 7. Dateikategorien

Die Kategorie folgt aus der **Struktur**, nicht aus dem Dateinamen. Die neue Welt kennt
zwei Kategorien und eine Ausschlussklasse:

| Kategorie | Erkennung | Pflichtanker | SektionenErlaubt |
|---|---|---|:---:|
| `modul` | Kopf führt `provides` — die Datei trägt eine oder mehrere Dienstidentitäten | **Pflicht: Trägeranker `_<D>` der eigenen Nummer (`traeger`)** | ja |
| `factory` | Kopf führt mehrere `provides` (Sammelträger, z. B. 531) | **Pflicht: Trägeranker `_<D>` (`traeger`)** | ja |
| `grundlage` | kein `provides`; Nummer in Strukturdekade (`0`, `9`) oder Blatt `0` | keiner | ja |
| `plattformmodul` | technisches Modul ohne Dienstidentität (z. B. Host-, Policy-, Guardrail-Helfer) | keiner | ja |
| `betriebsjob` | Oneshot/Timer ohne eigene Dienstidentität | keiner | ja |
| `exporter` | abgeleitete Exporter-Identität (`exportarr-*`) | keiner | ja |
| `bibliothek` | `kind: library`/`tool`, keine Identität | keiner | nein |
| `ausserhalb` | liegt nicht im Bestand: Werkzeug, Archiv, Dokumentation | — | nein |

```yaml
dateikategorien:                     # Kategorie → (Pflichtanker, SektionenErlaubt)
  modul:          { pflichtanker: traeger, sektionen_erlaubt: true }
  factory:        { pflichtanker: traeger, sektionen_erlaubt: true }
  grundlage:      { pflichtanker: null, sektionen_erlaubt: true }
  plattformmodul: { pflichtanker: null, sektionen_erlaubt: true }
  betriebsjob:    { pflichtanker: null, sektionen_erlaubt: true }
  exporter:       { pflichtanker: null, sektionen_erlaubt: true }
  bibliothek:     { pflichtanker: null, sektionen_erlaubt: false }
  ausserhalb:     { pflichtanker: null, sektionen_erlaubt: false }
```

**Regeln:**

1. **Pflichtanker scharf (Phase 4, #233):** `modul`/`factory` tragen zwingend
   den Trägeranker `_<D>` der eigenen Nummer (`pflichtanker: traeger`); fehlt er
   — oder fehlt einer Datei des Bestands jeder Anker — ist das ein Verstoß und
   das Gate (`sektionen.py --check`) rot. `sections_baseline` in
   `tools/gate-policy.json` ist leer eingefroren und darf nur schrumpfen
   (Wachstum ist rot). Wenn ein Anker gesetzt ist, gelten Grammatik, Rolle und
   nichtleere Sektion.
2. Eine **leere** Sektion ist immer ein Verstoß (Art. 8 Abs. 4). Eine vorhandene
   ist in Kategorien mit `SektionenErlaubt = ja` zulässig, auch in `grundlage`,
   weil dort kein eigener Pflichtanker besteht (mindestens ein Anker je Datei
   des Bestands bleibt nach Regel 1 Pflicht).
3. Eine Datei, die in keine Zeile der Tabelle fällt, ist ein Verstoß.
4. Die Ausschlussklasse ist **kein** Freibrief: sie umfasst nur, was außerhalb des
   Bestands liegt.
5. Die **Wurzel des Bestands** trägt nur Dekadenordner. Ausnahme sind Dokumente mit
   durchgehend groß geschriebenem Namensstamm (`AGENTS.md`, `README.md`, `MAP.md`), der
   Moduleinstieg `default.nix` sowie die Nicht-Modul-Ordner `lib/` und `tools/` sowie `host-examples/` (Host-Konfigurationsbeispiele, keine Core-Module).
   Deren `.nix`-Dateien tragen `kind: library` beziehungsweise `kind: tool`, kein `num`
   und keinen Anker. Die Dokumente `00-gesetz.md` und `05-profil.md` in `50-foundation/` sind
   Bestandteil der Verfassung (Art. 11) und keine Module.

   Ausführbare Werkzeuge und Skripte ohne Dienstidentität sind keine Module und liegen
   außerhalb des Dezimalbestands unter `scripting/{runtime,eval,github}/`; ein Manifest
   ordnet jedes Artefakt einem Eigentümer zu. Dekaden tragen fachliche Verantwortung, keine
   Implementierungsart.

## 8. Sektionszuordnung

Zulässige und unzulässige Konstrukte je Anker. Die Liste ist eine **Zuordnung**, keine
Empfehlung: Was in der rechten Spalte steht, darf nicht im Anker stehen.

| Anker | Rolle | Zulässig (Einschluss) | Unzulässig (Ausschluss) |
|:---:|---|---|---|
| `_0` | foundation | `options`, `medinix.foundation`, `medinix.identitaeten` | Laufzeitdienste, Firewall, Secrets |
| `_1` | access | `medinix.ingress`, `medinix.authProxyPresent`, `security.acme` | `users`, Capabilities, Credentials |
| `_2` | security | `users`, `groups`, `security`, `networking`, `boot`, `medinix.security`, `medinix.secrets`, `medinix.vpn`, `environment` | App-Fachkonfiguration, Ingress-Domains, Trägerdienste |
| `_3` | ingestion | `medinix.ingestion` | Transcoding, Ausgangs-APIs |
| `_4` | processing | `medinix.processing` | Dienst-Aktivierung, Backup-Timer |
| `_5` | core | `medinix.core` | Ingress, Firewall, Assertions |
| `_6` | player | `medinix.player` | interne Datenbankpfade, UPG-Definitionen |
| `_7` | maintenance | `medinix.maintenance`, `medinix.knownStateDirs`, `systemd.tmpfiles` | Ingress, Monitoring-Endpunkte |
| `_8` | observability | `medinix.observability` | Fachlogik, Secret-Bereitstellung |
| `_9` | guardrails | `assertions`, `warnings` | jede Ressourcen-Erzeugung |

**Träger- und Service-Schlüssel.** `medinix.manifest`, `medinix.factoryUnits`, `services`,
`systemd.services`, `systemd.timers`, `systemd.sockets`, `systemd.paths` und
`system.activationScripts` folgen dem
Trägeranker `_<D>` der Datei (Dekade der Nummer, §4.7); sie sind keine Mitglieder einer
festen Rolle. Spezifischere Tabellenpräfixe gewinnen (z. B. `security.acme` → `_1` vor
`security` → `_2`). `systemd.services.<name>.onFailure` bzw.
`systemd.services.<name>.unitConfig.OnFailure` darf im Träger `_<D>` als Teil des Unit-Blocks
oder als punktierte Bindung unter `_8 observability` stehen. Ein ungeteilter Mehrrollenblock
bleibt ein Verstoß; seine Teile werden als punktierte Bindungen oder `lib.mkMerge` mit einer
Sektion je Rolle geschrieben.

**Unit-Unterfelder.** Innerhalb `systemd.services.<name>.serviceConfig` gilt:
`User`, `Group`, `DynamicUser`, `SupplementaryGroups`, `LoadCredential`,
`LoadCredentialEncrypted`, `SetCredential`, `SetCredentialEncrypted`, `UMask`,
`ProtectSystem`, `ProtectHome`, `ProtectClock`, `ProtectControlGroups`,
`ProtectHostname`, `ProtectKernelLogs`, `ProtectKernelModules`,
`ProtectKernelTunables`, `ProtectProc`, `ProcSubset`, `PrivateTmp`,
`PrivateDevices`, `PrivateNetwork`, `PrivateUsers`, `PrivateMounts`,
`NoNewPrivileges`, `CapabilityBoundingSet`, `AmbientCapabilities`,
`SocketBindDeny`, `SocketBindAllow`, `RestrictFileSystems`,
`RestrictAddressFamilies`, `RestrictNetworkInterfaces`, `RestrictNamespaces`,
`RestrictRealtime`, `RestrictSUIDSGID`, `MemoryDenyWriteExecute`,
`LockPersonality`, `RemoveIPC`, `SystemCallFilter`, `SystemCallArchitectures`,
`SystemCallErrorNumber`, `InaccessiblePaths`, `ReadOnlyPaths`, `NoExecPaths`
und `ExecPaths` → `_2 security`; `RuntimeDirectory`, `RuntimeDirectoryMode`,
`StateDirectory`, `StateDirectoryMode`, `CacheDirectory`, `CacheDirectoryMode`,
`LogsDirectory` und `LogsDirectoryMode` → `_7 maintenance`; alle übrigen Felder
folgen dem Trägeranker `_<D>` der Datei.

**Grenzfall Port:** Der **Wert** des Ports folgt aus Art. 2 (`num × 10`). Seine
**Verwendung** als Bind-Adresse steht in `_6`. Beides ist kein Widerspruch: `_6` bindet
einen Wert, den `_2` nicht erzeugt und `_0` nicht definiert.

**Schreibweise.** Eine Bindung in einer Datei, die Optionen deklariert, wird als
`config.<schlüssel>` geschrieben. Das Präfix ist Namensraum, nicht Dekade: die
Zuordnung gilt für den Schlüssel dahinter. Ohne diese Regel wäre ein Modul mit
`options` und fremden Top-Level-Attributen ungültig (NixOS: „unsupported attribute").

**Regel für den Trägeranker (§4.7).** Die Unit-Zeile in der Tabelle gilt **nur für einen
Dienst der Dekade 5**. Für jeden anderen Dienst steht der Trägerblock unter seiner eigenen
Dekade: `556-droppedneedle` unter `_5`, `539-sabnzbd` unter `_3`, `511-caddy` unter `_1`.
Ein `systemd.services`-Block ist also **kein** `_5`-Marker — er ist Syntax, nicht
Verantwortung.

**Zwei Anker, ein Block.** Spannt eine Unit mehrere Rollen (`User` in `_2`, `ExecStart` in
`_5`, `Bind` in `_6`, `StateDirectory` in `_7`, `onFailure` in `_8`), wird sie **geteilt**
(Art. 9 Abs. 2): punktierte Zuweisungen statt eines großen Attributsets. Ein ungeteilter
Mehrrollenblock ist ein Verstoß (Art. 9 Abs. 5), kein ungeprüfter Zwischenstand.

**Grenzfall geteilte Bindung:** Eine Bindung, die mehrere Rollen berührt, wird geteilt
(Art. 9 Abs. 2). In der Praxis: punktierte Zuweisung statt großem Attributset, oder
`lib.mkMerge` mit einer Sektion je Rolle.

---

## 9. Berechnete Werte

Alle Werte hier sind **GERECHNET**, nicht zitiert. Der Vollzug muss sie neu berechnen und
eine Abweichung melden.

```
Kapazität = |P| · |D| · |B|
Band      = [min(n)·10, max(n)·10]
```

Die konkreten Zahlen ergeben sich ausschließlich aus §2 und den Formeln; sie dürfen im
Normtext nicht als Literal wiederholt werden (Gesetz Art. 3 Abs. 4). Eine Messung der
Kollision mit dem Portbereich des Prüfhosts ist eine R-Aussage und gehört als Befund in
`befunde/messwerte-pruefhost.md`, nicht in dieses Profil.

```yaml
abgeschaltete_artikel: []          # Art. 10 Abs. 3 — leer: kein Artikel abgeschaltet
migrationsbeschluesse: []          # Art. 10 Abs. 6 — keine offenen Migrationen
rmesswerte: []                     # §3 Abs. 5 — R-Messungen stehen im Befund
```

**Nachrechnen statt abschreiben:** Die zulässigen Nummern werden aus `projektziffern ×
dekaden × blaetter` gebildet; min/max ergeben das Band, `len` die Kapazität.

---

## 10. Freigabe

| Feld | Wert |
|---|---|
| `approved_by` | **Moritz** |
| `approved_at` | **2026-12-27** |
| `approved_fassung` | **3.1** |
| `fingerprint` | **gesetz=4620b28e36a57aad0facf4f57adb32ff455406264d5218de80901f68e5895893,profil=ea7916f8008ec2063671082e21a14f1866a79ee5660a778353fba3702539de9f,pruefer=39b14e2c77cad0f02474ee72e38015141f91b568e17f229ba8f98504d637baf8** |

Alle vier Felder sind Pflicht (Gesetz Art. 11 Abs. 7). Fehlt eines, ist das Profil **nicht**
freigegeben — ein selbst eingetragenes `approved_by` genügt nicht.

Bis zur Freigabe gilt Art. 11 Abs. 3: Der Vollzug meldet **GELB**, nicht GRÜN.

**Was mit der Freigabe bestätigt wird:**

1. Projektziffer `5`, Dekaden `1–8`, Blätter `1–9`.
2. Rollennamen nach ADR-0000 §3, Ordnernamen nach Ist.
3. Faktor `10` für Port, UID, Primär-GID.
4. Kopfschema aus §5 (sechs Pflichtfelder).
5. Ankergrammatik aus §6.
6. Sektionszuordnung aus §8.
7. Dateikategorien aus §7 (drei Kategorien inklusive Ausschluss, mit Pflichtanker und SektionenErlaubt).
8. Trägeranker aus §4.7 (Dekade des Dienstes, nicht pauschal `_5`).
9. Medien-Dekaden aus §4.6 (`3,4,5,7`).

**Was mit der Freigabe nicht entschieden wird:** künftige Dekaden-Umbenennungen und
Dienst-Umzüge; sie sind eigene Entscheidungen nach §6 des Gesetzes und werden als
Migrationsfall im Befund geführt.

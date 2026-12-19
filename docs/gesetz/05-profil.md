---
status: entwurf
type: specification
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
  - "11. Beschlüsse ohne Umsetzung"
anchors: [single-source-of-truth, data-over-code, design-by-contract]
updated: 2026-11-28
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
projektname:  "mediNix"
identitaetsquelle: "registry"  # der eine Deklarationsort (Art. 1 Abs. 4) — Bezeichner, kein Pfad
projektziffern: [5]          # P — genau eine
dekaden:      [1,2,3,4,5,6,7,8]   # D — Identitätsträger
blaetter:     [1,2,3,4,5,6,7,8,9] # B
struktur_dekaden:  [0,9]      # D — strukturell: Ordner und Anker, keine Identitaet
struktur_blaetter: [0]        # B — Dekaden-Datei ohne Identitaet (520, 570)
medien_dekaden: [3,4,5,7]    # D — erhalten die gemeinsame Gruppe "media"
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
| 1 | `ingress` | `51-ingress` |
| 2 | `security` | `52-security` |
| 3 | `ingestion` | `53-acquisition` |
| 4 | `processing` | `54-processing` |
| 5 | `core` | `55-core` |
| 6 | `exposition` | `56-exposition` |
| 7 | `maintenance` | `57-maintenance` |
| 8 | `observability` | `58-observability` |
| 9 | `guardrails` | `59-guardrails` |

Dekade 0 und 9 sind **strukturell**: Ordner und Anker, keine Dienst-Identität — kein Port,
keine UID. Ein Umbenennen eines Ordners ist damit eine **Datenänderung** in diesem Profil,
keine Gesetzesänderung.

**Konsequenz aus Art. 4:** Der Anker trägt die Rolle, der Ordner den Ordnernamen. Beide
kommen aus dieser Tabelle.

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
| Gemeinsame Projekt-GID | `H × 1000` | `5000` | `H000` | ADR §4 |
| Loopback-Endpunkt | `127.0.0.H : num × 10` (= `127.0.0.H:HDS0`) | `127.0.0.5:5320` | – | **beschlossen** (§11 B-1) |

**Zur Loopback-Zeile.** Sie steht **nicht** in ADR-0000 §4 — sie ist eine Entscheidung
des Nutzers vom 2026-11-28 und damit SOLL. Der Endpunkt lautet als Ziffernfolge
`127.0.0.H:HDS0`; `HDS0` ist `num × 10`, also die dreistellige Nummer mit einer
angehängten Null. Die Ableitung macht Adresse **und** Port aus derselben Nummer
vorhersagbar und trennt zwei Projekte auf demselben Host.

**IST — getrennt vom SOLL, gemessen 2026-12-02.** Die **Adresse** wird abgeleitet
(`5-medinix-core/50-foundation/501-decimal-engine.nix:18`: `127.0.0.${projektziffer}`) und an
genau einer Stelle benutzt (`5-medinix-core/56-exposition/561-schau.nix:21`,
`bind = …loopback`). Ein Feld für den **Endpunkt** gibt es nicht; der Port steht daneben
als eigenes Feld (`port = num * 10`). `127.0.0.1` steht an **drei** Stellen in
`5-medinix-core/52-security/525-vpn.nix` — Beschreibungstext, nft-Ziel `daddr` und
Assertion-Text, **keine** Bind-Adresse. `127.0.0.5` kommt als Literal **nirgends** vor.

Das ist **kein Vorschlag**, sondern ein beschlossenes Ziel ohne vollständige Umsetzung:
Migrationsfall nach Art. 10 Abs. 6, geführt in §11 als `B-1`. Bis zur Umsetzung ist
Art. 2 für diese Zeile **GELB**, nicht GRÜN und nicht „offen".

### 4.2 Die drei Ablagewerte

| Größe | Formel | Beispiel `532` | Herkunft |
|---|---|---|---|
| Ordner | `ordnernamen[D]` | `53-acquisition` | Ist |
| Datei | `<num>-<name>.nix` | `532-sonarr.nix` | Ist |
| Sektion | `# _<D> <rollen[D]>` | `# _3 ingestion` | neu: 0 von 72 Dateien |

### 4.3 Die Kette in einem Bild

```
num 532
 ├─ H = 5  →  gemeinsame GID  5000
 │           Loopback        127.0.0.5
 ├─ D = 3  →  Ordner          53-acquisition
 │           Sektion         # _3 ingestion
 └─ S = 2  →  Datei           532-sonarr.nix
             Port            5320
             UID / UPG       5320
```

Dieselbe Ziffer `D` bestimmt **zwei** Dinge: den Ordner im Repository und die Sektion in
der Datei. Das ist die Dendritik — eine Verzweigung, dreimal angewandt.

### 4.4 Weitere abgeleitete Werte

```yaml
ableitungsfunktion: "ableitung"       # der eine Ort (Art. 2)
ableitungseingaben: ["num", "name", "projektziffer", "faktor"]  # erlaubte Eingaben (Art. 2 Abs. 2)
stateDir:           "/var/lib/<name>" # kein Port-Suffix
dekadenindex:       "⌊num / 10⌋ mod 10"
sharedGidNurAls:    "SupplementaryGroups"   # nie Primärgruppe
```

### 4.5 Weitere Ableitungsorte

Es gibt keinen. Die Formel steht in `5-medinix-core/50-foundation/501-decimal-engine.nix` (Art. 2 Abs. 1).
Ein zweiter Ort ist ein Verstoß — auch ein Options-Default, der die Rechnung wiederholt,
auch ein Ressourcen-Literal. A2 meldet ihn mit Datei und Zeile.

### 4.6 Vierter Schritt: Dekade → Gruppe

Die Dekade leitet nicht nur Ort und Sektion ab, sondern auch die **Gruppenmitgliedschaft**.

| Eingabe | Regel |
|---|---|
| `D ∈ medien_dekaden` | Dienstkonto erhält `media` (GID `H × 1000`) als **Supplementary**gruppe |
| sonst | keine gemeinsame Gruppe |
| `needsSharedGroup` / `needsMediaGroup` im Manifest | überschreibt die Dekadenregel ausdrücklich |

**Grenze:** Die gemeinsame GID ist **nie** Primärgruppe (UPG bleibt `num × 10`). Die Regel
ist *implementiert*, nicht nur Ziel — sie steht hier, weil sie ein Ableitungsschritt ist und
damit unter Art. 2 fällt.

### 4.7 Fünfter Schritt: Dekade → Anker des Identitätsträgers

Der Block, der die Dienstidentität ausmacht (Unit, Konto, Delegationsaufruf), trägt die
**Dekade des Dienstes** — die Zehnerstelle seiner Nummer. Er trägt nicht pauschal `_5`.

| Datei | `num` | Träger-Anker |
|---|---:|---|
| `5-medinix-core/51-ingress/511-tor.nix` | 511 | `_1 ingress` |
| `5-medinix-core/54-processing/541-archiv.nix` | 541 | `_4 processing` |
| `5-medinix-core/56-exposition/561-schau.nix` | 561 | `_6 exposition` |

Daraus folgt: Eine Datei hat **genau einen** Anker, der ihre eigene Dekade trägt. Alle
weiteren Anker sind Querschnitt (§8).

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
| `anchors` | 1–4 Bezeichner aus `tools/anchors.json` | ja |
| `upstream` | `github:<owner>/<repo>` \| `https://…` \| `intern` | ja |
| `changelog` | URL der Changelog-Seite (genau, nicht geraten) | bedingt |
| `version_source` | `nixpkgs` \| `github-release` \| `pypi` \| `other` | bedingt |
| `links` | Liste von URLs (`https://…`), 1–8, ohne Dubletten | nein |
| `provides` | Liste von Identitäten | nein |
| `requires` | Liste von Identitäten | nein |
| `package` | nixpkgs-Attribut, `^[A-Za-z0-9._-]+$` | nein |
| `unit_producer` | Identität (kebab-case) — Erzeuger der Unit, wenn nicht der Träger | nein |

**Die Muster sind hier die Quelle** — der Prüfer liest sie, er führt keine eigene Liste
(Art. 5 Abs. 2). Fehlt hier ein Muster, ist das Profil unvollständig und der abhängige Artikel meldet
GELB (Art. 10 Abs. 8).

```yaml
kopfmuster:
  id: "^[a-z0-9][a-z0-9-]*$"
  kind: "^(module|library|tool|data|doc)$"
  num: "^[1-9][0-9]{2}$"
  title: "^\S.*$"
  status: "^(active|draft|archived)$"
  upstream: "^(intern|github:[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+|https?://\S+)$"
  changelog: "^https?://\S+$"
  version_source: "^(nixpkgs|github-release|pypi|other)$"
  links: "^https?://\S+$"
  package: "^[A-Za-z0-9._-]+$"
  unit_producer: "^[a-z0-9][a-z0-9-]*$"
kopfzahlen:
  anchors: [1, 4]
  links: [1, 8]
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
keine fachliche Prüfung. Ein fachliches Prüfdatum gibt es nicht. Die Nummer steht **nur** im Kopf
(`num`); der Dateiname trägt sie als Namensbestandteil und wird gegen den Kopf geprüft.

---

## 6. Ankergrammatik

```yaml
ankergrammatik: "^\\s*#\\s+_([0-9])\\s+([a-z][a-z-]*)\\s*$"
```

- Ziffer: `0`–`9`.
- Rollenname: aus §3, exakt, klein geschrieben.
- Der Anker steht allein auf seiner Zeile.
- Kein Anker im Gerüst (Art. 8 Abs. 5).

**Die neue Welt trägt den Anker ab der ersten Datei.** Es gibt keinen Bestand ohne Anker:
die Ankergrammatik ist Prüfgegenstand von A8, nicht ein Ziel für später.

**Formatierung (Art. 8 Abs. 9).** Die Körperklammer steht in Spalte 0. `nixfmt` 1.5.0
erzeugt sie so (an `521-creds.nix` geprüft); ein Formatierer, der sie einrückt, ist mit
dieser Ablage nicht verträglich. Ist keine Körperklammer in Spalte 0 zu finden, meldet A8
**GELB** („Gerüst nicht erkennbar"), nicht GRÜN.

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

| Kategorie | Erkennung | Pflichtanker |
|---|---|---|
| `modul` | Kopf führt `provides` — die Datei trägt eine Identität | **Trägeranker** `_<D>` der eigenen Nummer |
| `grundlage` | kein `provides`; Nummer in einer Strukturdekade (`0`, `9`) oder Blatt `0` | **keiner** |
| `ausserhalb` | liegt nicht im Bestand: Werkzeug, Archiv, Dokumentation | — |

**Regeln:**

1. Ein Pflichtanker, dessen Bedingung nicht zutrifft, entfällt. Fehlt er, obwohl die
   Bedingung zutrifft, ist das ein Verstoß (Art. 8 Abs. 6).
2. Eine **leere** Sektion ist immer ein Verstoß (Art. 8 Abs. 4). Eine fehlende ist erlaubt;
   eine vorhandene ist auch in `grundlage` zulässig, weil dort kein Pflichtanker besteht.
3. Eine Datei, die in keine Zeile der Tabelle fällt, ist ein Verstoß.
4. Die Ausschlussklasse ist **kein** Freibrief: sie umfasst nur, was außerhalb des
   Bestands liegt.
5. Die **Wurzel des Bestands** trägt nur Dekadenordner. Ausnahme sind Dokumente mit
   durchgehend groß geschriebenem Namensstamm (`AGENTS.md`, `README.md`, `MAP.md`), der
   Moduleinstieg `default.nix` sowie die Nicht-Modul-Ordner `lib/` und `tools/`. Deren
   `.nix`-Dateien tragen `kind: library` beziehungsweise `kind: tool`, kein `num` und
   keinen Anker.

## 8. Sektionszuordnung

Zulässige und unzulässige Konstrukte je Anker. Die Liste ist eine **Zuordnung**, keine
Empfehlung: Was in der rechten Spalte steht, darf nicht im Anker stehen.

| Anker | Rolle | Zulässig (Einschluss) | Unzulässig (Ausschluss) |
|:---:|---|---|---|
| `_0` | foundation | `medinix.foundation.*`, `medinix.identitaeten.*`, `options.*`, reine Hilfsfunktionen | Laufzeitdienste, Firewall, Secrets |
| `_1` | ingress | `medinix.ingress.*`, VirtualHosts, OIDC/Forward-Auth, DNS/ACME | `users.*`, Capabilities, Credentials |
| `_2` | security | `users`, `groups`, `security`, `networking`, `boot`, `medinix.security`, `medinix.secrets`, `medinix.vpn`, `services`, `systemd.services`, `environment` | App-Fachkonfiguration, Ingress-Domains |
| `_3` | ingestion | Eingangsverzeichnisse, Indexer-/Quellanbindung, Read-Only-Mounts | Transcoding, Ausgangs-APIs |
| `_4` | processing | `medinix.processing.*`, Worker/Pipeline, Hardware-Beschleunigung | Dienst-Aktivierung, Backup-Timer |
| `_5` | core | `services.<name>.enable`, primäre Fachkonfiguration, **Unit des Dienstes mit Dekade 5** | Ingress, Firewall, Assertions |
| `_6` | exposition | `medinix.exposition.*`, Bind-Adresse, UDS-Pfade, ausgehende APIs/Webhooks | interne Datenbankpfade, UPG-Definitionen |
| `_7` | maintenance | `medinix.maintenance.*`, `stateDirectory`, `StateDirectory`, `systemd.tmpfiles`, Backup/Cleanup | Ingress, Monitoring-Endpunkte |
| `_8` | observability | Healthchecks, Exporter-Anbindung, Log-Level, Alerts | Fachlogik, Secret-Bereitstellung |
| `_9` | guardrails | `assertions`, `warnings` | jede Ressourcen-Erzeugung |

**Grenzfall Port:** Der **Wert** des Ports folgt aus Art. 2 (`num × 10`). Seine
**Verwendung** als Bind-Adresse steht in `_6`. Beides ist kein Widerspruch: `_6` bindet
einen Wert, den `_2` nicht erzeugt und `_0` nicht definiert.

**Schreibweise.** Eine Bindung in einer Datei, die Optionen deklariert, wird als
`config.<schlüssel>` geschrieben. Das Präfix ist Namensraum, nicht Dekade: die
Zuordnung gilt für den Schlüssel dahinter. Ohne diese Regel wäre ein Modul mit
`options` und fremden Top-Level-Attributen ungültig (NixOS: „unsupported attribute").

**Regel für den Trägeranker (§4.7).** Die Unit-Zeile in der Tabelle gilt **nur für einen
Dienst der Dekade 5**. Für jeden anderen Dienst steht der Trägerblock unter seiner eigenen
Dekade: `561-schau` unter `_6`, `541-archiv` unter `_4`, `511-tor` unter `_1`. Ein
`systemd.services`-Block ist also **kein** `_5`-Marker — er ist Syntax, nicht Verantwortung.

**Zwei Anker, ein Block.** Spannt eine Unit mehrere Rollen (`User` in `_2`, `ExecStart` in
`_5`, `Bind` in `_6`, `StateDirectory` in `_7`, `onFailure` in `_8`), wird sie **geteilt**
(Art. 9 Abs. 2): punktierte Zuweisungen statt eines großen Attributsets. Solange sie nicht
geteilt ist, gilt der Block als **ungeprüft** (GELB), nicht als konform.

**Grenzfall geteilte Bindung:** Eine Bindung, die mehrere Rollen berührt, wird geteilt
(Art. 9 Abs. 2). In der Praxis: punktierte Zuweisung statt großem Attributset, oder
`lib.mkMerge` mit einer Sektion je Rolle.

---

## 9. Berechnete Werte

Alle Werte hier sind **GERECHNET**, nicht zitiert. Der Vollzug muss sie neu berechnen und
eine Abweichung melden.

```
Kapazität = |P| · |D| · |B| = 1 · 8 · 9 = 72
Band      = [min(n)·10, max(n)·10] = [511·10, 589·10] = [5110, 5890]
Medien    = |medien_dekaden| = 4 von 8 Dienstdekaden
```

**Zur Rechnung:** Die zulässigen Nummern sind 511–519, 521–529, … 581–589 — acht
Dekadenblöcke zu neun Blättern, also 72 Nummern. Das Maximum ist `589` (`D=8`, `B=9`),
nicht `599`: Die Dekade 9 ist keine Dienstdekade (C3, ADR I4). Wer `599` einsetzt, rechnet
mit einer Nummer, die das Profil verbietet.

**Zur Zahl 648:** `648 = 9 · 8 · 9` ist der Raum für **neun** Projektziffern. Dieses Profil
hat **eine** (`P = {5}`). 648 ist damit keine Kapazität dieses Profils, sondern eine
Aussage über einen Raum, den das Profil nicht nutzt. Die Zahl darf im Normtext nicht
mehr vorkommen (Art. 3 Abs. 4).

**Zum Band 1110–9890:** Das ist derselbe Fehler in anderer Richtung — es unterstellt
`P ∈ {1…9}`. Für `P = 5` ist das Band `5110–5890`.

**Kollisionsprüfung (R):** gemessen auf dem Prüfhost; die Werte stehen in `rmesswerte`
unten. `5890 < 32768` und `5110 > 1024` — keine Kollision, kein privilegierter Port. Das
ist eine Messung am Host, keine Folge der Nummer.

```yaml
abgeschaltete_artikel: []          # Art. 10 Abs. 3 — leer: kein Artikel abgeschaltet
migrationsbeschluesse: ["B-1", "B-2", "B-3"]  # Art. 10 Abs. 6 — laufend: Loopback-Endpunkt, Sektionsanker, Sektionsinhalt (§11)
rmesswerte:                        # §3 Abs. 5 — jede R-Aussage mit Quelle und Datum
  ip_local_port_range: { wert: "32768 60999", quelle: "Pruefhost", zeitpunkt: "2026-12-01" }
  ip_unprivileged_port_start: { wert: 1024, quelle: "Pruefhost", zeitpunkt: "2026-12-01" }
```

**Nachrechnen statt abschreiben:**

```
python3 -c "P=[5];D=range(1,9);B=range(1,10);\
n=[p*100+d*10+b for p in P for d in D for b in B];\
print(len(n), min(n), max(n), min(n)*10, max(n)*10)"
# 72 511 589 5110 5890
```

---

## 10. Freigabe

| Feld | Wert |
|---|---|
| `approved_by` | **moritz** |
| `approved_at` | **2026-12-17** |
| `approved_fassung` | **2.13** |
| `fingerprint` | **gesetz=4625b56bd1474b3760a6e4fb8f36ef51c8ed2cf93c25cb38bcb8bf904a45033d,profil=aef388a5ea58cf177e8daf0ae6d0581531dbfa05713224ef20b0ea9666b48b7c,pruefer=45c46c5e7133bfd3e39910f1d597b74df1a5d5e0778ca25d62cb3d99c974e11c** |

Alle vier Felder sind Pflicht (Gesetz Art. 11 Abs. 7). Fehlt eines, ist das Profil **nicht**
freigegeben — ein selbst eingetragenes `approved_by` genügt nicht.

Bis zur Freigabe gilt Art. 11 Abs. 3: Der Vollzug meldet **GELB**, nicht GRÜN.

**Was mit der Freigabe bestätigt wird:**

1. Projektziffer `5`, Dekaden `1–8`, Blätter `1–9`.
2. Rollennamen nach ADR-0000 §3, Ordnernamen nach Ist.
3. Faktor `10` für Port, UID, Primär-GID.
4. Kopfschema aus §5 (acht Pflichtfelder).
5. Ankergrammatik aus §6.
6. Sektionszuordnung aus §8.
7. Dateiprofile aus §7 (fünf Kategorien plus Ausschluss).
8. Trägeranker aus §4.7 (Dekade des Dienstes, nicht pauschal `_5`).
9. Medien-Dekaden aus §4.6 (`3,4,5,7`).

**Was mit der Freigabe nicht entschieden wird:** ob `50-foundation` und `55-playback` umbenannt
werden; ob die drei zweiten Ableitungsorte sofort oder in einer Migration entfallen.
Beides ist eine eigene Entscheidung nach §6 des Gesetzes.

---

## 11. Beschlüsse ohne Umsetzung

Hier stehen Ziele, die **entschieden** sind und im Bestand **noch nicht** umgesetzt. Sie
sind keine Vorschläge und keine offenen Fragen. Sie sind Migrationsfälle nach Art. 10
Abs. 6.

| ID | Beschluss | SOLL | IST (gemessen 2026-12-02) | Falsifikator | Frist | Stand |
|---|---|---|---|---|---|---|
| `B-1` | Loopback-Endpunkt aus der Nummer | `127.0.0.H : num × 10` — Adresse **und** Port, als Endpunkt benutzbar | Adresse abgeleitet (`501-decimal-engine.nix:18`), ein Verbraucher (`561-schau.nix:21`); **kein** Endpunktfeld; `127.0.0.1` an drei Stellen in `525-vpn.nix` (Text, nft, Assertion) | ein Binden an `127.0.0.1`, obwohl die Ableitung `127.0.0.5` liefert; ein Endpunkt-Port ≠ `num × 10` | **offen — setzt der Nutzer** (Regel 3) | ROT (Regel 3) |
| `B-2` | Sektionsanker in Bestandsmodulen | Sektionsanker `# _<D> <rolle>` nach §6 in jeder Bestandsdatei (A8) | Bestandsmodule tragen Sektionsanker noch nicht vollständig (A8-Befund erheben) | A8 meldet fehlenden oder falsch platzierten Sektionsanker in einer Bestandsdatei | **offen — setzt der Nutzer** (Regel 3) | ROT (Regel 3) |
| `B-3` | Sektionsinhalt und Modulform nach A8-Migration | Sektionen in Bestandsmodulen tragen zulässigen Inhalt nach §8 und Modulform (A9) | Bestandsmodule sind vor der A8-Migration noch nicht in Sektionen gegliedert (A9-Befund erheben) | A9 meldet unzulässigen Sektionsinhalt oder fehlende Modulform in einer Bestandsdatei | **offen — setzt der Nutzer** (Regel 3) | ROT (Regel 3) |

**B-1 war zu Unrecht als erledigt geführt.** Die Vorfassung begründete das mit einem
`derive.nix` (existiert nicht; die Datei heißt `5-medinix-core/50-foundation/501-decimal-engine.nix`)
und mit einem Literal `127.0.0.5` (steht im Bestand nirgends). Richtig ist: die **Adresse**
wird abgeleitet, der **Endpunkt** nicht. **B-2 ist erledigt** — alle sechs Identitätsträger
tragen einen Anker.

**Regeln für dieses Register:**

1. Ein Eintrag ist **beschlossen**. Er wird nicht neu verhandelt, nur abgearbeitet.
2. `SOLL` und `IST` stehen beide im Eintrag. `IST` trägt eine Messung, keine Schätzung.
3. **Ohne Frist ist der Eintrag ROT** (Art. 10 Abs. 6). Die Frist setzt der Nutzer.
4. Erledigt heißt: `IST` erfüllt `SOLL`, mit Messung belegt. Der Eintrag wandert dann nach
   `befunde/` und wird **nicht gelöscht** — er ist der Nachweis, dass das Ziel erreicht wurde.
5. Ein neuer Wunsch, der noch in keiner Norm steht, kommt **hierher** — nicht in den Chat
   und nicht in eine Fußnote. Erst danach wird entschieden, ob er Artikel wird.

**Vor der Freigabe** (§10) gilt Art. 11 Abs. 3: Das Profil ist ein Vorschlag, deshalb
meldet der Vollzug **GELB**. **Mit der Freigabe** und ohne Frist wird ein offener Eintrag
**ROT** (Regel 3). Das ist gewollt: Ein Beschluss, der nicht umgesetzt wird und keine
Frist hat, soll sichtbar werden — nicht verschwinden.

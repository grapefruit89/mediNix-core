---
title: Gesetz des Dezimalrahmens
id: "0000"
status: active
type: specification
tags: [dezimalrahmen, gesetz, nixos, normativ, pruefbar]
summary: "Gesetz des Dezimalrahmens für NixOS-Konfigurationen. Zielblock (acht Vorhersagen aus der Nummer), elf Artikel, elf Prüfungen, vier Schichten. Die Artikel nennen keine projekt- oder bestandsspezifischen Werte außerhalb des Zielblocks — die stehen im Profil. Geltung ausschließlich für .nix-Dateien."
sections:
  - "Ziel"
  - "0. Geltung und Schichten"
  - "1. Prüfklassen"
  - "2. Begriffe"
  - "3. Der Raum"
  - "4. Artikel 1-11"
  - "5. Artikel zu Prüfung"
  - "6. Änderungsverfahren"
  - "7. Nicht geregelt"
  - "Anhang A — Vokabular"
anchors: [single-source-of-truth, design-by-contract, poka-yoke, separation-of-concerns]
updated: 2026-12-19
---

# Gesetz des Dezimalrahmens

---

## 🎯 DAS ZIEL

**Acht Vorhersagen aus einer dreistelligen Nummer — ohne die Datei zu lesen.**

| # | Vorhergesagt | Ebene | folgt aus |
|:---:|---|---|---|
| 1 | **Port** | Prozess | Art. 2 |
| 2 | **UID** | Prozess | Art. 2 |
| 3 | **Primäre GID** (UPG) | Prozess | Art. 2 |
| 4 | **Gemeinsame Projekt-GID** | Prozess | Art. 2 |
| 5 | **Loopback-Adresse** — projekt-, dekaden- und blattgebunden; Realisierung transportabhängig (TCP/UDS/kein Endpunkt) | Prozess | Art. 2 |
| 6 | **Ordner** der Datei | Ablage | Art. 3, 4 |
| 7 | **Datei** — Name und Nummer | Ablage | Art. 1, 4 |
| 8 | **Sektion** innerhalb der Datei | Inhalt | Art. 8, 9 |

**Dendritisch.** Dieselbe **Dekade** wirkt als Ordner, als Trägeranker der Datei, als
Ziffer im Nummernraum und als Rolle ihrer Sektionen. Weitere Ebenen hat die Ordnung
nicht: Die Wiederholung ist endlich und auf diese Wirkungsorte begrenzt.

**Deterministisch.** Die Ressourcen folgen aus der Nummer; Name und Rolle werden
deklariert (Art. 1 und 8). Nicht nachschlagen, nicht raten.

**Messbar.** Jede Vorhersage hat einen Falsifikator. Weicht der Bestand ab, ist das ein
Befund — kein Stilargument.

**Nicht das Ziel.** Kein Gesetz für Dateisysteme. Keine universelle Grammatik. Keine
Aussage über andere Projekte. Geltung: NixOS-Konfiguration, `.nix`-Dateien (§0).

*Zeile 5 ist **beschlossen und umgesetzt**: die Adresse ist projekt-, dekaden- und
blattgebunden; die konkrete Ableitung steht im Profil. Der Nachweis steht als Befund B-1
im Migrationsregister des Befunds — keine offene Frage, kein Vorschlag.*

---

> **Geltung.** Dieses Gesetz regelt **eine** Sache: wie `.nix`-Dateien einer
> NixOS-Konfiguration einsortiert, benannt, innerlich gegliedert und geprüft werden.
>
> **Rang.** Es steht über dem Profil, über dem Prüfer und über dem Code.
> Widerspricht der Code ihm, ist der Code falsch. Widerspricht eine Messung ihm,
> ist das Gesetz falsch und wird korrigiert.
>
> **Form.** Elf Artikel, elf Prüfungen. Jeder Artikel ist **eine** Aussage über
> **eine** messbare Eigenschaft. Kein Artikel enthält projekt- oder
> bestandsspezifische Werte; generische Sprach- und Plattformbegriffe bleiben
> zulässig.

---

## 0. Geltung und Schichten

**(1)** Dieses Gesetz gilt für **NixOS-Module** in einem Repository: `.nix`-Dateien, die
Optionen, eine Konfiguration oder einen Dienst zurückgeben. Es regelt vier Dinge:
Einsortierung, Benennung, inneren Aufbau und Prüfung dieser Dateien.

**(2)** Es gilt **nicht** für andere Projekte, **nicht** für Dokumentationsordnungen
außerhalb der NixOS-Konfiguration und **nicht** für Dateisysteme außerhalb des
Repositories. Es gibt **keine universelle Grammatik und keine unendliche
Selbstähnlichkeit**. Die Ordnung ist endlich und dendritisch: Dieselbe Dekadenrolle
wiederholt sich nur an den in diesem Gesetz genannten Wirkungsorten. „Fraktal“ ist dafür
höchstens ein Bild, keine Regel. Der Rahmen ist eine Entscheidung für NixOS; jede Aussage
darüber hinaus ist nicht Gegenstand dieses Gesetzes und darf ihm nicht als Begründung
dienen.

**(2a)** **Nicht Gegenstand** sind Dateien, die kein Modul zurückgeben: Flake-Ausgaben,
Paketableitungen, Testdefinitionen, Werkzeuge und Dokumentation. Sie tragen **keine**
Anker, werden nicht einsortiert und nicht geprüft. Diese Liste ist geschlossen; sie zu
erweitern ist eine Änderung nach §6. **Bestandteile des Gegenstands** sind neben den
NixOS-Modulen auch die Registry-Datei (Daten der Dienstidentitäten) und die
Ableitungsbibliothek (`kind: library`), soweit Art. 1, Art. 2 und Art. 7 sie betreffen.

**(3)** Gegenstand ist nur, was an einer `.nix`-Datei messbar ist. Was sich nicht als
Eingabe, Funktion und Erwartung beschreiben lässt, ist Datenlage (Profil) oder Befund
(Messung) — nicht Norm.

**(4)** Vier Schichten, vier Zuständigkeiten:

| Schicht | Ort | Inhalt | Verbindlich durch |
|---|---|---|---|
| **Gesetz** | `00-gesetz.md` | Begriffe, Regeln, Prüfklassen, Verfahren | diese Datei |
| **Profil** | `05-profil.md` | Parameter, Tabellen, Namen, Schemata | Freigabe nach §6 |
| **Prüfer** | `tools/` | Programme, die Gesetz und Profil gegen den Bestand halten | Gesetz + Profil |
| **Befund** | `01-pruefung.md`, `befunde/` | Messungen, Zähler, Ampelstände | Messung |

**Vollzug** ist die **Tätigkeit** des Prüfers; **Prüfer** ist das **Programm**, das sie ausführt.
Die Schichtnamen und die abgelösten Wörter stehen in Anhang A.

**(5)** Keine Schicht darf die Aufgabe einer anderen übernehmen: Das Gesetz enthält keine
Werte, das Profil enthält keine Regeln, der Prüfer enthält keine Ausnahmen, der Befund
enthält keine Norm.

**(6)** Außerhalb der Tabelle in Absatz 4 nennt dieses Gesetz keinen Dateipfad.

**(7)** Der Zielblock vor §0 ist **Bestandteil** dieses Gesetzes. Er ist die einzige
Stelle, an der die fünf ableitbaren Prozessgrößen und die drei Ablagegrößen beim Namen
genannt werden; die Artikel bleiben absichtlich abstrakt. Wird der Zielblock entfernt,
ist das eine Änderung nach §6 — und der Vollzug meldet bis dahin **ROT**, nicht GELB.

**(8)** Der Zielblock ist Zielbeschreibung, keine Regel. Aus ihm folgt keine Prüfung —
außer **A0** (§5 Abs. 2). Die übrigen Prüfungen folgen aus den Artikeln.

**(9)** Das **Modell** — Identität, Ableitung — ist in §2 und §3
dieses Gesetzes ausformuliert, keine eigene Schicht. Es ist die formale Grundlage; die
Artikel sind seine lesbare Fassung. Widerspricht der Anhang einem Artikel, ist das ein Fehler dieses Gesetzes, keine
Rangfrage: er wird nach §6 behoben, und bis dahin meldet der betroffene Artikel GELB.

**(10)** Der Bestand dient der Konfiguration **und** der Navigation. Die Navigation ist eine
**Ableitung** aus den Köpfen (Art. 5), keine zweite Quelle; eine Ableitung ist zulässig,
solange sie mit ihrer Quelle übereinstimmt.

---

## 1. Prüfklassen

**(1)** Jede Regel trägt mindestens eine Klasse. Die Klasse sagt, **wodurch** die Regel
entschieden wird — nicht, wie wichtig sie ist.

| Klasse | Bedeutung | Entscheidbar durch |
|:---:|---|---|
| **D** | Aus deklarierten Eingaben liefert eine Funktion genau einen Wert | Rechnung |
| **S** | Ohne Ausführung aus Quelltext und Profil entscheidbar (Form, Vorhandensein, Gleichheit, Reihenfolge) | statische Analyse |
| **R** | Die Antwort hängt von etwas ab, das nicht im Repository steht (Host, Kernel, Dienstversion) | Umgebungsmessung |
| **M** | Nicht entscheidbar; braucht dokumentierte menschliche Freigabe | Freigabe |

**(2)** Die Klassen sind **Etiketten, keine Leiter**. Eine Regel darf D **und** S sein
(berechenbar und statisch prüfbar). „D mit R-Anteil" heißt: der Kern ist berechenbar,
ein Parameter ist Umgebung.

**(3)** **Eine Regel ohne Falsifikator ist keine Regel.** Fällt der einzige Falsifikator
in die Klasse M, ist der Satz Daten oder Prosa und gehört nicht in eine gültige Fassung.
Ein Entwurf (`status: draft`) darf ihn führen; Art. 10 Abs. 4 meldet ihn dann GELB.

**(4)** Fehlt einem Artikel die Klassenangabe, ist der Artikel unfertig und wird als
GELB geführt (Art. 10).

---

## 2. Begriffe

Jeder Begriff ist ein Prädikat oder eine Funktion. Es gibt keine Erläuterungssätze.

| Begriff | Bestimmung | Klasse |
|---|---|:---:|
| **Nummer** | `N(n) ⇔ n ∈ ℤ ∧ 100 ≤ n ≤ 999` | D |
| **Projektziffer** | `P(n) = ⌊n / 100⌋` | D |
| **Dekade** | `D(n) = ⌊n / 10⌋ mod 10` | D |
| **Blatt** | `B(n) = n mod 10` | D |
| **Identität** | Paar `I = (n, name)` mit `N(n)`; `n` und `name` eindeutig in der Menge der Identitäten | D |
| **Datei** | `d = (pfad, kopf, sektionen)` | S |
| **Kopf** | Abbildung *Feldname → Wert*; Schlüsselmenge nach Profilschema (Art. 5) | S |
| **beansprucht** | `beansprucht(d, I) ⇔ kopf(d).num = n(I) ∧ kopf(d).id = name(I)` | S |
| **Trägerdatei** | `träger(I) = { d \| beansprucht(d, I) }` | D |
| **Sektion** | `s = (anker, zeilenbereich)`; `anker = (ziffer, rollenname)` nach Profil | S |
| **Anker** | Zeile `# _<D> <rolle>`; sie öffnet eine Sektion | S |
| **Gerüst** | Alles vor dem Konfigurations-Attributset: Kopf, Funktionsargumente, `imports`, `let … in`, Wrapper | S |
| **Verweis** | Kante `v` mit `ziel(v) ⊆ Identitäten`; `löstAuf(v) ⇔ \|ziel(v)\| = 1` | D |
| **Profil** | `Π = (parameter, tabellen, schema)`, vollständig gegen den Vertrag aus Art. 11 | S |
| **Bindung** | Zuweisung im Dateikörper: `config.<schlüssel> = wert`, `options.<schlüssel> = …` oder — in einer Datei ohne `options` — `<schlüssel> = wert` (nackte Bindung); `inherit` erzeugt Bindungen ohne `=` | S |
| **Regel** | `Regel = (id, tatbestand, rechtsfolge, klasse, falsifikator)` | S |
| **Prüfung** | `prüfe : (Bestand, Π) → { bestanden, verletzt, ungeprüft }` | D |
| **Befund** | `b = (größe, wert, quelle, zeitpunkt)` — ohne normative Kraft | – |

**(1)** `träger` ist nur definierbar, weil `beansprucht` über den Kopf läuft. Der Kopf ist
die Quelle; Pfad und Dateiname sind abgeleitet (Art. 4).

**(2)** Ein Verweis zeigt auf eine **Identität**. Er zeigt nicht auf einen Ordner, einen
Pfad oder einen Dateinamen. Damit gibt es genau einen Zielnamensraum. Ein Verweis ist die
Kopfangabe `requires`; ein `import` ist **Nutzung**, kein Verweis.

---

## 3. Der Raum

**(1)** Jede Nummer zerfällt eindeutig:

```
n = P(n)·100 + D(n)·10 + B(n)
```

**(2)** Projektziffer, Dekadenmenge und Blattmenge sind **Profilparameter**. Sie stehen
nicht in dieses Gesetz.

**(3)** Die **Kapazität** ist `|P| · |D| · |B|`. Sie wird berechnet, nie geschrieben.

**(4)** Das **Band** ist `[min(n) · f, max(n) · f]` über alle zulässigen `n`, wobei `f`
aus der im Profil definierten Ableitungsvorschrift für den Port (`ableitung.port`) folgt.
Es wird berechnet, nie geschrieben.

**(5)** Ob das Band mit dem Portbereich des Hosts kollidiert, ist eine **R**-Aussage: sie
hängt vom Host ab, nicht von der Nummer. Sie wird gemessen und als Befund geführt —
mit Größe, Wert, Quelle und Zeitpunkt —, nicht im Profil als Parameter.

**(6)** Jede Zahl, die aus Profil und Formel folgt, darf im Normtext nicht als Literal
stehen. Steht sie doch dort, ist das ein Verstoß gegen Art. 3.

---

## 4. Artikel

### Artikel 1 — Identität ist eindeutig

**(1)** Jede Identität ist ein Paar aus Nummer und Name. Innerhalb der Menge der
Identitäten ist die Nummer eindeutig und der Name eindeutig.

**(2)** Trägt eine Identität einen im Kopf oder in der Registry deklarierten Unit-Namen,
ist auch dieser eindeutig einer Identität zugeordnet.

**(3)** Keines der drei Felder wird aus einem der anderen berechnet. Sie werden
deklariert und geprüft.

**(4)** Die Nummer einer Dienstidentität wird an **genau einer** Stelle deklariert: im
Feld `num` der Registry (`identitaetsquelle`). Kopf, Manifest, Dateiname und Karten sind
geprüfte **Spiegel** dieser Deklaration; sie dürfen die Nummer nennen, müssen mit der
Registry übereinstimmen und begründen keine zweite Quelle.

**(5)** Die Registry **deklariert**, Kopf und Dateiname **spiegeln**. Der Dateiname trägt die
Nummer als **Namensbestandteil**, nicht als Deklaration; Abweichungen zwischen Registry,
Kopf, Manifest und Dateiname sind Verstöße.

**Klasse:** D, S.
**Falsifikator:** zwei Identitäten mit gleicher Nummer, gleichem Namen oder gleichem
Unit-Namen; ein Spiegel, der von der Registry abweicht; fehlender Trägerkopf.

---

### Artikel 2 — Ableitung hat genau einen Ort

**(1)** Alle aus der Nummer abgeleiteten Werte kommen aus **einer** Funktion; die transport- und zustandsabhängige Realisierung (`deriveService`) ist eine Sicht derselben Identität und keine zweite Rechenstelle.

**(2)** Diese Funktion ist im Profil benannt. Ein zweiter Ableitungsort ist ein Verstoß,
auch wenn er dasselbe Ergebnis liefert.

**(3)** Welche Werte abgeleitet werden, mit welchen Eingaben und nach welcher Vorschrift,
steht im Profil.

**(4)** Die Ableitung ist **total** für jedes deklarierte Pflichtfeld: für jede zulässige
Nummer liefert sie einen von `null` verschiedenen Wert. Transport- und zustandsabhängige
Realisierungsfelder dürfen `null` sein, wenn das Profil sie ausdrücklich als nicht
anwendbar deklariert (z. B. kein TCP-Port bei `uds`/`none`, kein StateDir bei `stateless`);
ein fehlender Fall oder ein `null`-Zweig ohne diese Deklaration ist unzulässig.

**(5)** Ein **Options-Default** ist kein zweiter Ort, solange er die Funktion aus Abs. 2
aufruft. Wiederholt er die Rechnung, ist er ein zweiter Ort. Ein **Vergleich** liefert
keinen abgeleiteten Wert; er ist eine Prüfung, kein Ort.

**Klasse:** D.
**Falsifikator:** zwei rechnende Stellen; ein gegenüber `ableitung[wert].vorschrift`
abweichender Wert; ein Rückgabefeld ohne Eintrag in `ableitung`; ein Zweig, der ohne
Begründung nichts liefert.

---

### Artikel 3 — Der Raum folgt dem Profil

**(1)** Die Zerlegung aus §3 gilt für jede Nummer.

**(2)** Zulässige Projektziffern, Dekaden und Blätter sind Profilparameter. Eine Nummer
außerhalb des Profils ist ein Verstoß.

**(3)** Dekaden ohne Dienstrolle sind im Profil als solche markiert. Eine
**Dienst-Identität** (Kopf mit nichtleerem `provides`) in einer solchen Dekade ist ein
Verstoß; Grundlagen-Köpfe ohne `provides` sind zulässig.

**(4)** Kapazität und Band werden berechnet, nicht zitiert. Zitierte Zahlen sind ein
Verstoß, auch wenn sie zufällig stimmen.

**Klasse:** D.
**Falsifikator:** eine zitierte Zahl, auch wenn sie stimmt; eine geschriebene Zahl, die von
der Rechnung abweicht; eine Nummer außerhalb des Profils; eine Identität in einer Dekade
ohne Dienstrolle.

---

### Artikel 4 — Kopf, Name und Ordner zeigen auf dieselbe Nummer

**(1)** Der Kopf nennt die Identität der Datei.

**(2)** Dateiname und Ordner müssen zur Nummer passen; die Dekade folgt aus `num`. Der
Dateiname ist `<Nummer>-<Identität>.nix`.

**(3)** Die Registry ist die Quelle der Nummer (Art. 1 Abs. 4). Kopf, Dateiname und Ordner
sind abgeleitete Spiegel und werden gegen die Registry und den Kopf geprüft.

**(4)** Jede Moduldatei (`*.nix`) liegt in **genau einem** Dekadenordner. Zwischen der
Wurzel des Bestands und der Moduldatei steht **genau eine** Ordnerebene; eine zweite ist
ein Verstoß, auch wenn sie denselben Namen trägt. Die Wurzel trägt **nur Ordner**. Ausnahme
sind Dokumente, deren Namensstamm vor der Endung ausschließlich aus Großbuchstaben besteht
— sie gehören keiner Dekade. Ebenso zulässig sind **generierte** Dateien: ihr Name beginnt
mit `_`; die Schreibweise danach ist frei. Sie werden nicht von Hand gepflegt. Zulässig
ist außerdem der Moduleinstieg `default.nix`, die Nicht-Modul-Ordner `lib/` und `tools/`
(deren `.nix`-Dateien tragen `kind: library` bzw. `kind: tool`) sowie `host-examples/`
(Host-Konfigurationsbeispiele, keine Core-Module). Eine andere Datei in der Wurzel ist ein
Verstoß.

**(5)** Ein Dekadenordner führt Moduldateien unmittelbar. **Unterordner** in einem
Dekadenordner sind für **Daten und andere Nicht-Moduldateien** zulässig; ob und wie diese
gegliedert werden, ist **nicht entschieden** (§7). Solange Unterordner vorkommen, meldet A4
für die Nicht-Moduldateien **GELB**, nicht ROT — es fehlt die Norm, nicht die Ordnung
(Art. 10 Abs. 2). Eine **Moduldatei** in einem Unterordner ist nach Abs. 4 ein Verstoß.

**Klasse:** S.
**Falsifikator:** eine der drei Relationen bricht; ein Dateiname, der nicht
`<Nummer>-<Identität>.nix` ist; eine **Moduldatei** tiefer als eine Ordnerebene unter der
Wurzel; eine Datei in der Wurzel, deren Name weder mit `_` beginnt noch einen durchgehend
groß geschriebenen Stamm hat. Für Nicht-Moduldateien in Unterordnern gibt es **noch keinen**
Falsifikator — Abs. 5 meldet deshalb GELB, solange sie vorkommen.

---

### Artikel 5 — Der Kopf hat die Profilform

**(1)** Der Kopf enthält genau die Felder des Profils. Jedes Feld steht höchstens einmal.
Kein Pflichtfeld fehlt; kein Feld steht darin, das das Profil nicht kennt.

**(2)** Jedes Feld hat die im Profil festgelegte Form (Typ, Wertebereich, Muster). Die
Muster stehen im Profil (`kopfmuster`, `kopfzahlen`, `changelog_formen`); der Prüfer liest
sie und führt keine eigene Liste. Fehlt im Profil ein Muster, ist die Regel nicht prüfbar;
der Artikel meldet **GELB** (Art. 10 Abs. 8).

**(3)** Die Felder stehen in der im Profil festgelegten Reihenfolge.

**(4)** Ein gesetztes Feld trägt einen Wert. Eine leere Liste ist ein Wert („keine
Einträge"); ein leerer String ist keiner.

**(5)** Ein Feld, das das Profil als bedingt pflichtig markiert, ist gesetzt, sobald seine
Bedingung erfüllt ist.

**Klasse:** S.
**Falsifikator:** ein Pflichtfeld fehlt; ein fremdes oder doppeltes Feld; eine abweichende
Reihenfolge; ein Wert ohne Inhalt; ein Wert hat nicht die Profilform; ein Spiegel, der von
der Registry abweicht.

---

### Artikel 6 — Jeder Verweis löst eindeutig auf

**(1)** Jeder Verweis zeigt auf genau eine Identität.

**(2)** Ein Verweis auf null Identitäten ist tot und ein Verstoß. Ein Verweis auf mehrere
Identitäten ist mehrdeutig und ein Verstoß.

**(3)** Verweise auf Ordner, Pfade oder Dateinamen sind unzulässig; sie werden als
mehrdeutig behandelt.

**(4)** Ein Verweis auf die eigene Identität ist ein Verstoß.

**(5)** Ein Zyklus in den Abhängigkeiten ist ein Verstoß.

**(6)** Jeder angebotene Name hat genau einen Anbieter.

**Klasse:** D, S.
**Falsifikator:** eine tote Kante; eine mehrdeutige Kante; ein Selbstbezug; ein Zyklus; ein
Name, den zwei Dateien anbieten.

---

### Artikel 7 — Jede Identität hat genau einen Träger

**(1)** Jede Identität hat genau eine Trägerdatei. Zwei Träger sind ein Verstoß, auch wenn
beide dieselbe Unit erzeugen. Die Registry deklariert die Identität; fehlt der passende
Trägerkopf oder weicht er ab, ist das ein Verstoß und wird von A1 gemeldet.

**(2)** Träger ist die Datei, deren Kopf die Identität beansprucht.

**(3)** Konto und Unit dürfen **verschiedene Erzeuger** haben. Beide Erzeuger werden im
Kopf benannt: `account_producer` für das Konto und `unit_producer` für die Unit; der Träger
bleibt genau einer. Ein fremder Erzeuger ist eine **Delegation**, kein zweiter Träger.

**(4)** Wird eine Unit in einer Datei erzeugt, deren Kopf eine andere Identität
beansprucht, ist das ein Verstoß gegen Absatz 1 — außer die Datei ist im Kopf des Trägers
nach Absatz 3 als Erzeuger benannt.

**(5)** Ein **Sammelträger** (Factory) darf in `provides` mehrere Dienstidentitäten
führen; jede Identität wird in genau einer Datei beansprucht, ihre Nummer steht in der
Registry, und die Datei trägt die Nummer des Sammelträgers (z. B. `531-core-arrs`).

**Klasse:** S.
**Falsifikator:** zwei Träger; eine Unit ohne passenden Kopf; ein Delegationsziel, das im
Kopf nicht benannt ist.

---

### Artikel 8 — Sektionen haben Form

**(1)** Eine Datei **kann** ihren Inhalt in Sektionen gliedern. Sektionsanker sind
optional; wenn sie verwendet werden, beginnt jede Sektion mit genau einem Anker und die
folgenden Absätze gelten.

**(2)** Ein Anker besteht aus Ziffer und Rollenname. Der Rollenname stammt aus dem Profil.
Ein anderer Name ist ein Verstoß, auch wenn er dasselbe bedeutet.

**(3)** Je Datei höchstens eine Sektion pro Anker. Die Anker stehen in aufsteigender
Reihenfolge ihrer Ziffer.

**(4)** Eine Sektion ist nicht leer: Zwischen zwei Ankern steht mindestens eine wirksame
Codezeile.

**(5)** Das Gerüst trägt keinen Anker.

**(6)** Das Profil legt fest, welche Anker je Dateikategorie zulässig oder empfohlen sind.
Derzeit besteht für keine Kategorie ein Pflichtanker.

**(7)** Das Profil ordnet jeder Dateikategorie ein Paar aus Pflichtanker und
SektionenErlaubt zu. Der Pflichtanker ist ein fester Anker, der symbolische Wert
`traeger` (Trägeranker `_<D>` der eigenen Nummer) oder keiner; SektionenErlaubt bestimmt,
ob die Kategorie Sektionen tragen darf. Abs. 4 gilt unverändert: Eine vorhandene Sektion
ist nie leer. Eine Kategorie ohne Pflichtanker darf Sektionen tragen, sofern
SektionenErlaubt zutrifft; ein Pflichtanker besteht nicht.

**(8)** Das Gerüst vor dem sektionierten Körper darf `let`-Ausdrücke tragen. Im
sektionierten Körper ist ein `let` unzulässig: Seine Bindungen wären keiner Sektion
zugeordnet.

**(9)** **Gerüst** ist alles vor dem Konfigurations-Attributset des Moduls: Kopf,
Funktionsargumente, `let … in` und Wrapper; `args@{…}:` ist eine gültige Argumentliste.
Ein `imports`-Attribut am Anfang des Modul-Attributsets gehört noch zum Gerüst. Das
Konfigurations-Attributset ist der sektionierte Körper. Die Argumentliste eines
mehrzeiligen Modulkopfs zählt zum Gerüst. Die Grenze folgt aus der Funktion der Teile,
nicht aus der Formatierung.

**(10)** Ein **Anker** ist ein Kommentar-Token `# _<D> <Rollenname>`, das allein auf seiner Zeile
steht und weder in einer Zeichenkette noch in einem Blockkommentar liegt. Eine Zeile in
einer Zeichenkette oder einem Kommentar ist kein Anker.

**Klasse:** S.
**Falsifikator:** doppelter Anker; falscher Rollenname; absteigende oder gleiche
Ziffernfolge; leere Sektion; Anker im Gerüst; Sektion in einer Kategorie ohne Sektionen;
ein `let` in einem sektionierten Körper; eine Gerüstgrenze aus einer Zeile in
Zeichenkette oder Kommentar; ein Anker in Zeichenkette oder Blockkommentar.

---

### Artikel 9 — Sektionen haben Inhalt

**(1)** Jede Bindung auf Deklarationsebene des sektionierten Körpers gehört genau einer
Sektion; verschachtelte Sub-Attribute und Bindungen im Gerüst sind abgegrenzt und gehören
keiner Sektion.

**(2)** Berührt eine Bindung mehrere Dekaden, wird sie geteilt. Sie darf nicht in zwei
Sektionen vollständig wiederholt werden.

**(3)** Welche Konstrukte je Anker zulässig und welche unzulässig sind, steht im Profil.

**(4)** Der Vollzug vergleicht die **deklarierte** Sektion mit der aus der Bindung
**abgeleiteten** Dekade. Eine Abweichung ist ein Verstoß.

**(5)** Ist die Dekade einer Bindung nicht ableitbar, gilt sie als **ungeprüft**, nicht als
konform. Ungeprüft ist GELB (Art. 10). Ist sie **mehrdeutig** — sind ihr zwei oder mehr
Dekaden zugeordnet —, ist das ein **Verstoß**, nicht ungeprüft.

**(6)** Eine Bindung in einer Datei, die Optionen deklariert, wird als
`config.<schlüssel>` geschrieben. Das Präfix ist **Namensraum, nicht Dekade**: für die
Zuordnung zählt der Schlüssel dahinter. Eine Datei, die `options` führt und daneben
nackte Bindungen stellt, ist ungültig — ihr Artikel meldet ROT.

**Klasse:** D, S.
**Falsifikator:** eine Bindung in einer Sektion, deren Dekade von der abgeleiteten
abweicht; ein unzulässiges Konstrukt im Anker; eine mehrfach vollständig deklarierte
Bindung; eine Bindung mit mehrdeutiger Dekade; eine nackte Bindung neben `options`.

---

### Artikel 10 — Status wird berechnet, nicht behauptet

**(1)** Jeder Artikel besteht aus benannten Teilbedingungen.

**(2)** Jede Teilbedingung hat einen Falsifikator: die Mutation, die sie rot macht.
Schließt eine Teilbedingung Syntax aus (Kommentare, Zeichenketten), belegt zusätzlich eine
**Gegenprobe**, dass sie nicht zu breit ist: ein Fall, der die Regel nicht verletzt, bleibt
GRÜN.

**(3)** Der Status eines Artikels ist:

| Status | Bedingung |
|---|---|
| **GRÜN** | alle Teilbedingungen bestanden |
| **ROT** | mindestens eine Teilbedingung verletzt |
| **GELB** | mindestens eine Teilbedingung ungeprüft (kein Falsifikator oder nicht messbar) |
| **NICHT GEFORDERT** | Artikel im Profil abgeschaltet, mit Begründung und Freigabe |

Es gilt die Reihenfolge **NICHT GEFORDERT, ROT, GELB, GRÜN**: eine verletzte Teilbedingung
wird nie von einer ungeprüften überdeckt. Die Ausnahmen stehen abschließend in Abs. 6,
Abs. 8, §0 Abs. 9 und §6 Abs. 3. Die **Freigabe** des Profils ist kein Status, sondern ein
eigenes Feld.

**(4)** Ein Artikel ohne Falsifikator ist **GELB**, nie GRÜN.

**(5)** Die **Deckung** eines Artikels ist der Anteil seiner Teilbedingungen mit
Falsifikator. Sie wird berechnet, nicht geschätzt.

**(6)** Ein Beschluss, der als Ziel beschlossen und im Bestand nicht umgesetzt ist, ist ein
**Migrationsfall**. Ziel, Messung, Falsifikator, Frist und Stand werden als Befund geführt,
nicht im Profil. Er meldet GELB, solange eine ISO-8601-Frist gesetzt ist, die nicht vor dem
Prüftag liegt. Ohne Frist oder nach Fristablauf ist er ROT. Ein erledigter Eintrag bleibt
als Nachweis im Befund erhalten. Die Frist betrifft nur den Status — die Regel bleibt in
Kraft. Alle Pflichtspalten (ID, Beschluss, SOLL, IST, Falsifikator, Frist, Stand) müssen
nichtleer sein. Die Klasse ist D, R (Prüftag).

**(7)** **Auswertbarkeit ist Vorbedingung, kein Artikel.** Ein Bestand, der sich nicht
auswerten lässt, ist **ROT** — unabhängig von allen Teilbedingungen. Zusammen mit A0 bildet
sie die zwei Vorbedingungen: `GESETZ VOLLSTÄNDIG` und `AUSWERTBAR`. Die Prüfung der Form
(A0–A11) und die Prüfung der Bedeutung (Auswertung) sind getrennt; ein grünes Formurteil
ohne Auswertung ist **unvollständig**, nicht grün.


**(8)** **Gesamtstatus und Rechtsfolge.** Der Status je Artikel (Abs. 3) wird zu genau einem
Gesamtstatus zusammengefasst:

| Gesamtstatus | Bedingung | Rechtsfolge |
|---|---|---|
| **ROT** | A0 rot **oder** mindestens ein Artikel ROT | Vollzug sperrt; keine Freigabe |
| **GELB** | kein ROT und mindestens ein Artikel GELB | Vollzug meldet; keine Freigabe |
| **NICHT GEFORDERT** | alle Artikel abgeschaltet | nicht konform |
| **GRÜN** | A0 grün, mindestens ein Artikel GRÜN und jeder Artikel GRÜN oder NICHT GEFORDERT | Bestand ist **konform** |

Die Reihenfolge ist ROT, GELB, GRÜN; NICHT GEFORDERT ist neutral. **Konform** ist ein
Bestand genau dann, wenn A0 grün ist, mindestens ein Artikel GRÜN meldet und jeder Artikel
GRÜN oder NICHT GEFORDERT meldet.
Ein fehlendes Profilmuster oder ein fehlender Vertragsparameter macht den **davon
abhängigen** Artikel GELB (Art. 11 Abs. 4), nie GRÜN und nie ROT. **A11 selbst** meldet
ROT, wenn der Vertrag unvollständig ist: das Profil ist dann falsch, nicht ungeprüft.
Ist das Profil **nicht freigegeben** (fehlende oder abweichende Prüfsumme), meldet A11
**GELB** (Art. 11 Abs. 3 und 7).

**Klasse:** D, R.
**Falsifikator:** eine Teilbedingung ohne Mutation, die GRÜN meldet; ein Status, der nicht
aus Teilbedingungen folgt; ein Beschluss ohne Frist, der GELB meldet; ein Beschluss mit
abgelaufener Frist, der nicht ROT meldet; ein Bestand, der nicht auswertet und trotzdem
GRÜN meldet; eine Bedingung, die Syntax ausblendet, ohne Gegenprobe; eine Deckung, die
geschätzt statt gezählt ist.

---

### Artikel 11 — Das Profil ist Vertrag

**(1)** Das Profil liefert die Parameter aus dem Vertrag in Absatz 5. Keine Regel darf
einen Parameter benutzen, der nicht im Vertrag steht.

**(2)** Das Profil ist Daten, nicht Prosa. Jeder Parameter hat Typ und Wertebereich.
Messwerte und Migrationsstände sind Befunde und keine Profilparameter.

**(3)** Das Profil ist erst verbindlich, wenn es freigegeben ist (§6). Vorher ist es ein
Vorschlag und der Vollzug meldet GELB.

**(4)** Fehlt ein Parameter oder fehlt in einem Parameter ein Pflichtinhalt nach Abs. 6,
ist die davon abhängige Regel **nicht prüfbar** und ihr Artikel GELB — nicht GRÜN.

**(5) Profilvertrag.** Genau diese Parameter muss ein Profil liefern; weitere Parameter
sind unzulässig (Abs. 1).

| Parameter | Typ | Zweck |
|---|---|---|
| `identitaetsquelle` | Bezeichner | Ort der Registry-Deklaration, gegen die Köpfe/Manifeste geprüft (Art. 1 Abs. 4, Art. 7) |
| `projektziffern` | Menge | zulässige `P` |
| `dekaden` | Menge | zulässige `D` |
| `blaetter` | Menge | zulässige `B` |
| `struktur_dekaden` | Menge | Dekaden ohne Identität (nur Ordner und Anker) |
| `struktur_blaetter` | Menge | Blätter ohne Identität (Dekaden-Datei) |
| `dekadenrollen` | Abbildung `D → Rollenname` | Ankernamen, Ordnerrollen |
| `ordnernamen` | Abbildung `D → Ordnername` | Einsortierung |
| `ableitungsfunktion` | Bezeichner | der eine Ort (Art. 2) |
| `ableitung` | Abbildung `Wert → (Eingaben, Vorschrift)` | welche Werte, mit welchen Eingaben und nach welcher Vorschrift (Art. 2 Abs. 3) |
| `ableitungseingaben` | Liste von Bezeichnern | erlaubte Eingaben der Ableitungsfunktion (Art. 2 Abs. 2) |
| `realisierung` | Abbildung `Feld → (Bedingung, Wert)` | transport-/zustandsabhängige Realisierungsfelder (`deriveService`) |
| `migrationsbeschluesse` | Liste | offene Migrationsfälle (Art. 10 Abs. 6) |
| `rmesswerte` | Liste | R-Messwerte mit Quelle und Datum (§3 Abs. 5) |
| `kopffelder` | Liste `(Name, Pflicht)` | Kopfschema (Art. 5); die Form steht in `kopfmuster` |
| `kopfmuster` | Abbildung `Feld → Muster` | Form der Kopffelder (Art. 5 Abs. 2) |
| `kopfzahlen` | Abbildung `Feld → (min, max)` | Anzahlbereiche der Kopffelder (Art. 5 Abs. 2) |
| `changelog_formen` | Menge | zulässige Changelog-Endungen (Art. 5 Abs. 2) |
| `abgeschaltete_artikel` | Liste `(Artikel, Begründung, Freigabe)` | Artikelabschaltung (Art. 10 Abs. 3) |
| `ankergrammatik` | Muster | Form des Ankers (Art. 8) |
| `dateikategorien` | Abbildung `Kategorie → (Pflichtanker, SektionenErlaubt)` | Art. 8 Abs. 6 und 7 |
| `sektionszuordnung` | Abbildung `Anker → (erlaubt, verboten)` | Art. 9 Abs. 3 |

**(6)** `kopffelder` ist nur vollständig, wenn es `id` als Pflichtfeld führt (Form: String,
Wert = Name der Identität). Eine Registry-Identität entsteht nur aus einem Kopf mit
nichtleerem `provides` (**Dienst-Identität**); Grundlagen-Köpfe ohne `provides` sind in
`struktur_dekaden`/`struktur_blaetter` zulässig und stehen nicht in der Registry. Die
Registry an `identitaetsquelle` ist die **Deklarationsquelle** der Dienst-Identitäten;
Köpfe und Manifeste sind Spiegel und werden gegen sie geprüft (Art. 1 Abs. 4). Ein
Registry-Eintrag ohne passenden `provides`-Kopf und ein `provides`-Kopf ohne
Registry-Eintrag sind Verstöße.

**(7)** Die **Freigabe** ist ein Datensatz aus vier Feldern: `approved_by` (ein Mensch),
`approved_at` (ISO-8601), `approved_fassung` (Nummer des Gesetzes) und `fingerprint`
(kanonisch `gesetz=<64hex>,profil=<64hex>,pruefer=<64hex>`). `gesetz` und `pruefer` werden
über ihre rohen UTF-8-Dateibytes gehasht. `profil` wird als UTF-8-Text gelesen,
universelle Zeilenenden werden auf LF normalisiert, ausschließlich die vier
Freigabezeilen (`approved_by`, `approved_at`, `approved_fassung`, `fingerprint`) werden
entfernt; die verbleibenden Zeilen werden mit `\n` verbunden und mit genau einem
abschließenden `\n` gehasht. Fehlt ein Feld, ist `approved_fassung` nicht die aktuelle
Gesetzesfassung, weicht eine Prüfsumme ab oder entspricht `fingerprint` nicht exakt dem
kanonischen Format, ist das Profil **nicht** freigegeben; Abs. 3 gilt. Ein selbst gesetztes
`approved_by` ohne Prüfsumme ist keine Freigabe.

**Klasse:** S, M.
**Falsifikator:** eine Regel benutzt einen Parameter außerhalb des Vertrags; ein Parameter
ohne Typ oder Wertebereich; ein
Pflichtparameter fehlt; das Profil ist nicht freigegeben und der Vollzug meldet GRÜN; eine
Freigabe ohne Urheber, Zeitpunkt, Fassung oder Prüfsumme.

---

## 5. Artikel zu Prüfung

**(1)** Jeder Artikel hat genau eine Prüfung, und sie trägt dieselbe Nummer:

| Artikel | Prüfung | Gegenstand |
|:---:|:---:|---|
| 1 | A1 | Identität eindeutig |
| 2 | A2 | Ableitung, ein Ort |
| 3 | A3 | Raum aus Profil |
| 4 | A4 | Kopf, Name, Ordner |
| 5 | A5 | Kopf-Form |
| 6 | A6 | Verweis eindeutig |
| 7 | A7 | Träger |
| 8 | A8 | Sektionsform |
| 9 | A9 | Sektionsinhalt |
| 10 | A10 | Status und Deckung |
| 11 | A11 | Profil ist Vertrag |

Es gibt **keine zweite Nummernebene**. Die Teilbedingungen einer Prüfung tragen Namen,
keine eigenen Kennungen: „A11 rot" heißt „Artikel 11 verletzt", nie etwas anderes.

**(2)** Vor allen elf Prüfungen steht eine Pflichtprüfung **A0**: Zielblock und Anhang A
sind vorhanden. Anhang A ist bereinigt, wenn kein abgelöster Begriff aus Spalte 2
außerhalb dieser Spalte im normativen Text als Fachbegriff verwendet wird; historische
Erwähnungen in Befunden und Archiven sind ausgenommen. Fehlt eines oder ist Anhang A
nicht bereinigt, lautet das Gesamtergebnis **ROT**, unabhängig von allen Artikeln.

**(3)** **Prüfgegenstand ist der Bestand dieser Ablage**, nicht ein fremdes Repository.
Ein Fremdbestand ist Anschauungsmaterial; er wird nicht gemessen und nicht repariert.

**(4)** Jede Prüfung nennt ihre Teilbedingungen und deren Falsifikator. Eine
Teilbedingung ohne Falsifikator ist **ungeprüft** und macht den Artikel GELB
(Art. 10 Abs. 2 und 4).

**(5)** Ein Artikel, dessen Prüfung den Bestand nicht erreicht, ist **nicht geprüft**.
Das ist ein Mangel der Prüfung, nicht des Bestands.

---

## 6. Änderungsverfahren

**(1)** Artikel und Prüfung ändern sich im **selben Schritt**. Kein Artikel ohne Prüfung,
keine Prüfung ohne Artikel.

**(2)** Jede Änderung nennt: Artikel, Tatbestand, Rechtsfolge, Klasse, Falsifikator. Fehlt
einer dieser fünf Teile, ist die Änderung unvollständig.

**(3)** Eine Änderung, die den Bestand rot macht, braucht einen Migrationsplan mit Frist.
Bis zum Ablauf der Frist meldet der betroffene Artikel **GELB**, nicht GRÜN.

**(4)** Eine Profiländerung ist eine Datenänderung mit Freigabe. Sie durchläuft **nicht**
das Artikelverfahren — außer sie ändert den Vertrag aus Art. 11 Abs. 5.

**(5)** Eine **Rücknahme** ist eine Änderung wie jede andere. Sie wird begründet und
versioniert, nicht stillschweigend vollzogen.

**(6)** Ein Freeze nennt Fassung, Datum und Prüfsumme der drei Schichten. Nach dem Freeze
gilt nur noch dieses Verfahren.

---

## 7. Nicht geregelt

| Gegenstand | Warum nicht |
|---|---|
| Portbereiche und ihre Kollision mit dem Host | R-Aussage; Befund außerhalb des Profils (§3 Abs. 5) |
| Unit-Makros und Dienst-Syntax | Plattformregel; eigener Lint (Art. 8/9 setzen sie voraus) |
| Ob ein Dienst fachlich sinnvoll ist | keine messbare Eigenschaft |
| Reihenfolge von Ordnern außerhalb des Repositories | nicht Gegenstand (§0 Abs. 2) |
| Dokumentationsordnungen anderer Projekte | nicht Gegenstand (§0 Abs. 2) |
| Menschenlesbarkeit von Namen | M; Freigabe, kein Falsifikator |
| Container-Engines (Docker, Podman, Kubernetes) und fremde Distributionen (Unraid) | Der Bestand ist NixOS + systemd. Eine zweite Laufzeitumgebung wäre ein zweiter Träger derselben Sache — genau das, was Art. 7 verbietet. |
| Unterordner in Dekadenordnern (Datendateien ohne Modul) | Nicht entschieden. Art. 4 Abs. 5 beobachtet sie; A4 meldet GELB, solange sie vorkommen — ohne Falsifikator, also ohne Sperre. |

---

## Anhang A — Vokabular

Verbindliche Benennung. Die rechte Spalte sagt, was gemeint ist; die mittlere nennt die
abgelösten Wörter. Sie sind ab dieser Fassung kein Fachbegriff mehr. In den Befunden und im
Archiv bleiben sie stehen — das ist Historie, kein Bestand.

| Kanonisch | Abgelöst | Was damit ausgedrückt wird |
|---|---|---|
| **Gesetz** | Normtext, Regelwerk, Legislative | die Regeln als Text, ohne Werte |
| **Profil** | Verordnung, Vertrag, Parameterliste | die Werte als Daten: Mengen, Namen, Muster, Schemata |
| **Prüfer** | Scanner, Werkzeug, Messinstrument, Exekutive | das Programm, das Gesetz und Profil gegen den Bestand hält |
| **Vollzug** | – | die Tätigkeit des Prüfers: prüfen, melden, sperren |
| **Befund** | Messung, Fund, Audit, Ampel | das Ergebnis: Größe, Wert, Quelle, Zeitpunkt — ohne normative Kraft |
| **Rahmen** | Dezimalrahmen, Ground Truth, System, Ordnung | die Einheit aus Modell, Gesetz, Profil, Prüfer und Befund |
| **Ablage** | Ground Truth (als Ordner), Vault | der Ordner, in dem der Rahmen liegt |
| **Modell** | Fundament, Formelsammlung, Axiomatik | die formale Grundlage in §2 und §3 dieses Gesetzes, keine Schicht |
| **Dekade** | Zweckordner, Zweck (als Ziffer) | `D(n)`; die Dekadenziffer im Nummernraum |
| **Identität** | ID, Schlüssel, Eintrag | das Paar `I = (n, name)` mit `N(n)` |
| **Nummer** | Zahl, Wertziffer, Dezimalwert | `N(n)`; eindeutig, unveränderlich, nie wiederverwendet |
| **Trägerdatei** | Träger (bei Art. 7), Eigentümer | die Datei, deren Kopf die Identität beansprucht |
| **Anker** | Marker, Kapitelmarker, Überschrift | die Zeile, die eine Sektion öffnet |
| **Sektion** | Abschnitt, Kapitel, Block | der Bereich vom Anker bis zum nächsten Anker |
| **Bindung** | Block, Eintrag (als Inhalt), Zuweisung (als Ganzes) | eine Bindung im Dateikörper; ihre Sektion folgt aus dem Feldnamen |
| **Prüfung** | Messung (als Soll/Ist), Check | der Vergleich Bestand gegen Norm |
| **Messung** | – | eine R-Aussage: Host, Kernel, Dienstversion |
| **Prüffall** | Fixture, Testfall | künstlicher Bestand mit bekanntem Soll-Ergebnis |
| **Ratschen-Prüffall** | Blindstelle, Regressionstest | Prüffall, der bewusst als Verstoß geführt wird, bis die Regel greift |

*Fassung: 3.1 — 2026-12-16*

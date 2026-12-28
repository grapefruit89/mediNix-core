---
title: F2 — Semantik von `medinix.hostIntegration.nftables`
status: active
---
# F2 — Semantik von `medinix.hostIntegration.nftables`

> **Audit-Status (Issue #80):** abgeschlossen, Entscheidungsvorlage; offene Punkte sind Entscheidungen des Auftraggebers, keine aktive Arbeitsliste. Archiv-Ort nach `docs/CONVENTIONS.md` (`docs/audit/<jahr-monat>/` ist das einzige Archiv fuer Ausgemustertes); nicht als aktive Wahrheit lesen.


> **Auftrag:** Sonderauftrag F2. Vollständige Untersuchung der Option
> `medinix.hostIntegration.nftables` und eigenständige Entscheidungsvorlage.
>
> **Grenzen:** reiner Audit + Architekturentwurf. Keine Implementierung, keine Builds,
> keine Evaluation mit Seiteneffekten, keine Commits. Einzige angelegte Datei ist dieser
> Bericht.
>
> **Lesart:** Jede Zeile trägt ihr Etikett.
> **Ist-Zustand** = gelesener Code, mit `Datei:Zeile`.
> **Folge** = daraus abgeleitet, nicht separat gemessen.
> **Vorschlag** = Entwurf, nicht beschlossen.
> **Offen** = Entscheidung liegt beim Auftraggeber.
>
> **Quellen:** `/home/moritz/repos/mediNix-core` (Code, ADRs, `flake.nix`) und
> `/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config` (Host, read-only).
> q958 wurde nicht kontaktiert.

---

## 1. Ist-Semantik

### 1.1 Definition

**Ist-Zustand** — `/home/moritz/repos/mediNix-core/default.nix:99-106`:

```nix
nftables = lib.mkOption {
  type = lib.types.enum [ "external" "managed" "off" ];
  default = "external";
};
```

| Merkmal | Befund | Stelle |
|---|---|---|
| Typ | `enum [ external managed off ]` | `default.nix:100-104` |
| Default | `"external"` | `default.nix:105` |
| Beschreibung | **fehlt vollständig** — kein `description`-Attribut | `default.nix:99-106` |
| Abgrenzung | Schwesteroption `reverseProxy` hat eine Beschreibung (Drei-Zustands-Doku, „import does not mean take over") | `default.nix:92-97` |

**Ist-Zustand:** Die Option ist die einzige der fünf `hostIntegration`-Optionen ohne
Beschreibung. `reverseProxy` (92-97), `firewall` (107-114), `storage` (115-122) und `vpn`
(123-130) sind ebenfalls unbeschrieben — nur `reverseProxy` nicht. Die Semantik von
`nftables` ist damit nirgends im Optionsbaum erklärt.

### 1.2 Was die drei Werte heute tatsächlich tun

**Ist-Zustand** — vollständige Verbraucherliste (siehe §3 für Details):

| Wert | Wirkung | Stelle |
|---|---|---|
| `managed` | `networking.nftables.enable = true` (plain, nicht `mkDefault`) | `50-foundation/502-host.nix:85` |
| `managed` | `networking.nftables.tables` += `cfg.recommended.nftables` | `50-foundation/502-host.nix:86-88` |
| `managed` | Tabelle `medinix_ratelimit` (D-27-03, Port 80) | `52-security/520-core-security.nix:157-169` |
| `managed` | CrowdSec-Firewall-Bouncer wird aktiviert | `51-ingress/516-crowdsec.nix:51,196-203` |
| `external` | Guard: „VPN/usenet braucht nftables, Host muss es einschalten" | `59-guardrails/591-cross-domain.nix:47-48,218-224` |
| `off` | **keine eigene Wirkung** — wird von keinem Verbraucher gesondert behandelt | — |

### 1.3 „off" — deklariert ≠ wirkt

**Ist-Zustand:** `off` unterscheidet sich von `external` an **genau einer** Stelle:
`591-cross-domain.nix:48` prüft `== "external"`. Mit `off` entfällt damit der Guard, der
bei aktivem VPN/Usenet fordert, dass irgendjemand nftables einschaltet:

```nix
wantsNft =
  cfg.hostIntegration.nftables == "external" && (cfg.vpn.enable || cfg.usenet-confinement.enable);
```

`off` schaltet also **nichts** ab. Es entfernt nur eine Prüfung.

**Folge:** `off` ist kein „Komponente deaktiviert", sondern „keine Aussage — und keine
Nachfrage". Wer `off` setzt, um „nftables nicht anzufassen", verliert still den einzigen
Guard, der bei `external` noch nach dem Betreiber fragt. Der Name verspricht mehr als der
Code hält.

**Ist-Zustand (Gegenprobe):** Die Option `hostIntegration.vpn` hat **null** Verbraucher
(`rg 'hostIntegration\.vpn'` → nur die Definition `default.nix:123-130`). Das ist kein
Einzelfall, sondern das Muster: der `hostIntegration`-Block ist teils Vertrag, teils
Beschriftung.

### 1.4 `recommended.nftables` — der Publish-Kanal ist leer

**Ist-Zustand:**

- Deklaration: `default.nix:148-152` (`attrsOf anything`, `internal = true`, default `{ }`).
- Schreiber: **keiner.** `rg 'recommended\.nftables'` liefert genau zwei Treffer:
  die Deklaration und den Leser `502-host.nix:88`.
- Leser: `502-host.nix:86-88` merged den leeren Attrset in `networking.nftables.tables`.

**Folge:** Der in ADR-0003 §1 als „Publish-Don't-Apply"-Kanal bezeichnete Weg
(`medinix.recommended.*`) ist für nftables **leer**. `managed` bedeutet heute faktisch nur
„schalte den nftables-Daemon ein" — die versprochenen Basis-Empfehlungen existieren nicht.
Die tatsächlichen Tabellen kommen aus `525` und `526`, und die lesen **nicht** diese Option,
sondern `networking.nftables.enable`.

### 1.5 Zusammenfassung der Ist-Semantik

**Ist-Zustand, in einem Satz:**
`hostIntegration.nftables` ist heute ein **Schalter für den nftables-Daemon plus zwei
Verbraucher-Freigaben** (Rate-Limit, Bouncer) — und **keine** Aussage darüber, wer die
Paketfilter-Regeln schreibt. Genau diese Aussage behauptet der Name.

---

## 2. Options- und Abhängigkeitsdiagramm

**Ist-Zustand.** Es existieren zwei getrennte Wirkungsketten, die sich nur an **einer**
Stelle berühren (`502:85`):

```
                    ┌──────────────────────────────────────────────┐
                    │ medinix.hostIntegration.nftables             │
                    │ enum external | managed | off  (Default ext.)│
                    └───────────────┬──────────────────────────────┘
                                    │
        ┌───────────────────────────┼───────────────────────────┐
        │ == "managed"              │ == "managed"              │ == "external"
        ▼                           ▼                           ▼
 ┌──────────────┐          ┌──────────────────┐        ┌────────────────────┐
 │ 502:85       │          │ 520:157          │        │ 591:48             │
 │ nftables     │          │ medinix_ratelimit│        │ wantsNft           │
 │ .enable=true │          │ (Port 80, D-27-03)│       │ → 591:219 Guard    │
 └──────┬───────┘          └──────────────────┘        └────────────────────┘
        │                  ┌──────────────────┐
        │                  │ 516:51/196       │
        │                  │ crowdsec-bouncer │
        │                  └──────────────────┘
        │
        │  (einzige Brücke: der Daemon-Schalter)
        ▼
 ┌──────────────────────────────────────────────────────────────────┐
 │ networking.nftables.enable                                       │
 │                                                                  │
 │  Schreiber:  502:85 (managed)  ·  Host (z.B. q958 host.nix:96)   │
 │              · vm-smoke-test.nix:50 · vpn-confinement.nix:48     │
 └───────┬──────────────────────────────────┬───────────────────────┘
         │                                  │
         ▼                                  ▼
 ┌───────────────────────┐        ┌──────────────────────────────────┐
 │ 525:225/247           │        │ 526:220  (Assertion: MUSS true)  │
 │ medinix_vpn_mark      │        │ 526:253  medinix_zonen           │
 │ medinix_vpn_filter    │        │   chain input, policy drop       │
 │ (Killswitch)          │        │ (EIGENTÜMER des INPUT-Pfads)     │
 └───────────────────────┘        └──────────────────────────────────┘

         ⚠ 526 liest hostIntegration.nftables NICHT. 0 Treffer.
```

**Folge:** Die Option steuert den **Daemon**, nicht die **Regeln**. Der Eigentümer der
Regeln (`526`) hängt an einer anderen Variablen. Damit kann `external` („Host besitzt")
gleichzeitig mit einer von mediNix besessenen `policy drop`-Kette gelten — siehe §5.

**Ist-Zustand, Zusatz:** `526` ist zusätzlich **nicht** an `medinix.enable` gebunden, sondern
nur an `security.zones.enable` (`526:209`). Die Zonen-Firewall kann also ohne den Rest des
Stacks aktiv sein.

---

## 3. Verbraucheranalyse

Für jeden Verbraucher: Aktivierungsbedingung · weitere Abhängigkeiten · Defaults ·
resultierende NixOS-Optionen · Verhalten bei Widerspruch · Verhalten bei `external`/`off`.

### V1 — `502-host.nix:85` — Daemon-Schalter

| | |
|---|---|
| Bedingung | `cfg.hostIntegration.nftables == "managed"` (`502:85`) |
| Vorschaltung | `lib.mkIf cfg.enable` (`502:79`) — ohne `medinix.enable` keine Wirkung |
| Wert | `true`, **plain** (kein `mkDefault`) |
| Ergebnis | `networking.nftables.enable = true` |
| Defaults | NixOS: `networking.nftables.enable = false` (belegt, §Anhang A) |
| `external` / `off` | identisch: keine Zuweisung, NixOS-Default bleibt |

**Widerspruchsverhalten (Folge):** Setzt der Host `networking.nftables.enable = false`
(plain) und mediNix `managed` (`true`, plain), stehen zwei **gleichrangige** Definitionen
gegeneinander. NixOS bricht dann mit einem Typ-/Merge-Fehler ab, dessen Meldung den Grund
(„hostIntegration.nftables = managed") **nicht** nennt. Es gibt für diesen Fall keine
Assertion mit Klartext. Vergleich: `firewall = managed` benutzt `lib.mkDefault true`
(`502:82-84`) **und** hat eine Assertion (`520:104-113`). Für `nftables` fehlt beides.

### V2 — `502-host.nix:86-88` — Publish-Kanal (leer)

| | |
|---|---|
| Bedingung | `cfg.hostIntegration.nftables == "managed"` |
| Wert | `cfg.recommended.nftables` = `{ }` (nie geschrieben, §1.4) |
| Ergebnis | `networking.nftables.tables` += `{ }` — No-Op |

**Folge:** Dieser Verbraucher ist heute wirkungslos. Er ist der einzige Ort, an dem die
Option „Empfehlungen veröffentlichen" bedeuten *könnte* — der Kanal ist aber nicht gefüllt.

### V3 — `520-core-security.nix:156-169` — D-27-03 Rate-Limit Port 80

```nix
(lib.mkIf (cfg.enable && cfg.firewall.rateLimitPort80 && cfg.hostIntegration.nftables == "managed")
  { networking.nftables.tables.medinix_ratelimit = { … tcp dport 80 meter flood-http … }; })
```

| | |
|---|---|
| Bedingung | `medinix.enable` ∧ `rateLimitPort80` ∧ `nftables == "managed"` (`520:157`) |
| Default `rateLimitPort80` | **`true`** (`520:64-68`) |
| Default `nftables` | `"external"` (`default.nix:105`) |
| Ergebnis | Tabelle `medinix_ratelimit`, `family = inet`, chain `ingress_limit`, `priority filter - 1`, `policy accept`, Drop über 25/min burst 50 |
| `external` | **Regel existiert nicht**, obwohl `rateLimitPort80 = true` |
| `off` | wie `external` |

**Ist-Zustand (bekannt, bestätigt):** Auf q958 gilt `external` (Option nirgends gesetzt) →
D-27-03 ist dort **inaktiv**. Der Guard prüft die **Eigentümerschaft**, nicht die
**Option** — `rateLimitPort80 = true` ist dort eine Absichtserklärung ohne Wirkung.
Dokumentiert in `docs/adr/ADR-52-security.md:56-60`.

**Folge:** Dieselbe Anlage wie in §1.3: ein Default (`true`) plus ein zweiter Schalter, der
ihn still entwertet. Der Benutzer sieht „an", der Kernel sieht nichts.

### V4 — `520-core-security.nix:115-122` — XOR der Paketfilter-Eigentümer

```nix
assertion = !(cfg.hostIntegration.firewall == "managed" && cfg.hostIntegration.nftables == "managed");
```

| | |
|---|---|
| Bedingung | immer, unter `medinix.enable` (`520:93`) |
| Aussage | `firewall = managed` und `nftables = managed` schließen sich aus |
| Blindstelle | prüft **nur** das Paar `firewall`/`nftables` — `security.zones` kennt die Assertion nicht |

**Folge:** `nftables = "managed"` **zusammen mit** `security.zones.enable = true` ist heute
erlaubt. Beide würden Tabellen in denselben INPUT-Pfad schreiben (`medinix_ratelimit` und
`medinix_zonen`). Das ist technisch verträglich (verschiedene Prioritäten, additives
Accept), aber es ist eine ungeprüfte Kombination zweier „Eigentümer"-Behauptungen.

### V5 — `520-core-security.nix:104-113` — C1 (nur `firewall`, nicht `nftables`)

| | |
|---|---|
| Bedingung | `firewall == "managed"` → fordert `networking.firewall.enable ∨ networking.nftables.enable` |
| Bezug auf `nftables` | **keiner** |

**Folge:** Für `nftables = "managed"` existiert **kein** Gegenstück zu C1. Es gibt keine
Assertion der Form „`managed` gesetzt, aber keine Tabelle gerendert". `managed` kann also
einen nftables-Daemon ohne jede mediNix-Regel bedeuten (wenn `zones` aus ist und
`rateLimitPort80` aus ist und CrowdSec aus ist).

### V6 — `516-crowdsec.nix:51,68-76,113-142,196-203` — Firewall-Bouncer

| | |
|---|---|
| `active` | `cfg.crowdsec.enable` (`516:50`) |
| `managed` | `cfg.hostIntegration.nftables == "managed"` (`516:51`) |
| Option `crowdsec.bouncer` | Typ `bool`, **Default `true`** (`516:68-76`) |
| Assertion | `!(cfg.crowdsec.bouncer && !managed)` (`516:129`) — **nur** innerhalb `lib.mkIf active` (`516:113`) |
| Bouncer-Aktivierung | `services.crowdsec-firewall-bouncer` unter `bouncer && managed` (`516:196`) |
| Ergebnis | `services.crowdsec-firewall-bouncer.enable = true`, `createRulesets = true`, `settings.mode = "nftables"`, `registerBouncer.bouncerName = "mediNix-firewall-bouncer"` |
| Negativtest | `flake.nix:409-415` erzwingt den Abbruch bei `crowdsec.enable + bouncer + external` |

**Antwort auf die gestellte Teilfrage:** Ja — `medinix.crowdsec.bouncer` ist per Default
`true`. Ja — die Assertion greift **nur** unter `crowdsec.enable`; ohne Engine wird nichts
geprüft und nichts aktiviert.

**Folge:** Auf einem Host ohne CrowdSec (q958: `crowdsec.enable` nicht gesetzt,
`host.nix:12-51`) ist die ganze Kette inert. Auf einem Host **mit** CrowdSec ist `external`
ein harter Build-Fehler, solange man nicht explizit `bouncer = false` setzt. Das ist die
einzige Stelle im ganzen System, an der die Option fail-closed wirkt.

### V7 — `591-cross-domain.nix:47-48,218-224` — VPN/Usenet braucht nftables

```nix
wantsNft = cfg.hostIntegration.nftables == "external" && (cfg.vpn.enable || cfg.usenet-confinement.enable);
…
assertion = !wantsNft || config.networking.nftables.enable;
```

| | |
|---|---|
| Bedingung | `nftables == "external"` ∧ (`vpn.enable` ∨ `usenet-confinement.enable`) |
| Defaults | `vpn.enable` = false (`mkEnableOption`), `usenet-confinement.enable` = false |
| `managed` | Guard entfällt (weil `managed` selbst `enable = true` setzt — §V1) |
| `off` | Guard entfällt **ohne Ersatz** |

**Folge:** `off` ist hier fail-open. Ohne die Assertion aus `525:213` (die nur bei
`activeInstances != { }` greift) gäbe es für `vpn.enable = true` + `off` keinen Zwang,
nftables einzuschalten.

### Nicht-Verbraucher, aber entscheidend: `526-zonen.nix`

**Ist-Zustand:** `526` enthält **null** Treffer für `hostIntegration`. Es liest
ausschließlich `medinix.security.zones.*` (`526:62`) und zwei fremde NixOS-Optionen:

- `526:220` — Assertion: `config.networking.nftables.enable` muss true sein.
- `526:227` — Assertion: `!config.networking.firewall.enable`.
- `526:253-317` — rendert `networking.nftables.tables.medinix_zonen` mit
  `chain input { type filter hook input priority filter; policy drop; … }`.

Details und die daraus folgende Lücke: §5.

### Weitere Leser von `networking.nftables.enable` (nicht der Option)

| Modul | Wirkung | Stelle |
|---|---|---|
| `525-vpn.nix` | `medinix_vpn_mark`, `medinix_vpn_filter` (Killswitch) | `525:213-219,225,247` |
| `583-runtime-guard.nix` | prüft zur Laufzeit **nur** `medinix_vpn_filter` | `583:43,70-79` |
| `519-ingress-guardrails.nix` | `keepOn`-Assertion akzeptiert `firewall.enable ∨ nftables.enable ∨ firewall=external` | `519:90-99` |
| `511-caddy.nix` | öffnet 80/443 nur bei `firewall = managed` **und** `!useGlobal` | `511:572-586` |
| `515-blocky.nix` | öffnet 53 nur bei `firewall = managed` **und** managed | `515:176-181` |

**Folge (Nebenbefund, zwei Dokument-/Code-Driftstellen derselben Familie):**

- `docs/ADMIN-HANDOFF.md:22` behauptet `firewall = "managed"; # mediNix öffnet Web-Ports
  (80/443)`. Das gilt nur im Standalone-Modus (`511:573`); im Global-Modus (Host-Caddy)
  öffnet mediNix **nichts**.
- `docs/ADMIN-HANDOFF.md:21` behauptet `nftables = "managed"; # mediNix aktiviert nftables
  und den Kill-Switch`. `502:85` aktiviert nur den Daemon. Die Killswitch-Tabellen hängen
  an `nftables.enable` **und** an aktiven Instanzen (`525:213-219,225,247`) — nicht an
  dieser Option.

Beides ist nicht Teil des Auftrags F2, gehört aber in denselben Nachzug (§9, §11 Risiko 7).

---

## 4. Host-Auswirkungsmatrix

### 4.1 Erfasste Hosts und Profile

| Host / Profil | `nftables` | Quelle | `security.zones` | `crowdsec.enable` | `networking.nftables.enable` | `networking.firewall.enable` |
|---|---|---|---|---|---|---|
| Repo `check` | **external** (Default, nie gesetzt) | `flake.nix:59-81` | nicht gesetzt | nicht gesetzt | false (NixOS-Default) | true (NixOS-Default) |
| Repo `stackNixos` | **managed** (explizit) | `flake.nix:301` | nicht gesetzt | true (`flake.nix:300`) | true (via `502:85`) | true (NixOS-Default) |
| Repo Negativtest | **external** (explizit) | `flake.nix:409-415` | — | true | — | — |
| Repo `checks.mediNix-firewall-managed` | external (nur `firewall = managed`) | `flake.nix:1446-1457` | — | — | — | true |
| `docs/examples/simple.nix` | external (Default) | `docs/examples/simple.nix` | — | — | — | — |
| `docs/examples/vpn-confinement.nix` | external (Default) | `docs/examples/vpn-confinement.nix:46-48` | — | — | **true (Host setzt selbst)** | — |
| `vm-smoke-test.nix` | external (Default) | `50-foundation/vm-smoke-test.nix:48-50` | — | — | **true (Host setzt selbst)** | — |
| **q958 (Vault)** | **external** (Default, nie gesetzt) | `host.nix:12-51` | **true**, `lanInterface = "eno1"` (`host.nix:29-32`) | nicht gesetzt | **true**, Host setzt selbst (`host.nix:96`) | **false**, Host setzt (`10-network/network.nix:11`) |

**Ist-Zustand, zwei harte Befunde:**

1. **Kein einziger Check im Repo aktiviert `security.zones`.** `rg 'security\.zones' flake.nix`
   → 0 Treffer. Die Modullogik von `526` (13 Regeln, `policy drop`) wird von der Ratsche
   **nicht** berührt.
2. **Der Voll-Stack-Check schließt `zones` strukturell aus.** `stackConfig` setzt
   `firewall.enable` nicht → NixOS-Default `true` → `526:227` würde brechen. Wer `zones` in
   die Ratsche aufnehmen will, muss dort zuerst `networking.firewall.enable = false` setzen.
   Das ist heute nirgends der Fall.

### 4.2 q958 im Detail

**Ist-Zustand (belegt):**

- `medinix.hostIntegration` wird in `/home/moritz/Obsidian/Linux/esprimo-q958/nixos-config/50-medinix/host.nix`
  **nicht** gesetzt (Zeilen 12-51) → alle fünf Optionen stehen auf ihren Defaults.
- `host.nix:96` → `networking.nftables.enable = true` (Host-Eigentum).
- `host.nix:97` → `networking.enableIPv6 = false`.
- `host.nix:29-32` → `security.zones = { enable = true; lanInterface = "eno1"; }`.
- `host.nix:34-50` → VPN aktiv, `allowedIPs = [ "0.0.0.0/0" ]`, `listenPort = 38417`.
- `10-network/network.nix:11` → `networking.firewall.enable = false`.

**Folge (die eigentliche Aussage):** Auf q958 gilt `nftables = "external"` („der Host
besitzt nftables"), während mediNix über `526` die **einzige** INPUT-Kette mit
`policy drop` besitzt. Die Eigentümerschaft ist **geteilt**: Host besitzt den Daemon,
mediNix besitzt die Regeln. Keiner der drei Enum-Werte beschreibt diesen Zustand.

**Gewünschte vs. tatsächlich aktive Funktionen auf q958:**

| Funktion | gewünscht? | aktiv? | Grund |
|---|---|---|---|
| Zonen-Default-Deny (`medinix_zonen`) | ja (`zones.enable = true`) | **ja** | `526:253`, `nftables.enable` vom Host |
| VPN-Killswitch (`medinix_vpn_*`) | ja | **ja** | `525:225,247`, an `nftables.enable` gebunden |
| D-27-03 Rate-Limit Port 80 | ja (`rateLimitPort80` Default true) | **nein** | `520:157` verlangt `managed`; q958 hat `external` |
| CrowdSec-Bouncer | nein (`crowdsec.enable` aus) | nein | `516:113` |
| `medinix.recommended.nftables` | — | n/a | Kanal leer (§1.4) |

### 4.3 Würde eine Default-Änderung bestehende Hosts unerwartet beeinflussen?

**Folge — ja, und zwar jeden Host, der die Option nie gesetzt hat.** Das sind: q958, der
Repo-`check`, `simple.nix`, `vpn-confinement.nix`, `vm-smoke-test.nix`. Konkret:

| Neuer Default | Wirkung auf unveränderte Hosts | Risiko |
|---|---|---|
| `managed` | q958: `nftables.enable` wird zusätzlich von mediNix auf `true` gesetzt (Wert identisch → kein Konflikt); **D-27-03 wird plötzlich aktiv**. `591:48` verliert seinen Guard. `check`: nftables-Daemon wird eingeschaltet, obwohl dort niemand Regeln rendert. | mittel — stille Verhaltensänderung auf allen Hosts, inkl. Produktion |
| `off` | `591:48` verliert den Guard auf **allen** Hosts; VPN/Usenet ohne nftables wird nicht mehr gemeldet. | **hoch — fail-open** |
| `external` (heute) | keine Änderung | — |

**Folge:** Der Default ist der falsche Hebel. Er verteilt eine Semantikänderung an alle
Hosts gleichzeitig, auch an solche, die bewusst nichts gesetzt haben.

### 4.4 Optionale Module

| Modul | von `nftables` abhängig? | Anmerkung |
|---|---|---|
| `525-vpn` | **nein** (nur `nftables.enable`) | unabhängig von der Option |
| `526-zonen` | **nein** | siehe §5 |
| `520` Rate-Limit | **ja** | V3 |
| `516` Bouncer | **ja** | V6 |
| `591` Guard | **ja** (nur `external`) | V7 |
| `511` / `515` | nein (hängen an `firewall`) | nicht Teil von F2 |

---

## 5. Die Semantiklücke (526 vs. Option) — belegt

### 5.1 Der Befund

**Ist-Zustand:**

```
526-zonen.nix  →  rg 'hostIntegration'  →  0 Treffer
526-zonen.nix:220  assertion = config.networking.nftables.enable;
526-zonen.nix:227  assertion = !config.networking.firewall.enable;
526-zonen.nix:253  networking.nftables.tables.medinix_zonen = { … policy drop … };
```

Der tatsächliche Eigentümer des INPUT-Pfads liest die Option **nicht**. Er prüft
stattdessen zwei fremde NixOS-Optionen, von denen eine (`nftables.enable`) auf q958 vom
Host gesetzt wird (`host.nix:96`) und die andere (`firewall.enable`) ebenfalls
(`10-network/network.nix:11`).

### 5.2 Die Lücke in drei Sätzen

1. Die Option behauptet, sie sage, **wer nftables besitzt**.
2. Der Eigentümer der Regeln (`526`) liest sie nicht — er nimmt sich das Eigentum an einer
   Tabelle mit `policy drop`, sobald `security.zones.enable` gilt, **unabhängig** vom Wert
   der Option.
3. Damit kann `"external"` („Host besitzt") und „mediNix besitzt die einzige
   Default-Deny-Kette" gleichzeitig wahr sein. Das ist auf q958 der Fall.

### 5.3 Warum das nicht nur Kosmetik ist

**Folge, drei konkrete Konsequenzen:**

- **Falsche Auskunft im Build.** Ein Audit, das `config.medinix.hostIntegration.nftables`
  liest, um „wer filtert hier?" zu beantworten, bekommt auf q958 `external` — und damit die
  falsche Antwort. Der effektive Zustand ist nur über `config.networking.nftables.tables`
  sichtbar (Attributnamen `medinix_zonen`, `medinix_ratelimit`, `medinix_vpn_*`), also über
  eine implizite Namenskonvention, nicht über einen Vertrag.
- **`managed` ist keine Steigerung von `external`, sondern eine andere Achse.** `managed`
  schaltet den Daemon ein; `external` sagt „schalt ihn nicht ein". Wer die Firewall
  wirklich will, braucht `zones.enable` — eine Option aus einer **anderen** Domäne, die in
  der `hostIntegration`-Erzählung nicht vorkommt.
- **`off` ist eine dritte Bedeutung ohne Deckung.** Es deaktiviert nichts (§1.3), es
  entfernt nur einen Guard.

### 5.4 Was `managed` heute wirklich garantiert

**Folge (abgeleitet aus V1-V5):** `managed` garantiert genau zwei Dinge: nftables ist an,
und D-27-03 ist gerendert (solange `rateLimitPort80` nicht aus ist). Es garantiert
**nicht**: eine INPUT-Policy, einen Default-Deny, offene Ports, einen Bouncer (der hängt an
CrowdSec).

Was dann filtert, hängt an einer dritten Variablen, die die Option nicht kennt:
`networking.firewall.enable`. Dessen NixOS-Default ist `true` (Anhang A) — auf einem
unveränderten Host übernimmt also die NixOS-Firewall, und `managed` ist insoweit harmlos.
Setzt der Host sie aber auf `false` (wie q958, `10-network/network.nix:11`), bleibt bei
`managed` + `zones.enable = false` + `crowdsec.enable = false` **nur** das 25/min-Limit auf
Port 80 übrig — kein Default-Deny, keine INPUT-Policy. „Verwaltet" ist dann eine leere
Zusage.

Das ist die zweite Hälfte der Lücke: die Option kann „verwaltet" sagen, ohne dass ein
Paketfilter im INPUT-Pfad existiert.

---

## 6. Varianten A–E

Alle Varianten werden gegen **ADR-0003 §1** geprüft: „Expose host-wide singletons via
`medinix.recommended.*` (Publish-Don't-Apply)"; „Never blindly override host components
(`networking.nftables.enable = true` unconditionally is forbidden)".

### Variante A — Semantik behalten, Inaktivität sichtbar machen

**Mechanik:** Keine Verhaltensänderung. Drei mögliche Träger:
(a) `description` an der Option (`default.nix:99`), (b) `lib.warn`, wenn
`rateLimitPort80` an ist und `zones.enable`/`managed` es nicht wirksam machen,
(c) ein Eintrag in `ADMIN-HANDOFF.md`, der die drei Werte und ihre **Nicht**-Wirkung
auflistet.

| | |
|---|---|
| Betroffene Dateien | `default.nix:99-106`, ggf. `520:156-169`, `docs/ADMIN-HANDOFF.md` |
| Bestehende Hosts | unverändert |
| Prüfbarkeit | gewünscht: ja; effektiv: nein (unverändert) |
| Aufwand | sehr klein |
| Risiko | **`lib.warn` ist eine stille Warnung** — ADR-0003 §3 fordert fail-closed („never fall back", „crash rather than exposed"). Eine Warnung im Build-Log wird bei `nixos-rebuild` leicht übersehen. |
| ADR-0003 | konform (nichts wird angewendet), aber §3 nur schwach erfüllt |

**Bewertung:** Lindert das Symptom „niemand weiß, dass es aus ist". Behebt die Lücke in
§5 nicht: die Option behauptet weiter Eigentümerschaft.

### Variante B — Berechneten Effektivzustand als read-only Option veröffentlichen

**Mechanik:** Neue Option(en) im `medinix`-Baum, `readOnly = true`, berechnet aus dem, was
**tatsächlich gerendert** wird — nicht aus der Absicht. Beispiel:

```nix
options.medinix.firewall.effective = lib.mkOption {
  type = lib.types.submodule { options = {
    owner   = …;  # "zones" | "nixos-firewall" | "none"
    tables  = …;  # attrNames config.networking.nftables.tables, gefiltert auf mediNix
    inputPolicy = …; # "drop" | "accept" | "unknown"
  }; };
  readOnly = true;
};
```

| | |
|---|---|
| Betroffene Dateien | `default.nix` (Optionsblock) + ein Modul, das den Wert setzt (naheliegend: `502`, weil es die Brücke ist) |
| Bestehende Hosts | unverändert (read-only, niemand setzt) |
| Prüfbarkeit | **effektiv: ja** — per `nix eval` auf `medinix.firewall.effective`; genau das fehlt heute |
| Aufwand | klein bis mittel (Ableitung muss aus `zones`, `nftables.enable`, `tables` konsistent sein) |
| Risiko | Die Ableitung ist selbst Code, der falsch sein kann; sie darf **nicht** zur zweiten Wahrheit werden. Deshalb `readOnly` + Ableitung aus den gerenderten Tabellen, nicht aus Absichten. |
| ADR-0003 | **konform und im Geist** — „publish" ohne „apply"; der Host bleibt Eigentümer |

**Bewertung:** Das ist die einzige Variante, die den **effektiven** Zustand maschinenlesbar
macht, ohne selbst zu handeln. Sie behebt aber nicht die Doppelquelle: die Option
`hostIntegration.nftables` bleibt eine Behauptung, die niemand liest.

### Variante C — Wunsch und Eigentümerschaft trennen (`null` = nicht angefordert, `true` = angefordert)

**Mechanik:** Typ `nullOr bool`, Default `null`. `null` = mediNix fordert nichts an;
`true` = mediNix fordert nftables an. Der Verbraucher (`502`) entscheidet dann, ob er die
Anforderung selbst erfüllt oder an den Host delegiert.

| | |
|---|---|
| Betroffene Dateien | `default.nix:99-106`, `502:85-88`, `520:157`, `516:51,129-141`, `591:47-48` |
| Bestehende Hosts | Migration nötig: `flake.nix:301` (`"managed"` → `true`), `flake.nix:414` (`"external"` → `null`) |
| Prüfbarkeit | gewünscht: ja (dreiwertig); effektiv: **nein** — der Wunsch ist nicht der Zustand |
| Aufwand | mittel (jeder `== "managed"` wird zu `== true`; `off` verschwindet ersatzlos) |
| Risiko | **Die Doppelquelle bleibt.** „Angefordert" und „wer schreibt die Regeln" sind weiterhin zwei Aussagen. `security.zones` wird nicht mitgedacht. Der Bruch des Enum-Typs trifft jedes out-of-tree-Host, das heute `"managed"` schreibt — das sind laut §4.1 nur `flake.nix:301/414`, aber der Vertrag ist öffentlich. |
| ADR-0003 | konform (Wunsch statt Befehl), aber die Eigentümerschaftsfrage bleibt unbeantwortet |

**Bewertung:** Sauberer Typ, aber die falsche Achse. `null`/`true` beantwortet „will ich
nftables?" — nicht „wer besitzt den INPUT-Pfad?". Genau die zweite Frage ist F2.

### Variante D — Explizite Anforderung mit Assertion gegen inkompatible Eigentümerschaft

**Mechanik:** `managed` bleibt, bekommt aber eine Assertion gegen den tatsächlichen
Eigentümer. Zwei mögliche Fassungen:

- **D1 (streng):** `nftables == "managed"` ∧ `security.zones.enable` → Build-Fehler
  („zwei Eigentümer"). Analog zu `520:115-122` für `firewall`/`nftables`.
- **D2 (delegierend):** `nftables == "managed"` → Assertion, dass **mindestens eine**
  mediNix-Tabelle existiert (`networking.nftables.tables` enthält einen Schlüssel mit
  Präfix `medinix_`). Das prüft den Vollzug, nicht die Absicht.

| | |
|---|---|
| Betroffene Dateien | `520-core-security.nix` (Assertionsblock 100-123), ggf. `526` |
| Bestehende Hosts | **D1 bricht q958 sofort**, wenn dort je `managed` gesetzt würde; heute nicht der Fall. D2 ist auf allen Hosts erfüllbar, auf denen `managed` gesetzt ist (stackNixos: `medinix_ratelimit` existiert). |
| Prüfbarkeit | gewünscht: ja; effektiv: **ja für D2** (die Assertion liest die gerenderten Tabellen) |
| Aufwand | klein |
| Risiko | D1 macht `managed` und `zones` unvereinbar — obwohl sie technisch verträglich sind (§V4). Das wäre eine künstliche Sperre. D2 erkennt „irgendeine Tabelle", nicht „der richtige Eigentümer". |
| ADR-0003 | §3-konform (fail-closed, `throw`), §1 neutral |

**Bewertung:** D2 ist die stärkste Einzelmaßnahme gegen „`managed` sagt verwaltet, es
filtert nichts". Sie behebt die Eigentümerschafts-Verwirrung aber nicht, weil sie nur
fordert, dass **etwas** existiert.

### Variante E — Eigene Lösung: `security.zones` als alleinige Quelle, Option entfernen oder ableiten

**Mechanik (zwei Untervarianten):**

- **E1 — Option entfernen.** `hostIntegration.nftables` wird gestrichen. Der Paketfilter
  hat genau eine Quelle: `security.zones.enable`. Wer nftables nur als Daemon braucht
  (VPN-Killswitch ohne Zonen), setzt `networking.nftables.enable` selbst — so wie
  `vpn-confinement.nix:48` und `vm-smoke-test.nix:50` es heute schon tun.
  D-27-03 zieht nach `526` um (die Tabelle gehört zum Eigentümer) oder wird an
  `zones.enable` gebunden.
- **E2 — Option ableiten.** `hostIntegration.nftables` bleibt als **read-only** Wert
  bestehen und wird aus `security.zones.enable` berechnet (`"managed"` wenn Zonen an,
  sonst `"external"`). Bestehende Host-Setzungen werden zu einem Fehler
  („`nftables` ist abgeleitet, nicht setzbar").

| | |
|---|---|
| Betroffene Dateien | `default.nix:99-106`, `502:85-88`, `520:157`, `516:51`, `591:47-48`, `flake.nix:301/414`, `docs/ADMIN-HANDOFF.md:19-27,52` |
| Bestehende Hosts | **E1:** q958 verliert nichts (setzt die Option nicht); `stackNixos` verliert `managed` → muss `networking.nftables.enable = true` selbst setzen (wie `vpn-confinement.nix:48`). **E2:** jeder Host, der die Option setzt, bricht — das sind nur die zwei Repo-Stellen. |
| Prüfbarkeit | gewünscht: entfällt (keine Doppelaussage mehr); effektiv: **ja** — `zones.enable` ist der Eigentümer, `networking.nftables.tables` ist der Vollzug |
| Aufwand | **hoch** — Semantic-Breaking-Change, ADR-0003/520/516 und `ADMIN-HANDOFF.md` müssen im selben Zug nachziehen |
| Risiko | Ein Host, der `nftables` heute als reinen Daemon-Schalter benutzt (VPN ohne Zonen), verliert seinen Schalter und muss eine Zeile schreiben. `ADR-51` und `ADR-52` zitieren die Option wörtlich (`ADR-51:36-39`, `ADR-52:56-60`) → beide ADRs brauchen eine Textänderung. |
| ADR-0003 | **am stärksten konform**: „Never blindly override host components" wird trivial erfüllt, weil nur noch echte Eigentümer schreiben. „Publish-Don't-Apply" bleibt für `recommended.*` bestehen. |

**Bewertung:** E ist die einzige Variante, die die **Ursache** adressiert — zwei Variablen
für eine Eigentümerschaft. Preis: ein öffentlicher Vertragsbruch und zwei ADR-Nachzüge.

### Kombinationen

| Kombination | Wirkung | Bewertung |
|---|---|---|
| **A + B** | Semantik bleibt, effektiver Zustand wird sichtbar + dokumentiert | billig, aber die Lüge bleibt im Optionsbaum stehen; B müsste die Diskrepanz offen ausweisen |
| **B + D2** | effektiver Zustand sichtbar **und** `managed` erzwingt mindestens eine Tabelle | technisch die stärkste „kleine" Lösung; Doppelquelle bleibt |
| **B + E1** | eine Quelle + maschinenlesbarer Vollzug | sauberste Endform; höchster Aufwand |
| **C + D** | Wunsch dreiwertig + Assertion gegen Kollision | beantwortet weiterhin nicht „wer besitzt"; C macht D nötig, nicht überflüssig |
| **A + C** | Beschreibung + Dreiwertigkeit | reine Umbenennung ohne Wirkung auf §5 |
| **E2 + B** | abgeleiteter Wert + berechneter Effektivzustand | redundant — E2 ist bereits der berechnete Wert |

**Ausdrücklich nicht übernommen:** die frühere Idee **B + C**. C lässt die Doppelquelle
bestehen (§6 C, Risiko) und B dokumentiert dann nur, dass zwei Quellen existieren.

---

## 7. Prüfbarkeitsmatrix

Legende: **ja** = mit `nix eval` auf Config-Werte beantwortbar · **nein** = nicht
beantwortbar · **teilw.** = nur über implizite Namenskonvention (`medinix_*`).

| | gewünschter Zustand erkennbar? | effektiver Zustand erkennbar? | angeforderte, aber inaktive Funktion → Build-Fehler? | nicht angeforderte Funktion kann aktiv werden? | maschinenlesbar? |
|---|---|---|---|---|---|
| **Ist-Zustand** | ja (`hostIntegration.nftables`) | **nein** (nur teilw. über `networking.nftables.tables`-Schlüssel) | **nein** — nur 516 (Bouncer) bricht ab | **ja** — `zones.enable` aktiviert die Kette ohne jede Anfrage an `nftables` | teilw. |
| **A** (Beschreibung/Warnung) | ja | nein | nein (`lib.warn` ≠ Fehler) | ja | teilw. |
| **B** (read-only Effektivwert) | ja | **ja** | nein (B publiziert nur) | ja (aber sichtbar) | **ja** |
| **C** (`nullOr bool`) | ja, präziser | nein | nein | ja | ja (Wunsch), nein (Zustand) |
| **D1** (XOR gegen `zones`) | ja | nein | **ja** (Kollision bricht) | nein (Kollision verboten) | ja |
| **D2** (Vollzugs-Assertion) | ja | **ja** (liest Tabellen) | **ja** | ja (fremde Tabelle erfüllt sie) | ja |
| **E1** (Option entfernt) | n/a — nur `zones.enable` | **ja** | **ja** (kein Schalter, der lügen kann) | nein (eine Quelle) | **ja** |
| **E2** (Option abgeleitet) | ja (abgeleitet) | **ja** | ja | nein | **ja** |

**Ist-Zustand, ergänzende Beobachtung:** Der effektive Zustand **ist** heute prinzipiell
maschinenlesbar — `config.networking.nftables.tables` hat die Schlüssel `medinix_zonen`
(`526:253`), `medinix_ratelimit` (`520:159`), `medinix_vpn_mark`/`medinix_vpn_filter`
(`525:225,247`). Es fehlt nur der Vertrag, der diese Namen zu einer Aussage bündelt.
Genau das leistet B — ohne die Quelle zu ändern. Das ist der Grund, warum B allein
attraktiv aussieht und trotzdem §5 nicht behebt.

**Laufzeit-Prüfbarkeit (Ist-Zustand):** `583-runtime-guard.nix:43,70-79` prüft zur Laufzeit
**nur** `medinix_vpn_filter`. Für `medinix_zonen` und `medinix_ratelimit` gibt es **keine**
Laufzeitprüfung und keinen Alarm. Fällt die Zone-Tabelle aus (fehlerhaftes Regelwerk,
`nft flush`, ein zweiter Eigentümer), meldet niemand etwas.

---

## 8. Empfehlung mit Begründung

**Vorschlag** (keine Entscheidung — der Auftraggeber entscheidet):

> **Kern: E1 oder E2. Ergänzung: B. Ablehnend: C als alleinige Lösung.**

**Begründung, aus dem Befund abgeleitet:**

1. **Die Ursache ist eine doppelte Quelle, nicht ein fehlender Hinweis.** §5 zeigt: der
   Eigentümer (`526`) liest die Option nicht. Jede Lösung, die die Option behält und nur
   besser dokumentiert (A, C), lässt diese Doppelquelle stehen. Nur E entfernt sie.
2. **`nftables` beschreibt heute den Daemon, nicht den Filter.** Wer den Filter will,
   braucht `security.zones` — eine Option aus einer anderen Domäne, die in der
   `hostIntegration`-Erzählung überhaupt nicht vorkommt. Das ist die eigentliche
   Inkonsistenz, und sie ist nur durch Zusammenführen zu beheben.
3. **`off` ist ein Fail-open-Rest.** Es deaktiviert nichts und entfernt einen Guard
   (§1.3, §V7). Ein Enum-Wert, der nur eine Prüfung abschaltet, gehört nicht in einen
   Vertrag, der Sicherheit ausdrückt.
4. **B ist die billige Hälfte und bleibt sinnvoll.** Der effektive Zustand ist schon
   ableitbar (§7); ihn als `readOnly`-Option zu veröffentlichen, kostet wenig und macht
   jedes künftige Conformance-Audit möglich. B ersetzt E nicht, aber B macht E prüfbar.
5. **C wird nicht übernommen.** `null`/`true` verschiebt die Frage von „wer besitzt" auf
   „wer will" — und `zones.enable` bleibt die ungehörte dritte Stimme. Die frühere Idee
   „B + C" wird damit **nicht** fortgeführt.
6. **D2 ist der beste Kompromiss, wenn E zu teuer ist.** Es ist die einzige kleine
   Maßnahme, die den Vollzug prüft (`managed` ⇒ mindestens eine `medinix_*`-Tabelle) und
   damit „verwaltet, aber nichts filtert" unmöglich macht.

**Reihenfolge, falls E gewählt wird:** erst B (sichtbar machen, risikofrei), dann E
(Vertrag ändern), dann ADR-51/520/ADMIN-HANDOFF nachziehen. Nicht umgekehrt — sonst
verschwindet die Information, bevor der Ersatz existiert.

**Offen:** ob `nftables` als Daemon-Schalter überhaupt eine Option braucht. `525` verlangt
`networking.nftables.enable` per Assertion (`525:213`), `526` ebenso (`526:220`). Beide
könnten den Host direkt fragen. Ob mediNix das Einschalten eines Host-Daemons anbieten
soll, ist eine Architekturfrage, keine Bugfix-Frage.

---

## 9. Migration bestehender Hosts

**Ist-Zustand der Betroffenen:** Nur zwei Stellen im Repo setzen die Option
(`flake.nix:301` = `"managed"`, `flake.nix:414` = `"external"` innerhalb eines
Negativtests). q958 setzt sie **nicht**. Kein out-of-tree-Host ist bekannt.

### 9.1 Bei E1 (Option entfernt)

| Host | Änderung | Begründung |
|---|---|---|
| q958 | **keine** — die Option wird nicht gesetzt | `host.nix:12-51` |
| `stackNixos` (`flake.nix:301`) | Zeile entfernen, `networking.nftables.enable = true` in `stackConfig` ergänzen | hält den Voll-Stack-Check semantisch gleich |
| Negativtest (`flake.nix:409-415`) | Test entfällt oder wird auf die neue Bedingung umgeschrieben (Bouncer braucht `zones`/`nftables.enable`) | sonst prüft er nichts mehr |
| `vpn-confinement.nix`, `vm-smoke-test.nix` | **keine** — setzen `nftables.enable` schon selbst | `vpn-confinement.nix:48`, `vm-smoke-test.nix:50` |
| `docs/ADMIN-HANDOFF.md` | Tri-State-Abschnitt (19-27) und Punkt 1 (52) umschreiben | zitiert die Option wörtlich |
| `ADR-51:36-39,53-54`, `ADR-52:56-60` | Textänderung im selben Commit | zitieren die Option wörtlich |

### 9.2 Bei E2 (Option abgeleitet)

Zusätzlich: jede Host-Setzung der Option wird zum Build-Fehler mit Klartext
(„`medinix.hostIntegration.nftables` wird aus `security.zones.enable` abgeleitet und darf
nicht gesetzt werden"). Das trifft genau `flake.nix:301/414`.

### 9.3 Bei D2 (kleinste Variante)

Keine Host-Migration. Nur `520` bekommt eine Assertion; `stackNixos` erfüllt sie bereits
(`medinix_ratelimit` existiert, weil `managed` gesetzt ist).

### 9.4 Rollback

Alle Varianten sind reine Nix-Änderungen ohne Zustand auf dem Host. Rollback = Commit
zurück + `nixos-rebuild switch`. Kein Migrationsschritt berührt Daten, Secrets oder
Host-Dateien.

---

## 10. Notwendige Tests und Assertions

**Ist-Zustand der Testabdeckung:** `security.zones` wird von **keinem** Check im Repo
aktiviert (§4.1). `hostIntegration.nftables` wird von genau einem Check berührt
(`flake.nix:409-415`, negativ) und einer Host-Fixture (`flake.nix:301`).

### 10.1 Unabhängig von der Variante fehlend

1. **Positivtest „Zonen-Firewall rendert".** Eine Fixture mit
   `security.zones.enable = true`, `lanInterface = "eno1"`, `networking.nftables.enable = true`,
   `networking.firewall.enable = false` → prüft, dass
   `config.networking.nftables.tables ? medinix_zonen` und dass der gerenderte Inhalt
   `policy drop` enthält. **Das ist heute der größte Blindfleck**: die produktiv laufende
   Kette auf q958 ist durch keinen Check gedeckt.
2. **Negativtest „zwei INPUT-Ketten".** `zones.enable = true` + `firewall.enable = true`
   → muss an `526:227` scheitern. Existiert nicht, obwohl die Assertion existiert.
   (Ein `expectAssertion`-Eintrag genügt; `flake.nix:213-228` liefert das Muster.)
3. **Vollzugs-Check „`managed` filtert wirklich".** `tables` enthält mindestens einen
   Schlüssel mit Präfix `medinix_` — sonst `throw`. Das ist D2 als Check statt Assertion.

### 10.2 Je Variante zusätzlich

| Variante | Test / Assertion |
|---|---|
| A | keiner erzwingbar (Warnungen sind nicht testbar ohne Log-Parsing) |
| B | Check: `medinix.firewall.effective.owner` stimmt mit der Realität überein — z. B. bei `zones.enable = true` muss `owner == "zones"` sein; bei `firewall.enable = true` `owner == "nixos-firewall"` |
| C | Check: `nftables = null` ⇒ keine `medinix_*`-Tabelle; `nftables = true` ⇒ mindestens eine |
| D1 | Negativtest: `managed` + `zones.enable` → Abbruch (wenn D1 gewählt wird) |
| D2 | Negativtest: `managed` + `rateLimitPort80 = false` + `zones.enable = false` + CrowdSec aus → Abbruch („managed ohne Tabelle") |
| E1 | Ersatz für den Bouncer-Negativtest; Check „keine Option mehr im Optionsbaum" (`!(config.medinix.hostIntegration ? nftables)`) |
| E2 | Negativtest: Host setzt die Option → Abbruch; Positivtest: `zones.enable = true` ⇒ `nftables == "managed"` |

### 10.3 Assertion-Qualität

Nach **ADR-50** (Assertion-Qualität) muss jede neue Assertion *Was / Warum / Wie* nennen
und den Modul-Ort. Vorbild ist `516:128-141` (nennt beide Auswege). Gegenbeispiel ist der
heutige Merge-Fehler bei `502:85` (plain `true` gegen Host-`false`): kein Klartext, kein
Ort, keine Handlungsanweisung.

---

## 11. Offene Risiken

1. **`526` ist `draft`, läuft aber produktiv auf q958.** Der Modulstatus ist `draft`
   (`526-zonen.nix:6`), die Kette ist auf q958 die einzige Default-Deny-Instanz. Jede
   Änderung an `526` ist damit eine Produktionsänderung ohne Ratschen-Deckung (§4.1, §10.1).
   **Risiko: hoch.**
2. **Die Zone-Tabelle ist auf q958 die einzige Spoofing-Absicherung.** `526:32-38` begründet
   das: der WireGuard-Peer hat `allowedIPs = 0.0.0.0/0`, `rp_filter = 2` lässt eine
   gefälschte LAN-Quelle durch. Fällt `medinix_zonen` weg oder wird sie durch eine
   Umbenennung der Option stillschweigend nicht mehr gerendert, entsteht eine Lücke, die
   kein Test und kein Alarm bemerkt (§7, Laufzeit).
3. **Kein Laufzeit-Monitor für `medinix_zonen`/`medinix_ratelimit`.**
   `583-runtime-guard.nix:43,70-79` prüft nur den VPN-Filter. Ein „managed, aber Tabelle
   fehlt" wäre zur Laufzeit unsichtbar.
4. **Enum-Bruch trifft einen öffentlichen Vertrag.** `nixosModules.mediNix` wird als
   Modul exportiert (`flake.nix:42-47`). Ein Typwechsel (`enum` → `nullOr bool`) oder das
   Entfernen der Option ist ein Breaking Change, auch wenn im Repo nur zwei Stellen
   betroffen sind.
5. **`off` ist heute fail-open** (§1.3, §V7). Solange `off` existiert, kann ein Host die
   VPN-nftables-Prüfung abschalten, ohne dass irgendetwas anderes greift — außer `525:213`,
   und die greift nur bei aktiven Killswitch-Instanzen.
6. **`recommended.nftables` ist ein leerer Kanal.** Solange niemand ihn füllt, ist
   `managed` strukturell nicht mehr als ein Daemon-Schalter. Wer ihn füllt, ändert das
   Verhalten **aller** `managed`-Hosts gleichzeitig — inklusive der Frage, ob die
   Empfehlungen mit `medinix_zonen` kollidieren.
7. **Dokument-/Code-Drift in derselben Familie.** `ADMIN-HANDOFF.md:22` („öffnet Web-Ports")
   gilt nur im Standalone-Modus (`511:573`). Wird F2 umgesetzt, ohne diese Datei
   mitzuziehen, entsteht eine dritte Beschreibung desselben Gegenstands.
8. **ADR-52 und `526` widersprechen sich beim Eigentümer** (bekannt als `S-119`). F2
   verschärft das: eine Variante, die `zones` zur alleinigen Quelle macht (E), muss `S-119`
   im selben Zug auflösen, sonst steht die ADR weiter gegen den Code.

---

## Anhang A — Belegte Upstream-Defaults

**Zweck:** Die Aussagen „ohne Host-Eingriff ist `networking.firewall.enable` true" und
„`networking.nftables.enable` ist false" tragen mehrere Folgerungen in §4 und §5.

**Beleg:** nixpkgs-Rev aus `/home/moritz/repos/mediNix-core/flake.lock`
(`"rev": "e713fda5ec9fad59317d86214b1ee646a11896ea"`, `ref: nixos-unstable`).
Die lokalen Store-Kopien wurden per SHA256 gegen das Upstream-Artefakt desselben Revs
abgeglichen (identisch):

```
curl -s https://raw.githubusercontent.com/NixOS/nixpkgs/e713fda5.../nixos/modules/services/networking/firewall.nix | sha256sum
→ 37adea214c708c2152fd4d37fb1ffdd8409a88ece1f8fceef68c8a9bac320956
/nix/store/br706si4f8pzjms39n16gnwfbr6qmika-source/nixos/modules/services/networking/firewall.nix
→ 37adea214c708c2152fd4d37fb1ffdd8409a88ece1f8fceef68c8a9bac320956
```

| Option | Default | Stelle in nixpkgs |
|---|---|---|
| `networking.firewall.enable` | **`true`** | `nixos/modules/services/networking/firewall.nix:73-81` |
| `networking.nftables.enable` | **`false`** | `nixos/modules/services/networking/nftables.nix:52-54` |
| `networking.firewall.backend` | `"nftables"` wenn `nftables.enable`, sonst `"iptables"` | `firewall.nix:83-103` |

**Folge:** Ein Host, der `networking.firewall.enable` nicht ausdrücklich auf `false` setzt,
hat die NixOS-Firewall an — und `526:227` bricht dort. Genau deshalb ist q958 auf
`10-network/network.nix:11` angewiesen.

---

## Anhang B — Nicht geprüft / Grenzen dieses Audits

| Nicht geprüft | Grund |
|---|---|
| Laufzeit-Zustand auf q958 (`nft list ruleset`) | kein SSH-Zugriff, per Auftrag verboten |
| Ob `medinix_zonen` auf q958 tatsächlich geladen ist | dito; der Bericht belegt die **Deklaration**, nicht die Laufzeit |
| `nix eval` auf Optionswerte | per Auftrag verboten; alle Ableitungen stammen aus Quellcode-Lektüre |
| Ob ein out-of-tree-Host die Option setzt | unbekannt; im Repo nur `flake.nix:301/414` |
| Verhalten von `services.crowdsec-firewall-bouncer` zur Laufzeit | Upstream-Modul nicht gelesen; nur die mediNix-Verdrahtung (`516:196-203`) |

**RECHERCHE-CALLS: 14 | EXTERN: 2**
(Upstream-Raw-Fetch `nftables.nix` + `firewall.nix`; alle übrigen Aufrufe sind lokale
Code-Lektüre und zählen nach Recon-Ausnahme nicht.)

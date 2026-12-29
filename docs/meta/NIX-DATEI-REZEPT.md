---
title: Rezept — neue oder sektionierte .nix-Datei prüfen
status: active
---
# Rezept — neue oder sektionierte `.nix`-Datei

Kompaktes Arbeitsblatt für **Makro – Mikro – Nano**. Die Norm steht in
[`00-gesetz.md`](../gesetz/00-gesetz.md) (Art. 8/9) und
[`05-profil.md`](../gesetz/05-profil.md) (§3, §5, §7, §8); dieses Blatt
dupliziert sie nicht, sondern nennt Reihenfolge und Prüfkommandos.
Goldstandards: `5-medinix-core/51-access/517-oauth2-proxy.nix` und
`5-medinix-core/51-access/512-pocket-id.nix`.

## 1. Drei Navigationsebenen

| Ebene | Träger | Pflicht/Quelle |
|---|---|---|
| **Makro** | Dekade/Ordner `5-medinix-core/5X-*` + generierte `_MAP.md`/`AGENTS.md` | Nixmeta/Struktur, `tools/gesetz/karte.py` |
| **Mikro** | NIXMETA-Header (`id`, `kind`, `num`, `title`, `status`, `anchors`, `upstream`, …) | Profil §5; `anchors:` sind semantische Anker, Definitionen unter `docs/anchors/` |
| **Nano** | Sektionsanker `# _<D> <rolle>` im Dateikörper | Art. 8/9 + Profil §8 (höchstens eine Sektion je Rolle, aufsteigend, nicht leer) |

## 2. Ablauf

1. Datei lesen, `git status`/`git log -1` prüfen; **direkt auf `main`** arbeiten, keine `_deutsch`-Kopie im Repo (Git-Historie ist der Vergleichsstand).
2. NIXMETA-Header unverändert lassen; Referenzblock im Kopf umsetzen (Englisch, ADR-/Pfad-/Test-Verweise).
3. Sektionen nach Profil §8 planen: `options` → `_0`, `assertions`/`warnings` → `_9`, Träger (`medinix.manifest`, `medinix.factoryUnits`, `services`, `systemd.services`, `systemd.timers`, `systemd.sockets`, `systemd.paths`) → `_<D>`, Unit-Security-Felder (inkl. `LoadCredential`, `DynamicUser`, `RestrictAddressFamilies`, `RestrictSUIDSGID`, `MemoryDenyWriteExecute`, `RemoveIPC`, `ProcSubset`, `SystemCallErrorNumber`, …) → `_2`, `RuntimeDirectory*`/`StateDirectory*`/`CacheDirectory*`/`LogsDirectory*` → `_7`, `medinix.knownStateDirs` → `_7`, `onFailure`/`unitConfig.OnFailure` → `_<D>` oder `_8`. Führendes `imports = [ ... ];` steht als Gerüst **vor** `# _0 foundation` (#240). Keine leeren Sektionen anlegen.
4. Anker als reine Kommentarzeilen setzen (`# _0 foundation`, `# _1 access`, `# _2 security`, `# _7 maintenance`, `# _9 guardrails`; nur vorhandene Rollen). Kein `let` im sektionierten Körper: echte `let`-Token ins obere Gerüst-`let` heben.
5. Wrapper zerlegen: `config = lib.mkMerge [ (lib.mkIf cond { … }) … ]` je Sektion, statt `= lib.mkIf`-Bindungen auf Blattebene. Für `lib/service-factory.nix` nutzt der Goldstandard `sectioned = true` (liefert `{ carrier, security, maintenance, guardrails }`, #237). Manifest-Einträge stehen einheitlich unguarded im Träger mit `enable = active;` (501 filtert `enable = true`). `enable = false` darf keine leere Unit/keinen leeren Service erzeugen.
6. Kommentare, Option-Beschreibungen, `notes` und Assertion-Meldungen auf Englisch; nur Why-/Contract-Kommentare. Semantische Anker stehen nur im Header (`anchors:`), nicht zusätzlich im Körper.
7. Querverweise nur auf auflösbare Ziele: Linkformat `pfad.nix#_D-role`; Dateipfade ohne Anker sind erlaubt, solange das Ziel keine Sektion hat. Link-Gate: `tools/gesetz/sektionen.py --links`.
8. Testanforderungen mitziehen: Meldungs-Needles in Negativtests, Pins in `tools/tests/`/`flake.nix`, ggf. ADR-/Policy-Text.
9. `sections_baseline` in `tools/gate-policy.json` ist leer eingefroren (#233): kein Eintrag darf zurückkommen, fehlender/ungültiger/leerer Anker und fehlender Trägeranker (`modul`/`factory`, Profil §7) machen `sektionen.py --check` rot. Danach generierte Artefakte aktualisieren: `programm_index.py --write` (Hash über Eingabedateien), bei Doku-Änderungen `docs_spiderweb.py --write`.
10. Commit/Push auf `main` nur bei grünen Gates; kein `--no-verify`, keine Branches/Worktrees.

## 3. Prüf-Leiter

```bash
root=/home/moritz/repos/mediNix-core
cd "$root"
nixfmt --check <datei>.nix
python3 -B tools/gesetz/sektionen.py --check --links
python3 -B tools/gesetz/test_sektionen.py
python3 -B tools/gesetz/test_pruefer.py
python3 -B tools/tests/test_ingress_hardening.py   # bzw. betroffene Tests
python3 -B tools/gesetz/pruefer.py --bestand 5-medinix-core --json   # A8/A9: 0 Findings für die Datei
nix eval --raw .#checks.x86_64-linux.<check>.drvPath   # vorhandene/neue gezielte Checks
ALLOW_DELETION=1 bash tools/verify.sh --fast   # nur bei bewusstem Refactor (loss_guard >15 %)
```

Zusätzlich für Verhaltensbeweise: `enable = true/false` per `nix eval` vergleichen
(Unit/Service/Manifest, `User`/`Group`/`DynamicUser`, `RuntimeDirectoryMode`,
Credentials, `ExecStart`); Negativtests müssen für den richtigen Grund rot sein.

## 4. Typische Fehler

- `systemd.services.<name>.serviceConfig.X = lib.mkIf cond …` erzeugt bei `false` eine leere Unit → `mkMerge` + `lib.mkIf`-Block nutzen.
- `let`-Token im Körper, Inhalte vor dem ersten Anker, falsche/doppelte/leere Sektion → A8 rot.
- Schlüssel in falscher Dekade (z. B. `LoadCredential` / `DynamicUser` / `RestrictAddressFamilies` unter `_1`, `RuntimeDirectory` unter `_2`) → A9 rot. Dynamische/gequotete Attributschlüssel (`"acme-${host}"`, `${user}`) werden seit #239 ebenfalls von A9 geprüft; nicht ableitbare Schlüssel werden `GELB` gemeldet.
- Baseline-Eintrag vergessen zu entfernen oder `docs/_PROGRAMME.json`/`NAVIGATION-INDEX.md` nicht regeneriert → Gate rot.
- Tote `#_D-role`-Links, veraltete deutsche Test-Needles, Dokumentation mit doppelter Normkopie.

## 5. Vertrag `medinix-sections/1` (#233)

`python3 -B tools/gesetz/sektionen.py --json` ist der eingefrorene
Extraktor-Vertrag (Go-Motor-Parität: ein Go-Extraktor muss exakt diese
Felder/Typen liefern, sonst neue Schema-Version):

| Ebene | Felder |
|---|---|
| Top-Level | exakt `schema` (`"medinix-sections/1"`), `ok` (bool, `false` bei jedem Fehler), `errors`, `coverage`, `sections` |
| `errors[]` | exakt `path`, `line` (1-basiert), `error` |
| `coverage` | exakt `eligible`, `anchored_files`, `missing` (repo-relative Pfade ohne Anker; muss leer sein) |
| `sections[]` | exakt `path`, `file`, `decade` (int 0–9), `role`, `anchor` (`# _<D> <rolle>`), `anchor_line`, `start_line`, `end_line`, `body_start_line`, `title` |

Exit-Codes: `0` ok, `1` Gate rot (fehlender/falscher/leerer Anker, fehlender
Trägeranker, Baseline-Drift/-Wachstum, toter Link), `2` Aufruffehler.
Negativtests: `tools/gesetz/test_sektionen.py` S13–S18.

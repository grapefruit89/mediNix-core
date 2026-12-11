# send-to-host — Q958-Deployment von Nobara aus

Vier Einstiege, eine Richtung: **Nobara baut, Q958 empfaengt.** Gebaut wird
ausschliesslich lokal aus `5-medinix-core/host-examples/q958` plus der gitignorierten `local.nix`;
auf den Host gehen nur fehlende Nix-Store-Pfade und die Aktivierung.

## Dateien

| Datei | Rolle |
|---|---|
| [`deploy.py`](deploy.py) | CLI: `status`, `dry-activate`, `test`, `switch` |
| [`secrets.sh`](secrets.sh) | TUI: `systemd-creds` (TPM2) und WireGuard-Rollout |
| [`q958-control`](q958-control) | GUI-Launcher (`kdialog` → `konsole`) |
| [`host-diag.sh`](host-diag.sh) | Host-Diagnose: `uid-check`, `uid-apply`, `vpn-leak-test` |
| [`q958-control.desktop`](q958-control.desktop) | KDE-Eintrag; Symlink unter `~/.local/share/applications/` |

## Keine Artefakte im Repo

| Was | Wo |
|---|---|
| Build-Ausgabe (`result`) | `/tmp/medinix-send-to-host/result` |
| Sperrdatei (`flock`) | `/tmp/medinix-send-to-host/deploy.lock` |
| Closure-Export | `/tmp/medinix-send-to-host/closure.nar` |

Der Build-Ausdruck geht als `nix build --expr` an Nix — es wird **keine**
`.nix`-Datei gestaged. Nach dem Lauf wird das Verzeichnis entfernt. Im Repo
entsteht nichts: kein `result`-Symlink, keine Temp-Datei, kein Lock.

## Benutzung

```bash
python3 send-to-host/deploy.py status          # 9 read-only Proben
python3 send-to-host/deploy.py dry-activate    # bauen + Vorschau
python3 send-to-host/deploy.py test            # im RAM aktivieren
python3 send-to-host/deploy.py switch --yes    # Bootloader schreiben
```

`switch` verlangt `--yes` oder eine interaktive Bestaetigung; ohne TTY und ohne
`--yes` bricht es mit Exit 2 ab. `dry-activate` und `test` aendern den
Bootloader nicht.

## Dead-Man: der Switch kann dich nicht aussperren

Vor dem Setzen des Profils scharf gestellt, nach bestandenem SSH-Selbsttest
entschaerft:

```
[deadman] Zuendschnur 180s scharf: ohne Bestaetigung rollt der Host zurueck
```

Auf dem Host laeuft dann `nixos-autorevert.timer` (Ein-Schuss, **kein**
Polling). Feuert er, macht er `nix-env --rollback` und aktiviert die vorherige
Generation. Das ist die einzige Instanz, die noch eingreifen kann, wenn die
Aktivierung das Netz gekappt hat — ein Client kommt dann nicht mehr durch.

| Fall | Ergebnis |
|---|---|
| SSH antwortet nach der Aktivierung | Timer wird gestoppt, Generation bleibt |
| SSH antwortet nicht | Timer bleibt scharf und rollt zurueck |
| Health-Check rot | Timer bleibt scharf und rollt zurueck |
| `--grace 0` | Dead-Man aus (nur mit Console-Zugang) |

`python3 send-to-host/deploy.py rollback` macht dasselbe von Hand: eine
Generation zurueck, Profil **und** Bootloader.

**Exit-Codes:** `0` OK · `1` Fehler · `2` Sperre/Usage · `3` degraded.

## Sicherheitsvertrag

- Status ist ausschliesslich lesend; eine fehlgeschlagene Probe wird als
  fehlgeschlagen berichtet, nie als "in Ordnung".
- Alle Prozesse laufen als Argumentliste (`shell=False`); Remote-Teile werden
  mit `shlex.quote` (Python) bzw. `printf %q` (Bash) gequotet.
- Secret-Werte gehen ueber **stdin**, nie als Argument in eine Remote-Shell.
- Kein `--not-after` beim WireGuard-Key: der Tunnel soll nicht nach einem Jahr
  still ablaufen.
- `flock` teilen sich GUI und CLI; ein zweiter Vorgang bricht sofort ab.
- Loeschen eines Secrets nur nach ausdruecklicher Bestaetigung im Dialog.

## Voraussetzungen

- `local.nix` unter [`../5-medinix-core/host-examples/q958/`](../5-medinix-core/host-examples/q958/README.md) (aus
  `local.nix.example`), sonst bricht `dry-activate` in der Vorpruefung ab.
- Passwortloses `sudo -n` fuer `medinix` auf dem Q958 (Store-Import,
  `switch-to-configuration`, `wg`, Secret-Verzeichnis).
- `gum` fuer `secrets.sh`, `kdialog`/`konsole` fuer den Launcher.

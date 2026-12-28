---
title: KNOWLEDGE JOURNEY — Werdegang des Wissens
status: active
---
# KNOWLEDGE JOURNEY — Werdegang des Wissens

> **Zweck:** Zeigt in einer Zeile je Thema, wie eine Erkenntnis entstanden ist: **Problem → erster
> Ansatz → überarbeitet → Iststand im Code**. Keine Prosa, keine Wiederholung der Details — die
> stehen im `SCRATCHBOARD.md` (Zeile `S-xx`) und in den Dossiers (Abschnitt 5).
>
> **Regeln:** append-only (Einträge werden ergänzt, nicht umgeschrieben) · jeder Iststand nennt
> `Datei:Zeile` · „Kanal" sagt, **wodurch** es ins Repo kam, nicht nur dass es da ist.
>
> **Warum die Spalte „Kanal" existiert:** Beim Durcharbeiten von Chat 6 (2026-11-30) waren vier von
> sechs Befunden bereits umgesetzt — aber **nicht nachvollziehbar wodurch**. Sie kamen über einen
> anderen Weg herein als über das Review. Ohne diese Spalte ist Fortschritt Glückssache statt Wissen.

---

## 1 · Tabelle

| # | Problem | Erster Ansatz (verworfen) | Überarbeitet | Iststand (Code) | Kanal |
|---|---|---|---|---|---|
| 1 | Zwei Dienste hören auf demselben Port (8081: `filebrowser` / `sabnzbd`) | Ports je Dienstmodul pflegen, Kollisionen manuell prüfen | Eine zentrale Ableitung aus der Dienstnummer | `50-foundation/derive.nix:42` (`port = num * 10`), konsumiert von `50-foundation/registry.nix:33-58` | **unbekannt** — kam nicht über das Review |
| 2 | Verbotene Technologien tauchen wieder auf (docker, iptables, cron, tailscale, secureBoot, mTLS-Admin, oliveTin, fapolicyd, lanzaboote, dockerSock) | Nix-Modul mit `forbiddenReasons` und Warn-Optionen | Verbot + Begründung als Text, Durchsetzung als Gate | `50-foundation/BANNED_TECHNOLOGIES.md` + `check_banned_technologies.py` (`tools/verify.sh`-Stufe 3) | **unbekannt** |
| 3 | Variablen in Shell-Kommandos (`lsof $V`, `rm -rf $V`) → Injection und Löschen des Wurzelpfads | `--`-Separatoren und `-mindepth 1` nachrüsten | Angriffsfläche gar nicht erst aufbauen | `57-maintenance/570-storage.nix:327` (`-mindepth 1 -maxdepth 1`); kein `lsof`, kein `rm -rf "$VAR"` im Repo | **unbekannt** |
| 4 | DB und Dienste werden bei RAM-Druck vom OOM-Killer getötet | Einzelne Dienste härten (das Audit fand nur einzelne Werte) | Eine Klassen-Politik als SSoT | `50-foundation/memory-policy.nix` (Rollen-Klassen mit `OOMScoreAdjust`, Ingress `-900`) + `50-foundation/hardening-profiles.nix:77` | **unbekannt** |
| 5 | `sabnzbd.ini`-API-Key wurde zur Laufzeit von einem Fremdprozess geschrieben (ProtectSystem-Bruch, R-98c) | Key per REST nachziehen, Fallback auf die ini | Seed **vor** dem Start, Consumer strikt read-only | `53-ingestion/539-sabnzbd.nix:261` (`preStart`), Contract in `lib/creds.nix:48-64` | **Review** → Block `R-98c` (behoben) |
| 6 | Sonarr/Radarr aktualisieren sich selbst in einem read-only Store-Paket | — (nie bemerkt) | Default je Rolle spalten: Indexer `External`, Rest `BuiltIn` | `53-ingestion/arr-module.nix:36` — **Widerspruch offen**: `S-61` | **nicht angekommen** |
| 7 | Provisioning startet, bevor die APIs antworten (`after=` ≠ bereit) | `Restart=on-failure` + `RestartSec=30s` als Wiederholung | Wartegate per Event-Reaktor | existiert (`packages/arr-provision/arr_provision/events.py`, 889 Z.), aber **Typfehler + nicht verdrahtet**: `S-62` | **halb** — Code da, Wirkung nicht |
| 8 | Adressschema `127.X.Y.Z` als Zugriffsklasse (Vorschlag 2026-11-29) | Loopback-IP pro Zugriffsklasse und/oder Dienst | Prüfung gegen Sandbox und Firewall | **verworfen** (`S-53`): IP ist Etikett, nicht Durchsetzung; `hardening-profiles.nix:24-37` erlaubt nur `127.0.0.1`, `525-vpn.nix:268-272` ebenso | **Review** → `S-39`/`S-40`/`S-53` |
| 9 | Caddy kennt jeden Dienst einzeln (Route-Dateien, Snippets) | Pro Dienst generierte Site-Blöcke | Ziel: statische Blöcke je Zugriffsebene + generierte `map {host} {upstream}` | offen (`S-50`), Entscheidung erst nach Messung (`S-41`) | **offen** |
| 10 | SSH nur mit Hardware-Key (`sk-ssh-ed25519` ausschließlich) | `enforceHardwareKeys` aus dem Altrepo übernehmen | Hardware-Key **nur als Notfallschlüssel**, Software-Keys bleiben | **verworfen** (`S-76`, Entscheid 2026-11-30): „dann baue ich ja ein System aus dem ich mich absichtlich selber ausschliesse" | **Review** → `S-74` → `S-76` |
| 11 | Tippfehler in Credential-Namen fällt erst zur Laufzeit auf | Nur die Form prüfen (versiegelter Pfad) | Zusätzlich die **Namensliste** prüfen | offen (`S-75`); heute `lib/creds.nix:48-64` (nur Form/Pfad) | **offen** |
| 12 | Ein Dienst deklariert sich an bis zu vier Stellen (Registry, Manifest, `dns.hostnames`, `ingress.vhosts`) | — (gewachsen) | Eine Deklaration, viele Ableitungen (Grundsatz `S-47`) | Teilstand: `accessGroup` als SSOT (`lib/ingress-access.nix:31-40`), Rest offen (`S-48`/`S-49`) | **offen** |
| 13 | Welche SSH-Keyformate sind sicher — und gibt es quantensichere? | Annahme: PQ-**Signatur**keys gibt es in OpenSSH noch nicht (nur Draft) | Prüfung gegen Release Notes statt gegen die veraltete `pq.html` | offen: Warnung auf `ssh-dss`/RSA < 3072 (`S-79`), PQ beobachten (`S-80`), Bitwarden nur Desktop (`S-81`) | **Recherche 2026-11-30** |
| 14 | Welche SSH-Keyformate dürfen ins System — und sind wir quantensicher? | „Bei schwachen Formaten warnen“ (`S-79`) und die Annahme „PQ gibt es nicht“ | Nur `ed25519`/`sk-ed25519` zulassen (`S-82`); PQ nach Transport und Signatur trennen (`S-83`) | offen: Assertion bauen. Transport **ist** PQ (`mlkem768x25519` default seit OpenSSH 10.0), Authentifizierung nicht | **Recherche 2026-11-30** |
| 15 | Welches FIDO2-Format kann der vorhandene Token? | „Hardware-Key als ed25519-sk" (aus dem Datenblatt) | Am Gerät gemessen: FW 5.1.2, `ed25519-sk` = `requested feature not supported` | `S-85`: Assertion muss `sk-ecdsa-sha2-nistp256@openssh.com` erlauben, sonst sperrt sie den einzigen Hardware-Key aus | **Messung 2026-11-30** |
| 16 | Wird OpenSSH zum Problem — braucht der Server ein Update? | Annahme: „Server ist zu alt für PQ" | An drei Orten gemessen statt vermutet | `S-86`: Server 10.6p2 (ML-DSA vorhanden), Flake-nixpkgs 10.6p1, **nur der Client** 10.2p1 ist veraltet | **Messung 2026-11-30** |
| 17 | Client zu alt für PQ-Signaturen | `dnf upgrade` — Fedora 44 hat nur 10.2p1 | nix-Profil plus Wrapper gegen Fedoras Krypto-Profil | `S-87`: Client 10.6p1 läuft, Rückweg dokumentiert | **Umsetzung 2026-11-30** |
| 18 | Zielsystem kann PQ-Signatur nicht | Annahme „Client-Update reicht" | q958 läuft 10.5p1 mit nur dem Experiment-Typ (`@openssh.com`) | `S-88`: erst q958 ≥10.6 schafft eine gemeinsame PQ-Signatur | **Messung 2026-11-30** |
| 19 | Zugriff für Außenstehende ohne Account | Share-Link mit signiertem Token (Pangolin-/Cloudflare-Modell) | Verworfen: ein Link ist ein Umgehungsweg um das Gate | `S-99` + `50-foundation/BANNED_TECHNOLOGIES.md`: Zugriff nur mit Pocket-ID-Account | **Entscheid 2026-11-30** |
| 20 | „Wer hat was aufgerufen?" war nicht beantwortbar | Caddy-Log um `X-Auth-Request-User` erweitern (`log_append`) — in Caddy 2.11.9 nicht verfügbar | Identität liegt bereits im oauth2-proxy-Log (jeder `/oauth2/auth`) | `S-102`: `who`-Werkzeug liest VictoriaLogs, aggregiert Nutzer × Host × Pfad | **Umsetzung 2026-11-30** |

---

## 2 · Muster, das sich daraus ablesen lässt

1. **Der beste Umgang mit einem Befund ist nicht „fixen", sondern die Klasse abschaffen.** Beispiel 1 und 3: nicht Ports aufräumen, sondern Ports ableiten; nicht Quoten escapen, sondern das Kommando weglassen.
2. **Sicherheits-Reviews finden selten das, was schon gelöst ist** — sie finden Klassen, die noch offen sind (`S-62` Ist-Soll-Bruch, `S-75` Namensprüfung).
3. **Fortschritt ohne Spur ist Glückssache.** Von 14 Einträgen sind 4 „Kanal unbekannt" (Stand 2026-11-30) — sie sind im Code, aber die Begründung fehlt. Genau das repariert dieses Dokument.
4. **Verworfene Ansätze sind Wissen.** `S-53` (Adressschema), `S-60` (nixflix-Bloat) und `S-76` (Hardware-only) verhindern, dass dieselbe Idee in einem Jahr neu diskutiert wird.

---

## 3 · Pflege

- Neuer Eintrag = neue Zeile, neue Nummer. Alte Zeilen werden **nicht** umgeschrieben; ändert sich der
  Iststand, kommt eine neue Zeile mit `ersetzt #n`.
- Details und Belege bleiben im `SCRATCHBOARD.md` (Zeile `S-xx`, Chronik-Block) — hier steht nur der Weg.
- Querverweis-Pflicht: jede Zeile nennt mindestens eine `S-`-Zeile oder ein Dossier (`D-n`).

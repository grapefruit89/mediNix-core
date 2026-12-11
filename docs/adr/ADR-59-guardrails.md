---
id: "ADR-59"
title: "Guardrails: Eval-Zeit-Assertions ohne Laufzeit-Units"
domain: 59
status: active
complexity: 3
last_reviewed: 2026-12-11
links:
  adr: ADR-0000, ADR-0003, ADR-5043
supersedes: [—]
---

# ADR-59: Guardrails: Eval-Zeit-Assertions ohne Laufzeit-Units

> **Dekaden-ADR.** Diese Datei buendelt alle Entscheidungen der Dekade 59
> (`5-medinix-core/59-guardrails/`). Die frueheren Einzel-ADRs sind als Abschnitte
> erhalten; ihre IDs bleiben ueber explizite Anker (`#adr-<nummer>`) auffindbar.
> Inhaltlich unveraendert — nur eine Gliederungsebene tiefer eingeordnet.

## Inhalt

- [ADR-591 — Cross-Domain-Assertions](#adr-591)
- [ADR-592 — Architektur-Guardrails](#adr-592)

---

<a id="adr-591"></a>
## ADR-591 — Cross-Domain-Assertions

**Kontext.** Einzelne Module koennen nur ihre eigenen Optionen pruefen. Einige
Invarianten spannen mehrere Dekaden: Registry-Port gegen Firewall, VPN-Konfinement
gegen Usenet-Dienst, externe Backends gegen `fileSystems`.

**Entscheidung.** Diese Kanten liegen in `591-cross-domain.nix` als Eval-Zeit-
Assertions. Sie erzeugen keine Unit, keinen Port und kein Konto; sie brechen den
Build (`throw`), nicht den laufenden Host.

**Konsequenzen.** Eine Assertion wird nie geloescht, damit ein Host evaluiert;
stattdessen wird die Konfiguration korrigiert. Laufzeitpruefungen (Sockets, nft,
failed units) sind Sache von 58, nicht von 59.

---

<a id="adr-592"></a>
## ADR-592 — Architektur-Guardrails

**Kontext.** Zero-Container, SQLite-Schutz und das Netns-Verbot sind Aussagen
ueber das Gesamtsystem, nicht ueber einen einzelnen Dienst.

**Entscheidung.** `592-architecture-guardrails.nix` prueft: kein Docker/Podman,
keine `systemd-nspawn`-Container, kein `PrivateNetwork`/Netns fuer mediNix-Dienste;
`StateDirectory` nie unter `storage.mediaRoot` oder auf dem Cold-Tier;
`downloadDir` nie unter `mediaRoot`. Dazu kommt das Dendritik-Gesetz aus
**ADR-0000 §16** (ein Programm = eine Datei), maschinell geprueft von
`tools/checks/nixmeta.py dendritic`.

**Konsequenzen.** Die Assertions greifen unabhaengig von `medinix.hostHygiene.enable`.
Wer eine Ausnahme braucht, aendert die Architektur — nicht die Assertion.

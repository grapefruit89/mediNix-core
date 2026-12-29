---
id: "ADR-54"
title: "Processing — reserviert, derzeit leer"
domain: 54
status: active
complexity: 1
last_reviewed: 2026-12-29
links:
  adr: ADR-0000, ADR-0011, ADR-57
supersedes: [—]
---

# ADR-54: Processing — reserviert, derzeit leer

> **Dekaden-ADR.** Diese Datei buendelt alle Entscheidungen der Dekade 54
> (`5-medinix-core/54-processing/`). Die frueheren Einzel-ADRs sind als Abschnitte
> erhalten; ihre IDs bleiben ueber explizite Anker (`#adr-<nummer>`) auffindbar.
> Inhaltlich unveraendert — nur eine Gliederungsebene tiefer eingeordnet.

## Inhalt

- [Status der Dekade](#status-der-dekade)
- [ADR-539 — SABnzbd (historisch, heute in Dekade 53)](#adr-539)

---

## Status der Dekade

**Entscheidung.** `54-processing` ist reserviert und derzeit leer: Diese Dekade
traegt **keine eigenen Nix-Module, Dienste oder Programme**. Die Rolle
`processing` (Dekade 4, Anker `_4 processing`, Namensraum
`medinix.processing.*`) bleibt im Profil fuer kuenftige Verarbeitungs- und
Logistikmodule reserviert.

**Aktuelle Zustaendigkeiten.** SABnzbd liegt in
`5-medinix-core/53-ingestion/539-sabnzbd.nix` (Entscheidung in ADR-53). Der
Tier-B→Tier-C-Mover liegt in `5-medinix-core/57-maintenance/570-storage.nix`
(ADR-57, Abschnitt `ADR-543`). In dieser Dekade gibt es keine eigene
Dienstidentitaet.

**Werkzeuge.** Ausfuehrbare Skripte, CLIs und Runtime-Werkzeuge ohne eigene
Dienstidentitaet sind keine Dekadenmodule. Sie liegen nach Profil §7 und
`docs/CONVENTIONS.md` ausserhalb des Dezimalbestands unter
`scripting/{runtime,eval,github}/` mit Manifest- und Eigentuemerbezug.

**Konsequenzen.** Kuenftige Module mit eigener fachlicher Verantwortung duerfen
hier unter `541`–`549` entstehen; vorhandene Dienste werden nicht zurueckgeholt.
Wer Download- oder Tiering-Verhalten aendert, aendert die zustaendigen Module in
Dekade 53 bzw. 57.

---

<a id="adr-539"></a>
## ADR-539 — SABnzbd (historisch, heute in Dekade 53)

**Kontext.** Die Dekade 54 trug urspruenglich SABnzbd (539); der Mover
(`543-mover.nix`) lag ebenfalls hier. Beide sind laengst umgezogen: SABnzbd
liegt in `53-ingestion/539-sabnzbd.nix`, der Mover in
`57-maintenance/570-storage.nix` (ADR-57, Abschnitt `ADR-543`).

**Entscheidung.** SABnzbd laeuft als eigener Dienst unter UID 5390
(Dezimalrahmen), konfiniert per nftables-Regeln auf die VPN-Schnittstelle — ohne
Network-Namespace (ADR-0011). Downloads landen im Download-Verzeichnis des
Hot-Tiers; das Verschieben ins Archiv ist Sache des Movers in 57.

**Konsequenzen.** Der Dienst hat kein Wissen ueber Tiering oder Archivpfade. Wer
Download- und Archivverzeichnis aendert, aendert `medinix.storage.*` (ADR-57),
nicht dieses Modul.

---
id: "ADR-54"
title: "Processing: Usenet-Download mit SABnzbd"
domain: 54
status: active
complexity: 3
last_reviewed: 2026-12-11
links:
  adr: ADR-0000, ADR-0011, ADR-57
supersedes: [—]
---

# ADR-54: Processing: Usenet-Download mit SABnzbd

> **Dekaden-ADR.** Diese Datei buendelt alle Entscheidungen der Dekade 54
> (`5-medinix-core/54-processing/`). Die frueheren Einzel-ADRs sind als Abschnitte
> erhalten; ihre IDs bleiben ueber explizite Anker (`#adr-<nummer>`) auffindbar.
> Inhaltlich unveraendert — nur eine Gliederungsebene tiefer eingeordnet.

## Inhalt

- [ADR-541 — SABnzbd: Usenet-Download](#adr-541)

---

<a id="adr-541"></a>
## ADR-541 — SABnzbd: Usenet-Download

**Kontext.** Die Dekade 54 traegt genau einen Dienst: SABnzbd (541). Der
urspruenglich hier gefuehrte Mover (`543-mover.nix`) ist nach `57-maintenance`
gewandert und lebt heute in `570-storage.nix`; seine Entscheidung steht deshalb
in **ADR-57** (Abschnitt `ADR-543`), nicht hier.

**Entscheidung.** SABnzbd laeuft als eigener Dienst unter UID 5410 (Dezimalrahmen),
konfiniert per nftables-Regeln auf die VPN-Schnittstelle — ohne Network-Namespace
(ADR-0011). Downloads landen im Download-Verzeichnis des Hot-Tiers; das Verschieben
ins Archiv ist Sache des Movers in 57.

**Konsequenzen.** Der Dienst hat kein Wissen ueber Tiering oder Archivpfade. Wer
Download- und Archivverzeichnis aendert, aendert `medinix.storage.*` (ADR-57), nicht
dieses Modul.

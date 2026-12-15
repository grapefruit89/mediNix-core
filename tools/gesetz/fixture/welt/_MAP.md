# _MAP.md — Karte des Bestands

<!-- generiert aus den Koepfen · tools/karte.py · nicht von Hand bearbeiten -->

**Zahlen:** 10 Dateien · 6 Identitaeten · Dekaden 0, 1, 2, 4, 6, 7

Quellen und Changelogs: [_QUELLEN.md](_QUELLEN.md)

## Inhalt

- [50-foundation](#50-foundation) — 2 Datei(en)
- [51-ingress](#51-ingress) — 1 Datei(en)
- [52-security](#52-security) — 4 Datei(en)
- [53-ingestion](#53-ingestion) — leer
- [54-processing](#54-processing) — 1 Datei(en)
- [55-core](#55-core) — leer
- [56-exposition](#56-exposition) — 1 Datei(en)
- [57-maintenance](#57-maintenance) — 1 Datei(en)
- [58-observability](#58-observability) — leer
- [59-guardrails](#59-guardrails) — leer

## 50-foundation

| Nr | Identitaet | Titel | Status | Sektionen | Geaendert (mtime) | Upstream | provides | requires |
|---:|---|---|---|---|---|---|---|---|
| 500 | — | Ableitung — der eine Ort | active | 0 foundation | 2026-12-01 | intern | — | — |
| 501 | — | Registry — die eine Deklaration | active | 0 foundation | 2026-12-01 | intern | — | — |

## 51-ingress

| Nr | Identitaet | Titel | Status | Sektionen | Geaendert (mtime) | Upstream | provides | requires |
|---:|---|---|---|---|---|---|---|---|
| 511 | tor | Tor — der Eingang | active | 1 ingress · 9 guardrails | 2026-12-01 | intern | tor | — |

## 52-security

| Nr | Identitaet | Titel | Status | Sektionen | Geaendert (mtime) | Upstream | provides | requires |
|---:|---|---|---|---|---|---|---|---|
| 520 | — | Host-Sicherheit — Konten, Härtung, Paketfilter | active | 0 foundation · 2 security · 9 guardrails | 2026-12-01 | [NixOS/nixpkgs](https://github.com/NixOS/nixpkgs) | — | — |
| 521 | creds | Creds — nur versiegelte Blobs | active | 0 foundation · 2 security · 7 maintenance · 9 guardrails | 2026-12-01 | [systemd/systemd](https://github.com/systemd/systemd) | creds | — |
| 525 | vpn | VPN — WireGuard, Policy-Routing, Killswitch | active | 0 foundation · 2 security · 9 guardrails | 2026-12-01 | [www.wireguard.com](https://www.wireguard.com/) | vpn | — |
| 526 | zonen | Zonen-Firewall — Default-Deny im INPUT-Pfad | draft | 0 foundation · 2 security · 9 guardrails | 2026-12-01 | intern | zonen | vpn |

## 53-ingestion

_leer_

## 54-processing

| Nr | Identitaet | Titel | Status | Sektionen | Geaendert (mtime) | Upstream | provides | requires |
|---:|---|---|---|---|---|---|---|---|
| 541 | archiv | Archiv — die Verarbeitung | active | 4 processing · 7 maintenance · 9 guardrails | 2026-12-01 | intern | archiv | tor |

## 55-core

_leer_

## 56-exposition

| Nr | Identitaet | Titel | Status | Sektionen | Geaendert (mtime) | Upstream | provides | requires |
|---:|---|---|---|---|---|---|---|---|
| 561 | schau | Schau — die Ausgabe | active | 6 exposition · 9 guardrails | 2026-12-01 | intern | schau | tor, archiv |

## 57-maintenance

| Nr | Identitaet | Titel | Status | Sektionen | Geaendert (mtime) | Upstream | provides | requires |
|---:|---|---|---|---|---|---|---|---|
| 570 | — | Plan — die Wartung | active | 7 maintenance | 2026-12-01 | intern | — | — |

## 58-observability

_leer_

## 59-guardrails

_leer_

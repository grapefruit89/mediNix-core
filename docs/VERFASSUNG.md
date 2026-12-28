---
title: Verfassung
status: active
---

# Verfassung

Generiert aus `docs/agents/invarianten.json`, nie von Hand
editieren. Input-Hash: `3403b1e54f706020`. Gate: `tools/checks/verfassung.py --check` (#201).

mediNix ist eine deklarative Appliance: jede Tatsache hat
genau einen Eigentuemer in der SSO, alles andere ist
abgeleitete Sicht direkt daraus, maximal eine Stufe.

## Invarianten

| ID | Invariante | Eigentuemer | Gate | Beweis | Messgroesse | Schwelle |
|---|---|---|---|---|---|---|
| I1 | WAN nur 55-core mit wanAllowed, Edge/IdP 511/512 Ausnahme | Manifest | wan_policy | ci | WAN-Dienste ohne Erlaubnis | = 0 |
| I2 | Versions-Ratsche nur vorwaerts, kein Downgrade | programm-register.json | version_ratchet | ci | Programme unter Mindestversion | = 0 |
| I3 | CI-Standard Ziel 5, hart hoechstens 10 Minuten | Entscheidungsregister D9 | ci_standard | ci | Standard-Laufzeit Minuten | <= 10 |
| I4 | LAN-only fail-closed ausserhalb 55-core | Manifest | wan_policy | ci | LAN-Dienste mit WAN-Bindung | = 0 |
| I5 | Secrets nur systemd-creds, nie Werte in Repo/Logs | Gesetz | secret_scan | ci | Secret-Werte im Repo | = 0 |
| I6 | Keine hartcodierten IPs/Hostnamen im Core | Manifest/framework | host_hygiene | ci | Hartcodierte IPs im Core | = 0 |
| I7 | s740 offline, kein Host-Deploy ohne Freigabe | Luigi-Entscheidung | host_guard | host | Deploys ohne Freigabe | = 0 |
| I8 | Labor-Modus: neuestes, keine Migration alter Staende | Gesetz/Profil | version_ratchet | ci | Programme unter aktueller Major | = 0 |
| I9 | Ableitung maximal eine Stufe SSO zu Sicht | Metaschicht #201 | verfassung | ci | Generatoren mit generierter Eingabe | = 0 |
| I10 | Generierte Datei Hand-Edit ist rot | Generatoren | verfassung | ci | Drift generierter Dateien | = 0 |
| I11 | Ausnahmen mit Ablaufdatum und Scharfschalt-Kriterium | Ausnahme-Register | verfassung | ci | Ausnahmen ohne Ablauf | = 0 |
| I12 | Security-Baseline: Verschlechterung sofort rot, Verbesserung hebt Baseline | Baseline #201 | security_baseline | betrieb | Rueckfaelle gegen Baseline | = 0 |

## Ausnahmen mit Verfall

| ID | Ausnahme | Ablauf | Scharfschalt-Kriterium |
|---|---|---|---|
| A1 | Caddy 511 und Pocket ID 512 WAN-Edge/IdP | 2027-06-30 | WAN-Invariante I1 mit benannter Ausnahme gruen |
| A2 | GeoIP log-only bis D4-Beweis | 2027-03-31 | 7 Tage, 0 legitime DE/AT/LT-Residential blockiert, Trefferquote dokumentiert |

## Regeln

- Eine Stufe: SSO zu Sicht, nie Sicht aus Sicht.
- Jede Schicht beweist Wert oder wird Loeschkandidat.
- Messbar und deterministisch: Zahl, Gate, Beweisstufe,
  Input-Hash, Zwei-Lauf bytegleich.
- Beweisstufen getrennt: code, ci, host, betrieb.
- Security-Baseline: Verschlechterung sofort rot,
  Verbesserung hebt die Baseline, Senken ist selbst rot.

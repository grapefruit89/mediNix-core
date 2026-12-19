# Registry und Ableitung (SSoT)

## Datei

`5-medinix-core/50-foundation/registry.json` — `schemaVersion: 1`, `services`
als Objekt, Schluessel = `id`.

## Eingabefelder pro Dienst

| Feld | Typ / Werte | Pflicht |
|---|---|---|
| `num` | int 500–599 | ja |
| `id` | string == Schluessel | ja |
| `unitName` | string (systemd-Unit, kann von `id` abweichen) | ja |
| `transport` | `tcp` \| `uds` \| `none` | ja |
| `stateMode` | `stateful` \| `stateless` | ja |
| `realization` | `module` \| `factory` \| `external` | ja |
| `hardeningProfile` | string, Default `"base"` | nein |
| `caddyClass` | string, Default `"none"` | nein |

Verboten in der Registry: `port`, `uid`, `gid`, `primaryGid`, `ip`, `stateDir`,
`file`, `folder`, `path`, `kind` und jede andere Ableitung.

## Formel-API in `5-medinix-core/lib/framework.nix`

- `deriveIdentity name num` → reine Zahlenidentitaet:
  `derivedPort = num * 10`, `uid`, `primaryGid`, `ip = "127.0.(5D).B"`,
  `baseStateDir = "/var/lib/<name>"`, `decadeIndex`, `leafIndex`,
  `decadeName`, `sharedGid = 5000`, `projectDigit = 5`.
- `deriveService entry` → Dienstansicht aus Registry-Eintrag:
  - `tcp`: `port = derivedPort`, `endpoint = { type = "tcp"; ip; port; }`
  - `uds`: `port = null`, `udsPath`, `uds_path`, `uds_url`, `uds_socket = true`,
    `runtimeDir = "/run/<name>"`, `endpoint = { type = "uds"; path; }`
  - `none`: `port = null`, `endpoint = null`
  - `stateMode = "stateless"`: `stateDir = null` (sonst `baseStateDir`)
- `derive name num` bleibt nur Kompatibilitaets-Alias fuer reine
  TCP-Identitaeten; neue Aufrufer nutzen `deriveIdentity`/`deriveService`.

## Verbraucher (nicht neu rechnen)

- Registry-Zugriff: `(import ../lib/framework.nix { inherit lib; }).services.<id>`.
- Manifest-/Option-Spiegel in `lib/service-contract.nix` liest `svcView` aus der
  Registry (oder leitet fuer synthetische Eintraege mit `tcp/stateful` ab).
- Caddy (`511`) routet UDS-Dienste ueber `unix/<uds_path>`, TCP ueber
  `http://<ip>:<port>`.
- Gatus (`582`) prueft UDS-Dienste ueber den Caddy-vHost mit Host-Header;
  ntfy (`581`) nutzt den UDS-Pfad und einen Loopback-`socket-proxyd`-Bridge-Port
  (`derivedPort`), weil Gatus/Arr keinen Unix-Socket sprechen.
- ntfy-Alarme und Provisioning nutzen `uds_path` bzw. `derivedPort` fuer die
  Bridge — nicht `port` (das ist bei UDS `null`).

## Invarianten / Negativtests

- Doppelte `num`, doppelte `id`, ungueltiger `transport`/`stateMode`/
  `realization`, fehlende Pflichtfelder, verbotene abgeleitete Felder →
  `framework.nix` wirft fail-closed.
- `591-cross-domain.nix` prueft unabhaengige Invarianten: Bereich, eindeutige
  UID/Port/IP, `port == uid` bei TCP, `primaryGid == uid`,
  `transport != tcp ⇒ port == null`, `uds ⇒ uds_path`, `stateless ⇒ stateDir == null`.
- `parse`-Test: Registry-Eintrag mit abgeleitetem Feld oder `port` bei UDS muss
  rot werden; ebenso ein zweiter Dienst mit gleicher `num`.

# Manifest und Ableitung (SSoT)

## Dienstquelle

Es gibt keine statische Registry-Datei mehr. Jedes Dienstmodul deklariert seine
Identitaet selbst in `medinix.manifest.<name>`; `lib/service-contract.nix`
typisiert das Schema.

## Eingabefelder pro Dienst (`medinix.manifest.<name>`)

| Feld | Typ / Werte | Pflicht |
|---|---|---|
| `num` | int im Profilraum (z. B. 511–589) | ja |
| `accessGroup` | `stream` \| `internal` \| `public` \| `idp` \| `none` | ja |
| `unitName` | string (systemd-Unit, Default = Manifest-Schluessel) | nein |
| `transport` | `tcp` \| `uds` \| `none` | nein, Default `tcp` |
| `stateMode` | `stateful` \| `stateless` | nein, Default `stateful` |
| `realization` | `module` \| `factory` \| `external` | nein, Default `module` |
| `hardeningProfile` | string, Default `"base"` | nein |
| `transportClass` | `http` \| `stream` \| `null` | nein |
| `upstreamType` | `tcp` \| `uds` | nein, Default `tcp` |
| `socketPath` | absoluter UDS-Pfad (bei `upstreamType = "uds"`) | dann ja |

Abgeleitete Felder (`port`, `derivedPort`, `uid`, `primaryGid`, `sharedGid`,
`stateDir`, `ip`, `runtimeDir`, `udsPath`, `udsUrl`) sind `internal`/`readOnly`
und werden nicht im Modul dupliziert.

## Formel-API in `5-medinix-core/lib/framework.nix`

- `deriveIdentity name num` → reine Zahlenidentitaet:
  `derivedPort = num * 10`, `uid`, `primaryGid`, `ip = "127.0.(5D).B"`,
  `baseStateDir = "/var/lib/<name>"`, `decadeIndex`, `leafIndex`,
  `decadeName`, `sharedGid = 5000`, `projectDigit = 5`.
- `deriveService entry` → Dienstansicht aus den Manifest-Feldern:
  - `tcp`: `port = derivedPort`, `endpoint = { type = "tcp"; ip; port; }`
  - `uds`: `port = null`, `socketPath`, `udsPath`, `udsUrl`,
    `runtimeDir = "/run/<name>"`, `endpoint = { type = "uds"; path; }`
  - `none`: `port = null`, `endpoint = null`
  - `stateMode = "stateless"`: `stateDir = null` (sonst `baseStateDir`)
- `deriveServices manifests` leitet die Gesamtsicht aller Dienste aus
  `config.medinix.manifest` ab. Verschwindet ein Dienstmodul, verschwindet sein
  Eintrag aus Manifest, Caddyfile und allen abgeleiteten Konsumenten.
- `derive name num` bleibt nur Kompatibilitaets-Alias fuer reine
  TCP-Identitaeten; neue Aufrufer nutzen `deriveIdentity`/`deriveService`/
  `deriveServices`.

## Verbraucher (nicht neu rechnen)

- Dienstsicht: `lib/deriveServices (config.medinix.manifest or { })`.
- `lib/service-contract.nix` leitet die readOnly-Felder aus den eigenen
  Manifest-Feldern ab.
- Caddy (`511`) routet UDS-Dienste ueber `unix/<socketPath>`, TCP ueber
  `http://<ip>:<port>`.
- Gatus (`582`) prueft UDS-Dienste ueber den Caddy-vHost mit Host-Header;
  ntfy (`581`) nutzt den UDS-Pfad und einen Loopback-`socket-proxyd`-Bridge-Port
  (`derivedPort`), weil Gatus/Arr keinen Unix-Socket sprechen.
- ntfy-Alarme und Provisioning nutzen `udsPath` bzw. `derivedPort` fuer die
  Bridge — nicht `port` (das ist bei UDS `null`).

## Invarianten / Negativtests

- Doppelte `num`, ungueltige Profil-/Enum-Werte, fehlende Pflichtfelder und
  Konflikte mit aktiven Daemon-Units brechen in `service-contract.nix` /
  `501-decimal-engine.nix` fail-closed.
- `591-cross-domain.nix` prueft unabhaengige Invarianten: Bereich, eindeutige
  UID/Port/IP, `port == uid` bei TCP, `primaryGid == uid`,
  `transport != tcp ⇒ port == null`, `uds ⇒ udsPath`, `stateless ⇒ stateDir == null`.
- Flake-Checks pruefen Manifest-Typen (`mediNix-negative-ankreuzbogen`),
  Slot-0-Regel (`mediNix-negative-slot0-daemon`) und den Loeschtest
  `mediNix-negative-delete-jellyfin` (Modul entfernt ⇒ Manifest und Caddyfile
  enthalten den Dienst nicht mehr).

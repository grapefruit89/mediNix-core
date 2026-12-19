# Host-Grenze (Core vs. Instanz)

## Gehoert in den Core (`mediNix-core`)

- Architektur, Vertraege, Optionen, Assertions, Guardrails.
- Dekaden- und Module, `lib/`-Bibliotheken, `tools/`-Werkzeuge.
- Laufzeit-Identitaeten in `5-medinix-core/50-foundation/registry.json` und
  deren Ableitung in `lib/framework.nix`.
- Generische Installer-/Host-Helfer: `lib.mkHost`, `lib.mkInstallerSystem`,
  `packages.<system>.installer-img`, medinix-usb-Werkzeuge.
- GPU-Policy und generische Erkennung (`medinix.host.gpu.accelerators`,
  Installer-Erkennung zur Installationszeit, `--gpu`-Override).
- Dummy-Fixtures und Tests mit `example.invalid`/Dummy-Werten.

## Gehoert NICHT in den Core

- Hostnamen, LAN-IPs, Domains (z. B. `m7c5.de`), Site-Tokens (`q958`, `s740`,
  `tower.local`), Home-Pfade (`/home/moritz`), Board-/Hardware-IDs,
  Geraetepfade, Tastencodes.
- Cloudflare-API-Keys, Indexer-API-Keys/Logins, LUKS-/Recovery-Passphrasen,
  `.cred`-Inhalte, Secrets jeder Art.
- Konkrete Host-Deployments, `ssh`/`ping`/`nixos-rebuild`-Befehle, private
  Host-Konfigurationen.

## Wo Instanzwerte leben

- Host-Repo `mediNix-hosts`: Hostdateien, Instanzwerte, Keys/Geheimnisse,
  Deployment.
- Core erwartet Instanzwerte als Optionen/Contracts (`medinix.host.*`,
  `lib.mkHost`), nie als fest verdrahtete Literale.
- Fehlt ein Pflicht-Instanzwert: fail-closed (`throw`/Assertion), kein Default.

## Hygiene-Pruefung

- `5-medinix-core/50-foundation/host-hygiene-rules.json` +
  `tools/checks/host-hygiene-eval.nix` pruefen `5-medinix-core/`-Module,
  `lib/` und `tools/` auf Host-Tokens/Pfade.
- `592-architecture-guardrails.nix` erzwingt die Einhaltung; Verstoss bricht
  die Evaluation.
- Befund im Core: nicht uebernehmen, sondern als Verstoss melden und ueber
  Option/Adapter in `mediNix-hosts` loesen.

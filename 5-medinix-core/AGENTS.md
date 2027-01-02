# 5-medinix-core — Bereichs-AGENTS.md

> **Geltung:** nur innerhalb `5-medinix-core/`. Zentrale Regeln: [`../AGENTS.md`](../AGENTS.md).
> Repo-Skill: [`../docs/agents/02-medinix-core/medinix-core/SKILL.md`](../docs/agents/02-medinix-core/medinix-core/SKILL.md).

## Aufbau

- **`50-foundation/` … `59-guardrails/`** — die zehn Dekaden. Jede Dekade hat ein
  **generiertes** `AGENTS.md` mit lokaler Modul- und Abhängigkeitskarte
  (`python3 -B tools/medinix-cli.py meta generate-docs`; nicht von Hand editieren).
  - [50-foundation](50-foundation/AGENTS.md) · [51-access](51-access/AGENTS.md) ·
    [52-security](52-security/AGENTS.md) · [53-ingestion](53-ingestion/AGENTS.md) ·
    [54-processing](54-processing/AGENTS.md) · [55-core](55-core/AGENTS.md) ·
    [56-player](56-player/AGENTS.md) · [57-maintenance](57-maintenance/AGENTS.md) ·
    [58-observability](58-observability/AGENTS.md) · [59-guardrails](59-guardrails/AGENTS.md)
- **`lib/`** — gemeinsame Bibliotheken ohne Dienstnummer, u. a. `framework.nix`
  (Registry/Ableitung), `service-contract.nix`, `service-factory.nix`, `gpu.nix`.
- **`tools/`** — core-integrierte Werkzeuge/Prüfskripte; siehe [`tools/AGENTS.md`](tools/AGENTS.md).
- **`host-examples/`** — host-unabhängige Beispiel-/Fixture-Konfigurationen; nur Dummy-Werte.

## Auth-Kette (verbindlich, ADR-51) — „Auth-Kette prüfen“ heißt das hier

Jeder WAN-Dienst steht **hinter Pocket ID (512)**. Die Reihenfolge ist verbindlich
und fail-closed; `accessGroup` (`stream`/`public`) ist nur Routing, **keine**
Aussage darüber, ob ein Dienst OIDC kann:

1. **Natives OIDC der App gegen Pocket ID** (bevorzugt, kein Caddy-`forward_auth`):
   `552` Audiobookshelf, `555` ReadMeABook, `556` DroppedNeedle.
2. **OIDC-Plugin/Erweiterung**: `551` Jellyfin (SSO-Auth-Plugin).
3. **Caddy `forward_auth` via oauth2-proxy (517)** nur als Notlösung, wenn 1+2
   technisch fehlen: *arr/SABnzbd/ntfy/Gatus; `553` Navidrome via ExtAuth-Header.
   `553` Navidrome und `554` Seerr (beide kein natives OIDC/Plugin).
   **Keine Stufe 4:** App-Login-Ausnahme und `allowUnauthenticated` sind
   verboten (Nutzer-Gesetz 2027-01-01); kein 55-Dienst ohne Pocket ID,
   519 erzwingt die Rangfolge per Assertion.

> **NIEMALS WIEDER FALSCH ANNEHMEN:** `555` ReadMeABook und `556` DroppedNeedle
> **haben natives OIDC** und sind **Pocket-ID-fähig** (Belege: Upstream-Doku in den
> Modulköpfen, ADR-51 §ADR-517). Wer sie als „kein OIDC“ führt und auf
> `allowUnauthenticated` oder blind `forward_auth` umbaut, bricht die Architektur;
> die Assertions in `555`/`556` verbieten `allowUnauthenticated`.

## Kurzregeln (Details im Root)

- Manifest-SSOT: `medinix.manifest.<name>` im jeweiligen Dienstmodul; abgeleitete Werte nur in
  `lib/framework.nix` (`deriveIdentity`/`deriveService`/`deriveServices`), nie in Modulen oder Guardrails.
- `kind`-Header (`module|library|tool|data|doc`); nur `kind: module` trägt `num`.
  Helfer nach `lib/`, Werkzeuge nach `tools/`.
- Keine Hostnamen, LAN-IPs, Domains, Hardware-/Gerätepfade oder Secrets im Core;
  fail-closed (`throw`/Assertions); Verifikation über `tools/verify.sh`.

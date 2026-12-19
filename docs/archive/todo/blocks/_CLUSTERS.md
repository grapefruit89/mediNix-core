# Anker-Cluster — was schon gesichtet ist

> **Zweck:** Arbeitsindex für die Chat-Bergung. Ein *Cluster* ist eine Gruppe von Nachrichten,
> in denen dieselben Nix-Optionspfade vorkommen. Der Index sagt, **welche Cluster schon gelesen
> wurden und was darin stand** — damit kein Cluster zweimal gelesen wird.
>
> **Nicht** die Wahrheit über den Chat — die steht in den Blöcken (`blocks/*.json`).
> **Status:** `[x]` gesichtet · `[~]` Auszug/Index gelesen · `[ ]` offen
>
> **Nachrichten-Ebene:** `_SEEN.json` (welche Nachricht wie tief gelesen wurde und **wohin das
> Wissen gewandert ist**). Dieser Index hier ist die Cluster-Ebene derselben Arbeit..
>
> Quelle: `_input/_chunks_v3/DeepSeek_Low-hanging-fruits-für-NixOS-Projekt_20261025-2332/`
> (17 Chunks, 404 Nachrichten). Stand: 2026-12-01.

| # | Msgs | Chunks | Status | Was drin steht | Ergebnis |
|---|---|---|---|---|---|
| A | 386–398 | 14, 15 | **[x]** vollständig | Kernel-Härtung: `security.lockKernelModules`, `boot.kernelParams` (slab_nomerge, init_on_alloc, randomize_kstack_offset, vsyscall), `boot.blacklistedKernelModules` (Firewire/Thunderbolt/InfiniBand/NFC/CAN/I²C/SPI), `environment.memoryAllocator.provider`; dazu `security.hideProcessInformation` und pcscd-Streit | **Block 28** + **Block 30** |
| B | 120–132 | 05 | [~] Auszug | Firewall-Neuentwurf mit Zonen und Rate-Limits, `geoip.nix` als nftables-Allowlist mit `geoip-update.service`; dazu die Grenzen von `nixos-rebuild dry-run` (prüft keine Service-Starts, keine Sandbox-Konflikte, keine Hardware) | Kandidat: GeoIP verworfen? (Repo hat 0 Treffer `geoip`); dry-run-Grenzen = Testwissen |
| C | 400–426 | 16, 17 | [~] Auszug | Abschlussbewertungen von v7.1; nixflix-Inspiration (`mkApiService` = deklarative Konfiguration per REST); nixarr-Lücken; Jellyseerr über API deklarativ; rsync/rclone-Tiering-Analyse | überholt: `mkApiService` existiert in mediNix als `packages/arr-provision`; `jellyseerr`/`rsyncd` fehlen im Repo (0 Treffer) |
| D | 221–226 | 08 | [~] Auszug | NixOS 25.11 bringt `nixos-init` (Rust) und `nixos-rebuild-ng` (Python); Nix-CVE in 2.21–2.34.4 (Fix 2.34.5) bei aktivem Daemon-Build; **Nutzerentscheid: nixos-init gehört auf die Langzeit-ToDo** | **Block 33** — inkl. der Veraltung: 0 Treffer im Repo, Langzeit-Liste existiert nicht |
| E | 30–56 | 01–03 | [~] Auszug | `saylesss88/nix-book` als reine Referenz (nicht als Abhängigkeit); `UMask` für Media-Services; `ReadOnlyPaths` für Schreibpfade | überholt: `UMask` 18×, `ReadOnlyPaths` 6× im Repo |
| F | 133–147 | 05, 06 | [~] Auszug | Nutzer-Wunschliste mit 12 Optionen: `networking.nftables.tables.outbound_filter`, `nix.optimise.automatic`, `security.hideProcessInformation`, `services.resolved.dnssec`, `security.hermetic.enable`, `services.clamav.*`, `services.redis.servers.valkey.settings.unixsocket` | **Block 32** (Outbound-Filter) + hidepid in **Block 28** |
| G | 160–190 | 06, 07 | [~] Auszug | „Unix Sockets First" als Projektrichtlinie; `mkArr`-Factory für Sonarr/Radarr/Lidarr/Prowlarr; AMP als nativer systemd-Service statt Docker; **wichtiger Befund:** die \*arr-Apps können laut Chat technisch keine Unix Sockets (Kestrel/.NET, offizielle Binaries) | **Block 31**; `mkArr` ist als `53-acquisition/arr-module.nix` vorhanden (überholt) |
| H | 360–386 | 14, 15 | [~] Auszug | Prozess-Audits (`users/`, `hardware/`, `tests/`, `profiles/`, `secrets/`, `modules/`), statische UID-Registry, blocky/caddy-Einzelprüfungen | überholt: Registry existiert (`50-foundation/registry.nix`, `users.registry.*`); Rest ist Prozess, kein Nugget |

## Legende der Urteile

- **Block N** — Inhalt ist als Block geborgen (`blocks/N-*.json`)
- **überholt** — Thema ist im Code vorhanden; der Chat liefert höchstens Provenienz
- **Kandidat** — Lücke im Code, aber der Block ist noch nicht geschrieben
- **offen** — gesichtet, aber es fehlt eine Entscheidung (z. B. Langzeit-Notiz)

## Was noch nicht gesichtet ist

Nachrichten **ohne** Nix-Optionspfad (rund 320 der 404) — dort stecken Prinzipien statt Optionen
(z. B. „Seriosität einer Firma ist kein Kriterium", msg 11–12). Diese Sichtung braucht einen
anderen Anker: Behauptungssätze statt Optionsnamen.

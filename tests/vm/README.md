# VM-Tests (#166)

- `checks.vm-fast`: minimaler Boot, `multi-user.target`, keine failed Units,
  kein Jellyfin/Seerr/SABnzbd, Ziel <=60 s auf KVM, keine Internet-Abhaengigkeit.
  PR-/Standard-Pfad.
  `nix build -L .#checks.x86_64-linux.vm-fast`
- `checks.vm-long`: Full-Stack (Jellyfin 5510, Seerr 5540, SABnzbd-VPN-Deadswitch),
  Timeouts 180-300 s im Test, kein Softpass. Nur Full/Nightly/workflow_dispatch.
  `nix build -L .#checks.x86_64-linux.vm-long`
- `checks.smoke-test` bleibt Alias auf `vm-long` (Bestandskommandos).
- `vmStability` (`vm-stability.nix`): iTCO_wdt-Blacklist, Timeouts boot 300/service 240/probe 180 s als Vertragswerte, `passthru.meta.long`. Die Serial-Log-Filter-Allowlist (nur bekannte harmlose Zeilen) ist dort definiert, wird vom Test-Treiber aber noch nicht angewendet (#186 offen, kein Fake-Beweis).
- Offen (#186): vollstaendiger `vm-long`-Build-Nachweis nur Full/Nightly/`workflow_dispatch` mit Run-ID und Laufzeit, kein Softpass. Kommando: `nix build -L .#checks.x86_64-linux.vm-long`. Bis dahin ist `vm-long` evaluiert, nicht als gebaut bewiesen.

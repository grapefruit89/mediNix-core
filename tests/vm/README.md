# VM-Tests (#166)

- `checks.vm-fast`: minimaler Boot, `multi-user.target`, keine failed Units,
  kein Jellyfin/Seerr/SABnzbd, Ziel <=60 s auf KVM, keine Internet-Abhaengigkeit.
  PR-/Standard-Pfad.
  `nix build -L .#checks.x86_64-linux.vm-fast`
- `checks.vm-long`: Full-Stack (Jellyfin 5510, Seerr 5540, SABnzbd-VPN-Deadswitch),
  Timeouts 180-300 s im Test, kein Softpass. Nur Full/Nightly/workflow_dispatch.
  `nix build -L .#checks.x86_64-linux.vm-long`
- `checks.smoke-test` bleibt Alias auf `vm-long` (Bestandskommandos).
- `vmStability` (`vm-stability.nix`): iTCO_wdt-Blacklist, Serial-Log-Filter (nur bekannte harmlose Zeilen), Timeouts boot 300/service 240/probe 180 s, `passthru.meta.long`. vm-long-Build-Nachweis nur Full/Nightly, kein Softpass (#186).

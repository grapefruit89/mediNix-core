# Legacy-Profil-Snapshots

`sonarr-profiles.json` und `radarr-profiles.json` sind historische Altlasten aus der
Zeit vor `537-recyclarr.nix` und `packages/arr-provision/arr_provision/profile_sync.py`.
Im Repo hat keine aktive Nix-/Python-Logik einen Leser auf diese Dateien.

Maßgeblich (SSoT) sind die Profilnamen in `537-recyclarr.nix` und `profile_sync.py`:
`German 1080p HEVC` und `English 1080p HEVC`. Vor einer Reaktivierung müssen die
Snapshots gegen diese Quelle abgeglichen werden.

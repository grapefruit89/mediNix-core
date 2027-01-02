---
title: Provisioning-Abdeckung (#69)
status: active
---
# Provisioning-Abdeckung: nie wieder UI klicken (#69)

Stand: deklarativ = Code ist Source of Truth, zweiter Lauf ohne Änderung
(Idempotenz über `arr-provision plan`, Plan leer = kein Drift).
Echo-Klassen: System (Nix), Abgeleitet (Manifest), Saat (einmalig),
Nutzer (nie anfassen).

| Dienst | Einstellung | Deklarativ | Weg | Drift-Verhalten |
|---|---|---|---|---|
| Sonarr/Radarr/Readarr/Lidarr/Prowlarr | Bind/Port/AllowedHosts/Auth/Update/Analytics | ja | Env aus arr-factory, AllowedHosts aus Ingress-Ableitung | Env gewinnt beim Start, Host-Policy per API korrigiert |
| Sonarr/Radarr | Rootfolder, Repacks, Profil-Sprache | ja | arr-provision API | PUT nur bei Abweichung |
| Sonarr/Radarr | Quality-Profile/Custom-Scores/Sizes | Nutzer | Recyclarr nur Saat, `delete_old=false`, kein Score-Reset | nie anfassen (Luigi-Settings, kein TRaSH-Zwang, #71) |
| Prowlarr | Indexer, Apps, Full-Sync | ja | arr-provision API | Prowlarr ist Eigentümer gesyncter Indexer, Ziel nie direkt schreiben |
| SABnzbd | Kategorien, Download-Client in Arrs | ja | Provisioning/INI-Saat | bestehende Kategorien nie überschreiben |
| Jellyfin | Bibliotheken, Admin-Saat | ja | Provisioning-API | Libraries deklarativ, Nutzerdaten nie |
| Seerr | Sonarr/Radarr-Anbindung | ja | Provisioning-API | nur System-Felder |
| Alle Arrs | API-Keys | ja | versiegelte Credentials, config.xml vor Start | nie argv/Umgebung/Logs |
| Alle | Forms-User Erstanlage, OIDC-Secret, Backup-Restore | UI/Host | bewusst manuell | kein UI-Klick im Normalbetrieb, nur Erst-/Notfall |
| Maintainerr 573 | Automatisches Löschen | nein, entschieden noch nicht (#71) | Platzhalter | Löschen bleibt Jellyfin + 579 Delete-Sync, Least Privilege |

## Nixflix-Abgleich (#26, Stand main `e0f8948`)

Nur Muster/Betriebsregeln, kein MPL-2.0-Code. Checkboxen im Issue sind
stale; maßgeblich ist diese Tabelle plus Issue-Kommentare.

| Muster | Stand | Beleg / Rest |
|---|---|---|
| Ready-Targets (API + Provisionierung) | übernommen, teilweise Handliste | Targets aus Manifest, aber `readyProbeApps` in `538-provisioning.nix` ist Handliste statt Manifest-Ableitung (Rest) |
| Secret-Transport ohne argv/Env/Log | übernommen | versiegelte Credentials, Canary-Test; Recyclarr tmpfs |
| Retry/Timeout/Restart-Disziplin | teilweise | nur 5xx/Transport begrenzt, 4xx sofort Abbruch, StartLimit; Konfigurations-Hash offen |
| Ownership/Prune mit Dry-Run | nur Grundlage (Alarm) | `should_prune` ohne produktiven Aufrufer, kein realer Prune-Pfad außer deaktiviertem Jellyfin-Pruning |
| Provisionierungs-Vertrag + Tests | nur Grundlage (Alarm) | `ProvisioningContract` Definition+Test, kein produktiver Aufrufer; unbekannte Felder jetzt fail-closed statt still ignoriert |
| Provisioning-Abdeckung / TRaSH | weit / nur Saat | Abdeckung oben; TRaSH bewusst Saat, kein Zwang (#71) |
| PostgreSQL, Netns-VPN, theme.park, Riesen-Katalog | verworfen | Zero-Container, kein Netns-Zwang, Least Privilege statt Katalog |

## Lücken / Reste

- Host-Beweis: Neuinstallation ohne UI-Klicks auf q958, zweiter
  Provisioning-Lauf mit leerem Plan, AllowedHosts gegen echte Vhosts.
- Sonarr v5 bewusst gewollt (#117), Major-Gate/Backup-Mechanik bleibt Rest.
- Maintainerr erst nach eigenem Entscheid, nicht in diesem Bündel.

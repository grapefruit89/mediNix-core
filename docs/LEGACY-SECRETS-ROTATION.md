---
title: Legacy-Secrets-Rotation (Alt-Repos)
status: active
---

# Legacy-Secrets-Rotation — Register zu Issue #66

Zweck: Nachweis, dass kein Credential aus den öffentlichen Alt-Repos
(`mynixos`: `secrets.yaml` + `.sops.yaml`; `mynixos-v5`: `secrets/`) mehr
gültig ist — oder schriftlich begründet unkritisch. Regel: **Unbekannt =
rotieren, nicht hoffen.**

Dieses Register enthält **nur Kategorien, niemals Werte**: keine Tokens,
keine privaten Schlüssel, keine Fingerprints privater Schlüssel, keine
Host-Domains. Neue Credentials entstehen nur versiegelt
(TPM2/`systemd-creds`, `LoadCredentialEncrypted`) oder als befristeter
root-only-Übergang mit `allowPlainCredentialFilesUntil`-Frist
(521-creds). SOPS/age wird in mediNix-core nicht eingeführt
(`lib/creds.nix`: „No sops-nix, no agenix.“).

## Register

Status-Enum: `unknown` · `rotated` · `revoked` · `proven-invalid` ·
`justified-uncritical`. Jeder Status außer `unknown` verlangt Datum
(`YYYY-MM-DD`) und Beleg (z. B. Kommentar-Link an Issue #66).
Die Zahl der `unknown`-Zeilen darf nur sinken (Ratsche in
`tools/tests/test_legacy_secrets_rotation.py`, Baseline 5).

| Quelle | Kategorie | Prüfweg | Status | Datum | Beleg |
|---|---|---|---|---|---|
| mynixos/secrets.yaml | ssh-keys | Public-Keys gegen authorized_keys aller Hosts + GitHub-SSH-Keys abgleichen, alte entfernen | unknown | | |
| mynixos/secrets.yaml | api-tokens-cloudflare | Gültigkeit nur über Provider-UI/API prüfen, widerrufen/rotieren | unknown | | |
| mynixos/secrets.yaml | passwords | Überall ändern, wo wiederverwendet; alte Werte ungültig machen | unknown | | |
| mynixos/.sops.yaml | sops-age-keys | age-Schlüssel als verbrannt behandeln; entschlüsselt er Aktuelles, alles neu versiegeln | unknown | | |
| mynixos-v5/secrets/ | all-categories | Nur Kategorien inventarisieren, nicht entschlüsseln, keine Werte kopieren | unknown | | |

## Ablauf je Kategorie

1. Kategorien nur lesend inventarisieren (Schlüsselnamen, keine Werte).
2. Gültigkeit über den Prüfweg feststellen, ohne den Wert auszugeben.
3. Noch Gültiges rotieren/widerrufen; neue Werte nur versiegelt ablegen.
4. Status + Datum + Beleg hier eintragen und an Issue #66 kommentieren.
5. Issue #66 erst schließen, wenn 0 Zeilen `unknown` sind.

## Reste (nicht Core)

Die eigentliche Prüfung/Rotation ist Host-/Provider-Arbeit und kann aus
dem Core nicht bewiesen werden. Der Core hält nur Register, Ratsche und
die Prävention (sealed-only, Secret-Scan). Bekannte Lücke: `check_secrets`
in `tools/verify.sh` verbietet `.sops.yaml`, aber noch nicht
`secrets.yaml`/`secrets.yml`/getrackte `secrets/`-Verzeichnisse —
Erweiterung als Folge-Push nach Merge von PR #262 (ändert `verify.sh`).

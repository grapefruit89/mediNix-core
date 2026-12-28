---
title: Dienstmodul-Muster (Grundstein, ungetestet)
status: draft
type: architecture
date: 2026-12-21
issue: 27
summary: "Grundstein für ein einheitliches Dienstmodul-Muster (Blueprint, Template, Checkliste, Anti-Patterns) aus 551-jellyfin.nix; ungetestet, Messung/Verifikation später."
---

# Dienstmodul-Muster (Grundstein, ungetestet)

> **Status:** Grundstein / Entwurf 2026-12-21 aus Issue #27.
> Abgeleitet aus der Review von `5-medinix-core/55-core/551-jellyfin.nix`, den
> zentralen Bausteinen (`lib/framework.nix`, `lib/service-contract.nix`,
> `lib/service-factory.nix`, `lib/arr-factory.nix`, `lib/creds.nix`,
> `lib/gpu.nix`) und dem LLM-Review. **Noch nicht gegen den Repo-Contract
> evaluiert, keine Tests/Messungen gelaufen.** Vor verbindlicher Nutzung:
> gegen Contract prüfen, Links/Karten/Doku-Gates nachziehen.

## 1. Blueprint: neun Abschnitte je Dienstmodul

1. **Dateikopf & Frontmatter:** `NNN-name.nix` im richtigen Dekadenordner;
   Dateiname, `id`, `provides`, Manifest-Schlüssel und `num` müssen zusammenpassen;
   Auth-Kette und begründete Ausnahmen direkt unter dem Kopf dokumentieren.
2. **Optionen & lokale Namen:** `medinix.<name>.enable` per `mkEnableOption`
   (Standard aus), nur fachliche Optionen ergänzen; `package` nur bei eigener
   Unit als typisiertes Override. `cfg` = Optionen, `meta` = aufgelöstes Manifest;
   `name`/`num` einmal binden, keine zweite Identität anlegen.
3. **Manifest & Dienstvertrag:** erster Block in `lib.mkMerge`, **immer sichtbar**
   (auch bei deaktiviertem Dienst): `enable`, `num`, `unitName`, `transport`,
   `stateMode`, `realization`, `hardeningProfile`, `accessGroup`, `wanAllowed`
   (zunächst `false`), `authMode`; `ui`/`monitoring`/`ops`/`sources`.
   `accessGroup` steuert Routing, nicht Authentifizierung; Caddy 511 bekommt keine
   Dienstnamen-Sonderfälle.
4. **Identität, Port & Transport:** `medinix.ports.<name>` im Modul deklarieren,
   Default ausschließlich aus `(fw.deriveIdentity name num).derivedPort`; niemals
   aus `meta.port` zurücklesen. Effektive Werte nur aus `meta`. TCP an
   `meta.ip`/`meta.port`, UDS über `socketPath`/`udsPath`/`udsUrl`, `none` ohne
   Listener.
5. **Aktivierung & Assertions:** zweiter Block `lib.mkIf cfg.enable` kapselt alle
   Laufzeiteffekte; globale Katalogprüfungen bleiben unabhängig. Lokale Assertions
   prüfen Auth, Mounts, Geräte, effektive Unit; Meldungen mit
   `[mediNix/NNN-name]` und konkreter Abhilfe. Nicht evaluierbare Tatsachen beim
   Start prüfen.
6. **Benutzer, Gruppen & State:** 501 besitzt User/UPG; Zusatzgruppen nur bei Bedarf
   im Manifest; `stateDir` per tmpfiles mit minimalen Rechten und
   `RequiresMountsFor`; `CacheDirectory` für Cache; `runtimeDir` nur laut
   Ableitung; stateless ohne persistente Verzeichnisse.
7. **Systemd & Sandbox:** Unit unter `meta.unitName`; Profil aus 503 mit
   `lib.mkMerge` und lokalen Ausnahmen verbinden; effektive Listen prüfen
   (Allow-Einträge addieren sich); Bind-Adresse in der Anwendung setzen;
   `SocketBindDeny`-Baseline und IP-Filter separat prüfen; nur State schreibbar,
   Eingaben read-only; GPU-Geräte/-Gruppen nur bei Bedarf.
8. **Credentials & Seeds:** verschlüsselte Laufzeitreferenz statt Secret oder
   Nix-Pfadliteral; `LoadCredentialEncrypted` nur in der lesenden Unit; Quellspeicher
   ausblenden; Seeds im Store nur mit öffentlichen Werten; Erststart und spätere
   Migration trennen; Besitz/Modus/bestehende Dateien respektieren.
9. **Provisioning & Betrieb:** nach Readiness liest ein separater Provisioner den
   Ist-Zustand per REST und wendet nur verwaltete Differenzen an;
   `arr-provision`/`jellyfin_setup.py` sind Beispiele, keine allgemeine Hook-API;
   keine SQL-Schreibzugriffe, keine impliziten Löschungen; zweiter Lauf ohne Diff
   und Fehlerfall (fehlende Credentials) testen.

## 2. Template-Gerüst (ungetestet, Platzhalter)

```nix
# ---
# id: "name"
# kind: module
# num: NNN
# title: "TODO"
# status: active
# anchors: ["least-privilege", "separation-of-concerns"]
# upstream: "TODO"
# changelog: "TODO"
# version_source: "nixpkgs"
# provides: ["name"]
# package: "TODO"
# ---
# TODO: Auth-Kette, Schreibgrenzen und Bootstrap dokumentieren.
{ config, lib, pkgs, ... }:
let
  name = "TODO";
  num = throw "TODO: NNN als Zahl einsetzen";
  cfg = config.medinix.${name};
  meta = config.medinix.manifest.${name};
  fw = import ../lib/framework.nix { inherit lib; };
  # Weitere zentrale Bausteine nur bei Bedarf importieren:
  # profiles = import ../50-foundation/503-policies.nix { inherit lib; };
  # creds = import ../lib/creds.nix { inherit lib; };
  inherit (meta) ip port stateDir;
in
{
  options.medinix.${name} = {
    enable = lib.mkEnableOption name;
    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.${name};
      description = "Paket für ${name}.";
    };
  };
  options.medinix.ports.${name} = lib.mkOption {
    type = lib.types.port;
    default = (fw.deriveIdentity name num).derivedPort;
    description = "TCP-Port für ${name}.";
  };

  config = lib.mkMerge [
    {
      medinix.manifest.${name} = {
        inherit num;
        inherit (cfg) enable;
        unitName = name;
        transport = "tcp";
        stateMode = "stateful";
        realization = "module";
        hardeningProfile = throw "TODO: Profil aus 503";
        accessGroup = throw "TODO: Routinggruppe";
        wanAllowed = false;
        authMode = throw "TODO: Auth-Kette";
        ui = { title = name; }; # TODO: laut Contract ergänzen
        monitoring = {
          inherit (cfg) enable;
          type = "http";
          healthPath = throw "TODO: echte Readiness-Route";
          expectedStatus = 200;
        };
        ops = throw "TODO: Priorität, Budget, Hinweise";
        sources = throw "TODO: Upstream, Repo, Tests, API";
      };
    }
    (lib.mkIf cfg.enable {
      assertions = [
        # TODO: lokale Auth-, Mount-, Schreib- und Port-Bind-Invarianten prüfen.
      ];
      systemd.tmpfiles.rules = [ "d '${stateDir}' 0750 ${name} ${name} -" ];
      systemd.services.${meta.unitName} = {
        wantedBy = [ "multi-user.target" ];
        unitConfig.RequiresMountsFor = [ stateDir ];
        serviceConfig = {
          User = name;
          Group = name;
          UMask = "0002";
          ExecStart = throw "TODO: lib.getExe cfg.package + echte Flags für ip, port, stateDir";
          ReadWritePaths = [ stateDir ];
          # Profil aus 503 (Hardening, SocketBindDeny, ggf. IP-Policy) mergen.
          # LoadCredentialEncrypted nur an den Verbraucher; InaccessiblePaths für creds.storeDir.
        };
      };
      # TODO: separaten Provisioner nach Readiness per REST abgleichen lassen.
    })
  ];
}
```

## 3. Checkliste (jedes neue Dienstmodul)

- [ ] Nummer, Dekade, Dateiname und Frontmatter sind konsistent.
- [ ] Deaktiviert im Manifest sichtbar, ohne modulspezifische Laufzeiteffekte.
- [ ] `ui`, `monitoring`, `ops`, `sources` gegen den Contract geprüft.
- [ ] Ableitungen zentral bezogen; Port-Override und Transport getestet.
- [ ] Auth-Kette, WAN-Grenze und negativer Zugriffstest nachgewiesen.
- [ ] UPG, Gruppen, Mounts und minimale Schreibrechte geprüft.
- [ ] Effektive Sandbox, Geräte- und Netzwerkregeln getestet.
- [ ] Credentials nur zur Laufzeit an den Verbraucher; Quellspeicher ausgeblendet.
- [ ] Erststart, Neustart und idempotenter REST-Abgleich ohne Datenverlust getestet.
- [ ] Formatierung, LSP, Flake-Checks und vollständige Verifikation bestanden.

## 4. Anti-Patterns mit mechanischer Gegenprobe

1. **Zweite Quelle der Wahrheit:** lokale Portformeln/UIDs/Pfade oder Dienstnamen in
   Caddy. Gegenprobe: Frontmatter/Identität abgleichen, Port-Override bis Listener
   und Proxy verfolgen.
2. **Manifest hinter `mkIf`:** deaktivierte Dienste verschwinden oder hinterlassen
   laufende Units. Gegenprobe: Evaluation mit `enable = false`: Manifest vorhanden,
   keine modulspezifischen Laufzeiteffekte.
3. **Offene Sandbox durch Listen-Merge:** breite Profilfreigaben bleiben trotz enger
   lokaler Listen aktiv. Gegenprobe: effektive Unit prüfen; unerlaubten Bind,
   anonymen Zugriff und Schreibversuch auf Eingaben negativ testen.
4. **Secrets im Store:** Passwörter in `writeText`, `ExecStart`, Env. Gegenprobe:
   nur Laufzeitreferenzen zulassen; Testwert in Store-Ausgaben suchen; fehlendes
   Pflicht-Credential muss Startfehler sein.
5. **Destruktiver Abgleich:** blinde Seed-Überschreibung, SQL-Updates oder Löschen
   fremder Objekte. Gegenprobe: Provisioner zweimal gegen Testbestand; zweiter Lauf
   ohne Diff; fremde Nutzer/Bibliotheken/Plugins bleiben erhalten.

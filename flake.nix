# ---
# id: "flake"
# title: "mediNix-core Flake — Outputs, Checks, DevShell"
# domain: 50
# folder: "."
# status: active
# kind: root-config
# complexity: 5
# last_reviewed: 2026-10-15
# links:
#   adr: ADR-0000
# ---
{
  description = "mediNix-core — Portable NixOS Media Stack Module";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
    # 556 DroppedNeedle verlangt rust-version 1.100; nixpkgs liefert 1.99.1.
    # Der Overlay wird NUR fuer dieses eine Paket angewandt und nutzt bewusst
    # `stable.latest` statt einer fest verdrahteten Rust-Version.
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      flake-utils,
      rust-overlay,
      ...
    }:
    let
      overlay = _: _: { }; # Zukünftige Pakete hier

    in
    {
      # Das Hauptprodukt: importierbar als nixosModules.default
      nixosModules.default = {
        key = "medinix-core-default";
        imports = [
          ./5-medinix-core
          { _module.args.self = self; }
        ];
      };
      nixosModules.mediNix = self.nixosModules.default; # Alias für Abwärtskompatibilität

      # ── Headless WLAN-SSH-USB-Installer (509-installer) ────────────────
      # Bundelt default + image/repart.nix; so bleibt default frei von
      # image.repart (mediNix-zero-side-effects bei role = "none").
      nixosModules.installer = {
        imports = [
          self.nixosModules.default
          (
            { modulesPath, ... }:
            {
              imports = [ (modulesPath + "/image/repart.nix") ];
            }
          )
        ];
        medinix.installer.enable = nixpkgs.lib.mkDefault true;
      };

      # ── Rollen-Presets (504-roles) ──────────────────────────────────────
      # Alle importieren nixosModules.default und setzen nur medinix.role
      # per mkDefault — ein expliziter Wert im Host-Wrapper gewinnt.
      nixosModules.minimal = {
        imports = [ self.nixosModules.default ];
        medinix.role = nixpkgs.lib.mkDefault "minimal";
      };
      nixosModules.server = {
        imports = [ self.nixosModules.default ];
        medinix.role = nixpkgs.lib.mkDefault "server";
      };
      nixosModules.player = {
        imports = [ self.nixosModules.default ];
        medinix.role = nixpkgs.lib.mkDefault "player";
      };
      nixosModules.observer = {
        imports = [ self.nixosModules.default ];
        medinix.role = nixpkgs.lib.mkDefault "observer";
      };

      # Generisches Installer-Image ohne Host-Daten; eigene Presets/Schluessel
      # kommen ueber lib.mkInstallerSystem oder die MEDINIX_CFG-Partition.
      nixosConfigurations.installer = self.lib.mkInstallerSystem { };

      overlays.default = overlay;

      # ── Generische Host-/Installer-Helfer (Engine im Core, Daten im Host) ──
      lib.mkHost =
        {
          system ? "x86_64-linux",
          modules ? [ ],
          extraSpecialArgs ? { },
        }:
        nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = {
            inputs = {
              mediNix-core = self;
            };
          }
          // extraSpecialArgs;
          modules = [ self.nixosModules.default ] ++ modules;
        };

      lib.mkInstallerSystem =
        {
          system ? "x86_64-linux",
          authorizedKeys ? [ ],
          presets ? { },
          extraModules ? [ ],
        }:
        nixpkgs.lib.nixosSystem {
          inherit system;
          modules = [
            self.nixosModules.installer
            {
              system.stateVersion = "26.05";
              medinix.installer.authorizedKeys = authorizedKeys;
              medinix.installer.presets = presets;
            }
          ]
          ++ extraModules;
        };

      lib.mkHostTooling =
        {
          pkgs,
          nixosConfigurations,
          hosts,
          flakeRef ? ".",
          installerImageAttr ? ".#packages.x86_64-linux.installer-img",
        }:
        import ./packages/hostctl {
          inherit
            pkgs
            nixosConfigurations
            hosts
            flakeRef
            installerImageAttr
            ;
          lib = nixpkgs.lib;
          framework = import ./5-medinix-core/lib/framework.nix { inherit (nixpkgs) lib; };
        };
    }
    // flake-utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        inherit (nixpkgs) lib;
        installerSystem = self.lib.mkInstallerSystem { inherit system; };

        # ── Prüfkonfiguration: evaluiert mediNIX-core ohne echte Hardware ──
        # (Die Ratsche: jeder attribute-missing / Typ-Fehler bricht nix flake check)
        nixosConfigurations.check = lib.nixosSystem {
          inherit system;
          modules = [
            self.nixosModules.default
            {
              medinix.enable = true;
              # Fail-closed: landing (default on) + ingress need a real trust
              # boundary, so trustedCidrs is mandatory.
              medinix.ingress.trustedCidrs = [
                "10.0.0.0/8"
                "192.168.0.0/16"
              ];
              boot.loader.grub.enable = false;
              fileSystems."/" = {
                device = "none";
                fsType = "tmpfs";
              };
              system.stateVersion = "24.11";
              nixpkgs.config.allowUnfree = true;
            }
            testHostAccess
          ];
        };

        # Dezimalrahmen-Enforcer (ADR-0000): Projektziffer 5, 3-stellige Ordner,
        # keine Duplikate. Nix-native Variante (kein bash grep).
        decimalFrameworkCheck =
          let
            entries = builtins.readDir ./5-medinix-core;
            isModule = name: type: type == "directory" && builtins.match "^[0-9]{2}-.*" name != null;
            folders = builtins.attrNames (lib.filterAttrs isModule entries);
            number = name: lib.toInt (builtins.head (builtins.match "^([0-9]{2})-.*" name));
            numbers = map number folders;
            violations = lib.filter (v: v != null) (
              map (
                name:
                let
                  num = number name;
                  project = num / 10;
                  problems = lib.concatStringsSep ", " (
                    lib.optional (project != 5) "fuehrende Ziffer ${toString project} != 5"
                  );
                in
                if problems == "" then null else "${name}: ${problems}"
              ) folders
            );
            # Ordner-Rollen-Isomorphie (ADR-0000 §2/§3): die Dekade der Dateinummer
            # muss zur Dekade des Ordners passen (53-ingestion -> 53x). Die
            # Rollen-NAMEN im ADR sind bewusst nicht mit den Ordnernamen identisch
            # (Dekade 3 = "Ingestion" vs. Ordner "53-ingestion"), deshalb wird nur
            # die ZAHL geprueft. Slot 0 (Block-ID, kein Daemon) prueft der Contract.
            decadeOf = (import ./5-medinix-core/lib/framework.nix { inherit lib; }).decadeOf;
            fileViolations = lib.flatten (
              map (
                name:
                let
                  nn = number name;
                  decade = nn - (nn / 10) * 10;
                  files = builtins.attrNames (builtins.readDir (./5-medinix-core + "/${name}"));
                  ids = map (f: lib.toInt (builtins.head (builtins.match "^([0-9]{3})-.*" f))) (
                    builtins.filter (f: builtins.match "^[0-9]{3}-.*\\.nix$" f != null) files
                  );
                  wrong = builtins.filter (n: decadeOf n != decade) ids;
                in
                map (
                  n:
                  "${name}/${toString n}-*.nix: Datei-Dekade ${toString (decadeOf n)} != Ordner-Dekade ${toString decade}"
                ) wrong
              ) folders
            );
            errors =
              violations
              ++ fileViolations
              ++ lib.optional (
                lib.length numbers != lib.length (lib.unique numbers)
              ) "doppelte Nummern in den Modulordnern";
          in
          if errors == [ ] then
            pkgs.runCommand "decimal-framework-ok" { } "echo 'ADR-0000 Dezimalrahmen eingehalten' > $out"
          else
            throw ("ADR-0000 (Dezimalrahmen) verletzt:\n  " + lib.concatStringsSep "\n  " errors);

        mkCheck =
          name: deps: script:
          pkgs.runCommand "check-${name}" { nativeBuildInputs = deps pkgs; } ''
            cd ${self}
            ${script}
            touch $out
          '';

        # Baut ein vollstaendiges Host-Beispiel aus
        # 5-medinix-core/host-examples/ in einer NixOS-Eval. Ohne diesen Check
        # verrottet ein
        # Beispiel still: am 2026-11-07 scheiterte simple.nix an zwei
        # Assertions, die erst nach dem letzten Beispiel-Update entstanden
        # waren, und niemand merkte es.
        # mergerfs-tiering.nix und 5xx-service.example.nix sind bewusst nicht
        # dabei: das eine ist host-seitig, das andere eine Vorlage.
        # `extra` erlaubt es, einen einzelnen Options-Zweig zu erzwingen
        # (z. B. eine andere GPU-Vendor) ohne eine zweite Beispieldatei.
        exampleBase = {
          boot.loader.grub.enable = false;
          fileSystems."/" = nixpkgs.lib.mkDefault {
            device = "none";
            fsType = "tmpfs";
          };
          swapDevices = nixpkgs.lib.mkDefault [ ];
          system.stateVersion = "24.11";
          nixpkgs.config.allowUnfree = true;
        };

        mkExampleSystem =
          path: extra:
          (lib.nixosSystem {
            inherit system;
            specialArgs = {
              inputs = {
                mediNix-core = self;
              };
            };
            modules = [
              path
              extra
              exampleBase
              testHostAccess
            ];
          });

        mkExampleCheck = path: (mkExampleSystem path { }).config.system.build.toplevel;

        # Test-Credential fuer die Pruefkonfigurationen. Nutzt bewusst den
        # SUPPORTED Weg `medinix.security.loginKeys` (L-047) statt direkt
        # users.users.root zu schreiben: die Option ist im eigenen Flake damit
        # "dogfooded", und der Sonderfall faellt weg. Der Key ist synthetisch
        # und wird nie auf einem echten System verwendet.
        testHostAccess = {
          medinix.security.loginKeys = [
            "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIB0medinixPruefKeyNichtEchtGenutzt check@mediNix"
          ];
        };

        baseModules = extra: [
          self.nixosModules.default
          {
            medinix.enable = true;
            medinix.sabnzbd.allowUnconfinedEgress = lib.mkDefault true;
            boot.loader.grub.enable = false;
            fileSystems."/" = {
              device = "none";
              fsType = "tmpfs";
            };
            system.stateVersion = "24.11";
            # Stack packages (e.g. unrar via sabnzbd) are unfree; check configs
            # only need to evaluate, not to be redistributed.
            nixpkgs.config.allowUnfree = true;
          }
          testHostAccess
          extra
        ];

        # Negative test WITH reason: the specific assertion (matched by a message
        # substring) must be present AND evaluate to false. Guards against a test
        # that goes green for the wrong cause (e.g. a broken option, not the
        # security invariant under test).
        expectAssertion =
          name: msgNeedle: extra:
          let
            asrt =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules extra;
              }).config.assertions;
            hit = lib.findFirst (a: !a.assertion && lib.hasInfix msgNeedle a.message) null asrt;
          in
          if hit == null then
            throw "Negative test ${name}: assertion containing '${msgNeedle}' not found."
          else if hit.assertion then
            throw "Negative test ${name}: assertion '${msgNeedle}' evaluated true (not enforced)."
          else
            pkgs.runCommand "negative-${name}-ok" { } "echo 'ok: ${name} fired for the right reason' > $out";

        expectMinimalAssertion =
          name: msgNeedle: extra:
          let
            asrt =
              (lib.nixosSystem {
                inherit system;
                modules = [
                  self.nixosModules.minimal
                  {
                    boot.loader.grub.enable = false;
                    fileSystems."/" = {
                      device = "none";
                      fsType = "tmpfs";
                    };
                    system.stateVersion = "24.11";
                    nixpkgs.config.allowUnfree = true;
                  }
                ]
                ++ lib.toList extra;
              }).config.assertions;
            hit = lib.findFirst (a: !a.assertion && lib.hasInfix msgNeedle a.message) null asrt;
          in
          if hit == null then
            throw "Negative test ${name}: assertion containing '${msgNeedle}' not found."
          else
            pkgs.runCommand "negative-${name}-ok" { } "echo 'ok: ${name} fired for the right reason' > $out";

        manifestJson =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  medinix.ingress.auth.mode = "forward-auth";
                  medinix.ingress.auth.forwardAuthUpstream = "http://127.0.0.1:5170";
                  medinix.authProxyPresent = true;
                  medinix.sonarr.enable = true;
                  medinix.radarr.enable = true;
                  medinix.readarr.enable = true;
                  medinix.lidarr.enable = true;
                  medinix.prowlarr.enable = true;
                  medinix.sabnzbd.enable = true;
                  medinix.jellyfin.enable = true;
                  medinix.jellyfin.sso.enable = true;
                  medinix.jellyfin.adminPasswordCredential = "/var/lib/credstore.encrypted/jellyfin.cred";
                  medinix.audiobookshelf.enable = true;
                  medinix.navidrome.enable = true;
                  medinix.seerr.enable = true;
                  medinix.pocketId.enable = true;
                  # RT-2: exposure defaultet auf "idp"; diese Fixture stellt einen
                  # fertig gebootstrappten Stack dar, also ist die Ack gesetzt.
                  medinix.pocketId.setupCompleted = true;
                  medinix.pocketId.encryptionKeyCredential = "/var/lib/credstore.encrypted/pocket-id-encryption.cred";
                  medinix.gatus.enable = true;
                  medinix.overlook.enable = true;
                  medinix.observability.ntfy.enable = true;
                };
              }).config;
          in
          pkgs.writeText "medinix-manifest.json" (builtins.toJSON (c.medinix.manifest or { }));

        # Gemeinsame Voll-Stack-Belegung: die Ratsche UND der
        # Port-Verdrahtungs-Check nutzen DIESELBE Belegung - zwei Listen
        # wuerden unweigerlich auseinanderdriften.
        stackConfig = {
          medinix.domain = "example.com";
          medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
          medinix.ingress.auth.mode = "forward-auth";
          medinix.ingress.auth.forwardAuthUpstream = "http://127.0.0.1:5170";
          medinix.authProxyPresent = true;
          medinix.sonarr.enable = true;
          medinix.radarr.enable = true;
          medinix.readarr.enable = true;
          medinix.lidarr.enable = true;
          medinix.prowlarr.enable = true;
          medinix.sabnzbd.enable = true;
          medinix.jellyfin.enable = true;
          medinix.jellyfin.sso.enable = true;
          medinix.audiobookshelf.enable = true;
          medinix.navidrome.enable = true;
          medinix.gatus.enable = true;
          medinix.overlook.enable = true;
          medinix.seerr.enable = true;
          medinix.observability.ntfy.enable = true;
          # 2026-10-15 ergaenzt: diese sechs Dienste fehlten in der Ratsche und
          # waren damit eine Blindstelle (Eigentum, Optionen, Units ungeprueft).
          medinix.pocketId.enable = true;
          # RT-2: siehe oben — der Voll-Stack ist gebootstrappt.
          medinix.pocketId.setupCompleted = true;
          medinix.pocketId.encryptionKeyCredential = "/var/lib/credstore.encrypted/pocket-id-encryption.cred";
          medinix.maintenance.recyclarr.enable = true;
          medinix.diskHealth.enable = true;
          # 2026-10-15 (Teil 2): diese Units existierten im Stack GAR NICHT und waren
          # damit ungeprueft (gemessen: mediNix-*, acme-*, cloudflare-ddns fehlten in
          # der Unit-Liste). 513 baut nur im Modus "standalone" eine Unit; 514 nur mit
          # acmeHost; die Maintenance-Units nur mit ihrem jeweiligen Flag.
          medinix.dns.mode = "standalone";
          medinix.ingress.tls.acmeHost = "example.com";
          medinix.ingress.tls.acmeCredential = "/var/lib/credstore.encrypted/cf-acme.cred";
          medinix.maintenance.sqliteOptimize.enable = true;
          medinix.maintenance.provisioning.enable = true;
          medinix.maintenance.updateNotifier.enable = true;
          medinix.maintenance.backup.enable = true;
          medinix.maintenance.backup.repository = "/var/backup/mediNix";
          medinix.maintenance.backup.passwordCredentialPath = "/var/lib/credstore.encrypted/restic.cred";
          medinix.orphanCleanup.enable = true;
          medinix.observability.runtimeGuard = true;
          # 516 CrowdSec: Engine liest caddy-media aus dem journald; der Bouncer
          # schreibt nur, wenn der Host die Firewall verwaltet (Assertion in 516).
          medinix.crowdsec.enable = true;
          # #236 transition: the check host mirrors q958's root-only plain
          # credential files; sealed/TPM2 remains the end state.
          medinix.security.allowPlainCredentialFiles = true;
          medinix.security.allowPlainCredentialFilesUntil = "2027-03-31";
          medinix.hostIntegration.nftables = "managed";
          medinix.dns.ddns = {
            enable = true;
            zone = "example.com";
            cloudflareTokenCredential = "/var/lib/credstore.encrypted/cf-ddns.cred";
          };
          # First-Run-Acks: dieser Check prueft das Eigentum an users.users.<dienst>,
          # nicht die Inbetriebnahme (Muster wie 5-medinix-core/50-foundation/506-smoke-tests.nix).
          medinix.jellyfin.adminPasswordCredential = "/var/lib/credstore.encrypted/jellyfin.cred";
          medinix.navidrome.setupCompleted = true;
          medinix.audiobookshelf.setupCompleted = true;
          medinix.manifest.seerr.allowUnauthenticated = true;
          medinix.mover = {
            enable = true;
            stagingDir = "/var/tmp/medinix-staging/movies";
            archiveDir = "/var/tmp/medinix-archive/movies";
          };
        };

        stackNixos = lib.nixosSystem {
          inherit system;
          modules = baseModules stackConfig;
        };

        # Frameband (ADR-0000 §4): Fremd-Konten im Band sharedGid..+999.
        # Einzige gepinnte Ausnahme (Issue #43): der CrowdSec-Firewall-
        # Bouncer ist ein mediNix-Systemkonto, aber kein Manifest-Dienst -
        # 516 traegt bereits das Engine-Manifest (dendritic Artikel I: ein
        # Dienst pro Datei) und die 51er-Dekade hat kein freies Blatt
        # (511-519 belegt). Seine Identitaet leitet 516 per deriveIdentity
        # mit Slot 519 ab. Die Ausnahme gilt deshalb nur fuer exakt diesen
        # Namen mit exakt dieser UID als Systemkonto; jede Abweichung
        # bleibt ein Fremd-Konto (Negativtest unten).
        framebandDf = import ./5-medinix-core/lib/framework.nix { inherit lib; };
        framebandLo = framebandDf.sharedGid;
        framebandHi = framebandLo + 999;
        framebandPinnedAuxAccounts = {
          crowdsec-firewall-bouncer = (framebandDf.deriveIdentity "crowdsec-firewall-bouncer" 519).uid;
        };
        framebandForeignOf =
          c:
          let
            legit =
              lib.attrNames (c.medinix.factoryUnits or { })
              ++ lib.attrNames (c.medinix.exporters or { })
              ++ lib.attrNames (c.medinix.manifest or { });
            isPinnedAux =
              n: u: (framebandPinnedAuxAccounts.${n} or null) == (u.uid or null) && (u.isSystemUser or false);
          in
          lib.attrNames (
            lib.filterAttrs (
              n: u:
              (u.uid or null) != null
              && u.uid >= framebandLo
              && u.uid <= framebandHi
              && !(lib.elem n legit)
              && !isPinnedAux n u
            ) (c.users.users or { })
          );
      in
      {
        # mediNIX Health CLI (Build-Zeit aus dem Manifest generiert)
        packages.medinix =
          let
            derivedServices = (import ./5-medinix-core/lib/framework.nix { inherit lib; }).deriveServices (
              stackNixos.config.medinix.manifest or { }
            );
          in
          pkgs.callPackage ./packages/medinix-cli {
            inherit lib;
            registryJson = builtins.toJSON derivedServices;
          };

        # Generisches Installer-Image (USB-Stick; Rolle/Host waehlt das Menue).
        packages.installer-img = installerSystem.config.system.build.image;

        # Declarative API provisioning for the media stack (from old repo)
        packages.arr-provision = pkgs.callPackage ./packages/arr-provision/default.nix { };
        packages.jellyfin-delete-sync = pkgs.callPackage ./packages/jellyfin-delete-sync/default.nix { };

        # 556 DroppedNeedle — Musik-Request-Portal (Rust/Axum + SQLite + SvelteKit).
        # Toolchain NUR hier: rust-overlay `stable.latest`, der Rest des Flakes
        # bleibt bei nixpkgs (Begruendung im Paket-Header).
        packages.droppedneedle = pkgs.callPackage ./packages/droppedneedle {
          rustToolchain = (pkgs.extend (import rust-overlay)).rust-bin.stable.latest.default;
          inherit (pkgs) makeRustPlatform;
        };

        # 555 ReadMeABook — Hoerbuch-Request-Portal (Next.js + Prisma + PostgreSQL).
        packages.readmeabook = pkgs.callPackage ./packages/readmeabook { };

        # Overlook — Homelab-Dashboard (Go, ein Binary; Modul 589)
        packages.overlook = pkgs.callPackage ./packages/overlook { };

        # medinix-ops — statischer Go-Systemkleber (Grundstein, Issue #20)
        packages.medinix-ops = pkgs.callPackage ./packages/medinix-ops/default.nix { };

        # medinix-ops Unit-Tests (buildGoModule fuehrt go test im Build aus)
        checks.medinix-ops = pkgs.callPackage ./packages/medinix-ops/default.nix { };

        # arr-provision Unittests (verifiziert API-Reactor und Provisioning-Logik)
        checks.arr-provision = (pkgs.callPackage ./packages/arr-provision/default.nix { }).passthru.tests;
        checks.jellyfin-delete-sync =
          (pkgs.callPackage ./packages/jellyfin-delete-sync/default.nix { }).passthru.tests;

        # ── Ratsche: evaluiert das gesamte Modul mit allen Optionen ─────────
        # Fängt jeden attribute-missing / Typ-Fehler sofort (z.B. falscher
        # Registry-Key, falscher Options-Pfad) — vor dem ersten Deploy.
        # ── nixmeta-Check: der YAML-Header JEDER .nix-Datei (ADR-00-nixmeta-v3) ──
        # Ratsche mit dokumentiertem Scope: erzwungen werden Header, YAML-Gueltigkeit
        # und die Kernfelder id/title/domain/last_reviewed plus die objektiv
        # ableitbaren Regeln. folder/status/complexity/links.adr werden geprueft,
        # sofern vorhanden (siehe tools/checks/nixmeta.py).
        # D5-Ratsche (Issue #11): media-Gruppe nur bei needsSharedGroup=true.
        checks.mediNix-media-group-least-privilege =
          let
            c = stackNixos.config;
            hasMedia = n: builtins.elem "media" (c.users.users.${n}.extraGroups or [ ]);
            manifest = c.medinix.manifest;
            needs = n: manifest.${n}.needsSharedGroup or false;
            expected = [
              "sonarr"
              "radarr"
              "readarr"
              "lidarr"
              "sabnzbd"
              "jellyfin"
              "audiobookshelf"
              "navidrome"
            ];
            forbidden = [
              "prowlarr"
              "seerr"
              "ntfy"
              "gatus"
              "overlook"
              "pocket-id"
            ];
            expectedNeeds = expected ++ [
              "readmeabook"
              "droppedneedle"
            ];
            forbiddenNeeds = forbidden ++ [
              "jellyfin-delete-sync"
              "caddy"
              "blocky"
              "crowdsec"
              "cloudflare-dns"
            ];
            missing = builtins.filter (n: !hasMedia n) expected;
            leaked = builtins.filter hasMedia forbidden;
            missingNeeds = builtins.filter (n: !(needs n)) expectedNeeds;
            leakedNeeds = builtins.filter needs forbiddenNeeds;
          in
          if missing == [ ] && leaked == [ ] && missingNeeds == [ ] && leakedNeeds == [ ] then
            pkgs.runCommand "media-group-least-privilege-ok" { } "echo ok > $out"
          else
            throw "D5 verletzt: fehlend=${builtins.toJSON missing} unerlaubt=${builtins.toJSON leaked} flagsFehlend=${builtins.toJSON missingNeeds} flagsUnerlaubt=${builtins.toJSON leakedNeeds}";

        # D4/D6 Negative-Tests (Issue #11): Assertions muessen fuer den richtigen
        # Grund feuern.
        checks.mediNix-negative-foreign-uid = expectAssertion "foreign-uid" "[D4 UID-Band]" {
          users.users.fremd = {
            isNormalUser = true;
            uid = 551 * 10;
          };
        };

        checks.mediNix-negative-raw-capability = expectAssertion "raw-capability" "[D6 Capabilities]" {
          medinix.sonarr.enable = true;
          systemd.services.sonarr.serviceConfig.CapabilityBoundingSet = [ "CAP_NET_ADMIN" ];
        };

        checks.nixmeta-check =
          mkCheck "nixmeta" (pkgs: [ (pkgs.python3.withPackages (ps: [ ps.pyyaml ])) ])
            ''
              python3 -B tools/checks/nixmeta.py nixmeta
            '';

        # ── Unit-Skripte wirklich BAUEN (nicht nur auswerten) ────────────────
        # `writeShellApplication` laesst shellcheck laufen — aber nur beim BAUEN.
        # `nix flake check --no-build` ist blind dafuer: am 2026-10-15 war lokal
        # 47/0 gruen und die CI rot (SC2050 in 583-runtime-guard, s. L-036).
        # Dieser Check referenziert die Skript-Werte der Units; ihr String-KONTEXT
        # zieht die writeShellApplication-Derivationen als Build-Eingaben mit.
        # Etwas Sekunden statt eines kompletten Systembaus — und deckt genau die
        # Klasse ab, die sonst erst die CI findet.
        checks.mediNix-unit-scripts =
          let
            c = stackNixos.config;
            valuesOf =
              n:
              builtins.filter builtins.isString [
                (c.systemd.services.${n}.serviceConfig.ExecStart or null)
                (c.systemd.services.${n}.script or null)
                (c.systemd.services.${n}.preStart or null)
                (c.systemd.services.${n}.postStart or null)
                (c.systemd.services.${n}.preStop or null)
                (c.systemd.services.${n}.postStop or null)
                (c.systemd.services.${n}.reload or null)
              ];
            values = builtins.concatMap valuesOf (builtins.attrNames c.systemd.services);
            storePaths = builtins.filter (v: lib.hasPrefix "/nix/store/" v) values;
          in
          if storePaths == [ ] then
            throw "mediNix-unit-scripts: keine Skript-Derivationen gefunden - der Check waere wirkungslos."
          else
            pkgs.runCommand "unit-scripts-ok" { } ''
              # Jede Zeile macht ein referenziertes Skript zur Build-Eingabe und
              # baut es damit (shellcheck!). Nur Store-Pfade: reine Kommandos wie
              # `chgrp ... /etc/resolv.conf` haben keinen Kontext.
              ${lib.concatMapStringsSep "\n" (
                v: "printf '%s\\n' ${lib.escapeShellArg (toString v)} > /dev/null"
              ) storePaths}
              printf 'ok: %s Skript-Werte gebaut (Units der Voll-Stack-Belegung)\n' "${toString (builtins.length storePaths)}" > $out
            '';

        checks.nixos-check = nixosConfigurations.check.config.system.build.toplevel;
        checks."hosts/check" = nixosConfigurations.check.config.system.build.toplevel;
        checks.vm-fast =
          (import ./tests/vm {
            inherit pkgs;
            inputs = { inherit self; };
          }).fast;
        checks.vm-long =
          (import ./tests/vm {
            inherit pkgs;
            inputs = { inherit self; };
          }).long;
        checks.smoke-test =
          (import ./tests/vm {
            inherit pkgs;
            inputs = { inherit self; };
          }).long;

        # Beispiel-Ratsche: beide vollstaendigen Host-Beispiele muessen bauen.
        checks."mediNix-example-simple" = mkExampleCheck ./5-medinix-core/host-examples/simple.nix;
        checks."mediNix-example-vpn" = mkExampleCheck ./5-medinix-core/host-examples/vpn-confinement.nix;

        # Blanko-Host-Vorlage (5-medinix-core/host-examples/host-template.nix): der Copy-Paste-Einstieg
        # fuer echte Hosts muss bauen. Gebaut wird der Default-Zustand
        # (vendor = "none", Headless); die uebrigen GPU-Zweige deckt die
        # Matrix unten ab, ohne fuenf vollstaendige Systeme zu bauen.
        checks."mediNix-example-host-template" =
          mkExampleCheck ./5-medinix-core/host-examples/host-template.nix;

        # Anonyme Rollen-Fixtures: Server-, Player- und Observer-Beispiel bauen vollstaendig.
        checks."mediNix-example-server" = mkExampleCheck ./5-medinix-core/host-examples/server.nix;
        checks."mediNix-example-player" = mkExampleCheck ./5-medinix-core/host-examples/player.nix;
        checks."mediNix-example-observer" = mkExampleCheck ./5-medinix-core/host-examples/observer.nix;

        # Observer-/Collector-Vertrag: Server bleibt ohne collectorHost lokal;
        # mit collectorHost senden Server/Player an den externen Collector.
        checks."mediNix-observer-collector-contract" =
          let
            observerCfg = (mkExampleSystem ./5-medinix-core/host-examples/observer.nix { }).config;
            serverLocalCfg = (mkExampleSystem ./5-medinix-core/host-examples/server.nix { }).config;
            serverRemoteCfg =
              (mkExampleSystem ./5-medinix-core/host-examples/server.nix {
                medinix.cluster.collectorHost = "collector.example.invalid";
                medinix.cluster.collectorTrustAnchorPem = "-----BEGIN CERTIFICATE-----\nMIIB\n-----END CERTIFICATE-----";
              }).config;
            playerRemoteCfg =
              (mkExampleSystem ./5-medinix-core/host-examples/player.nix {
                medinix.cluster.collectorHost = "collector.example.invalid";
                medinix.cluster.collectorTrustAnchorPem = "-----BEGIN CERTIFICATE-----\nMIIB\n-----END CERTIFICATE-----";
              }).config;
            expectedUrl = "https://collector.example.invalid:9429/insert/journald";
            errors =
              lib.optional (observerCfg.medinix.role != "observer") "observer role not set"
              ++ lib.optional (!observerCfg.medinix.network.hotplug.enable) "observer missing network hotplug"
              ++ lib.optional (!serverLocalCfg.medinix.network.hotplug.enable) "server missing network hotplug"
              ++ lib.optional (!observerCfg.medinix.observability.central.active) "observer central not active"
              ++ lib.optional (observerCfg.medinix.observability.tier != "lite") "observer tier != lite"
              ++ lib.optional (observerCfg.medinix.victoria.retention != "7d") "observer lite retention != 7d"
              ++ lib.optional (
                observerCfg.medinix.victoria.metrics.scrapeInterval != "60s"
              ) "observer lite scrapeInterval != 60s"
              ++ lib.optional observerCfg.medinix.overlook.enable "observer lite has Overlook enabled"
              ++ lib.optional (
                !serverLocalCfg.medinix.observability.central.active
              ) "server without collector not local"
              ++ lib.optional serverRemoteCfg.medinix.observability.central.active "server with collector still local"
              ++ lib.optional (
                serverRemoteCfg.medinix.observability.journalUpload.url != expectedUrl
              ) "server remote journalUpload URL mismatch"
              ++ lib.optional (
                playerRemoteCfg.medinix.observability.journalUpload.url != expectedUrl
              ) "player remote journalUpload URL mismatch"
              ++ lib.optional playerRemoteCfg.medinix.observability.journalUpload.discovery.enable "player explicit collector still uses discovery";
          in
          if errors == [ ] then
            pkgs.runCommand "observer-collector-contract-ok" { } ''
              echo 'ok: observer lite + lokaler Server-Fallback + externer Collector-Vertrag' > $out
            ''
          else
            throw (
              "mediNix Observer-/Collector-Vertrag fehlgeschlagen:\n  " + lib.concatStringsSep "\n  " errors
            );

        checks."mediNix-negative-observer-lite-overlook" =
          expectAssertion "observer-lite-overlook" "verbietet Overlook"
            {
              medinix.observability.tier = "lite";
              medinix.overlook.enable = true;
            };

        # Cluster-Vertrag: Server- und Player-Host muessen dieselbe
        # Jellyfin-Domain und Server-LAN-IP deklarieren.
        checks."mediNix-cluster-sync" =
          let
            serverCluster =
              (mkExampleSystem ./5-medinix-core/host-examples/server.nix { }).config.medinix.cluster;
            playerCluster =
              (mkExampleSystem ./5-medinix-core/host-examples/player.nix { }).config.medinix.cluster;
            errors =
              lib.optional (
                serverCluster.jellyfinDomain != playerCluster.jellyfinDomain
              ) "jellyfinDomain: server=${serverCluster.jellyfinDomain} != player=${playerCluster.jellyfinDomain}"
              ++ lib.optional (
                serverCluster.serverLanIp != playerCluster.serverLanIp
              ) "serverLanIp: server=${serverCluster.serverLanIp} != player=${playerCluster.serverLanIp}";
          in
          if errors == [ ] then
            pkgs.runCommand "cluster-sync-ok" { } ''
              echo 'ok: mediNix Cluster-Vertrag synchron (${serverCluster.jellyfinDomain}, ${serverCluster.serverLanIp})' > $out
            ''
          else
            throw (
              "mediNix Cluster-Vertrag (mediNix-cluster-sync) fehlgeschlagen:\n  "
              + lib.concatStringsSep "\n  " errors
            );

        # GPU-Schalter-Matrix: erzwingt ALLE fuenf Vendor-Zweige und liest die
        # abgeleiteten Werte aus. Kein Build (writeText), aber volle
        # Evaluierung — ein Zweig, der nicht mehr typisiert, bricht hier statt
        # erst auf dem Host. Somit kann auch "intel-legacy" (Legacy-NEO) und
        # "nvidia" nicht still veralten, ohne dass jemand die GPU besitzt.
        checks."mediNix-gpu-switch-matrix" =
          let
            variants = [
              "none"
              "intel-legacy"
              "intel-modern"
              "amd"
              "nvidia"
            ];
            describe =
              vendor:
              let
                c =
                  (mkExampleSystem ./5-medinix-core/host-examples/host-template.nix {
                    medinix.host.gpu.vendor = lib.mkForce vendor;
                  }).config;
              in
              {
                inherit vendor;
                accel = c.medinix.hardware.accel;
                graphicsEnable = c.hardware.graphics.enable;
                extraPackages = map (p: p.name) (c.hardware.graphics.extraPackages or [ ]);
                videoDrivers = c.services.xserver.videoDrivers or [ ];
                # `hardware.nvidia.open` wird absichtlich NICHT gelesen: sein
                # nixpkgs-Default wertet `hardware.nvidia.package.version` aus,
                # und `package` ist ohne NVIDIA-Treiber null — der Default ist
                # also nur im nvidia-Zweig überhaupt auswertbar. Dass die
                # Option dort gesetzt wird, prueft der Modultyp beim Evaluieren
                # von gpu.nix; hier genuegt der Treibername als Beweis.
                nvidiaDriver = builtins.elem "nvidia" (c.services.xserver.videoDrivers or [ ]);
                # Die Env-Variablen kommen aus dem Vendor-Record (5-medinix-core/lib/gpu.nix)
                # und landen ueber 551 in der Unit. Der Pfad ist der Beweis,
                # dass die Vendor-Wahl wirklich bis ins systemd-Environment
                # durchgereicht wird (Legacy-NEO vs. NEO zeigen verschiedene
                # Store-Pfade).
                oclIcdVendors = c.systemd.services.jellyfin.environment.OCL_ICD_VENDORS or null;
                libvaDriverName = c.systemd.services.jellyfin.environment.LIBVA_DRIVER_NAME or null;
              };
          in
          pkgs.writeText "gpu-switch-matrix.json" (builtins.toJSON (map describe variants));

        # Deterministische 5-Wege-Erkennung: `detect` muss aus einer REINEN
        # Host-Deklaration genau einen Zustand ableiten — und zwar in der
        # dokumentierten Praezedenz (NVIDIA > Legacy-NEO > modern > i965).
        # Kein Build, nur Evaluierung; ein Fehlgriff bricht hier statt still
        # die falsche Transcode-Pipeline zu waehlen.
        checks."mediNix-gpu-detect" =
          let
            gpuLib = import ./5-medinix-core/lib/gpu.nix { inherit lib pkgs; };
            # `config` = reine Host-Deklaration, `options` = was ein Modul
            # tatsaechlich gesetzt hat (nur dort ist `isDefined` verfuegbar).
            cases = [
              {
                name = "nvidia-videoDrivers";
                config = {
                  services.xserver.videoDrivers = [ "nvidia" ];
                  hardware.graphics.enable = true;
                };
                expected = "nvidia";
              }
              # Falle: nixpkgs setzt modesetting per Default auf true
              # (package.version >= 535) — der Wert allein ist kein Signal.
              {
                name = "modesetting-default-ist-kein-signal";
                config = {
                  hardware.graphics.enable = true;
                  hardware.nvidia.modesetting.enable = true;
                };
                expected = "amd";
              }
              {
                name = "nvidia-prime-offload";
                config.hardware.nvidia.prime.offload.enable = true;
                expected = "nvidia";
              }
              {
                name = "nvidia-container-toolkit";
                config.hardware.nvidia-container-toolkit.enable = true;
                expected = "nvidia";
              }
              {
                name = "intel-legacy-neo";
                config.hardware.graphics = {
                  enable = true;
                  extraPackages = [
                    pkgs.intel-media-driver
                    pkgs.intel-compute-runtime-legacy1
                  ];
                };
                expected = "intel-legacy";
              }
              {
                name = "intel-modern-media-driver";
                config.hardware.graphics = {
                  enable = true;
                  extraPackages = [
                    pkgs.intel-media-driver
                    pkgs.intel-compute-runtime
                  ];
                };
                expected = "intel-modern";
              }
              {
                name = "intel-old-vaapi-only";
                config.hardware.graphics = {
                  enable = true;
                  extraPackages = [ pkgs.intel-vaapi-driver ];
                };
                expected = "intel-legacy";
              }
              {
                name = "intel-vpl-only";
                config.hardware.graphics = {
                  enable = true;
                  extraPackages = [ pkgs.vpl-gpu-rt ];
                };
                expected = "intel-modern";
              }
              {
                name = "amd-mesa";
                config.hardware.graphics = {
                  enable = true;
                  extraPackages = [ pkgs.mesa ];
                };
                expected = "amd";
              }
              {
                name = "amd-rocm";
                config.hardware.graphics = {
                  enable = true;
                  extraPackages = [ pkgs.rocmPackages.clr.icd ];
                };
                expected = "amd";
              }
              {
                name = "none-headless";
                config.hardware.graphics.enable = false;
                expected = "none";
              }
            ];
            results = map (c: {
              inherit (c) name expected;
              detected = gpuLib.detect c.config;
            }) cases;
            wrong = builtins.filter (r: r.detected != r.expected) results;
          in
          if wrong != [ ] then
            throw "mediNix-gpu-detect: falsche Vendor-Erkennung: ${builtins.toJSON wrong}"
          else
            pkgs.writeText "gpu-detect.json" (builtins.toJSON results);

        # ── Voll-Stack-Ratsche: aktiviert jeden Dienst gleichzeitig und erzwingt
        # den toplevel. Deckt Faelle auf, die Einzel-Checks verpassen, weil sie
        # users.users.* nie forcieren (z. B. paralleles Eigentum an
        # users.users.<dienst> durch Service-Engine und 5-medinix-core/lib/service-factory.nix).

        checks.mediNix-stack-eval = stackNixos.config.system.build.toplevel;

        # 538: Provisionierung darf nur auf Ready-/API-Targets warten, nie
        # direkt auf App-Services (Nixflix-Muster, Eval-Gate).
        checks.mediNix-provisioning-ready-ordering =
          let
            c = stackNixos.config;
            provisionServices = [
              "mediNix-provision"
              "mediNix-provision-jellyfin"
              "mediNix-provision-seerr"
            ];
            appServices = map (name: "${name}.service") [
              "sonarr"
              "radarr"
              "prowlarr"
              "sabnzbd"
              "jellyfin"
              "seerr"
            ];
            directDeps = lib.filter (
              svc:
              let
                s = c.systemd.services.${svc};
                deps = (s.after or [ ]) ++ (s.wants or [ ]) ++ (s.requires or [ ]);
              in
              lib.any (dep: lib.elem dep appServices) deps
            ) provisionServices;
            requiredTargets =
              map (name: "medinix-${name}-api-ready") [
                "sonarr"
                "radarr"
                "prowlarr"
                "sabnzbd"
                "jellyfin"
                "seerr"
              ]
              ++ map (name: "medinix-${name}-ready") [
                "sonarr"
                "radarr"
                "prowlarr"
                "sabnzbd"
                "jellyfin"
                "seerr"
              ];
            missingTargets = lib.filter (name: !(builtins.hasAttr name c.systemd.targets)) requiredTargets;
          in
          if directDeps != [ ] || missingTargets != [ ] then
            throw "mediNix-provisioning-ready-ordering: direkte App-Abhaengigkeiten=${builtins.toJSON directDeps}, fehlende Targets=${builtins.toJSON missingTargets}"
          else
            pkgs.writeText "provisioning-ready-ordering.json" (builtins.toJSON { ok = true; });

        # 516: Bouncer ohne Host-Verwaltung MUSS abbrechen (fail-closed),
        # nicht stillschweigend nichts tun.
        checks.mediNix-negative-crowdsec-bouncer =
          expectAssertion "crowdsec-bouncer-ohne-host" "[mediNix/516]"
            {
              medinix.crowdsec.enable = true;
              medinix.crowdsec.bouncer = true;
              medinix.hostIntegration.nftables = "external";
            };

        # S-82: gesperrte SSH-Keyformate MUESSEN den Build abbrechen.
        checks.mediNix-negative-ssh-key-type = expectAssertion "ssh-key-type" "[mediNix] SSH-Keyformat" {
          medinix.security.loginKeys = [
            "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBnegativtest keytest@host"
          ];
        };
        # Auch direkte users.users.*.openssh.authorizedKeys.keys sind erfasst
        # (kein Bypass der Keyformat-Allowlist).
        checks.mediNix-negative-ssh-key-type-user =
          expectAssertion "ssh-key-type-user" "[mediNix] SSH-Keyformat"
            {
              users.users.other = {
                isNormalUser = true;
                openssh.authorizedKeys.keys = [
                  "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBnegativtest keytest@host"
                ];
              };
            };

        # 570/543 Storage & Mover Poka-Yoke Negativtests
        checks.mediNix-negative-storage-half-backends =
          expectAssertion "storage-half-backends" "[mediNix/570-storage]"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.storage.backends = {
                hot = "/mnt/ssd";
              };
            };
        checks.mediNix-negative-mover-missing-dirs =
          expectAssertion "mover-missing-dirs" "stagingDir und archiveDir muessen explizit gesetzt"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.mover.enable = true;
            };
        checks.mediNix-negative-mover-hot-root =
          expectAssertion "mover-hot-root" "nicht direkt auf backends.hot"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.storage.backends = {
                hot = "/mnt/ssd";
                cold = "/mnt/hdd";
              };
              medinix.mover = {
                enable = true;
                stagingDir = "/mnt/ssd";
                archiveDir = "/mnt/hdd/movies";
              };
            };
        checks.mediNix-negative-mover-metadata-overlap =
          expectAssertion "mover-metadata-overlap" "storage.metadataDir ueberlappen"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.storage.metadataDir = "/mnt/ssd/cache";
              medinix.mover = {
                enable = true;
                stagingDir = "/mnt/ssd/cache";
                archiveDir = "/mnt/hdd/movies";
              };
            };
        checks.mediNix-negative-storage-cold-metadata =
          expectAssertion "storage-cold-metadata" "storage.metadataDir darf niemals auf backends.cold"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.storage.backends = {
                hot = "/mnt/ssd";
                cold = "/mnt/hdd";
              };
              medinix.storage.metadataDir = "/mnt/hdd/metadata";
            };
        checks.mediNix-negative-storage-cold-download =
          expectAssertion "storage-cold-download" "storage.downloadDir darf niemals auf backends.cold"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.storage.backends = {
                hot = "/mnt/ssd";
                cold = "/mnt/hdd";
              };
              medinix.storage.downloadDir = "/mnt/hdd/downloads";
            };
        checks.mediNix-negative-storage-mode-mismatch =
          expectAssertion "storage-mode-mismatch" "storage.mode 'single-disk' inkonsistent"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.storage.mode = "single-disk";
              medinix.storage.backends = {
                hot = "/mnt/ssd";
                cold = "/mnt/hdd";
              };
            };

        # ── B1: Port-Verdrahtung (zweiter Riegel neben dem Zahlen-Check) ─────
        # Der Zahlen-Check prueft `port == num * 10`. Hier wird geprueft, dass
        # der Port beim Daemon WIRKLICH ankommt — sonst proxyt Caddy auf einen
        # Port, auf dem niemand lauscht (genau die Fehlerklasse, die ein
        # Manifest-Port erzeugen kann). Muster aus 539-sabnzbd.nix:115 (dort
        # schon als Einzel-Assertion).
        #
        # Die Traeger werden aus der Konfiguration ABGELEITET, nicht gepflegt:
        #   1. Unit-Umgebung (gemessen: SONARR__SERVER__PORT, PORT, ND_PORT, ...)
        #   2. nixpkgs-Module, die wirklich AKTIV sind (services.pocket-id,
        #      services.sabnzbd) — nicht die Defaults ungenutzter Module
        #      (sonst meldet z. B. services.sonarr den nixpkgs-Default 8989,
        #      obwohl 5-medinix-core/53-ingestion/531-core-arrs.nix eine eigene Unit baut).
        # Dienste ohne eval-sichtbaren Traeger (Datei-basiert: gatus, jellyfin;
        # Socket-basiert: ntfy) werden im Ergebnis AUSGEWIESEN, damit
        # die Luecke sichtbar ist statt still.
        checks.mediNix-ports-verdrahtet =
          let
            c = stackNixos.config;
            portKey = k: builtins.match ".*PORT.*" k != null;
            carrierOf =
              n:
              let
                envPorts = lib.attrValues (
                  lib.filterAttrs (k: _: portKey k) (c.systemd.services.${n}.environment or { })
                );
                settingsPorts = lib.optional (c.services.${n}.enable or false) (
                  c.services.${n}.settings.PORT or c.services.${n}.settings.Port or c.services.${n}.settings.port
                    or c.services.${n}.settings.misc.port or null
                );
              in
              builtins.filter (x: x != null) (envPorts ++ settingsPorts);
            names = builtins.attrNames c.medinix.manifest;
            portOf = name: c.medinix.manifest.${name}.port;
            wiredOf = carrierOf;
            mismatch = builtins.filter (
              name: builtins.any (v: lib.toInt (toString v) != portOf name) (wiredOf name)
            ) names;
            # Datei-basierte Traeger: gatus legt seinen Port in einer
            # gerenderten YAML ab (environment.etc). Der Store-Pfad ist im Build
            # greifbar, also wird der Port dort wirklich gesucht.
            #
            # ntfy gehoert NICHT hierher: seit fb42166 ("feat(ingress): ntfy on
            # unix socket") laeuft der Dienst auf einem Unix-Socket
            # (5-medinix-core/58-observability/581-ntfy.nix: listen-http = "-",
            # listen-unix = reg.uds_path). Ein Port-grep auf 5810 kann dort nie
            # greifen. Der Check prueft fuer ntfy stattdessen die
            # Socket-Verdrahtung (Block weiter unten) und weist ntfy damit
            # korrekt als "nicht per Port-Eval pruefbar" aus.
            filePorts = lib.filterAttrs (_: v: v != null) {
              gatus = c.environment.etc."gatus/config.yaml".source or null;
            };
            # UDS-Dienst: Pfad aus dem Manifest (SSoT), nicht als Literal gepflegt.
            ntfyUds = (c.medinix.manifest.ntfy or { udsPath = "/run/ntfy/ntfy.sock"; }).udsPath;
            ntfyConfig = c.environment.etc."ntfy/server.yml".source or null;
            uncovered = builtins.filter (name: wiredOf name == [ ] && !(filePorts ? ${name})) names;
            covered = builtins.filter (name: wiredOf name != [ ]) names;
          in
          if mismatch != [ ] then
            throw (
              "Port-Verdrahtung verletzt (Manifest-Port != effektiver Port):\n  "
              + lib.concatMapStringsSep "\n  " (
                name:
                "${name}: Manifest ${toString (portOf name)}, verdrahtet ${
                  lib.concatMapStringsSep "," toString (wiredOf name)
                }"
              ) mismatch
            )
          else
            pkgs.runCommand "ports-verdrahtet-ok" { } ''
              cat > $out <<EOT
              ok: ${toString (builtins.length covered)} Dienste mit eval-sichtbarem Port-Traeger geprueft:
              ${lib.concatMapStringsSep "\n" (name: "  ${name}: ${toString (portOf name)}") covered}

              NICHT per Eval pruefbar (Port steckt in einer gerenderten Datei oder der Dienst hat keinen Daemon):
              ${lib.concatMapStringsSep "\n" (name: "  ${name}: ${toString (portOf name)}") uncovered}
              EOT

              # Datei-basierte Traeger: der Port muss in der gerenderten YAML stehen.
              ${lib.concatMapStringsSep "\n" (name: ''
                grep -q "${toString c.medinix.manifest.${name}.port}" ${filePorts.${name}} || {
                  echo "FAIL: ${name}: Port ${
                    toString c.medinix.manifest.${name}.port
                  } fehlt in ${filePorts.${name}}";
                  exit 1;
                }
                echo "ok(datei): ${name}: Port ${
                  toString c.medinix.manifest.${name}.port
                } in der gerenderten Config"
              '') (builtins.attrNames filePorts)}

              # ntfy: UDS-Dienst (fb42166, 581-ntfy.nix). Kein TCP-Port in der
              # Datei — geprueft wird der Socket, gegen den Caddy proxyt.
              ${
                if ntfyConfig == null then
                  ''echo "FAIL: ntfy: /etc/ntfy/server.yml wird nicht gerendert"; exit 1;''
                else
                  ''
                    grep -q ${lib.escapeShellArg "listen-unix: ${ntfyUds}"} ${ntfyConfig} || {
                      echo ${lib.escapeShellArg "FAIL: ntfy: listen-unix: ${ntfyUds} fehlt in ${ntfyConfig}"};
                      exit 1;
                    }
                    grep -q "listen-http: '-'" ${ntfyConfig} || {
                      echo "FAIL: ntfy: listen-http muss '-' sein (UDS only)";
                      exit 1;
                    }
                    echo ${lib.escapeShellArg "ok(socket): ntfy: listen-unix ${ntfyUds}, kein TCP-Listener"}
                  ''
              }

              # jellyfin: der Port steckt im Seed-Template (@JELLYFIN_PORT@).
              grep -q '@JELLYFIN_PORT@' ${self}/5-medinix-core/55-core/data/jellyfin-network.xml || {
                echo "FAIL: jellyfin: Platzhalter @JELLYFIN_PORT@ fehlt im Seed-Template";
                exit 1;
              }
              grep -q 'JELLYFIN_PORT' ${self}/5-medinix-core/55-core/551-jellyfin.nix || {
                echo "FAIL: jellyfin: 551-jellyfin.nix substituiert @JELLYFIN_PORT@ nicht mehr";
                exit 1;
              }
              echo "ok(quelle): jellyfin: Seed-Platzhalter und Substitution vorhanden"
            '';

        # Smoke-Test: Navidrome Unit + Port-Isomorphie (Aufgabe 12 vervollständigt)

        # Negative Test: usenet-confinement without VPN interface must fail
        checks.mediNix-negative-vpn =
          let
            testConfig = lib.nixosSystem {
              inherit system;
              modules = [
                self.nixosModules.default
                {
                  medinix.enable = true;
                  medinix.ingress.trustedCidrs = [
                    "10.0.0.0/8"
                    "192.168.0.0/16"
                  ];
                  medinix.usenet-confinement.enable = true;
                  medinix.sabnzbd.enable = true;
                  # Keep R16 (IPv6) quiet so the missing VPN interface is the
                  # assertion under test.
                  services.vpnKillSwitch.ipv6 = true;
                  # Intentionally DO NOT provide medinix.vpn.interface
                  boot.loader.grub.enable = false;
                  fileSystems."/" = {
                    device = "none";
                    fsType = "tmpfs";
                  };
                  system.stateVersion = "24.11";
                }
              ];
            };
            evalResult = builtins.tryEval testConfig.config.system.build.toplevel.outPath;
          in
          if evalResult.success then
            throw "Negative Test Failed: usenet-confinement enabled without VPN interface should fail to evaluate, but it succeeded!"
          else
            pkgs.runCommand "negative-vpn-ok" { }
              "echo 'Negative test passed: Fail-Closed assertion triggered' > $out";

        # ── Batch C: firewall ownership + emergency allowlist (C1–C6) ──────
        checks.mediNix-negative-emergency-empty =
          expectAssertion "emergency-empty" "empty allowedServices"
            {
              medinix.security.emergencyUser.enable = true;
            };
        checks.mediNix-negative-emergency-unknown = expectAssertion "emergency-unknown" "unknown service" {
          medinix.security.emergencyUser.enable = true;
          medinix.security.emergencyUser.allowedServices = [ "does-not-exist" ];
        };
        checks.mediNix-negative-token-shared = expectAssertion "token-shared" "SEPARATE Cloudflare" {
          medinix.ingress.tls.acmeHost = "example.com";
          medinix.ingress.tls.acmeCredential = "/var/lib/credstore.encrypted/same.cred";
          medinix.dns.ddns.enable = true;
          medinix.dns.ddns.cloudflareTokenCredential = "/var/lib/credstore.encrypted/same.cred";
        };

        # Least-Privilege-Matrix (521): API-/Admin-Credentials duerfen nur von
        # den deklarierten Units geladen werden. Die Positive-Pruefung belegt
        # die echte Aufteilung des Provisioners; negative Pruefungen erzwingen
        # einen Build-Abbruch bei fremdem Credential.
        checks.mediNix-credential-consumer-matrix =
          let
            c = stackNixos.config;
            credNamesOf =
              svc:
              let
                raw = c.systemd.services.${svc}.serviceConfig.LoadCredentialEncrypted or [ ];
                entries = lib.filter (e: builtins.isString e) (if builtins.isList raw then raw else [ raw ]);
              in
              map (e: builtins.head (builtins.split ":" e)) entries;
            seerrCreds = credNamesOf "seerr";
            prowlarrCreds = credNamesOf "prowlarr";
            provisionCreds = credNamesOf "mediNix-provision";
            provisionJellyfinCreds = credNamesOf "mediNix-provision-jellyfin";
            provisionSeerrCreds = credNamesOf "mediNix-provision-seerr";
            forbiddenForSeerr = [
              "sabnzbd-api-key"
              "treasuremaps-apikey"
            ];
            forbiddenForProwlarr = [ "sabnzbd-api-key" ];
            forbiddenForProvision = [
              "jellyfin-admin-pw"
              "seerr-apikey"
              "seerr-api-key"
            ];
            forbiddenForProvisionJellyfin = [
              "sonarr-apikey"
              "radarr-apikey"
              "sabnzbd-apikey"
              "prowlarr-apikey"
              "seerr-apikey"
              "treasuremaps-apikey"
            ];
            forbiddenForProvisionSeerr = [
              "sabnzbd-apikey"
              "prowlarr-apikey"
              "treasuremaps-apikey"
              "lidarr-apikey"
              "readarr-apikey"
            ];
            requiredForProvision = [
              "sabnzbd-apikey"
              "sonarr-apikey"
              "radarr-apikey"
              "prowlarr-apikey"
            ];
            requiredForProvisionJellyfin = [ "jellyfin-admin-pw" ];
            requiredForProvisionSeerr = [
              "seerr-apikey"
              "jellyfin-admin-pw"
              "sonarr-apikey"
              "radarr-apikey"
            ];
            badSeerr = lib.filter (x: lib.elem x seerrCreds) forbiddenForSeerr;
            badProwlarr = lib.filter (x: lib.elem x prowlarrCreds) forbiddenForProwlarr;
            badProvision = lib.filter (x: lib.elem x provisionCreds) forbiddenForProvision;
            badProvisionJellyfin = lib.filter (
              x: lib.elem x provisionJellyfinCreds
            ) forbiddenForProvisionJellyfin;
            badProvisionSeerr = lib.filter (x: lib.elem x provisionSeerrCreds) forbiddenForProvisionSeerr;
            missingProvision = lib.filter (x: !(lib.elem x provisionCreds)) requiredForProvision;
            missingProvisionJellyfin = lib.filter (
              x: !(lib.elem x provisionJellyfinCreds)
            ) requiredForProvisionJellyfin;
            missingProvisionSeerr = lib.filter (x: !(lib.elem x provisionSeerrCreds)) requiredForProvisionSeerr;
            failures =
              lib.optionals (badSeerr != [ ]) [
                "seerr.service laedt fremde Credentials: ${lib.concatStringsSep ", " badSeerr}"
              ]
              ++ lib.optionals (badProwlarr != [ ]) [
                "prowlarr.service laedt fremde Credentials: ${lib.concatStringsSep ", " badProwlarr}"
              ]
              ++ lib.optionals (badProvision != [ ]) [
                "mediNix-provision laedt fremde Credentials: ${lib.concatStringsSep ", " badProvision}"
              ]
              ++ lib.optionals (badProvisionJellyfin != [ ]) [
                "mediNix-provision-jellyfin laedt fremde Credentials: ${lib.concatStringsSep ", " badProvisionJellyfin}"
              ]
              ++ lib.optionals (badProvisionSeerr != [ ]) [
                "mediNix-provision-seerr laedt fremde Credentials: ${lib.concatStringsSep ", " badProvisionSeerr}"
              ]
              ++ lib.optionals (missingProvision != [ ]) [
                "mediNix-provision fehlen Credentials: ${lib.concatStringsSep ", " missingProvision}"
              ]
              ++ lib.optionals (missingProvisionJellyfin != [ ]) [
                "mediNix-provision-jellyfin fehlen Credentials: ${lib.concatStringsSep ", " missingProvisionJellyfin}"
              ]
              ++ lib.optionals (missingProvisionSeerr != [ ]) [
                "mediNix-provision-seerr fehlen Credentials: ${lib.concatStringsSep ", " missingProvisionSeerr}"
              ];
          in
          if failures != [ ] then
            throw "Least-Privilege verletzt: ${lib.concatStringsSep "; " failures}"
          else
            pkgs.runCommand "credential-consumer-matrix-ok" { } "echo ok > $out";

        checks.mediNix-negative-credential-consumer =
          expectAssertion "credential-consumer" "Least-Privilege verletzt"
            {
              medinix.domain = "example.com";
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.ingress.tls.mode = "internal";
              medinix.seerr.enable = true;
              systemd.services.seerr.serviceConfig.LoadCredentialEncrypted = lib.mkForce [
                "sabnzbd-api-key:/var/lib/medinix/secrets/sabnzbd-apikey.encrypted"
              ];
            };

        # 521: SetCredential (Klartext in der Unit) und SetCredentialEncrypted
        # (Ciphertext in der Unit statt sealed Blob) sind verboten.
        checks.mediNix-negative-set-credential =
          expectAssertion "set-credential" "SetCredential ist verboten"
            {
              medinix.domain = "example.com";
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.ingress.tls.mode = "internal";
              medinix.seerr.enable = true;
              systemd.services.seerr.serviceConfig.SetCredential = lib.mkForce [
                "token:plaintext"
              ];
            };

        checks.mediNix-negative-set-credential-encrypted =
          expectAssertion "set-credential-encrypted" "SetCredentialEncrypted ist verboten"
            {
              medinix.domain = "example.com";
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.ingress.tls.mode = "internal";
              medinix.seerr.enable = true;
              systemd.services.seerr.serviceConfig.SetCredentialEncrypted = lib.mkForce [
                "token:AAAA"
              ];
            };
        # F6 (Vollcheck 2026-11-04): UPG — `media` darf nie Primaergruppe sein.
        # Bewusst eine HANDGEBAUTE Unit (551-jellyfin), nicht eine Factory-Unit:
        # nur so greift ausschliesslich die neue Manifest-Daemon-Assertion und
        # nicht schon die bestehende factoryViolations-Pruefung.
        checks.mediNix-negative-media-as-primary =
          expectAssertion "media-as-primary" "UPG-Verletzung in Manifest-Daemons"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.jellyfin.enable = true;
              medinix.jellyfin.sso.enable = true;
              medinix.jellyfin.adminPasswordCredential = "/var/lib/credstore.encrypted/jellyfin.cred";
              systemd.services.jellyfin.serviceConfig.Group = lib.mkForce "media";
            };
        # F3: tls.acmeHost must EVALUATE (regression: the former
        # certs.<name>.environment option does not exist in nixpkgs).
        checks.mediNix-acme-positive =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.domain = "example.com";
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  medinix.authProxyPresent = true;
                  medinix.ingress.tls.acmeHost = "example.com";
                  medinix.ingress.tls.acmeCredential = "/var/lib/credstore.encrypted/cf-acme.cred";
                  medinix.seerr.enable = true;
                };
              }).config;
            cert = c.security.acme.certs."example.com";
          in
          pkgs.runCommand "acme-positive-ok" { } ''
            test "${cert.domain}" = "example.com" || { echo "FAIL: acme cert not rendered"; exit 1; }
            echo "ok: tls.acmeHost evaluates and renders a cert" > $out
          '';
        # 513: the DDNS prune target is the canonical {service}.${cfg.domain},
        # NEVER {service}.${zone}. Regression: domain=home.example.com,
        # zone=example.com, service=seerr => prune seerr.home.example.com,
        # never seerr.example.com.
        checks.mediNix-ddns-prune-fqdn =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.domain = "home.example.com";
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  medinix.dns.mode = "standalone";
                  medinix.dns.ddns.enable = true;
                  medinix.dns.ddns.zone = "example.com";
                  medinix.dns.ddns.cloudflareTokenCredential = "/var/lib/credstore.encrypted/cf-ddns.cred";
                  medinix.dns.hostnames = {
                    seerr = "requests";
                    sonarr = "sonarr-alias";
                  };
                  medinix.seerr.enable = true;
                  medinix.sonarr.enable = true; # internal -> kein oeffentlicher Record
                };
              }).config;
            script = pkgs.writeText "ddns-script" c.systemd.services.cloudflare-ddns.script;
          in
          pkgs.runCommand "ddns-prune-fqdn-ok"
            {
              nativeBuildInputs = [
                pkgs.gnugrep
                pkgs.coreutils
              ];
            }
            ''
              grep -q 'seerr.home.example.com' ${script} || {
                echo "FAIL: canonical FQDN seerr.home.example.com missing in WAN list"; exit 1;
              }
              grep -q 'requests.home.example.com' ${script} || {
                echo "FAIL: WAN alias requests.home.example.com missing in WAN list"; exit 1;
              }
              if grep -q 'sonarr-alias.home.example.com' ${script}; then
                echo "FAIL: LAN-only alias leaked into public DNS"; exit 1;
              fi
              if grep -q 'sonarr.home.example.com' ${script}; then
                echo "FAIL: LAN-only service leaked into public DNS"; exit 1;
              fi
              if grep -q 'seerr.example.com' ${script}; then
                echo "FAIL: zone-derived name seerr.example.com present"; exit 1;
              fi
              if grep -q 'plan_record "\*.\$ZONE"' ${script} || grep -q 'plan_record "\$ZONE"' ${script}; then
                echo "FAIL: wildcard/apex CNAME still generated by 513"; exit 1;
              fi
              # #32-Ratsche: Pagination + PATCH + begrenzter Retry, kein PUT.
              grep -q 'cf_list_all' ${script} || {
                echo "FAIL: 513 list pagination (cf_list_all) missing"; exit 1;
              }
              grep -q 'PATCH' ${script} || {
                echo "FAIL: 513 must PATCH existing records, not PUT"; exit 1;
              }
              if grep -q 'cf PUT' ${script} || grep -q 'cf_checked .* PUT' ${script}; then
                echo "FAIL: 513 still PUTs records (resets unspecified fields)"; exit 1;
              fi
              grep -q 'retry-after' ${script} || {
                echo "FAIL: 513 bounded 429 retry missing"; exit 1;
              }
              # #32-Ratsche PR 2: Plan/Apply per Batch-API + Dry-Run,
              # keine Einzel-Writes mehr.
              grep -q 'dns_records/batch' ${script} || {
                echo "FAIL: 513 must apply changes via the batch API"; exit 1;
              }
              grep -q 'DDNS_DRY_RUN' ${script} || {
                echo "FAIL: 513 dry-run switch missing"; exit 1;
              }
              if grep -q 'cf_checked .* DELETE' ${script}; then
                echo "FAIL: 513 still deletes records one by one"; exit 1;
              fi
              echo "ok: 513 publishes only explicit WAN records (incl. aliases), no wildcard/apex/LAN-only" > $out
            '';

        # K1-Ratsche: Speedport-Credential darf cf-ddns-token nicht ueberschreiben
        checks.mediNix-ddns-speedport-multi-cred =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.domain = "home.example.com";
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  medinix.dns.mode = "standalone";
                  medinix.dns.ddns.enable = true;
                  medinix.dns.ddns.zone = "example.com";
                  medinix.dns.ddns.cloudflareTokenCredential = "/var/lib/credstore.encrypted/cf-ddns.cred";
                  medinix.dns.ddns.wanIp.provider = "speedport";
                  medinix.dns.ddns.wanIp.speedportPasswordCredential = "/var/lib/credstore.encrypted/speedport.cred";
                };
              }).config;
            creds = c.systemd.services.cloudflare-ddns.serviceConfig.LoadCredentialEncrypted;
            hasCf = lib.any (x: lib.hasPrefix "cf-ddns-token:" x) creds;
            hasSp = lib.any (x: lib.hasPrefix "speedport-password:" x) creds;
          in
          pkgs.runCommand "ddns-speedport-multi-cred-ok" { } ''
            ${lib.optionalString (
              !hasCf
            ) "echo 'FAIL: cf-ddns-token missing from LoadCredentialEncrypted'; exit 1;"}
            ${lib.optionalString (
              !hasSp
            ) "echo 'FAIL: speedport-password missing from LoadCredentialEncrypted'; exit 1;"}
            echo "ok: cloudflare-ddns retains both cf-ddns-token and speedport-password" > $out
          '';

        # #12-Ratsche: Bind-Guard ist opt-in (Default aus = kein Drop-in),
        # an = SocketBindDeny fuer exakte Registry-Ports aktiver Dienste.
        checks.mediNix-bind-guard-optin =
          let
            mkCfg =
              extra:
              (lib.nixosSystem {
                inherit system;
                modules =
                  baseModules {
                    medinix.domain = "home.example.com";
                    medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                    medinix.jellyfin.enable = true;
                    medinix.jellyfin.adminPasswordCredential = "/var/lib/credstore.encrypted/jellyfin.cred";
                  }
                  ++ [ extra ];
              }).config;
            off = mkCfg { };
            on = mkCfg { medinix.security.bindGuard.enable = true; };
            bindGuardDropIns =
              cfg: lib.filter (p: (p.name or "") == "10-medinix-bind-guard.conf") cfg.systemd.packages;
            offDropIns = bindGuardDropIns off;
            onDropIns = bindGuardDropIns on;
            dropInPath =
              if onDropIns == [ ] then
                ""
              else
                "${lib.head onDropIns}/lib/systemd/system/service.d/10-medinix-bind-guard.conf";
            jellyfinPort = toString on.medinix.manifest.jellyfin.port;
          in
          pkgs.runCommand "bind-guard-optin-ok" { } ''
            ${lib.optionalString (
              offDropIns != [ ]
            ) "echo 'FAIL: bind-guard drop-in present although opt-in is off'; exit 1;"}
            ${lib.optionalString (
              dropInPath == ""
            ) "echo 'FAIL: bind-guard drop-in missing from systemd.packages'; exit 1;"}
            ${lib.optionalString (dropInPath != "") ''
              dropIn=${dropInPath}
              grep -q "SocketBindDeny=ipv4:tcp:${jellyfinPort}" "$dropIn" || {
                echo 'FAIL: bind-guard drop-in lacks jellyfin port deny'; exit 1;
              }
              if grep -q "1110-9890" "$dropIn"; then
                echo 'FAIL: bind-guard must deny exact ports, not a range'; exit 1;
              fi
            ''}
            echo "ok: bind-guard opt-in drop-in denies exact registry ports only" > $out
          '';

        # F-01-Ratsche: lanMesh-Credentials werden per LoadCredentialEncrypted gemountet
        checks.mediNix-lanmesh-credential-mount =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.network.lanMesh = {
                    enable = true;
                    address = "10.20.0.1/24";
                    privateKeyFile = "/var/lib/credstore.encrypted/wg-lan.cred";
                    peers = [
                      {
                        publicKey = "peer-public-key";
                        allowedIPs = [ "10.20.0.0/24" ];
                        presharedKeyFile = "/var/lib/credstore.encrypted/wg-lan-psk.cred";
                      }
                    ];
                  };
                };
              }).config;
            iface = c.networking.wireguard.interfaces.${c.medinix.network.lanMesh.interface};
            creds =
              c.systemd.services."wireguard-${c.medinix.network.lanMesh.interface}".serviceConfig.LoadCredentialEncrypted;
            peerPsk = (builtins.head (iface.peers or [ ])).presharedKeyFile or "";
            privOk = lib.hasPrefix "/run/credentials/" (toString (iface.privateKeyFile or ""));
            pskOk = lib.hasPrefix "/run/credentials/" (toString peerPsk);
            credsOk =
              lib.any (x: lib.hasPrefix "wg-private-key:" x) creds
              && lib.any (x: lib.hasPrefix "wg-preshared-key-0:" x) creds;
          in
          pkgs.runCommand "lanmesh-credential-mount-ok" { } ''
            ${lib.optionalString (
              !privOk
            ) "echo 'FAIL: lanMesh privateKeyFile is not a credential mount'; exit 1;"}
            ${lib.optionalString (
              !pskOk
            ) "echo 'FAIL: lanMesh presharedKeyFile is not a credential mount'; exit 1;"}
            ${lib.optionalString (
              !credsOk
            ) "echo 'FAIL: lanMesh LoadCredentialEncrypted slots missing'; exit 1;"}
            echo "ok: lanMesh private key and PSK are LoadCredentialEncrypted mounts" > $out
          '';

        checks.mediNix-negative-speedport-file =
          expectAssertion "speedport-file" "speedportPasswordFile is rejected"
            {
              medinix.dns.ddns.wanIp.speedportPasswordFile = "/run/secrets/speedport-password";
            };

        # K2-Ratsche: oauth2-proxy besitzt UPG-Account (UID = GID = 5170),
        # statische Unit-Identitaet, UDS-Modus und %d-Credential-Pfade im ExecStart.
        checks.mediNix-oauth2-proxy-upg =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.domain = "example.com";
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  medinix.oauth2Proxy.enable = true;
                  medinix.oauth2Proxy.oidcIssuerUrl = "https://id.example.com";
                  medinix.oauth2Proxy.emailDomains = [ "example.com" ];
                  medinix.oauth2Proxy.clientSecretCredential = "/var/lib/credstore.encrypted/client.cred";
                  medinix.oauth2Proxy.cookieSecretCredential = "/var/lib/credstore.encrypted/cookie.cred";
                };
              }).config;
            svc = c.systemd.services.oauth2-proxy;
            sc = svc.serviceConfig;
            uid = c.users.users.oauth2-proxy.uid;
            gid = c.users.groups.oauth2-proxy.gid;
            runtimeMode = sc.RuntimeDirectoryMode;
            umask = sc.UMask;
            user = sc.User or "";
            group = sc.Group or "";
            isDynamic = (sc.DynamicUser or null) == true;
            hasRestart = (sc.Restart or "") != "";
            hasNetworkOnline = lib.elem "network-online.target" (svc.after or [ ]);
            hasClientSpec = lib.hasInfix "%d/client-secret" sc.ExecStart;
            hasCookieSpec = lib.hasInfix "%d/cookie-secret" sc.ExecStart;
            b = x: if x then "on" else "off";
          in
          pkgs.runCommand "oauth2-proxy-upg-ok" { } ''
            test "${toString uid}" = "5170" || { echo "FAIL: oauth2-proxy uid != 5170 (${toString uid})"; exit 1; }
            test "${toString gid}" = "5170" || { echo "FAIL: oauth2-proxy gid != 5170 (${toString gid})"; exit 1; }
            test "${toString runtimeMode}" = "0770" || { echo "FAIL: oauth2-proxy RuntimeDirectoryMode != 0770 (${toString runtimeMode})"; exit 1; }
            test "${toString umask}" = "0007" || { echo "FAIL: oauth2-proxy UMask != 0007 (${toString umask})"; exit 1; }
            test "${user}" = "oauth2-proxy" || { echo "FAIL: oauth2-proxy User != oauth2-proxy (${user})"; exit 1; }
            test "${group}" = "oauth2-proxy" || { echo "FAIL: oauth2-proxy Group != oauth2-proxy (${group})"; exit 1; }
            test "${b isDynamic}" = "off" || { echo "FAIL: oauth2-proxy must not use DynamicUser"; exit 1; }
            test "${b hasRestart}" = "on" || { echo "FAIL: oauth2-proxy has no Restart policy"; exit 1; }
            test "${b hasNetworkOnline}" = "on" || { echo "FAIL: oauth2-proxy not ordered after network-online.target"; exit 1; }
            test "${b hasClientSpec}" = "on" || { echo "FAIL: oauth2-proxy ExecStart lacks %d/client-secret"; exit 1; }
            test "${b hasCookieSpec}" = "on" || { echo "FAIL: oauth2-proxy ExecStart lacks %d/cookie-secret"; exit 1; }
            echo "ok: oauth2-proxy conforms to UPG (UID=GID=5170), UDS mode and %d credentials" > $out
          '';

        # Disabled 517 must not leak an empty systemd service (dotted mkIf trap).
        checks.mediNix-oauth2-proxy-disabled =
          if builtins.hasAttr "oauth2-proxy" nixosConfigurations.check.config.systemd.services then
            throw "FAIL: disabled oauth2-proxy leaks a systemd unit"
          else
            pkgs.runCommand "oauth2-proxy-disabled-ok" { } "echo ok > $out";
        # Blocky erzeugt explizite Service-Records aus derselben Manifest-Basis
        # wie Caddy: <name>.lan und (bei Host-Domain) <name>.<domain>.
        checks.mediNix-blocky-service-records =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.domain = "example.com";
                  medinix.host.lanIp = "192.0.2.10";
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  medinix.sonarr.enable = true;
                };
              }).config;
            mapping = c.services.blocky.settings.customDNS.mapping;
            expected = [
              "sonarr.lan"
              "sonarr.example.com"
            ];
            forbidden = [
              "lan"
              "example.com"
            ];
            missing = lib.filter (n: !(mapping ? ${n})) expected;
            wrong = lib.filter (n: mapping.${n} != "192.0.2.10") (lib.filter (n: mapping ? ${n}) expected);
            wildcard = lib.filter (n: mapping ? ${n}) forbidden;
            extraHosts = c.networking.extraHosts;
          in
          if missing != [ ] then
            throw "Blocky-Service-Records fehlen: ${lib.concatStringsSep ", " missing}"
          else if wrong != [ ] then
            throw "Blocky-Service-Records zeigen auf falsches Ziel: ${lib.concatStringsSep ", " wrong}"
          else if wildcard != [ ] then
            throw "Blocky-Wildcard-Basis-Mappings duerfen nicht mehr existieren: ${lib.concatStringsSep ", " wildcard}"
          else if !(lib.hasInfix "sonarr.example.com" extraHosts && lib.hasInfix "sonarr.lan" extraHosts) then
            throw "networking.extraHosts fehlt fuer hostlokale Auflösung: ${lib.concatStringsSep ", " extraHosts}"
          else
            pkgs.runCommand "blocky-service-records-ok" { } "echo ok > $out";

        checks.mediNix-split-horizon-off =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.domain = "example.com";
                  medinix.host.lanIp = "192.0.2.10";
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  medinix.ingress.splitHorizon = false;
                  medinix.sonarr.enable = true;
                  medinix.blocky.localRecords."extra.lan" = "192.0.2.20";
                };
              }).config;
            mapping = c.services.blocky.settings.customDNS.mapping;
          in
          if mapping ? "sonarr.lan" || mapping ? "sonarr.example.com" then
            throw "splitHorizon = false darf keine generierten Service-Records anlegen"
          else if mapping."extra.lan" != "192.0.2.20" then
            throw "splitHorizon = false muss lokale Blocky-Records behalten"
          else
            pkgs.runCommand "split-horizon-off-ok" { } "echo ok > $out";

        checks.mediNix-negative-blocky-local-collision =
          expectAssertion "blocky-local-collision" "collides with generated"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.sonarr.enable = true;
              medinix.blocky.localRecords."sonarr.lan" = "192.0.2.99";
            };

        checks.mediNix-navidrome-extauth =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.domain = "example.com";
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  medinix.ingress.auth.mode = "forward-auth";
                  medinix.ingress.auth.forwardAuthUpstream = "http://127.0.0.1:5170";
                  medinix.authProxyPresent = true;
                  medinix.navidrome.enable = true;
                  medinix.navidrome.setupCompleted = true;
                };
              }).config;
            env = c.systemd.services.navidrome.environment;
            caddyfile = pkgs.writeText "navidrome.Caddyfile" c.environment.etc."caddy-media/Caddyfile".text;
          in
          if env.ND_EXTAUTH_TRUSTEDSOURCES != "@" then
            throw "Navidrome ExtAuth.TrustedSources muss @ (Caddy-UDS) sein."
          else if env.ND_EXTAUTH_USERHEADER != "X-Auth-Request-User" then
            throw "Navidrome ExtAuth.UserHeader muss X-Auth-Request-User sein."
          else
            pkgs.runCommand "navidrome-extauth-ok"
              {
                nativeBuildInputs = [
                  pkgs.gnugrep
                  pkgs.coreutils
                ];
              }
              ''
                f=${caddyfile}
                grep -q 'forward_auth' "$f" || { echo 'FAIL: no forward_auth'; exit 1; }
                grep -q 'request_header -X-Auth-Request-User' "$f" || { echo 'FAIL: header not stripped'; exit 1; }
                grep -q 'X-Auth-Request-User' "$f" || { echo 'FAIL: header not copied'; exit 1; }
                echo 'ok: Navidrome runs behind forward_auth with stripped ExtAuth header' > $out
              '';

        # OIDC-native Request-Portale (2026-12-20): ReadMeABook (555) und
        # DroppedNeedle (556) HABEN natives OIDC und sind Pocket-ID-faehig.
        # Sie laufen als `stream` (App-OIDC, kein forward_auth, kein
        # allowUnauthenticated) und tragen die dafuer noetige Laufzeit-Umgebung.
        checks.mediNix-native-oidc-request-portals =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.domain = "example.com";
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  medinix.readmeabook = {
                    enable = true;
                    package = pkgs.hello;
                    databaseUrlCredential = "/var/lib/credstore.encrypted/readmeabook-db.cred";
                    setupCompleted = true;
                  };
                  medinix.droppedneedle = {
                    enable = true;
                    package = pkgs.hello;
                    setupCompleted = true;
                  };
                };
              }).config;
            readmeEnv = c.systemd.services.readmeabook.environment;
            droppedEnv = c.systemd.services.droppedneedle.environment;
            caddyfile =
              pkgs.writeText "oidc-request-portals.Caddyfile"
                c.environment.etc."caddy-media/Caddyfile".text;
          in
          if c.medinix.manifest.readmeabook.accessGroup != "stream" then
            throw "ReadMeABook muss accessGroup = stream (natives OIDC) sein."
          else if c.medinix.manifest.readmeabook.allowUnauthenticated then
            throw "ReadMeABook darf nicht allowUnauthenticated sein (natives OIDC)."
          else if c.medinix.manifest.droppedneedle.accessGroup != "stream" then
            throw "DroppedNeedle muss accessGroup = stream (natives OIDC) sein."
          else if c.medinix.manifest.droppedneedle.allowUnauthenticated then
            throw "DroppedNeedle darf nicht allowUnauthenticated sein (natives OIDC)."
          else if (readmeEnv.PUBLIC_URL or "") != "https://readmeabook.example.com" then
            throw "ReadMeABook PUBLIC_URL muss fuer den OIDC-Callback gesetzt sein."
          else if (droppedEnv.TRUSTED_PROXY_IPS or "") != "127.0.0.1,::1" then
            throw "DroppedNeedle TRUSTED_PROXY_IPS muss den Caddy-Loopback-Proxy listen."
          else if (droppedEnv.ALLOW_PASSWORD_LOGIN or "") != "false" then
            throw "DroppedNeedle ALLOW_PASSWORD_LOGIN muss standardmaessig false (Pocket ID) sein."
          else
            pkgs.runCommand "native-oidc-request-portals-ok"
              {
                nativeBuildInputs = [
                  pkgs.gnugrep
                  pkgs.coreutils
                ];
              }
              ''
                f=${caddyfile}
                grep -q 'readmeabook.example.com' "$f" || { echo 'FAIL: readmeabook vhost missing'; exit 1; }
                grep -q 'droppedneedle.example.com' "$f" || { echo 'FAIL: droppedneedle vhost missing'; exit 1; }
                if grep -q 'forward_auth' "$f"; then
                  echo 'FAIL: native OIDC portals must not be wrapped in forward_auth'; exit 1
                fi
                echo 'ok: 555/556 run as stream with native OIDC (Pocket ID), no forward_auth' > $out
              '';

        # Regressionsschutz gegen die Fehlannahme „555/556 seien wie Seerr“:
        # allowUnauthenticated auf ReadMeABook/DroppedNeedle bricht den Build.
        checks.mediNix-negative-readmeabook-oidc-ack =
          expectAssertion "readmeabook-oidc-ack" "ReadMeABook darf NICHT"
            {
              medinix.domain = "example.com";
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.readmeabook = {
                enable = true;
                package = pkgs.hello;
                databaseUrlCredential = "/var/lib/credstore.encrypted/readmeabook-db.cred";
                setupCompleted = true;
              };
              medinix.manifest.readmeabook.allowUnauthenticated = true;
            };

        checks.mediNix-negative-droppedneedle-oidc-ack =
          expectAssertion "droppedneedle-oidc-ack" "DroppedNeedle darf NICHT"
            {
              medinix.domain = "example.com";
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.droppedneedle = {
                enable = true;
                package = pkgs.hello;
                setupCompleted = true;
              };
              medinix.manifest.droppedneedle.allowUnauthenticated = true;
            };

        # OIDC-Pin (ADR-51): Jellyfin (SSO-Auth-Plugin), Audiobookshelf,
        # ReadMeABook und DroppedNeedle bleiben dauerhaft auf Pocket-ID-OIDC.
        # Kein Rueckfall auf Caddy-forward_auth/allowUnauthenticated/App-Login.
        checks.mediNix-oidc-pocket-id-pinned =
          let
            pinned = {
              jellyfin = "oidc-plugin";
              audiobookshelf = "oidc-native";
              readmeabook = "oidc-native";
              droppedneedle = "oidc-native";
            };
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.domain = "example.com";
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  medinix.jellyfin = {
                    enable = true;
                    sso.enable = true;
                  };
                  medinix.audiobookshelf = {
                    enable = true;
                    setupCompleted = true;
                  };
                  medinix.readmeabook = {
                    enable = true;
                    package = pkgs.hello;
                    databaseUrlCredential = "/var/lib/credstore.encrypted/readmeabook-db.cred";
                    setupCompleted = true;
                  };
                  medinix.droppedneedle = {
                    enable = true;
                    package = pkgs.hello;
                    setupCompleted = true;
                  };
                };
              }).config;
            bad = lib.filter (x: x != null) (
              lib.mapAttrsToList (
                name: mode:
                let
                  m = c.medinix.manifest.${name};
                in
                if m.authMode != mode || m.accessGroup != "stream" || m.allowUnauthenticated then
                  "${name}: authMode=${m.authMode}, accessGroup=${m.accessGroup}, allowUnauthenticated=${lib.boolToString m.allowUnauthenticated}"
                else
                  null
              ) pinned
            );
            caddyfile = pkgs.writeText "oidc-pinned.Caddyfile" c.environment.etc."caddy-media/Caddyfile".text;
          in
          if bad != [ ] then
            throw "OIDC-Pin verletzt: ${lib.concatStringsSep "; " bad}"
          else if !(lib.any (r: lib.hasInfix "SSO-Auth_5.1.1" r) c.systemd.tmpfiles.rules) then
            throw "Jellyfin SSO-Auth-Plugin muss im tmpfiles-Plan aktiv sein."
          else
            pkgs.runCommand "oidc-pocket-id-pinned-ok"
              {
                nativeBuildInputs = [
                  pkgs.gnugrep
                  pkgs.coreutils
                ];
              }
              ''
                f=${caddyfile}
                for host in jellyfin audiobookshelf readmeabook droppedneedle; do
                  grep -q "$host.example.com" "$f" || { echo "FAIL: $host vhost missing"; exit 1; }
                done
                if grep -q 'forward_auth' "$f"; then
                  echo 'FAIL: OIDC-pinned apps must not be wrapped in forward_auth'; exit 1
                fi
                echo 'ok: OIDC pin active for 551/552/555/556 (Pocket ID, no forward_auth)' > $out
              '';

        # Regressionsschutz OIDC-Pin: Jellyfin ohne SSO-Plugin,
        # Audiobookshelf mit allowUnauthenticated und Manifest-Drift brechen den Build.
        checks.mediNix-negative-oidc-pin-jellyfin-sso =
          expectAssertion "oidc-pin-jellyfin-sso" "[mediNix/551-jellyfin]"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.jellyfin.enable = true;
            };

        checks.mediNix-jellyfin-libraries-merge =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  medinix.jellyfin.enable = true;
                  medinix.jellyfin.sso.enable = true;
                  medinix.jellyfin.adminPasswordCredential = "/var/lib/credstore.encrypted/jellyfin-admin.cred";
                  medinix.radarr.enable = true;
                  medinix.sonarr.enable = true;
                  medinix.jellyfin.libraries.Anime = {
                    collectionType = "tvshows";
                    paths = [ "/srv/media/anime" ];
                  };
                  medinix.jellyfin.libraries.Filme.paths = [ "/srv/media/movies-custom" ];
                };
              }).config;
            libs = c.medinix.jellyfin.libraries;
          in
          if !(libs ? Filme && libs ? Serien && libs ? Anime && builtins.hasAttr "Hörbücher" libs) then
            throw "Jellyfin library merge test: Default-Bibliotheken oder explizites Anime fehlen."
          else if libs.Filme.paths != [ "/srv/media/movies-custom" ] then
            throw "Jellyfin library merge test: expliziter Pfad-Override hat nicht gewonnen."
          else
            pkgs.runCommand "jellyfin-libraries-merge-ok" { }
              "echo 'ok: Jellyfin-Defaults + explizite Overrides/Ergaenzungen gemerged' > $out";

        checks.mediNix-negative-jellyfin-manager-root-folder =
          expectAssertion "jellyfin-manager-root-folder" "[mediNix/551-jellyfin] Aktiver Media-Manager"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.jellyfin.enable = true;
              medinix.jellyfin.sso.enable = true;
              medinix.jellyfin.adminPasswordCredential = "/var/lib/credstore.encrypted/jellyfin-admin.cred";
              medinix.readarr.enable = true;
              medinix.readarr.rootFolder = "";
            };

        checks.mediNix-negative-jellyfin-library-paths =
          expectAssertion "jellyfin-library-paths" "[mediNix/551-jellyfin] Bibliothekspfade"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.jellyfin.enable = true;
              medinix.jellyfin.sso.enable = true;
              medinix.jellyfin.adminPasswordCredential = "/var/lib/credstore.encrypted/jellyfin-admin.cred";
              medinix.jellyfin.libraries = {
                Books = {
                  collectionType = "books";
                  paths = [ "/srv/media/books" ];
                };
                Audiobooks = {
                  collectionType = "books";
                  paths = [ "/srv/media/books/audiobooks" ];
                };
              };
            };

        checks.mediNix-negative-oidc-pin-audiobookshelf-unauth =
          expectAssertion "oidc-pin-audiobookshelf-unauth" "[mediNix/519] OIDC pin"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.audiobookshelf = {
                enable = true;
                setupCompleted = true;
              };
              medinix.manifest.audiobookshelf.allowUnauthenticated = true;
            };

        checks.mediNix-negative-oidc-pin-manifest-drift =
          expectAssertion "oidc-pin-manifest-drift" "[mediNix/519] OIDC pin"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.audiobookshelf = {
                enable = true;
                setupCompleted = true;
              };
              medinix.manifest.audiobookshelf.authMode = lib.mkForce "forward-auth";
            };

        # Geschaerfte WAN-Invariante (#121/#125): 55-Dienst mit WAN-Eintrag
        # braucht explizite Manifest-Freigabe (wanAllowed = true + WAN-Klasse).
        checks.mediNix-negative-core-wan-manifest =
          expectAssertion "core-wan-manifest" "[mediNix/519] WAN gate: WAN entry without manifest approval"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.jellyfin.enable = true;
              medinix.jellyfin.sso.enable = true;
              medinix.manifest.jellyfin.wanAllowed = lib.mkForce false;
            };

        checks.mediNix-negative-wan-core-no-class =
          expectAssertion "wan-core-no-class" "[mediNix/519] WAN gate: WAN entry without manifest approval"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.jellyfin.enable = true;
              medinix.jellyfin.sso.enable = true;
              medinix.manifest.jellyfin.accessGroup = lib.mkForce "internal";
              medinix.ingress.vhosts."jellyfin".accessGroup = lib.mkForce "public";
            };

        # Ein 55-Dienst darf per Vhost-Override effektiv LAN-only laufen
        # (Bootstrap/LAN-only-Host, Luigi-Klarstellung 2026-12-27), bleibt
        # aber im Manifest WAN-faehig (#257: wanAllowed + WAN-Klasse).
        # Positivtest: Override auf internal erzeugt eval-faehige
        # Konfiguration; die Assertion-Liste enthaelt keinen WAN-Gate-Fehler.
        checks.mediNix-negative-core-wan-lan-only-allowed =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  medinix.jellyfin.enable = true;
                  medinix.jellyfin.sso.enable = true;
                  medinix.ingress.vhosts."jellyfin".accessGroup = "internal";
                };
              }).config;
            wanFailures = lib.filter (a: !a.assertion && lib.hasInfix "WAN gate" a.message) c.assertions;
          in
          if wanFailures == [ ] then
            pkgs.runCommand "core-wan-lan-only-allowed-ok" { } "echo 'ok: 55 LAN-only override allowed' > $out"
          else
            throw "Positive test core-wan-lan-only-allowed: unexpected WAN-Gate failure(s): ${
              lib.concatStringsSep "; " (map (a: a.message) wanFailures)
            }";

        # #257 Vollstaendigkeit: ein aktiver 55-core-Dienst, dessen Manifest
        # auf internal zurueckgestuft wird, ist nicht mehr WAN-faehig und
        # muss rot sein (wanAllowed=false ist durch
        # mediNix-negative-core-wan-manifest abgedeckt).
        checks.mediNix-negative-core-not-wan-capable =
          expectAssertion "core-not-wan-capable"
            "[mediNix/519] WAN gate: active 55-core service(s) not WAN-capable"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.jellyfin.enable = true;
              medinix.jellyfin.sso.enable = true;
              medinix.manifest.jellyfin.accessGroup = lib.mkForce "internal";
            };

        # #249 Pocket ID "My apps" guest-visibility invariant for 55-core:
        # every WAN-exposed 55-core service must have pocketIdGroupRestricted = false
        # and pocketIdGroups = [ ]. Each mutation must turn red individually.
        checks.mediNix-negative-wan-gate-core-guest-restricted =
          expectAssertion "wan-gate-core-guest-restricted"
            "[mediNix/519] WAN gate: 55-core service(s) restricted in Pocket ID"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.jellyfin.enable = true;
              medinix.jellyfin.sso.enable = true;
              medinix.manifest.jellyfin.pocketIdGroupRestricted = lib.mkForce true;
            };

        checks.mediNix-negative-wan-gate-core-groups-nonempty =
          expectAssertion "wan-gate-core-groups-nonempty"
            "[mediNix/519] WAN gate: 55-core service(s) restricted in Pocket ID"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.jellyfin.enable = true;
              medinix.jellyfin.sso.enable = true;
              medinix.manifest.jellyfin.pocketIdGroups = lib.mkForce [ "admins" ];
            };

        # SSOT/F2: 511 (rendering), 513 (DDNS), and 515 (Blocky split-DNS) must
        # resolve the SAME effective accessGroup (vhost override wins).
        checks.mediNix-ingress-accessgroup-consistency =
          let
            cfgOf =
              group:
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.domain = "home.example.com";
                  medinix.host.lanIp = "192.0.2.10";
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  medinix.ingress.tls.mode = "internal";
                  medinix.ingress.auth.mode = "forward-auth";
                  medinix.ingress.auth.forwardAuthUpstream = "http://127.0.0.1:5170";
                  medinix.authProxyPresent = true;
                  medinix.dns.mode = "standalone";
                  medinix.dns.ddns.enable = true;
                  medinix.dns.ddns.zone = "example.com";
                  medinix.dns.ddns.cloudflareTokenCredential = "/var/lib/credstore.encrypted/cf-ddns.cred";
                  medinix.jellyfin.enable = true;
                  medinix.jellyfin.sso.enable = true;
                  medinix.jellyfin.adminPasswordCredential = "/var/lib/credstore.encrypted/jellyfin-admin.cred";
                  medinix.ingress.vhosts."jellyfin".accessGroup = lib.mkForce group;
                };
              }).config;
            none = cfgOf "none";
            pub = cfgOf "public";
            scriptOf = c: pkgs.writeText "accessgroup-ddns-script" c.systemd.services.cloudflare-ddns.script;
            caddyfileOf =
              c: pkgs.writeText "accessgroup.Caddyfile" c.environment.etc."caddy-media/Caddyfile".text;
            blockyHas = c: host: (c.services.blocky.settings.customDNS.mapping or { }) ? ${host};
          in
          pkgs.runCommand "ingress-accessgroup-consistency-ok"
            {
              nativeBuildInputs = [
                pkgs.gnugrep
                pkgs.coreutils
              ];
            }
            ''
              # accessGroup = "none" -> invisible everywhere
              if grep -q 'jellyfin.home.example.com' ${caddyfileOf none}; then
                echo "FAIL: 511 rendered a vhost for accessGroup = none"; exit 1
              fi
              if grep -q 'jellyfin.home.example.com' ${scriptOf none}; then
                echo "FAIL: 513 published a DNS name for accessGroup = none"; exit 1
              fi
              ${lib.optionalString (blockyHas none "jellyfin.home.example.com") ''
                echo "FAIL: 515 published a Blocky record for accessGroup = none"; exit 1
              ''}
              # accessGroup = "public" (override wins) -> visible everywhere
              grep -q 'forward_auth' ${caddyfileOf pub} || {
                echo "FAIL: 511 did not render forward_auth for a public override"; exit 1;
              }
              grep -q 'jellyfin.home.example.com' ${scriptOf pub} || {
                echo "FAIL: 513 did not publish DNS for a public override"; exit 1;
              }
              ${lib.optionalString (!(blockyHas pub "jellyfin.home.example.com")) ''
                echo "FAIL: 515 did not publish a Blocky record for a public override"; exit 1
              ''}
              echo "ok: 511/513/515 resolve the same effective accessGroup (vhost override wins)" > $out
            '';
        # R7: forward_auth must strip client-supplied identity headers BEFORE
        # copying the trusted ones (header-spoofing regression, checked on the
        # actually rendered Caddyfile).
        checks.mediNix-ingress-header-strip =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.domain = "example.com";
                  medinix.ingress.trustedCidrs = [
                    "10.0.0.0/8"
                    "192.168.0.0/16"
                  ];
                  medinix.ingress.auth.mode = "forward-auth";
                  medinix.ingress.auth.forwardAuthUpstream = "http://127.0.0.1:9999";
                  medinix.authProxyPresent = true;
                  medinix.seerr.enable = true; # public vhost → renders forward_auth
                  # 554 sets allowUnauthenticated = true since ADR-51, which
                  # makes 511 render NO forward_auth. This fixture tests the
                  # strip/forward_auth ORDER, not Seerr semantics — so the ack
                  # is forced off here to keep the render path under test.
                  medinix.manifest.seerr.allowUnauthenticated = lib.mkForce false;
                };
              }).config;
            caddyfile = pkgs.writeText "demo.Caddyfile" c.environment.etc."caddy-media/Caddyfile".text;
          in
          pkgs.runCommand "ingress-header-strip-ok"
            {
              nativeBuildInputs = [
                pkgs.gnugrep
                pkgs.coreutils
              ];
            }
            ''
              f=${caddyfile}
              grep -q 'forward_auth' "$f" || { echo "FAIL: no forward_auth rendered"; exit 1; }
              # F1: the strip MUST be request_header (response-only 'header' does
              # not protect the upstream against client-supplied identity headers).
              grep -q 'request_header' "$f" || { echo "FAIL: strip is not request_header"; exit 1; }
              req=$(grep -n 'request_header' "$f" | head -1 | cut -d: -f1)
              strip=$(grep -n -- '-Remote-User' "$f" | head -1 | cut -d: -f1)
              fa=$(grep -n 'forward_auth' "$f" | head -1 | cut -d: -f1)
              [ -n "$req" ] && [ -n "$strip" ] && [ -n "$fa" ] || { echo "FAIL: missing block"; exit 1; }
              [ "$req" -le "$strip" ] && [ "$strip" -lt "$fa" ] \
                || { echo "FAIL: order request_header($req) <= strip($strip) < forward_auth($fa) violated"; exit 1; }
              echo "ok: identity headers stripped on the REQUEST before forward_auth" > $out
            '';
        # R19: die Strip-Liste muss ein SUPERSET von copy_headers sein. Caddy
        # reicht alle uebrigen Client-Header an den Upstream durch — ein Dienst,
        # der einem nicht gestrippten Identitaets-Header vertraut, ist aus dem
        # WAN spoofbar. Der Check haelt beide Listen deckungsgleich.
        checks.mediNix-ingress-header-strip-superset =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.domain = "example.com";
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  medinix.ingress.auth.mode = "forward-auth";
                  medinix.ingress.auth.forwardAuthUpstream = "http://127.0.0.1:5170";
                  medinix.authProxyPresent = true;
                  medinix.seerr.enable = true;
                  medinix.manifest.seerr.allowUnauthenticated = lib.mkForce false;
                };
              }).config;
            caddyfile =
              pkgs.writeText "strip-superset.Caddyfile"
                c.environment.etc."caddy-media/Caddyfile".text;
          in
          pkgs.runCommand "ingress-header-strip-superset-ok"
            {
              nativeBuildInputs = [
                pkgs.gnugrep
                pkgs.gnused
                pkgs.coreutils
              ];
            }
            ''
              f=${caddyfile}
              # gestrippt: request_header -<H>
              grep -oE 'request_header -[A-Za-z][A-Za-z0-9-]*' "$f" \
                | sed 's/^request_header -//' | sort -u > stripped
              # kopiert: der copy_headers-Block (bis zur schliessenden Klammer).
              # `_` gehoert in die Zeichenklasse: sonst zerfaellt die Direktive
              # "copy_headers" in "copy" + "headers" und grep -vx entfernt sie nicht.
              grep -E '^[[:space:]]*copy_headers[[:space:]]' "$f" \
                | sed -E 's/^[[:space:]]*copy_headers[[:space:]]+//' \
                | tr ' ' '\n' | grep -v '^$' | sort -u > copied
              comm -23 copied stripped > missing
              if [ -s missing ]; then
                echo "FAIL: copied but not stripped: $(tr '\n' ' ' < missing)"; exit 1
              fi
              # Diese emittiert oauth2-proxy (517) — sie MUESSEN gestrippt sein.
              for h in X-Forwarded-User X-Forwarded-Email X-Forwarded-Groups \
                       X-Auth-Request-Groups X-WEBAUTH-USER Proxy-Authorization; do
                grep -q -- "request_header -$h" "$f" || {
                  echo "FAIL: $h is not stripped (oauth2-proxy identity header)"; exit 1;
                }
              done
              echo "ok: strip list is a superset of copy_headers" > $out
            '';

        # R15: a uid mismatch between registry and instance must fail — the
        # nftables `skuid` would otherwise target the wrong process.
        checks.mediNix-negative-uid-chain = expectAssertion "uid-chain" "R15 identity chain broken" {
          medinix.ingress.trustedCidrs = [
            "10.0.0.0/8"
            "192.168.0.0/16"
          ];
          medinix.vpn.enable = true;
          medinix.usenet-confinement.enable = true;
          medinix.sabnzbd.enable = true;
          services.vpnKillSwitch.ipv6 = true;
          services.vpnKillSwitch.instances.sabnzbd = lib.mkForce {
            enable = true;
            uid = 1;
          };
        };
        # R16: killswitch active + IPv6 enabled on the host + ipv6 = false
        # must fail (no unfiltered IPv6 escape).
        checks.mediNix-negative-vpn-ipv6 = expectAssertion "vpn-ipv6" "R16 fail-open IPv6" {
          medinix.ingress.trustedCidrs = [
            "10.0.0.0/8"
            "192.168.0.0/16"
          ];
          medinix.vpn.enable = true;
          medinix.usenet-confinement.enable = true;
          medinix.sabnzbd.enable = true;
        };
        # #118: zu breite allowedLanCidrs (Default-Route/LAN-Netz) muessen abbrechen.
        checks.mediNix-negative-vpn-allowedlan-wide =
          expectAssertion "vpn-allowedlan-wide" "allowedLanCidrs enthaelt"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.vpn.enable = true;
              medinix.usenet-confinement.enable = true;
              medinix.sabnzbd.enable = true;
              medinix.vpn.interface = "wg0";
              services.vpnKillSwitch.instances.sabnzbd.allowedLanCidrs = [ "192.168.0.0/16" ];
            };
        # #118: allowConfigWrite darf nicht auf true gedreht werden (Config-as-Code).
        checks.mediNix-negative-sabnzbd-configwrite =
          expectAssertion "sabnzbd-configwrite" "allowConfigWrite muss false bleiben"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.usenet-confinement.enable = true;
              medinix.sabnzbd.enable = true;
              medinix.sabnzbd.allowUnconfinedEgress = false;
              services.sabnzbd.allowConfigWrite = lib.mkForce true;
            };
        # Poka-Yoke: SABnzbd ohne usenet-confinement und ohne allowUnconfinedEgress muss scheitern
        checks.mediNix-negative-sabnzbd-unconfined =
          expectAssertion "sabnzbd-unconfined" "POKA-YOKE: FEHLBEDIENUNGSSCHUTZ AKTIV"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.sabnzbd.enable = true;
              medinix.sabnzbd.allowUnconfinedEgress = false;
              medinix.usenet-confinement.enable = false;
            };
        # F4: enabled vhosts + empty trustedCidrs must fail (must not bypass
        # the CIDR trust boundary).
        checks.mediNix-negative-vhost-cidrs = expectAssertion "vhost-cidrs" "trustedCidrs is empty" {
          medinix.sonarr.enable = true;
          medinix.ingress.trustedCidrs = [ ];
        };
        # F5: forward-auth without an explicit upstream must fail (Pocket-ID is
        # an OIDC OP, not a forward-auth proxy).
        checks.mediNix-negative-forward-auth-upstream =
          expectAssertion "forward-auth-upstream" "explicit forward-auth"
            {
              medinix.ingress.auth.mode = "forward-auth";
            };
        # F6: the acmeHost cert must cover the domain (else TLS breaks runtime).
        checks.mediNix-negative-acme-domain = expectAssertion "acme-domain" "does not cover" {
          medinix.domain = "other.net";
          medinix.ingress.tls.acmeHost = "example.com";
          medinix.ingress.tls.acmeCredential = "/var/lib/credstore.encrypted/cf-acme.cred";
        };
        # ── Red-Team Runde 3 (51-access, 2026-10-02) ──────────────────────
        # RT-2: first-run admin race on WAN-exposed stream services.
        checks.mediNix-negative-first-run = expectAssertion "first-run" "first-run setup" {
          medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
          medinix.audiobookshelf.enable = true;
          medinix.navidrome.enable = true;
        };
        # RT-5/F7: a declared vhost whose service enable flag cannot be
        # resolved must fail the build (was: silently dropped site).
        checks.mediNix-negative-vhost-unresolved = expectAssertion "vhost-unresolved" "cannot be resolved" {
          medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
          medinix.ingress.vhosts."ghost-app".accessGroup = "internal";
        };

        # ── Review 2026-10-17 (51-access): Fixes mit Fixture festgenagelt ──
        # F1: der Vhost-Override GEWINNT bei allowUnauthenticated. Hier widerruft
        # der Host die Manifest-Ack von seerr (554 setzt sie auf true) — der
        # public-vhost ist damit ungeschuetzt und muss den Build brechen.
        # Vorher war es ein ODER: das `false` war ein No-op, der Build blieb gruen.
        # Kein forward-auth-Modus: die Assertion greift genau dann ueber
        # `publicWithoutAuth` (bei forward-auth waere sie per Definition wahr).
        checks.mediNix-negative-ack-override-revokes =
          expectAssertion "ack-override-revokes" "without authentication"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.seerr.enable = true;
              medinix.ingress.vhosts.seerr.allowUnauthenticated = false;
            };

        # F2: der /setup-Guard von 512 prueft die WIRKSAME Exposure. Hier ist die
        # deklarierte Policy "internal", aber der Vhost-Override zieht pocket-id
        # ins WAN — der erste Besucher waere der IdP-Admin.
        checks.mediNix-negative-pocket-id-setup-vhost-override =
          expectAssertion "pocket-id-setup-vhost-override" "setup page is still OPEN"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.pocketId.enable = true;
              medinix.pocketId.exposure = "internal";
              medinix.pocketId.encryptionKeyCredential = "/var/lib/credstore.encrypted/pocket-id-encryption.cred";
              medinix.ingress.vhosts."pocket-id".accessGroup = "idp";
            };

        # F20: `idp` ist dem IdP selbst vorbehalten - ein fremder Dienst darf die
        # Klasse nicht per Vhost-Override waehlen (WAN, kein forward_auth).
        checks.mediNix-negative-idp-reserved =
          expectAssertion "idp-reserved" "reserved for the IdP itself"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.ingress.vhosts."jellyfin".accessGroup = "idp";
            };

        # F20: `stream` ist WAN-offen ohne Ingress-Auth; ein Dienst, dessen
        # Manifest etwas anderes deklariert, braucht die explizite Ack.
        checks.mediNix-negative-stream-unacked =
          expectAssertion "stream-unacked" "deviates from the manifest declaration"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.ingress.vhosts."seerr".accessGroup = "stream";
            };

        # WAN ist ausschliesslich fuer 55-core mit expliziter Manifest-Freigabe
        # plus die zentralen Edge-/IdP-Ausnahmen 511/512 erlaubt; ein
        # Vhost-Override darf keinen Zulieferer-Dienst ins WAN heben.
        checks.mediNix-negative-wan-non-core =
          expectAssertion "wan-non-core" "[mediNix/519] WAN gate: WAN entry outside 55-core/edge exceptions"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.sonarr.enable = true;
              medinix.ingress.vhosts."sonarr".accessGroup = "public";
            };

        # #121: Player-Apps sind LAN-only in 56-player; ein WAN-Eintrag in
        # jeder Dekade (hier 561) muss rot sein.
        checks.mediNix-negative-wan-player-app =
          expectAssertion "wan-player-app" "[mediNix/519] WAN gate: WAN entry outside 55-core/edge exceptions"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.manifest.player-wan-test = {
                enable = true;
                num = 561;
                hasDaemon = false;
                accessGroup = "public";
                wanAllowed = true;
                monitoring.enable = false;
              };
            };

        checks.mediNix-negative-wan-without-tls = expectAssertion "wan-without-tls" "without active TLS" {
          medinix.domain = "example.com";
          medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
          medinix.seerr.enable = true;
        };

        checks.mediNix-negative-wan-without-domain =
          expectAssertion "wan-without-domain" "without medinix.host.domain"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.ingress.tls.mode = "internal";
              medinix.seerr.enable = true;
            };

        # #257: 517 oauth2-proxy ist Auth-Backend hinter Caddy (UDS,
        # accessGroup = "none"), nie ein direkter WAN-vHost. Ein Override
        # auf public muss am WAN-Gate rot sein.
        checks.mediNix-negative-wan-oauth2-proxy-direct =
          expectAssertion "wan-oauth2-proxy-direct"
            "[mediNix/519] WAN gate: WAN entry outside 55-core/edge exceptions"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.oauth2Proxy.enable = true;
              medinix.ingress.vhosts."oauth2-proxy".accessGroup = "public";
            };

        # #257: WAN-Zielscope ist exakt 551-556; ein synthetischer
        # 557-Dienst mit wanAllowed + WAN-Klasse bleibt draussen.
        checks.mediNix-negative-wan-core-slot-outside =
          expectAssertion "wan-core-slot-outside"
            "[mediNix/519] WAN gate: WAN entry outside 55-core/edge exceptions"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.manifest.core-slot-test = {
                enable = true;
                num = 557;
                hasDaemon = false;
                accessGroup = "public";
                wanAllowed = true;
                monitoring.enable = false;
              };
            };

        # #257 (Alarm aus #258): tls.mode = "internal" ist LAN-only und
        # darf einen WAN-Dienst nicht legitimieren; WAN braucht ACME/custom.
        checks.mediNix-negative-wan-internal-tls =
          expectAssertion "wan-internal-tls" "without active TLS" {
            medinix.domain = "example.com";
            medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
            medinix.ingress.tls.mode = "internal";
            medinix.seerr.enable = true;
          };

        # ADR-51: 517 einschalten ohne https-Issuer, ohne versiegelte Secrets
        # oder mit leeren emailDomains waere ein Auth-Proxy, der still nicht
        # einloggt oder falsch vertraut -> Build-Fehler.
        checks.mediNix-negative-oauth2-issuer =
          expectAssertion "oauth2-issuer" "oidcIssuerUrl is missing or not https://"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.oauth2Proxy.enable = true;
            };

        checks.mediNix-negative-oauth2-issuer-http =
          expectAssertion "oauth2-issuer-http" "oidcIssuerUrl is missing or not https://"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.oauth2Proxy.enable = true;
              medinix.oauth2Proxy.oidcIssuerUrl = "http://id.example.com";
            };

        checks.mediNix-negative-oauth2-secrets =
          expectAssertion "oauth2-secrets" "sealed credential paths"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.oauth2Proxy.enable = true;
              medinix.oauth2Proxy.oidcIssuerUrl = "https://id.example.com";
            };

        checks.mediNix-negative-oauth2-email-domains =
          expectAssertion "oauth2-email-domains" "emailDomains is empty or contains an empty entry"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.oauth2Proxy.enable = true;
              medinix.oauth2Proxy.oidcIssuerUrl = "https://id.example.com";
              medinix.oauth2Proxy.clientSecretCredential = "/var/lib/credstore.encrypted/client.cred";
              medinix.oauth2Proxy.cookieSecretCredential = "/var/lib/credstore.encrypted/cookie.cred";
            };

        checks.mediNix-negative-oauth2-email-blank =
          expectAssertion "oauth2-email-blank" "emailDomains is empty or contains an empty entry"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.oauth2Proxy.enable = true;
              medinix.oauth2Proxy.oidcIssuerUrl = "https://id.example.com";
              medinix.oauth2Proxy.emailDomains = [ "" ];
              medinix.oauth2Proxy.clientSecretCredential = "/var/lib/credstore.encrypted/client.cred";
              medinix.oauth2Proxy.cookieSecretCredential = "/var/lib/credstore.encrypted/cookie.cred";
            };

        # F3: der Upstream-Vergleich toleriert Schema/Trailing-Slash. Genau das
        # dokumentierte Format (http://127.0.0.1:<pocket-id-port>) muss die
        # Assertion ausloesen, sonst zeigt forward_auth auf Pocket-ID selbst.
        checks.mediNix-negative-forward-auth-upstream-scheme =
          expectAssertion "forward-auth-upstream-scheme" "Pick one owner"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.ingress.auth.mode = "forward-auth";
              medinix.ingress.auth.forwardAuthUpstream = "http://127.0.0.1:5120";
              medinix.authProxyPresent = true;
              medinix.pocketId.enable = true;
              medinix.pocketId.setupCompleted = true;
              medinix.pocketId.encryptionKeyCredential = "/var/lib/credstore.encrypted/pocket-id-encryption.cred";
            };

        # F4: ein zu weiter CIDR-Prefix oeffnet lanAbort halb IPv4. Der
        # Optionstyp laesst "10.0.0.0/1" durch, die Assertion muss greifen.
        checks.mediNix-negative-cidr-prefix-too-wide =
          expectAssertion "cidr-prefix-too-wide" "overly broad prefix"
            {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/1" ];
              medinix.seerr.enable = true;
            };

        # Loopback ist kein LAN-Trust-Boundary und wird in trustedCidrs
        # abgelehnt; zusaetzlich blockiert lanAbort Loopback- und Gateway-
        # Adressen explizit (Hairpin-NAT-Schutz).
        checks.mediNix-negative-cidr-loopback =
          expectAssertion "cidr-loopback" "loopback is not a LAN trust boundary"
            {
              medinix.ingress.trustedCidrs = [ "127.0.0.0/8" ];
              medinix.seerr.enable = true;
            };

        checks.mediNix-caddy-lan-abort-explicit =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.domain = "example.com";
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  medinix.host.lanGateway = "10.0.0.1";
                  medinix.seerr.enable = true;
                };
              }).config;
            caddyfile =
              pkgs.writeText "lan-abort-explicit.Caddyfile"
                c.environment.etc."caddy-media/Caddyfile".text;
          in
          pkgs.runCommand "caddy-lan-abort-explicit-ok"
            {
              nativeBuildInputs = [
                pkgs.gnugrep
                pkgs.coreutils
              ];
            }
            ''
              grep -q '@explicit_blocked remote_ip 127.0.0.0/8 ::1/128 10.0.0.1' ${caddyfile} || {
                echo "FAIL: explicit loopback/gateway deny missing in Caddyfile"; exit 1;
              }
              echo "ok: explicit loopback/gateway deny rendered" > $out
            '';
        # #250 LAN/WG: eine oeffentliche CIDR in trustedCidrs wuerde
        # lanAbort fuer WAN-Quellen oeffnen — Assertion muss greifen
        # (bisher war nur der zu weite Prefix /1 gepinnt).
        checks.mediNix-negative-cidr-public =
          expectAssertion "cidr-public" "overly broad prefix"
            {
              medinix.ingress.trustedCidrs = [ "8.8.8.0/24" ];
              medinix.seerr.enable = true;
            };

        # #250: RFC 6598 nur als exaktes WG-Peer-Subnetz (Prefix >= /16).
        # Das pauschale 100.64.0.0/10 vertraut jedem CGNAT-Nachbarn.
        checks.mediNix-negative-cidr-cgnat-blanket =
          expectAssertion "cidr-cgnat-blanket" "overly broad prefix"
            {
              medinix.ingress.trustedCidrs = [
                "192.168.2.0/24"
                "100.64.0.0/10"
              ];
              medinix.seerr.enable = true;
            };

        # #250: Host-Bits gesetzt ist nicht kanonisch — Caddy wuerde still
        # auf das weitere Netz maskieren als geschrieben.
        checks.mediNix-negative-cidr-noncanonical =
          expectAssertion "cidr-noncanonical" "overly broad prefix"
            {
              medinix.ingress.trustedCidrs = [ "100.64.15.7/24" ];
              medinix.seerr.enable = true;
            };

        # #250 (positive): exaktes LAN- (RFC1918) + WG-Peer-Subnetz
        # (RFC6598 /24) rendert lanAbort mit genau diesen CIDRs, Loopback
        # und Gateway bleiben explizit geblockt, und accessGroup = "none"
        # rendert gar keinen vHost (sonarr.lan darf nicht auftauchen).
        checks.mediNix-caddy-lan-wg-trusted =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.domain = "example.com";
                  medinix.ingress.trustedCidrs = [
                    "192.168.2.0/24"
                    "100.64.15.0/24"
                  ];
                  # Seerr ist WAN (public): Fixture assertion-sauber mit
                  # ACME statt ohne WAN-TLS (#257).
                  medinix.ingress.tls.acmeHost = "example.com";
                  medinix.ingress.tls.acmeCredential = "/var/lib/credstore.encrypted/cf-acme.cred";
                  medinix.host.lanGateway = "192.168.2.1";
                  medinix.seerr.enable = true;
                  medinix.sonarr.enable = true;
                  medinix.ingress.vhosts.sonarr.accessGroup = "none";
                };
              }).config;
            caddyfile =
              pkgs.writeText "lan-wg-trusted.Caddyfile"
                c.environment.etc."caddy-media/Caddyfile".text;
          in
          pkgs.runCommand "caddy-lan-wg-trusted-ok"
            {
              nativeBuildInputs = [
                pkgs.gnugrep
                pkgs.coreutils
              ];
            }
            ''
              grep -q '@blocked not remote_ip 192.168.2.0/24 100.64.15.0/24' ${caddyfile} || {
                echo "FAIL: lanAbort does not carry exactly the LAN+WG trustedCidrs"; exit 1;
              }
              grep -q '@explicit_blocked remote_ip 127.0.0.0/8 ::1/128 192.168.2.1' ${caddyfile} || {
                echo "FAIL: explicit loopback/gateway deny missing in Caddyfile"; exit 1;
              }
              grep -q 'seerr.lan' ${caddyfile} || {
                echo "FAIL: active service has no .lan site"; exit 1;
              }
              if grep -q 'sonarr.lan' ${caddyfile}; then
                echo "FAIL: accessGroup = none rendered a vhost"; exit 1;
              fi
              echo "ok: LAN/WG trustedCidrs rendered, loopback/gateway denied, none has no vhost" > $out
            '';
        # RT-1/RT-3/RT-5 (positive): ntfy's vhost (enable flag under
        # observability) must render, the admin endpoint must be the hardened
        # unix socket, and access logging must be active.
        checks.mediNix-ntfy-vhost-and-admin-socket =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  medinix.observability.ntfy.enable = true;
                };
              }).config;
            caddyfile = pkgs.writeText "ntfy.Caddyfile" c.environment.etc."caddy-media/Caddyfile".text;
          in
          pkgs.runCommand "ntfy-vhost-and-admin-socket-ok"
            {
              nativeBuildInputs = [
                pkgs.gnugrep
                pkgs.coreutils
              ];
            }
            ''
              grep -q 'ntfy.lan' ${caddyfile} || {
                echo "FAIL: ntfy vhost (observability enable path) not rendered"; exit 1;
              }
              grep -q 'admin unix//run/caddy-media/admin.sock' ${caddyfile} || {
                echo "FAIL: admin endpoint is not the hardened unix socket"; exit 1;
              }
              grep -q 'output stdout' ${caddyfile} || {
                echo "FAIL: access logging not enabled"; exit 1;
              }
              echo 'ok: ntfy vhost rendered; admin socket + access logs active' > $out
            '';
        # RT-7: trustedCidrs is interpolated into the Caddyfile — an injection
        # payload must fail the eval (type check, analogous to F9).
        checks.mediNix-negative-cidr-injection =
          let
            testConfig = lib.nixosSystem {
              inherit system;
              modules = baseModules {
                medinix.ingress.trustedCidrs = [ "10.0.0.0/8 }" ];
              };
            };
            evalResult = builtins.tryEval testConfig.config.system.build.toplevel.drvPath;
          in
          if evalResult.success then
            throw "Negative Test Failed: trustedCidrs with a Caddyfile-injection payload should fail to evaluate, but it succeeded!"
          else
            pkgs.runCommand "negative-cidr-injection-ok" { }
              "echo 'Negative test passed: trustedCidrs type rejects injection payloads' > $out";

        # ── Negativtests fuer die am 2026-10-15 neu gebauten Gates ───────────
        # Bisher waren Dekaden-Check, Verdrahtungs-Invariante, Slot-0-Regel und
        # Ankreuzbogen nur per Handprobe bewiesen. Ab jetzt prueft die CI sie
        # dauerhaft (Lehre aus der Roadmap: "eine kaputte Konfiguration muss brechen").

        # (1) ADR-0000 §2: Slot 0 ist die Block-ID eines Ordners - nie ein Daemon.
        checks.mediNix-negative-slot0-daemon = expectAssertion "slot0-daemon" "Slot 0 ist reserviert" {
          medinix.manifest.slotprobe = {
            enable = true;
            num = 550;
            unitName = "slotprobe";
            transport = "tcp";
            stateMode = "stateless";
            realization = "module";
            hardeningProfile = "base";
            accessGroup = "internal";
            monitoring.enable = false;
          };
        };

        # (2) Verdrahtungs-Invariante: die Engine setzt serviceConfig.User per
        # mkOptionDefault; eine Modul-Definition gewinnt und MUSS auffallen.
        checks.mediNix-negative-identity-wired =
          expectAssertion "identity-wired" "laeuft nicht unter dem abgeleiteten Benutzer"
            {
              medinix.sonarr.enable = true;
              systemd.services.sonarr.serviceConfig.User = lib.mkForce "root";
            };

        # (3) Ankreuzbogen: ui.group/ops.priority sind Enums, ops.ramBudget ist ein
        # Format-Pattern. Das sind TYPfehler (kein Assertion-Pfad) - und NixOS-Typen
        # sind lazy. Deshalb prueft dieser Test ein PAAR: kaputt muss scheitern UND
        # korrigiert muss durchlaufen (sonst waere "gruen aus dem falschen Grund").
        # #176: gesplittet (group/ram) und nur Manifest-Wert statt
        # toplevel-Closure evaluieren -> Eval-Spitze pro Check statt kumulativ.
        checks.mediNix-negative-ankreuzbogen-group =
          let
            probe = extra: {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.manifest.probe = {
                enable = true;
                num = 549;
                unitName = "probe";
                transport = "tcp";
                stateMode = "stateless";
                realization = "module";
                hardeningProfile = "base";
                accessGroup = "internal";
                hasDaemon = false;
                monitoring.enable = false;
              }
              // extra;
            };
            evaluates =
              extra:
              (builtins.tryEval (
                builtins.deepSeq
                  (lib.nixosSystem {
                    inherit system;
                    modules = baseModules (probe extra);
                  }).config.medinix.manifest.probe
                  true
              )).success;
          in
          if evaluates { ui.group = "Bogus"; } then
            throw "ankreuzbogen-group: Bogus akzeptiert"
          else if !(evaluates { ui.group = "Observability"; }) then
            throw "ankreuzbogen-group: gueltig scheitert"
          else
            pkgs.runCommand "negative-ankreuzbogen-group-ok" { } "echo ok > $out";
        checks.mediNix-negative-ankreuzbogen-ram =
          let
            probe = extra: {
              medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
              medinix.manifest.probe = {
                enable = true;
                num = 549;
                unitName = "probe";
                transport = "tcp";
                stateMode = "stateless";
                realization = "module";
                hardeningProfile = "base";
                accessGroup = "internal";
                hasDaemon = false;
                monitoring.enable = false;
              }
              // extra;
            };
            evaluates =
              extra:
              (builtins.tryEval (
                builtins.deepSeq
                  (lib.nixosSystem {
                    inherit system;
                    modules = baseModules (probe extra);
                  }).config.medinix.manifest.probe
                  true
              )).success;
          in
          if evaluates { ops.ramBudget = "viel"; } then
            throw "ankreuzbogen-ram: viel akzeptiert"
          else if !(evaluates { ops.ramBudget = "2.5G"; }) then
            throw "ankreuzbogen-ram: gueltig scheitert"
          else
            pkgs.runCommand "negative-ankreuzbogen-ram-ok" { } "echo ok > $out";
        # F2 regression: *arr's AUTH__METHOD must follow the RESOLVED vhost
        # exposure — External only behind forward_auth (public), never on
        # internal (where 511 renders no forward_auth).
        checks.mediNix-arr-auth-method =
          let
            common = {
              medinix.ingress.trustedCidrs = [
                "10.0.0.0/8"
                "192.168.0.0/16"
              ];
              medinix.ingress.auth.mode = "forward-auth";
              medinix.ingress.auth.forwardAuthUpstream = "http://127.0.0.1:5170";
              medinix.authProxyPresent = true;
              medinix.sonarr.enable = true;
            };
            authOf =
              extra:
              (lib.nixosSystem {
                inherit system;
                modules = baseModules common ++ [ extra ];
              }).config.systemd.services.sonarr.environment.SONARR__AUTH__METHOD;
            internal = authOf { };
            public = authOf { medinix.ingress.vhosts."sonarr".accessGroup = lib.mkForce "public"; };
          in
          pkgs.runCommand "arr-auth-method-ok" { } ''
            test "${internal}" = "Forms" || { echo "FAIL: internal sonarr AUTH__METHOD=${internal} (want Forms)"; exit 1; }
            test "${public}" = "External" || { echo "FAIL: public sonarr AUTH__METHOD=${public} (want External)"; exit 1; }
            echo "ok: arr auth method follows the resolved vhost exposure" > $out
          '';

        # H12b: standalone mode must own caddy-media ONLY. A phantom
        # systemd.services.caddy (511 set OOMScoreAdjust on the unit path with
        # mkIf on the value) must never materialize; global mode keeps it.
        checks.mediNix-caddy-single-owner =
          let
            cfgOf =
              extra:
              (lib.nixosSystem {
                inherit system;
                modules = baseModules (
                  {
                    medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  }
                  // extra
                );
              }).config;
            standalone = cfgOf { medinix.ingress.mode = "standalone"; };
            standaloneCaddyfile =
              pkgs.writeText "caddy-single-owner.Caddyfile"
                standalone.environment.etc."caddy-media/Caddyfile".text;
            global = cfgOf {
              medinix.ingress.mode = "global";
              services.caddy.enable = true;
            };
          in
          if standalone.systemd.services ? caddy then
            throw "H12b: standalone materialized a phantom systemd.services.caddy."
          else if !(standalone.systemd.services ? caddy-media) then
            throw "H12b: standalone is missing the caddy-media unit."
          else if !(global.systemd.services ? caddy) then
            throw "H12b: global mode is missing the systemd.services.caddy unit."
          else if global.systemd.services.caddy.serviceConfig.OOMScoreAdjust != -900 then
            throw "H12b: global caddy unit lost its OOMScoreAdjust."
          else
            pkgs.runCommand "caddy-single-owner-ok"
              {
                nativeBuildInputs = [ pkgs.caddy ];
              }
              ''
                                export HOME=$TMPDIR XDG_DATA_HOME=$TMPDIR/data XDG_CONFIG_HOME=$TMPDIR/config
                                caddy validate --config ${standaloneCaddyfile} --adapter caddyfile
                                printf '{ invalid-directive-xyz }
                ' > invalid.Caddyfile
                                if caddy validate --config invalid.Caddyfile --adapter caddyfile >/dev/null 2>&1; then
                                  echo "FAIL: caddy validate akzeptierte absichtlich ungueltiges Caddyfile"; exit 1
                                fi
                                echo 'ok: standalone => caddy-media only; global => caddy (+OOMScoreAdjust); Caddyfile valid; Negativtest rot' > $out
              '';

        # H28: mediNix-owned InaccessiblePaths must be existence-tolerant
        # ("-" prefix, systemd.exec). Without it a missing path (/run/secrets,
        # or a foreign /var/lib/<svc> before its first run) aborts the unit with
        # 226/NAMESPACE at mount-namespace setup.
        checks.mediNix-inaccessible-paths-optional =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  medinix.sabnzbd.enable = true;
                  medinix.jellyfin.enable = true;
                  medinix.jellyfin.sso.enable = true;
                  medinix.audiobookshelf.enable = true;
                  medinix.navidrome.enable = true;
                  medinix.ingress.auth.mode = "forward-auth";
                  medinix.ingress.auth.forwardAuthUpstream = "http://127.0.0.1:5170";
                  medinix.authProxyPresent = true;
                };
              }).config;
            watched = [
              "caddy-media"
              "sabnzbd"
              "jellyfin"
              "audiobookshelf"
              "navidrome"
            ];
            entries = lib.flatten (
              map (n: c.systemd.services.${n}.serviceConfig.InaccessiblePaths or [ ]) watched
            );
            bad = lib.filter (e: !(lib.hasPrefix "-" e)) entries;
          in
          if bad == [ ] then
            pkgs.runCommand "inaccessible-paths-optional-ok" { } ''
              echo 'ok: all mediNix InaccessiblePaths are existence-tolerant (- prefix)' > $out
            ''
          else
            throw "H28: InaccessiblePaths without '-' prefix (aborts unit when path is missing): ${toString bad}";

        # H29: a unit must never hide its OWN StateDirectory via peer
        # isolation. The factory excluded by unit name; unit "caddy-media" vs
        # registry key "caddy" slipped through, making /var/lib/caddy-5110
        # inaccessible to caddy itself (EACCES).
        checks.mediNix-own-state-not-inaccessible =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                };
              }).config;
            # caddy-media is the factory unit whose name differs from its
            # registry key ("caddy") — the H29 trigger. Other services cannot be
            # forced here without surfacing a separate StateDirectory conflict
            # with their nixpkgs modules (tracked separately).
            watched = [ "caddy-media" ];
            checkUnit =
              n:
              let
                u = c.systemd.services.${n};
                sds = u.serviceConfig.StateDirectory or [ ];
                sdList = if lib.isList sds then sds else lib.optional (sds != null) sds;
                own = map (s: if lib.hasPrefix "/" s then s else "/var/lib/${s}") sdList;
                ip = map (e: lib.removePrefix "-" e) (u.serviceConfig.InaccessiblePaths or [ ]);
              in
              lib.filter (p: lib.elem p own) ip;
            bad = lib.flatten (map checkUnit watched);
          in
          if bad == [ ] then
            pkgs.runCommand "own-state-not-inaccessible-ok" { } ''
              echo 'ok: no unit hides its own StateDirectory' > $out
            ''
          else
            throw "H29: unit hides its own StateDirectory in InaccessiblePaths: ${toString bad}";

        # H30: the registry stateDir is the single owner of a service's state
        # path. Every rendered StateDirectory must equal the registry value —
        # for factory units AND for nixpkgs-backed services (sabnzbd derives
        # StateDirectory from services.sabnzbd.stateDir).
        checks.mediNix-registry-statedir-consistent =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  medinix.sabnzbd.enable = true;
                };
              }).config;
            registry = (import ./5-medinix-core/lib/framework.nix { inherit lib; }).deriveServices (
              c.medinix.manifest or { }
            );
            wantOf = u: if (u.stateDir or null) == null then null else lib.removePrefix "/var/lib/" u.stateDir;
            badFactory = lib.flatten (
              lib.mapAttrsToList (
                n: u:
                let
                  got = c.systemd.services.${n}.serviceConfig.StateDirectory or null;
                  want = wantOf u;
                in
                lib.optional (got != want) "${n}: StateDirectory=${toString got} != registry ${toString want}"
              ) (c.medinix.factoryUnits or { })
            );
            sabWant = wantOf registry.sabnzbd;
            sabGot = c.systemd.services.sabnzbd.serviceConfig.StateDirectory or null;
            badSab = lib.optional (
              sabGot != sabWant
            ) "sabnzbd: StateDirectory=${toString sabGot} != registry ${toString sabWant}";
            bad = badFactory ++ badSab;
          in
          if bad == [ ] then
            pkgs.runCommand "registry-statedir-consistent-ok" { } ''
              echo 'ok: registry stateDir == generated StateDirectory' > $out
            ''
          else
            throw "H30: StateDirectory diverges from the registry: ${toString bad}";

        # #249: bare domain apex redirects to Pocket ID ("My apps") and no
        # static unauthenticated landing page (dashboard.lan / file_server) is rendered.
        checks.mediNix-apex-redirect-pocket-id =
          let
            cfgOf =
              tlsMode:
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  medinix.domain = "home.example.com";
                  medinix.pocketId.enable = true;
                  medinix.pocketId.setupCompleted = true;
                  medinix.pocketId.encryptionKeyCredential = "/var/lib/credstore.encrypted/pid.cred";
                  medinix.ingress.tls.mode = tlsMode;
                };
              }).config;
            plain = cfgOf "off";
            tls = cfgOf "internal";
            plainCaddyfile = pkgs.writeText "apex-plain.Caddyfile" (
              plain.environment.etc."caddy-media/Caddyfile".text
            );
            tlsCaddyfile = pkgs.writeText "apex-tls.Caddyfile" (
              tls.environment.etc."caddy-media/Caddyfile".text
            );
          in
          pkgs.runCommand "apex-redirect-pocket-id-ok" { } ''
            grep -q 'redir http://pocket-id.home.example.com 302' ${plainCaddyfile} \
              || { echo "FAIL #249: plain apex redirect to Pocket ID missing"; exit 1; }
            grep -q 'redir https://pocket-id.home.example.com 302' ${tlsCaddyfile} \
              || { echo "FAIL #249: TLS apex redirect to Pocket ID missing"; exit 1; }
            if grep -q 'dashboard\.lan' ${plainCaddyfile} ${tlsCaddyfile}; then
              echo "FAIL #249: obsolete dashboard.lan still rendered"; exit 1
            fi
            if grep -q 'file_server' ${plainCaddyfile} ${tlsCaddyfile}; then
              echo "FAIL #249: static landing file_server still rendered"; exit 1
            fi
            echo "ok: apex redirects to Pocket ID; no static landing page" > $out
          '';

        checks.mediNix-firewall-managed =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules { medinix.hostIntegration.firewall = "managed"; };
              }).config;
          in
          if c.networking.firewall.enable then
            pkgs.runCommand "firewall-managed-ok" { } "echo 'ok: firewall=managed enables the firewall' > $out"
          else
            throw "C1 failed: hostIntegration.firewall = managed did not enable networking.firewall.enable.";

        checks.mediNix-smoke =
          (lib.nixosSystem {
            inherit system;
            modules = [
              self.nixosModules.default
              (import ./5-medinix-core/50-foundation/506-smoke-tests.nix {
                inherit pkgs;
                inputs = { inherit self; };
              }).module
              {
                medinix.enable = true;
                boot.loader.grub.enable = false;
                fileSystems."/" = {
                  device = "none";
                  fsType = "tmpfs";
                };
                system.stateVersion = "24.11";
              }
              testHostAccess
            ];
          }).config.system.build.toplevel;

        # ── Phase-2-Loeschtest: 551-jellyfin.nix entfernt den Dienst restlos ──
        checks.mediNix-negative-delete-jellyfin =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  disabledModules = [ "${self}/5-medinix-core/55-core/551-jellyfin.nix" ];
                  medinix.ingress.mode = "standalone";
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                };
              }).config;
            caddyText = c.environment.etc."caddy-media/Caddyfile".text or "";
          in
          if c.medinix.manifest ? jellyfin then
            throw "Loeschtest 551-jellyfin: Manifest-Eintrag existiert weiterhin."
          else if lib.hasInfix "jellyfin" caddyText then
            throw "Loeschtest 551-jellyfin: gerendertes Caddyfile enthaelt weiterhin jellyfin."
          else
            pkgs.runCommand "negative-delete-jellyfin-ok" { } ''
              echo 'ok: 551-jellyfin entfernt Manifest + Caddyfile restlos' > $out
            '';

        # ── Dezimalrahmen-Enforcer (Priorität 1, neben der Ratsche) ─────────
        checks.decimal-framework = decimalFrameworkCheck;

        # ── Zero-Side-Effects: nixosModules.default darf ohne Opt-in keine
        # Host-/Hardware-Werte setzen und keine Host-Optionen beeinflussen.
        checks.mediNix-zero-side-effects =
          let
            zeroBase = {
              boot.loader.grub.enable = false;
              fileSystems."/" = {
                device = "none";
                fsType = "tmpfs";
              };
              system.stateVersion = "24.11";
              nixpkgs.config.allowUnfree = true;
            };
            bare = lib.nixosSystem {
              inherit system;
              modules = [ zeroBase ];
            };
            withCore = lib.nixosSystem {
              inherit system;
              modules = [
                zeroBase
                self.nixosModules.default
              ];
            };
            wc = withCore.config;
            bc = bare.config;
            coreOptionFiles =
              opt: map (f: toString f) (lib.filter (f: lib.hasInfix "5-medinix-core" (toString f)) opt.files);
            provenanceViolations =
              lib.concatMap
                (
                  pair:
                  let
                    name = pair.name;
                    files = coreOptionFiles pair.opt;
                  in
                  lib.optional (files != [ ]) "options.${name}.files: ${lib.concatStringsSep ", " files}"
                )
                [
                  {
                    name = "hardware.graphics.enable";
                    opt = withCore.options.hardware.graphics.enable;
                  }
                  {
                    name = "boot.kernelParams";
                    opt = withCore.options.boot.kernelParams;
                  }
                  {
                    name = "boot.extraModprobeConfig";
                    opt = withCore.options.boot.extraModprobeConfig;
                  }
                  {
                    name = "systemd.network.networks";
                    opt = withCore.options.systemd.network.networks;
                  }
                  {
                    name = "nix.gc.automatic";
                    opt = withCore.options.nix.gc.automatic;
                  }
                  {
                    name = "powerManagement.cpuFreqGovernor";
                    opt = withCore.options.powerManagement.cpuFreqGovernor;
                  }
                ];
            activeBadAssertions = lib.filter (
              a:
              (a.assertion or true) == false
              && (
                lib.hasInfix "[mediNix/hostHygiene]" (a.message or "")
                || lib.hasInfix "[mediNix/55-core]" (a.message or "")
              )
            ) (wc.assertions or [ ]);
            violations =
              lib.optionals (wc.medinix.role != "none") [
                "medinix.role != none (${toString wc.medinix.role})"
              ]
              ++ lib.optionals (wc.systemd.network.networks != { }) [
                "systemd.network.networks != {}"
              ]
              ++ lib.optionals (wc.systemd.network.enable != false) [
                "systemd.network.enable != false"
              ]
              ++ lib.optionals (wc.networking.useNetworkd != false) [
                "networking.useNetworkd != false"
              ]
              ++ lib.optionals (wc.services.networkd-dispatcher.enable != false) [
                "services.networkd-dispatcher.enable != false"
              ]
              ++ lib.optionals (wc.services.cage.enable != false) [
                "services.cage.enable != false"
              ]
              ++ lib.optionals (wc.services.chrony.enable != bc.services.chrony.enable) [
                "services.chrony.enable != bare"
              ]
              ++ lib.optionals (wc.services.timesyncd.enable != bc.services.timesyncd.enable) [
                "services.timesyncd.enable != bare"
              ]
              ++ lib.optionals (wc.networking.nftables.enable != bc.networking.nftables.enable) [
                "networking.nftables.enable != bare"
              ]
              ++ lib.optionals ((wc.networking.nftables.tables or { }) ? medinix-dns-egress) [
                "networking.nftables.tables.medinix-dns-egress present with role none"
              ]
              ++ lib.optionals (wc.nix.gc.automatic != false) [
                "nix.gc.automatic != false"
              ]
              ++ lib.optionals (wc.powerManagement.cpuFreqGovernor != null) [
                "powerManagement.cpuFreqGovernor != null"
              ]
              ++ lib.optionals (wc.boot.extraModprobeConfig != bc.boot.extraModprobeConfig) [
                "boot.extraModprobeConfig != bare"
              ]
              ++ lib.optionals (wc.boot.kernelParams != bc.boot.kernelParams) [
                "boot.kernelParams != bare"
              ]
              ++ lib.optionals (wc.hardware.graphics.enable != bc.hardware.graphics.enable) [
                "hardware.graphics.enable != bare"
              ]
              ++ provenanceViolations
              ++ lib.optionals (activeBadAssertions != [ ]) [
                "aktive Host-Assertions: ${toString (map (a: a.message or "?") activeBadAssertions)}"
              ];
          in
          if violations != [ ] then
            throw ("mediNix-zero-side-effects fehlgeschlagen:\n  " + lib.concatStringsSep "\n  " violations)
          else
            pkgs.runCommand "mediNix-zero-side-effects-ok" { } "echo 'zero side effects ok' > $out";

        # ── NTS-Guardrail: Negativ-Evals (Rolle minimal) ─────────────────────
        checks.mediNix-negative-timesyncd =
          expectMinimalAssertion "timesyncd" "[mediNix/nts] services.timesyncd"
            {
              services.timesyncd.enable = true;
              services.chrony.enable = false;
            };
        checks.mediNix-negative-chrony-no-nts =
          expectMinimalAssertion "chrony-no-nts" "[mediNix/nts] Unauthentifiziertes NTP"
            {
              services.chrony.enableNTS = false;
            };
        checks.mediNix-negative-dns-plaintext =
          expectMinimalAssertion "dns-plaintext"
            "[mediNix/dns] Veraltet & unsicher — nur DNS-over-TLS (DoT) erlaubt"
            {
              networking.nameservers = lib.mkForce [ "1.1.1.1" ];
            };
        checks.mediNix-negative-dns-opportunistic =
          expectMinimalAssertion "dns-opportunistic"
            "[mediNix/dns] Veraltet & unsicher — nur DNS-over-TLS (DoT) erlaubt"
            {
              services.resolved.settings = lib.mkForce {
                Resolve = {
                  DNSOverTLS = "opportunistic";
                  DNS = [ "9.9.9.9#dns.quad9.net" ];
                  FallbackDNS = [ ];
                };
              };
            };

        checks.mediNix-negative-home-arpa =
          let
            minimalBase = {
              boot.loader.grub.enable = false;
              fileSystems."/" = {
                device = "none";
                fsType = "tmpfs";
              };
              system.stateVersion = "24.11";
              nixpkgs.config.allowUnfree = true;
            };
            asrt =
              (lib.nixosSystem {
                inherit system;
                modules = [
                  self.nixosModules.minimal
                  minimalBase
                  { networking.domain = "home." + "arpa"; }
                ];
              }).config.assertions;
            hit = lib.findFirst (a: !a.assertion && lib.hasInfix ("home." + "arpa") a.message) null asrt;
          in
          if hit == null then
            throw "Negative test home-arpa: assertion not found."
          else if hit.assertion then
            throw "Negative test home-arpa: assertion evaluated true."
          else
            pkgs.runCommand "negative-home-arpa-ok" { }
              "echo 'ok: home-arpa fired for the right reason' > $out";

        # ── Negativ-Test: Zero-Password-Policy (interaktive Passwoerter) ──
        checks.mediNix-negative-password-auth =
          let
            minimalBase = {
              boot.loader.grub.enable = false;
              fileSystems."/" = {
                device = "none";
                fsType = "tmpfs";
              };
              system.stateVersion = "24.11";
              nixpkgs.config.allowUnfree = true;
            };
            asrt =
              (lib.nixosSystem {
                inherit system;
                modules = [
                  self.nixosModules.minimal
                  minimalBase
                  {
                    users.users.medinix.initialPassword = "x";
                  }
                ];
              }).config.assertions;
            needle = "Interaktive Passwoerter sind gesperrt";
            hit = lib.findFirst (a: !a.assertion && lib.hasInfix needle a.message) null asrt;
          in
          if hit == null then
            throw "Negative test password-auth: assertion containing '${needle}' not found."
          else if hit.assertion then
            throw "Negative test password-auth: assertion '${needle}' evaluated true (not enforced)."
          else
            pkgs.runCommand "negative-password-auth-ok" { }
              "echo 'ok: Interaktive Passwoerter werden abgewiesen' > $out";

        # ── Vollstaendige Verbots-Ratsche: 5 Verstoesse scheitern einzeln ──
        # #176: ein Check pro Verstoss (eine NixOS-Eval pro Shard-Check).
        checks.mediNix-negative-banned-docker =
          expectMinimalAssertion "banned-docker" "[mediNix/architecture] Docker-Daemon"
            { virtualisation.docker.enable = true; };
        checks.mediNix-negative-banned-cron =
          expectMinimalAssertion "banned-cron" "[mediNix/architecture] services.cron"
            { services.cron.enable = true; };
        checks.mediNix-negative-banned-tailscale =
          expectMinimalAssertion "banned-tailscale" "[mediNix/policy] VERBOTEN (Altlast/Policy)"
            { services.tailscale.enable = true; };
        checks.mediNix-negative-banned-hd-idle =
          expectMinimalAssertion "banned-hd-idle" "[mediNix/policy] VERBOTEN (Altlast/Policy)"
            [
              {
                options.services.hd-idle.enable = lib.mkOption {
                  type = lib.types.bool;
                  default = false;
                };
              }
              { services.hd-idle.enable = true; }
            ];
        checks.mediNix-negative-banned-openssh-root =
          expectMinimalAssertion "banned-openssh-root" "[mediNix/policy] VERBOTEN (Altlast/Policy)"
            {
              services.openssh.enable = true;
              services.openssh.settings.PermitRootLogin = "yes";
            };
        # ── Frameband-Guardrail (ADR-0000 §4, L-048) ────────────────────────
        # "Kein Fremd-Konto im reservierten Band projectDigit*1000..+999".
        # AB-040: geprueft wird das ABGELEITETE Ergebnis (users.users) -> das
        # gehoert in einen check, nicht in eine Assertion (Assertions laufen
        # waehrend der Config-Auswertung und lesen nur Quellen). Als Assertion
        # scheiterte jede Konfiguration mit synthetischem Manifest-Dienst.
        # Legitim sind Konten aus der statischen SSoT (5-medinix-core/lib/framework.nix), der
        # Fabrik-/Exporter-Absicht (medinix.factoryUnits/exporters) und den
        # Manifest-Deklarationen (medinix.manifest) - die Engine leitet sie
        # ab - plus die gepinnte Bouncer-Ausnahme (framebandForeignOf oben).
        checks.mediNix-frameband-fremdkonten =
          let
            foreign = lib.unique (
              framebandForeignOf nixosConfigurations.check.config ++ framebandForeignOf stackNixos.config
            );
          in
          if foreign != [ ] then
            throw "ADR-0000 §4: Fremd-Konto im reservierten Frameband ${toString framebandLo}-${toString framebandHi}: ${lib.concatStringsSep ", " foreign} (eigenes Konto ausserhalb anlegen, z. B. 1xxx)"
          else
            pkgs.runCommand "frameband-fremdkonten-ok" { }
              "echo 'ok: kein Fremd-Konto im Band ${toString framebandLo}-${toString framebandHi}' > $out";

        # Negativtest zur gepinnten Ausnahme (Issue #43): nur Name+UID+
        # Systemkonto exakt wie abgeleitet ist legitim; falsche UID, kein
        # Systemkonto und fremde Namen im Band bleiben Fremd-Konten.
        checks.mediNix-negative-frameband-aux =
          let
            auxUid = framebandPinnedAuxAccounts.crowdsec-firewall-bouncer;
            mkUser = uid: isSystemUser: {
              users.users.crowdsec-firewall-bouncer = { inherit uid isSystemUser; };
            };
            good = framebandForeignOf (mkUser auxUid true);
            wrongUid = framebandForeignOf (mkUser (auxUid + 1) true);
            notSystem = framebandForeignOf (mkUser auxUid false);
            foreign = framebandForeignOf {
              users.users.fremd = {
                uid = framebandLo + 510;
                isSystemUser = true;
              };
            };
          in
          if
            good == [ ]
            && wrongUid == [ "crowdsec-firewall-bouncer" ]
            && notSystem == [ "crowdsec-firewall-bouncer" ]
            && foreign == [ "fremd" ]
          then
            pkgs.runCommand "negative-frameband-aux-ok" { }
              "echo 'ok: gepinnte Ausnahme greift nur exakt, Verstoesse bleiben Fremd-Konten' > $out"
          else
            throw "Negativtest frameband-aux: good=${builtins.toJSON good} wrongUid=${builtins.toJSON wrongUid} notSystem=${builtins.toJSON notSystem} foreign=${builtins.toJSON foreign}";

        # ── Service-Compliance-Ratsche (ADR-0010) ──────────────────────────
        checks.serviceComplianceCheck =
          let
            c =
              (lib.nixosSystem {
                inherit system;
                modules = baseModules {
                  medinix.ingress.trustedCidrs = [ "10.0.0.0/8" ];
                  medinix.sonarr.enable = true;
                  medinix.radarr.enable = true;
                  medinix.readarr.enable = true;
                  medinix.lidarr.enable = true;
                  medinix.prowlarr.enable = true;
                  medinix.sabnzbd.enable = true;
                  medinix.jellyfin.enable = true;
                  medinix.jellyfin.sso.enable = true;
                  medinix.jellyfin.adminPasswordCredential = "/var/lib/credstore.encrypted/jellyfin.cred";
                  medinix.audiobookshelf.enable = true;
                  medinix.navidrome.enable = true;
                  medinix.seerr.enable = true;
                };
              }).config;
            activeServices = lib.filterAttrs (_: m: m.enable) (c.medinix.manifest or { });

            # 1. schemaVersion == 1
            badSchema = lib.mapAttrsToList (n: m: "${n}: schemaVersion ${toString m.schemaVersion} != 1") (
              lib.filterAttrs (_: m: m.schemaVersion != 1) activeServices
            );

            # 2. Keine Port-/UID-Kollisionen (m.num eindeutig)
            nums = lib.mapAttrsToList (_: m: m.num) activeServices;
            numDuplicates =
              if (lib.length nums != lib.length (lib.unique nums)) then
                [ "Kollision in medinix.manifest num/port: doppelte Ziffern gefunden" ]
              else
                [ ];

            # 3. No UI title collisions across exposed services
            exposedServices = lib.filterAttrs (_: m: m.accessGroup != "none") activeServices;
            titles = lib.mapAttrsToList (_: m: m.ui.title) exposedServices;
            titleDuplicates =
              if (lib.length titles != lib.length (lib.unique titles)) then
                [ "Kollision in ui.title bei exponierten Diensten: doppelte Titel gefunden" ]
              else
                [ ];

            # 4. Valide Healthcheck-Syntax (monitoring.healthPath beginnt mit /, falls monitoring.enable = true)
            badHealth =
              lib.mapAttrsToList
                (n: m: "${n}: monitoring.healthPath '${m.monitoring.healthPath}' beginnt nicht mit '/'")
                (
                  lib.filterAttrs (
                    _: m: m.monitoring.enable && !(lib.hasPrefix "/" m.monitoring.healthPath)
                  ) activeServices
                );

            # 5. Valide accessGroup (Enum-Prüfung)
            allowedGroups = [
              "stream"
              "internal"
              "public"
              "idp"
              "none"
            ];
            badAccess = lib.mapAttrsToList (n: m: "${n}: ungültige accessGroup '${m.accessGroup}'") (
              lib.filterAttrs (_: m: !(lib.elem m.accessGroup allowedGroups)) activeServices
            );

            errors = badSchema ++ numDuplicates ++ titleDuplicates ++ badHealth ++ badAccess;
          in
          if errors == [ ] then
            pkgs.runCommand "service-compliance-ok" { } ''
              echo 'ok: mediNix Service-Compliance-Check (ADR-0010) bestanden' > $out
            ''
          else
            throw ("mediNix Service-Compliance-Check fehlgeschlagen:\n  " + lib.concatStringsSep "\n  " errors);

        # ── Linting (Prioritaet 2): kopiert aus devNIX mkCheck-Pattern ───────
        # tools/gesetz/ enthaelt absichtlich unformatierte/fixture-Nix-Dateien
        # fuer den Gesetzes-Pruefer; dieselben Ausschluesse wie tools/verify.sh,
        # damit die Fixtures nicht den Repo-Lint vergiften.
        checks.nixfmt-check = mkCheck "nixfmt" (pkgs: [ pkgs.nixfmt-rfc-style ]) ''
          # -print0 | xargs -0: Pfade mit Leerzeichen (Batches/B01 - …) dürfen nicht
          # am IFS zerfallen. Batches/ sind Symlinks auf Quellen — die werden am
          # Originalschauplatz geprüft, nicht am Verweis.
          find . -name '*.nix' \
            -not -path './.git/*' \
            -not -path './Batches/*' \
            -not -path './docs/archive/*' \
            -not -path './tools/gesetz/*' \
            -print0 \
            | xargs -0 -r nixfmt --check \
            || { echo ""; echo "Nicht formatiert. Beheben mit:  nix fmt"; exit 1; }
        '';

        checks.statix-check = mkCheck "statix" (pkgs: [ pkgs.statix ]) ''
          statix check 5-medinix-core \
            || { echo ""; echo "Beheben mit:  statix fix ."; exit 1; }
        '';

        checks.deadnix-check = mkCheck "deadnix" (pkgs: [ pkgs.deadnix ]) ''
          find . -name '*.nix' \
            -not -path './.git/*' \
            -not -path './Batches/*' \
            -not -path './docs/archive/*' \
            -not -path './tools/gesetz/*' \
            -print0 \
            | xargs -0 -r deadnix --fail \
            || { echo ""; echo "Beheben mit:  deadnix --edit ."; exit 1; }
        '';

        # ── Formatter + devShell (Priorität 3) ──────────────────────────────
        formatter = pkgs.nixfmt-rfc-style;

        # Manifest JSON Export
        packages.manifest-json = manifestJson;

        apps.manifest-json = {
          type = "app";
          program = "${pkgs.writeShellScript "show-manifest-json" ''
            cat ${manifestJson}
          ''}";
        };

        # Knowledge Base Build
        packages.docs = pkgs.stdenv.mkDerivation {
          name = "medinix-docs";
          src = ./.;
          buildInputs = [
            pkgs.mkdocs
            pkgs.python3Packages.mkdocs-material
          ];
          buildPhase = ''
            mkdocs build --site-dir site
          '';
          installPhase = ''
            mkdir -p $out
            cp -r site/* $out/
          '';
        };

        devShells.default = pkgs.mkShell {
          packages = with pkgs; [
            statix
            deadnix
            nurl
            nix-init
            nh
            nixfmt-rfc-style
            nix-tree
            jq
            mkdocs
            python3Packages.mkdocs-material
            pkgs.ruff
            pkgs.shellcheck
            pkgs.nix-eval-jobs
          ];
          shellHook = ''
            export OPENCODE_PROJECT="mediNix-core"
            # Kein __pycache__ im Arbeitsbaum: die Pruefwerkzeuge laufen oft
            # und sollen keine Bytecode-Artefakte hinterlassen.
            export PYTHONDONTWRITEBYTECODE=1
            echo "Run 'mkdocs serve' to view the knowledge base."
          '';
        };
      }
    );
}

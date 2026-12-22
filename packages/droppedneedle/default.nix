# ---
# id: "droppedneedle"
# title: "DroppedNeedle — Paketderivation (Rust/Axum + SQLite, SvelteKit, FFmpeg)"
# domain: 50
# folder: "packages/droppedneedle"
# status: active
# kind: package
# complexity: 5
# last_reviewed: 2026-12-01
# links:
#   adr: ADR-56
# tags: ["media", "music", "requests", "rust", "sveltekit"]
# ---
# ── Verworfene Alternative (bewusst NICHT getan) ────────────────────────────
# `server/Cargo.toml` setzt `rust-version = "1.100"`. Der naheliegende Ausweg
# wäre, diese Zeile per `postPatch`/`sed` auf `1.99` zu senken, damit der
# nixpkgs-rustc (1.99.1) den Build annimmt. Das wurde VERWORFEN: `rust-version`
# ist eine Zusage des Upstreams, dass der Code diese Toolchain braucht; sie
# herabzusetzen fälscht eine Anforderung und würde bei echten 1.100-Features
# erst zur Laufzeit oder gar nicht auffallen. Stattdessen kommt die Toolchain
# aus `rust-overlay` (Input `rust-overlay`), auf dem jeweils aktuellen stabilen
# Kanal (`stable.latest`), und wird ausschließlich an dieses Paket gereicht — der
# restliche Flake bleibt bei
# nixpkgs. Ein globales Anheben des Flake-rustc wäre eine Repo-weite Änderung
# und ist hier nicht nötig.
{
  lib,
  stdenv,
  fetchFromGitHub,
  makeWrapper,
  pkg-config,
  cmake,
  pnpm_10,
  nodejs_22,
  ffmpeg,
  sqlite,
  rustToolchain,
  makeRustPlatform,
}:
let
  version = "3.2.0";

  src = fetchFromGitHub {
    owner = "DroppedNeedle";
    repo = "DroppedNeedle";
    tag = "v${version}";
    hash = "sha256-O56+yc3hoBx0udeCGj1h4+7vHvt9qGmYPkCZrOiuTMM=";
  };

  rustPlatform = makeRustPlatform {
    rustc = rustToolchain;
    cargo = rustToolchain;
  };

  # SvelteKit/adapter-static: `frontend/svelte.config.js` schreibt nach `build/`.
  # Das Dockerfile backt `DROPPEDNEEDLE_BASE_PATH_PLACEHOLDER=1` ein; der Server
  # stempelt beim Start den echten BASE_PATH (server/src/web.rs).
  webUi = stdenv.mkDerivation {
    pname = "droppedneedle-web-ui";
    inherit version;
    src = "${src}/frontend";

    pnpmDeps = pnpm_10.fetchDeps {
      pname = "droppedneedle-web-ui";
      inherit version;
      src = "${src}/frontend";
      # nixpkgs verlangt fuer pnpm 10 (lockfileVersion 9) explizit Version 3.
      fetcherVersion = 3;
      hash = "sha256-vdHvov7zMnD6HjBaEkDG7GGgZfi3sM3ZFsZeod2E+5A=";
    };

    nativeBuildInputs = [
      nodejs_22
      pnpm_10
      pnpm_10.configHook
    ];

    DROPPEDNEEDLE_BASE_PATH_PLACEHOLDER = "1";
    NEXT_TELEMETRY_DISABLED = "1";

    # `prepare` (svelte-kit sync) läuft bei installierten Deps mit
    # --ignore-scripts nicht; hier explizit, dann der reine Vite-Build.
    buildPhase = ''
      runHook preBuild
      pnpm exec svelte-kit sync
      pnpm run build
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      mkdir -p $out
      cp -r build/. $out/
      runHook postInstall
    '';
  };
in
rustPlatform.buildRustPackage {
  pname = "droppedneedle";
  inherit version src;

  # Rust-Workspace liegt unter server/ (14 Crates). FFmpeg kommt aus nixpkgs,
  # nicht aus dem gebündelten Docker-Build. Opus wird über `cmake` gebaut
  # (symphonia-adapter-libopus → opusic-sys).
  cargoRoot = "server";
  buildAndTestSubdir = "server";
  cargoHash = "sha256-2gamDilscsFIwvO15hzCCmJkCupqVo0WfuJ1F6jxvdE=";

  nativeBuildInputs = [
    cmake
    pkg-config
    makeWrapper
  ];

  # Der Link-Vorgang verlangt `-lsqlite3`: `libsqlite3-sys` liegt im
  # Workspace als `bundled` vor, aber der Workspace-Feature-Resolver vereinigt
  # das nicht bis in das Binary — deshalb die System-SQLite als Linkziel.
  buildInputs = [ sqlite ];

  # Der Upstream-Testsuite braucht Netzwerk-Fixtures; der Build-Gate hier ist
  # der Release-Build, nicht die Testsuite.
  doCheck = false;

  postInstall = ''
    install -dm755 $out/share/droppedneedle/static
    cp -r ${webUi}/. $out/share/droppedneedle/static/

    # Der Server startet FFmpeg als Kindprozess (Transkodierung/Analyse).
    for bin in droppedneedle droppedneedle-tool; do
      if [ -x "$out/bin/$bin" ]; then
        wrapProgram "$out/bin/$bin" --prefix PATH : ${lib.makeBinPath [ ffmpeg ]}
      fi
    done
  '';

  meta = {
    description = "Self-hosted music requests, discovery and library management (Subsonic/Jellyfin APIs)";
    homepage = "https://github.com/DroppedNeedle/DroppedNeedle";
    license = lib.licenses.agpl3Only;
    mainProgram = "droppedneedle";
    platforms = lib.platforms.linux;
  };
}

# ---
# id: "jellyfin-delete-sync"
# title: "jellyfin-delete-sync — ItemDeleted-Webhook raeumt Radarr/Sonarr/Seerr auf (579)"
# domain: 57
# folder: "packages/jellyfin-delete-sync"
# status: active
# kind: package
# complexity: 2
# last_reviewed: 2026-12-23
# tags: ["media", "jellyfin", "webhook"]
# ---
{
  lib,
  python3,
  stdenv,
}:

let
  src = lib.cleanSource ./.;
in
stdenv.mkDerivation {
  pname = "jellyfin-delete-sync";
  version = "1.0.0";
  inherit src;

  nativeBuildInputs = [ python3 ];
  doCheck = true;

  checkPhase = ''
    runHook preCheck
    PYTHONPATH="$PWD" ${python3}/bin/python3 -m unittest discover -s tests -q
    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall
    pkgDir="$out/lib/jellyfin-delete-sync"
    mkdir -p "$out/bin" "$pkgDir"
    cp -r jellyfin_delete_sync "$pkgDir/"
    cat > "$out/bin/jellyfin-delete-sync" <<EOF
    #!${stdenv.shell}
    export PYTHONPATH="$pkgDir\''${PYTHONPATH:+:\$PYTHONPATH}"
    exec ${python3}/bin/python3 -m jellyfin_delete_sync "\$@"
    EOF
    chmod 0755 "$out/bin/jellyfin-delete-sync"
    runHook postInstall
  '';

  passthru.tests = stdenv.mkDerivation {
    pname = "jellyfin-delete-sync-tests";
    version = "1.0.0";
    inherit src;
    nativeBuildInputs = [ python3 ];
    dontConfigure = true;
    installPhase = ''
      PYTHONPATH="$PWD" ${python3}/bin/python3 -m unittest discover -s tests -q
      mkdir -p "$out"
      touch "$out/pass"
    '';
  };

  meta = {
    description = "Jellyfin ItemDeleted webhook mediator cleaning Radarr/Sonarr/Seerr";
    mainProgram = "jellyfin-delete-sync";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
  };
}

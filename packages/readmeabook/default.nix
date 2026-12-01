# ---
# id: "readmeabook"
# title: "ReadMeABook — Paketderivation (Next.js + Prisma + PostgreSQL)"
# domain: 50
# folder: "packages/readmeabook"
# status: active
# kind: package
# complexity: 5
# last_reviewed: 2026-12-01
# links:
#   adr: ADR-555
# tags: ["media", "audiobook", "requests", "nextjs", "prisma"]
# ---
# ── Schrift ohne Netz: beide Wege, und warum dieser ─────────────────────────
# `src/app/layout.tsx` benutzt `next/font/google` (Geist + Geist Mono). Im
# Nix-Sandbox gibt es kein Netz, der Build stirbt mit
#   „Error: next/font: Failed to fetch Geist Mono from Google Fonts."
#
# WEG 1 (zuerst versucht, hier VERWORFEN):
#   `NEXT_FONT_GOOGLE_MOCKED_RESPONSES` mit einer vendored Antwortdatei — die
#   API `next/font/google` bliebe unverändert. Ergebnis: mit dem neuen
#   Turbopack-Build (`next build` = Default) greift der Mock NICHT; der native
#   Turbopack-Font-Replacer meldet nur „url not found" (die Mock-Map wird als
#   Schlüsselmap serialisiert, ein Proxy oder leeres Objekt liefert keinen
#   Treffer). Mit `next build --webpack` funktioniert der Mock zwar, aber der
#   Webpack-Pfad bricht anschließend die TypeScript-Prüfung der Route-Handler
#   („Property 'buildBlocklistWhere' is incompatible with index signature") —
#   das App-Repo ist auf Turbopack ausgelegt. Diesen Weg zu erzwingen hieße,
#   entweder die Typprüfung abzuschalten oder fremde Route-Dateien zu ändern.
#   Beides wurde verworfen.
#
# WEG 2 (genommen): `next/font/local` + `geist-font` aus nixpkgs.
#   Der Patch `layout-local-font.patch` tauscht nur Import und die zwei
#   Font-Konstanten; die CSS-Variablen (`--font-geist-sans`/`--font-geist-mono`)
#   bleiben gleich, also ändert sich am Styling nichts. Die .otf-Dateien werden
#   aus nixpkgs kopiert (kein Download, keine Lizenzfrage: Geist ist OFL).
#   Kosten: ein kleiner, hier sichtbarer Quelltext-Patch statt null Patch.
{
  lib,
  fetchFromGitHub,
  buildNpmPackage,
  makeWrapper,
  nodejs_22,
  prisma-engines_6,
  geist-font,
}:
let
  version = "1.3.0";

  src = fetchFromGitHub {
    owner = "kikootwo";
    repo = "ReadMeABook";
    tag = "v${version}";
    hash = "sha256-4zxB3drVmPj8k0wrH6QOsBzwqZ0FGGkRyTipk+p67bY=";
  };

  # Prisma 6.19.3 lädt seine Engine-Binaries sonst von binaries.prisma.sh.
  # nixpkgs' `prisma-engines_6` ist exakt 6.19.3 und liefert schema-engine +
  # libquery_engine.node lokal.
  prismaEnv = {
    PRISMA_SCHEMA_ENGINE_BINARY = "${prisma-engines_6}/bin/schema-engine";
    PRISMA_QUERY_ENGINE_LIBRARY = "${prisma-engines_6}/lib/libquery_engine.node";
    PRISMA_CLI_QUERY_ENGINE_TYPE = "library";
    PRISMA_HIDE_UPDATE_MESSAGE = "1";
    NEXT_TELEMETRY_DISABLED = "1";
  };
in
buildNpmPackage {
  pname = "readmeabook";
  inherit version src;

  patches = [ ./layout-local-font.patch ];

  # Die Schriftdateien liegen neben layout.tsx; der Patch verweist relativ
  # darauf (`./fonts/...`).
  postPatch = ''
    mkdir -p src/app/fonts
    cp ${geist-font}/share/fonts/opentype/Geist-{Regular,Medium,SemiBold,Bold}.otf src/app/fonts/
    cp ${geist-font}/share/fonts/opentype/GeistMono-Regular.otf src/app/fonts/
  '';

  npmDepsHash = "sha256-88LlkogStANcyHoAaFQX//EqbNM3EXJiwh0C2/E3tLs=";
  npmFlags = [ "--ignore-scripts" ];

  env = prismaEnv // {
    # `next build` verbindet sich nicht; die URL muss nur parsebar sein.
    DATABASE_URL = "postgresql://readmeabook@127.0.0.1:5432/readmeabook";
  };

  nativeBuildInputs = [
    nodejs_22
    makeWrapper
  ];
  buildInputs = [ prisma-engines_6 ];

  preBuild = ''
    npx prisma generate
  '';

  # `next build` legt mit `output: 'standalone'` einen selbsttragenden Server
  # unter .next/standalone ab. Prisma-Schema, Migrationen und die CLI bleiben
  # zusätzlich nötig, damit der Host `prisma migrate deploy` fahren kann.
  installPhase = ''
    runHook preInstall
    install -dm755 $out/lib/readmeabook $out/bin

    cp -r .next/standalone/. $out/lib/readmeabook/
    install -dm755 $out/lib/readmeabook/.next
    cp -r .next/static $out/lib/readmeabook/.next/static
    cp -r public $out/lib/readmeabook/public
    cp -r prisma $out/lib/readmeabook/prisma

    # Vollständige node_modules: der Standalone-Baum enthält nur die von Next
    # getracten Module; die Prisma-CLI braucht ihre eigenen Abhängigkeiten
    # (prisma, @prisma/*) fuer `migrate deploy`. Die getracte Teilmenge wird
    # dabei ersetzt (nicht verschachtelt). Kostengroesse hier ~850 MB.
    rm -rf $out/lib/readmeabook/node_modules
    cp -r node_modules $out/lib/readmeabook/node_modules

    makeWrapper ${nodejs_22}/bin/node $out/bin/readmeabook \
      --add-flags "$out/lib/readmeabook/server.js" \
      --set-default NODE_ENV production \
      --set-default PRISMA_SCHEMA_ENGINE_BINARY ${prisma-engines_6}/bin/schema-engine \
      --set-default PRISMA_QUERY_ENGINE_LIBRARY ${prisma-engines_6}/lib/libquery_engine.node \
      --prefix PATH : ${lib.makeBinPath [ nodejs_22 ]}

    makeWrapper ${nodejs_22}/bin/node $out/bin/readmeabook-migrate \
      --add-flags "$out/lib/readmeabook/node_modules/prisma/build/index.js" \
      --add-flags "migrate deploy --schema $out/lib/readmeabook/prisma/schema.prisma" \
      --set-default PRISMA_SCHEMA_ENGINE_BINARY ${prisma-engines_6}/bin/schema-engine \
      --set-default PRISMA_QUERY_ENGINE_LIBRARY ${prisma-engines_6}/lib/libquery_engine.node \
      --prefix PATH : ${lib.makeBinPath [ nodejs_22 ]}

    runHook postInstall
  '';

  meta = {
    description = "Audiobook request manager (Next.js + Prisma + PostgreSQL)";
    homepage = "https://github.com/kikootwo/ReadMeABook";
    license = lib.licenses.agpl3Only;
    mainProgram = "readmeabook";
    platforms = lib.platforms.linux;
  };
}

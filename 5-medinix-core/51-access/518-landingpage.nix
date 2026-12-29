# ---
# id: "landingpage"
# kind: module
# num: 518
# title: "Family icon page — HTML organ of 511"
# status: "active"
# anchors: ["ssot-principle", "least-privilege", "gof-template-method-pattern"]
# upstream: "intern"
# provides: ["landingpage"]
# requires: ["caddy", "ingress-access"]
# ---
# Renderer only. No program names. A vhost with accessGroup stream|public
# becomes a tile (resolved via lib/ingress-access.nix, same as 511/513).
# Per-vhost overrides it declares and reads: landing (hide), iconId, iconSvg.
# Sprite file: 50-foundation/icons.svg served as /icons.svg.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  # WAN tiles only for stream|public — `idp` is the WAN login and deliberately
  # gets NO family tile (unlike 511/513, which render/publish idp).
  wanGroups = [
    "stream"
    "public"
  ];

  ia = import ../lib/ingress-access.nix { inherit lib; };
  manifest = config.medinix.manifest or { };

  # Same resolution as 511 (rendering) and 513 (DNS): the vhost override wins.
  # Previously 518 read the manifest directly — a public override rendered a
  # WAN vhost in 511 but produced no tile here.
  # Vhost override (landing) wins, otherwise the manifest (ui.showOnLanding).
  # Previously `landing` was declared but unused (dead config).
  showOnLanding = n: m: ia.showOnLandingOf cfg n m;
  groupOf = n: m: ia.accessGroupOf cfg n m;

  routes = ia.routesOf cfg manifest;
  # #125: a WAN tile/homepage link exists only for allowlist entries
  # (r.wanAllowed = wanAllowedOf); without approval it would be a link without a
  # WAN allowlist entry.
  wanTiles = lib.filterAttrs (
    n: r:
    showOnLanding n r.meta && lib.elem (groupOf n r.meta) wanGroups && r.wanAllowed && r.meta.enable
  ) routes;

  lanTiles = lib.filterAttrs (n: r: showOnLanding n r.meta && groupOf n r.meta != "none") routes;

  wanNames = lib.sort builtins.lessThan (lib.attrNames wanTiles);
  lanNames = lib.sort builtins.lessThan (lib.attrNames lanTiles);

  publicHost =
    n: m:
    let
      r = ia.routeOf cfg n m;
    in
    if r.aliases != [ ] then builtins.head r.aliases else n;

  # Defined in lib/ingress-access.nix (duplicate with 511 removed).
  tlsEnabled = ia.tlsEnabledOf cfg.ingress;
  domain = cfg.host.domain;

  # H19: the link scheme follows the actual TLS state, not just `domain != null`.
  wanHrefFor =
    n: m:
    if domain != null && tlsEnabled then
      "https://${publicHost n m}.${domain}"
    else if domain != null then
      "http://${publicHost n m}.${domain}"
    else
      "http://${n}.lan";

  # .lan is HTTP without a secure context (no passkey/OIDC cookie). With active
  # TLS+domain, LAN tiles therefore point to https://<name>.<domain> (Blocky
  # resolves the name on the LAN); otherwise .lan remains the fallback.
  lanHrefFor =
    n: _m: if domain != null && tlsEnabled then "https://${n}.${domain}" else "http://${n}.lan";

  # Sprite id: vhost override (iconId) > manifest (ui.icon) > service name.
  fragment =
    n: m:
    let
      vhostIcon = cfg.ingress.vhosts.${n}.iconId or "";
      manifestIcon = m.ui.icon or "";
    in
    if vhostIcon != "" then
      vhostIcon
    else if manifestIcon != "" then
      manifestIcon
    else
      n;

  # Attribute context: `n`, `title`, and `id` come from manifest/config and are
  # HTML-escaped. `iconSvg` deliberately stays raw — operator SVG, same trust
  # level as the file itself.
  # Ref: Review 2026-10-17, Finding 26.
  mkTile =
    hrefFn: tilesAttr: n:
    let
      m = tilesAttr.${n};
      meta = m.meta or m;
      id = fragment n meta;
      title = meta.ui.title or n;
      inlineSvg = cfg.ingress.vhosts.${n}.iconSvg or "";
      icon = if inlineSvg != "" then inlineSvg else ''<use href="/icons.svg#${lib.escapeXML id}"></use>'';
    in
    ''
      <a class="srv" href="${hrefFn n meta}" aria-label="${lib.escapeXML n}" title="${lib.escapeXML title}">
        <svg class="icon" width="120" height="120" aria-hidden="true">
          ${icon}
        </svg>
      </a>
    '';

  wanTilesHtml = lib.concatMapStrings (mkTile wanHrefFor wanTiles) wanNames;
  lanTilesHtml = lib.concatMapStrings (mkTile lanHrefFor lanTiles) lanNames;

  mkIndexHtml = tilesHtml: ''
    <!DOCTYPE html>
    <html lang="de">
    <head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title></title>
    <meta name="robots" content="noindex, nofollow, noarchive, nosnippet">
    <meta name="referrer" content="no-referrer">
    <style>
    body { margin: 0; padding: 0; background: #000; display: flex; align-items: center; justify-content: center; min-height: 100vh; }
    .grid { display: flex; gap: 2rem; flex-wrap: wrap; justify-content: center; padding: 2rem; }
    .srv { width: 120px; height: 120px; border-radius: 14px; display: block; text-decoration: none; transition: transform 0.2s; }
    .srv:hover { transform: scale(1.05); }
    .icon { width: 120px; height: 120px; display: block; }
    </style>
    </head>
    <body>
    <div class="grid">
    ${tilesHtml}
    </div>
    </body>
    </html>
  '';

  wanIndexHtml = mkIndexHtml wanTilesHtml;
  lanIndexHtml = mkIndexHtml lanTilesHtml;

  # Repo copy lives at 50-foundation/icons.svg (logorepo dist/icons.svg,
  # sha256-qisWUumOeQ6NM/+UeIx04sP+DB0EMgjq9BZRcvMAfyg=).
  # Deliberately local: no jsdelivr network fetch in build/CI (12 parallel shards
  # repeatedly hit HTTP 403); if the file is missing, the build fails closed.
  iconsSvg = ../50-foundation/icons.svg;

  landingRoot = pkgs.runCommand "medinix-landing" { } ''
    mkdir -p $out
    cat > $out/index.html <<'HTML'
    ${wanIndexHtml}
    HTML
    cp ${iconsSvg} $out/icons.svg
    for f in index.html icons.svg; do
      printf '"%s"\n' "$(${pkgs.coreutils}/bin/sha256sum "$out/$f" | ${pkgs.coreutils}/bin/cut -d' ' -f1)" > "$out/$f.etag"
    done
  '';

  lanLandingRoot = pkgs.runCommand "medinix-lan-landing" { } ''
    mkdir -p $out
    cat > $out/index.html <<'HTML'
    ${lanIndexHtml}
    HTML
    cp ${iconsSvg} $out/icons.svg
    for f in index.html icons.svg; do
      printf '"%s"\n' "$(${pkgs.coreutils}/bin/sha256sum "$out/$f" | ${pkgs.coreutils}/bin/cut -d' ' -f1)" > "$out/$f.etag"
    done
  '';

in
{
  # _1 access
  config = lib.mkMerge [
    (lib.mkIf (cfg.enable && cfg.ingress.enable && cfg.ingress.landing.enable) {
      medinix.ingress.landing.root = landingRoot;
      medinix.ingress.landing.lanRoot = lanLandingRoot;
    })
  ];
}

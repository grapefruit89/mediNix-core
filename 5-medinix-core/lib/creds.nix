# ---
# id: "creds-helper"
# kind: library
# title: "systemd-creds path contract"
# status: active
# anchors: ["defense-in-depth", "least-privilege", "separation-of-concerns", "single-source-of-truth"]
# upstream: "intern"
# provides: ["creds-helper", "52-security/creds"]
# requires: []
# ---
# LoadCredentialEncrypted only accepts a systemd-creds blob.
# Eval cannot open the host file, so we require a sealed *name*:
#   *.encrypted  *.cred  …/credstore.encrypted/…  …/medinix/secrets/*.encrypted
# Plain /var/lib/media-secrets/foo is rejected.
# Blobs must not live under storage.mediaRoot (shared GID 5000).
# No sops-nix, no agenix.
{ lib }:

rec {
  storeDir = "/var/lib/medinix/secrets";

  isSealedPath =
    path:
    let
      p = toString path;
    in
    p != ""
    && (
      lib.hasSuffix ".encrypted" p
      || lib.hasSuffix ".cred" p
      || lib.hasInfix "/credstore.encrypted/" p
      || lib.hasInfix "/etc/credstore.encrypted/" p
    );

  underDir =
    root: path:
    let
      r = toString root;
      p = toString path;
    in
    r != "" && p != "" && (p == r || lib.hasPrefix (r + "/") p);

  check = name: path: {
    assertion = path == null || path == "" || isSealedPath path;
    message = ''
      [mediNix] ${name} is not a systemd-creds blob:
        ${toString path}
      Seal it with --name set to the later LoadCredentialEncrypted
      credential ID (not this option path), e.g. "sonarr-api-key":
        sudo systemd-creds encrypt --name=<credential-id> --with-key=host+tpm2 - ${storeDir}/${name}.encrypted
      (value via stdin only, never as argv; explicit --with-key, never auto)
      or: tools/medinix-seal-secret.sh <credential-id>
      Then point the option at that .encrypted / .cred path.
      LoadCredentialEncrypted will not accept a plaintext file.
      --name is embedded in the blob and checked on decrypt; it must match
      the credential ID used in LoadCredentialEncrypted = [ "<id>:path" ].
    '';
  };

  checkNotUnderMedia = mediaRoot: name: path: {
    assertion = path == null || path == "" || mediaRoot == null || !(underDir mediaRoot path);
    message = ''
      [mediNix] ${name} sits under storage.mediaRoot (${toString mediaRoot}):
        ${toString path}
      GID 5000 can write the library. Secrets stay in ${storeDir}, never in the tree.
    '';
  };
}

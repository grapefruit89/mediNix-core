# Security Policy

## Supported versions

Only the current `main` branch receives security fixes.

## Reporting a vulnerability

Please do **not** open a public issue for security problems. Report them privately via
GitHub Security Advisories: **Security → Report a vulnerability** in this repository
(<https://github.com/grapefruit89/mediNix-core/security/advisories/new>).

Include:

- affected file, module, or workflow (with commit/ref),
- impact and prerequisites,
- a minimal reproduction or proof of concept,
- suggested fix, if known.

Never paste real secrets, credentials, tokens, private keys, or host-specific data
into an issue, PR, or advisory. Use dummy values only (`example.invalid`).

## Scope

In scope: NixOS modules and libraries in `5-medinix-core/`, evaluation and policy
gates under `tools/`, and CI workflows under `.github/workflows/`. Host-specific
configuration, domains, keys, and secrets belong in the private host repository and
are out of scope here.

## Disclosure

Please allow time for a fix before public disclosure. Coordinated disclosure can be
arranged in the advisory thread.

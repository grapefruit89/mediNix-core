"""Command-line entry point for medinix-hostctl."""

import argparse
import sys

from .common import EXIT_USAGE, HostctlError, emit, load_manifest
from .control import run_control
from .deploy import run_deploy
from .diag import run_diag
from .onboard import run_onboard
from .secrets import run_secrets
from .usb import run_usb


def _build_parser() -> argparse.ArgumentParser:
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--json", action="store_true")
    parser = argparse.ArgumentParser(prog="medinix-hostctl")
    sub = parser.add_subparsers(dest="command", required=True)

    deploy = sub.add_parser("deploy", parents=[common])
    deploy.add_argument("host")
    deploy.add_argument(
        "action",
        choices=("status", "dry-activate", "test", "boot", "switch", "safe-switch"),
    )
    deploy.add_argument("--grace", type=int, default=90)
    deploy.add_argument("--yes", action="store_true")

    secrets = sub.add_parser("secrets", parents=[common])
    secrets.add_argument("host")
    secrets.add_argument(
        "action", choices=("list", "seal", "decrypt", "delete", "wg-import")
    )
    secrets.add_argument("target", nargs="?")
    secrets.add_argument("--cred-name")
    secrets.add_argument("--yes", action="store_true")

    diag = sub.add_parser("diag", parents=[common])
    diag.add_argument("host")
    diag.add_argument(
        "action", choices=("uid-check", "uid-apply", "security-audit", "vpn-leak-test")
    )
    diag.add_argument("--interface")
    diag.add_argument("--auto", action="store_true")
    diag.add_argument("--yes", action="store_true")

    control = sub.add_parser("control", parents=[common])
    control.add_argument("action", nargs="?", choices=("install-desktop",))

    onboard = sub.add_parser("onboard", parents=[common])
    onboard.add_argument("--inventory", default=None)
    onboard.add_argument("--check", action="store_true")
    onboard.add_argument("--no-nix-check", action="store_true")

    usb = sub.add_parser("usb")
    usb.add_argument(
        "action",
        choices=("list", "build", "flash", "wifi", "token", "join-key", "authorized-keys"),
    )
    usb.add_argument("device", nargs="?", default=None)
    usb.add_argument("ssid", nargs="?", default=None)
    usb.add_argument("--image", default=None)
    usb.add_argument("--yes", action="store_true")
    usb.add_argument("--json", action="store_true")
    usb.add_argument("--rotate-join-key", action="store_true")
    usb.add_argument("--authorized-keys-file", default=None)
    return parser


def main(argv=None) -> int:
    parser = _build_parser()
    args = parser.parse_args(argv)
    try:
        manifest = load_manifest()
        if args.command == "deploy":
            return run_deploy(manifest, args)
        if args.command == "secrets":
            if args.action in ("seal", "decrypt", "delete"):
                args.name = args.target
            if args.action == "wg-import":
                args.conf = args.target
            return run_secrets(manifest, args)
        if args.command == "diag":
            return run_diag(manifest, args)
        if args.command == "control":
            return run_control(manifest, args)
        if args.command == "onboard":
            return run_onboard(manifest, args)
        if args.command == "usb":
            return run_usb(manifest, args)
        parser.print_usage(sys.stderr)
        return EXIT_USAGE
    except HostctlError as e:
        if getattr(args, "json", False):
            emit({"error": e.message, "code": e.code}, as_json=True)
        else:
            print(e.message, file=sys.stderr)
        return e.code


if __name__ == "__main__":
    sys.exit(main())

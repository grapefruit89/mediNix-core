// medinix-ops is the single static Go CLI for cross-cutting runtime checks.
// Deliberately one flat package with stdlib-only code: no internal/ tree, no
// dependencies. Doctor pilot (issue #99) is wired; API probes and systemd
// integration follow in issue #20.
package main

import (
	"fmt"
	"io"
	"os"
)

var version = "dev"

func usage(w io.Writer) {
	fmt.Fprintf(w, `medinix-ops — cross-cutting runtime guard (stdlib-only, static)

Usage:
  medinix-ops version
  medinix-ops help
  medinix-ops doctor --soll <datei> [--json]
  medinix-ops stream-check --config <datei> [--json]
  medinix-ops gate --config <datei> [--force] [--json]
  medinix-ops stream status --config <datei> [--json]
  medinix-ops stream lease --file <datei> [--duration 30m] [--reason <text>]
  medinix-ops stream release --file <datei>

Doctor (issue #99, read-only): compares the generated Soll JSON from the
manifest against the running machine (state dir, mode, loopback port)
and reports findings with Soll/Ist and next step. Writes nothing.

Stream-check/gate (issue #167): real probes against Jellyfin, Navidrome
and Audiobookshelf from a generated config JSON; secrets only from
credential files. Gate is the ExecCondition form (570/576/578), --force
is the documented admin escape hatch. A lease file declares an active
stream without probing.

Planned subcommands (not wired yet):
  baseline       runtime minimum-state check
  keys           bootstrap|sync|rotate (systemd-creds only)

Exit codes:
  0  OK / operation allowed
  10 active media stream
  2  error, finding or unknown state (fail-closed)
`)
}

func run(args []string, stdout, stderr io.Writer) int {
	if len(args) == 0 {
		usage(stderr)
		return exitError
	}
	switch args[0] {
	case "help", "-h", "--help":
		usage(stdout)
		return exitOK
	case "version":
		fmt.Fprintf(stdout, "medinix-ops %s\n", version)
		return exitOK
	case "doctor":
		return doctorCmd(args[1:], stdout, stderr)
	case "stream-check":
		return streamCheckCmd(args[1:], stdout, stderr)
	case "gate":
		return gateCmd(args[1:], stdout, stderr)
	case "stream":
		return streamCmd(args[1:], stdout, stderr)
	case "baseline", "keys":
		fmt.Fprintf(stderr, "medinix-ops %s: skeleton only; runtime integration is tracked in issue #167\n", args[0])
		return exitError
	default:
		fmt.Fprintf(stderr, "unknown command %q\n", args[0])
		usage(stderr)
		return exitError
	}
}

func main() {
	os.Exit(run(os.Args[1:], os.Stdout, os.Stderr))
}

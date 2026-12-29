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
  medinix-ops audit-cve --ratchet <datei> [--json] [--notify] [--osv-url <url>]
  medinix-ops audit-security --ratchet <datei> [--json] [--notify]

Doctor (issue #99, read-only): compares the generated Soll JSON from the
manifest against the running machine (state dir, mode, loopback port)
and reports findings with Soll/Ist and next step. Writes nothing.

Audit (issue #255, read-only): audit-cve batch-queries OSV.dev for the
installed versions in the generated register view (green 0 / orange 11 /
red 2); audit-security compares live systemd-analyze exposure scores
against the ratchet scores in the same view. Writes nothing.

Planned subcommands (issue #20, not wired yet):
  stream-check   probe Jellyfin/Navidrome/Audiobookshelf and emit exit 0/10/2
  gate           ExecCondition gate for backup/mover/switch/safe-switch
  stream         status|lease|release (shared lock/lease state)
  baseline       runtime minimum-state check
  keys           bootstrap|sync|rotate (systemd-creds only)

Exit codes:
  0  OK / operation allowed
  10 active media stream
  11 orange lamp: advisory/drift warning, service keeps running (audit-*)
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
	case "audit-cve":
		return auditCVECmd(args[1:], stdout, stderr)
	case "audit-security":
		return auditSecurityCmd(args[1:], stdout, stderr)
	case "stream-check", "gate", "stream", "baseline", "keys":
		fmt.Fprintf(stderr, "medinix-ops %s: skeleton only; runtime integration is tracked in issue #20\n", args[0])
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

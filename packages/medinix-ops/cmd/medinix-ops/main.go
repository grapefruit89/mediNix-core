// medinix-ops is the single static Go CLI for cross-cutting runtime checks.
// This foundation commit provides the command scaffold and stable exit-code
// contract; API probes and systemd integration follow in issue #20.
package main

import (
	"fmt"
	"io"
	"os"

	"github.com/grapefruit89/mediNix-core/packages/medinix-ops/internal/exitcode"
)

var version = "dev"

func usage(w io.Writer) {
	fmt.Fprintf(w, `medinix-ops — cross-cutting runtime guard (stdlib-only, static)

Usage:
  medinix-ops version
  medinix-ops help

Planned subcommands (issue #20, not wired yet):
  stream-check   probe Jellyfin/Navidrome/Audiobookshelf and emit exit 0/10/2
  gate           ExecCondition gate for backup/mover/switch/safe-switch
  stream         status|lease|release (shared lock/lease state)
  baseline       runtime minimum-state check
  keys           bootstrap|sync|rotate (systemd-creds only)

Exit codes:
  0  OK / operation allowed
  10 active media stream
  2  error or unknown state (fail-closed)
`)
}

func run(args []string, stdout, stderr io.Writer) int {
	if len(args) == 0 {
		usage(stderr)
		return exitcode.Error
	}
	switch args[0] {
	case "help", "-h", "--help":
		usage(stdout)
		return exitcode.OK
	case "version":
		fmt.Fprintf(stdout, "medinix-ops %s\n", version)
		return exitcode.OK
	case "stream-check", "gate", "stream", "baseline", "keys":
		fmt.Fprintf(stderr, "medinix-ops %s: skeleton only; runtime integration is tracked in issue #20\n", args[0])
		return exitcode.Error
	default:
		fmt.Fprintf(stderr, "unknown command %q\n", args[0])
		usage(stderr)
		return exitcode.Error
	}
}

func main() {
	os.Exit(run(os.Args[1:], os.Stdout, os.Stderr))
}

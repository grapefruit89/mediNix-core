// Package gate maps a stream state to the stable fail-closed exit-code
// decision used by backup, mover, switch and safe-switch hooks.
package gate

import (
	"github.com/grapefruit89/mediNix-core/packages/medinix-ops/internal/exitcode"
	"github.com/grapefruit89/mediNix-core/packages/medinix-ops/internal/streams"
)

// Decision is the result of a gate evaluation.
type Decision struct {
	Allow    bool
	ExitCode int
	Reason   string
}

// Evaluate applies the gate policy. Unknown state is fail-closed; Force is
// the explicit, documented admin escape hatch.
func Evaluate(state streams.State, force bool) Decision {
	if force {
		return Decision{Allow: true, ExitCode: exitcode.OK, Reason: "forced by operator"}
	}
	switch state {
	case streams.Idle:
		return Decision{Allow: true, ExitCode: exitcode.OK, Reason: "no active media stream"}
	case streams.Active:
		return Decision{Allow: false, ExitCode: exitcode.StreamActive, Reason: "active media stream"}
	default:
		return Decision{Allow: false, ExitCode: exitcode.Error, Reason: "stream state unknown (fail-closed)"}
	}
}

package main

// gateDecision is the result of a stream gate evaluation.
type gateDecision struct {
	allow    bool
	exitCode int
	reason   string
}

// evaluateGate applies the fail-closed policy. force is the explicit,
// documented admin escape hatch.
func evaluateGate(state streamState, force bool) gateDecision {
	if force {
		return gateDecision{allow: true, exitCode: exitOK, reason: "forced by operator"}
	}
	switch state {
	case stateIdle:
		return gateDecision{allow: true, exitCode: exitOK, reason: "no active media stream"}
	case stateActive:
		return gateDecision{allow: false, exitCode: exitStreamActive, reason: "active media stream"}
	default:
		return gateDecision{allow: false, exitCode: exitError, reason: "stream state unknown (fail-closed)"}
	}
}

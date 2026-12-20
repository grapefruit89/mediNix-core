// Package exitcode defines the stable CLI/ExecCondition exit-code contract
// shared by medinix-ops subcommands and future systemd units.
package exitcode

const (
	// OK means the operation/gate is allowed (no active stream or forced).
	OK = 0
	// StreamActive means an active media stream blocks the operation.
	StreamActive = 10
	// Error means a probe failed or the state is unknown (fail-closed).
	Error = 2
)

package gate

import (
	"testing"

	"github.com/grapefruit89/mediNix-core/packages/medinix-ops/internal/exitcode"
	"github.com/grapefruit89/mediNix-core/packages/medinix-ops/internal/streams"
)

func TestEvaluate(t *testing.T) {
	tests := []struct {
		name     string
		state    streams.State
		force    bool
		wantOK   bool
		wantExit int
	}{
		{name: "idle allows", state: streams.Idle, wantOK: true, wantExit: exitcode.OK},
		{name: "active blocks", state: streams.Active, wantExit: exitcode.StreamActive},
		{name: "unknown blocks fail-closed", state: streams.Unknown, wantExit: exitcode.Error},
		{name: "force overrides active", state: streams.Active, force: true, wantOK: true, wantExit: exitcode.OK},
		{name: "force overrides unknown", state: streams.Unknown, force: true, wantOK: true, wantExit: exitcode.OK},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			got := Evaluate(tc.state, tc.force)
			if got.Allow != tc.wantOK || got.ExitCode != tc.wantExit {
				t.Fatalf("Evaluate(%q, %v) = %+v, want allow=%v exit=%d", tc.state, tc.force, got, tc.wantOK, tc.wantExit)
			}
		})
	}
}

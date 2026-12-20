package main

import "testing"

func TestEvaluateGate(t *testing.T) {
	tests := []struct {
		name     string
		state    streamState
		force    bool
		wantOK   bool
		wantExit int
	}{
		{name: "idle allows", state: stateIdle, wantOK: true, wantExit: exitOK},
		{name: "active blocks", state: stateActive, wantExit: exitStreamActive},
		{name: "unknown blocks fail-closed", state: stateUnknown, wantExit: exitError},
		{name: "force overrides active", state: stateActive, force: true, wantOK: true, wantExit: exitOK},
		{name: "force overrides unknown", state: stateUnknown, force: true, wantOK: true, wantExit: exitOK},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			got := evaluateGate(tc.state, tc.force)
			if got.allow != tc.wantOK || got.exitCode != tc.wantExit {
				t.Fatalf("evaluateGate(%q, %v) = %+v, want allow=%v exit=%d", tc.state, tc.force, got, tc.wantOK, tc.wantExit)
			}
		})
	}
}

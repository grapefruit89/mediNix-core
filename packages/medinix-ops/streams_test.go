package main

import (
	"context"
	"errors"
	"testing"
	"time"
)

func TestAggregate(t *testing.T) {
	tests := []struct {
		name    string
		results []probeResult
		want    streamState
	}{
		{name: "empty is unknown", want: stateUnknown},
		{
			name:    "all idle",
			results: []probeResult{{name: "jellyfin"}, {name: "navidrome"}},
			want:    stateIdle,
		},
		{
			name:    "one active",
			results: []probeResult{{name: "jellyfin"}, {name: "navidrome", active: true}},
			want:    stateActive,
		},
		{
			name:    "error beats active",
			results: []probeResult{{name: "jellyfin", active: true}, {name: "navidrome", err: errors.New("timeout")}},
			want:    stateUnknown,
		},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			if got := aggregate(tc.results); got != tc.want {
				t.Fatalf("aggregate() = %q, want %q", got, tc.want)
			}
		})
	}
}

func TestCheckAllPreservesOrderAndHandlesNilProbe(t *testing.T) {
	ctx, cancel := withTimeout(context.Background(), time.Second)
	defer cancel()

	probes := []probe{
		{name: "first", check: func(context.Context) (bool, error) { return true, nil }},
		{name: "second", check: func(context.Context) (bool, error) { return false, nil }},
		{name: "nil"},
	}
	results := checkAll(ctx, probes)
	if len(results) != 3 {
		t.Fatalf("got %d results, want 3", len(results))
	}
	if results[0].name != "first" || !results[0].active || results[0].err != nil {
		t.Fatalf("unexpected first result: %+v", results[0])
	}
	if results[1].name != "second" || results[1].active || results[1].err != nil {
		t.Fatalf("unexpected second result: %+v", results[1])
	}
	if results[2].err == nil {
		t.Fatalf("nil probe must produce an error: %+v", results[2])
	}
}

func TestCheckAllHonorsContext(t *testing.T) {
	ctx, cancel := withTimeout(context.Background(), 20*time.Millisecond)
	defer cancel()
	probes := []probe{{
		name: "slow",
		check: func(ctx context.Context) (bool, error) {
			select {
			case <-time.After(time.Second):
				return false, nil
			case <-ctx.Done():
				return false, ctx.Err()
			}
		},
	}}
	if got := aggregate(checkAll(ctx, probes)); got != stateUnknown {
		t.Fatalf("timed-out probe aggregate = %q, want %q", got, stateUnknown)
	}
}

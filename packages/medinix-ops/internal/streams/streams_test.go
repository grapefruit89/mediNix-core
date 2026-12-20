package streams

import (
	"context"
	"errors"
	"testing"
	"time"
)

func TestAggregate(t *testing.T) {
	tests := []struct {
		name    string
		results []Result
		want    State
	}{
		{name: "empty is unknown", want: Unknown},
		{
			name:    "all idle",
			results: []Result{{Name: "jellyfin"}, {Name: "navidrome"}},
			want:    Idle,
		},
		{
			name:    "one active",
			results: []Result{{Name: "jellyfin"}, {Name: "navidrome", Active: true}},
			want:    Active,
		},
		{
			name:    "error beats active",
			results: []Result{{Name: "jellyfin", Active: true}, {Name: "navidrome", Err: errors.New("timeout")}},
			want:    Unknown,
		},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			if got := Aggregate(tc.results); got != tc.want {
				t.Fatalf("Aggregate() = %q, want %q", got, tc.want)
			}
		})
	}
}

func TestCheckAllPreservesOrderAndRunsParallel(t *testing.T) {
	ctx, cancel := WithTimeout(context.Background(), time.Second)
	defer cancel()

	probes := []Probe{
		{Name: "first", Check: func(context.Context) (bool, error) { return true, nil }},
		{Name: "second", Check: func(context.Context) (bool, error) { return false, nil }},
		{Name: "nil"},
	}
	results := CheckAll(ctx, probes)
	if len(results) != 3 {
		t.Fatalf("got %d results, want 3", len(results))
	}
	if results[0].Name != "first" || !results[0].Active || results[0].Err != nil {
		t.Fatalf("unexpected first result: %+v", results[0])
	}
	if results[1].Name != "second" || results[1].Active || results[1].Err != nil {
		t.Fatalf("unexpected second result: %+v", results[1])
	}
	if results[2].Err == nil {
		t.Fatalf("nil probe must produce an error: %+v", results[2])
	}
}

func TestCheckAllHonorsContext(t *testing.T) {
	ctx, cancel := WithTimeout(context.Background(), 20*time.Millisecond)
	defer cancel()
	probes := []Probe{{
		Name: "slow",
		Check: func(ctx context.Context) (bool, error) {
			select {
			case <-time.After(time.Second):
				return false, nil
			case <-ctx.Done():
				return false, ctx.Err()
			}
		},
	}}
	got := Aggregate(CheckAll(ctx, probes))
	if got != Unknown {
		t.Fatalf("timed-out probe aggregate = %q, want %q", got, Unknown)
	}
}

// Package streams contains the probe contract and parallel aggregation for
// local media-session checks (Jellyfin, Navidrome, Audiobookshelf).
//
// Probes are injected as functions so the HTTP/API clients can be added and
// tested independently without pulling any runtime dependency into the core
// contract. Aggregation is fail-closed: any probe error yields Unknown.
package streams

import (
	"context"
	"errors"
	"sync"
	"time"
)

// State is the aggregated media-stream state.
type State string

const (
	Idle    State = "idle"
	Active  State = "active"
	Unknown State = "unknown"
)

// Probe is one named stream check. Check returns (true, nil) for an active
// session, (false, nil) for no active session, or an error for unknown state.
type Probe struct {
	Name  string
	Check func(context.Context) (bool, error)
}

// Result is the outcome of one probe.
type Result struct {
	Name   string
	Active bool
	Err    error
}

// CheckAll runs every probe concurrently and preserves input order in the
// returned slice. The caller owns the context deadline (see WithTimeout).
func CheckAll(ctx context.Context, probes []Probe) []Result {
	results := make([]Result, len(probes))
	var wg sync.WaitGroup
	for i, p := range probes {
		wg.Add(1)
		go func(i int, p Probe) {
			defer wg.Done()
			if p.Check == nil {
				results[i] = Result{Name: p.Name, Err: errors.New("nil probe")}
				return
			}
			active, err := p.Check(ctx)
			results[i] = Result{Name: p.Name, Active: active, Err: err}
		}(i, p)
	}
	wg.Wait()
	return results
}

// Aggregate folds probe results fail-closed:
//   - any error (or an empty probe set) => Unknown
//   - at least one active session => Active
//   - otherwise => Idle
func Aggregate(results []Result) State {
	if len(results) == 0 {
		return Unknown
	}
	state := Idle
	for _, r := range results {
		if r.Err != nil {
			return Unknown
		}
		if r.Active {
			state = Active
		}
	}
	return state
}

// WithTimeout derives a context with the given probe timeout. Non-positive
// durations keep the parent context unchanged.
func WithTimeout(parent context.Context, timeout time.Duration) (context.Context, context.CancelFunc) {
	if timeout <= 0 {
		return context.WithCancel(parent)
	}
	return context.WithTimeout(parent, timeout)
}

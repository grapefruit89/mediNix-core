package main

import (
	"context"
	"errors"
	"sync"
	"time"
)

// streamState is the aggregated media-stream state.
type streamState string

const (
	stateIdle    streamState = "idle"
	stateActive  streamState = "active"
	stateUnknown streamState = "unknown"
)

// probe is one named stream check. check returns (true, nil) for an active
// session, (false, nil) for no active session, or an error for unknown state.
type probe struct {
	name  string
	check func(context.Context) (bool, error)
}

type probeResult struct {
	name   string
	active bool
	err    error
}

// checkAll runs probes concurrently and preserves input order. The caller owns
// the context deadline (see withTimeout).
func checkAll(ctx context.Context, probes []probe) []probeResult {
	results := make([]probeResult, len(probes))
	var wg sync.WaitGroup
	for i, p := range probes {
		wg.Add(1)
		go func(i int, p probe) {
			defer wg.Done()
			if p.check == nil {
				results[i] = probeResult{name: p.name, err: errors.New("nil probe")}
				return
			}
			active, err := p.check(ctx)
			results[i] = probeResult{name: p.name, active: active, err: err}
		}(i, p)
	}
	wg.Wait()
	return results
}

// aggregate folds probe results fail-closed:
//   - any error (or an empty probe set) => unknown
//   - at least one active session => active
//   - otherwise => idle
func aggregate(results []probeResult) streamState {
	if len(results) == 0 {
		return stateUnknown
	}
	state := stateIdle
	for _, r := range results {
		if r.err != nil {
			return stateUnknown
		}
		if r.active {
			state = stateActive
		}
	}
	return state
}

func withTimeout(parent context.Context, timeout time.Duration) (context.Context, context.CancelFunc) {
	if timeout <= 0 {
		return context.WithCancel(parent)
	}
	return context.WithTimeout(parent, timeout)
}

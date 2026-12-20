package main

import (
	"bytes"
	"strings"
	"testing"
)

func TestVersionAndHelp(t *testing.T) {
	var out, errOut bytes.Buffer
	if code := run([]string{"version"}, &out, &errOut); code != exitOK {
		t.Fatalf("version exit = %d, want 0", code)
	}
	if !strings.HasPrefix(out.String(), "medinix-ops ") {
		t.Fatalf("version output = %q", out.String())
	}
	out.Reset()
	if code := run([]string{"--help"}, &out, &errOut); code != exitOK || !strings.Contains(out.String(), "Exit codes") {
		t.Fatalf("help exit = %d, out = %q", code, out.String())
	}
}

func TestUnknownAndSkeletonCommandsFailClosed(t *testing.T) {
	for _, args := range [][]string{{"nope"}, {"stream-check"}} {
		var out, errOut bytes.Buffer
		if code := run(args, &out, &errOut); code != exitError {
			t.Fatalf("run(%v) = %d, want %d", args, code, exitError)
		}
	}
}

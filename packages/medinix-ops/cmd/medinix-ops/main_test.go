package main

import (
	"bytes"
	"strings"
	"testing"

	"github.com/grapefruit89/mediNix-core/packages/medinix-ops/internal/exitcode"
)

func TestVersionAndHelp(t *testing.T) {
	var out, errOut bytes.Buffer
	if code := run([]string{"version"}, &out, &errOut); code != exitcode.OK {
		t.Fatalf("version exit = %d, want 0", code)
	}
	if !strings.HasPrefix(out.String(), "medinix-ops ") {
		t.Fatalf("version output = %q", out.String())
	}
	out.Reset()
	if code := run([]string{"--help"}, &out, &errOut); code != exitcode.OK || !strings.Contains(out.String(), "Exit codes") {
		t.Fatalf("help exit = %d, out = %q", code, out.String())
	}
}

func TestUnknownAndSkeletonCommandsFailClosed(t *testing.T) {
	for _, args := range [][]string{{"nope"}, {"stream-check"}} {
		var out, errOut bytes.Buffer
		if code := run(args, &out, &errOut); code != exitcode.Error {
			t.Fatalf("run(%v) = %d, want %d", args, code, exitcode.Error)
		}
	}
}

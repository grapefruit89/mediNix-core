package main

import (
	"bytes"
	"os"
	"path/filepath"
	"testing"
)

// Issue #107 negative tests: code-against-code findings must be red.
func TestDoctorValidationFindings(t *testing.T) {
	soll := doctorSoll{SchemaVersion: 1, Services: []doctorService{
		{Name: "jellyfin", Num: 551, Unit: "jellyfin", WanAllowed: true},
		{Name: "jellyfin", Num: 551, Unit: "jellyfin2"},                       // duplicate name+num
		{Name: "player", Num: 561, Unit: "player", WanAllowed: true},          // WAN outside 55-core
		{Name: "broken", Num: 570, Unit: "broken", Port: 70000, StateMode: "999"}, // port+mode invalid
	}}
	probes := doctorProbes{
		stat:     func(string) (os.FileInfo, error) { return fakeInfo{os.ModeDir | 0o700}, nil },
		dialPort: func(int) error { return nil },
	}
	report := runDoctor(soll, probes)
	if report.OK {
		t.Fatalf("report OK, want findings: %+v", report)
	}
	ids := map[string]bool{}
	for _, f := range report.Findings {
		ids[f.ID] = true
	}
	for _, want := range []string{"duplicate-name", "duplicate-num", "wan-outside-core", "port-invalid", "state-mode-invalid"} {
		if !ids[want] {
			t.Errorf("missing finding %q in %+v", want, report.Findings)
		}
	}
}

func TestDoctorStrictSollJSON(t *testing.T) {
	cases := map[string]string{
		"unknown field":   `{"schemaVersion":1,"services":[],"extra":1}`,
		"unknown version": `{"schemaVersion":99,"services":[]}`,
		"trailing data":   `{"schemaVersion":1,"services":[]} {}`,
	}
	for name, body := range cases {
		t.Run(name, func(t *testing.T) {
			path := filepath.Join(t.TempDir(), "soll.json")
			if err := os.WriteFile(path, []byte(body), 0o600); err != nil {
				t.Fatal(err)
			}
			var out, errOut bytes.Buffer
			if code := doctorCmd([]string{"--soll", path, "--json"}, &out, &errOut); code != exitError {
				t.Fatalf("doctorCmd = %d, want %d (fail-closed)", code, exitError)
			}
		})
	}
}

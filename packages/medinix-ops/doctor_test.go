package main

import (
	"errors"
	"os"
	"testing"
	"time"
)

type fakeInfo struct{ mode os.FileMode }

func (f fakeInfo) Name() string       { return "state" }
func (f fakeInfo) Size() int64        { return 0 }
func (f fakeInfo) Mode() os.FileMode  { return f.mode }
func (f fakeInfo) ModTime() time.Time { return time.Time{} }
func (f fakeInfo) IsDir() bool        { return f.mode.IsDir() }
func (f fakeInfo) Sys() any           { return nil }

func TestDoctorOK(t *testing.T) {
	soll := doctorSoll{SchemaVersion: 1, Services: []doctorService{
		{Name: "jellyfin", Num: 551, Unit: "jellyfin", StateDir: "/var/lib/jellyfin", StateMode: "0700", Port: 5510},
	}}
	probes := doctorProbes{
		stat:     func(string) (os.FileInfo, error) { return fakeInfo{os.ModeDir | 0o700}, nil },
		dialPort: func(int) error { return nil },
	}
	report := runDoctor(soll, probes)
	if !report.OK || report.Checked != 1 || len(report.Findings) != 0 {
		t.Fatalf("report = %+v, want OK", report)
	}
}

func TestDoctorFindingsSortedAndFailClosed(t *testing.T) {
	soll := doctorSoll{SchemaVersion: 1, Services: []doctorService{
		{Name: "sonarr", Num: 532, Unit: "sonarr", StateDir: "/var/lib/sonarr", StateMode: "0700", Port: 5320},
		{Name: "caddy", Num: 511, Unit: "caddy", StateDir: "/var/lib/caddy", StateMode: "0700"},
	}}
	probes := doctorProbes{
		stat: func(path string) (os.FileInfo, error) {
			if path == "/var/lib/caddy" {
				return fakeInfo{os.ModeDir | 0o755}, nil
			}
			return nil, errors.New("missing")
		},
		dialPort: func(int) error { return errors.New("refused") },
	}
	report := runDoctor(soll, probes)
	if report.OK || len(report.Findings) != 3 {
		t.Fatalf("report = %+v, want 3 findings", report)
	}
	// Deterministic order: num ascending (511 before 532).
	if report.Findings[0].Service != "caddy" || report.Findings[0].ID != "state-dir-mode" {
		t.Fatalf("first finding = %+v", report.Findings[0])
	}
	if report.Findings[1].ID != "state-dir-missing" || report.Findings[2].ID != "port-not-listening" {
		t.Fatalf("findings = %+v", report.Findings)
	}
}

func TestDoctorEmptyIsOK(t *testing.T) {
	report := runDoctor(doctorSoll{SchemaVersion: 1}, defaultProbes())
	if !report.OK || report.Checked != 0 {
		t.Fatalf("report = %+v, want empty OK (isolation: motor without modules)", report)
	}
}

package main

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

// fakeOSV serves querybatch + vuln details offline. batch maps a query
// package name/purl to advisory IDs; details maps ID to severity vector.
type fakeOSV struct {
	batch   map[string][]string
	details map[string]string // id -> CVSS_V3 vector, "" = no severity
	aliases map[string][]string
	status  int
	queries []osvQuery
}

func (f *fakeOSV) server(t *testing.T) *httptest.Server {
	t.Helper()
	mux := http.NewServeMux()
	mux.HandleFunc("/v1/querybatch", func(w http.ResponseWriter, r *http.Request) {
		if f.status != 0 {
			w.WriteHeader(f.status)
			return
		}
		var req osvBatchRequest
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			t.Errorf("batch request decode: %v", err)
		}
		f.queries = append(f.queries, req.Queries...)
		type vuln struct {
			ID       string `json:"id"`
			Modified string `json:"modified"`
		}
		type result struct {
			Vulns []vuln `json:"vulns,omitempty"`
		}
		resp := struct {
			Results []result `json:"results"`
		}{}
		for _, q := range req.Queries {
			key := q.Package.Name
			if key == "" {
				key = q.Package.Purl
			}
			var res result
			for _, id := range f.batch[key] {
				res.Vulns = append(res.Vulns, vuln{ID: id, Modified: "2026-12-01T00:00:00Z"})
			}
			resp.Results = append(resp.Results, res)
		}
		_ = json.NewEncoder(w).Encode(resp)
	})
	mux.HandleFunc("/v1/vulns/", func(w http.ResponseWriter, r *http.Request) {
		id := strings.TrimPrefix(r.URL.Path, "/v1/vulns/")
		vector, ok := f.details[id]
		if !ok {
			w.WriteHeader(http.StatusNotFound)
			return
		}
		v := map[string]any{"id": id, "aliases": f.aliases[id]}
		if vector != "" {
			v["severity"] = []map[string]string{{"type": "CVSS_V3", "score": vector}}
		}
		_ = json.NewEncoder(w).Encode(v)
	})
	srv := httptest.NewServer(mux)
	t.Cleanup(srv.Close)
	return srv
}

const (
	cvss98 = "CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H"
	cvss53 = "CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:L/I:N/A:N"
)

func cveInput(programs ...auditProgram) auditInput {
	return auditInput{SchemaVersion: 1, WanCvssMinFailClosed: 7.0, Programs: programs}
}

func wanProgram() auditProgram {
	return auditProgram{Name: "caddy", Num: 511, Wan: true, Version: "2.10.0",
		CveID: &cveID{Ecosystem: "Go", Package: "github.com/caddyserver/caddy/v2"}}
}

func lanProgram() auditProgram {
	return auditProgram{Name: "sonarr", Num: 532, Wan: false, Version: "4.0.0",
		CveID: &cveID{Purl: "pkg:nuget/Sonarr"}}
}

func runCVE(t *testing.T, in auditInput, fake *fakeOSV) auditReport {
	t.Helper()
	srv := fake.server(t)
	return runAuditCVE(context.Background(), in,
		osvClient{base: srv.URL, client: srv.Client()},
		time.Date(2026, 12, 29, 0, 0, 0, 0, time.UTC))
}

func TestAuditCVEGreen(t *testing.T) {
	report := runCVE(t, cveInput(wanProgram(), lanProgram()), &fakeOSV{})
	if report.ExitCode != 0 || report.Level != "green" || len(report.Findings) != 0 {
		t.Fatalf("report = %+v, want green 0", report)
	}
}

func TestAuditCVEOrangeLANAndLowCVSSAndUnknown(t *testing.T) {
	fake := &fakeOSV{
		batch: map[string][]string{
			"github.com/caddyserver/caddy/v2": {"GHSA-low"},
			"pkg:nuget/Sonarr@4.0.0":          {"GHSA-high", "GHSA-unknown"},
		},
		details: map[string]string{"GHSA-low": cvss53, "GHSA-high": cvss98, "GHSA-unknown": ""},
	}
	report := runCVE(t, cveInput(wanProgram(), lanProgram()), fake)
	if report.ExitCode != exitOrange || len(report.Findings) != 3 {
		t.Fatalf("report = %+v, want orange 11 with 3 findings", report)
	}
	// purl got the version appended, no top-level version (OSV 400 rule).
	for _, q := range fake.queries {
		if q.Package.Purl != "" && q.Version != "" {
			t.Fatalf("versioned purl plus version field: %+v", q)
		}
	}
}

func TestAuditCVERedWANHighCVSS(t *testing.T) {
	fake := &fakeOSV{
		batch:   map[string][]string{"github.com/caddyserver/caddy/v2": {"GHSA-high"}},
		details: map[string]string{"GHSA-high": cvss98},
	}
	report := runCVE(t, cveInput(wanProgram()), fake)
	if report.ExitCode != exitError || report.Level != "red" {
		t.Fatalf("report = %+v, want red 2", report)
	}
	if report.Findings[0].Cvss == nil || *report.Findings[0].Cvss != 9.8 {
		t.Fatalf("cvss = %+v, want 9.8", report.Findings[0].Cvss)
	}
}

func TestAuditCVEValidExceptionDowngradesToOrange(t *testing.T) {
	in := cveInput(wanProgram())
	in.Exceptions = []auditException{{Name: "caddy", Advisory: "CVE-2026-1", Owner: "luigi",
		Begruendung: "not reachable, LAN test pending", Ablauf: "2027-01-31"}}
	fake := &fakeOSV{
		batch:   map[string][]string{"github.com/caddyserver/caddy/v2": {"GHSA-high"}},
		details: map[string]string{"GHSA-high": cvss98},
		aliases: map[string][]string{"GHSA-high": {"CVE-2026-1"}},
	}
	report := runCVE(t, in, fake)
	if report.ExitCode != exitOrange {
		t.Fatalf("report = %+v, want orange via alias-matched exception", report)
	}
}

func TestAuditCVEExpiredAndInvalidExceptionRed(t *testing.T) {
	for name, exc := range map[string]auditException{
		"expired":      {Name: "caddy", Owner: "luigi", Begruendung: "x", Ablauf: "2026-12-28"},
		"missingOwner": {Name: "caddy", Begruendung: "x", Ablauf: "2027-01-31"},
		"badDate":      {Name: "caddy", Owner: "luigi", Begruendung: "x", Ablauf: "soon"},
	} {
		t.Run(name, func(t *testing.T) {
			in := cveInput(wanProgram())
			in.Exceptions = []auditException{exc}
			report := runCVE(t, in, &fakeOSV{})
			if report.ExitCode != exitError {
				t.Fatalf("report = %+v, want red 2 even without advisory", report)
			}
		})
	}
}

func TestAuditCVEUnqueryableOrangeAndEmptyRed(t *testing.T) {
	p := wanProgram()
	p.CveID = nil
	report := runCVE(t, cveInput(p), &fakeOSV{})
	if report.ExitCode != exitOrange {
		t.Fatalf("missing cveId: report = %+v, want orange", report)
	}
	report = runCVE(t, cveInput(), &fakeOSV{})
	if report.ExitCode != exitError {
		t.Fatalf("empty input: report = %+v, want red", report)
	}
}

func TestAuditCVETransportErrorRed(t *testing.T) {
	report := runCVE(t, cveInput(wanProgram()), &fakeOSV{status: http.StatusBadGateway})
	if report.ExitCode != exitError {
		t.Fatalf("report = %+v, want red on OSV HTTP error", report)
	}
}

func TestCVSS3BaseScoreVectors(t *testing.T) {
	for vector, want := range map[string]float64{
		cvss98: 9.8,
		cvss53: 5.3,
		"CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:C/C:H/I:H/A:H": 10.0,
		"CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:C/C:H/I:N/A:N": 8.6,
		"CVSS:3.1/AV:L/AC:L/PR:L/UI:N/S:U/C:H/I:H/A:H": 7.8,
		"CVSS:3.1/AV:N/AC:L/PR:N/UI:R/S:C/C:L/I:L/A:N": 6.1,
		"CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:N/I:N/A:N": 0.0,
	} {
		got, err := cvss3BaseScore(vector)
		if err != nil || got != want {
			t.Errorf("cvss3BaseScore(%s) = %v, %v; want %v", vector, got, err, want)
		}
	}
	if _, err := cvss3BaseScore("CVSS:3.1/AV:X"); err == nil {
		t.Error("bad vector must error")
	}
	// CVSS v2: AV:N/AC:L/Au:N/C:C/I:C/A:C = 10.0
	if got, err := cvss2BaseScore("AV:N/AC:L/Au:N/C:C/I:C/A:C"); err != nil || got != 10.0 {
		t.Errorf("cvss2 = %v, %v; want 10.0", got, err)
	}
}

func TestOSVQueryForms(t *testing.T) {
	p := wanProgram()
	p.CveID = &cveID{GitHub: "caddyserver/caddy"}
	q, ok := osvQueryFor(p)
	if !ok || q.Package.Ecosystem != "GIT" || q.Package.Name != "https://github.com/caddyserver/caddy" || q.Version != "2.10.0" {
		t.Fatalf("github query = %+v ok=%v", q, ok)
	}
	p.CveID = &cveID{Purl: "pkg:golang/github.com/caddyserver/caddy/v2@2.9.0"}
	q, ok = osvQueryFor(p)
	if !ok || q.Version != "" || !strings.HasSuffix(q.Package.Purl, "@2.9.0") {
		t.Fatalf("versioned purl query = %+v ok=%v", q, ok)
	}
}

package main

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync/atomic"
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
	// detailStatus forces an HTTP status for GET /v1/vulns/{id}.
	detailStatus map[string]int
	// paged serves batch results page by page per query key, with
	// next_page_token on every page but the last.
	paged map[string][][]string
	calls map[string]int
	// alwaysToken never terminates pagination (abort-path test).
	alwaysToken bool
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
			Vulns         []vuln `json:"vulns,omitempty"`
			NextPageToken string `json:"next_page_token,omitempty"`
		}
		resp := struct {
			Results []result `json:"results"`
		}{}
		for _, q := range req.Queries {
			key := q.Commit
			if q.Package != nil {
				key = q.Package.Name
				if key == "" {
					key = q.Package.Purl
				}
			}
			ids := f.batch[key]
			var res result
			if pages, ok := f.paged[key]; ok {
				if f.calls == nil {
					f.calls = map[string]int{}
				}
				idx := f.calls[key]
				f.calls[key]++
				if idx < len(pages) {
					ids = pages[idx]
				} else {
					ids = nil
				}
				if idx < len(pages)-1 {
					res.NextPageToken = "tok"
				}
			}
			if f.alwaysToken {
				res.NextPageToken = "tok"
			}
			for _, id := range ids {
				res.Vulns = append(res.Vulns, vuln{ID: id, Modified: "2026-12-01T00:00:00Z"})
			}
			resp.Results = append(resp.Results, res)
		}
		_ = json.NewEncoder(w).Encode(resp)
	})
	mux.HandleFunc("/v1/vulns/", func(w http.ResponseWriter, r *http.Request) {
		id := strings.TrimPrefix(r.URL.Path, "/v1/vulns/")
		if status := f.detailStatus[id]; status != 0 {
			w.WriteHeader(status)
			return
		}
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

func intPtr(n int) *int { return &n }

func wanProgram() auditProgram {
	return auditProgram{Name: "caddy", Num: intPtr(511), Wan: true, Version: "2.10.0",
		CveID: &cveID{Ecosystem: "Go", Package: "github.com/caddyserver/caddy/v2"}}
}

func lanProgram() auditProgram {
	return auditProgram{Name: "sonarr", Num: intPtr(532), Wan: false, Version: "4.0.0",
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

func TestOSVPlanForms(t *testing.T) {
	// github-only: supplementary GIT queries (.git name, both tag
	// spellings) but NOT matchable -> orange blind spot, never green.
	p := wanProgram()
	p.CveID = &cveID{GitHub: "caddyserver/caddy"}
	plan := osvPlanFor(p)
	if plan.matchable || plan.blindSpot == "" || len(plan.queries) != 2 {
		t.Fatalf("github-only plan = %+v, want unmatchable + blind spot + 2 GIT queries", plan)
	}
	for _, q := range plan.queries {
		if q.Package.Ecosystem != "GIT" || q.Package.Name != "https://github.com/caddyserver/caddy.git" {
			t.Fatalf("GIT query = %+v, want ecosystem GIT + .git repo URL", q)
		}
	}
	if plan.queries[0].Version != "2.10.0" || plan.queries[1].Version != "v2.10.0" {
		t.Fatalf("tag spellings = %q/%q", plan.queries[0].Version, plan.queries[1].Version)
	}
	// ecosystem GIT in the register is github-equivalent, not matchable.
	p.CveID = &cveID{Ecosystem: "GIT", Package: "https://github.com/caddyserver/caddy"}
	if plan = osvPlanFor(p); plan.matchable || plan.blindSpot == "" {
		t.Fatalf("GIT ecosystem plan = %+v, want unmatchable", plan)
	}
	// commit-only: supplementary commit query, still unmatchable;
	// malformed commit is a visible warning and is not queried.
	p.CveID = &cveID{Commit: "6879EFC2C1596D11A6A6AD296F80063B558D5E0F"}
	plan = osvPlanFor(p)
	if plan.matchable || len(plan.queries) != 1 ||
		plan.queries[0].Commit != "6879efc2c1596d11a6a6ad296f80063b558d5e0f" ||
		plan.queries[0].Package != nil {
		t.Fatalf("commit-only plan = %+v", plan)
	}
	p.CveID = &cveID{Commit: "abc123"}
	if plan = osvPlanFor(p); len(plan.queries) != 0 || len(plan.warnings) != 1 {
		t.Fatalf("short commit plan = %+v, want no query + warning", plan)
	}
	// Versioned purl is matchable even without a program version and
	// must not carry a top-level version (OSV 400 rule).
	p = wanProgram()
	p.Version = ""
	p.CveID = &cveID{Purl: "pkg:golang/github.com/caddyserver/caddy/v2@2.9.0"}
	plan = osvPlanFor(p)
	if !plan.matchable || len(plan.queries) != 1 || plan.queries[0].Version != "" ||
		!strings.HasSuffix(plan.queries[0].Package.Purl, "@2.9.0") {
		t.Fatalf("versioned purl plan = %+v", plan)
	}
	// ecosystem+package plus github: matchable primary + supplement.
	p = wanProgram()
	p.CveID.GitHub = "caddyserver/caddy"
	if plan = osvPlanFor(p); !plan.matchable || plan.blindSpot != "" || len(plan.queries) != 3 {
		t.Fatalf("ecosystem+github plan = %+v, want matchable, 1 primary + 2 GIT", plan)
	}
}

func TestAuditCVEGitHubOnlyOrangeNeverGreen(t *testing.T) {
	p := wanProgram()
	p.CveID = &cveID{GitHub: "caddyserver/caddy"}
	// Empty GIT answer (the live false-green) must stay orange.
	report := runCVE(t, cveInput(p), &fakeOSV{})
	if report.ExitCode != exitOrange || len(report.Findings) != 1 ||
		!strings.Contains(report.Findings[0].Detail, "not CVE-matchable") {
		t.Fatalf("github-only empty: report = %+v, want orange blind spot", report)
	}
	// A supplementary GIT match surfaces (deduplicated across both tag
	// spellings) but the blind spot remains: 1 advisory + 1 blind spot.
	fake := &fakeOSV{
		batch:   map[string][]string{"https://github.com/caddyserver/caddy.git": {"GHSA-high"}},
		details: map[string]string{"GHSA-high": cvss98},
	}
	report = runCVE(t, cveInput(p), fake)
	advisories := 0
	for _, f := range report.Findings {
		if f.Advisory == "GHSA-high" {
			advisories++
		}
	}
	if report.ExitCode != exitError || advisories != 1 || len(report.Findings) != 2 {
		t.Fatalf("github-only match: report = %+v, want red, 1 deduped advisory + blind spot", report)
	}
	if len(fake.queries) != 2 {
		t.Fatalf("queries = %d, want 2 tag spellings", len(fake.queries))
	}
}

func TestAuditCVEGetVulnErrorRed(t *testing.T) {
	for name, fake := range map[string]*fakeOSV{
		"http500": {batch: map[string][]string{"github.com/caddyserver/caddy/v2": {"GHSA-x"}},
			detailStatus: map[string]int{"GHSA-x": http.StatusInternalServerError}},
		"http404": {batch: map[string][]string{"github.com/caddyserver/caddy/v2": {"GHSA-x"}}},
	} {
		t.Run(name, func(t *testing.T) {
			report := runCVE(t, cveInput(wanProgram()), fake)
			if report.ExitCode != exitError || len(report.Findings) != 1 ||
				!strings.Contains(report.Findings[0].Detail, "severity lookup failed") {
				t.Fatalf("report = %+v, want red fail-closed on getVuln error", report)
			}
		})
	}
}

func TestAuditCVEPaginationFollowedAndAbortRed(t *testing.T) {
	fake := &fakeOSV{
		paged: map[string][][]string{
			"github.com/caddyserver/caddy/v2": {{"GHSA-low"}, {"GHSA-unknown"}},
		},
		details: map[string]string{"GHSA-low": cvss53, "GHSA-unknown": ""},
	}
	report := runCVE(t, cveInput(wanProgram()), fake)
	if report.ExitCode != exitOrange || len(report.Findings) != 2 || len(fake.queries) != 2 ||
		fake.queries[1].PageToken != "tok" {
		t.Fatalf("paginated: report = %+v queries = %+v, want both pages followed", report, fake.queries)
	}
	// Pagination that never terminates is a red fail-closed abort,
	// not a silently truncated green.
	report = runCVE(t, cveInput(wanProgram()), &fakeOSV{alwaysToken: true})
	if report.ExitCode != exitError ||
		!strings.Contains(report.Findings[0].Detail, "pagination did not terminate") {
		t.Fatalf("endless pagination: report = %+v, want red abort", report)
	}
}

func TestNotifyReport(t *testing.T) {
	var posts atomic.Int32
	var lastTitle, lastPriority, lastBody string
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		posts.Add(1)
		lastTitle = r.Header.Get("Title")
		lastPriority = r.Header.Get("Priority")
		buf := make([]byte, 4096)
		n, _ := r.Body.Read(buf)
		lastBody = string(buf[:n])
	}))
	defer srv.Close()
	client := srv.Client()
	green := auditReport{Command: "audit-cve", Level: "green", ExitCode: 0}
	if err := notifyReport(green, client, srv.URL); err != nil || posts.Load() != 0 {
		t.Fatalf("green notify: err=%v posts=%d, want silent", err, posts.Load())
	}
	if err := notifyReport(green, client, ""); err != nil {
		t.Fatalf("green notify with empty URL must stay silent, err=%v", err)
	}
	orange := auditReport{Command: "audit-cve", Level: "orange", ExitCode: exitOrange,
		Findings: []auditFinding{{Level: "orange", Detail: "blind spot"}}}
	if err := notifyReport(orange, client, srv.URL); err != nil || posts.Load() != 1 ||
		!strings.Contains(lastTitle, "orange") || lastPriority != "" ||
		!strings.Contains(lastBody, "blind spot") {
		t.Fatalf("orange notify: err=%v posts=%d title=%q priority=%q body=%q",
			err, posts.Load(), lastTitle, lastPriority, lastBody)
	}
	red := auditReport{Command: "audit-cve", Level: "red", ExitCode: exitError,
		Findings: []auditFinding{{Level: "red", Detail: "critical"}}}
	if err := notifyReport(red, client, srv.URL); err != nil || posts.Load() != 2 ||
		lastPriority != "high" {
		t.Fatalf("red notify: err=%v posts=%d priority=%q, want high", err, posts.Load(), lastPriority)
	}
	if err := notifyReport(orange, client, ""); err == nil {
		t.Fatal("orange notify with empty URL must error")
	}
	failSrv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusInternalServerError)
	}))
	defer failSrv.Close()
	if err := notifyReport(orange, failSrv.Client(), failSrv.URL); err == nil {
		t.Fatal("notify HTTP 500 must error")
	}
	deadURL := failSrv.URL
	failSrv.Close()
	if err := notifyReport(orange, client, deadURL); err == nil {
		t.Fatal("notify transport error must error")
	}
}

func TestLoadAuditInputNumNullSortsLast(t *testing.T) {
	path := filepath.Join(t.TempDir(), "ratchet.json")
	doc := `{"schemaVersion":1,"wanCvssMinFailClosed":7.0,"programs":[` +
		`{"name":"unnumbered","num":null,"wan":false,"version":"1.0","cveId":null},` +
		`{"name":"later","num":532,"wan":false,"version":"1.0","cveId":null},` +
		`{"name":"missing","wan":false,"version":"1.0","cveId":null},` +
		`{"name":"first","num":511,"wan":true,"version":"1.0","cveId":null}]}`
	if err := os.WriteFile(path, []byte(doc), 0o600); err != nil {
		t.Fatal(err)
	}
	in, err := loadAuditInput(path)
	if err != nil {
		t.Fatal(err)
	}
	got := []string{in.Programs[0].Name, in.Programs[1].Name, in.Programs[2].Name, in.Programs[3].Name}
	want := []string{"first", "later", "missing", "unnumbered"}
	for i := range want {
		if got[i] != want[i] {
			t.Fatalf("order = %v, want %v (num null/missing last, not 0-first)", got, want)
		}
	}
	if in.Programs[3].Num != nil || in.Programs[0].Num == nil || *in.Programs[0].Num != 511 {
		t.Fatalf("num decoding = %+v", in.Programs)
	}
}

package main

// Audit input contract (issue #255, parts b+c).
//
// The input is NOT programm-register.json itself. Nix derives one narrow
// view from it (one derivation step SSO -> view, written by
// 57-maintenance/574-doctor.nix to /etc/medinix/register-ratchet.json):
//
//	{
//	  "schemaVersion": 1,
//	  "wanCvssMinFailClosed": 7.0,
//	  "programs": [
//	    {"name": "caddy", "num": 511, "wan": true, "version": "2.10.0",
//	     "cveId": {"ecosystem": "Go", "package": "github.com/caddyserver/caddy/v2"},
//	     "securityScores": {"caddy.service": 1.9}}
//	  ],
//	  "securityScores": {"caddy.service": 1.9, "nftables.service": 9.4},
//	  "exceptions": [
//	    {"name": "caddy", "advisory": "GHSA-xxxx", "owner": "luigi",
//	     "begruendung": "...", "ablauf": "2027-01-31"}
//	  ]
//	}
//
// cveId contract (register field cve_id, mirrored 1:1 by Nix; field
// names are exact): a program is CVE-matchable (may turn green) only
// with {"purl": "pkg:..."} (versioned, or unversioned plus the program
// version) or {"ecosystem": "<OSV ecosystem>", "package": "<canonical
// package name>"} plus the program version. {"github": "owner/repo"}
// and {"commit": "<40 hex>"} are provenance only: OSV GIT/commit
// queries cover only records with GIT ranges, while GitHub advisories
// hang on the real package ecosystem, so an empty GIT answer is not
// evidence of cleanliness. github/commit therefore only feed a
// supplementary GIT/commit query and always leave an orange blind-spot
// finding until the register carries purl or ecosystem+package; they
// may be combined with those fields. cveId null, a missing version, or
// github/commit alone is orange, never silently green: an unmatchable
// program is a blind spot, and blind spots must be visible (signal
// principle). "num" may be null (unnumbered program); null sorts last.
//
// Exit contract shared by audit-cve and audit-security:
// 0 green, 11 orange (visible warning, service keeps running),
// 2 red (fail-closed: critical finding, expired/invalid exception,
// transport or parse error, empty input). Stale or missing data is
// never green.

import (
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"sort"
	"strings"
	"time"
)

type cveID struct {
	Purl      string `json:"purl,omitempty"`
	Ecosystem string `json:"ecosystem,omitempty"`
	Package   string `json:"package,omitempty"`
	GitHub    string `json:"github,omitempty"`
	Commit    string `json:"commit,omitempty"`
}

type auditProgram struct {
	Name string `json:"name"`
	// Num is a pointer because the ratchet view may carry "num": null
	// (or omit it) for unnumbered programs; int would silently turn
	// null into 0 and sort those programs first.
	Num            *int               `json:"num"`
	Wan            bool               `json:"wan"`
	Version        string             `json:"version"`
	CveID          *cveID             `json:"cveId"`
	SecurityScores map[string]float64 `json:"securityScores,omitempty"`
}

// auditException mirrors cve_politik.ausnahmen in the register, extended
// with advisory and owner: an exception without owner, reason or expiry
// date is invalid and turns the audit red (cve_policy.py rule, kept).
type auditException struct {
	Name        string `json:"name"`
	Advisory    string `json:"advisory,omitempty"`
	Owner       string `json:"owner"`
	Begruendung string `json:"begruendung"`
	Ablauf      string `json:"ablauf"` // YYYY-MM-DD, last valid day
}

type auditInput struct {
	SchemaVersion        int                `json:"schemaVersion"`
	WanCvssMinFailClosed float64            `json:"wanCvssMinFailClosed"`
	Programs             []auditProgram     `json:"programs"`
	SecurityScores       map[string]float64 `json:"securityScores,omitempty"`
	Exceptions           []auditException   `json:"exceptions,omitempty"`
}

type auditFinding struct {
	Level    string   `json:"level"` // green|orange|red
	Program  string   `json:"program,omitempty"`
	Unit     string   `json:"unit,omitempty"`
	Advisory string   `json:"advisory,omitempty"`
	Aliases  []string `json:"aliases,omitempty"`
	Cvss     *float64 `json:"cvss,omitempty"`
	Detail   string   `json:"detail"`
}

type auditReport struct {
	SchemaVersion int            `json:"schemaVersion"`
	Command       string         `json:"command"`
	Level         string         `json:"level"` // green|orange|red
	ExitCode      int            `json:"exitCode"`
	Checked       int            `json:"checked"`
	Findings      []auditFinding `json:"findings"`
}

func levelExit(level string) int {
	switch level {
	case "green":
		return exitOK
	case "orange":
		return exitOrange
	default:
		return exitError
	}
}

func worstLevel(a, b string) string {
	rank := map[string]int{"green": 0, "orange": 1, "red": 2}
	if rank[b] > rank[a] {
		return b
	}
	return a
}

func (r *auditReport) add(f auditFinding) {
	r.Findings = append(r.Findings, f)
	r.Level = worstLevel(r.Level, f.Level)
}

func (r *auditReport) finish() {
	sort.SliceStable(r.Findings, func(i, j int) bool {
		a, b := r.Findings[i], r.Findings[j]
		if a.Program != b.Program {
			return a.Program < b.Program
		}
		if a.Unit != b.Unit {
			return a.Unit < b.Unit
		}
		return a.Advisory < b.Advisory
	})
	if r.Findings == nil {
		r.Findings = []auditFinding{}
	}
	r.ExitCode = levelExit(r.Level)
}

func loadAuditInput(path string) (auditInput, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return auditInput{}, fmt.Errorf("ratchet file not readable: %w", err)
	}
	var in auditInput
	dec := json.NewDecoder(strings.NewReader(string(data)))
	if err := dec.Decode(&in); err != nil {
		return auditInput{}, fmt.Errorf("ratchet JSON invalid: %w", err)
	}
	if in.SchemaVersion != 1 {
		return auditInput{}, fmt.Errorf("schemaVersion %d not supported (want 1)", in.SchemaVersion)
	}
	if in.WanCvssMinFailClosed == 0 {
		in.WanCvssMinFailClosed = 7.0
	}
	if in.WanCvssMinFailClosed > 7.0 || in.WanCvssMinFailClosed < 0 {
		// cve_policy.py: the WAN threshold must stay <= 7.0 fail-closed.
		return auditInput{}, fmt.Errorf("wanCvssMinFailClosed %.1f invalid (must be 0 < x <= 7.0)", in.WanCvssMinFailClosed)
	}
	// Numbered programs first (ascending), num null/missing last.
	sort.Slice(in.Programs, func(i, j int) bool {
		a, b := in.Programs[i].Num, in.Programs[j].Num
		if (a == nil) != (b == nil) {
			return b == nil
		}
		if a != nil && *a != *b {
			return *a < *b
		}
		return in.Programs[i].Name < in.Programs[j].Name
	})
	return in, nil
}

// validateExceptions returns red findings for invalid/expired exceptions
// and the set of still-valid ones. Expiry is checked even when no
// advisory currently matches: an expired exception must not linger.
func validateExceptions(excs []auditException, today time.Time) ([]auditFinding, []auditException) {
	var findings []auditFinding
	var valid []auditException
	day := time.Date(today.Year(), today.Month(), today.Day(), 0, 0, 0, 0, time.UTC)
	for _, e := range excs {
		red := func(detail string) {
			findings = append(findings, auditFinding{
				Level: "red", Program: e.Name, Advisory: e.Advisory, Detail: detail,
			})
		}
		switch {
		case e.Name == "" || e.Owner == "" || e.Begruendung == "" || e.Ablauf == "":
			red("CVE exception invalid: name, owner, begruendung and ablauf are mandatory")
			continue
		}
		ablauf, err := time.Parse("2006-01-02", e.Ablauf)
		if err != nil {
			red(fmt.Sprintf("CVE exception ablauf %q is not YYYY-MM-DD", e.Ablauf))
			continue
		}
		if ablauf.Before(day) {
			red(fmt.Sprintf("CVE exception expired on %s (owner %s): renew with reason or fix the advisory", e.Ablauf, e.Owner))
			continue
		}
		valid = append(valid, e)
	}
	return findings, valid
}

// exceptionFor finds a valid exception covering program+advisory (by id or
// alias). An exception without advisory covers the whole program.
func exceptionFor(valid []auditException, program, advisory string, aliases []string) *auditException {
	for i := range valid {
		e := &valid[i]
		if e.Name != program {
			continue
		}
		if e.Advisory == "" || e.Advisory == advisory {
			return e
		}
		for _, a := range aliases {
			if e.Advisory == a {
				return e
			}
		}
	}
	return nil
}

type auditFlags struct {
	ratchet string
	jsonOut bool
	notify  bool
	rest    map[string]string
}

func parseAuditFlags(cmd string, args []string, valueFlags ...string) (auditFlags, error) {
	f := auditFlags{rest: map[string]string{}}
	allowed := map[string]bool{}
	for _, v := range valueFlags {
		allowed[v] = true
	}
	for i := 0; i < len(args); i++ {
		switch {
		case args[i] == "--json":
			f.jsonOut = true
		case args[i] == "--notify":
			f.notify = true
		case args[i] == "--ratchet" || allowed[args[i]]:
			if i+1 >= len(args) {
				return f, fmt.Errorf("%s: %s needs a value", cmd, args[i])
			}
			i++
			if args[i-1] == "--ratchet" {
				f.ratchet = args[i]
			} else {
				f.rest[args[i-1]] = args[i]
			}
		default:
			return f, fmt.Errorf("%s: unknown option %q", cmd, args[i])
		}
	}
	if f.ratchet == "" {
		return f, fmt.Errorf("%s: --ratchet <file> is mandatory (generated register view)", cmd)
	}
	return f, nil
}

// notifyReport POSTs a one-line summary to $MEDINIX_AUDIT_NOTIFY_URL
// (ntfy topic URL incl. topic, supplied by the unit environment, never
// hard-coded). Only orange/red notify; green stays silent.
func notifyReport(report auditReport, client *http.Client, url string) error {
	if report.Level == "green" {
		return nil
	}
	if url == "" {
		return fmt.Errorf("--notify set but MEDINIX_AUDIT_NOTIFY_URL is empty")
	}
	var lines []string
	for _, f := range report.Findings {
		if f.Level == "green" {
			continue
		}
		lines = append(lines, f.Detail)
	}
	body := fmt.Sprintf("medinix-ops %s: %s (exit %d)\n%s",
		report.Command, strings.ToUpper(report.Level), report.ExitCode, strings.Join(lines, "\n"))
	req, err := http.NewRequest(http.MethodPost, url, strings.NewReader(body))
	if err != nil {
		return err
	}
	req.Header.Set("Title", "mediNix "+report.Command+" "+report.Level)
	if report.Level == "red" {
		req.Header.Set("Priority", "high")
	}
	resp, err := client.Do(req)
	if err != nil {
		return fmt.Errorf("notify POST failed: %w", err)
	}
	defer resp.Body.Close()
	_, _ = io.Copy(io.Discard, io.LimitReader(resp.Body, 4096))
	if resp.StatusCode/100 != 2 {
		return fmt.Errorf("notify POST: HTTP %d", resp.StatusCode)
	}
	return nil
}

func emitReport(report auditReport, jsonOut bool, stdout io.Writer) int {
	if jsonOut {
		enc := json.NewEncoder(stdout)
		enc.SetIndent("", "  ")
		if err := enc.Encode(report); err != nil {
			return exitError
		}
		return report.ExitCode
	}
	if len(report.Findings) == 0 {
		fmt.Fprintf(stdout, "%s: GREEN, %d checked, no findings\n", report.Command, report.Checked)
	}
	for _, f := range report.Findings {
		fmt.Fprintf(stdout, "%s: %s %s\n", report.Command, strings.ToUpper(f.Level), f.Detail)
	}
	return report.ExitCode
}

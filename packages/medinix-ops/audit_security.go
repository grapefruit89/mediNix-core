package main

// audit-security (issue #255b): live systemd-analyze security against
// the ratchet scores from the generated register view.
//
// Parser note (repo evidence beats the issue sketch): the issue named
// `systemd-analyze security <unit> --json=short`, but
// tools/checks/systemd_security.py documents that --json=short yields
// chained per-check detail arrays without an overall exposure score.
// The proven summary surface is the text line
// `Overall exposure level for <unit>: <score> <PREDICATE>`, so the
// runner uses that; a JSON summary object ({unit: {exposure: x}}) is
// also accepted if a future systemd emits one.
//
// Exit contract, consistent with audit-cve: green 0 = every unit at or
// below its ratchet score; orange 11 = drift within the +0.1 tolerance
// (visible, ratchet not yet broken) or a unit missing from the output;
// red 2 = worsening beyond +0.1, runner/parse error, or empty ratchet
// (fail-closed). A missing unit is orange, not red: the ratchet view
// is generated host-spanning from the register, so a unit may simply
// not be enabled on this host; orange keeps a renamed/disabled unit
// visible without failing every host that legitimately lacks it.
// Improvements are reported as green findings so the
// ratchet can be raised in the register; this tool never writes it.

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"os/exec"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"time"
)

// securityTolerance mirrors TOLERANCE in tools/checks/systemd_security.py
// (0.1001 there to absorb float noise at exactly +0.1).
const securityTolerance = 0.1001

// securityRunner is injectable for tests; production runs systemd-analyze.
type securityRunner func(ctx context.Context, units []string) (string, error)

func systemdAnalyzeRunner(binary string) securityRunner {
	return func(ctx context.Context, units []string) (string, error) {
		args := append([]string{"security", "--no-pager", "--no-legend"}, units...)
		cmd := exec.CommandContext(ctx, binary, args...)
		cmd.Env = append(os.Environ(), "LC_ALL=C")
		var stdout, stderr strings.Builder
		cmd.Stdout = &stdout
		cmd.Stderr = &stderr
		if err := cmd.Run(); err != nil {
			return "", fmt.Errorf("systemd-analyze security failed: %v: %s", err, strings.TrimSpace(stderr.String()))
		}
		return stdout.String(), nil
	}
}

var overallExposureRe = regexp.MustCompile(
	`Overall exposure level for\s+(.+?):\s+([0-9]+(?:\.[0-9]+)?)\s+([A-Za-z_-]+)`)

// parseSecurityScores accepts the text summary and a JSON summary map.
func parseSecurityScores(raw string) (map[string]float64, error) {
	scores := map[string]float64{}
	for _, m := range overallExposureRe.FindAllStringSubmatch(raw, -1) {
		score, err := strconv.ParseFloat(m[2], 64)
		if err != nil {
			continue
		}
		scores[strings.TrimSpace(m[1])] = score
	}
	if len(scores) > 0 {
		return scores, nil
	}
	var doc map[string]struct {
		Exposure *float64 `json:"exposure"`
	}
	if err := json.Unmarshal([]byte(raw), &doc); err == nil {
		for unit, v := range doc {
			if v.Exposure != nil {
				scores[unit] = *v.Exposure
			}
		}
	}
	if len(scores) == 0 {
		return nil, fmt.Errorf("systemd-analyze security produced no parseable exposure scores")
	}
	return scores, nil
}

func runAuditSecurity(ctx context.Context, in auditInput, run securityRunner) auditReport {
	report := auditReport{SchemaVersion: 1, Command: "audit-security", Level: "green"}
	ratchet := map[string]float64{}
	for unit, score := range in.SecurityScores {
		ratchet[unit] = score
	}
	for _, p := range in.Programs {
		for unit, score := range p.SecurityScores {
			ratchet[unit] = score
		}
	}
	report.Checked = len(ratchet)
	if len(ratchet) == 0 {
		report.add(auditFinding{Level: "red", Detail: "ratchet view contains no securityScores (generation broken, fail-closed)"})
		report.finish()
		return report
	}
	units := make([]string, 0, len(ratchet))
	for unit := range ratchet {
		units = append(units, unit)
	}
	sort.Strings(units)

	raw, err := run(ctx, units)
	if err != nil {
		report.add(auditFinding{Level: "red", Detail: err.Error() + " (fail-closed, not green)"})
		report.finish()
		return report
	}
	live, err := parseSecurityScores(raw)
	if err != nil {
		report.add(auditFinding{Level: "red", Detail: err.Error() + " (fail-closed, not green)"})
		report.finish()
		return report
	}
	for _, unit := range units {
		want := ratchet[unit]
		got, ok := live[unit]
		switch {
		case !ok:
			report.add(auditFinding{Level: "orange", Unit: unit,
				Detail: fmt.Sprintf("%s missing from systemd-analyze output (ratchet <= %.1f, not enabled here or renamed?)", unit, want)})
		case got > want+securityTolerance:
			report.add(auditFinding{Level: "red", Unit: unit,
				Detail: fmt.Sprintf("%s less secure: ratchet <= %.1f, live %.1f (+%.2f beyond +0.1 tolerance)", unit, want, got, got-want)})
		case got > want:
			report.add(auditFinding{Level: "orange", Unit: unit,
				Detail: fmt.Sprintf("%s drift within tolerance: ratchet <= %.1f, live %.1f", unit, want, got)})
		case got < want:
			report.add(auditFinding{Level: "green", Unit: unit,
				Detail: fmt.Sprintf("%s improved: ratchet %.1f, live %.1f (raise ratchet in register)", unit, want, got)})
		}
	}
	report.finish()
	return report
}

func auditSecurityCmd(args []string, stdout, stderr io.Writer) int {
	flags, err := parseAuditFlags("audit-security", args, "--systemd-analyze")
	if err != nil {
		fmt.Fprintln(stderr, err)
		return exitError
	}
	in, err := loadAuditInput(flags.ratchet)
	if err != nil {
		fmt.Fprintf(stderr, "audit-security: %v\n", err)
		return exitError
	}
	binary := flags.rest["--systemd-analyze"]
	if binary == "" {
		binary = "systemd-analyze"
	}
	ctx, cancel := context.WithTimeout(context.Background(), 120*time.Second)
	defer cancel()
	report := runAuditSecurity(ctx, in, systemdAnalyzeRunner(binary))
	code := emitReport(report, flags.jsonOut, stdout)
	if flags.notify {
		client := &http.Client{Timeout: 30 * time.Second}
		if err := notifyReport(report, client, os.Getenv("MEDINIX_AUDIT_NOTIFY_URL")); err != nil {
			fmt.Fprintf(stderr, "audit-security: %v\n", err)
			return exitError
		}
	}
	return code
}

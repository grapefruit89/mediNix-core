package main

import (
	"context"
	"errors"
	"strings"
	"testing"
)

func securityInput() auditInput {
	return auditInput{SchemaVersion: 1, WanCvssMinFailClosed: 7.0,
		Programs: []auditProgram{{Name: "audiobookshelf", Num: intPtr(552),
			SecurityScores: map[string]float64{"audiobookshelf.service": 1.3}}},
		SecurityScores: map[string]float64{"nftables.service": 9.4}}
}

func fakeRunner(output string, err error) securityRunner {
	return func(_ context.Context, units []string) (string, error) {
		if len(units) != 2 || units[0] != "audiobookshelf.service" {
			return "", errors.New("unexpected units: " + strings.Join(units, ","))
		}
		return output, err
	}
}

const secText = "Overall exposure level for audiobookshelf.service: 1.3 OK\n" +
	"Overall exposure level for nftables.service: 9.4 UNSAFE\n"

func TestAuditSecurityGreen(t *testing.T) {
	report := runAuditSecurity(context.Background(), securityInput(), fakeRunner(secText, nil))
	if report.ExitCode != 0 || report.Checked != 2 || len(report.Findings) != 0 {
		t.Fatalf("report = %+v, want green 0", report)
	}
}

func TestAuditSecurityOrangeDriftAndImprovement(t *testing.T) {
	out := "Overall exposure level for audiobookshelf.service: 1.4 OK\n" +
		"Overall exposure level for nftables.service: 9.0 UNSAFE\n"
	report := runAuditSecurity(context.Background(), securityInput(), fakeRunner(out, nil))
	if report.ExitCode != exitOrange || len(report.Findings) != 2 {
		t.Fatalf("report = %+v, want orange 11 (drift) + green improvement", report)
	}
}

func TestAuditSecurityRedWorseningAndRunnerError(t *testing.T) {
	worse := "Overall exposure level for audiobookshelf.service: 2.1 OK\n" +
		"Overall exposure level for nftables.service: 9.4 UNSAFE\n"
	if report := runAuditSecurity(context.Background(), securityInput(), fakeRunner(worse, nil)); report.ExitCode != exitError {
		t.Fatalf("worsening: report = %+v, want red 2", report)
	}
	if report := runAuditSecurity(context.Background(), securityInput(), fakeRunner("", errors.New("boom"))); report.ExitCode != exitError {
		t.Fatalf("runner error: report = %+v, want red 2", report)
	}
	if report := runAuditSecurity(context.Background(), auditInput{SchemaVersion: 1}, fakeRunner(secText, nil)); report.ExitCode != exitError {
		t.Fatalf("empty ratchet: report = %+v, want red 2", report)
	}
}

// Missing unit is orange by contract: the ratchet view spans hosts, so
// a unit may not be enabled here; orange keeps it visible, not red.
func TestAuditSecurityMissingUnitOrange(t *testing.T) {
	missing := "Overall exposure level for audiobookshelf.service: 1.3 OK\n"
	report := runAuditSecurity(context.Background(), securityInput(), fakeRunner(missing, nil))
	if report.ExitCode != exitOrange || len(report.Findings) != 1 ||
		report.Findings[0].Unit != "nftables.service" {
		t.Fatalf("missing unit: report = %+v, want orange 11 for nftables.service", report)
	}
}

func TestParseSecurityScoresJSONSummary(t *testing.T) {
	scores, err := parseSecurityScores(`{"a.service":{"exposure":1.3,"predicate":"OK"}}`)
	if err != nil || scores["a.service"] != 1.3 {
		t.Fatalf("scores = %v err=%v", scores, err)
	}
	if _, err := parseSecurityScores("no scores here"); err == nil {
		t.Fatal("unparseable output must error (fail-closed)")
	}
}

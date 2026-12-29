package main

// Stable CLI/ExecCondition exit-code contract.
const (
	exitOK           = 0
	exitStreamActive = 10
	// exitOrange is the visible-warning lamp of audit-cve/audit-security
	// (issue #255): advisory or drift present, service keeps running.
	exitOrange = 11
	exitError  = 2
)
